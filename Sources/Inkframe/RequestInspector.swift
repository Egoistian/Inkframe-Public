import AppKit
import SwiftUI

struct RequestInspector: View {
    @ObservedObject var s: Studio
    let confirming: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false
    var body: some View {
        let plan = s.rendered
        let direction = s.project.direction
        let enabled =
            s.useDirection
            && !(direction.style + direction.avoid).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Text(confirming ? "생성 전 확인" : "현재 그림의 적용 설정").font(.title2.bold())
                Spacer()
                Text(s.project.name).foregroundStyle(mint)
            }
            HStack(spacing: 12) {
                Text(s.refs.isEmpty ? "새 그림 생성" : "참고 이미지 편집").bold()
                Text(
                    "\(plan.model.title)  ·  \(plan.format.display)  ·  \(plan.quality.title)  ·  PNG  ·  \(s.count)장"
                )
            }
            Text("\(plan.model.rawValue)   /   \(plan.quality.rawValue)   /   한 번에 한 장씩 \(s.count)회 요청").font(
                .caption
            ).foregroundStyle(secondaryInk)
            Text(plan.format.explanation + (plan.transparent == true ? "  ·  투명 배경 요청" : "  ·  배경 자동")).font(
                .callout
            ).foregroundStyle(mint)
            Divider()
            HStack {
                if let active = s.activeType { Text(active.title).lineLimit(1).foregroundStyle(mint) }
                Text(enabled ? "공통 지침 켜짐" : "공통 지침 미적용")
                Text("참고 이미지 \(s.refs.count)장")
                Spacer()
                Button(copied ? "복사됨" : "전송 문구 복사") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(plan.prompt, forType: .string)
                    copied = true
                }.disabled(plan.prompt.isEmpty)
            }
            if !s.refs.isEmpty {
                HStack(alignment: .top) {
                    ForEach(s.refs) { file in
                        VStack {
                            if let img = NSImage(data: file.bytes) {
                                Image(nsImage: img).resizable().scaledToFit().frame(height: 62)
                            }
                            Text(file.url.lastPathComponent).lineLimit(1).truncationMode(.middle).font(.caption)
                        }.frame(maxWidth: 135).help(file.url.path)
                    }
                }
            }
            if !s.unavailable.isEmpty {
                Text(
                    "전송 중지 · 이동 또는 변경된 파일 " + s.unavailable.map { $0.url.lastPathComponent }.joined(separator: ", ")
                ).foregroundStyle(.orange)
            }
            if !s.plan.prompt.isEmpty {
                Text("이번 요청  ·  " + s.plan.prompt).lineLimit(2).textSelection(.enabled)
            }
            Text("OpenAI에 전송할 문구").font(.headline)
            ScrollView {
                Text(plan.prompt.isEmpty ? "아직 작성된 내용이 없습니다." : plan.prompt)
                    .textSelection(.enabled).lineSpacing(4).frame(maxWidth: .infinity, alignment: .leading).padding(
                        14)
            }.frame(maxWidth: .infinity, maxHeight: .infinity).background(
                ink, in: RoundedRectangle(cornerRadius: 10))
            if s.needsPrompt {
                Text("이번 요청을 입력해야 생성할 수 있습니다.").foregroundStyle(.orange)
            }
            if plan.format != plan.format.request {
                Text("원본 PNG를 별도 보관합니다. 예상 비용은 API 생성 크기 기준입니다.").foregroundStyle(.orange).font(.caption)
            }
            Text("작업 메모와 원본 경로는 전송하지 않습니다. 참고 이미지는 위치와 작성자 정보를 제거한 사본을 보냅니다. 사진에 보이는 정보는 그대로 남습니다.").font(.caption).foregroundStyle(
                secondaryInk)
            if confirming, let block = s.spendBlock {
                Label(block.title + "  ·  " + block.detail, systemImage: "exclamationmark.circle.fill")
                    .foregroundStyle(.orange).font(.callout).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("입력 포함 예상 \(dollars(s.estimate))").foregroundStyle(mint).monospacedDigit()
                    if confirming { BillingNotice() }
                }
                Spacer()
                Button(confirming ? "취소" : "닫기") { dismiss() }.keyboardShortcut(.cancelAction)
                if confirming {
                    Button(s.refs.isEmpty ? "생성 시작" : "편집 시작") {
                        dismiss()
                        Task { await s.generate() }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!s.hasKey || s.loadingKey || !s.unavailable.isEmpty || s.busy || !s.fits || s.needsPrompt)
                }
            }
        }.padding(22).frame(width: 620, height: min(640, (NSScreen.main?.visibleFrame.height ?? 760) - 95))
            .background(panel)
    }
}

struct ArtworkPicker: View {
    @ObservedObject var s: Studio
    @State private var editing = false
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Picker("작업 유형", selection: $s.selectedType) {
                    Text("직접 설정").tag("")
                    ForEach(s.project.workTypes) { type in
                        Text((type.id == s.project.defaultType ? "★ " : "") + type.title).tag(type.id)
                    }
                }
                Button("유형 관리") {
                    s.syncProfile()
                    editing = true
                }
            }
            HStack {
                if let id = s.project.defaultType {
                    Button("기본 적용") { s.selectedType = id }
                }
                if let folder = s.project.sourceFolder {
                    Button("원본 폴더") { NSWorkspace.shared.open(folder) }
                }
                Spacer()
                Button {
                    s.syncProfile()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }.help("설정 파일 다시 읽기").accessibilityLabel("설정 파일 다시 읽기")
            }.controlSize(.small)
            if let issue = s.profileIssue {
                Text(issue + " 기존 설정을 유지합니다.").font(.caption).foregroundStyle(.orange)
            }
            if let type = s.activeType, type.format != s.plan.format {
                Text("유형 기본 크기 \(type.format.display) · 현재 \(s.plan.format.display)").font(.caption)
                    .foregroundStyle(secondaryInk)
            }
            if s.activeType?.remindReference == true && s.refs.isEmpty {
                Text("기준 원화가 필요하면 직접 첨부하세요. 현재 첨부 0장").font(.caption).foregroundStyle(secondaryInk)
            }
        }.sheet(isPresented: $editing) { TypeEditor(s: s) }
    }
}
