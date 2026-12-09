import CoreGraphics
import UIKit

/// Draws the backdrop, the card (the screenshot and its inset margin), its shadow and the screenshot onto a transparent
/// canvas.
/// Core Graphics does the composition; Core Image only blurs. All geometry is derived from the canvas size,
/// so a preview at any maxPixel looks like the export.
enum BackdropRenderer {
    static let radiusFraction = 0.25
    static let shadowBlurFraction = 0.08
    static let wallpaperBlurFraction = 0.03
    /// Inside the card the screenshot's corners are the card's minus the inset, but never under this share of them.
    static let imageRadiusFloor = 0.5
    /// The screenshot is drawn down to this many pixels square to read the color of its edge.
    static let edgeSampleSide = 32
    static let meshSide = 96
    /// A wallpaper or photo is blurred from a copy whose short side is at most this, and the blurred copy is drawn
    /// up, so the blur never holds a canvas-size copy.
    static let blurLayerSide = 1024.0
    /// Blurs closer together than this ratio share one blurred picture: the blur is rounded to a power of it. A
    /// blur 2.5% off cannot be told from the exact one, and a padding step then finds the picture already blurred.
    static let blurStepRatio = 1.05
    /// A heavy blur is made from a copy halved until the blur is under twice this many of the copy's pixels. A
    /// picture blurred this much holds nothing the smaller copy cannot, and the blur has fewer pixels to make.
    static let blurWorkingSigma = 4.0

    /// One screenshot to draw: its marked pixels, where they land and the card around them, in canvas pixels with a
    /// top-left origin, and the card's clockwise tilt about its center.
    struct Card {
        var image: CGImage
        var imageRect: CGRect
        var cardRect: CGRect
        var rotation: Double = 0
    }

    /// The cards in order, later ones on top. With no backdrop the canvas stays transparent around the screenshots,
    /// which are drawn bare: no margin, corners or shadow. `overlay` draws over every card, in canvas pixels with a
    /// top-left origin, inside the backdrop's rounded corners: the marks go there, so they draw on the backdrop too.
    static func render(
        cards: [Card], backdrop: Backdrop?, canvas: PixelSize, photos: PhotoBackdropStore = .shared,
        cache: RenderCache? = nil, overlay: (CGContext) -> Void = { _ in }
    ) throws -> CGImage {
        let ctx = try Raster.makeContext(width: canvas.width, height: canvas.height)
        let bounds = CGRect(x: 0, y: 0, width: canvas.width, height: canvas.height)

        if let backdrop {
            let outerRadius =
                Layout.clamp(backdrop.outerRadius, 0, 1) * radiusFraction * Double(min(canvas.width, canvas.height))
            if outerRadius > 0 {
                ctx.addPath(Raster.roundedPath(bounds, radius: outerRadius))
                ctx.clip()
            }
            try drawFill(backdrop.fill, photos: photos, cache: cache, in: ctx, bounds: bounds)
        }
        for card in cards {
            let cardRect = flipped(card.cardRect, in: bounds)
            let imageRect = flipped(card.imageRect, in: bounds)
            ctx.saveGState()
            if card.rotation != 0 {
                // The context's y runs up, so a clockwise tilt on screen is a negative angle here.
                ctx.translateBy(x: cardRect.midX, y: cardRect.midY)
                ctx.rotate(by: -card.rotation)
                ctx.translateBy(x: -cardRect.midX, y: -cardRect.midY)
            }
            if let backdrop {
                try drawSubject(
                    card.image, backdrop: backdrop, imageRect: imageRect, cardRect: cardRect, cache: cache, in: ctx)
            } else {
                ctx.draw(card.image, in: imageRect)
            }
            ctx.restoreGState()
        }
        ctx.saveGState()
        ctx.translateBy(x: 0, y: bounds.height)
        ctx.scaleBy(x: 1, y: -1)
        overlay(ctx)
        ctx.restoreGState()
        return try Raster.finish(ctx)
    }

    // MARK: Fill

