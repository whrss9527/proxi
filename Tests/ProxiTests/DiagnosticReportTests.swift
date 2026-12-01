import XCTest
@testable import Proxi

/// 「复制诊断信息」里不能出现密码、代理地址和账户信息。
final class DiagnosticReportTests: XCTestCase {
    private let machine = DiagnosticReport.Machine(
        appVersion: "0.19.1", systemVersion: "Version 15.1 (Build 24B83)", chip: "Apple M2 (arm64)",
        userName: "alice", homePath: "/Users/alice", computerName: "Alice MacBook")

    private func profiles() -> [Profile] {
        var corporate = Profile(name: "公司代理", color: ProfilePalette.colors[0], host: "proxy.corp.example", port: 3128, targets: [.system, .git])
        corporate.username = "dev-user"
        corporate.hasPassword = true
        let debug = Profile(name: "本机调试", color: ProfilePalette.colors[1], kind: .socks5, host: "127.0.0.1", port: 8888, targets: [.environment])
        var pac = Profile(name: "内网网关", color: ProfilePalette.colors[2], kind: .pac, targets: [.system])
        pac.pacURL = "http://gateway.lan.example/proxy.pac"
        return [corporate, debug, pac]
    }

    func testSecretsAreRemoved() {
        let profiles = profiles()
        let log = """
        2026-11-30 09:59:59 INFO 开启配置「公司代理」
        2026-11-30 10:00:00 INFO 开启 http://dev-user:s3cret-pass@proxy.corp.example:3128
        2026-11-30 10:00:01 INFO 读取 /Users/alice/Library/Application Support/Proxi/config.json
        2026-11-30 10:00:02 INFO 下载 PAC http://gateway.lan.example/proxy.pac，电脑名 Alice MacBook，用户 alice
        """
        let text = DiagnosticReport.text(machine: machine, status: .on(profiles[0]), profiles: profiles, log: log)
        for secret in ["s3cret-pass", "dev-user", "proxy.corp.example", "gateway.lan.example", "/Users/alice", "Alice MacBook", "alice", "公司代理", "本机调试", "内网网关"] {
            XCTAssertFalse(text.contains(secret), "诊断信息里不应出现 \(secret)：\n\(text)")
        }
        XCTAssertTrue(text.contains("~/Library/Application Support/Proxi/config.json"))
    }

    func testSummaryListsVersionStateAndTargets() {
        let profiles = profiles()
        let text = DiagnosticReport.text(machine: machine, status: .off(next: profiles[1]), profiles: profiles, log: "")
        XCTAssertTrue(text.hasPrefix("Proxi 0.19.1\nmacOS Version 15.1 (Build 24B83)\n"))
        XCTAssertTrue(text.contains("Apple M2 (arm64)"))
        XCTAssertTrue(text.contains(L("已关闭（下次开启%@）", L("配置 %@", 2))))
        XCTAssertTrue(text.contains("1. HTTP / HTTPS" + L("，") + L("生效范围：%@", ProxyTarget.system.title + L("、") + ProxyTarget.git.title) + L("，") + L("需要登录")))
        XCTAssertTrue(text.contains("2. SOCKS5" + L("，") + L("生效范围：%@", ProxyTarget.environment.title)))
    }

    func testBugReportURLPrefillsVersion() {
        let url = AppInfo.bugReportURL(version: DiagnosticReport.versionLine(machine))
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertEqual(url.path, "/whrss9527/proxi/issues/new")
        XCTAssertEqual(items.first { $0.name == "template" }?.value, "bug.yml")
        XCTAssertEqual(items.first { $0.name == "version" }?.value, "Proxi 0.19.1 · macOS Version 15.1 (Build 24B83) · Apple M2 (arm64)")
    }
}
