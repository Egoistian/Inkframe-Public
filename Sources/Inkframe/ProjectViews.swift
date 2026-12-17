import SwiftUI

extension Project.Art {
    var color: Color {
        switch self {
        case .general: return mint
        case .watercolor: return Color(red: 0.77, green: 0.71, blue: 1)
        case .coral: return Color(red: 1, green: 0.67, blue: 0.53)
        case .night: return Color(red: 0.55, green: 0.78, blue: 1)
        case .meadow: return Color(red: 0.65, green: 0.87, blue: 0.48)
        }
    }
    var label: String {
        switch self {
        case .general: return "민트"
        case .watercolor: return "라벤더"
        case .coral: return "코랄"
        case .night: return "하늘"
        case .meadow: return "연두"
        }
    }
}
struct ProjectBadge: View {
    let project: Project
    var size: CGFloat = 34
    var body: some View {
        Image(systemName: project.icon).font(.system(size: size * 0.48, weight: .medium))
            .foregroundStyle(project.art.color)
            .frame(width: size, height: size)
            .background(project.art.color.opacity(0.13), in: RoundedRectangle(cornerRadius: size * 0.30))
    }
}
struct ProjectPicker: View {
    @ObservedObject var s: Studio
    @Binding var open: Bool
    @Binding var add: Bool
    @State private var query = ""
    @State private var archived = false
    var projects: [Project] {
        s.book.projects.filter { g in
            let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
            return (g.hidden == archived)
                && (term.isEmpty
                    || [g.name, g.kind.rawValue].joined(separator: " ").localizedCaseInsensitiveContains(term))
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("프로젝트").font(.title3.bold())
                Text("\(projects.count)").foregroundStyle(secondaryInk)
                Spacer()
                Button {
                    archived.toggle()
                } label: {
                    Label(archived ? "목록" : "보관함", systemImage: "archivebox")
                }.buttonStyle(.plain)
            }
            TextField("이름 또는 분류 검색", text: $query).textFieldStyle(.roundedBorder)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 3) {
                    if projects.isEmpty {
                        Text(archived ? "보관한 항목이 없습니다." : "검색 결과가 없습니다.").foregroundStyle(secondaryInk).padding(
                            .top)
                    }
                    ForEach(ProjectKind.allCases, id: \.self) { kind in
                        let matches = projects.filter { $0.kind == kind }
                        if !matches.isEmpty {
                            Text(kind.rawValue + "   \(matches.count)").font(.caption.weight(.semibold))
                                .foregroundStyle(secondaryInk).padding(.top, 7).padding(.bottom, 2)
                            ForEach(matches) { g in
                                Button {
                                    s.switchProject(g.id)
                                    open = false
                                } label: {
                                    HStack(spacing: 10) {
                                        ProjectBadge(project: g, size: 29)
                                        Text(g.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                                        Spacer()
                                        if archived {
                                            Text("복원").foregroundStyle(mint)
                                        } else if s.book.active == g.id {
                                            Image(systemName: "checkmark").foregroundStyle(mint)
                                        } else if !g.draft.plan.prompt.isEmpty {
                                            Image(systemName: "square.and.pencil").foregroundStyle(secondaryInk)
                                        }
                                    }.padding(.horizontal, 8).padding(.vertical, 5).background(
                                        s.book.active == g.id ? line : Color.clear,
                                        in: RoundedRectangle(cornerRadius: 9)
                                    ).contentShape(Rectangle())
                                }.buttonStyle(.plain).help(g.name)
                            }
                        }
                    }
                }
            }.frame(height: 337)
            Divider()
            Button {
                open = false
                add = true
            } label: {
                Label("새 프로젝트", systemImage: "plus.circle.fill").font(.headline).foregroundStyle(mint).frame(
                    maxWidth: .infinity
                ).padding(.vertical, 4)
            }.buttonStyle(.plain)
        }.frame(width: 315).padding(16).preferredColorScheme(.dark)
    }
}

