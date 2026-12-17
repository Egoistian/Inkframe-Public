import AppKit
import SwiftUI
import UniformTypeIdentifiers

let mint = Color(red: 0.57, green: 0.91, blue: 0.79)
let panel = Color(red: 0.122, green: 0.137, blue: 0.165)
let ink = Color(red: 0.073, green: 0.083, blue: 0.105)
let line = Color.white.opacity(0.115)
let secondaryInk = Color(red: 0.67, green: 0.71, blue: 0.77)
let billing = URL(string: "https://platform.openai.com/settings/organization/billing/overview")!
let usage = URL(string: "https://platform.openai.com/usage")!
let models = URL(string: "https://platform.openai.com/api-keys")!
struct InkframeApp: App {
    @StateObject private var store = Studio()
    var body: some Scene {
        Window(PublicWorkspace.name, id: "studio") {
            Workspace(s: store)
                .frame(minWidth: 965, minHeight: 675)
                .preferredColorScheme(.dark).tint(mint)
                .onAppear {
                    NSApp.setActivationPolicy(.regular)
                    NSApp.activate(ignoringOtherApps: true)
                }
        }.windowStyle(.hiddenTitleBar).defaultSize(width: 1130, height: 765)
            .commands {
                CommandGroup(replacing: .newItem) {}
                CommandMenu("작업") {
                    Button("API 연결 및 예산") { store.settings = true }.keyboardShortcut(",").disabled(store.busy)
                    Button("저장 폴더 열기") { store.folder() }.keyboardShortcut("o", modifiers: [.command, .shift])
                }
            }
    }
}

