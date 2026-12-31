import Foundation
#if canImport(SystemConfiguration)
import SystemConfiguration
#endif

/// networksetup 只接受服务名。按当前网络位置的服务 ID 取名，避免用旧名称写到别的服务。
public enum NetworkSetupNames {
    #if canImport(SystemConfiguration)
    public static func current() -> [String: String] {
        guard let preferences = SCPreferencesCreate(nil, "Proxi" as CFString, nil),
              let set = SCNetworkSetCopyCurrent(preferences),
              let services = SCNetworkSetCopyServices(set) as? [SCNetworkService],
              let records = SCPreferencesGetValue(preferences, kSCPrefNetworkServices) as? [String: Any] else {
            return [:]
        }
        var displayNames: [String: String] = [:]
        for service in services {
            guard let id = SCNetworkServiceGetServiceID(service) as String? else { continue }
            displayNames[id] = (SCNetworkServiceGetName(service) as String?) ?? ""
        }
        return resolve(displayNames: displayNames, records: records, nameKey: kSCPropUserDefinedName as String)
    }
    #endif

    /// SCNetworkServiceGetName 会按 App 语言翻译默认名称，networksetup 进程的语言可能不同。
    /// 优先使用系统保存的原名（包括用户自定义名）。未保存名称时仅用本次读取的显示名。
    static func resolve(displayNames: [String: String], records: [String: Any], nameKey: String) -> [String: String] {
        var names: [String: String] = [:]
        var seen = Set<String>()
        var ambiguous = Set<String>()
        for (id, displayName) in displayNames {
            guard !id.isEmpty, let record = records[id] as? [String: Any] else { continue }
            let stored = record[nameKey] as? String ?? ""
            let name = stored.isEmpty ? displayName : stored
            guard !name.isEmpty else { continue }
            if !seen.insert(name).inserted { ambiguous.insert(name) }
            names[id] = name
        }
        return names.filter { !ambiguous.contains($0.value) }
    }
}
