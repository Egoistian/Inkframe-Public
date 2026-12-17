import SwiftUI

struct Preferences: View {
    @ObservedObject var s: Studio
    @State private var value = ""
    @State private var checking = false
    @State private var result = ""
    @State private var budget = ""
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("API 연결 및 예산").font(.title2.bold())
                Spacer()
                Image(systemName: "lock.shield").font(.title2).foregroundStyle(mint)
            }
            Divider()
            ScrollView {
                options.padding(.trailing, 6)
            }
            Divider()
            HStack {
                Spacer()
                Button("닫기") { dismiss() }.keyboardShortcut(.cancelAction).disabled(checking)
                Button("예산 저장") {
                    guard let b = Double(budget), b > 0, b.isFinite, b <= 10000 else {
                        result = "예산을 0달러 초과 10,000달러 이하로 입력하세요."
                        return
                    }
                    s.limit = b
                    dismiss()
                }.buttonStyle(.borderedProminent).disabled(checking || !value.isEmpty)
            }
        }.padding(24).frame(width: 520, height: min(500, (NSScreen.main?.visibleFrame.height ?? 820) - 90))
            .background(panel).onAppear { budget = String(s.limit) }
            .interactiveDismissDisabled(checking)
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("OpenAI API 키").font(.headline)
                Spacer()
                Text(s.source).foregroundStyle(secondaryInk)
            }
            SecureField(s.hasKey ? "새 키를 입력하면 기존 연결을 변경합니다" : "이 Mac에서만 입력하세요", text: $value).textFieldStyle(
                .roundedBorder
            ).disabled(checking)
            Text("Codex와 Claude Code는 프롬프트와 설정을 전달합니다. 이미지 생성·편집에는 이 앱의 OpenAI API 키와 GPT Image를 사용합니다. 확인한 키는 Mac 키체인에 저장됩니다.").foregroundStyle(secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Link("키 관리 ↗", destination: models)
                Spacer()
                if checking { ProgressView().controlSize(.small) }
                Button("모델 접근 확인") {
                    checking = true
                    result = ""
                    Task {
                        defer { checking = false }
                        do {
                            try await s.verify(value)
                            value = ""
                            result = "\(s.plan.model.title) 모델 조회 성공 · 이미지 생성과 크레딧 잔액은 별도입니다."
                        } catch { result = error.localizedDescription }
                    }
                }.disabled(checking || s.loadingKey)
            }
            if s.loadingKey { Text("macOS 키체인 응답 대기 중 · 창을 닫고 프로젝트 작업을 계속할 수 있습니다.").foregroundStyle(mint) }
            if !result.isEmpty {
                Text(result).foregroundStyle(secondaryInk).fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            CreditPanel(s: s)
            Divider()
            HStack {
                Text("월 예산 알림 및 중단 기준").font(.headline)
                Spacer()
                Text("$")
                TextField("5", text: $budget).frame(width: 78).textFieldStyle(.roundedBorder)
            }
            if s.spendBlock == .budget {
                Text(SpendBlock.budget.message).foregroundStyle(.orange).font(.callout).fixedSize(
                    horizontal: false, vertical: true)
            }
            Text("이번 달 로컬 기록  \(dollars(s.spent))").foregroundStyle(mint).monospacedDigit()
            Text("이 Mac의 이번 달 기록을 기준으로 예상 비용이 남은 예산을 넘으면 다음 요청을 멈춥니다. 계정 전체의 청구 한도와는 별개입니다.")
                .foregroundStyle(secondaryInk).fixedSize(horizontal: false, vertical: true)
        }
    }
}
struct Landscape: View {
    var body: some View {
        Canvas { c, size in
            c.scaleBy(x: size.width / 224, y: size.height / 152)
            let sky = Path(roundedRect: CGRect(x: 16, y: 9, width: 192, height: 130), cornerRadius: 18)
            c.clip(to: sky)
            c.fill(
                sky,
                with: .linearGradient(
                    Gradient(colors: [
                        Color(red: 0.12, green: 0.2, blue: 0.32), Color(red: 0.24, green: 0.52, blue: 0.57),
                        Color(red: 0.96, green: 0.71, blue: 0.54),
                    ]), startPoint: CGPoint(x: 0, y: 9), endPoint: CGPoint(x: 0, y: 139)))
            for i in 0...28 {
                let x: Int = (i * 47) % 180 + 23
                let y: Int = (i * i * 13 + i * 7) % 63 + 14
                let p = CGPoint(x: CGFloat(x), y: CGFloat(y))
                c.fill(
                    Path(
                        ellipseIn: CGRect(
                            origin: p, size: CGSize(width: i % 3 == 0 ? 2 : 1, height: i % 3 == 0 ? 2 : 1))),
                    with: .color(.white.opacity(0.72)))
            }
            for (radius, alpha) in [(37.0, 0.06), (29, 0.09), (21, 1.0)] {
                c.fill(
                    Path(ellipseIn: CGRect(x: 144 - radius, y: 60 - radius, width: radius * 2, height: radius * 2)),
                    with: .color(Color(red: 1, green: 0.92, blue: 0.75).opacity(alpha)))
            }
            func hills(_ pts: [CGPoint], _ color: Color) {
                var p = Path()
                p.move(to: CGPoint(x: 0, y: 152))
                p.addLines(pts)
                p.addLine(to: CGPoint(x: 224, y: 152))
                p.closeSubpath()
                c.fill(p, with: .color(color))
            }
            hills(
                [
                    .init(x: 0, y: 97), .init(x: 64, y: 50), .init(x: 98, y: 80), .init(x: 112, y: 72),
                    .init(x: 142, y: 95), .init(x: 201, y: 60), .init(x: 224, y: 96),
                ], Color(red: 0.2, green: 0.39, blue: 0.45))
            hills(
                [
                    .init(x: 0, y: 78), .init(x: 48, y: 91), .init(x: 88, y: 80), .init(x: 152, y: 116),
                    .init(x: 224, y: 86),
                ], Color(red: 0.12, green: 0.29, blue: 0.36))
            hills(
                [.init(x: 0, y: 125), .init(x: 48, y: 115), .init(x: 102, y: 123), .init(x: 224, y: 78)],
                Color(red: 0.065, green: 0.18, blue: 0.23))
            for i in 0...36 {
                let x = CGFloat(16 + i * 5)
                let y = 135 - abs(97 - x) * 0.20
                let height: Int = 5 + (i * i * 3 + 7 * i) % 31
                let h = CGFloat(height)
                var tree = Path()
                tree.addLines([CGPoint(x: x - 8, y: y + 9), .init(x: x, y: y - h), .init(x: x + 8, y: y + 9)])
                tree.addRect(CGRect(x: x - 6, y: y + 7, width: 12, height: 40))
                c.fill(tree, with: .color(Color(red: 0.04, green: 0.13, blue: 0.18)))
            }
        }
    }
}
