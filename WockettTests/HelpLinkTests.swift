import Testing
import Foundation
@testable import PoCSquat

/// Settings → Help opens the website's help page (`SupportContact.helpURL`).
/// The page is `docs/help.html`; its address must stay bare (no tracking or
/// campaign parameters) and on https, or the row opens the wrong thing.
struct HelpLinkTests {

    @Test("Settings → Help opens the help page on wockett.app, with nothing added")
    func helpURLIsTheBareHelpPage() throws {
        let url = try #require(SupportContact.helpURL)
        #expect(url.absoluteString == "https://wockett.app/help.html")
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.scheme == "https")
        #expect(components.host == "wockett.app")
        #expect(components.query == nil)
        #expect(components.fragment == nil)
    }
}
