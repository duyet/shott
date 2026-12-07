import UIKit

/// A synthetic 1179×2556 chat screenshot for UI tests (launch argument -fixture).
enum SampleScreenshot {
    static let launchArgument = "-fixture"
    /// Adds a message with an email address, which the editor hides when it opens.
    static let privateDetailArgument = "-fixturePrivate"
    /// Puts one picked photo (and only that one) in the backdrop photo store, as if the owner had picked it.
    static let photoArgument = "-fixturePhoto"
    /// Opens three screenshots as one edit, as several picked in Photos do.
    static let severalArgument = "-fixtureSeveral"

    static func make(withPrivateDetail: Bool = false) -> CGImage {
        var messages: [(String, Bool)] = [
            ("Did the build go out?", false),
            ("Yes, it's live now.", true),
            ("Send me a screenshot of the new editor", false),
            ("Here it is, with a backdrop and rounded corners.", true),
            ("Looks great. Ship it!", false),
        ]
        if withPrivateDetail { messages.append(("Mail the invoice to sam.lee@example.com", true)) }
        return make(title: "Messages", messages: messages)
    }

    /// Three chats that read apart at a glance, for an edit of several screenshots.
    static func makeSeveral() -> [CGImage] {
        [
            make(),
            make(
                title: "Design",
                messages: [
                    ("Which layout reads best?", true),
                    ("The row. Two screens side by side.", false),
                    ("And the grid for four?", true),
                    ("Yes, with a small gap.", false),
                ]),
            make(
                title: "Launch",
                messages: [
                    ("Store screenshots are ready", false),
                    ("One backdrop for all three", true),
                    ("Copy and post it", false),
                ]),
        ]
    }

    private static func make(title: String, messages: [(String, Bool)]) -> CGImage {
        let size = CGSize(width: 1179, height: 2556)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor(white: 0.97, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            draw(
                "9:41", in: CGRect(x: 110, y: 50, width: 300, height: 80),
                font: .systemFont(ofSize: 50, weight: .semibold), color: .black)
            draw(
                title, in: CGRect(x: 60, y: 210, width: 1000, height: 140),
                font: .systemFont(ofSize: 100, weight: .bold), color: .black)

            let blue = UIColor(red: 0.0, green: 0.48, blue: 1.0, alpha: 1)
            let gray = UIColor(white: 0.89, alpha: 1)
            let font = UIFont.systemFont(ofSize: 52)
            var y: CGFloat = 420
            for (text, isMine) in messages {
                let bounds = (text as NSString).boundingRect(
                    with: CGSize(width: 760, height: CGFloat.greatestFiniteMagnitude),
                    options: .usesLineFragmentOrigin, attributes: [.font: font], context: nil)
                let width = ceil(bounds.width) + 64
                let bubble = CGRect(
                    x: isMine ? size.width - width - 60 : 60, y: y, width: width, height: ceil(bounds.height) + 44)
                (isMine ? blue : gray).setFill()
                UIBezierPath(roundedRect: bubble, cornerRadius: 44).fill()
                draw(text, in: bubble.insetBy(dx: 32, dy: 22), font: font, color: isMine ? .white : .black)
                y = bubble.maxY + 36
            }
        }
        guard let cgImage = image.cgImage else {
            preconditionFailure("UIGraphicsImageRenderer always backs its image with a CGImage")
        }
        return cgImage
    }

    /// A code-drawn 800×600 gradient as JPEG data, the shape of a photo picked from the library.
    static func makePhoto() -> Data {
        let size = CGSize(width: 800, height: 600)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            let colors = [UIColor.systemOrange.cgColor, UIColor.systemPink.cgColor, UIColor.systemIndigo.cgColor]
            let space = CGColorSpaceCreateDeviceRGB()
            guard let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil) else {
                return
            }
            context.cgContext.drawLinearGradient(
                gradient, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
        }
        guard let data = image.jpegData(compressionQuality: 0.9) else {
            preconditionFailure("A rendered UIImage always encodes to JPEG")
        }
        return data
    }

    private static func draw(_ text: String, in rect: CGRect, font: UIFont, color: UIColor) {
        (text as NSString).draw(
            with: rect, options: .usesLineFragmentOrigin,
            attributes: [.font: font, .foregroundColor: color], context: nil)
    }
}
