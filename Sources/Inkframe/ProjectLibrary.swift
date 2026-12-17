import CryptoKit
import Foundation

struct SourceFile: Codable, Equatable, Identifiable {
    let url: URL
    let digest: Data
    var id: URL { url }
    init(_ file: Reference) {
        url = file.url
        digest = Data(SHA256.hash(data: file.bytes))
    }
    func resolve() throws -> Reference {
        let image = try Reference(url)
        guard SourceFile(image) == self else { throw Problem("원본이 변경됐습니다.") }
        return image
    }
}

struct Draft: Codable, Equatable {
    var plan = Plan()
    var count = 1
    var files = [SourceFile]()
    var useDirection = true
    var typeID: String?
    var exactPrompt: Bool?
    var verbatimPrompt: Bool { exactPrompt == true }
}
struct Recipe: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String
    var draft: Draft
}
struct AppliedDirection: Codable, Equatable {
    let style: Bool
    let avoid: Bool
    var any: Bool { style || avoid }
}
struct Direction: Codable, Equatable {
    var style = ""
    var avoid = ""
    var notes = ""
    var cleanStyle: String { style.trimmingCharacters(in: .whitespacesAndNewlines) }
    var cleanAvoid: String { avoid.trimmingCharacters(in: .whitespacesAndNewlines) }
    var hasRules: Bool { !cleanStyle.isEmpty || !cleanAvoid.isEmpty }

    func applied(to draft: Draft) -> AppliedDirection {
        AppliedDirection(style: draft.useDirection && !cleanStyle.isEmpty,
                         avoid: draft.useDirection && !cleanAvoid.isEmpty)
    }

    func composed(_ draft: Draft) -> Plan {
        var render = draft.plan
        let rules = applied(to: draft)
        var parts = [String]()
        if rules.style { parts.append("[그림체]\n\(cleanStyle)") }
        if rules.avoid { parts.append("[피할 표현]\n\(cleanAvoid)") }
        if !parts.isEmpty {
            let extra =
                render.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? [] : ["[이번 요청]\n" + render.prompt]
            render.prompt = (parts + extra).joined(separator: "\n\n")
        }
        return render
    }
}
struct Project: Identifiable, Codable, Equatable {
    enum Art: String, Codable, CaseIterable { case general, watercolor, coral, night, meadow }
    static let generalID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    var id = UUID()
    var name: String
    var art: Art
    var direction = Direction()
    var draft = Draft()
    var recipes: [Recipe] = []
    var types: [WorkType]?
    var defaultType: String?
    var directory: String = ""
    var hidden = false
    var kind = ProjectKind.game
    var sourcePath: String?
    var icon: String { kind.icon }
    var sourceFolder: URL? {
        guard let path = sourcePath, path.hasPrefix("/") else { return nil }
        let url = URL(fileURLWithPath: path, isDirectory: true)
        guard (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { return nil }
        return url
    }
    func results(in root: URL) -> Library {
        guard id != Self.generalID else { return Library(root: root) }
        return Library(
            root: root.appendingPathComponent("Projects", isDirectory: true).appendingPathComponent(
                directory, isDirectory: true))
    }
    static func make(_ title: String, art: Art = .night) -> Project {
        var g = Project(name: title, art: art)
        let slug = title.components(separatedBy: CharacterSet(charactersIn: "/:\\").union(.controlCharacters))
            .joined(separator: "-")
        g.directory = String(slug.prefix(24)) + "-" + g.id.uuidString.prefix(8)
        return g
    }

}

struct ProjectBook: Codable, Equatable {
    var version = 1
    var projects: [Project]
    var active: UUID
    var current: Project {
        get { projects.first { $0.id == active }! }
        set {
            if let i = projects.firstIndex(where: { $0.id == active }), newValue.id == active {
                projects[i] = newValue
            }
        }
    }
    func checkedName(_ value: String, editing id: UUID? = nil) throws -> String {
        let name = value.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
        guard !name.isEmpty, name.count <= 45, name.rangeOfCharacter(from: .controlCharacters) == nil else {
            throw Problem("프로젝트 이름을 한 줄로 1~45자 내에서 입력하세요.")
        }
        guard
            !projects.contains(where: {
                $0.id != id && $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame
            })
        else { throw Problem("이미 같은 이름이 있습니다. 보관한 프로젝트도 확인하세요.") }
        return name
    }

    func validate() throws {
        let ids = Set(projects.map(\.id))
        guard version == 1, ids.count == projects.count, ids.contains(Project.generalID),
            projects.contains(where: { $0.id == active && !$0.hidden }),
            Set(projects.map(\.directory)).count == projects.count
        else { throw Problem("프로젝트 목록의 구조를 확인할 수 없습니다.") }
        for g in projects {
            guard
                g.id == Project.generalID
                    ? (g.directory.isEmpty && !g.hidden)
                    : (!g.directory.contains("/") && !g.directory.contains("\\")
                        && g.directory.hasSuffix("-" + g.id.uuidString.prefix(8))),
                ([g.draft] + g.recipes.map(\.draft)).allSatisfy({
                    (1...20).contains($0.count) && $0.files.count <= 4 && $0.files.allSatisfy({ $0.url.isFileURL })
                })
            else { throw Problem("저장된 설정을 읽을 수 없습니다.") }
        }
    }
}

struct ProjectStore {
    let file: URL
    static var standard: ProjectStore {
        ProjectStore(
            file: PublicWorkspace.directory(.applicationSupportDirectory).appendingPathComponent("projects.json"))
    }
    func load() throws -> ProjectBook {
        if !FileManager.default.fileExists(atPath: file.path) { return .starter() }
        let book = try JSONDecoder().decode(ProjectBook.self, from: Data(contentsOf: file))
        try book.validate()
        return book
    }
    func save(_ book: ProjectBook) throws {
        try book.validate()
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        let bytes = try JSONEncoder().encode(book)
        try bytes.write(to: file, options: .atomic)
    }
}
