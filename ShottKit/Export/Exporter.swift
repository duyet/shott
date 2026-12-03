import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum ExporterError: Error, Equatable {
    case noDestination
    case encodingFailed
}

enum Exporter {
    /// The PNG bytes of `image`. Throws when the encoder cannot be made or fails, so a caller shows its own failure.
    static func pngData(_ image: CGImage) throws -> Data {
        let data = NSMutableData()
        guard
            let destination = CGImageDestinationCreateWithData(
                data as CFMutableData, UTType.png.identifier as CFString, 1, nil)
        else {
            throw ExporterError.noDestination
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw ExporterError.encodingFailed }
        return data as Data
    }
}
