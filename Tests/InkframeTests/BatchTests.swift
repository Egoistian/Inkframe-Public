import AppKit
import XCTest

@testable import InkframePublic

final class BatchTests: XCTestCase {
    var temp: URL!
    var disk: ProjectStore!
    override func setUpWithError() throws {
        temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        disk = ProjectStore(file: temp.appendingPathComponent("projects.json"))
        try disk.save(.starter())
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: temp) }
    @MainActor func make() -> Studio {
        Studio(disk: disk, root: temp.appendingPathComponent("img"), credentials: false)
    }
    func file(_ project: String, ids: [String] = ["hills", "path"]) -> BatchFile {
        BatchFile(
            version: 1, project: project, name: "수로",
            jobs: ids.map {
                BatchFile.Job(
                    id: $0, title: $0, typeID: nil, prompt: "수로 " + $0, format: .square, refs: [], model: .sunburst,
                    quality: .max, transparent: true, common: false)
            })
    }
    func png() throws -> Data {
        let rgb = try XCTUnwrap(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        return try XCTUnwrap(rgb.representation(using: .png, properties: [:]))
    }
    @MainActor func testStopThenReopen() async throws {
        let s = make()
        let list = file(s.project.name)
        let batch = try list.prepare(book: s.book, disk: disk, library: s.library)
        let old = s.project.draft
        let data = try png()
        var sent = [String]()
        try await s.executeBatch(batch) { plan, _ in
            sent.append(plan.prompt)
            s.stop = true
            return Rendered(png: data, cost: 0.12)
        }
        XCTAssertEqual(s.entries.count, 1)
        XCTAssertFalse(s.busy)
        XCTAssertEqual(s.project.draft, old)
        let resumed = make()
        let next = try list.prepare(book: resumed.book, disk: disk, library: resumed.library)
        XCTAssertEqual(next.jobs.map(\.id), ["path"])
        try await resumed.executeBatch(next) { plan, _ in
            sent.append(plan.prompt)
            return Rendered(png: data, cost: 0.12)
        }
        XCTAssertEqual(sent, ["수로 hills", "수로 path"])
        XCTAssertEqual(resumed.spent, 0.24, accuracy: 0.00001)
        XCTAssertEqual(try list.prepare(book: resumed.book, disk: disk, library: resumed.library).jobs.count, 0)
        try FileManager.default.removeItem(at: resumed.entries[0].image(resumed.library.root))
        XCTAssertThrowsError(try list.prepare(book: resumed.book, disk: disk, library: resumed.library))
    }
    @MainActor func testBudgetCheckedAfterEveryImage() async throws {
        let s = make()
        let batch = try file(s.project.name).prepare(book: s.book, disk: disk, library: s.library)
        let data = try png()
        s.limit = 0.32
        try await s.executeBatch(batch) { _, _ in Rendered(png: data, cost: 0.19) }
        XCTAssertEqual(s.entries.count, 1)
        XCTAssertLessThan(s.batchAllowance, batch.jobs[1].estimate)
        XCTAssertTrue(s.batchStatus.contains("월 예산"))
        XCTAssertEqual(batch.prefixCount(limit: batch.jobs[0].estimate), 1)
        XCTAssertFalse(Spending.allow(spent: 5 - 0.01, estimate: batch.jobs[0].estimate, cap: 5))
    }
    @MainActor func testUncertainRequestDoesNotRetry() async throws {
        let s = make()
        let list = file(s.project.name)
        let batch = try list.prepare(book: s.book, disk: disk, library: s.library)
        do {
            try await s.executeBatch(batch) { _, _ in throw URLError(.timedOut) }
            XCTFail("timeout")
        } catch { XCTAssertTrue(error is URLError) }
        XCTAssertEqual(s.entries.count, 0)
        XCTAssertThrowsError(try list.prepare(book: s.book, disk: disk, library: s.library))
        XCTAssertThrowsError(try BatchHistory(library: s.library).claim(batch.jobs[0]))
        XCTAssertFalse(s.busy)
    }
    @MainActor func testValidationAndProfileChanges() async throws {
        let s = make()
        XCTAssertThrowsError(try file("다른 게임").prepare(book: s.book, disk: disk, library: s.library))
        XCTAssertThrowsError(
            try file(s.project.name, ids: ["a", "A"]).prepare(book: s.book, disk: disk, library: s.library))
        var bad = file(s.project.name).jobs[0]
        bad.expectedPromptHash = "wrong"
        XCTAssertThrowsError(
            try BatchFile(version: 1, project: s.project.name, name: "x", jobs: [bad]).prepare(
                book: s.book, disk: disk, library: s.library))
        let batch = try file(s.project.name).prepare(book: s.book, disk: disk, library: s.library)
        var config = s.project.profile
        config.direction.style = "changed"
        try disk.writeProfile(config, for: s.project)
        do {
            try await s.executeBatch(batch) { _, _ in
                XCTFail("unexpected send")
                throw Problem("unexpected")
            }
            XCTFail("must reject")
        } catch { XCTAssertTrue(error.localizedDescription.contains("변경")) }
    }

    @MainActor func testBatchCanBeInspectedInBlankWorkspace() async throws {
        let s = make()
        let url = temp.appendingPathComponent("batch.json")
        let input = file(s.project.name)
        try JSONEncoder().encode(input).write(to: url)
        let batch = try BatchFile.read(url)
        let preview = try batch.prepare(book: s.book, disk: disk, library: s.library)
        XCTAssertEqual(preview.jobs.map(\.id), input.jobs.map(\.id))
        XCTAssertTrue(preview.references.isEmpty)
        XCTAssertEqual(preview.jobs[0].plan.format, input.jobs[0].format)
        XCTAssertEqual(preview.jobs[0].plan.prompt, input.jobs[0].prompt)
        XCTAssertFalse(s.hasKey)
        XCTAssertEqual(s.batchAllowance, s.limit)
        XCTAssertFalse(FileManager.default.fileExists(atPath: s.library.root.path))
    }

    @MainActor func testReferencesStayUnderTheLinkedFolder() async throws {
        let s = make()
        let folder = temp.appendingPathComponent("assets", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let bytes = try png()
        try bytes.write(to: folder.appendingPathComponent("ref.png"))
        try bytes.write(to: temp.appendingPathComponent("outside.png"))
        try FileManager.default.createSymbolicLink(
            at: folder.appendingPathComponent("link.png"),
            withDestinationURL: temp.appendingPathComponent("outside.png"))
        func prepare(_ path: String) throws -> PreparedBatch {
            let job = BatchFile.Job(
                id: "test", title: "Ref", typeID: nil, prompt: "Hills", format: .square,
                refs: [path], model: .flare, quality: .high, transparent: false, common: false)
            return try BatchFile(version: 1, project: s.project.name, name: "Refs", jobs: [job])
                .prepare(book: s.book, disk: disk, library: s.library)
        }
        XCTAssertThrowsError(try prepare("ref.png"))
        try s.editProject(
            id: s.project.id, name: s.project.name, art: s.project.art,
            direction: s.project.direction, sourcePath: folder.path)
        let item = try XCTUnwrap(prepare("ref.png").jobs.first)
        XCTAssertEqual(try item.resolve().first?.bytes, bytes)
        for path in ["../outside.png", "link.png", temp.appendingPathComponent("outside.png").path] {
            XCTAssertThrowsError(try prepare(path))
        }
        try (bytes + Data([0])).write(to: folder.appendingPathComponent("ref.png"))
        XCTAssertThrowsError(try item.resolve())

        // A header can pass file selection even if its pixel data cannot be decoded.
        try bytes.prefix(bytes.count / 2).write(to: folder.appendingPathComponent("ref.png"))
        let broken = try prepare("ref.png")
        do {
            try await s.executeBatch(broken) { _, _ in
                XCTFail("a corrupt reference must not reach the sender")
                throw Problem("unexpected send")
            }
            XCTFail("incomplete reference accepted")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("메타데이터"))
        }
        XCTAssertFalse(try BatchHistory(library: s.library).finished(broken.jobs[0]))
    }
}

