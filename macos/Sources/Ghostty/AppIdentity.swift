import Foundation

enum AppIdentity {
    static let displayName = "FXtty"
    static let fallbackBundleIdentifier = "io.github.frankie0736.fxtty"
    #if os(macOS)
    static let surfaceIdentifier = "\(fallbackBundleIdentifier).surface-id"
    #else
    static let surfaceIdentifier = "com.mitchellh.ghosttySurfaceId"
    #endif

    static var bundleIdentifier: String {
        Bundle.main.bundleIdentifier ?? fallbackBundleIdentifier
    }

    static var hostDefaultsSuiteIdentifier: String {
        #if DEBUG
        "\(fallbackBundleIdentifier).debug"
        #else
        fallbackBundleIdentifier
        #endif
    }

    static func identifier(_ suffix: String) -> String {
        #if os(macOS)
        "\(bundleIdentifier).\(suffix)"
        #else
        "com.mitchellh.ghostty.\(suffix)"
        #endif
    }
}
