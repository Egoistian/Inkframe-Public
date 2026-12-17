import AppKit
import Security
import SwiftUI

func dollars(_ value: Double) -> String { String(format: "$%.4f", value) }
enum Credentials {
    private static var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: PublicWorkspace.id,
            kSecAttrAccount as String: "image-api",
        ]
    }
    static func keychain() -> String? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess, let bytes = item as? Data else {
            return nil
        }
        return String(data: bytes, encoding: .utf8)
    }
    static func save(_ key: String) throws {
        let changes: [String: Any] = [kSecValueData as String: Data(key.utf8)]
        var status = SecItemUpdate(query as CFDictionary, changes as CFDictionary)
        if status == errSecItemNotFound {
            var q = query.merging(changes) { _, b in b }
            q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            status = SecItemAdd(q as CFDictionary, nil)
        }
        if status != errSecSuccess { throw Problem("키체인에 저장하지 못했습니다. 잠금과 접근 권한을 확인하세요.") }
    }
    static func read() -> (String, String) {
        if let k = keychain(), !k.isEmpty { return (k, "Mac 키체인") }
        return ("", "미연결")
    }
}
struct Entry: Codable, Identifiable {
    let id: String
    let date: Date
    let plan: Plan
    let refs: Int
    let cost: Double
    let estimated: Bool
    var original: Draft? = nil
    var batchID: String? = nil
    var batchTitle: String? = nil
    func image(_ root: URL) -> URL { root.appendingPathComponent(id + ".png") }
}
struct Library {
    let root: URL
    func prepare() throws {
        try FileManager.default.createDirectory(
            at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }
    func save(_ result: Rendered, plan: Plan, refs: Int, original: Draft? = nil, batch: BatchItem? = nil) throws
        -> Entry
    {
        try prepare()
        let id =
            "Ink-" + Date.now.formatted(.iso8601).replacingOccurrences(of: ":", with: "") + "-"
            + UUID().uuidString.prefix(8)
        let item = Entry(
            id: String(id), date: .now, plan: plan, refs: refs, cost: result.cost ?? plan.estimate(refs: refs),
            estimated: result.cost == nil, original: original, batchID: batch?.id, batchTitle: batch?.title)
        if plan.format != plan.format.request {
            try result.png.write(
                to: root.appendingPathComponent(id + "-original.png"), options: .withoutOverwriting)
        }
        try plan.format.exportPNG(result.png).write(to: item.image(root), options: .withoutOverwriting)
        try JSONEncoder().encode(item).write(
            to: root.appendingPathComponent(item.id + ".json"), options: .withoutOverwriting)
        return item
    }
    func read() -> [Entry] {
        let files = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        return files.compactMap { f -> Entry? in
            guard f.pathExtension == "json", f.lastPathComponent.hasPrefix("Ink-"),
                let data = try? Data(contentsOf: f),
                let entry = try? JSONDecoder().decode(Entry.self, from: data),
                entry.id == f.deletingPathExtension().lastPathComponent
            else { return nil }
            return entry
        }.sorted { $0.date > $1.date }
    }
}
struct Spending {
    static func allow(spent: Double, estimate: Double, cap: Double) -> Bool {
        cap > 0 && estimate > 0 && spent + estimate <= cap + 0.00000001
    }
}
@MainActor final class Studio: ObservableObject {
    let root: URL
    let disk: ProjectStore
    private var readOnly = false
    @Published private(set) var book: ProjectBook
    @Published private(set) var refs = [Reference]()
    @Published private(set) var unavailable = [SourceFile]()
    @Published private(set) var saveIssue: String?
    @Published var others: [Entry] = []
    var project: Project { book.current }
    var library: Library { project.results(in: root) }
    var plan: Plan {
        get { project.draft.plan }
        set {
            change {
                if $0.current.draft.plan.format != newValue.format { $0.current.draft.exactPrompt = nil }
                $0.current.draft.plan = newValue
            }
        }
    }
    var count: Int {
        get { project.draft.count }
        set { change { $0.current.draft.count = newValue } }
    }
    var useDirection: Bool {
        get { project.draft.useDirection }
        set { change { $0.current.draft.useDirection = newValue } }
    }
    var rendered: Plan { project.composed(project.draft) }
    var activeType: WorkType? { project.type(for: project.draft) }
    var needsPrompt: Bool {
        activeType == nil && plan.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    var selectedType: String {
        get { activeType?.id ?? "" }
        set {
            if newValue.isEmpty {
                change { $0.current.draft.typeID = nil }
                return
            }
            if let target = project.workTypes.first(where: { $0.id == newValue }) {
                change { target.apply(to: &$0.current.draft) }
            }
        }
    }
    @Published private(set) var profileIssue: String?
    func revealProfile() {
        NSWorkspace.shared.activateFileViewerSelecting([disk.profileURL(project)])
    }
    func syncProfile() {
        guard !busy, !readOnly else { return }
        do {
            try disk.prepareProfile(project)
            let config = try disk.readProfile(project)
            if config != project.profile {
                var next = project
                try next.install(config)
                change { $0.current = next }
                progress = "유형 설정을 불러왔습니다."
            }
            profileIssue = nil
        } catch { profileIssue = error.localizedDescription }
    }
    func saveProfile(_ config: WorkProfile, select: String? = nil) throws {
        guard !busy, !readOnly else { throw Problem("지금은 설정을 변경할 수 없습니다.") }
        let existing = try disk.readProfile(project)
        guard existing == project.profile else { throw Problem("외부 변경이 있습니다. 창을 닫고 파일에서 다시 불러오세요.") }
        var next = project
        try next.install(config, select: select)
        try disk.writeProfile(config, for: project)
        change { $0.current = next }
        profileIssue = nil
        if let saveIssue { throw Problem(saveIssue) }
    }
    var projectCost: Double { monthly(entries) }
    private func monthly(_ records: [Entry]) -> Double {
        records.filter { Calendar.current.isDate($0.date, equalTo: .now, toGranularity: .month) }.reduce(0) {
            $0 + $1.cost
        }
    }
    private func change(_ edit: (inout ProjectBook) -> Void) {
        guard !busy, !readOnly else { return }
        var next = book
        edit(&next)
        guard next != book else { return }
        book = next
        persist()
    }
    func persist() {
        guard !readOnly else { return }
        do {
            try disk.save(book)
            saveIssue = nil
        } catch { saveIssue = "저장 실패 · \(error.localizedDescription)" }
    }
    func editProject(
        id: UUID?, name: String, art: Project.Art, direction: Direction, kind: ProjectKind = .game,
        sourcePath: String? = nil
    ) throws {
        guard !busy, !readOnly else { throw Problem("지금은 설정을 변경할 수 없습니다.") }
        let clean = try book.checkedName(name, editing: id)
        if let path = sourcePath, !path.hasPrefix("/") { throw Problem("원본 폴더를 다시 선택하세요.") }
        if let id {
            guard id == book.active else { throw Problem("선택한 프로젝트가 바뀌었습니다.") }
            var config = project.profile
            config.direction = direction
            try saveProfile(config)
            change {
                $0.current.name = clean
                $0.current.art = art
                $0.current.sourcePath = sourcePath
            }
        } else {
            var g = Project.make(clean, art: art)
            g.direction = direction
            g.kind = kind
            g.sourcePath = sourcePath
            change {
                $0.projects.append(g)
                $0.active = g.id
            }
            restore()
        }
    }
    func switchProject(_ id: UUID) {
        guard !busy, id != book.active, let index = book.projects.firstIndex(where: { $0.id == id }) else { return }
        change {
            $0.projects[index].hidden = false
            $0.active = id
        }
        restore()
    }
    func archive() {
        guard !busy, let index = book.projects.firstIndex(where: { $0.id == book.active }),
            book.active != Project.generalID
        else { return }
        change {
            $0.active = Project.generalID
            $0.projects[index].hidden = true
        }
        restore()
    }
    func saveRecipe(_ name: String) throws {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !busy, !readOnly, !clean.isEmpty, clean.count <= 36 else { throw Problem("1~36자 이름을 입력하세요.") }
        guard !project.recipes.contains(where: { $0.title.localizedCaseInsensitiveCompare(clean) == .orderedSame })
        else { throw Problem("같은 이름이 있습니다. 다른 이름으로 저장하세요.") }
        let item = Recipe(title: clean, draft: project.draft)
        change { $0.current.recipes.append(item) }
    }
    func deleteRecipe(_ id: UUID) { change { $0.current.recipes.removeAll { $0.id == id } } }
    func apply(_ item: Recipe) {
        guard project.recipes.contains(item), !busy else { return }
        change { $0.current.draft = item.draft }
        loadRefs()
        progress = ""
    }
    func reuse(_ item: Entry) {
        guard !busy, entries.contains(where: { $0.id == item.id }) else { return }
        var draft = item.original ?? Draft(plan: item.plan, useDirection: false)
        if project.composed(draft) != item.plan {
            draft.plan = item.plan
            draft.useDirection = false
            draft.typeID = nil
            draft.exactPrompt = true
        }
        draft.count = 1
        change { $0.current.draft = draft }
        loadRefs()
        progress = item.refs > 0 && item.original == nil ? "참고 이미지 재첨부 필요" : ""
    }
    private func restore() {
        guard !busy else { return }
        progress = ""
        syncProfile()
        loadRefs()
        entries = library.read()
        selected = entries.first { FileManager.default.fileExists(atPath: $0.image(library.root).path) }
        others = book.projects.filter { $0.id != book.active }.flatMap { $0.results(in: root).read() }
    }
    private func loadRefs() {
        var ready = [Reference]()
        var missing = [SourceFile]()
        for file in project.draft.files {
            if let ref = try? file.resolve() { ready.append(ref) } else { missing.append(file) }
        }
        refs = ready
        unavailable = missing
    }
    func detach(_ url: URL) {
        guard !busy, !readOnly else { return }
        change { $0.current.draft.files.removeAll { $0.url == url } }
        refs.removeAll { $0.url == url }
        unavailable.removeAll { $0.url == url }
    }
    @Published var entries = [Entry]()
    @Published var selected: Entry?
    @Published var source = "미연결"
    @Published var verified: Engine?
    @Published var settings = false
    @Published var reviewAgent = false
    @Published var batchPreview: PreparedBatch?
    @Published var batchLoading = false
    @Published var batchStatus = ""
    @Published var failure: String?
    @Published var progress = ""
    @Published var busy = false
    @Published var stop = false
    @Published var limit: Double = PublicWorkspace.defaults?.object(forKey: "monthlyLimit") as? Double ?? 5 {
        didSet { PublicWorkspace.defaults?.set(limit, forKey: "monthlyLimit") }
    }
    private var key = ""
    @Published private(set) var loadingKey = false
    var hasKey: Bool { !key.isEmpty }
    var estimate: Double { rendered.estimate(refs: refs.count) * Double(count) }
    var spent: Double { projectCost + monthly(others) }
    // Only an explicit API exhaustion response persists across launches.
    private var exhaustedFile: URL {
        disk.file.deletingLastPathComponent().appendingPathComponent("credit-exhausted")
    }
    @Published private(set) var exhausted = false

    func clearExhaustion() throws {
        guard !busy, exhausted else { return }
        if FileManager.default.fileExists(atPath: exhaustedFile.path) {
            try FileManager.default.removeItem(at: exhaustedFile)
        }
        exhausted = false
    }

    func recordFailure(_ error: Error) {
        guard error is ExhaustedCredit else {
            failure = error.localizedDescription + "\n자동 재시도하지 않았습니다. 다시 생성하기 전에 사용량을 확인하세요."
            return
        }
        exhausted = true
        failure = SpendBlock.exhausted.message
        do {
            try Data(Date.now.ISO8601Format().utf8).write(to: exhaustedFile, options: .atomic)
        } catch {
            failure = SpendBlock.exhausted.message + "\n소진 상태를 저장하지 못했습니다. 재실행 후 잔액을 다시 확인하세요."
        }
    }
    func spendingBlock(for value: Double) -> SpendBlock? {
        if exhausted { return .exhausted }
        return Spending.allow(spent: spent, estimate: value, cap: limit) ? nil : .budget
    }
    var spendBlock: SpendBlock? { spendingBlock(for: estimate) }
    var fits: Bool { spendBlock == nil }
    init(
        disk: ProjectStore = .standard, root: URL = PublicWorkspace.directory(.picturesDirectory),
        credentials: Bool = true
    ) {
        self.disk = disk
        self.root = root
        do { book = try disk.load() } catch {
            book = .starter()
            readOnly = true
            saveIssue = "저장 파일을 읽지 못해 원본을 보호했습니다. projects.json을 확인하세요."
        }
        if !readOnly {
            for g in book.projects where !g.hidden { try? disk.prepareProfile(g) }
            if !FileManager.default.fileExists(atPath: disk.file.path) { persist() }
        }
        restore()
        exhausted = FileManager.default.fileExists(atPath: exhaustedFile.path)
        if credentials {
            loadingKey = true
            source = "키체인 확인 중"
            Task { [weak self] in await self?.reload() }
        }
    }
    private func reload() async {
        loadingKey = true
        let pair = await Task.detached(priority: .userInitiated) { Credentials.read() }.value
        applyCredential(pair.0, source: pair.1)
        loadingKey = false
    }
    func applyCredential(_ value: String, source label: String) {
        if key != value { verified = nil }
        key = value
        source = label
    }
    func verify(_ input: String) async throws {
        guard !loadingKey else { throw Problem("키체인 확인을 기다리고 있습니다.") }
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty && key.isEmpty { await reload() }
        let candidate = trimmed.isEmpty ? key : trimmed
        guard candidate.hasPrefix("sk-"), !candidate.contains(where: \.isWhitespace) else {
            throw Problem("OpenAI API 키를 확인하세요.")
        }
        let model = plan.model
        try await ImagesAPI.verify(candidate, model: model)
        if !trimmed.isEmpty {
            try await Task.detached { try Credentials.save(trimmed) }.value
            applyCredential(trimmed, source: "Mac 키체인")
        }
        verified = model
    }
    func add(_ files: [URL]) {
        guard !busy, !readOnly else { return }
        do {
            for f in files where !project.draft.files.contains(where: { $0.url == f }) {
                guard project.draft.files.count < 4 else { throw Problem("참고 이미지는 4장까지 추가할 수 있습니다.") }
                let next = try Reference(f)
                guard refs.reduce(next.bytes.count, { $0 + $1.bytes.count }) <= 40_000_000 else {
                    throw Problem("첨부 합계가 40MB를 넘습니다.")
                }
                let file = SourceFile(next)
                change { $0.current.draft.files.append(file) }
                refs.append(next)
            }
        } catch { failure = error.localizedDescription }
    }
    func folder() {
        do {
            try library.prepare()
            NSWorkspace.shared.open(library.root)
        } catch { failure = error.localizedDescription }
    }
    func generate() async {
        await executeGeneration { [key] plan, upload in
            try await ImagesAPI.generate(plan, upload: upload, key: key)
        }
    }
    func executeGeneration(send: (Plan, ReferenceUpload) async throws -> Rendered) async {
        guard !busy, hasKey, !loadingKey, unavailable.isEmpty, saveIssue == nil else { return }
        let reviewed = project.profile
        syncProfile()
        guard profileIssue == nil, saveIssue == nil, reviewed == project.profile else {
            failure = profileIssue ?? "프로젝트 설정이 바뀌었습니다. 적용 설정에서 새 문구를 확인하세요."
            return
        }
        busy = true
        stop = false
        defer { busy = false }
        let frozen = rendered
        let originals = refs
        let total = count
        let draft = project.draft
        let target = library
        var done = 0
        do {
            if needsPrompt { throw Problem("이번 요청을 입력해 주세요.") }
            try frozen.check()
            if let block = spendBlock { throw Problem(block.message) }
            try target.prepare()
            if !originals.isEmpty { progress = "참고 이미지 메타데이터 제거 중" }
            let upload = try await Task.detached(priority: .userInitiated) { try ReferenceUpload(originals) }.value
            for i in 1...total {
                if stop { break }
                if let block = spendingBlock(for: frozen.estimate(refs: originals.count)) {
                    throw Problem(block.message)
                }
                progress = "\(i) / \(total)장 생성 중"
                let result = try await send(frozen, upload)
                let item: Entry
                do { item = try target.save(result, plan: frozen, refs: originals.count, original: draft) } catch {
                    let panel = NSSavePanel()
                    panel.allowedContentTypes = [.png]
                    panel.nameFieldStringValue = "InkframePublic-recovered.png"
                    panel.message = "자동 저장 실패 · 생성된 이미지를 다른 위치에 저장하세요."
                    if panel.runModal() == .OK, let url = panel.url {
                        try result.png.write(to: url, options: .atomic)
                    }
                    throw Problem("자동 저장에 실패해 중단했습니다. 이 요청은 예산 기록에서 누락될 수 있습니다.")
                }
                entries.insert(item, at: 0)
                selected = item
                verified = frozen.model
                done += 1
                if item.estimated && done < total {
                    throw Problem("실제 사용량이 확인되지 않아 다음 요청을 멈췄습니다.")
                }
            }
            progress = "\(done)장 저장 완료" + (stop && done < total ? " · 대기 작업 중단" : "")
        } catch {
            progress = "\(done)장 저장 · 중단"
            recordFailure(error)
        }
    }
}

extension Studio {
    func importAgent(_ url: URL, from folder: URL? = nil) async {
        guard disk.validDraftURL(url, in: folder) else { return }
        var receipt = [String: String]()
        do {
            let packet = try disk.loadDraft(url, in: folder)
            let files = try await Task.detached { try packet.verifiedReferences() }.value
            guard !busy, !readOnly, saveIssue == nil, !settings, !reviewAgent, !batchLoading, batchPreview == nil,
                !NSApp.windows.contains(where: { $0.attachedSheet != nil }),
                FileManager.default.fileExists(atPath: url.path)
            else {
                throw Problem("진행 중인 작업이나 열린 설정 창을 먼저 확인하세요.")
            }
            var next = book
            let backup = try disk.commit(packet, to: &next)
            book = next
            refs = files
            unavailable = []
            profileIssue = nil
            entries = library.read()
            selected = entries.first { FileManager.default.fileExists(atPath: $0.image(library.root).path) }
            others = book.projects.filter { $0.id != book.active }.flatMap { $0.results(in: root).read() }
            let created = packet.newProjectKind != nil
            progress = packet.isEmptyProject ? "새 프로젝트 생성 완료" : (created ? "새 프로젝트에 프롬프트와 설정 입력 완료" : "스킬에서 프롬프트와 설정 입력 완료")
            receipt["status"] = packet.isEmptyProject ? "created" : "loaded"
            receipt["projectID"] = book.active.uuidString
            receipt["project"] = project.name
            receipt["backup"] = backup
            if created { receipt["createdProject"] = project.name }
            reviewAgent = !packet.isEmptyProject
            if folder != nil {
                NSApp.windows.first { $0.identifier?.rawValue == "studio" }?.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps: true)
            }
        } catch {
            receipt = ["status": "rejected"]
        }
        if let data = try? JSONEncoder().encode(receipt) {
            try? data.write(to: url.appendingPathExtension("result"), options: .atomic)
        }
    }
}

extension Studio {
    // The batch uses the same library, reference hashes, estimate and budget
    // guards as a single drawing. An imported list never starts a network call.
    var batchAllowance: Double {
        exhausted ? 0 : max(0, limit - spent)
    }

