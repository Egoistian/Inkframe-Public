import SwiftUI

struct TypeEditor: View {
    @ObservedObject var s: Studio
    @Environment(\.dismiss) private var dismiss
    @State private var profile: WorkProfile
    @State private var selected: String?
    @State private var deleting = false
    @State private var problem = ""
    @State private var initial: WorkProfile

    init(s: Studio) {
        self.s = s
        _profile = State(initialValue: s.project.profile)
        _initial = State(initialValue: s.project.profile)
        _selected = State(initialValue: s.activeType?.id ?? s.project.defaultType ?? s.project.workTypes.first?.id)
    }

    private func insert(_ item: WorkType) {
        var copy = item
        copy.id = UUID().uuidString
        let base = String(copy.title.prefix(29))
        var n = 2
        while profile.types.contains(where: { $0.title == copy.title }) {
            copy.title = "\(base) \(n)"
            n += 1
        }
        profile.types.append(copy)
        selected = copy.id
        problem = ""
    }
    private func save(apply: Bool) {
        do {
            guard s.project.profile == initial else { throw Problem("프로젝트 설정이 변경됐습니다. 창을 다시 열어 주세요.") }
            for i in profile.types.indices {
                profile.types[i].title = profile.types[i].title.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            try s.saveProfile(profile, select: apply ? selected : nil)
            dismiss()
        } catch { problem = error.localizedDescription }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                ProjectBadge(project: s.project, size: 36)
                VStack(alignment: .leading, spacing: 3) {
                    Text("작업 유형 관리").font(.title2.bold())
                    Text(s.project.name + "  ·  이 프로젝트에만 적용됩니다.").foregroundStyle(secondaryInk)
                }
                Spacer()
                Button("설정 파일 보기") { s.revealProfile() }
            }
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    List(profile.types, selection: $selected) { item in
                        HStack {
                            Image(systemName: "photo")
                            Text(item.title).lineLimit(1)
                            Spacer()
                            if profile.defaultType == item.id {
                                Image(systemName: "star.fill").foregroundStyle(.yellow).help("기본 유형")
                            }
                        }.tag(item.id).padding(.vertical, 5)
                    }.listStyle(.sidebar).scrollContentBackground(.hidden).background(
                        ink, in: RoundedRectangle(cornerRadius: 9))
                    HStack {
                        Menu("추가") {
                            Button("새 유형") {
                                insert(
                                    WorkType(
                                        title: "새 유형", instruction: "", format: s.plan.format, model: s.plan.model,
                                        quality: s.plan.quality))
                            }
                            Button("삼면도") {
                                insert(
                                    WorkType(
                                        title: "삼면도", instruction: Artwork.views, format: .sheet, transparent: true,
                                        remindReference: true))
                            }
                            Button("좌우 반복 배경") {
                                insert(
                                    WorkType(
                                        title: "좌우 반복 배경", instruction: Artwork.loop, format: .panorama))
                            }
                        }.fixedSize()
                        Button("복제") {
                            if let item = profile.types.first(where: { $0.id == selected }) { insert(item) }
                        }.disabled(selected == nil)
                        Spacer()
                        Button(role: .destructive) {
                            deleting = true
                        } label: {
                            Image(systemName: "trash")
                        }.help("유형 삭제").accessibilityLabel("유형 삭제").disabled(selected == nil)
                    }
                }.frame(width: 211)
                if let i = profile.types.firstIndex(where: { $0.id == selected }) {
                    let id = profile.types[i].id
                    // Resolve by ID on every access so a late TextEditor write cannot hit a different row.
                    let fallback = profile.types[i]
                    TypeFields(
                        type: Binding(
                            get: { profile.types.first { $0.id == id } ?? fallback },
                            set: { value in
                                if let index = profile.types.firstIndex(where: { $0.id == id }) {
                                    profile.types[index] = value
                                }
                            }), primary: $profile.defaultType
                    ).id(id)
                } else {
                    Text("추가 메뉴에서 작업 유형을 만드세요.").frame(maxWidth: .infinity)
                }
            }
            if !problem.isEmpty { Text(problem).foregroundStyle(.orange).lineLimit(3) }
            HStack {
                Text("직접 쓴 요청과 참고 이미지는 그대로 유지됩니다.").font(.caption).foregroundStyle(secondaryInk)
                Spacer()
                Button("취소") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("저장") { save(apply: false) }
                Button("저장하고 적용") { save(apply: true) }.buttonStyle(.borderedProminent).disabled(selected == nil)
            }
        }.padding(22).frame(width: 760, height: min(610, (NSScreen.main?.visibleFrame.height ?? 760) - 90))
            .background(panel)
            .interactiveDismissDisabled(profile != initial)
            .alert("선택한 유형을 목록에서 삭제할까요?", isPresented: $deleting) {
                Button("삭제", role: .destructive) {
                    if let recipe = s.project.recipes.first(where: { $0.draft.typeID == selected }) {
                        problem = "‘\(recipe.title)’에서 사용 중인 유형은 삭제할 수 없습니다."
                        return
                    }
                    profile.types.removeAll { $0.id == selected }
                    if profile.defaultType == selected { profile.defaultType = nil }
                    selected = profile.types.first?.id
                    problem = ""
                }
                Button("취소", role: .cancel) {}
            } message: {
                Text("저장하면 선택한 유형 지침만 삭제됩니다. 기존 결과는 보존됩니다.")
            }
    }
}

