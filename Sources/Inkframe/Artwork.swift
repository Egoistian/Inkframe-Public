import Foundation

enum Artwork {
    static let views = "한 대상의 정면, 측면, 후면을 같은 크기의 정투영으로 나란히 그린다. 각 시점에서 바닥선과 세부 요소의 높이를 일치시키고 글자와 구분선을 제외한다."
    static let loop = "가로로 무한 반복할 배경 한 주기를 만든다. 왼쪽과 오른쪽 가장자리에서 같은 높이의 색, 밝기, 투명도와 윤곽선이 이어져야 한다. 테두리나 여백은 넣지 않는다."
}

extension Project {
    func composed(_ draft: Draft) -> Plan {
        var plan = direction.composed(draft)
        let frame = draft.verbatimPrompt ? nil : plan.format.framing
        if let frame {
            plan.prompt = frame + (plan.prompt.isEmpty ? "" : "\n\n" + plan.prompt)
        }
        guard let task = type(for: draft) else { return plan }
        let header = "[\(task.title)]\n\(task.instruction)"
        if plan.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            plan.prompt = header
        } else {
            let body = plan.prompt == draft.plan.prompt ? "[이번 요청]\n" + plan.prompt : plan.prompt
            plan.prompt = header + "\n\n" + body
        }
        return plan
    }
}