struct ProjectHeader: View {
    @ObservedObject var s: Studio
    @State private var open = false
    @State private var add = false
    var body: some View {
        HStack(spacing: 10) {
            Button {
                open.toggle()
            } label: {
                HStack(spacing: 11) {
                    ProjectBadge(project: s.project, size: 32)
                    Text(s.project.name).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down").font(.caption.bold()).foregroundStyle(secondaryInk)
                }.padding(.leading, 4).padding(.trailing, 11).padding(.vertical, 4).background(
                    line, in: RoundedRectangle(cornerRadius: 11))
            }.help("프로젝트 전환 · ⌘P").keyboardShortcut("p").accessibilityLabel("프로젝트 선택 · \(s.project.name)")
                .popover(isPresented: $open, arrowEdge: .bottom) { ProjectPicker(s: s, open: $open, add: $add) }
            Button {
                add = true
            } label: {
                Image(systemName: "plus").font(.system(size: 14, weight: .medium)).frame(width: 24, height: 25)
                    .contentShape(Rectangle())
            }.help("새 프로젝트").accessibilityLabel("새 프로젝트")
        }.buttonStyle(.plain).disabled(s.busy)
            .sheet(isPresented: $add) { ProjectEditor(s: s, creating: true) }
    }
}
struct ProjectEditor: View {
    @ObservedObject var s: Studio
    let creating: Bool
    @Environment(\.dismiss) var dismiss
    @State private var name = ""
    @State private var kind = ProjectKind.game
    @State private var art = Project.Art.night
    @State private var direction = Direction()
    @State private var problem = ""
    @State private var archive = false
    @State private var sourcePath: String?
    func field(_ title: String, _ placeholder: String, _ value: Binding<String>, height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            ZStack(alignment: .topLeading) {
                if value.wrappedValue.isEmpty {
                    Text(placeholder).foregroundStyle(secondaryInk).padding(.leading, 12).padding(.top, 9)
                        .allowsHitTesting(false)
                }
                TextEditor(text: value).font(.system(size: 13)).lineSpacing(3).scrollContentBackground(.hidden)
                    .padding(6)
            }.frame(height: height).background(ink, in: RoundedRectangle(cornerRadius: 9))
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(creating ? "새 프로젝트" : "프로젝트 설정").font(.title2.bold())
                Spacer()
            }
            HStack {
                Text("원본 폴더").font(.headline)
                Text(sourcePath.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "연결 안 됨")
                    .lineLimit(1).truncationMode(.middle).help(sourcePath ?? "참고 이미지와 스킬의 프로젝트 선택에 사용합니다.")
                Spacer()
                if let path = sourcePath {
                    Button("열기") { NSWorkspace.shared.open(URL(fileURLWithPath: path, isDirectory: true)) }
                    Button("연결 해제") { sourcePath = nil }
                }
                Button("폴더 선택") {
                    let picker = NSOpenPanel()
                    picker.canChooseDirectories = true
                    picker.canChooseFiles = false
                    picker.allowsMultipleSelection = false
                    picker.message = "참고 이미지와 스킬에서 사용할 프로젝트 폴더를 선택하세요."
                    if picker.runModal() == .OK, let folder = picker.url {
                        sourcePath = folder.resolvingSymlinksInPath().standardizedFileURL.path
                    }
                }
            }
            HStack {
                TextField("프로젝트 이름", text: $name).textFieldStyle(.roundedBorder).frame(minWidth: 170)
                if creating {
                    Picker("분류", selection: $kind) {
                        ForEach(ProjectKind.allCases.filter { $0 != .general }, id: \.self) { k in
                            Text(k.rawValue).tag(k)
                        }
                    }.labelsHidden().frame(width: 111)
                }
                ForEach(Project.Art.allCases, id: \.self) { a in
                    Button {
                        art = a
                    } label: {
                        Circle().fill(a.color).frame(width: 18, height: 18).overlay {
                            if art == a {
                                Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(ink)
                            }
                        }
                    }.buttonStyle(.plain).help(a.label).accessibilityLabel(a.label)
                }
            }
            field("공통 그림체와 연출", "예  ·  종이의 여백, 차가운 새벽빛, 옅은 수채화", $direction.style, height: 95)
            field("피할 표현", "예  ·  과도한 광택, 화면 전체의 흐림", $direction.avoid, height: 61)
            field("작업 메모  ·  전송하지 않음", "검수 기준이나 작업 순서를 적어 두세요.", $direction.notes, height: 68)
            Text("그림체와 피할 표현은 각 요청에 함께 넣습니다. 미리보기에서 적용을 끌 수 있습니다.").font(.callout).foregroundStyle(secondaryInk)
            if !problem.isEmpty { Text(problem).foregroundStyle(.orange) }
            HStack {
                if !creating && s.book.active != Project.generalID {
                    Button("보관함으로 이동") { archive = true }.buttonStyle(.plain).foregroundStyle(secondaryInk)
                }
                Spacer()
                Button("취소") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(creating ? "만들기" : "설정 저장") {
                    do {
                        try s.editProject(
                            id: creating ? nil : s.book.active, name: name, art: art, direction: direction,
                            kind: kind, sourcePath: sourcePath)
                        dismiss()
                    } catch { problem = error.localizedDescription }
                }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction).disabled(
                    name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }.padding(25).frame(width: 555).background(panel)
            .onAppear {
                if !creating {
                    name = s.project.name
                    kind = s.project.kind
                    art = s.project.art
                    direction = s.project.direction
                    sourcePath = s.project.sourcePath
                }
            }
            .alert("이 프로젝트를 보관할까요?", isPresented: $archive) {
                Button("보관") {
                    s.archive()
                    dismiss()
                }
                Button("취소", role: .cancel) {}
            } message: {
                Text("저장된 설정과 작업물은 그대로 유지되고, 보관함에서 다시 열 수 있습니다.")
            }
    }
}
struct StylePanel: View {
    @ObservedObject var s: Studio
    @State private var editing = false
    @State private var reviewing = false
    var body: some View {
        let g = s.project
        let on = !g.direction.style.isEmpty || !g.direction.avoid.isEmpty
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                ProjectBadge(project: g)
                VStack(alignment: .leading, spacing: 2) {
                    Text(g.name).font(.headline).lineLimit(1)
                    Text("\(g.kind.rawValue)  ·  \(s.entries.count)장  ·  이번 달 \(dollars(s.projectCost))").font(
                        .caption
                    ).foregroundStyle(secondaryInk)
                }
                Spacer()
                if on {
                    Toggle("공통 지침", isOn: $s.useDirection).toggleStyle(.switch).controlSize(.small).tint(
                        g.art.color)
                }
                Button {
                    editing = true
                } label: {
                    Label("설정", systemImage: "slider.horizontal.3")
                }.help("이름, 그림체, 피할 표현, 작업 메모")
            }
            if let type = s.activeType {
                Text(type.title + "  ·  " + type.hint).font(.callout).foregroundStyle(mint).lineLimit(2)
            }
            Text(
                on && s.useDirection
                    ? (g.direction.style.isEmpty ? "피할 표현 · " + g.direction.avoid : g.direction.style) : "공통 지침 미적용"
            )
            .font(.callout).foregroundStyle(secondaryInk).lineLimit(2).lineSpacing(3).frame(
                maxWidth: .infinity, alignment: .leading)
            HStack {
                Text(
                    "\(s.refs.isEmpty ? "생성" : "편집")  ·  \(s.plan.model.title)  ·  \(s.plan.format.display)  ·  \(s.plan.quality.title)  ·  \(s.count)장  ·  참고 \(s.refs.count)장"
                )
                .font(.callout).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
                Spacer()
                Button("적용 설정 보기") {
                    s.syncProfile()
                    reviewing = true
                }.buttonStyle(.bordered).tint(mint).help("전송 내용 보기")
            }
            HStack {
                if let issue = s.saveIssue {
                    Text(issue).font(.caption).foregroundStyle(.orange).lineLimit(2)
                    Button("재시도") { s.persist() }
                } else {
                    Label("이 Mac에 자동 저장", systemImage: "checkmark.circle").font(.caption).foregroundStyle(
                        secondaryInk)
                }
                Spacer()
                if !s.unavailable.isEmpty { Text("참고 이미지 확인 필요").foregroundStyle(.orange) }
            }
        }.padding(15).background(g.art.color.opacity(0.055), in: RoundedRectangle(cornerRadius: 14)).overlay(
            RoundedRectangle(cornerRadius: 14).stroke(g.art.color.opacity(0.16))
        )
        .disabled(s.busy)
        .sheet(isPresented: $editing) { ProjectEditor(s: s, creating: false) }
        .sheet(isPresented: $reviewing) { RequestInspector(s: s, confirming: false) }
    }
}

