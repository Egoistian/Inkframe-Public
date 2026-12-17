import AppKit
import Foundation

// Preview runs before SwiftUI or Studio initialization. No keychain or network access.
@main enum InkframeMain {
    @MainActor static func main() {
        let command = CommandLine.arguments.dropFirst().first
        guard command == "--draft-preview" || command == "--draft-templates" else {
            InkframeApp.main()
            return
        }
        do {
            if command == "--draft-templates" {
                let templates = Dictionary(
                    uniqueKeysWithValues: ProjectKind.allCases.filter { $0 != .general }
                        .map { ($0.rawValue, $0.templates) })
                FileHandle.standardOutput.write(try JSONEncoder().encode(templates))
                return
            }
            let disk = ProjectStore.standard
            let bytes = FileHandle.standardInput.readDataToEndOfFile()
            let input = try JSONDecoder().decode(AgentInput.self, from: bytes)
            let book = try JSONDecoder().decode(ProjectBook.self, from: Data(contentsOf: disk.file))
            try book.validate()
            let preview = try input.prepare(book: book, disk: disk)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            FileHandle.standardOutput.write(try encoder.encode(preview))
        } catch {
            FileHandle.standardError.write(Data("Cannot prepare the local draft. Check project, settings and references.\n".utf8))
            exit(2)
        }
    }
}

// New IDs are allocated only when the app accepts the request. Repeating a preview
// produces the same bytes and never registers a project or creates a profile.
struct AgentProject: Codable {
    let name: String
    let kind: ProjectKind

    func make(in book: ProjectBook) throws -> Project {
        guard kind != .general else { throw Problem("게임, 앱, 디자인 중에서 선택하세요.") }
        var project = Project.make(try book.checkedName(name))
        project.kind = kind
        return project
    }
}

struct AgentInput: Codable {
    let projectID: UUID?
    let typeID: String?
    let prompt: String
    let count: Int
    var refs: [String] = []
    var model: Engine?
    var format: Format?
    var quality: Quality?
    var transparent: Bool?
    var common: Bool?
    var newProject: AgentProject?
    var createOnly: Bool?

    func prepare(book: ProjectBook, disk: ProjectStore) throws -> AgentDraft {
        var project: Project
        if let newProject, projectID == nil {
            project = try newProject.make(in: book)
        } else if newProject == nil, let projectID,
            let existing = book.projects.first(where: {
                $0.id == projectID && !$0.hidden
            })
        {
            project = existing
            try project.install(disk.readProfile(project))
        } else {
            throw Problem("기존 프로젝트 또는 새 프로젝트 하나를 지정하세요.")
        }
        if createOnly == true {
            guard newProject != nil, typeID == nil, prompt.isEmpty, count == 1, refs.isEmpty,
                model == nil, quality == nil, format == nil, common == nil, transparent == nil
            else { throw Problem("빈 프로젝트 생성에는 초안 옵션을 쓸 수 없습니다.") }
            return AgentDraft(
                projectID: nil, project: project.name, type: "", draft: Draft(), finalPlan: Plan(),
                apiSize: Plan().format.request, output: "", estimatedUSD: 0,
                newProjectKind: project.kind, createOnly: true)
        }
        guard (1...20).contains(count), refs.count <= 4 else { throw Problem("생성은 1~20장, 참고 이미지는 최대 4장입니다.") }
        var plan = project.draft.plan
        plan.prompt = prompt
        plan.transparent = nil
        var draft = Draft(plan: plan, count: count)
        if let typeID {
            guard let type = project.workTypes.first(where: { $0.id == typeID }) else {
                throw Problem("이 프로젝트의 작업 유형을 찾을 수 없습니다.")
            }
            type.apply(to: &draft)
        }
        if let model { draft.plan.model = model }
        if let quality { draft.plan.quality = quality }
        if let format { draft.plan.format = format }
        if let transparent { draft.plan.transparent = transparent }
        if let common { draft.useDirection = common }
        if typeID == nil && prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw Problem("이번 작업의 대상이나 장면을 입력하세요.")
        }
        var total = 0
        for path in refs {
            guard path.hasPrefix("/") else { throw Problem("참고 이미지 경로가 올바르지 않습니다.") }
            let url = URL(fileURLWithPath: path).resolvingSymlinksInPath()
            guard !draft.files.contains(where: { $0.url == url }),
                try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true
            else {
                throw Problem("일반 이미지 파일만 중복 없이 첨부할 수 있습니다.")
            }
            let image = try Reference(url)
            total += image.bytes.count
            guard total <= 40_000_000 else { throw Problem("참고 이미지 합계가 40MB를 넘습니다.") }
            draft.files.append(SourceFile(image))
        }
        let final = project.composed(draft)
        try final.check()
        return AgentDraft(
            projectID: projectID, project: project.name, type: project.type(for: draft)?.title ?? "직접 설정",
            draft: draft, finalPlan: final, apiSize: final.format.request, output: final.format.explanation,
            estimatedUSD: final.estimate(refs: refs.count) * Double(count),
            appliedDirection: project.direction.applied(to: draft), newProjectKind: newProject?.kind)
    }
}

