import Foundation
import ImageIO
import UniformTypeIdentifiers

// Only this type can cross the boundary into the network client.
struct ReferenceUpload {
    struct File {
        let data: Data
        let filenameExtension: String
        let mime: String
    }

    let files: [File]

    init(_ references: [Reference]) throws {
        guard references.count <= 4, references.reduce(0, { $0 + $1.bytes.count }) <= 40_000_000 else {
            throw Problem("참고 이미지는 최대 4장, 전체 40MB까지 사용할 수 있습니다.")
        }
        var total = 0
        files = try references.map { reference in
            let copy = try autoreleasepool { try reference.uploadCopy() }
            total += copy.data.count
            guard total <= 40_000_000 else {
                throw Problem("메타데이터 제거 후 참고 이미지 합계가 40MB를 넘습니다. 크기나 장수를 줄여 주세요.")
            }
            return copy
        }
    }
}

private extension Reference {
    // Keep original bytes for local previews and SHA checks. Send only a new pixel buffer.
    func uploadCopy() throws -> ReferenceUpload.File {
        let failure = Problem("참고 이미지의 메타데이터를 제거하지 못해 전송을 중단했습니다. 4,800만 화소 이하 정지 이미지로 저장해 주세요.")
        guard let source = CGImageSourceCreateWithData(bytes as CFData, nil),
            CGImageSourceGetCount(source) == 1, CGImageSourceGetStatus(source) == .statusComplete,
            let identifier = CGImageSourceGetType(source) as String?,
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int,
            let height = properties[kCGImagePropertyPixelHeight] as? Int,
            width > 0, height > 0, width <= 48_000_000 / height
        else { throw failure }

        // ImageIO can return a partial raster for truncated inputs, even with a complete status.
        if identifier == UTType.png.identifier {
            guard bytes.suffix(12).elementsEqual([0, 0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130]) else { throw failure }
        } else if identifier == UTType.jpeg.identifier {
            guard bytes.suffix(2).elementsEqual([0xff, 0xd9]) else { throw failure }
        } else if identifier == UTType.webP.identifier {
            let declared = bytes.dropFirst(4).prefix(4).reversed().reduce(0) { $0 * 256 + Int($1) }
            guard bytes.count >= 12, declared + 8 == bytes.count else { throw failure }
        } else {
            throw failure
        }

        // Apply EXIF orientation before discarding the original metadata and color profile.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(width, height),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
            CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete,
            image.width * image.height == width * height,
            let color = CGColorSpace(name: CGColorSpace.sRGB),
            let bitmap = CGContext(
                data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                space: color, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw failure }
        bitmap.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let jpeg = identifier == UTType.jpeg.identifier
        let type: UTType = jpeg ? .jpeg : .png
        let buffer = NSMutableData()
        guard let pixels = bitmap.makeImage(),
            let destination = CGImageDestinationCreateWithData(buffer, type.identifier as CFString, 1, nil)
        else { throw failure }
        let encoding: [CFString: Any] = jpeg ? [kCGImageDestinationLossyCompressionQuality: 0.95] : [:]
        CGImageDestinationAddImage(destination, pixels, encoding as CFDictionary)
        guard CGImageDestinationFinalize(destination), buffer.length > 0 else { throw failure }
        guard buffer.length <= 20_000_000 else {
            throw Problem("메타데이터 제거 후 참고 이미지가 20MB를 넘습니다. 크기를 줄여 주세요.")
        }
        return ReferenceUpload.File(
            data: buffer as Data, filenameExtension: jpeg ? "jpg" : "png", mime: jpeg ? "image/jpeg" : "image/png")
    }
}