struct RecipePicker: View {
    @ObservedObject var s: Studio
    @State private var editing = false
    @State private var name = ""
    @State private var problem = ""
    @State private var removing: Recipe?
    var body: some View {
        HStack {
            Menu {
                if s.project.recipes.isEmpty { Text("저장된 설정이 없습니다.") }
                ForEach(s.project.recipes) { item in
                    Button(item.title) { s.apply(item) }
                }
                if !s.project.recipes.isEmpty {
                    Divider()
                    Menu("목록에서 삭제") {
                        ForEach(s.project.recipes) { item in Button(item.title) { removing = item } }
                    }
                }
            } label: {
                Label("저장한 설정  \(s.project.recipes.count)", systemImage: "bookmark")
            }
            .frame(maxWidth: 187)
            Spacer()
            Button {
                name = ""
                problem = ""
                editing = true
            } label: {
                Label("현재 설정 저장", systemImage: "plus")
            }.buttonStyle(.plain).foregroundStyle(mint)
        }
        .alert(
            "저장한 설정을 삭제할까요?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            presenting: removing
        ) { item in
            Button("삭제", role: .destructive) { s.deleteRecipe(item.id) }
            Button("취소", role: .cancel) {}
        } message: { item in
            Text("‘\(item.title)’만 목록에서 제거합니다. 파일과 현재 작업은 유지됩니다.")
        }
        .sheet(isPresented: $editing) {
            VStack(alignment: .leading, spacing: 16) {
                Text("현재 설정 저장").font(.title2.bold())
                Text(s.project.name).foregroundStyle(mint)
                TextField("예  ·  스토어 배너 1안", text: $name).textFieldStyle(.roundedBorder)
                Text("프롬프트, 참고 이미지 경로, 모델, 크기, 품질, 수량과 작업 종류와 공통 지침 적용 여부를 함께 저장합니다. 공통 지침은 불러올 때의 최신 내용을 사용합니다.")
                    .foregroundStyle(secondaryInk).fixedSize(horizontal: false, vertical: true)
                if !problem.isEmpty { Text(problem).foregroundStyle(.orange) }
                HStack {
                    Spacer()
                    Button("취소") { editing = false }.keyboardShortcut(.cancelAction)
                    Button("저장") {
                        do {
                            try s.saveRecipe(name)
                            editing = false
                        } catch { problem = error.localizedDescription }
                    }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
                }
            }.padding(24).frame(width: 405).background(panel)
        }
    }
}