struct AgentDraft: Codable {
    let projectID: UUID?
    let project: String
    let type: String
    let draft: Draft
    let finalPlan: Plan
    let apiSize: Format
    let output: String
    let estimatedUSD: Double
    var appliedDirection: AppliedDirection?
    var newProjectKind: ProjectKind?
    var createOnly: Bool?
    var isEmptyProject: Bool { createOnly == true }

    func verifiedReferences() throws -> [Reference] {
        guard draft.files.count <= 4, Set(draft.files.map(\.url)).count == draft.files.count else {
            throw Problem("첨부 목록을 확인하세요.")
        }
        var total = 0
        return try draft.files.map { file in
            guard file.url.isFileURL,
                try file.url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true
            else { throw Problem("로컬 원화가 아닙니다.") }
            let image = try file.resolve()
            total += image.bytes.count
            guard total <= 40_000_000 else { throw Problem("참고 이미지 합계가 40MB를 넘습니다.") }
            return image
        }
    }

    func apply(to book: inout ProjectBook, disk: ProjectStore) throws -> String? {
        var g: Project
        if let newProjectKind, projectID == nil {
            g = try AgentProject(name: project, kind: newProjectKind).make(in: book)
        } else if newProjectKind == nil, let projectID, !isEmptyProject,
            let current = book.projects.first(where: { $0.id == projectID && !$0.hidden }),
            current.name == project
        {
            g = current
            try g.install(disk.readProfile(current))
        } else {
            throw Problem("프로젝트 또는 초안 설정이 잘못됐습니다.")
        }
        let previous = book.projects.first { $0.id == g.id }?.draft ?? Draft()
        if isEmptyProject {
            guard draft == Draft(), finalPlan == Plan() else { throw Problem("빈 프로젝트 요청을 확인하세요.") }
        } else {
            guard (1...20).contains(draft.count), !draft.verbatimPrompt,
                draft.typeID == nil || g.type(for: draft) != nil,
                appliedDirection == nil || appliedDirection == g.direction.applied(to: draft),
                g.composed(draft) == finalPlan, apiSize == finalPlan.format.request
            else {
                throw Problem("적용 지침이 바뀌었습니다. 다시 미리보기를 만드세요.")
            }
            try finalPlan.check()
        }
        var backup: String?
        if previous != draft && (!previous.plan.prompt.isEmpty || !previous.files.isEmpty)
            && !g.recipes.contains(where: { $0.draft == previous })
        {
            let label = "이전 초안 · " + String(UUID().uuidString.prefix(8))
            g.recipes.append(Recipe(title: label, draft: previous))
            backup = label
        }
        g.draft = draft
        var next = book
        if newProjectKind != nil { next.projects.append(g) }
        next.active = g.id
        next.current = g
        try next.validate()
        book = next
        return backup
    }
}

extension ProjectStore {
    // Only the running app commits a project. Never replace a pre-existing profile.
    func commit(_ packet: AgentDraft, to book: inout ProjectBook) throws -> String? {
        var next = book
        let backup = try packet.apply(to: &next, disk: self)
        if packet.newProjectKind != nil {
            guard try load() == book else {
                throw Problem("프로젝트 목록이 외부에서 변경됐습니다. 앱을 다시 열어 확인하세요.")
            }
            let created = next.current
            try writeProfile(created.profile, for: created, createOnly: true)
            do {
                try save(next)
            } catch {
                if (try? readProfile(created)) == created.profile {
                    try? FileManager.default.removeItem(at: profileURL(created))
                }
                throw error
            }
        } else {
            try save(next)
        }
        book = next
        return backup
    }

    var inbox: URL { file.deletingLastPathComponent().appendingPathComponent("DraftInbox", isDirectory: true) }
    func validDraftURL(_ url: URL, in folder: URL? = nil) -> Bool {
        url.isFileURL && url.pathExtension == PublicWorkspace.draftExtension
            && UUID(uuidString: url.deletingPathExtension().lastPathComponent) != nil
            && url.deletingLastPathComponent().standardizedFileURL.path == (folder ?? inbox).standardizedFileURL.path
    }
    func loadDraft(_ url: URL, in folder: URL? = nil) throws -> AgentDraft {
        guard validDraftURL(url, in: folder) else { throw Problem("Inkframe Public의 로컬 초안만 열 수 있습니다.") }
        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        guard attrs[.type] as? FileAttributeType == .typeRegular,
            let size = attrs[.size] as? NSNumber, size.intValue < 2_000_000,
            let created = attrs[.modificationDate] as? Date, abs(created.timeIntervalSinceNow) < 120
        else {
            throw Problem("만료되었거나 올바르지 않은 초안입니다.")
        }
        return try JSONDecoder().decode(AgentDraft.self, from: Data(contentsOf: url))
    }
}
