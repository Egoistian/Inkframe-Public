import XCTest

@testable import InkframePublic

final class WorkProfileTests: XCTestCase {
    var folder: URL!
    var disk: ProjectStore!
    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        disk = ProjectStore(file: folder.appendingPathComponent("projects.json"))
        try disk.save(.testWorkspace())
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: folder) }
    @MainActor private func start() -> Studio { Studio(disk: disk, root: folder, credentials: false) }

    @MainActor func testOlderProfileKeepsLoopTemplateAndSelection() throws {
        let game = try XCTUnwrap(disk.load().projects.first(where: { $0.kind == .game }))
        var profile = game.profile
        profile.defaultType = "scroll"
        let idx = try XCTUnwrap(profile.types.firstIndex(where: { $0.id == "scroll" }))
        profile.types[idx].instruction = "Keep this custom instruction"
        try disk.writeProfile(profile, for: game)
        let url = disk.profileURL(game)
        let bytes = try Data(contentsOf: url)
        let legacy = String(decoding: bytes, as: UTF8.self).replacingOccurrences(
            of: "\"remindReference\"", with: "\"seamCheck\":true,\"remindReference\"")
        XCTAssertTrue(legacy.contains("seamCheck"))
        try Data(legacy.utf8).write(to: url)
        let read = try disk.readProfile(game)
        XCTAssertEqual(read, profile)
        var reopened = game
        try reopened.install(read, select: "scroll")
        XCTAssertEqual(reopened.draft.typeID, "scroll")
        XCTAssertEqual(reopened.draft.plan.format, .panorama)
        XCTAssertTrue(reopened.composed(reopened.draft).prompt.contains("Keep this custom instruction"))
        try disk.writeProfile(read, for: game)
        XCTAssertFalse(String(decoding: try Data(contentsOf: url), as: UTF8.self).contains("seamCheck"))
    }

    @MainActor func testAllCatalogEntriesAndNewProject() async throws {
        let studio = start()
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: disk.profilesFolder.path).count, 3)
        for g in studio.book.projects {
            let cfg = try disk.readProfile(g)
            XCTAssertEqual(cfg.projectID, g.id)
            XCTAssertEqual(cfg.types.count, g.kind == .game ? 5 : 3)
            studio.switchProject(g.id)
            for item in cfg.types {
                studio.selectedType = item.id
                XCTAssertEqual(studio.plan.format, item.format)
                XCTAssertTrue(studio.rendered.prompt.contains(item.instruction))
                XCTAssertFalse(studio.needsPrompt)
            }
            studio.selectedType = ""
            XCTAssertNil(studio.activeType)
            XCTAssertTrue(studio.needsPrompt)
        }
        try studio.editProject(id: nil, name: "신규", art: .general, direction: Direction(style: "종이"), kind: .app)
        XCTAssertEqual(try disk.readProfile(studio.project).types.map(\.title), ["앱 아이콘", "홍보 이미지", "배너"])
        XCTAssertNil(studio.profileIssue)
    }

    @MainActor func testIndependentTypesAndRecipe() async throws {
        let s = start()
        let a = s.book.projects[2]
        let b = s.book.projects[1]
        s.switchProject(a.id)
        s.plan.prompt = "창문과 햇빛"
        s.count = 3
        var profile = s.project.profile
        var custom = WorkType(
            title: "엽서", instruction: "두께가 일정한 테두리", summary: "로컬 요약", format: .wide, model: .sunburst,
            quality: .medium, common: false)
        profile.types.append(custom)
        profile.defaultType = custom.id
        try s.saveProfile(profile, select: custom.id)
        XCTAssertEqual(s.count, 3)
        XCTAssertEqual(s.plan.model, .sunburst)
        XCTAssertEqual(s.plan.format, .wide)
        XCTAssertEqual(s.plan.quality, .medium)
        XCTAssertEqual(s.rendered.prompt, "[엽서]\n두께가 일정한 테두리\n\n[이번 요청]\n창문과 햇빛")
        try s.saveRecipe("엽서 여름")
        s.switchProject(b.id)
        XCTAssertFalse(s.project.workTypes.contains(custom))
        XCTAssertFalse(s.rendered.prompt.contains("일정한"))
        XCTAssertEqual(s.project.profile, b.profile)
        custom.instruction = "작은 꽃 한 송이"
        profile.types[profile.types.count - 1] = custom
        try disk.writeProfile(profile, for: a)
        s.switchProject(a.id)
        XCTAssertTrue(s.rendered.prompt.contains(custom.instruction))
        XCTAssertFalse(s.rendered.prompt.contains("테두리"))
        XCTAssertFalse(s.rendered.prompt.contains("로컬 요약"))
        let boot = start()
        XCTAssertEqual(boot.activeType, custom)
        XCTAssertEqual(boot.project.defaultType, custom.id)
        boot.selectedType = ""
        boot.apply(try XCTUnwrap(boot.project.recipes.first))
        XCTAssertEqual(boot.activeType, custom)
        profile.defaultType = nil
        profile.types.removeLast()
        XCTAssertThrowsError(try boot.saveProfile(profile))
        XCTAssertEqual(boot.activeType, custom)
    }

    @MainActor func testProfileConflictAndRecovery() async throws {
        let s = start()
        let old = s.project
        let url = disk.profileURL(old)
        var changed = old.profile
        changed.direction.style = "외부 프로젝트 지침"
        changed.defaultType = changed.types[1].id
        try disk.writeProfile(changed, for: old)
        XCTAssertThrowsError(try s.saveProfile(old.profile))
        s.syncProfile()
        XCTAssertEqual(s.activeType, changed.types[1])
        XCTAssertTrue(s.rendered.prompt.contains("외부 프로젝트 지침"))
        s.plan.prompt = "사용자 메모"
        let safe = s.project
        let data = try Data(contentsOf: url)
        for invalid in [Data("{".utf8), try JSONEncoder().encode(s.book.projects[1].profile)] {
            try invalid.write(to: url)
            s.syncProfile()
            XCTAssertNotNil(s.profileIssue)
            XCTAssertEqual(s.project, safe)
            XCTAssertEqual(try Data(contentsOf: url), invalid)
        }
        try data.write(to: url)
        s.syncProfile()
        XCTAssertNil(s.profileIssue)
        changed.types.append(changed.types[0])
        XCTAssertThrowsError(try s.saveProfile(changed))
        XCTAssertEqual(s.plan.prompt, "사용자 메모")
    }

    @MainActor func testEditedTemplateAndRemovedTypesDoNotReappear() async throws {
        let s = start()
        s.switchProject(s.book.projects[1].id)
        var profile = s.project.profile
        s.selectedType = profile.types[0].id
        profile.types[0].instruction = "세 방향 원화"
        try s.saveProfile(profile)
        XCTAssertTrue(s.rendered.prompt.contains("세 방향 원화"))
        XCTAssertFalse(s.rendered.prompt.contains("정투영"))
        s.plan.prompt = "완성 그림"
        let result = try s.library.save(
            Rendered(png: Data(), cost: 0), plan: s.rendered, refs: 0, original: s.project.draft)
        profile.types.removeAll()
        try s.saveProfile(profile)
        XCTAssertNil(s.activeType)
        let boot = start()
        XCTAssertTrue(boot.project.workTypes.isEmpty)
        boot.reuse(result)
        XCTAssertEqual(boot.rendered, result.plan)
        XCTAssertFalse(boot.useDirection)
    }
}