struct Workspace: View {
    @ObservedObject var s: Studio
    @State private var receiver: DraftReceiver?
    @State private var confirm = false
    @State private var over = false
    @State private var zoom = false
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "square.stack.3d.up.fill").font(.title2).foregroundStyle(mint)
                Text(PublicWorkspace.name).lineLimit(1).font(.system(size: 20, weight: .bold, design: .rounded))
                Divider().frame(height: 18).padding(.horizontal, 3)
                ProjectHeader(s: s)
                Spacer()
                Button {
                    s.chooseBatch()
                } label: {
                    Label(s.batchLoading ? "목록 확인 중" : "일괄 생성", systemImage: "square.stack.3d.up")
                }.disabled(s.busy || s.batchLoading || s.loadingKey || s.saveIssue != nil)
                Button {
                    s.folder()
                } label: {
                    Label("저장 폴더", systemImage: "folder")
                }
                Divider().frame(height: 16).padding(.horizontal, 4)
                Button {
                    s.settings = true
                } label: {
                    HStack(spacing: 7) {
                        Circle().fill(s.verified == s.plan.model ? mint : Color.orange).frame(width: 7, height: 7)
                        Text(
                            s.loadingKey
                                ? "키체인 확인 중"
                                : s.verified == s.plan.model ? "모델 확인됨" : s.hasKey ? "키 확인하기" : "API 연결")
                        Image(systemName: "slider.horizontal.3").padding(.leading, 4)
                    }.padding(.horizontal, 12).padding(.vertical, 8).background(line, in: Capsule())
                }.disabled(s.busy)
            }.buttonStyle(.plain).padding(.leading, 88).padding(.trailing, 22).frame(height: 56)
            Rectangle().fill(line).frame(height: 1)
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            RecipePicker(s: s)
                            ArtworkPicker(s: s)
                            prompt
                            source
                            tools
                        }.padding(20).id(s.book.active).disabled(s.busy)
                    }
                    footer
                }.frame(width: 375).background(panel)
                Rectangle().fill(line).frame(width: 1)
                preview
            }
        }.background(ink)
            .alert(
                s.exhausted && s.failure?.hasPrefix(SpendBlock.exhausted.title) == true
                    ? SpendBlock.exhausted.title : "확인이 필요합니다",
                isPresented: Binding(get: { s.failure != nil }, set: { if !$0 { s.failure = nil } })
            ) {
                if s.exhausted {
                    Button("잔액 확인하기") {
                        s.failure = nil
                        s.settings = true
                    }
                }
                Button("닫기") { s.failure = nil }
            } message: {
                Text(s.failure == SpendBlock.exhausted.message ? SpendBlock.exhausted.detail : (s.failure ?? ""))
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                if NSApp.windows.first(where: { $0.identifier?.rawValue == "studio" })?.attachedSheet == nil
                    && !confirm
                {
                    s.syncProfile()
                }
            }
            .onAppear {
                guard receiver == nil else { return }
                do {
                    receiver = try DraftReceiver(disk: s.disk) { [weak studio = s] url, folder in
                        await studio?.importAgent(url, from: folder)
                    }
                } catch {
                    s.failure = "스킬 요청을 받을 수 없습니다. 앱을 다시 열고 저장 폴더 권한을 확인하세요."
                }
            }
            .onDisappear { receiver?.stop(); receiver = nil }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                receiver?.stop()
            }
            .onOpenURL { url in Task { await s.importAgent(url) } }
            .sheet(item: $s.batchPreview) { batch in BatchInspector(s: s, batch: batch) }
            .sheet(isPresented: $s.reviewAgent) { RequestInspector(s: s, confirming: false) }
            .sheet(isPresented: $s.settings) { Preferences(s: s) }
            .sheet(isPresented: $confirm) {
                RequestInspector(s: s, confirming: true)
            }
            .sheet(isPresented: $zoom) {
                if let selected = s.selected, let img = NSImage(contentsOf: selected.image(s.library.root)) {
                    VStack {
                        Image(nsImage: img).resizable().scaledToFit()
                        Button("닫기") { zoom = false }.keyboardShortcut(.cancelAction)
                    }.frame(width: 760, height: 585).padding()
                }
            }
    }
    var prompt: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("프롬프트").font(.headline)
                Spacer()
                if !s.plan.prompt.isEmpty {
                    Button("비우기") { s.plan.prompt = "" }.buttonStyle(.plain).foregroundStyle(secondaryInk)
                }
            }
            ZStack(alignment: .topLeading) {
                if s.plan.prompt.isEmpty {
                    Text(
                        s.activeType != nil
                            ? "필요한 경우 세부 요청을 추가하세요.\n선택한 작업 지침이 자동 적용됩니다." : "어떤 장면을 만들까요?\n대상, 분위기, 구도를 적어 주세요."
                    ).foregroundStyle(secondaryInk).lineSpacing(4).padding(.top, 12).padding(.leading, 13)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $s.plan.prompt).font(.system(size: 14)).lineSpacing(4).scrollContentBackground(
                    .hidden
                ).padding(8)
            }.frame(height: 112).background(ink, in: RoundedRectangle(cornerRadius: 11)).overlay(
                RoundedRectangle(cornerRadius: 11).stroke(line))
        }
    }
    var source: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("참고 이미지").font(.headline)
                Spacer()
                Text("\(s.project.draft.files.count) / 4").foregroundStyle(secondaryInk)
            }
            ForEach(s.unavailable) { file in
                HStack {
                    Text("이동 또는 변경 · " + file.url.lastPathComponent).lineLimit(1).foregroundStyle(.orange)
                    Spacer()
                    Button("연결 해제") { s.detach(file.url) }
                }.font(.caption).help("파일을 확인하고 연결 해제 후 다시 추가하세요.")
            }
            HStack(spacing: 9) {
                ForEach(s.refs) { r in
                    if let img = NSImage(data: r.bytes) {
                        Image(nsImage: img).resizable().scaledToFill().frame(width: 57, height: 57).clipShape(
                            RoundedRectangle(cornerRadius: 8)
                        )
                        .overlay(alignment: .topTrailing) {
                            Button {
                                s.detach(r.url)
                            } label: {
                                Image(systemName: "xmark.circle.fill").symbolRenderingMode(.palette)
                                    .foregroundStyle(.white, .black).font(.system(size: 16))
                            }.buttonStyle(.plain)
                        }.help(r.url.lastPathComponent)
                    }
                }
                Button {
                    let p = NSOpenPanel()
                    p.allowedContentTypes = [.png, .jpeg, .webP]
                    p.allowsMultipleSelection = true
                    p.directoryURL = s.project.sourceFolder
                    if p.runModal() == .OK { s.add(p.urls) }
                } label: {
                    HStack {
                        Image(systemName: "photo.badge.plus").font(.title3)
                        if s.refs.isEmpty { Text("클릭하거나 이미지를 놓으세요") }
                    }.foregroundStyle(over ? mint : secondaryInk).frame(maxWidth: .infinity).frame(height: 57)
                        .contentShape(Rectangle()).overlay(
                            RoundedRectangle(cornerRadius: 10).stroke(
                                over ? mint : Color.white.opacity(0.23),
                                style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
                }.disabled(s.project.draft.files.count == 4).buttonStyle(.plain)
            }.dropDestination(for: URL.self) { urls, _ in
                s.add(urls)
                return true
            } isTargeted: {
                over = $0
            }
        }
    }
    var tools: some View {
        VStack(alignment: .leading, spacing: 13) {
            Divider()
            HStack {
                Text("모델").font(.headline)
                Spacer()
                Picker("모델", selection: $s.plan.model) {
                    Text("Flare · 일반 생성").tag(Engine.flare)
                    Text("Sunburst · 정밀 편집").tag(Engine.sunburst)
                }.labelsHidden().frame(width: 204)
            }
            HStack {
                Text("출력 크기").font(.headline)
                Spacer()
                SizePicker(format: $s.plan.format).frame(width: 216)
            }
            if s.plan.format != s.plan.format.request {
                Text(s.plan.format.explanation).font(.caption).foregroundStyle(mint)
            }
            Toggle(
                "투명 배경 요청",
                isOn: Binding(get: { s.plan.transparent == true }, set: { s.plan.transparent = $0 ? true : nil }))
            Text("품질").font(.headline)
            Picker("품질", selection: $s.plan.quality) {
                ForEach(Quality.allCases, id: \.self) { q in Text(q.title).tag(q) }
            }.labelsHidden().pickerStyle(.segmented)
            HStack {
                Text("수량").font(.headline)
                Spacer()
                Text("\(s.count)장").monospacedDigit()
                Stepper("수량", value: $s.count, in: 1...20).labelsHidden()
            }
        }
    }
    var footer: some View {
        VStack(spacing: 10) {
            HStack {
                Text("예상 비용").foregroundStyle(secondaryInk)
                Spacer()
                Text(dollars(s.estimate)).font(.system(size: 16, weight: .semibold, design: .monospaced))
                    .foregroundStyle(s.fits ? mint : .orange)
            }.help("출력 \(dollars(s.plan.outputUSD * Double(s.count))) + 입력 여유분. 실제 청구액은 다를 수 있습니다.")
            if let block = s.spendBlock, !s.busy {
                VStack(alignment: .leading, spacing: 4) {
                    Label(block.title, systemImage: "exclamationmark.circle.fill").font(.headline).foregroundStyle(
                        .orange)
                    Text(block.detail).font(.callout).fixedSize(horizontal: false, vertical: true)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            Button {
                if s.busy {
                    s.stop = true
                } else if s.spendBlock != nil {
                    s.settings = true
                } else if let issue = s.saveIssue {
                    s.failure = issue
                } else if !s.unavailable.isEmpty {
                    s.failure = "원화가 변경되거나 이동했습니다. 연결 해제 후 확인한 파일을 다시 추가하세요."
                } else {
                    s.syncProfile()
                    if let issue = s.profileIssue {
                        s.failure = issue
                    } else if !s.hasKey || !s.fits {
                        s.settings = true
                    } else {
                        confirm = true
                    }
                }
            } label: {
                HStack {
                    Image(
                        systemName: s.busy
                            ? "stop.fill" : !s.fits ? "creditcard" : s.hasKey ? "sparkles" : "key.fill")
                    if s.busy {
                        Text(s.stop ? "현재 장 저장 후 중단" : "다음 장부터 중단")
                    } else if let block = s.spendBlock {
                        Text(block.action)
                    } else if !s.unavailable.isEmpty {
                        Text("참고 이미지 확인")
                    } else if s.loadingKey {
                        Text("키체인 응답 대기 중")
                    } else if !s.hasKey {
                        Text("API 키 연결하기")
                    } else {
                        Text("이미지 \(s.count)장 생성")
                    }
                }.font(.system(size: 15, weight: .bold)).foregroundStyle(ink).frame(maxWidth: .infinity).frame(
                    height: 44
                )
                .background(mint, in: RoundedRectangle(cornerRadius: 11)).contentShape(Rectangle())
            }.buttonStyle(.plain).disabled(s.busy ? s.stop : (s.hasKey && s.fits && s.needsPrompt))
        }.padding(.horizontal, 21).padding(.vertical, 16).overlay(alignment: .top) { Divider() }
    }
    var preview: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !s.batchStatus.isEmpty {
                HStack {
                    Text(s.batchStatus).font(.callout).lineLimit(2).textSelection(.enabled)
                    Spacer()
                    if !s.busy { Button("닫기") { s.batchStatus = "" }.buttonStyle(.plain) }
                }.padding(.horizontal, 12).padding(.vertical, 8).background(
                    mint.opacity(0.09), in: RoundedRectangle(cornerRadius: 8))
            } else {
                StylePanel(s: s)
            }
            HStack {
                Text("미리보기").font(.headline)
                if !s.progress.isEmpty {
                    if s.busy { ProgressView().controlSize(.small) }
                    Text(s.progress).foregroundStyle(mint).font(.callout)
                }
                Spacer()
                Button {
                    s.settings = true
                } label: {
                    VStack(alignment: .trailing, spacing: 2) {
                        if let block = s.spendBlock, block != .budget {
                            Text(block.title).foregroundStyle(.orange).bold()
                        }
                        Text("월 예산  \(dollars(s.spent))  /  $\(s.limit.formatted())").font(.caption)
                            .foregroundStyle(secondaryInk)
                    }.monospacedDigit()
                }.buttonStyle(.plain).disabled(s.busy).help("모든 프로젝트 합계 · 이 Mac의 Inkframe Public 기록 기준")
            }
            ZStack {
                RoundedRectangle(cornerRadius: 16).fill(panel.opacity(0.54))
                if let item = s.selected, let image = NSImage(contentsOf: item.image(s.library.root)) {
                    Image(nsImage: image).resizable().scaledToFit().padding(12).onTapGesture { zoom = true }
                } else {
                    VStack(spacing: 12) {
                        Landscape().frame(width: 192, height: 128)
                        Text(s.busy ? "장면을 만들고 있어요" : "첫 장면을 그려 보세요").font(.title3.weight(.semibold))
                        Text(s.activeType?.hint ?? "작업 유형을 선택하거나 직접 요청을 적어 주세요.").lineLimit(2)
                            .multilineTextAlignment(.center).foregroundStyle(secondaryInk).padding(.horizontal, 20)
                    }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity).overlay(
                RoundedRectangle(cornerRadius: 16).stroke(line))
            if let item = s.selected {
                HStack {
                    Text(
                        "\(item.plan.model.title) · \(item.plan.format.display) · \(item.plan.quality.title) · \(dollars(item.cost))"
                    ).font(.caption).foregroundStyle(secondaryInk)
                    Spacer()
                    Button("설정 재사용") { s.reuse(item) }.disabled(s.busy).help("생성 당시 설정을 복원합니다")
                    Button("이어서 편집") {
                        s.add([item.image(s.library.root)])
                        s.plan.model = .sunburst
                    }.disabled(s.busy || s.project.draft.files.count >= 4).help("이 결과를 참고 원화에 추가하고 정밀 편집으로 전환합니다")
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([item.image(s.library.root)])
                    } label: {
                        Image(systemName: "folder")
                    }.help("Finder에서 보기")
                }
            }
            HStack {
                Text("이 프로젝트의 작업").font(.headline)
                Text("\(s.entries.count)").foregroundStyle(secondaryInk)
                Spacer()
                Link("OpenAI 사용량 ↗", destination: usage).font(.callout)
            }
            ScrollView(.horizontal, showsIndicators: true) {
                LazyHStack(spacing: 10) {
                    ForEach(s.entries.prefix(100)) { item in
                        if let img = NSImage(contentsOf: item.image(s.library.root)) {
                            Button {
                                s.selected = item
                            } label: {
                                Image(nsImage: img).resizable().scaledToFill().frame(width: 78, height: 72)
                                    .clipShape(RoundedRectangle(cornerRadius: 10)).overlay(
                                        RoundedRectangle(cornerRadius: 10).strokeBorder(
                                            s.selected?.id == item.id ? mint : line, lineWidth: 2))
                            }.buttonStyle(.plain).help(item.plan.prompt)
                        }
                    }
                    if s.entries.isEmpty {
                        HStack(spacing: 13) {
                            Image(systemName: "photo.stack").font(.title2)
                            Text("생성한 이미지는 여기에 자동으로 저장됩니다.")
                        }.foregroundStyle(secondaryInk).padding(.horizontal, 5)
                    }
                }
            }.frame(height: 78)
        }.padding(23)
    }
}
