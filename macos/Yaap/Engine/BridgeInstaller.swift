import Darwin
import Foundation

/// Where Yaap keeps its files. The bridge (bridge/src/paths.rs) and the
/// plugin's shim (plugin/scripts/yaap-hook) look in the same places.
enum YaapPaths {
    static var home: String {
        if let home = ProcessInfo.processInfo.environment["HOME"], !home.isEmpty { return home }
        return NSHomeDirectory()
    }

    /// `~/Library/Application Support/Yaap`, mode 0700.
    static var folder: String { home + "/Library/Application Support/Yaap" }

    /// The socket the app listens on. `YAAP_SOCKET` overrides it, for tests
    /// and development.
    static var socket: String {
        if let path = ProcessInfo.processInfo.environment["YAAP_SOCKET"], !path.isEmpty { return path }
        return folder + "/yaap.sock"
    }

    /// Where the plugin's shim looks for the bridge first.
    static var bridgeLink: String { folder + "/bin/yaap-bridge" }

    /// The bridge inside the app.
    static var bundledBridge: String { Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/yaap-bridge").path }

    /// Creates the folder if needed and makes it yours only (0700).
    static func makePrivateFolder(_ path: String) throws {
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        guard chmod(path, 0o700) == 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno), userInfo: [NSFilePathErrorKey: path])
        }
    }
}

/// Links `~/Library/Application Support/Yaap/bin/yaap-bridge` to the bridge
/// inside the app, replacing a stale link, so the plugin's hooks find it.
enum BridgeInstaller {
    enum Outcome: Equatable {
        case linked
        case alreadyLinked
        /// The app was built without the bridge (no Rust on the build Mac).
        case notBundled
        /// macOS is running the app from a temporary copy (App Translocation):
        /// a link there would break. Moving Yaap to Applications fixes it.
        case translocated
        case failed(String)
    }

    static func install(bundled: String = YaapPaths.bundledBridge, link: String = YaapPaths.bridgeLink) -> Outcome {
        guard FileManager.default.isExecutableFile(atPath: bundled) else { return .notBundled }
        if bundled.contains("/AppTranslocation/") { return .translocated }
        let folder = (link as NSString).deletingLastPathComponent
        do {
            try YaapPaths.makePrivateFolder((folder as NSString).deletingLastPathComponent)
            try YaapPaths.makePrivateFolder(folder)
        } catch {
            return .failed(error.localizedDescription)
        }
        if (try? FileManager.default.destinationOfSymbolicLink(atPath: link)) == bundled { return .alreadyLinked }

        // A new link beside the old one, renamed over it: the hooks never see
        // a missing bridge.
        let temporary = folder + "/.yaap-bridge-\(getpid())"
        unlink(temporary)
        guard symlink(bundled, temporary) == 0 else { return .failed(String(cString: strerror(errno))) }
        guard rename(temporary, link) == 0 else {
            let message = String(cString: strerror(errno))
            unlink(temporary)
            return .failed(message)
        }
        return .linked
    }
}
