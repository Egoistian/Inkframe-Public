import SwiftUI

struct BatchInspector: View {
    @ObservedObject var s: Studio
    let batch: PreparedBatch
    @Environment(\.dismiss) private var dismiss
    @State private var selection: String?
    @State private var review = false
    var body: some View {
        let job = batch.jobs.first { $0.id == selection } ?? batch.jobs.first
        let allowed = batch.prefixCount(limit: s.batchAllowance)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(review ? "일괄 생성 전 확인" : "일괄 생성 목록").font(.title2.bold())
                Spacer()
                Text(batch.project).foregroundStyle(mint)
            }
            Text(batch.name).font(.headline)
            Text(
                "전체 \(batch.total)장   ·   저장 완료 \(batch.completed)장   ·   대기 \(batch.jobs.count)장"
            )
            HStack(alignment: .top, spacing: 16) {
                List(batch.jobs, selection: $selection) { item in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.title).lineLimit(1)
                        Text(item.id).font(.caption).foregroundStyle(.secondary)
                    }.tag(item.id)
                }.frame(width: 250)
                if let job {
                    VStack(alignment: .leading, spacing: 7) {
                        Text(
                            job.type + "   ·   " + job.plan.model.title + "   ·   " + job.plan.quality.title
                                + "   ·   " + dollars(job.estimate)
                        ).font(.headline)
                        Text(job.plan.format.explanation)
                        Text(
                            "첨부 \(job.draft.files.count)장   ·   "
                                + (job.plan.transparent == true ? "투명 배경" : "배경 자동")
                        ).font(.callout)
                        ForEach(job.draft.files) { file in
                            Text(file.url.lastPathComponent).help(file.url.path).font(.caption)
                        }
                        Divider()
                        ScrollView {
                            Text(job.plan.prompt).textSelection(.enabled).frame(
                                maxWidth: .infinity, alignment: .leading
                            ).lineSpacing(3)
                        }
                    }
                } else {
                    Text("모든 항목이 이미 저장되어 있습니다.")
                }
            }.frame(height: review ? 255 : 275)
            Divider()
            Text("위치와 작성자 정보를 제거한 사본을 보냅니다. 이미지에 보이는 정보는 그대로 남습니다.").font(.caption)
            Text("OpenAI에 전송할 참고 이미지 \(batch.references.count)개와 각 항목의 문구").font(.headline)
            ScrollView {
                VStack(alignment: .leading) {
                    ForEach(batch.references, id: \.self) { ref in Text(ref.path).textSelection(.enabled) }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.font(.caption).frame(height: 48)
            Text("월 사용액 \(dollars(s.spent)) / \(dollars(s.limit))   ·   남은 월 예산 \(dollars(s.batchAllowance))")
                .foregroundStyle(mint)
            Text("월 예산 기준 약 \(allowed)장. 한 장씩 저장하며 예상 비용이 남은 예산을 넘으면 다음 요청을 멈춥니다. 실제 청구액은 다를 수 있습니다.")
                .font(.callout).foregroundStyle(secondaryInk).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 4) {
                Text("대기 \(batch.jobs.count)장 총 예상 비용 \(dollars(batch.estimate))")
                    .foregroundStyle(mint).monospacedDigit()
                if review { BillingNotice() }
            }
            HStack {
                Button("취소") { dismiss() }.keyboardShortcut(.cancelAction)
                if review { Button("목록으로") { review = false } }
                Spacer()
                if !s.hasKey { Text("API 연결을 확인하세요.").foregroundStyle(.orange) }
                else if s.exhausted { Text(SpendBlock.exhausted.title).foregroundStyle(.orange) }
                if review {
                    Button("일괄 생성 시작") {
                        dismiss()
                        Task { await s.startBatch(batch) }
                    }.buttonStyle(.borderedProminent).disabled(!s.hasKey || s.loadingKey || allowed == 0 || s.busy)
                } else {
                    Button("생성 조건 확인") { review = true }.buttonStyle(.borderedProminent).disabled(
                        !s.hasKey || s.loadingKey || allowed == 0 || s.busy)
                }
            }
        }.padding(22).frame(width: 840).background(ink)
    }
}
