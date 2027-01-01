import Foundation

enum AppInfo {
    // Set in Build Settings: Bundle Display Name.
    static let displayName = infoValue("CFBundleDisplayName") ?? infoValue("CFBundleName") ?? ""
    static let author = "by Komron Nazarov"
    static let version = "\(infoValue("CFBundleShortVersionString") ?? "") (\(infoValue("CFBundleVersion") ?? ""))"

    private static func infoValue(_ key: String) -> String? {
        Bundle.main.object(forInfoDictionaryKey: key) as? String
    }
}
