import XCTest

@testable import InkframePublic

final class CreditStatusTests: XCTestCase {
    private var folder: URL!
    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: folder) }
    @MainActor private func start() -> Studio {
        Studio(
            disk: ProjectStore(file: folder.appendingPathComponent("projects.json")), root: folder,
            credentials: false)
    }
    @MainActor func testProviderExhaustionPersistsUntilExplicitReset() async throws {
        let s = start()
        let data = Data(#"{"error":{"code":"credit_balance_exhausted","message":"private"}}"#.utf8)
        do {
            try ImagesAPI.check(429, data)
            XCTFail("expected API rejection")
        } catch { s.recordFailure(error) }
        XCTAssertEqual(s.spendBlock, .exhausted)
        XCTAssertFalse(s.fits)
        XCTAssertFalse(s.failure!.contains("private"))
        try s.editProject(id: nil, name: "New", art: .night, direction: Direction(), kind: .app)
        XCTAssertEqual(s.spendBlock, .exhausted)
        let restarted = start()
        XCTAssertEqual(restarted.spendBlock, .exhausted)
        try restarted.clearExhaustion()
        XCTAssertNil(start().spendBlock)
        XCTAssertTrue(restarted.entries.isEmpty)
    }

    @MainActor func testOldEstimatesAreNeitherReadNorRewritten() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let marker = Data("legacy".utf8)
        let records = ["credit.json", "credit-protection.json"].map { folder.appendingPathComponent($0) }
        for file in records { try marker.write(to: file) }
        let s = start()
        XCTAssertNil(s.spendBlock)
        XCTAssertEqual(s.batchAllowance, s.limit)
        for file in records { XCTAssertEqual(try Data(contentsOf: file), marker) }
    }

    @MainActor func testSingleAndEditHonorKeyBudgetAndExhaustion() async throws {
        let s = start()
        s.plan.prompt = "Moonlight"
        var sent = 0
        let send: (Plan, ReferenceUpload) async throws -> Rendered = { _, _ in
            sent += 1
            throw URLError(.timedOut)
        }
        await s.executeGeneration(send: send)
        XCTAssertEqual(sent, 0, "No send without a key")
        s.applyCredential("fixture", source: "test")
        await s.executeGeneration(send: send)
        XCTAssertEqual(sent, 1)
        let url = folder.appendingPathComponent("ref.png")
        try XCTUnwrap(Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=")).write(to: url)
        s.add([url])
        XCTAssertEqual(s.refs.count, 1)
        s.limit = 0.001
        await s.executeGeneration(send: send)
        XCTAssertEqual(sent, 1)
        XCTAssertEqual(s.spendBlock, .budget)
        s.limit = 5
        await s.executeGeneration(send: send)
        XCTAssertEqual(sent, 2, "A valid edit reaches the sender exactly once")
        s.recordFailure(ExhaustedCredit())
        await s.executeGeneration(send: send)
        XCTAssertEqual(sent, 2, "Exhausted credits must block edits")
        XCTAssertEqual(s.spendBlock, .exhausted)
    }

    @MainActor func testUnreportedCostOrLowMonthlyBudgetStopsNextSend() async throws {
        for cost in [0.48, nil] as [Double?] {
            let isolated = folder.appendingPathComponent(UUID().uuidString)
            let s = Studio(disk: ProjectStore(file: isolated.appendingPathComponent("projects.json")),
                           root: isolated, credentials: false)
            s.applyCredential("fixture", source: "test")
            s.limit = 0.5
            s.plan.prompt = "Trees"
            s.count = 2
            var sent = 0
            await s.executeGeneration { _, _ in
                sent += 1
                return Rendered(png: Data(), cost: cost)
            }
            XCTAssertEqual(sent, 1)
            XCTAssertEqual(s.entries.count, 1)
            XCTAssertTrue(s.failure?.contains(cost == nil ? "실제 사용량" : "월 예산") == true)
        }
    }
    @MainActor func testOtherErrorsDoNotMisreportExhaustion() async throws {
        let s = start()
        for (status, code) in [
            (429, "rate_limit_exceeded"), (429, "insufficient_quota"), (402, ""), (500, "server_error"),
        ] {
            let response = Data("{\"error\":{\"code\":\"\(code)\"}}".utf8)
            do {
                try ImagesAPI.check(status, response)
                XCTFail("should reject")
            } catch { s.recordFailure(error) }
            XCTAssertFalse(s.failure?.contains("소진") == true)
            XCTAssertFalse(s.exhausted)
        }
        XCTAssertFalse(start().exhausted)
    }
    func testServerSpendingCapIsNotARateLimit() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for code in ["api_key_spend_limit_exceeded", "project_spend_limit_exceeded", "organization_spend_limit_exceeded"] {
            let data = try JSONSerialization.data(withJSONObject: ["error": ["code": code]])
            XCTAssertThrowsError(try ImagesAPI.check(429, data)) {
                XCTAssertTrue($0.localizedDescription.contains("지출 한도"))
            }
        }
    }
}
