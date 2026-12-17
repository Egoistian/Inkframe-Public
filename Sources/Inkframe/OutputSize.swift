import ImageIO
import SwiftUI
import UniformTypeIdentifiers

// Profiles and batch jobs store dimensions as WIDTHxHEIGHT.
struct Format: Codable, Hashable {
    let width: Int
    let height: Int
    private init(_ w: Int, _ h: Int) {
        width = w
        height = h
    }
    static let square = Format(1024, 1024), wide = Format(1536, 1024), tall = Format(1024, 1536)
    static let large = Format(2048, 2048), scene = Format(2048, 1152), sheet = Format(2048, 1024)
    static let panorama = Format(3072, 1024), terrain = Format(3072, 512)
    static let allCases: [Format] = [.square, .wide, .tall, .large, .scene, .sheet, .panorama, .terrain]
    var title: String {
        switch self {
        case .square: "정사각형"
        case .wide: "가로"
        case .tall: "세로"
        case .large: "정사각형 2K"
        case .scene: "와이드 2K"
        case .sheet: "삼면도 2∶1"
        case .panorama: "배경 3∶1"
        case .terrain: "지형 6∶1"
        default: "사용자 지정"
        }
    }
    var display: String { "\(width) × \(height)" }
    var rawValue: String { "\(width)x\(height)" }
    init?(width: Int, height: Int) {
        guard (1...3840).contains(width), (1...3840).contains(height) else { return nil }
        self.init(width, height)
        let size = request
        guard size.width <= 3840, size.height <= 3840, size.width * size.height <= 8_294_400 else { return nil }
    }
    init(from decoder: Decoder) throws {
        let values = try decoder.singleValueContainer().decode(String.self).split(
            separator: "x", omittingEmptySubsequences: false)
        guard values.count == 2, let w = Int(values[0]), let h = Int(values[1]),
            let size = Format(width: w, height: h)
        else {
            throw Problem("출력 크기를 확인하세요.")
        }
        self = size
    }
    func encode(to encoder: Encoder) throws {
        var value = encoder.singleValueContainer()
        try value.encode(rawValue)
    }
    var request: Format {
        // Fit the desired area inside a valid API canvas. Scale small images down after generation.
        let w = max(Double(width), Double(height) / 3)
        let h = max(Double(height), Double(width) / 3)
        let factor = max(1, sqrt(655360 / (w * h)))
        func align(_ x: Double) -> Int { Int(ceil(x * factor / 16)) * 16 }
        return Format(align(w), align(h))
    }
    var crop: CGRect {
        let size = request
        let scale = min(Double(size.width) / Double(width), Double(size.height) / Double(height))
        let w = Int((Double(width) * scale).rounded())
        let h = Int((Double(height) * scale).rounded())
        return CGRect(
            x: (size.width - w) / 2, y: bottom ? size.height - h : (size.height - h) / 2, width: w, height: h)
    }
    var bottom: Bool { width > height * 3 }
    var method: String {
        let size = request
        let area = crop
        if self == size { return "직접 생성" }
        if Int(area.width) == size.width && Int(area.height) == size.height { return "비율 유지 축소" }
        return (bottom ? "하단" : "중앙") + " 자르기" + (Int(area.width) > width ? " 후 축소" : "")
    }
    var explanation: String {
        "API \(request.display) → \(method) → PNG \(display)"
    }
    var framing: String? {
        guard request != self else { return nil }
        let area = crop
        guard Int(area.width) != request.width || Int(area.height) != request.height else { return nil }
        let position = bottom ? "맨 아래" : "정중앙"
        return
            "[출력 구도]\n\(request.display) 화면에서 \(position) \(Int(area.width)) × \(Int(area.height)) 영역만 최종 사용한다. 해당 영역 안에 요청한 구도를 전부 배치하고 바깥은 비운다. 재단선, 테두리, 치수 표시는 넣지 않는다."
    }

    func exportPNG(_ bytes: Data) throws -> Data {
        guard self != request else { return bytes }
        let issue = Problem("생성된 원본의 크기 또는 PNG 변환을 확인하세요.")
        guard let src = CGImageSourceCreateWithData(bytes as CFData, nil),
            let input = CGImageSourceCreateImageAtIndex(src, 0, nil),
            input.width == request.width, input.height == request.height, let part = input.cropping(to: crop)
        else { throw issue }
        let result: CGImage
        if part.width == width && part.height == height {
            result = part
        } else {
            guard
                let ctx = CGContext(
                    data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { throw issue }
            ctx.interpolationQuality = .high
            ctx.draw(part, in: CGRect(x: 0, y: 0, width: width, height: height))
            guard let image = ctx.makeImage() else { throw issue }
            result = image
        }
        let data = NSMutableData()
        guard let target = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            throw issue
        }
        CGImageDestinationAddImage(target, result, nil)
        guard CGImageDestinationFinalize(target) else { throw issue }
        return data as Data
    }
}

struct SizePicker: View {
    @Binding var format: Format
    @State private var custom = false
    @State private var width = ""
    @State private var height = ""
    private var selected: Format? {
        guard let w = Int(width), let h = Int(height) else { return nil }
        return Format(width: w, height: h)
    }
    var body: some View {
        Menu {
            ForEach(Format.allCases, id: \.self) { f in
                Button((f == format ? "✓ " : "") + f.title + "   " + f.display) { format = f }
            }
            Divider()
            Button("픽셀 직접 입력…") {
                width = String(format.width)
                height = String(format.height)
                custom = true
            }
        } label: {
            Text(format.title + "  " + format.display).lineLimit(1)
        }
        .accessibilityLabel("출력 크기 " + format.display)
        .popover(isPresented: $custom) {
            VStack(alignment: .leading, spacing: 12) {
                Text("최종 PNG 크기").font(.headline)
                HStack {
                    TextField("가로", text: $width).accessibilityLabel("가로 픽셀")
                    Text("×")
                    TextField("세로", text: $height).accessibilityLabel("세로 픽셀")
                    Text("px")
                }.textFieldStyle(.roundedBorder)
                if let selected {
                    Text(selected.explanation).font(.callout).fixedSize(horizontal: false, vertical: true)
                    if selected != selected.request { Text("전체 원본도 별도 PNG로 보관합니다.").foregroundStyle(secondaryInk) }
                } else {
                    Text("각 변은 1~3840px, 생성 영역은 최대 829만 4400픽셀입니다.").foregroundStyle(.orange)
                }
                HStack {
                    Spacer()
                    Button("취소") { custom = false }.keyboardShortcut(.cancelAction)
                    Button("적용") {
                        if let selected { format = selected }
                        custom = false
                    }.disabled(selected == nil).keyboardShortcut(.defaultAction)
                }
            }.padding(16).frame(width: 340)
        }
    }
}
