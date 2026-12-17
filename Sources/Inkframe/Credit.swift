import SwiftUI

let grantURL = URL(string: "https://platform.openai.com/settings/organization/billing/credit-grants")!
let creditGuideURL = URL(string: "https://developers.openai.com/api/docs/guides/chatgpt-api-credits")!

enum SpendBlock: Equatable {
    case exhausted, budget

    var title: String {
        switch self {
        case .exhausted: "API 크레딧 소진"
        case .budget: "월 예산 초과 예상"
        }
    }
    var detail: String {
        switch self {
        case .exhausted: "OpenAI가 크레딧 소진을 알렸습니다. 공식 잔액과 결제 설정을 확인하세요."
        case .budget: "이번 작업의 예상 비용이 이 앱의 남은 월 예산을 넘습니다. 수량이나 품질을 낮춰 보세요."
        }
    }
    var action: String { self == .budget ? "월 예산 확인하기" : "크레딧 확인하기" }
    var message: String { title + "\n" + detail }
}

struct ExhaustedCredit: LocalizedError {
    var errorDescription: String? { SpendBlock.exhausted.message }
}

struct BillingNotice: View {
    var body: some View {
        Text("무료 크레딧 소진 시 유료 크레딧이 사용될 수 있습니다.")
            .font(.callout).foregroundStyle(secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct CreditPanel: View {
    @ObservedObject var s: Studio
    @State private var resume = false
    @State private var issue = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            BillingNotice()
            HStack {
                Link("공식 잔액 확인 ↗", destination: grantURL)
                Link("결제 설정 ↗", destination: billing)
                Spacer()
                Link("사용량 ↗", destination: usage)
                Link("무료 크레딧 안내 ↗", destination: creditGuideURL)
            }.font(.callout)
            if s.exhausted {
                Text(SpendBlock.exhausted.detail).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                Button("잔액 확인 후 중단 해제…") { resume = true }
                if !issue.isEmpty { Text(issue).foregroundStyle(.orange) }
            }
        }.alert("OpenAI에서 잔액을 확인했나요?", isPresented: $resume) {
            Button("취소", role: .cancel) {}
            Button("중단 해제") {
                do { try s.clearExhaustion() }
                catch { issue = "소진 상태를 해제하지 못했습니다. 저장 폴더를 확인하세요." }
            }
        } message: {
            Text("중단을 해제해도 요청을 다시 보내지 않습니다. 다음 생성 시 유료 크레딧이 사용될 수 있습니다.")
        }
    }
}
