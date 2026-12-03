import Accelerate
import Foundation

extension PixelBuffer {
    /// Three box passes, which approach a Gaussian. Only pixels inside the rect are read or written, so nothing
    /// outside changes. `radiusX` and `radiusY` are box radii; 0 leaves that axis sharp. A text line passes a
    /// horizontal radius only, so each row keeps its color. The scratch copy is the size of the rect.
    mutating func blur(_ rect: PixelRect, radiusX: Int, radiusY: Int) {
        guard let r = clamped(rect), r.width > 1, r.height > 1 else { return }
        let kernelX = oddKernel(radiusX, limit: r.width)
        let kernelY = oddKernel(radiusY, limit: r.height)
        guard kernelX > 1 || kernelY > 1 else { return }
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
                // The kernel arguments are height, then width.
                vImageBoxConvolve_ARGB8888(&inPlace, &other, nil, 0, 0, kernelY, kernelX, nil, flags)
                vImageBoxConvolve_ARGB8888(&other, &inPlace, nil, 0, 0, kernelY, kernelX, nil, flags)
                vImageBoxConvolve_ARGB8888(&inPlace, &other, nil, 0, 0, kernelY, kernelX, nil, flags)
                vImageCopyBuffer(&other, &inPlace, 4, vImage_Flags(kvImageNoFlags))
            }
        }
    }

    /// The heavy area blur: radius grows with the short side, strong enough that text inside cannot be read back.
    mutating func blur(_ rect: PixelRect) {
        guard let r = clamped(rect) else { return }
        let radius = max(6, min(r.width, r.height) / 3)
        blur(rect, radiusX: radius, radiusY: radius)
    }

    /// Spreads each row sideways and leaves the row's color in place. `radius` 0 changes nothing.
    mutating func smearHorizontally(_ rect: PixelRect, radius: Int) {
        blur(rect, radiusX: radius, radiusY: 0)
    }

    /// vImage wants an odd kernel, and a kernel wider than the rect reads past it.
    private func oddKernel(_ radius: Int, limit: Int) -> UInt32 {
        let wanted = max(radius, 0) * 2 + 1
        let cap = limit % 2 == 0 ? max(limit - 1, 1) : limit
        return UInt32(max(1, min(wanted, cap)))
    }
}
