import Foundation

/// 设置的导入导出。文件内容和 iCloud 同步的 config.json 一样：配置列表和同步的设置，不含密码（密码只在钥匙串里）。
enum ConfigTransfer {
    static let fileExtension = "json"

    static func exportData(_ config: AppConfig, device: String = CloudFile.deviceName, date: Date = Date()) throws -> Data {
        var config = config
        config.profiles.removeAll { $0.engine }
        return try CloudFile.encoder.encode(SyncedConfig(updatedAt: date, device: device, config: config))
    }

    /// 读不了、格式比这台 Mac 新时抛错，调用方不改动现有配置。
    static func read(_ data: Data) throws -> SyncedConfig {
        try CloudFile.requireSupportedFormat(data)
        return try CloudFile.decoder.decode(SyncedConfig.self, from: data)
    }

    /// 替换：用文件里的；合并：和 iCloud 首次开启时的「合并两边的配置」一样，以文件的配置列表为准，本机独有的追加在后面，其他设置保留本机的。
    /// 两边的「代理引擎」配置都不算：它由扩展维护，换掉配置后会加回来。
    static func imported(_ file: AppConfig, into local: AppConfig, replace: Bool) -> AppConfig {
        var file = file
        var local = local
        file.profiles.removeAll { $0.engine }
        local.profiles.removeAll { $0.engine }
        return replace ? file : local.merging(cloud: file)
    }
}
