import XCTest
@testable import ProxiProcess

final class NetworkSetupNamesTests: XCTestCase {
    func testUsesStoredNamesByIDRegardlessOfAppLanguage() {
        let records: [String: Any] = [
            "ethernet": ["UserDefinedName": "Ethernet Adapter (en4)"],
            "bridge": ["UserDefinedName": "Thunderbolt Bridge"],
            "custom": ["UserDefinedName": "公司 Wi-Fi (1)"],
            "other-location": ["UserDefinedName": "Thunderbolt Bridge"]
        ]
        let names = NetworkSetupNames.resolve(displayNames: [
            "ethernet": "以太网转换器(en4)", "bridge": "雷雳网桥", "custom": "旧名"
        ], records: records, nameKey: "UserDefinedName")
        XCTAssertEqual(names, ["ethernet": "Ethernet Adapter (en4)", "bridge": "Thunderbolt Bridge", "custom": "公司 Wi-Fi (1)"])
    }

    func testMissingOrAmbiguousServicesCannotBeSelectedByName() {
        let records: [String: Any] = [
            "wifi": [:], "empty": ["UserDefinedName": ""], "a": ["UserDefinedName": "Duplicate"],
            "b": ["UserDefinedName": "Duplicate"], "unnamed": [:]
        ]
        let names = NetworkSetupNames.resolve(displayNames: [
            "wifi": "Wi-Fi", "empty": "Ethernet", "deleted": "Wi-Fi", "a": "A", "b": "B", "unnamed": ""
        ], records: records, nameKey: "UserDefinedName")
        XCTAssertEqual(names, ["wifi": "Wi-Fi", "empty": "Ethernet"])
    }
}