    static func gradientColors(presetID: String, swapped: Bool) -> [RGBA] {
        let preset = BackdropPresets.gradients.first { $0.id == presetID } ?? BackdropPresets.gradients[0]
        return swapped ? preset.colors.reversed() : preset.colors
    }

    private static func drawFill(
        _ fill: Fill, photos: PhotoBackdropStore, cache: RenderCache?, in ctx: CGContext, bounds: CGRect
    ) throws {
        switch fill {
        case .solid(let color):
            ctx.setFillColor(Raster.color(color))
            ctx.fill(bounds)
        case .gradient(let presetID, let style, let swapped, let angle):
            let colors = gradientColors(presetID: presetID, swapped: swapped)
            switch style {
            case .linear: drawLinear(colors, angle: angle, in: ctx, bounds: bounds)
            case .mesh: ctx.draw(try meshImage(colors, angle: angle), in: bounds)
            }
        case .wallpaper(let wallpaperID, let blur):
            guard let wallpaper = Wallpaper.image(named: wallpaperID)?.cgImage else {
                drawDefaultFill(in: ctx, bounds: bounds)
                return
            }
            let id = "wallpaper:\(wallpaperID)"
            try drawWallpaper(wallpaper, id: id, blur: blur, cache: cache, in: ctx, bounds: bounds)
        case .photo(let photoID, let blur):
            guard let photo = photos.image(id: photoID) else {
                drawDefaultFill(in: ctx, bounds: bounds)
                return
            }
            let id = "photo:\(photoID)"
            try drawWallpaper(photo, id: id, blur: blur, cache: cache, in: ctx, bounds: bounds)
        }
    }

    /// What a wallpaper or photo that cannot be found draws instead: the first gradient, the default backdrop's fill.
    private static func drawDefaultFill(in ctx: CGContext, bounds: CGRect) {
        drawLinear(BackdropPresets.gradients[0].colors, angle: 0, in: ctx, bounds: bounds)
    }

