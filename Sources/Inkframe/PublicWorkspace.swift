import Foundation

enum PublicWorkspace {
    static let name = "Inkframe Public"
    static let id = "org.inkframe.public"
    static let draftExtension = "inkframepublic"

    static func directory(_ kind: FileManager.SearchPathDirectory) -> URL {
        FileManager.default.urls(for: kind, in: .userDomainMask)[0]
            .appendingPathComponent(name, isDirectory: true)
    }

    // Unit tests and the command-line preview must not read or persist the app's budget.
    static let defaults: UserDefaults? = Bundle.main.bundleIdentifier == id ? .standard : nil
}
