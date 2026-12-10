import CoreGraphics
import UIKit

// MARK: - Share card images under test
//
// The share-card tests render a card with the app's own `image` function and
// check it is the fixed size and not blank. On the CI runner (a loaded VM,
// simulator drawing without a real GPU) `ImageRenderer` has now and then
// handed back a single-colour image that a re-run draws correctly
// (2026-12-10, `RecapSummaryTests` and `RaceResultTests`). The cards draw
// nothing asynchronously (no `AsyncImage`, `.task`, asset images or
// materials), and the app renders once, synchronously, on the main actor.
//
// So a test renders again, a fixed small number of times, while the result is
// blank, and then checks the last image as before. A card that is really blank
// is blank every time and still fails. No sleeps, no skips.

enum ShareImageTestSupport {
    /// Renders at most this many times before a test checks what it got.
    static let attempts = 3

    /// The card from `render`: the first image that is not blank, or else the
    /// last one (nil or blank), for the test's own checks to fail on.
    @MainActor
    static func render(_ render: () -> UIImage?) -> UIImage? {
        var image: UIImage?
        for _ in 0..<attempts {
            image = render()
            if let cg = image?.cgImage, distinctColours(cg) > 2 { return image }
        }
        return image
    }

    /// How many different colours a coarse grid of the image holds.
    static func distinctColours(_ image: CGImage) -> Int {
        let w = image.width, h = image.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 0 }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        var seen = Set<UInt32>()
        for y in stride(from: 0, to: h, by: 8) {
            for x in stride(from: 0, to: w, by: 8) {
                let i = (y * w + x) * 4
                seen.insert(UInt32(pixels[i]) << 16 | UInt32(pixels[i + 1]) << 8 | UInt32(pixels[i + 2]))
            }
        }
        return seen.count
    }

    /// One pixel's colour, 0...1, in device RGB; (x, y) counted from the top.
    static func rgb(_ image: CGImage, x: Int, y: Int) -> (r: Double, g: Double, b: Double)? {
        var px = [UInt8](repeating: 0, count: 4)
        guard let ctx = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        // Draw the image shifted so (x, y) lands on the one pixel.
        ctx.draw(image, in: CGRect(x: -x, y: -(image.height - 1 - y), width: image.width, height: image.height))
        return (Double(px[0]) / 255, Double(px[1]) / 255, Double(px[2]) / 255)
    }
}
