import CryptoKit
import Foundation
import ImageIO

/// Local, explicitly selected JSON. No destination URLs, credentials or budgets
/// are accepted from the document. One independent request per stable identifier.
struct BatchFile: Codable {
    let version: Int
    let project: String
    let name: String
    let jobs: [Job]
    struct Job: Codable {
        let id: String
        let title: String
        let typeID: String?
        let prompt: String
        let format: Format
        let refs: [String]
        let model: Engine
        let quality: Quality
        let transparent: Bool
        let common: Bool
        var expectedPromptHash: String?
    }

    static func read(_ url: URL) throws -> BatchFile {
        let info = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard url.isFileURL, info.isRegularFile == true, let n = info.fileSize, n <= 32_000_000 else {
            throw Problem("32 MB 이하의 로컬 작업 목록을 선택하세요.")
        }
        return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    }

    func prepare(book: ProjectBook, disk: ProjectStore, library: Library) throws -> PreparedBatch {
        var project = book.current
        guard version == 1, self.project == project.name, !project.hidden,
            !name.isEmpty, name.count <= 100, (1...2000).contains(jobs.count)
        else {
            throw Problem("목록의 버전, 프로젝트 이름과 작업 수를 확인하세요.")
        }
        let profile = try disk.readProfile(project)
        try project.install(profile)
        let base = project.sourceFolder?.resolvingSymlinksInPath().standardizedFileURL
        var seen = Set<String>()
        var cache = [URL: (SourceFile, Int)]()
        var items = [BatchItem]()
        for job in jobs {
            guard job.id.range(of: #"^[A-Za-z0-9][A-Za-z0-9._-]{0,99}$"#, options: .regularExpression) != nil,
                seen.insert(job.id.lowercased()).inserted, !job.title.isEmpty, job.title.count <= 100,
                !job.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, job.refs.count <= 4
            else {
                throw Problem("중복되거나 잘못된 항목입니다. \(job.id.prefix(100))")
            }
            var draft = Draft()
            if let id = job.typeID {
                guard let work = project.workTypes.first(where: { $0.id == id }) else {
                    throw Problem("등록되지 않은 작업 유형입니다. \(id)")
                }
                work.apply(to: &draft)
            }
            draft.useDirection = job.common
            draft.plan = Plan(
                prompt: job.prompt, model: job.model, format: job.format, quality: job.quality,
                transparent: job.transparent)
            var total = 0
            for path in job.refs {
                guard let base, !path.hasPrefix("/"), !path.isEmpty else {
                    throw Problem("등록된 프로젝트 폴더 안의 상대 경로를 사용하세요.")
                }
                let ref = base.appendingPathComponent(path).standardizedFileURL.resolvingSymlinksInPath()
                guard ref.path.hasPrefix(base.path + "/"), !draft.files.contains(where: { $0.url == ref }),
                    try ref.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true
                else {
                    throw Problem("프로젝트 밖의 이미지나 중복된 참조를 사용할 수 없습니다. \(job.id)")
                }
                if cache[ref] == nil {
                    let source = try Reference(ref)
                    cache[ref] = (SourceFile(source), source.bytes.count)
                }
                guard let (source, size) = cache[ref] else { throw Problem("원화를 확인할 수 없습니다.") }
                total += size
                guard total <= 40_000_000 else { throw Problem("첨부 합계가 40MB를 넘습니다. \(job.id)") }
                draft.files.append(source)
            }
            let plan = project.composed(draft)
            try plan.check()
            if let hash = job.expectedPromptHash, hash != BatchItem.hash(plan.prompt) {
                throw Problem("미리보기와 최종 문구가 달라졌습니다. \(job.id)")
            }
            items.append(
                BatchItem(
                    id: job.id, title: job.title, draft: draft, plan: plan,
                    type: project.type(for: draft)?.title ?? "직접 설정"))
        }
        let history = try BatchHistory(library: library)
        var todo = [BatchItem]()
        for item in items where try !history.finished(item) { todo.append(item) }
        return PreparedBatch(
            name: name, project: project.name, projectID: project.id, profile: profile,
            total: items.count, jobs: todo, created: .now)
    }
}

struct BatchItem: Identifiable {
    let id: String
    let title: String
    let draft: Draft
    let plan: Plan
    let type: String
    var estimate: Double { plan.estimate(refs: draft.files.count) }
    static func hash(_ s: String) -> String {
        SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    func resolve() throws -> [Reference] {
        try draft.files.map { source in
            let url = source.url
            guard url.resolvingSymlinksInPath().standardizedFileURL == url.standardizedFileURL,
                try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true
            else {
                throw Problem("참고 이미지 위치가 바뀌었습니다. \(id)")
            }
            return try source.resolve()
        }
    }
}

struct PreparedBatch: Identifiable {
    let id = UUID()
    let name: String
    let project: String
    let projectID: UUID
    let profile: WorkProfile
    let total: Int
    let jobs: [BatchItem]
    let created: Date
    var estimate: Double { jobs.reduce(0) { $0 + $1.estimate } }
    var completed: Int { total - jobs.count }
    var references: [URL] { Set(jobs.flatMap { $0.draft.files.map(\.url) }).sorted { $0.path < $1.path } }
    func prefixCount(limit: Double) -> Int {
        var left = limit
        var n = 0
        for job in jobs {
            guard left + 1e-8 >= job.estimate else { break }
            left -= job.estimate
            n += 1
        }
        return n
    }
}

/// A durable claim remains through shutdown, failures and success. A claim
/// without a complete receipt must be reconciled before it can be resubmitted.
struct BatchHistory {
    let library: Library
    private var done: [String: Entry] = [:]
    init(library: Library) throws {
        self.library = library
        for entry in library.read() {
            guard let key = entry.batchID?.lowercased() else { continue }
            guard done.updateValue(entry, forKey: key) == nil else { throw Problem("같은 작업의 저장 기록이 두 개입니다. \(key)") }
        }
    }
    private func claimURL(_ job: BatchItem) -> URL {
        library.root.appendingPathComponent(".batch-requests", isDirectory: true)
            .appendingPathComponent(BatchItem.hash(job.id.lowercased()) + ".json")
    }
    func finished(_ job: BatchItem) throws -> Bool {
        if let entry = done[job.id.lowercased()] {
            guard entry.plan == job.plan, entry.original == job.draft else {
                throw Problem("저장한 작업과 요청이 다릅니다. 새 버전에는 다른 ID를 사용하세요. \(job.id)")
            }
            guard Self.hasSize(entry.image(library.root), job.plan.format) else {
                throw Problem("기록이 있지만 결과 PNG를 확인할 수 없습니다. \(job.id)")
            }
            return true
        }
        guard !FileManager.default.fileExists(atPath: claimURL(job).path) else {
            throw Problem("\(job.id)의 요청이 시작됐으나 저장 여부가 불분명합니다. 사용량과 결과를 확인하세요. 자동 재전송하지 않습니다.")
        }
        return false
    }
    static func hasSize(_ url: URL, _ size: Format) -> Bool {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
            CGImageSourceGetStatus(src) == .statusComplete,
            let p = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any]
        else { return false }
        return p[kCGImagePropertyPixelWidth] as? Int == size.width
            && p[kCGImagePropertyPixelHeight] as? Int == size.height
    }
    func claim(_ job: BatchItem) throws {
        let url = claimURL(job)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        let note = [
            "id": job.id, "time": Date.now.ISO8601Format(), "promptSHA256": BatchItem.hash(job.plan.prompt),
            "estimatedUSD": String(job.estimate),
        ]
        try JSONEncoder().encode(note).write(to: url, options: .withoutOverwriting)
    }
}
