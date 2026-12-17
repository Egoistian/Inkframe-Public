import XCTest

@testable import InkframePublic

final class AgentDraftTests: XCTestCase {
    let png = Data(
        base64Encoded:
            "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=")!
    var disk: ProjectStore!
    var book: ProjectBook!
    var folder: URL!
    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        disk = ProjectStore(file: folder.appendingPathComponent("projects.json"))
        book = ProjectBook.testWorkspace()
        for game in book.projects { try disk.prepareProfile(game) }
        try disk.save(book)
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: folder) }
    func testExactPreviewAndRestorableDraft() throws {
        let g = book.projects[1]
        book.projects[1].draft.plan.prompt = "원래 쓰던 작업"
        book.projects[1].draft.count = 7
        let before = book.projects[1].draft
        let input = AgentInput(projectID: g.id, typeID: "ground", prompt: "풀밭", count: 1)
        let packet = try input.prepare(book: book, disk: disk)
        XCTAssertEqual(packet.apiSize.rawValue, "3072x1024")
        XCTAssertEqual(packet.finalPlan.format, .terrain)
        XCTAssertEqual(book.projects[1].draft, before)
        XCTAssertFalse(packet.finalPlan.prompt.contains("원래 쓰던 작업"))
        XCTAssertEqual(packet.draft.count, 1)
        let restoreTitle = try packet.apply(to: &book, disk: disk)
        XCTAssertNotNil(restoreTitle)
        XCTAssertEqual(book.active, g.id)
        XCTAssertEqual(book.current.recipes.last?.draft, before)
        XCTAssertEqual(book.current.composed(book.current.draft), packet.finalPlan)
        XCTAssertNil(try packet.apply(to: &book, disk: disk))
        XCTAssertEqual(book.current.recipes.count, 1)
        XCTAssertTrue(book.projects[2].recipes.isEmpty)
    }
    func testProfileDriftAndBadDraft() throws {
        let g = book.projects[2]
        let input = AgentInput(projectID: g.id, typeID: "icon", prompt: "하늘", count: 1)
        let packet = try input.prepare(book: book, disk: disk)
        var config = g.profile
        config.direction.style = "바뀐 그림체"
        try disk.writeProfile(config, for: g)
        let original = book!
        XCTAssertThrowsError(try packet.apply(to: &book, disk: disk))
        XCTAssertEqual(book, original)
        XCTAssertThrowsError(
            try AgentInput(projectID: g.id, typeID: "turnaround", prompt: "x", count: 1).prepare(
                book: book, disk: disk))
        XCTAssertThrowsError(
            try AgentInput(projectID: g.id, typeID: nil, prompt: "", count: 1).prepare(book: book, disk: disk))
        XCTAssertThrowsError(
            try AgentInput(projectID: g.id, typeID: nil, prompt: "x", count: 21).prepare(book: book, disk: disk))
    }
    func testPacketPermissionsAndReferences() throws {
        let file = folder.appendingPathComponent("ref.png")
        try png.write(to: file)
        let input = AgentInput(
            projectID: book.projects[1].id, typeID: "turnaround", prompt: "얼굴 보존", count: 1, refs: [file.path],
            format: .sheet, common: false)
        let packet = try input.prepare(book: book, disk: disk)
        let data = try JSONEncoder().encode(packet)
        let name = UUID().uuidString + ".inkframepublic"
        try FileManager.default.createDirectory(at: disk.inbox, withIntermediateDirectories: true)
        let ticket = disk.inbox.appendingPathComponent(name)
        try data.write(to: ticket)
        let read = try disk.loadDraft(ticket)
        XCTAssertEqual(try read.verifiedReferences().first?.bytes, png)
        XCTAssertFalse(read.finalPlan.prompt.contains("[그림체]"))
        XCTAssertTrue(read.finalPlan.prompt.contains("삼면도"))
        XCTAssertThrowsError(try disk.loadDraft(folder.appendingPathComponent(name)))
        try (png + Data([3])).write(to: file)
        XCTAssertThrowsError(try read.verifiedReferences())
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(-180)], ofItemAtPath: ticket.path)
        XCTAssertThrowsError(try disk.loadDraft(ticket))
    }
    func testDirectDraftWithoutCreatingAProject() throws {
        var workspace = ProjectBook.starter()
        let id = workspace.active
        let request = AgentInput(projectID: id, typeID: nil, prompt: "A dark blue sky", count: 1)
        let packet = try request.prepare(book: workspace, disk: disk)
        XCTAssertEqual(packet.finalPlan.prompt, request.prompt)
        XCTAssertNil(try packet.apply(to: &workspace, disk: disk))
        XCTAssertEqual(workspace.current.draft, packet.draft)
        XCTAssertEqual(workspace.projects.map(\.id), [Project.generalID])
    }

    func testNewProjectPreviewIsStableAndHasNoSideEffects() throws {
        let initial = book!
        let files = try FileManager.default.contentsOfDirectory(atPath: disk.profilesFolder.path).sorted()
        let request = AgentInput(
            projectID: nil, typeID: "scroll", prompt: "sea", count: 1,
            newProject: AgentProject(name: "  국화  ", kind: .game))
        let first = try request.prepare(book: book, disk: disk)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        XCTAssertEqual(try encoder.encode(first), try encoder.encode(request.prepare(book: book, disk: disk)))
        XCTAssertEqual(first.project, "국화")
        XCTAssertNil(first.projectID)
        XCTAssertEqual(first.finalPlan.format, .panorama)
        XCTAssertEqual(try disk.load(), initial)
        XCTAssertEqual(
            try FileManager.default.contentsOfDirectory(atPath: disk.profilesFolder.path).sorted(), files)
        XCTAssertNil(try disk.commit(first, to: &book))
        let saved = try disk.load()
        XCTAssertEqual(saved, book)
        XCTAssertEqual(saved.projects.dropLast().map(\.id), initial.projects.map(\.id))
        XCTAssertEqual(saved.current.kind, .game)
        XCTAssertEqual(saved.current.draft, first.draft)
        XCTAssertEqual(try disk.readProfile(saved.current), saved.current.profile)
        XCTAssertNil(saved.current.sourcePath)
        XCTAssertThrowsError(try disk.commit(first, to: &book))
        XCTAssertEqual(try disk.load(), saved)
        XCTAssertEqual(book, saved)
    }

    func testEmptyCreationAndFollowUpDraft() throws {
        let request = AgentInput(
            projectID: nil, typeID: nil, prompt: "", count: 1,
            newProject: AgentProject(name: "Work", kind: .app), createOnly: true)
        let packet = try request.prepare(book: book, disk: disk)
        XCTAssertTrue(packet.isEmptyProject)
        XCTAssertNil(try disk.commit(packet, to: &book))
        let project = book.current
        XCTAssertEqual(project.draft, Draft())
        XCTAssertEqual(project.kind, .app)
        let follow = try AgentInput(projectID: project.id, typeID: "icon", prompt: "A leaf", count: 1)
            .prepare(book: book, disk: disk)
        XCTAssertNil(try disk.commit(follow, to: &book))
        XCTAssertEqual(try disk.load().current.draft.typeID, "icon")
        XCTAssertEqual(book.active, project.id)
        XCTAssertEqual(book.projects.filter { $0.name == "Work" }.count, 1)
    }

    func testInvalidAndAmbiguousNewProjectsLeaveRegistryUnchanged() throws {
        book.projects[1].hidden = true
        let original = book!
        for name in ["  ", "A", " b ", "STUDIO", String(repeating: "z", count: 46), "one\ntwo"] {
            let input = AgentInput(
                projectID: nil, typeID: nil, prompt: "test", count: 1,
                newProject: AgentProject(name: name, kind: .design))
            XCTAssertThrowsError(try input.prepare(book: book, disk: disk))
        }
        let proposal = AgentProject(name: "New", kind: .app)
        for input in [
            AgentInput(projectID: nil, typeID: "ground", prompt: "test", count: 1, newProject: proposal),
            AgentInput(projectID: book.active, typeID: nil, prompt: "test", count: 1, newProject: proposal),
            AgentInput(
                projectID: nil, typeID: nil, prompt: "test", count: 1, newProject: proposal, createOnly: true),
            AgentInput(
                projectID: nil, typeID: nil, prompt: "test", count: 1,
                newProject: AgentProject(name: "X", kind: .general)),
        ] { XCTAssertThrowsError(try input.prepare(book: book, disk: disk)) }
        XCTAssertEqual(book, original)
    }

    func testProjectConflictAfterPreview() throws {
        let input = AgentInput(
            projectID: nil, typeID: "poster", prompt: "Bird", count: 1,
            newProject: AgentProject(name: "Work", kind: .design))
        let packet = try input.prepare(book: book, disk: disk)
        var other = book!
        other.projects.append(Project.make("work"))
        try disk.save(other)
        let old = book!
        XCTAssertThrowsError(try disk.commit(packet, to: &book))
        XCTAssertEqual(book, old)
        XCTAssertEqual(try disk.load(), other)
        XCTAssertThrowsError(try disk.commit(packet, to: &other))
    }
}
