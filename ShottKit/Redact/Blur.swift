import Accelerate
import Foundation

extension PixelBuffer {
    /// Blurs `rect` with three box passes, which approach a Gaussian. Only pixels inside the rect are read or
    /// written (edges extend inside the rect), so nothing outside bleeds in and nothing outside changes. The radius
    /// grows with the rect's short side, so a line of text is smeared well past its own height and cannot be read
    /// back. vImage does the passes; the scratch copy is the size of the rect, not the image.
    mutating func blur(_ rect: PixelRect) {
        guard let r = clamped(rect), r.width > 1, r.height > 1 else { return }
        let radius = max(6, min(r.width, r.height) / 3)
        let kernel = UInt32(2 * radius + 1)
        let rowBytes = width * 4
        let rectRowBytes = r.width * 4
        let flags = vImage_Flags(kvImageEdgeExtend)
        var scratch = [UInt8](repeating: 0, count: rectRowBytes * r.height)
        bytes.withUnsafeMutableBytes { image in
            scratch.withUnsafeMutableBytes { temp in
                guard let base = image.baseAddress, let tempBase = temp.baseAddress else { return }
                var inPlace = vImage_Buffer(
                    data: base + r.y * rowBytes + r.x * 4, height: vImagePixelCount(r.height),
                    width: vImagePixelCount(r.width), rowBytes: rowBytes)
                var other = vImage_Buffer(
                    data: tempBase, height: vImagePixelCount(r.height), width: vImagePixelCount(r.width),
                    rowBytes: rectRowBytes)
                vImageBoxConvolve_ARGB8888(&inPlace, &other, nil, 0, 0, kernel, kernel, nil, flags)
                vImageBoxConvolve_ARGB8888(&other, &inPlace, nil, 0, 0, kernel, kernel, nil, flags)
                vImageBoxConvolve_ARGB8888(&inPlace, &other, nil, 0, 0, kernel, kernel, nil, flags)
                vImageCopyBuffer(&other, &inPlace, 4, vImage_Flags(kvImageNoFlags))
            }
        }
    }
}
