import Testing
@testable import RacksideCore

@Suite struct AppVersionTests {
    @Test func comparesPartByPartNotAsText() {
        #expect(AppVersion("0.10.0")! > AppVersion("0.9.9")!)
        #expect(AppVersion("1.0")! > AppVersion("0.99.99")!)
        #expect(AppVersion("0.1.1")! > AppVersion("0.1.0")!)
        #expect(!(AppVersion("0.1.0")! > AppVersion("0.1.0")!))
    }

    @Test func acceptsTagsAndShortForms() {
        #expect(AppVersion("v0.2.0")! > AppVersion("0.1.0")!)
        #expect(AppVersion("1.2")! == AppVersion("1.2.0")!)
        #expect(AppVersion(" v1.2.3 ")?.description == "1.2.3")
    }

    @Test func refusesAnythingThatIsNotARelease() {
        for text in ["", "latest", "1.2-beta", "v", "1..2", "1.2.3.4.5", "nightly-2026"] {
            #expect(AppVersion(text) == nil, "\(text) should not parse")
        }
    }
}