private struct TypeFields: View {
    @Binding var type: WorkType
    @Binding var primary: String?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                HStack {
                    TextField("유형 이름", text: $type.title).textFieldStyle(.roundedBorder)
                    Toggle(
                        "기본 유형", isOn: Binding(get: { primary == type.id }, set: { primary = $0 ? type.id : nil }))
                }
                TextField("한 줄 설명 · 화면에만 표시", text: $type.summary).textFieldStyle(.roundedBorder)
                Text("작업 지침  ·  전송 문구에 포함").font(.headline)
                TextEditor(text: $type.instruction).font(.body).scrollContentBackground(.hidden).padding(7)
                    .frame(height: 138).background(ink, in: RoundedRectangle(cornerRadius: 8))
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                    GridRow {
                        Text("크기")
                        SizePicker(format: $type.format)
                        Text("모델")
                        Picker("모델", selection: $type.model) {
                            Text("현재 값 유지").tag(nil as Engine?)
                            ForEach(Engine.allCases, id: \.self) { Text($0.title).tag(Optional($0)) }
                        }.labelsHidden()
                    }
                    GridRow {
                        Text("품질")
                        Picker("품질", selection: $type.quality) {
                            Text("현재 값 유지").tag(nil as Quality?)
                            ForEach(Quality.allCases, id: \.self) { Text($0.title).tag(Optional($0)) }
                        }.labelsHidden()
                        Text("공통 지침")
                        Picker("공통 지침", selection: $type.common) {
                            Text("현재 값 유지").tag(nil as Bool?)
                            Text("켜기").tag(Optional(true))
                            Text("끄기").tag(Optional(false))
                        }.labelsHidden()
                    }
                }
                if type.format != type.format.request {
                    Text(type.format.explanation).font(.caption).foregroundStyle(mint)
                }
                HStack(spacing: 16) {
                    Toggle(
                        "투명 배경",
                        isOn: Binding(
                            get: { type.transparent == true }, set: { type.transparent = $0 ? true : nil }))
                    Toggle("참고 이미지 안내", isOn: $type.remindReference)
                }
                Text("기본 유형은 ‘기본 적용’으로 불러옵니다. 좌우 연결이나 삼면도 구성은 작업 지침에 적어 주세요.").font(.caption).foregroundStyle(
                    secondaryInk
                ).fixedSize(horizontal: false, vertical: true)
            }.padding(3)
        }
    }
}