    func chooseBatch() {
        guard !busy, !readOnly, !batchLoading, batchPreview == nil else { return }
        syncProfile()
        if let issue = profileIssue ?? saveIssue {
            failure = issue
            return
        }
        let p = NSOpenPanel()
        p.allowedContentTypes = [.json]
        p.directoryURL = project.sourceFolder
        p.message = "이 프로젝트의 일괄 생성 목록을 선택하세요. 확인 전에는 전송하지 않습니다."
        guard p.runModal() == .OK, let url = p.url else { return }
        let snapshot = book
        let disk = self.disk
        let target = library
        batchLoading = true
        Task {
            defer { batchLoading = false }
            do {
                let batch = try await Task.detached(priority: .userInitiated) {
                    try BatchFile.read(url).prepare(book: snapshot, disk: disk, library: target)
                }.value
                guard !busy, book.active == batch.projectID, project.profile == batch.profile else {
                    throw Problem("프로젝트가 변경됐습니다. 목록을 다시 여세요.")
                }
                batchPreview = batch
            } catch { failure = error.localizedDescription }
        }
    }

    func startBatch(_ batch: PreparedBatch) async {
        guard hasKey, !loadingKey else {
            failure = "API 연결을 확인하세요."
            return
        }
        do {
            try await executeBatch(batch) { [key] plan, upload in
                try await ImagesAPI.generate(plan, upload: upload, key: key)
            }
        } catch {
            batchStatus = "일괄 생성 중단 · " + error.localizedDescription
            recordFailure(error)
        }
    }