extension BatchTests {
    @MainActor func testBatchBlocksBeforeClaimWhenInitialBudgetIsTooLow() async throws {
        let s = make()
        let list = file(s.project.name)
        let batch = try list.prepare(book: s.book, disk: disk, library: s.library)
        s.limit = 0.001
        XCTAssertEqual(batch.prefixCount(limit: s.batchAllowance), 0)
        try await s.executeBatch(batch) { _, _ in
            XCTFail("must not send or claim over budget")
            throw URLError(.timedOut)
        }
        XCTAssertTrue(s.batchStatus.contains("월 예산"))
        XCTAssertFalse(try BatchHistory(library: s.library).finished(batch.jobs[0]))
        XCTAssertFalse(s.busy)
    }

    @MainActor func testBatchStopsOnActualExhaustion() async throws {
        let s = make()
        let batch = try file(s.project.name).prepare(book: s.book, disk: disk, library: s.library)
        s.recordFailure(ExhaustedCredit())
        XCTAssertEqual(s.batchAllowance, 0)
        try await s.executeBatch(batch) { _, _ in
            XCTFail("no network operation after exhaustion")
            throw URLError(.timedOut)
        }
        XCTAssertEqual(s.entries.count, 0)
        XCTAssertTrue(s.batchStatus.contains("소진"))
    }
}
