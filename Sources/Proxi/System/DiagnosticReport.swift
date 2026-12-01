import Foundation

/// 「复制诊断信息」的内容：版本、系统、芯片、当前状态、各配置的类型和生效范围、最近的日志。
/// 不写配置名和代理地址；日志里的密码、代理用户名、代理主机、本机用户名和电脑名都换成 ***。
enum DiagnosticReport {
    struct Machine {
        var appVersion: String
        var systemVersion: String
        var chip: String
        var userName: String
        var homePath: String
        var computerName: String?

        static var current: Self {
            Self(appVersion: UpdateChecker.currentVersion,
                 systemVersion: ProcessInfo.processInfo.operatingSystemVersionString,
                 chip: chipName(),
                 userName: NSUserName(),
                 homePath: NSHomeDirectory(),
                 computerName: Host.current().localizedName)
        }

        private static func chipName() -> String {
            var size = 0
            sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
            var buffer = [CChar](repeating: 0, count: max(size, 1))
            sysctlbyname("machdep.cpu.brand_string", &buffer, &size, nil, 0)
            let brand = String(cString: buffer)
            #if arch(arm64)
            let arch = "arm64"
            #else
            let arch = "x86_64"
            #endif
            return brand.isEmpty ? arch : "\(brand) (\(arch))"
        }
    }

    static let logLines = 200

    @MainActor
    static func current(state: AppState) -> String {
        text(machine: .current, status: state.status, profiles: state.config.profiles, log: Log.tail(lines: logLines))
    }

    static func text(machine: Machine, status: ProxyStatus, profiles: [Profile], log: String) -> String {
        var lines = [
            "Proxi \(machine.appVersion)",
            "macOS \(machine.systemVersion)",
            L("芯片：%@", machine.chip),
            L("状态：%@", statusText(status, profiles: profiles)),
            "",
            L("配置（%@ 个）", profiles.count),
        ]
        for (index, profile) in profiles.enumerated() {
            lines.append("\(index + 1). \(profileText(profile))")
        }
        lines += ["", L("最近的日志")]
        lines.append(redact(log, machine: machine, profiles: profiles))
        return lines.joined(separator: "\n")
    }

    /// 给「反馈问题」预填的版本和系统。
    static func versionLine(_ machine: Machine) -> String {
        "Proxi \(machine.appVersion) · macOS \(machine.systemVersion) · \(machine.chip)"
    }

    private static func statusText(_ status: ProxyStatus, profiles: [Profile]) -> String {
        func number(_ profile: Profile) -> String {
            profiles.firstIndex { $0.id == profile.id }.map { L("配置 %@", $0 + 1) } ?? L("未保存的配置")
        }
        switch status {
        case .on(let profile): return L("已开启（%@）", number(profile))
        case .off(let next): return next.map { L("已关闭（下次开启%@）", number($0)) } ?? L("已关闭")
        case .external: return L("系统代理由其他程序设置")
        }
    }

    private static func profileText(_ profile: Profile) -> String {
        var parts = [profile.kind.title]
        let targets = ProxyTarget.allCases.filter(profile.targets.contains).map(\.title) + profile.unknownTargets.sorted()
        parts.append(L("生效范围：%@", targets.isEmpty ? L("无") : targets.joined(separator: L("、"))))
        if !profile.username.isEmpty || profile.hasPassword { parts.append(L("需要登录")) }
        if profile.engine { parts.append(L("代理引擎")) }
        return parts.joined(separator: L("，"))
    }

    private static func redact(_ log: String, machine: Machine, profiles: [Profile]) -> String {
        let loopback: Set<String> = ["", "127.0.0.1", "localhost", "::1"]
        var known = profiles.map(\.username) + profiles.map(\.name)
        known += profiles.map(\.host).filter { !loopback.contains($0.lowercased()) }
        known += profiles.compactMap { URL(string: $0.pacURL)?.host }.filter { !loopback.contains($0.lowercased()) }
        known += [machine.userName, machine.computerName].compactMap { $0 }
        let homeless = log.replacingOccurrences(of: machine.homePath, with: "~")
        return Redact.secrets(homeless, known: known)
    }
}
