import AppKit
import XCTest

@testable import InkframePublic

final class OutputTests: XCTestCase {
    var folder: URL!
    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: folder) }
    func testDirectAndCustomSizes() throws {
        XCTAssertNil(Format(width: -10, height: 2))
        XCTAssertNil(Format(width: 3840, height: 3840))
        XCTAssertEqual(Format.terrain.request.rawValue, "3072x1024")
        XCTAssertEqual(Format.terrain.crop, CGRect(x: 0, y: 512, width: 3072, height: 512))
        for w in [1, 16, 177, 512, 640, 900, 1024, 1200, 1536, 2172, 2560, 3072, 3840] {
            for h in [1, 16, 256, 384, 628, 724, 887, 1024, 1440, 1920, 2160, 3800] {
                guard let f = Format(width: w, height: h) else { continue }
                let r = f.request
                XCTAssertEqual(r.width % 16, 0)
                XCTAssertEqual(r.height % 16, 0)
                XCTAssertLessThanOrEqual(max(r.width, r.height), 3 * min(r.width, r.height))
                XCTAssertTrue((655360...8_294_400).contains(r.width * r.height))
                XCTAssertTrue(CGRect(x: 0, y: 0, width: r.width, height: r.height).contains(f.crop))
                XCTAssertEqual(try JSONDecoder().decode(Format.self, from: JSONEncoder().encode(f)), f)
            }
        }
    }
    func testLowerBandAndOriginal() throws {
        let ctx = try XCTUnwrap(
            CGContext(
                data: nil, width: 3072, height: 1024, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.clear(CGRect(x: 0, y: 0, width: 3072, height: 1024))
        ctx.setFillColor(CGColor(red: 0, green: 1, blue: 0, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 3072, height: 164))
        let data = try XCTUnwrap(
            NSBitmapImageRep(cgImage: try XCTUnwrap(ctx.makeImage())).representation(using: .png, properties: [:]))
        let library = Library(root: folder)
        let entry = try library.save(
            Rendered(png: data, cost: 0.01), plan: Plan(prompt: "지형", format: .terrain), refs: 0)
        let exported = try XCTUnwrap(NSBitmapImageRep(data: try Data(contentsOf: entry.image(folder))))
        XCTAssertEqual(exported.pixelsWide, 3072)
        XCTAssertEqual(exported.pixelsHigh, 512)
        XCTAssertEqual(exported.colorAt(x: 10, y: 347)?.alphaComponent, 0)
        XCTAssertEqual(exported.colorAt(x: 10, y: 348)?.alphaComponent, 1)
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent(entry.id + "-original.png")), data)
        XCTAssertEqual(library.read().count, 1)
    }
    @MainActor func testCustomPresetAndGroundRequest() async throws {
        let disk = ProjectStore(file: folder.appendingPathComponent("projects.json"))
        var book = ProjectBook.testWorkspace()
        book.active = book.projects[1].id
        var cfg = book.current.profile
        cfg.types[1].format = .wide
        book.current.types = cfg.types
        cfg.types[0].apply(to: &book.current.draft)
        try disk.save(book)
        try disk.writeProfile(cfg, for: book.current)
        let s = Studio(disk: disk, root: folder, credentials: false)
        XCTAssertEqual(s.plan.format, .sheet)
        XCTAssertEqual(s.project.workTypes[1].format, .wide)
        s.selectedType = "ground"
        s.plan.prompt = "이끼"
        let plan = s.rendered
        let req = try ImagesAPI.request(plan, refs: [], key: "unit-only")
        let fields = try JSONDecoder().decode([String: String].self, from: XCTUnwrap(req.httpBody))
        XCTAssertEqual(fields["size"], "3072x1024")
        XCTAssertEqual(fields["background"], "transparent")
        XCTAssertTrue(plan.prompt.contains("맨 아래 3072 × 512"))
        XCTAssertEqual(fields["prompt"], plan.prompt)
        let custom = try XCTUnwrap(Format(width: 2172, height: 724))
        s.plan.format = custom
        XCTAssertEqual(s.rendered.format.request.rawValue, "2176x736")
        XCTAssertEqual(try disk.load().current.draft.plan.format, custom)
    }
    @MainActor func testMonthlyBudgetAcrossProjects() async throws {
        let disk = ProjectStore(file: folder.appendingPathComponent("projects.json"))
        let book = ProjectBook.testWorkspace()
        try disk.save(book)
        let library = book.projects[2].results(in: folder)
        _ = try library.save(Rendered(png: Data(), cost: 0.99), plan: Plan(prompt: "샘플"), refs: 0)
        let s = Studio(disk: disk, root: folder, credentials: false)
        s.limit = 1
        XCTAssertEqual(s.spent, 0.99, accuracy: 0.000001)
        XCTAssertEqual(s.batchAllowance, 0.01, accuracy: 0.000001)
        XCTAssertEqual(s.spendBlock, .budget)
        s.limit = 2
        XCTAssertTrue(s.fits)
    }
}
