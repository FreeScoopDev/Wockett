import CoreGraphics
import UIKit

// MARK: - Share card images under test
//
// The share-card tests render a card with the app's own `image` function and
// check it is the fixed size and not blank. On the CI runner (a VM whose
// simulator has no real GPU) `ImageRenderer` hands back an all-black image
// while the renderer is still building a Metal pipeline the card needs for
// the first time in that process. The CI logs show it every time (PR #354,
// runs 48667544337 and 48682946027; `RecapSummaryTests` on #352): "building
// pipeline primitive_coverage… took 22.3 seconds" (or `path_exterior`, 1.5
// to 22 s) on a background thread, and on the main thread "image provider …
// timed out while waiting for phase 6", once per blank render. A host that
// xcodebuild relaunched after a hang starts cold, so the first card it draws
// is the one that fails. Renders after the pipeline is built come out right,
// in the same process (the Recap card a few seconds later in that run).
//
// So a test renders again while the result is blank, until a deadline longer
// than the slowest pipeline build seen, and then checks the last image as
// before. A card that is really blank is blank every time and still fails.
// The pipeline is built on another thread and signals nothing a test could
// await, so between renders the test waits a moment (a blank render can also
// return at once, without the renderer's own 2 s wait). It blocks the thread
// rather than running the main run loop, so no other test's main-actor work
// runs nested inside this one. On a machine with a GPU the first render is
// right and none of this runs.

enum ShareImageTestSupport {
    /// How long a test keeps rendering a blank card: past the slowest
    /// pipeline build seen on CI (22.3 s).
    static let deadline: TimeInterval = 60
    /// How long a test waits between two blank renders.
    static let pause: TimeInterval = 0.5

    /// The card from `render`: the first image that is not blank, or else the
    /// last one (nil or blank) at the deadline, for the test's own checks to
    /// fail on.
    @MainActor
    static func render(_ render: () -> UIImage?) -> UIImage? {
        let giveUp = Date().addingTimeInterval(deadline)
        var image = render()
        while !isCard(image), Date() < giveUp {
            Thread.sleep(forTimeInterval: pause)
            image = render()
        }
        return image
    }

    private static func isCard(_ image: UIImage?) -> Bool {
        guard let cg = image?.cgImage else { return false }
        return distinctColours(cg) > 2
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
