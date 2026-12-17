import Foundation

struct WorkType: Identifiable, Codable, Equatable {
    var id = UUID().uuidString
    var title: String
    var instruction: String
    var summary = ""
    var format: Format
    var model: Engine?
    var quality: Quality?
    var common: Bool?
    var transparent: Bool?
    var remindReference = false

    var hint: String { summary.isEmpty ? instruction : summary }
    func apply(to draft: inout Draft) {
        draft.typeID = id
        draft.plan.format = format
        draft.plan.transparent = transparent
        draft.exactPrompt = nil
        if let model { draft.plan.model = model }
        if let quality { draft.plan.quality = quality }
        if let common { draft.useDirection = common }
    }
}

extension Project {
    var workTypes: [WorkType] { types ?? kind.templates }
    func type(for draft: Draft) -> WorkType? {
        guard let id = draft.typeID else { return nil }
        return workTypes.first { $0.id == id }
    }
    var profile: WorkProfile {
        WorkProfile(projectID: id, direction: direction, types: workTypes, defaultType: defaultType)
    }
    mutating func install(_ config: WorkProfile, select selection: String? = nil) throws {
        try config.validate(for: self)
        let old = profile
        direction = config.direction
        types = config.types
        defaultType = config.defaultType
        if let selection {
            guard let target = config.types.first(where: { $0.id == selection }) else {
                throw Problem("적용할 유형을 찾지 못했습니다.")
            }
            target.apply(to: &draft)
        } else if let id = draft.typeID {
            if let active = type(for: draft), let previous = old.types.first(where: { $0.id == id }) {
                // Only update preset fields that were changed. Preserve one-off overrides.
                if active.format != previous.format { draft.plan.format = active.format }
                if active.transparent != previous.transparent { draft.plan.transparent = active.transparent }
                if active.model != previous.model, let value = active.model { draft.plan.model = value }
                if active.quality != previous.quality, let value = active.quality { draft.plan.quality = value }
                if active.common != previous.common, let value = active.common { draft.useDirection = value }
            } else {
                draft.typeID = nil
            }
        }
        if selection == nil, defaultType != old.defaultType, draft.plan.prompt.isEmpty, draft.files.isEmpty,
            let primary = types?.first(where: { $0.id == defaultType })
        {
            primary.apply(to: &draft)
        }
    }
}

struct WorkProfile: Codable, Equatable {
    var projectID: UUID
    var direction: Direction
    var types: [WorkType]
    var defaultType: String?

    func validate(for project: Project) throws {
        guard projectID == project.id else { throw Problem("다른 프로젝트의 설정입니다. 프로젝트 ID를 확인하세요.") }
        var names: Set<String> = ["직접 설정"]
        var ids = Set<String>()
        for type in types {
            let name = type.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, name.count <= 36, names.insert(name.lowercased()).inserted else {
                throw Problem("유형 이름을 중복 없이 1~36자로 입력하세요. ‘직접 설정’은 기본 메뉴입니다.")
            }
            guard !type.id.isEmpty, ids.insert(type.id).inserted else {
                throw Problem("작업 유형 ID가 비어 있거나 중복됩니다.")
            }
            guard !type.instruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                type.instruction.count <= 30000
            else {
                throw Problem("‘\(name)’의 작업 지침을 1~30,000자로 입력하세요.")
            }
        }
        if let defaultType, !ids.contains(defaultType) { throw Problem("기본 유형을 다시 선택하세요.") }
        for recipe in project.recipes {
            if let id = recipe.draft.typeID, !ids.contains(id) {
                throw Problem("저장한 설정 ‘\(recipe.title)’에서 사용하는 유형은 삭제할 수 없습니다.")
            }
        }
    }
}

extension ProjectStore {
    var profilesFolder: URL {
        file.deletingLastPathComponent().appendingPathComponent("Profiles", isDirectory: true)
    }
    func profileURL(_ project: Project) -> URL {
        let base = project.id == Project.generalID ? "General" : project.directory
        return profilesFolder.appendingPathComponent(base + ".json")
    }
    func writeProfile(_ config: WorkProfile, for project: Project, createOnly: Bool = false) throws {
        try config.validate(for: project)
        try FileManager.default.createDirectory(
            at: profilesFolder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(config)
        guard data.count <= 2_000_000 else { throw Problem("프로젝트 설정 파일은 2MB 이하여야 합니다.") }
        try data.write(to: profileURL(project), options: createOnly ? .withoutOverwriting : .atomic)
    }
    func prepareProfile(_ project: Project) throws {
        if !FileManager.default.fileExists(atPath: profileURL(project).path) {
            try writeProfile(project.profile, for: project, createOnly: true)
        }
    }
    func readProfile(_ project: Project) throws -> WorkProfile {
        let url = profileURL(project)
        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        guard attrs[.type] as? FileAttributeType == .typeRegular,
            (attrs[.size] as? NSNumber)?.intValue ?? Int.max <= 2_000_000
        else {
            throw Problem("설정은 2MB 이하의 일반 JSON 파일이어야 합니다.")
        }
        var config: WorkProfile
        do { config = try JSONDecoder().decode(WorkProfile.self, from: Data(contentsOf: url)) } catch {
            throw Problem("‘\(url.lastPathComponent)’의 JSON 형식과 설정값을 확인하세요.")
        }
        try config.validate(for: project)
        return config
    }
}
