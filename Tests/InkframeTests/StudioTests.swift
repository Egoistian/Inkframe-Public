import AppKit
import XCTest
import ImageIO
import UniformTypeIdentifiers

@testable import InkframePublic

final class StudioTests: XCTestCase {
    let png = Data(
        base64Encoded:
            "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=")!
    var folder: URL!
    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: folder) }
    func testPrices() {
        XCTAssertEqual(Quality.allCases.map { $0.tokens(.square) }, [824, 1449, 1756, 3122, 7024])
        XCTAssertEqual(Quality.high.tokens(.tall), Quality.high.tokens(.wide))
        XCTAssertEqual(Plan().outputUSD, 0.05268, accuracy: 1e-9)
        XCTAssertTrue(Spending.allow(spent: 4.9, estimate: 0.1, cap: 5))
        XCTAssertFalse(Spending.allow(spent: 4.99, estimate: 0.04, cap: 5))
    }
    func testGeneration() throws {
        let p = Plan(prompt: "달과 숲", model: .flare, format: .wide, quality: .high)
        let r = try ImagesAPI.request(p, refs: [], key: "unit-only")
        XCTAssertEqual(r.url?.absoluteString, "https://api.openai.com/v1/images/generations")
        let obj = try JSONDecoder().decode([String: String].self, from: r.httpBody!)
        XCTAssertEqual(r.value(forHTTPHeaderField: "Authorization"), "Bearer unit-only")
        XCTAssertEqual(obj["model"], "gpt-image-2.6-flare")
        XCTAssertEqual(obj["prompt"], p.prompt)
        XCTAssertEqual(obj["quality"], "high")
        XCTAssertEqual(obj["size"], "1536x1024")
        XCTAssertEqual(obj["output_format"], "png")
        XCTAssertFalse(obj.values.contains("unit-only"))
    }
    func testEdit() throws {
        let url = folder.appendingPathComponent("private-filename.png")
        try png.write(to: url)
        let ref = try Reference(url)
        let p = Plan(prompt: "수채화", model: .sunburst)
        let r = try ImagesAPI.request(p, refs: [ref, ref], key: "unit-only")
        XCTAssertEqual(r.url?.absoluteString, "https://api.openai.com/v1/images/edits")
        XCTAssertEqual(r.value(forHTTPHeaderField: "Authorization"), "Bearer unit-only")
        let body = String(decoding: r.httpBody!, as: UTF8.self)
        XCTAssertEqual(body.components(separatedBy: "name=\"image[]\"").count, 3)
        XCTAssertFalse(body.contains("private-filename"))
        XCTAssertTrue(body.contains("gpt-image-2.6-sunburst"))
        XCTAssertTrue(body.contains("수채화"))
        XCTAssertThrowsError(try ImagesAPI.request(p, refs: Array(repeating: ref, count: 5), key: "unit-only"))
    }
    func testUploadStripsLocationAndAuthorButPreservesLocalBytes() throws {
        let source = try XCTUnwrap(CGImageSourceCreateWithData(png as CFData, nil))
        let pixels = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        for type in [UTType.jpeg, .png] {
            // Reuse the existing one-pixel fixture with synthetic metadata, entirely offline.
            let marked = NSMutableData()
            let writer = try XCTUnwrap(CGImageDestinationCreateWithData(marked, type.identifier as CFString, 1, nil))
            let metadata: [CFString: Any] = [
                kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 1.25, kCGImagePropertyGPSLatitudeRef: "N",
                    kCGImagePropertyGPSLongitude: 2.5, kCGImagePropertyGPSLongitudeRef: "E"],
                kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFArtist: "TestAuthorMarker"],
                kCGImagePropertyPNGDictionary: [kCGImagePropertyPNGAuthor: "TestAuthorMarker"],
            ]
            CGImageDestinationAddImage(writer, pixels, metadata as CFDictionary)
            XCTAssertTrue(CGImageDestinationFinalize(writer))
            let original = marked as Data
            let marker = Data("TestAuthorMarker".utf8)
            XCTAssertNotNil(original.range(of: marker))
            let url = folder.appendingPathComponent("test-author." + type.preferredFilenameExtension!)
            try original.write(to: url)
            let ref = try Reference(url)
            let prepared = try XCTUnwrap(ReferenceUpload([ref]).files.first)
            let request = try ImagesAPI.request(Plan(prompt: "test"), refs: [ref], key: "unit-only")
            let body = try XCTUnwrap(request.httpBody)
            XCTAssertNil(body.range(of: marker))
            XCTAssertNil(body.range(of: original))
            XCTAssertNotNil(body.range(of: prepared.data))
            XCTAssertEqual(try Data(contentsOf: url), original)
            XCTAssertEqual(try SourceFile(ref).resolve().bytes, original)
            let clean = try XCTUnwrap(CGImageSourceCreateWithData(prepared.data as CFData, nil))
            XCTAssertEqual(CGImageSourceGetType(clean) as String?, type.identifier)
            let props = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(clean, 0, nil) as? [CFString: Any])
            XCTAssertNil(props[kCGImagePropertyGPSDictionary])
            XCTAssertEqual(props[kCGImagePropertyPixelWidth] as? Int, 1)
            if type == .jpeg {
                let before = try XCTUnwrap(CGImageSourceCreateWithData(original as CFData, nil))
                let info = CGImageSourceCopyPropertiesAtIndex(before, 0, nil) as? [CFString: Any]
                XCTAssertNotNil(info?[kCGImagePropertyGPSDictionary])
            }
        }
    }
    func testStillWebPBecomesPNGForUpload() throws {
        let bytes = try XCTUnwrap(Data(base64Encoded: "UklGRiIAAABXRUJQVlA4IBYAAAAwAQCdASoBAAEADsD+JaQAA3AAAAAA"))
        let url = folder.appendingPathComponent("ref.webp")
        try bytes.write(to: url)
        let file = try XCTUnwrap(ReferenceUpload([Reference(url)]).files.first)
        XCTAssertEqual(file.mime, "image/png")
        XCTAssertEqual(file.filenameExtension, "png")
        let source = try XCTUnwrap(CGImageSourceCreateWithData(file.data as CFData, nil))
        XCTAssertEqual(CGImageSourceGetType(source) as String?, UTType.png.identifier)
        XCTAssertEqual(try Data(contentsOf: url), bytes)
    }
    func testInvalidInputsAndErrors() {
        XCTAssertThrowsError(try ImagesAPI.request(Plan(), refs: [], key: "unit-only"))
        XCTAssertThrowsError(try ImagesAPI.request(Plan(prompt: "x"), refs: [], key: ""))
        XCTAssertThrowsError(try ImagesAPI.decode(Data(#"{"data":[{"b64_json":"SGVsbG8="}]}"#.utf8)))
        for code in [400, 401, 403, 429, 503] {
            XCTAssertThrowsError(try ImagesAPI.check(code, Data(#"{"error":{"message":"unit-only"}}"#.utf8))) {
                XCTAssertFalse($0.localizedDescription.contains("unit-only"))
            }
        }
    }
    func testSuccessAndHistory() throws {
        let json =
            #"{"data":[{"b64_json":"\#(png.base64EncodedString())"}],"usage":{"output_tokens":1756,"input_tokens_details":{"text_tokens":500,"image_tokens":1000}}}"#
        let result = try ImagesAPI.decode(Data(json.utf8))
        XCTAssertEqual(result.cost!, 0.06318, accuracy: 1e-9)
        let lib = Library(root: folder)
        let p = Plan(prompt: "봄")
        let item = try lib.save(result, plan: p, refs: 1)
        let second = try lib.save(result, plan: p, refs: 1)
        XCTAssertNotEqual(item.id, second.id)
        XCTAssertEqual(lib.read().count, 2)
        XCTAssertEqual(try Data(contentsOf: item.image(folder)), png)
        XCTAssertEqual(lib.read().first?.plan.prompt, "봄")
    }
}
