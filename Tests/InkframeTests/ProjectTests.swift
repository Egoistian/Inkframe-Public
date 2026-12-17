import AppKit
import XCTest

@testable import InkframePublic

extension ProjectBook {
    // Only tests that need multiple kinds of project opt into this fixture.
    static func testWorkspace() -> Self {
        var book = starter()
        var game = Project.make("A")
        game.kind = .game
        game.direction.style = "test-style-a"
        var app = Project.make("B")
        app.kind = .app
        app.direction.style = "test-style-b"
        book.projects.append(contentsOf: [game, app])
        return book
    }
}

final class ProjectTests: XCTestCase {
    let png = Data(
        base64Encoded:
            "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=")!
    var folder: URL!
    var store: ProjectStore!
    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        store = ProjectStore(file: folder.appendingPathComponent("projects.json"))
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: folder) }
    @MainActor func studio() -> Studio { Studio(disk: store, root: folder, credentials: false) }
    func testRegistry() throws {
        let b = ProjectBook.starter()
        try b.validate()
        XCTAssertEqual(b.projects.map(\.name), ["Studio"])
        XCTAssertEqual(Set(b.projects.map { $0.results(in: folder).root }).count, b.projects.count)
        for p in b.projects {
            XCTAssertNil(p.sourcePath)
            XCTAssertNil(p.sourceFolder)
            XCTAssertTrue(p.recipes.isEmpty)
            XCTAssertEqual(p.draft, Draft())
            XCTAssertEqual(p.direction, Direction())
        }
    }
    @MainActor func testDraftIsolationAndRestart() async throws {
        try store.save(.testWorkspace())
        let s = studio()
        let a = s.book.projects[1]
        let b = s.book.projects[2]
        s.switchProject(a.id)
        s.selectedType = "scroll"
        s.plan.prompt = "달빛"
        s.plan.quality = .max
        s.count = 3
        let file = folder.appendingPathComponent("a.png")
        try png.write(to: file)
        s.add([file])
        XCTAssertEqual(s.refs.count, 1)
        XCTAssertTrue(s.rendered.prompt.contains("test-style-a"))
        XCTAssertFalse(s.rendered.prompt.contains("test-style-b"))
        try s.saveRecipe("달이 있는 장면")
        XCTAssertThrowsError(try s.saveRecipe("달이 있는 장면"))
        s.switchProject(b.id)
        XCTAssertEqual(s.refs.count, 0)
        XCTAssertEqual(s.plan.prompt, "")
        XCTAssertEqual(s.count, 1)
        XCTAssertTrue(s.project.recipes.isEmpty)
        s.plan.prompt = "엽서"
        XCTAssertFalse(s.rendered.prompt.contains("달빛"))
        let reboot = studio()
        XCTAssertEqual(reboot.project.id, b.id)
        XCTAssertEqual(reboot.plan.prompt, "엽서")
        reboot.switchProject(a.id)
        XCTAssertEqual(reboot.refs.first?.url, file)
        XCTAssertEqual(reboot.count, 3)
        XCTAssertEqual(reboot.plan.quality, .max)
        XCTAssertEqual(reboot.selectedType, "scroll")
        reboot.useDirection = false
        XCTAssertTrue(reboot.rendered.prompt.contains("무한 반복"))
        reboot.selectedType = ""
        XCTAssertEqual(reboot.rendered.prompt, "달빛")
        reboot.detach(file)
        reboot.plan.prompt = "다른"
        reboot.apply(try XCTUnwrap(reboot.project.recipes.first))
        XCTAssertTrue(reboot.useDirection)
        XCTAssertEqual(reboot.selectedType, "scroll")
        XCTAssertEqual(reboot.refs.count, 1)
        XCTAssertEqual(reboot.plan.prompt, "달빛")
        var changed = png
        changed.append(1)
        try changed.write(to: file)
        let after = studio()
        XCTAssertEqual(after.unavailable.count, 1)
        XCTAssertTrue(after.refs.isEmpty)
        after.detach(file)
        XCTAssertTrue(after.project.draft.files.isEmpty)
        XCTAssertNil(after.saveIssue)
    }
    @MainActor func testArchiveAndGlobalLimit() async throws {
        let legacy = Library(root: folder)
        let result = Rendered(png: png, cost: 0.1)
        let item = try legacy.save(result, plan: Plan(prompt: "이전 그림"), refs: 0)
        let s = studio()
        XCTAssertEqual(s.entries.first?.id, item.id)
        try s.editProject(id: nil, name: "앱/새 장면", art: .night, direction: Direction(style: "구름"), kind: .app)
        let project = s.project
        XCTAssertTrue(s.entries.isEmpty)
        XCTAssertEqual(s.project.kind, .app)
        let location = s.library.root
        s.plan.prompt = "하늘"
        let generated = try s.library.save(result, plan: s.rendered, refs: 0, original: s.project.draft)
        try s.editProject(id: project.id, name: "다른 이름", art: .coral, direction: Direction(style: "비"))
        XCTAssertEqual(location, s.library.root)
        s.archive()
        XCTAssertEqual(s.entries.first?.id, item.id)
        XCTAssertEqual(s.spent, 0.2, accuracy: 1e-8)
        s.switchProject(project.id)
        XCTAssertFalse(s.project.hidden)
        XCTAssertEqual(s.entries.count, 1)
        s.reuse(generated)
        XCTAssertEqual(s.rendered, generated.plan)
        XCTAssertFalse(s.useDirection)
        XCTAssertEqual(s.projectCost, 0.1, accuracy: 1e-8)
        s.busy = true
        s.switchProject(Project.generalID)
        s.plan.prompt = "다른 작업"
        XCTAssertEqual(s.project.id, project.id)
        XCTAssertEqual(s.rendered, generated.plan)
    }
    @MainActor func testBrokenSettingsPreserved() async throws {
        let bytes = Data("broken".utf8)
        try bytes.write(to: store.file)
        let s = studio()
        XCTAssertNotNil(s.saveIssue)
        s.plan.prompt = "바꿈"
        s.persist()
        XCTAssertEqual(try Data(contentsOf: store.file), bytes)
    }
    @MainActor func testArtworkRequestParity() async throws {
        try store.save(.testWorkspace())
        let s = studio()
        s.switchProject(s.book.projects[1].id)
        var profile = s.project.profile
        profile.direction.notes = "local only"
        try s.saveProfile(profile)
        XCTAssertEqual(s.selectedType, "")
        s.plan.prompt = "원본의 옷과 색 보존"
        s.count = 2
        for mode in s.project.workTypes.map(\.id) + [""] {
            s.selectedType = mode
            let plan = s.rendered
            XCTAssertEqual(s.plan.prompt, "원본의 옷과 색 보존")
            XCTAssertEqual(s.count, 2)
            XCTAssertFalse(plan.prompt.contains(s.project.direction.notes))
            XCTAssertEqual(plan.prompt.contains("정투영"), mode == "turnaround")
            XCTAssertEqual(plan.prompt.contains("무한 반복"), ["ground", "scroll"].contains(mode))
            XCTAssertEqual(plan.prompt.contains("[출력 구도]"), mode == "ground")
            let request = try ImagesAPI.request(plan, refs: [], key: "unit-only")
            let fields = try JSONDecoder().decode([String: String].self, from: XCTUnwrap(request.httpBody))
            XCTAssertEqual(fields["prompt"], plan.prompt)
            XCTAssertEqual(fields["size"], plan.format.request.rawValue)
            XCTAssertEqual(fields["quality"], plan.quality.rawValue)
            XCTAssertEqual(fields["model"], plan.model.rawValue)
        }
        s.selectedType = "turnaround"
        let url = folder.appendingPathComponent("private-ref.png")
        try png.write(to: url)
        s.add([url])
        let edit = try ImagesAPI.request(s.rendered, refs: s.refs, key: "unit-only")
        let body = String(decoding: try XCTUnwrap(edit.httpBody), as: UTF8.self)
        XCTAssertTrue(body.contains(s.rendered.prompt))
        XCTAssertFalse(body.contains(url.lastPathComponent))
        s.switchProject(s.book.projects[2].id)
        XCTAssertTrue(s.rendered.prompt.contains("test-style-b"))
        XCTAssertFalse(s.rendered.prompt.contains("정투영"))
        XCTAssertTrue(s.refs.isEmpty)
    }

    @MainActor func testFolderLinkIsOptInAndCanBeRemoved() async throws {
        let s = studio()
        try s.editProject(id: nil, name: "Work", art: .coral, direction: Direction(), sourcePath: folder.path)
        let reopened = studio()
        XCTAssertEqual(reopened.project.sourceFolder?.path, folder.path)
        XCTAssertFalse(reopened.rendered.prompt.contains(folder.path))
        try reopened.editProject(
            id: reopened.project.id, name: "Work", art: .night, direction: Direction(), sourcePath: nil)
        XCTAssertNil(studio().project.sourcePath)
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.path))
    }

    @MainActor func testFreshWorkspace() async throws {
        let s = studio()
        XCTAssertFalse(s.exhausted)
        XCTAssertFalse(s.hasKey)
        XCTAssertEqual(s.spent, 0)
        XCTAssertTrue(s.entries.isEmpty)
        XCTAssertEqual(s.project.name, "Studio")
        XCTAssertEqual(s.book.active, Project.generalID)
        XCTAssertEqual(s.project.kind, .general)
        XCTAssertEqual(s.rendered.prompt, "")
        XCTAssertNil(s.activeType)
        XCTAssertEqual(
            try FileManager.default.contentsOfDirectory(atPath: store.profilesFolder.path), ["General.json"])
        XCTAssertEqual(studio().book, s.book)
        XCTAssertEqual(ProjectStore.standard.file.deletingLastPathComponent().lastPathComponent, "Inkframe Public")
        XCTAssertEqual(PublicWorkspace.directory(.picturesDirectory).lastPathComponent, "Inkframe Public")
        XCTAssertEqual(PublicWorkspace.id, "org.inkframe.public")
    }
}
