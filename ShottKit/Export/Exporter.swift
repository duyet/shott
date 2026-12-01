import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum Exporter {
    static func pngData(_ image: CGImage) -> Data {
        let data = NSMutableData()
        guard
            let destination = CGImageDestinationCreateWithData(
                data as CFMutableData, UTType.png.identifier as CFString, 1, nil)
        else {
            preconditionFailure("Cannot create a PNG destination")
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { preconditionFailure("PNG encoding failed") }
        return data as Data
    }
}
