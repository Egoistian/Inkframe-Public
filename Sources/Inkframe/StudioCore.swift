import Foundation
import ImageIO
import UniformTypeIdentifiers

struct Problem: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}
enum Quality: String, CaseIterable, Codable {
    case low, medium, high, xhigh, max
    var title: String {
        switch self {
        case .low: return "초안"
        case .medium: return "표준"
        case .high: return "고화질"
        case .xhigh: return "초고화질"
        case .max: return "최고"
        }
    }
    // https://developers.openai.com/api/docs/guides/image-generation/#calculating-costs
    func tokens(_ size: Format) -> Int {
        let (tiles, multiplier): (Double, Double) = {
            switch self {
            case .low: return (16, 4.2)
            case .medium: return (24, 3.3)
            case .high: return (48, 1)
            case .xhigh: return (64, 1)
            case .max: return (96, 1)
            }
        }()
        let w = Double(size.request.width)
        let h = Double(size.request.height)
        let short = (tiles * Swift.min(w, h) / Swift.max(w, h)).rounded(.toNearestOrEven)
        return Int(ceil(ceil(tiles * short * (2_000_000 + w * h) / 4_000_000) * multiplier))
    }
}
enum Engine: String, CaseIterable, Codable {
    case flare = "gpt-image-2.6-flare"
    case sunburst = "gpt-image-2.6-sunburst"
    var title: String { self == .flare ? "Flare" : "Sunburst" }
}
struct Plan: Codable, Equatable {
    var prompt = ""
    var model: Engine = .flare
    var format: Format = .square
    var quality: Quality = .high
    var transparent: Bool?
    var outputUSD: Double { Double(quality.tokens(format)) * 0.00003 }
    // A planning allowance only. Image tokens depend on the source and model.
    func estimate(refs: Int) -> Double {
        outputUSD + Double(prompt.utf8.count) * 0.000005 + Double(refs) * 0.02
    }
    func check() throws {
        guard !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, prompt.count <= 32000 else {
            throw Problem("프롬프트를 1~32,000자로 입력하세요.")
        }
    }
}
struct Reference: Identifiable {
    let id = UUID()
    let url: URL
    let bytes: Data
    init(_ url: URL) throws {
        guard url.isFileURL, let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 20_000_000
        else { throw Problem("참고 이미지는 파일당 최대 20MB입니다.") }
        let data = try Data(contentsOf: url)
        guard data.count <= 20_000_000,
            let src = CGImageSourceCreateWithData(data as CFData, nil),
            let uti = CGImageSourceGetType(src) as String?,
            let t = UTType(uti), [UTType.png, .jpeg, .webP].contains(t),
            CGImageSourceGetCount(src) == 1
        else {
            throw Problem("열 수 있는 PNG, JPG, WebP 정지 이미지를 골라주세요.")
        }
        self.url = url
        self.bytes = data
    }
}
struct Usage: Decodable {
    struct Inputs: Decodable {
        let text_tokens: Int
        let image_tokens: Int
    }
    let output_tokens: Int
    let input_tokens_details: Inputs
    var cost: Double {
        let u = input_tokens_details
        return Double(30 * output_tokens + u.image_tokens * 8 + u.text_tokens * 5) / 1_000_000
    }
}
struct Rendered {
    let png: Data
    let cost: Double?
}
private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
    ) { completionHandler(nil) }
}
enum ImagesAPI {
    static let session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.urlCache = nil
        cfg.httpCookieStorage = nil
        cfg.timeoutIntervalForRequest = 450
        cfg.timeoutIntervalForResource = 600
        return URLSession(configuration: cfg, delegate: NoRedirect(), delegateQueue: nil)
    }()
    static func request(_ plan: Plan, refs: [Reference], key: String) throws -> URLRequest {
        try request(plan, upload: ReferenceUpload(refs), key: key)
    }
    private static func request(_ plan: Plan, upload: ReferenceUpload, key: String) throws -> URLRequest {
        let refs = upload.files
        try plan.check()
        guard !key.isEmpty, !key.contains(where: \.isWhitespace) else { throw Problem("설정에서 OpenAI API 키를 연결하세요.") }
        let action = refs.isEmpty ? "generations" : "edits"
        var req = URLRequest(url: URL(string: "https://api.openai.com/v1/images/\(action)")!)
        req.httpMethod = "POST"
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        var fields = [
            "model": plan.model.rawValue, "size": plan.format.request.rawValue, "quality": plan.quality.rawValue,
            "prompt": plan.prompt, "output_format": "png",
        ]
        if plan.transparent == true { fields["background"] = "transparent" }
        if refs.isEmpty {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONEncoder().encode(fields)
        } else {
            let boundary = "Inkframe-\(UUID().uuidString)"
            req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
            var data = Data()
            func add(_ s: String) { data.append(contentsOf: s.utf8) }
            for (key, value) in fields {
                add("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(key)\"\r\n\r\n\(value)\r\n")
            }
            for (i, copy) in refs.enumerated() {
                add(
                    "--\(boundary)\r\nContent-Disposition: form-data; name=\"image[]\"; filename=\"ref\(i).\(copy.filenameExtension)\"\r\nContent-Type: \(copy.mime)\r\n\r\n"
                )
                data.append(copy.data)
                add("\r\n")
            }
            add("--\(boundary)--\r\n")
            req.httpBody = data
        }
        return req
    }
    static func check(_ status: Int, _ data: Data) throws {
        guard !(200..<300).contains(status) else { return }
        let error = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["error"] as? [String: Any]
        let code = error?["code"] as? String ?? ""
        let message: String
        switch (status, code) {
        case (_, "credit_balance_exhausted"): throw ExhaustedCredit()
        case (_, "insufficient_quota"), (402, _): message = "API 사용 한도 또는 결제 상태를 확인하세요."
        case (_, "moderation_blocked"), (_, "content_policy_violation"): message = "안전 정책에 따라 차단됐습니다. 입력을 수정해 주세요."
        case (401, _): message = "키를 인증할 수 없습니다. 새 키를 입력하세요."
        case (403, _), (404, _): message = "모델 접근 권한, 프로젝트와 조직 인증을 확인하세요."
        case (_, "api_key_spend_limit_exceeded"), (_, "organization_spend_limit_exceeded"), (_, "project_spend_limit_exceeded"):
            message = "OpenAI에 설정된 지출 한도에 도달했습니다. 공식 사용량과 한도를 확인하세요."
        case (429, _): message = "요청 한도에 도달했습니다. 사용량을 확인하고 잠시 후 다시 시도하세요."
        case (400, _): message = "입력 조건을 확인하세요. 이미지 형식이나 크기, 모델 설정을 변경해 보세요."
        default: message = "요청을 마치지 못했습니다. 다시 보내기 전 사용량을 확인하세요."
        }
        throw Problem("OpenAI \(status) · \(message)")
    }
    static func decode(_ data: Data) throws -> Rendered {
        struct Result: Decodable {
            struct Item: Decodable { let b64_json: String }
            let data: [Item]
        }
        struct Info: Decodable { let usage: Usage? }
        guard let output = try? JSONDecoder().decode(Result.self, from: data).data.first,
            let bytes = Data(base64Encoded: output.b64_json),
            let source = CGImageSourceCreateWithData(bytes as CFData, nil),
            CGImageSourceGetType(source) as String? == UTType.png.identifier,
            CGImageSourceCreateImageAtIndex(source, 0, nil) != nil
        else {
            throw Problem("이미지 응답을 읽을 수 없습니다. 재시도 전 사용량을 확인하세요.")
        }
        return Rendered(png: bytes, cost: (try? JSONDecoder().decode(Info.self, from: data))?.usage?.cost)
    }
    static func generate(_ plan: Plan, upload: ReferenceUpload, key: String) async throws -> Rendered {
        let req = try request(plan, upload: upload, key: key)
        let (data, response) = try await session.data(for: req)
        try check((response as? HTTPURLResponse)?.statusCode ?? 0, data)
        return try decode(data)
    }
    static func verify(_ key: String, model: Engine) async throws {
        var r = URLRequest(
            url: URL(string: "https://api.openai.com/v1/models/\(model.rawValue)")!, timeoutInterval: 25)
        r.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        let (data, res) = try await session.data(for: r)
        try check((res as? HTTPURLResponse)?.statusCode ?? 0, data)
        guard
            ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["id"] as? String == model.rawValue
        else { throw Problem("모델 정보를 확인할 수 없습니다.") }
    }
}