    /// angle 0 runs top to bottom; 90 runs left to right (degrees, clockwise).
    private static func drawLinear(_ colors: [RGBA], angle: Double, in ctx: CGContext, bounds: CGRect) {
        guard
            let gradient = CGGradient(
                colorsSpace: Raster.srgb, colors: colors.map { Raster.color($0) } as CFArray, locations: nil
            )
        else { return }
        let radians = angle * .pi / 180
        let direction = CGVector(dx: sin(radians), dy: -cos(radians))
        let length = abs(bounds.width * sin(radians)) + abs(bounds.height * cos(radians))
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: center.x - direction.dx * length / 2, y: center.y - direction.dy * length / 2),
            end: CGPoint(x: center.x + direction.dx * length / 2, y: center.y + direction.dy * length / 2),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
    }

    /// A wallpaper or photo filling `bounds`, blurred. The blur is the costly part, and its strength follows the
    /// canvas: a share of the canvas's short side. In the picture's own pixels that is a share of the picture's short
    /// side that changes only with the shape of the canvas, not its size, so the whole picture is blurred once for
    /// that share, rounded to a step (`blurStep`), `cache` keeps it, and every canvas only draws it scaled and cut.
    /// A padding step is then a draw, not a blur. A hit is the picture a miss would make, so the cache never changes
    /// the render. The whole picture is blurred, so the blur at a cut edge reads the picture past the cut.
    static func drawWallpaper(
        _ wallpaper: CGImage, id: String, blur: Double, cache: RenderCache?, in ctx: CGContext, bounds: CGRect
    ) throws {
        let rect = fillRect(of: wallpaper, in: bounds)
        let sigma = Layout.clamp(blur, 0, 1) * wallpaperBlurFraction * Double(min(bounds.width, bounds.height))
        guard sigma > 0.3 else {
            ctx.draw(wallpaper, in: rect)
            return
        }
        let short = Double(min(wallpaper.width, wallpaper.height))
        let step = blurStep(share: sigma * Double(wallpaper.width) / Double(rect.width) / short)
        func blurred() throws -> CGImage { try blurredPicture(of: wallpaper, step: step) }
        let key = RenderCache.BackdropKey(
            fillID: id, source: PixelSize(width: wallpaper.width, height: wallpaper.height), step: step)
        let picture = try cache?.blurredBackdrop(for: key, blur: blurred) ?? blurred()
        ctx.draw(picture, in: rect)
    }

    /// Where `picture` lands when it fills `bounds`, centered and cut on its longer axis.
    static func fillRect(of picture: CGImage, in bounds: CGRect) -> CGRect {
        let fill = max(bounds.width / Double(picture.width), bounds.height / Double(picture.height))
        let size = CGSize(width: Double(picture.width) * fill, height: Double(picture.height) * fill)
        return CGRect(
            x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2, width: size.width, height: size.height)
    }

    /// The step of a blur whose sigma is `share` of the picture's short side: the nearest power of `blurStepRatio`.
    static func blurStep(share: Double) -> Int {
        Int((log(share) / log(blurStepRatio)).rounded())
    }

    /// The whole of `wallpaper` blurred by `step`, at the size the blur is made at: the short side at most
    /// `blurLayerSide`, halved while the blur stays over twice `blurWorkingSigma` of its pixels. Drawn into the
    /// picture's fill rect it is the blurred backdrop.
    static func blurredPicture(of wallpaper: CGImage, step: Int) throws -> CGImage {
        let short = Double(min(wallpaper.width, wallpaper.height))
        let sigma = pow(blurStepRatio, Double(step)) * short
        var scale = min(1, blurLayerSide / short)
        while sigma * scale >= 2 * blurWorkingSigma { scale /= 2 }
        let size = PixelSize(
            width: max(1, Int((Double(wallpaper.width) * scale).rounded())),
            height: max(1, Int((Double(wallpaper.height) * scale).rounded())))
        return Raster.blurred(try Raster.scaled(wallpaper, to: size), sigma: sigma * scale)
    }

    // MARK: Mesh

    /// MeshGradient needs ImageRenderer, which is main-actor only, so the 3x3 mesh is evaluated here instead:
    /// eased bilinear blending of nine control colors into a small bitmap that Core Graphics upsamples smoothly.
    /// It stays synchronous, pure and callable off the main thread.
    static func meshImage(_ colors: [RGBA], angle: Double, side: Int = meshSide) throws -> CGImage {
        let ctx = try Raster.makeContext(width: side, height: side)
        guard let data = ctx.data else { throw RasterError.noBackingStore }
        let pixels = data.assumingMemoryBound(to: UInt8.self)
        let bytesPerRow = ctx.bytesPerRow

        let grid: [[RGBA]] = meshStops.map { row in row.map { color(at: $0, in: colors) } }
        let radians = angle * .pi / 180
        let cosA = cos(radians), sinA = sin(radians)
        let fit = abs(cosA) + abs(sinA)

        for y in 0..<side {
            for x in 0..<side {
                let px = (Double(x) + 0.5) / Double(side) - 0.5
                let py = (Double(y) + 0.5) / Double(side) - 0.5
                let u = (px * cosA - py * sinA) / fit + 0.5
                let v = (px * sinA + py * cosA) / fit + 0.5
                let c = meshColor(grid, u: u, v: v)
                let offset = y * bytesPerRow + x * 4
                pixels[offset] = UInt8((c.r * 255).rounded())
                pixels[offset + 1] = UInt8((c.g * 255).rounded())
                pixels[offset + 2] = UInt8((c.b * 255).rounded())
                pixels[offset + 3] = 255
            }
        }
        return try Raster.finish(ctx)
    }

    /// Position along the preset's colors for each control point, rows top to bottom. The wobble off a straight diagonal is what makes it read as a mesh.
    private static let meshStops: [[Double]] = [
        [0.00, 0.30, 0.55],
        [0.25, 0.50, 0.80],
        [0.45, 0.70, 1.00],
    ]

    private static func color(at t: Double, in colors: [RGBA]) -> RGBA {
        guard colors.count > 1 else { return colors[0] }
        let position = Layout.clamp(t, 0, 1) * Double(colors.count - 1)
        let index = min(Int(position), colors.count - 2)
        return mix(colors[index], colors[index + 1], position - Double(index))
    }

    private static func meshColor(_ grid: [[RGBA]], u: Double, v: Double) -> RGBA {
        let (col, fx) = cell(u), (row, fy) = cell(v)
        let top = mix(grid[row][col], grid[row][col + 1], fx)
        let bottom = mix(grid[row + 1][col], grid[row + 1][col + 1], fx)
        return mix(top, bottom, fy)
    }

    private static func cell(_ t: Double) -> (index: Int, eased: Double) {
        let scaled = Layout.clamp(t, 0, 1) * 2
        let index = min(Int(scaled), 1)
        let f = scaled - Double(index)
        return (index, f * f * (3 - 2 * f))
    }

    private static func mix(_ a: RGBA, _ b: RGBA, _ t: Double) -> RGBA {
        RGBA(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, a.a + (b.a - a.a) * t)
    }

    // MARK: Subject

    /// The card casts the shadow. It is the screenshot with a margin of its edge color, and the Corners radius
    /// rounds it. The screenshot inside takes a smaller radius that stays concentric with the card's.
    private static func drawSubject(
        _ image: CGImage, backdrop: Backdrop, imageRect: CGRect, cardRect: CGRect, cache: RenderCache?,
        in ctx: CGContext
    ) throws {
        let shortSide = Double(min(cardRect.width, cardRect.height))
        let cardRadius = Layout.clamp(backdrop.innerRadius, 0, 1) * radiusFraction * shortSide
        let margin = Double(imageRect.minX - cardRect.minX)
        let imageRadius = cardRadius > 0 ? max(cardRadius - margin, cardRadius * imageRadiusFloor) : 0
        let shadow = Layout.clamp(backdrop.shadow, 0, 1)

        ctx.saveGState()
        if shadow > 0 {
            let blur = shadow * shadowBlurFraction * shortSide
            ctx.setShadow(
                offset: CGSize(width: 0, height: -blur * 0.4), blur: blur,
                color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.15 + 0.45 * shadow)
            )
        }
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        if margin > 0 {
            // Reading the color draws the whole shot down, so `cache` keeps it with the shot.
            func sampled() throws -> CGColor { try edgeColor(of: image) }
            let edge = try cache?.edgeColor(of: image, sample: sampled) ?? sampled()
            ctx.setFillColor(edge)
            ctx.addPath(Raster.roundedPath(cardRect, radius: cardRadius))
            ctx.fillPath()
        }
        ctx.saveGState()
        ctx.addPath(Raster.roundedPath(imageRect, radius: imageRadius))
        ctx.clip()
        ctx.draw(image, in: imageRect)
        ctx.restoreGState()
        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }

    /// The median color of the ring of border pixels of the screenshot drawn down to `edgeSampleSide` pixels square,
    /// opaque. The median keeps a status bar or a stray highlight from tinting the whole margin.
    static func edgeColor(of image: CGImage) throws -> CGColor {
        let side = edgeSampleSide
        let ctx = try Raster.makeContext(width: side, height: side)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let data = ctx.data else { throw RasterError.noBackingStore }
        let pixels = data.assumingMemoryBound(to: UInt8.self)
        var channels: [[UInt8]] = [[], [], []]
        for y in 0..<side {
            for x in 0..<side where x == 0 || y == 0 || x == side - 1 || y == side - 1 {
                let offset = y * ctx.bytesPerRow + x * 4
                for channel in 0..<3 { channels[channel].append(pixels[offset + channel]) }
            }
        }
        let median = channels.map { Double($0.sorted()[$0.count / 2]) / 255 }
        return CGColor(srgbRed: median[0], green: median[1], blue: median[2], alpha: 1)
    }

    private static func flipped(_ rect: CGRect, in bounds: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: bounds.height - rect.maxY, width: rect.width, height: rect.height)
    }
}
