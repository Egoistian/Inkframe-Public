import Foundation

enum ProjectKind: String, CaseIterable, Codable {
    case general = "일반"
    case game = "게임"
    case app = "앱"
    case design = "디자인"

    var icon: String {
        switch self {
        case .general: "square.stack"
        case .game: "gamecontroller"
        case .app: "app"
        case .design: "paintpalette"
        }
    }

    var templates: [WorkType] {
        switch self {
        case .general, .design:
            return [
                WorkType(
                    id: "illustration", title: "일러스트", instruction: "배경과 주제가 분명하게 구분되는 장면을 한 컷으로 구성한다.",
                    format: .wide),
                WorkType(
                    id: "poster", title: "포스터", instruction: "주제는 아래쪽에 배치하고 위쪽은 제목용 여백으로 남긴다. 글자는 그리지 않는다.",
                    format: .tall),
                WorkType(
                    id: "sticker", title: "스티커", instruction: "하나의 대상을 선명한 실루엣과 넉넉한 바깥 여백으로 표현한다.", format: .square,
                    transparent: true),
            ]
        case .app:
            return [
                WorkType(
                    id: "icon", title: "앱 아이콘",
                    instruction: "작은 크기에서도 읽히는 상징 하나를 정사각형 화면 중앙에 놓는다. 글자와 외부 프레임은 제외한다.", format: .square),
                WorkType(
                    id: "promo", title: "홍보 이미지", instruction: "세로형 홍보물에 사용할 배경을 그린다. 제품 화면을 합성할 수 있도록 중앙을 비운다.",
                    format: .tall),
                WorkType(
                    id: "banner", title: "배너", instruction: "주제는 오른쪽에 모으고 왼쪽에는 문구를 위한 여백을 남긴다.", format: .wide),
            ]
        case .game:
            return [
                WorkType(
                    id: "turnaround", title: "삼면도", instruction: Artwork.views, format: .sheet, transparent: true,
                    remindReference: true),
                WorkType(
                    id: "prop", title: "소품", instruction: "물체 하나가 온전히 보이도록 정면에서 약간 위쪽으로 시점을 잡는다. 주변 사물은 제외한다.",
                    format: .square, transparent: true),
                WorkType(
                    id: "scroll", title: "반복 배경", instruction: Artwork.loop, format: .panorama),
                WorkType(
                    id: "ground", title: "지형 타일", instruction: Artwork.loop + " 바닥을 제외한 부분은 투명하게 비운다.",
                    format: .terrain, transparent: true),
                WorkType(
                    id: "scene", title: "장면", instruction: "전경, 중경, 원경을 나누고 주인공이 들어갈 자리를 남긴다.", format: .scene),
            ]
        }
    }
}

extension ProjectBook {
    static func starter() -> Self {
        let workspace = Project(id: Project.generalID, name: "Studio", art: .general, kind: .general)
        return ProjectBook(projects: [workspace], active: workspace.id)
    }
}
