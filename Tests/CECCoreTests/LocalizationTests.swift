import XCTest
@testable import CECCore

final class LocalizationTests: XCTestCase {
    func testMenuTranslations() {
        XCTAssertEqual(Localization.text("Inputs", language: "en"), "Inputs")
        XCTAssertEqual(Bundle.preferredLocalizations(from: Localization.supported, forPreferences: ["zh-Hans"]).first, "en")
        XCTAssertEqual(Localization.text("Inputs", language: "zh-Hant"), "輸入源")
        XCTAssertEqual(Localization.text("MacTV", language: "zh-Hant"), "MacTV")
    }
    func testFormattingKeepsDeviceNamesLiteral() {
        XCTAssertEqual(Localization.format("Sent “%@” at %@", arguments: ["TV %@ 100%", "10:00"]), "Sent “TV %@ 100%” at 10:00")
        XCTAssertEqual(Localization.text("unrecognized-device-name", language: "en"), "unrecognized-device-name")
    }
    func testCommandIdentityDoesNotDependOnLanguage() {
        XCTAssertEqual(RemoteCommand.find("settings")?.key, 0x0a)
        XCTAssertTrue(RemoteCommand.find("volumeUp")!.isAudio)
        XCTAssertNotNil(RemoteCommand.find("route4"))
    }
}