    func executeBatch(
        _ batch: PreparedBatch,
        send: (Plan, ReferenceUpload) async throws -> Rendered
    ) async throws {
        guard !busy, !readOnly, saveIssue == nil, project.id == batch.projectID, project.name == batch.project,
            !batch.jobs.isEmpty, project.profile == batch.profile
        else { throw Problem("대상 프로젝트와 대기 목록을 확인하세요.") }
        busy = true
        stop = false
        defer { busy = false }
        let target = library
        try target.prepare()
        let history = try BatchHistory(library: target)
        let activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .idleSystemSleepDisabled], reason: "Inkframe Public 일괄 생성")
        defer { ProcessInfo.processInfo.endActivity(activity) }
        var count = batch.completed
        var stopReason = "목록 완료"
        var current = ""
        do {
            for job in batch.jobs {
                if stop {
                    stopReason = "사용자 중단"
                    break
                }
                if try history.finished(job) {
                    count += 1
                    continue
                }
                current = job.id
                guard book.active == batch.projectID, try disk.readProfile(project) == batch.profile,
                    job.plan == project.composed(job.draft)
                else { throw Problem("확인한 프로젝트 지침이 변경되었습니다.") }
                if let block = spendingBlock(for: job.estimate) {
                    stopReason = block.title
                    break
                }
                batchStatus = "\(batch.name)  ·  \(count+1) / \(batch.total)  ·  \(job.title)"
                progress = "참고 이미지 확인 중"
                // Local conversion must succeed before recording a potentially billed request.
                let upload = try await Task.detached(priority: .utility) {
                    try ReferenceUpload(job.resolve())
                }.value
                if stop {
                    stopReason = "사용자 중단"
                    break
                }
                if let block = spendingBlock(for: job.estimate) {
                    stopReason = block.title
                    break
                }
                try history.claim(job)
                progress = "\(count+1) / \(batch.total)장 생성 중"
                let result = try await send(job.plan, upload)
                let item: Entry
                do {
                    item = try await Task.detached(priority: .userInitiated) {
                        try target.save(
                            result, plan: job.plan, refs: job.draft.files.count, original: job.draft, batch: job)
                    }.value
                } catch {
                    let recovery = self.disk.file.deletingLastPathComponent().appendingPathComponent(
                        "Recovered-\(UUID().uuidString).png")
                    try result.png.write(to: recovery, options: .withoutOverwriting)
                    throw Problem("저장에 실패해 앱 지원 폴더에 원본을 보관했습니다. \(recovery.lastPathComponent) · 사용량을 대조하세요.")
                }
                entries.insert(item, at: 0)
                selected = item
                verified = job.plan.model
                count += 1
                guard BatchHistory.hasSize(item.image(target.root), job.plan.format) else {
                    throw Problem("\(job.id)의 PNG 크기를 확인하세요.")
                }
                if item.estimated {
                    stopReason = "실제 사용량 확인 필요"
                    break
                }
                await Task.yield()
            }
        } catch {
            progress = "\(count)장 저장 · 중단"
            batchStatus = "\(current) · " + error.localizedDescription
            throw error
        }
        progress = "\(count) / \(batch.total)장 저장"
        batchStatus = "\(batch.name) · \(stopReason) · 남은 작업 \(batch.total-count)장"
    }
}
