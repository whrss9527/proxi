import XCTest
@testable import Proxi

/// 设置导入导出：文件和 iCloud 同步的内容一致，读不了时不改动现有配置。
final class ConfigTransferTests: XCTestCase {
    private func profile(_ name: String, host: String) -> Profile {
        Profile(name: name, color: ProfilePalette.colors[0], host: host, port: 3128)
    }

    func testExportRoundTripsWithoutEngineProfileOrPassword() throws {
        var config = AppConfig()
        var corporate = profile("公司代理", host: "proxy.corp.example")
        corporate.username = "dev"
        corporate.hasPassword = true
        var engine = profile("代理引擎", host: "127.0.0.1")
        engine.engine = true
        config.profiles = [corporate, engine]
        config.clickAction = .toggle

        let data = try ConfigTransfer.exportData(config, device: "办公室的 Mac", date: Date(timeIntervalSince1970: 1_700_000_000))
        let file = try ConfigTransfer.read(data)
        XCTAssertEqual(file.device, "办公室的 Mac")
        XCTAssertEqual(file.config.profiles.map(\.name), ["公司代理"])
        XCTAssertTrue(file.config.profiles[0].hasPassword)
        XCTAssertEqual(file.config.clickAction, .toggle)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("password\""))
        // 和写进 iCloud 的同步文件是同一种格式。
        XCTAssertEqual(try CloudFile.decoder.decode(SyncedConfig.self, from: data), file)
    }

    func testUnreadableOrNewerFilesAreRejected() {
        XCTAssertThrowsError(try ConfigTransfer.read(Data("不是 JSON".utf8)))
        XCTAssertThrowsError(try ConfigTransfer.read(Data(#"{"format": 1, "updatedAt": "2026-01-01T00:00:00Z"}"#.utf8)))
        let newer = #"{"format": \#(SyncedConfig.currentFormat + 1), "updatedAt": "2026-01-01T00:00:00Z", "device": "新 Mac", "config": {}}"#
        XCTAssertThrowsError(try ConfigTransfer.read(Data(newer.utf8))) { error in
            guard case CloudFileError.newerFormat = error else { return XCTFail("应该报格式更新：\(error)") }
        }
    }

    func testReplaceAndMerge() {
        let shared = profile("内网网关", host: "gateway.lan.example")
        var local = AppConfig()
        local.profiles = [shared, profile("本机调试", host: "127.0.0.1")]
        local.clickAction = .panel
        var file = AppConfig()
        file.profiles = [shared, profile("公司代理", host: "proxy.corp.example")]
        file.clickAction = .toggle

        let replaced = ConfigTransfer.imported(file, into: local, replace: true)
        XCTAssertEqual(replaced.profiles.map(\.name), ["内网网关", "公司代理"])
        XCTAssertEqual(replaced.clickAction, .toggle)

        let merged = ConfigTransfer.imported(file, into: local, replace: false)
        XCTAssertEqual(merged.profiles.map(\.name), ["内网网关", "公司代理", "本机调试"])
        XCTAssertEqual(merged.clickAction, .panel)
    }

    func testImportedConfigNeverCarriesEngineProfile() {
        var engine = profile("代理引擎", host: "127.0.0.1")
        engine.engine = true
        var local = AppConfig()
        local.profiles = [profile("本机调试", host: "127.0.0.1"), engine]
        let replaced = ConfigTransfer.imported(AppConfig(), into: local, replace: true)
        XCTAssertTrue(replaced.profiles.isEmpty)
        let merged = ConfigTransfer.imported(local, into: local, replace: false)
        XCTAssertEqual(merged.profiles.map(\.name), ["本机调试"])
    }
}
