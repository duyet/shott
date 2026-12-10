import UIKit

/// The five screens the launch film edits, drawn in code (launch argument `-filmFixture receipt`). Every name, brand and
/// number is invented. The private details are ones `SensitiveText` finds, so auto-hide hides them on open, and
/// everything the film shows sits in the top 56% of a tall screen, the part the film keeps.
enum FilmFixture: String, CaseIterable {
    case receipt, terminal, chat, bug, post

    static let launchArgument = "-filmFixture"
    /// A folder each Copy also writes its PNG to, as `export-1.png`, `export-2.png` and so on, so the UI test can attach
    /// what Copy produced.
    static let exportArgument = "-filmExportDir"

    /// The fixture the launch arguments ask for, if any.
    static var requested: FilmFixture? {
        value(after: launchArgument).flatMap(FilmFixture.init(rawValue:))
    }

    /// Writes a copied PNG to the folder the launch arguments name. Does nothing without one.
    static func keepExport(_ png: Data) {
        guard let path = value(after: exportArgument) else { return }
        let names = (try? FileManager.default.contentsOfDirectory(atPath: path)) ?? []
        let count = names.filter { $0.hasPrefix("export-") }.count
        let url = URL(fileURLWithPath: path, isDirectory: true).appendingPathComponent("export-\(count + 1).png")
        try? png.write(to: url, options: .atomic)
    }

    private static func value(after argument: String) -> String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: argument), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    var size: CGSize {
        self == .post ? CGSize(width: 1179, height: 1179) : CGSize(width: 1179, height: 2556)
    }

    func make() -> CGImage {
        let size = self.size
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            let canvas = FixtureCanvas(size: size)
            switch self {
            case .receipt: canvas.drawReceipt()
            case .terminal: canvas.drawTerminal()
            case .chat: canvas.drawChat()
            case .bug: canvas.drawDashboard()
            case .post: canvas.drawStatCard()
            }
        }
        guard let cgImage = image.cgImage else {
            preconditionFailure("UIGraphicsImageRenderer always backs its image with a CGImage")
        }
        return cgImage
    }
}

private func rgb(_ hex: UInt32, alpha: CGFloat = 1) -> UIColor {
    UIColor(
        red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

/// Draws into the current UIKit context. Positions are fractions of the screen, as in the film's capture list.
private struct FixtureCanvas {
    let size: CGSize

    enum Align { case left, center, right }

    func x(_ fraction: CGFloat) -> CGFloat { fraction * size.width }
    func y(_ fraction: CGFloat) -> CGFloat { fraction * size.height }

    func fill(_ rect: CGRect, _ color: UIColor, radius: CGFloat = 0) {
        color.setFill()
        UIBezierPath(roundedRect: rect, cornerRadius: radius).fill()
    }

    func stroke(_ path: UIBezierPath, _ color: UIColor, width: CGFloat) {
        color.setStroke()
        path.lineWidth = width
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.stroke()
    }

    func circle(center: CGPoint, radius: CGFloat, _ color: UIColor) {
        color.setFill()
        UIBezierPath(ovalIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
            .fill()
    }

    func width(_ string: String, _ font: UIFont) -> CGFloat {
        (string as NSString).size(withAttributes: [.font: font]).width
    }

    /// One line of text with its capital letters centered on `centerY`. Returns its width.
    @discardableResult
    func text(
        _ string: String, _ font: UIFont, _ color: UIColor, x: CGFloat, centerY: CGFloat, align: Align = .left
    ) -> CGFloat {
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let width = (string as NSString).size(withAttributes: attributes).width
        let left: CGFloat
        switch align {
        case .left: left = x
        case .center: left = x - width / 2
        case .right: left = x - width
        }
        let baseline = centerY + font.capHeight / 2
        (string as NSString).draw(at: CGPoint(x: left, y: baseline - font.ascender), withAttributes: attributes)
        return width
    }

    /// The largest size up to `size` at which `string` fits in `maxWidth`.
    func fitted(_ string: String, size: CGFloat, maxWidth: CGFloat, make: (CGFloat) -> UIFont) -> UIFont {
        var font = make(size)
        while width(string, font) > maxWidth, font.pointSize > 12 { font = make(font.pointSize - 1) }
        return font
    }

    /// The phone's status bar: 9:41, signal, Wi-Fi and a full battery.
    func statusBar(_ ink: UIColor) {
        text("9:41", .systemFont(ofSize: 50, weight: .semibold), ink, x: 168, centerY: 68, align: .center)
        for bar in 0..<4 {
            let height = 14 + CGFloat(bar) * 8
            fill(CGRect(x: 896 + CGFloat(bar) * 16, y: 86 - height, width: 11, height: height), ink, radius: 3)
        }
        let wifi = CGPoint(x: 996, y: 86)
        for radius in [CGFloat(13), 25, 37] {
            let arc = UIBezierPath(
                arcCenter: wifi, radius: radius, startAngle: .pi * 1.27, endAngle: .pi * 1.73, clockwise: true)
            stroke(arc, ink, width: 6)
        }
        let battery = CGRect(x: 1044, y: 50, width: 70, height: 36)
        ink.withAlphaComponent(0.4).setStroke()
        let outline = UIBezierPath(roundedRect: battery, cornerRadius: 11)
        outline.lineWidth = 3
        outline.stroke()
        fill(battery.insetBy(dx: 5, dy: 5), ink, radius: 6)
        fill(
            CGRect(x: battery.maxX + 3, y: battery.midY - 7, width: 5, height: 14), ink.withAlphaComponent(0.4),
            radius: 2)
    }

    /// A left chevron, as a navigation bar draws it.
    func chevron(x: CGFloat, centerY: CGFloat, height: CGFloat, _ color: UIColor) {
        let path = UIBezierPath()
        path.move(to: CGPoint(x: x + height / 2, y: centerY - height / 2))
        path.addLine(to: CGPoint(x: x, y: centerY))
        path.addLine(to: CGPoint(x: x + height / 2, y: centerY + height / 2))
        stroke(path, color, width: 7)
    }

    // MARK: F1, a bank transfer receipt

    func drawReceipt() {
        let ink = rgb(0x111111)
        let gray = rgb(0x8A8A8E)
        let green = rgb(0x1F9D6B)
        fill(CGRect(origin: .zero, size: size), .white)
        statusBar(ink)

        chevron(x: x(0.06), centerY: y(0.06), height: 40, green)
        text("Transfers", .systemFont(ofSize: 44, weight: .regular), green, x: x(0.06) + 38, centerY: y(0.06))

        let check = CGPoint(x: x(0.5), y: y(0.11))
        circle(center: check, radius: 65, green)
        let mark = UIBezierPath()
        mark.move(to: CGPoint(x: check.x - 30, y: check.y + 2))
        mark.addLine(to: CGPoint(x: check.x - 8, y: check.y + 24))
        mark.addLine(to: CGPoint(x: check.x + 32, y: check.y - 22))
        stroke(mark, .white, width: 13)

        text("Transfer sent", .systemFont(ofSize: 64, weight: .bold), ink, x: x(0.5), centerY: y(0.17), align: .center)
        text("€1,240.00", .systemFont(ofSize: 128, weight: .heavy), ink, x: x(0.5), centerY: y(0.225), align: .center)
        text("Today, 9:38", .systemFont(ofSize: 40), gray, x: x(0.5), centerY: y(0.27), align: .center)

        let rows = [
            ("To", "Mara Lindqvist"), ("IBAN", "DE89 3704 0044 0532 0130 00"), ("Card", "4242 4242 4242 4242"),
            ("Reference", "Invoice 2048"), ("Receipt to", "mara.lindqvist@example.com"),
            ("Phone", "+1 415 555 0132"),
        ]
        let step: CGFloat = 0.042
        fill(
            CGRect(
                x: x(0.035), y: y(0.31 - step * 0.66), width: x(0.93),
                height: y(step * (CGFloat(rows.count) - 1 + 1.32))),
            rgb(0xF5F6F7), radius: 40)
        for (index, row) in rows.enumerated() {
            let center = y(0.31 + step * CGFloat(index))
            text(row.0, .systemFont(ofSize: 44), gray, x: x(0.06), centerY: center)
            text(row.1, .systemFont(ofSize: 48, weight: .medium), ink, x: x(0.94), centerY: center, align: .right)
            if index < rows.count - 1 {
                fill(CGRect(x: x(0.06), y: center + y(step / 2) - 1, width: x(0.88), height: 2), rgb(0xE6E7EA))
            }
        }

        let button = CGRect(x: x(0.06), y: y(0.6) - 66, width: x(0.88), height: 132)
        green.setStroke()
        let outline = UIBezierPath(roundedRect: button, cornerRadius: 66)
        outline.lineWidth = 4
        outline.stroke()
        text(
            "Share receipt", .systemFont(ofSize: 48, weight: .semibold), green, x: x(0.5), centerY: y(0.6),
            align: .center)

        text("Recent transfers", .systemFont(ofSize: 52, weight: .bold), ink, x: x(0.06), centerY: y(0.67))
        let recent: [(String, String, String, String, UInt32)] = [
            ("ID", "Ines Duarte", "Yesterday", "€85.00", 0xE3EEF9),
            ("TO", "Tom Okafor", "Mon, 2 Dec", "€32.50", 0xFBE9E1),
            ("SR", "Saanvi Rao", "Sun, 1 Dec", "€410.00", 0xE6F4EC),
            ("LB", "Lukas Brandt", "28 Nov", "€19.99", 0xF1E8FA),
            ("YT", "Yuki Tanaka", "27 Nov", "€1,000.00", 0xFFF3D6),
        ]
        for (index, row) in recent.enumerated() {
            let center = y(0.73 + 0.047 * CGFloat(index))
            circle(center: CGPoint(x: x(0.06) + 44, y: center), radius: 44, rgb(row.4))
            text(
                row.0, .systemFont(ofSize: 34, weight: .semibold), ink.withAlphaComponent(0.7), x: x(0.06) + 44,
                centerY: center, align: .center)
            text(row.1, .systemFont(ofSize: 44, weight: .medium), ink, x: x(0.06) + 116, centerY: center - 24)
            text(row.2, .systemFont(ofSize: 36), gray, x: x(0.06) + 116, centerY: center + 30)
            text(row.3, .systemFont(ofSize: 44, weight: .medium), ink, x: x(0.94), centerY: center, align: .right)
        }
    }

    // MARK: F2, a terminal on a phone

    func drawTerminal() {
        let ink = rgb(0xE8E8EA)
        let prompt = rgb(0x6EE7A8)
        fill(CGRect(origin: .zero, size: size), rgb(0x101114))
        statusBar(ink)
        fill(CGRect(x: 0, y: y(0.038), width: size.width, height: y(0.044)), rgb(0x17181C))
        text(
            "deploy — ssh", .systemFont(ofSize: 40, weight: .medium), rgb(0x8A8F98), x: x(0.5), centerY: y(0.06),
            align: .center)

        // A prompt line starts with "$". The request header keeps "Bearer" and its token on one line, so Vision reads
        // them together, as SensitiveText needs. Vision reads the upper-case "API_KEY" in Cyrillic look-alikes, so the
        // key's value is one SensitiveText finds without its name: a long run that mixes cases and digits.
        let lines: [(isPrompt: Bool, text: String)] = [
            (true, "ssh deploy@192.168.1.20"), (false, "Welcome back, deploy."), (false, ""),
            (true, "cat .env"), (false, "APP_ENV=production"), (false, "API_KEY=Xk9fQ2mL7vR4tB8wN3pZ6hJ1"),
            (false, "DB_PASSWORD=hunter2-horse"), (false, ""),
            (true, "curl -v api.example.com/status"), (false, "> GET /status HTTP/2"),
            (false, "> Authorization: Bearer abc.def-ghi_jkl012345"), (false, #"{"status":"ok"}"#),
            (true, ""),
        ]
        let left = x(0.045)
        let longest = lines.map { $0.text }.max { $0.count < $1.count } ?? ""
        let font = fitted(longest, size: 42, maxWidth: size.width - 2 * left) {
            UIFont.monospacedSystemFont(ofSize: $0, weight: .regular)
        }
        let promptWidth = width("$ ", font)
        for (index, line) in lines.enumerated() {
            let center = y(0.10 + 0.034 * CGFloat(index))
            guard line.isPrompt else {
                text(line.text, font, ink, x: left, centerY: center)
                continue
            }
            text("$", font, prompt, x: left, centerY: center)
            if line.text.isEmpty {
                let cursor = CGRect(
                    x: left + promptWidth, y: center - font.capHeight * 0.75, width: width("M", font),
                    height: font.capHeight * 1.5)
                fill(cursor, ink)
            } else {
                text(line.text, font, ink, x: left + promptWidth, centerY: center)
            }
        }
    }

    // MARK: F3, a chat

    func drawChat() {
        let ink = rgb(0x1B1B1D)
        let gray = rgb(0x8E8E93)
        let blue = rgb(0x2E6BE6)
        fill(CGRect(origin: .zero, size: size), rgb(0xFAFAF7))
        statusBar(ink)

        chevron(x: x(0.05), centerY: y(0.08), height: 44, blue)
        let avatar = CGPoint(x: x(0.13), y: y(0.08))
        circle(center: avatar, radius: 54, rgb(0x7FA6E0))
        text("DW", .systemFont(ofSize: 40, weight: .semibold), .white, x: avatar.x, centerY: avatar.y, align: .center)
        let name = UIFont.systemFont(ofSize: 56, weight: .bold)
        ("Dana Whitfield" as NSString).draw(
            at: CGPoint(x: x(0.20), y: y(0.085) - name.ascender), withAttributes: [.font: name, .foregroundColor: ink])
        let online = UIFont.systemFont(ofSize: 36)
        ("online" as NSString).draw(
            at: CGPoint(x: x(0.20), y: y(0.114) - online.ascender),
            withAttributes: [.font: online, .foregroundColor: gray])
        fill(CGRect(x: 0, y: y(0.126), width: size.width, height: 2), rgb(0xE7E4DD))

        let messages: [(text: String, isMine: Bool)] = [
            ("Are we still on for Saturday?", false),
            ("Yes! Table's booked for 7.", true),
            ("Perfect. Call me if you're late:\n+1 415 555 0132", false),
            ("Will do. Can I share this thread with the group?", true),
            ("Sure, just take my name off it", false),
        ]
        let font = UIFont.systemFont(ofSize: 46)
        var top = y(0.135)
        for message in messages {
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font, .foregroundColor: message.isMine ? UIColor.white : ink,
            ]
            let bounds = (message.text as NSString).boundingRect(
                with: CGSize(width: 760, height: CGFloat.greatestFiniteMagnitude), options: .usesLineFragmentOrigin,
                attributes: attributes, context: nil)
            let width = ceil(bounds.width) + 68
            let bubble = CGRect(
                x: message.isMine ? size.width - width - x(0.05) : x(0.05), y: top, width: width,
                height: ceil(bounds.height) + 42)
            fill(bubble, message.isMine ? blue : rgb(0xECEAE4), radius: 36)
            (message.text as NSString).draw(
                with: bubble.insetBy(dx: 34, dy: 21), options: .usesLineFragmentOrigin, attributes: attributes,
                context: nil)
            top = bubble.maxY + 22
        }

        let field = CGRect(x: x(0.05), y: y(0.92) - 54, width: x(0.9), height: 108)
        rgb(0xD9D6CF).setStroke()
        let outline = UIBezierPath(roundedRect: field, cornerRadius: 54)
        outline.lineWidth = 3
        outline.stroke()
        text("Message", .systemFont(ofSize: 44), rgb(0xA3A09A), x: field.minX + 44, centerY: field.midY)
    }

    // MARK: F4, a shop dashboard with a wrong total

    func drawDashboard() {
        let ink = rgb(0x15171A)
        let gray = rgb(0x6B7280)
        let blue = rgb(0x2E6BE6)
        fill(CGRect(origin: .zero, size: size), rgb(0xF6F7F9))
        statusBar(ink)

        text("This week", .systemFont(ofSize: 72, weight: .bold), ink, x: x(0.06), centerY: y(0.06))
        text("Dec 1–7", .systemFont(ofSize: 40, weight: .medium), gray, x: x(0.94), centerY: y(0.06), align: .right)

        // Card A: orders per day.
        let chart = CGRect(x: x(0.04), y: y(0.12), width: x(0.92), height: y(0.24))
        fill(chart, .white, radius: 40)
        text("Orders per day", .systemFont(ofSize: 40, weight: .semibold), gray, x: x(0.08), centerY: y(0.145))
        let days = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
        let heights: [CGFloat] = [0.40, 0.55, 0.48, 0.70, 0.62, 0.90, 0.35]
        let plotTop = y(0.17)
        let plotBottom = y(0.325)
        let slot = x(0.84) / CGFloat(days.count)
        for (index, day) in days.enumerated() {
            let center = x(0.08) + slot * (CGFloat(index) + 0.5)
            let height = (plotBottom - plotTop) * heights[index]
            let bar = CGRect(x: center - 43, y: plotBottom - height, width: 86, height: height)
            blue.setFill()
            UIBezierPath(
                roundedRect: bar, byRoundingCorners: [.topLeft, .topRight], cornerRadii: CGSize(width: 18, height: 18)
            )
            .fill()
            text(day, .systemFont(ofSize: 36, weight: .medium), gray, x: center, centerY: y(0.343), align: .center)
        }

        // Card B: the week's numbers. The total is the bug: a week of orders cannot add up to a negative sum.
        let numbers = CGRect(x: x(0.04), y: y(0.39), width: x(0.92), height: y(0.14))
        fill(numbers, .white, radius: 40)
        let columns: [(String, String, UIColor)] = [
            ("Orders", "128", ink), ("Refunds", "3", ink), ("Total", "−$1,204.50", rgb(0xC62828)),
        ]
        let lefts = [x(0.10), x(0.36), x(0.665)]
        for (index, column) in columns.enumerated() {
            text(column.0, .systemFont(ofSize: 40, weight: .medium), gray, x: lefts[index], centerY: y(0.43))
            let font = fitted(column.1, size: 64, maxWidth: numbers.maxX - 40 - lefts[index]) {
                UIFont.systemFont(ofSize: $0, weight: .heavy)
            }
            text(column.1, font, column.2, x: lefts[index], centerY: y(0.475))
        }

        // The latest orders: clutter the crop takes away.
        text("Latest orders", .systemFont(ofSize: 48, weight: .bold), ink, x: x(0.06), centerY: y(0.575))
        let list = CGRect(x: x(0.04), y: y(0.595), width: x(0.92), height: y(0.33))
        fill(list, .white, radius: 40)
        let orders: [(String, String, String)] = [
            ("#2041", "2 items", "$48.00"), ("#2040", "1 item", "$19.90"), ("#2039", "3 items", "$112.40"),
            ("#2038", "1 item", "$24.00"), ("#2037", "4 items", "$156.75"), ("#2036", "2 items", "$61.20"),
            ("#2035", "1 item", "$9.99"), ("#2034", "5 items", "$230.10"),
        ]
        let rowHeight = list.height / CGFloat(orders.count)
        for (index, order) in orders.enumerated() {
            let center = list.minY + rowHeight * (CGFloat(index) + 0.5)
            let number = text(
                order.0, .systemFont(ofSize: 44, weight: .semibold), ink, x: x(0.08), centerY: center)
            text("·  " + order.1, .systemFont(ofSize: 44), gray, x: x(0.08) + number + 18, centerY: center)
            text(order.2, .systemFont(ofSize: 44, weight: .medium), ink, x: x(0.92), centerY: center, align: .right)
            if index < orders.count - 1 {
                fill(CGRect(x: x(0.08), y: center + rowHeight / 2 - 1, width: x(0.84), height: 2), rgb(0xEEF0F3))
            }
        }

        // A tab bar with three plain glyphs: the chart (picked), the list and settings.
        fill(CGRect(x: 0, y: y(0.935), width: size.width, height: y(0.065)), .white)
        fill(CGRect(x: 0, y: y(0.935), width: size.width, height: 2), rgb(0xE5E7EB))
        let tabY = y(0.962)
        for (index, height) in [CGFloat(24), 44, 34].enumerated() {
            fill(
                CGRect(x: x(0.2) - 30 + CGFloat(index) * 22, y: tabY + 22 - height, width: 14, height: height), blue,
                radius: 4)
        }
        for row in 0..<3 {
            let lineY = tabY - 18 + CGFloat(row) * 18
            circle(center: CGPoint(x: x(0.5) - 26, y: lineY), radius: 5, gray)
            fill(CGRect(x: x(0.5) - 12, y: lineY - 3, width: 44, height: 6), gray, radius: 3)
        }
        let gear = UIBezierPath(ovalIn: CGRect(x: x(0.8) - 22, y: tabY - 22, width: 44, height: 44))
        stroke(gear, gray, width: 6)
        circle(center: CGPoint(x: x(0.8), y: tabY), radius: 7, gray)
    }

    // MARK: F5, a stat card worth posting

    func drawStatCard() {
        let ink = rgb(0x15171A)
        let gray = rgb(0x6B6B70)
        let blue = rgb(0x2E6BE6)
        fill(CGRect(origin: .zero, size: size), .white)

        text("Launch day", .systemFont(ofSize: 48, weight: .medium), gray, x: x(0.08), centerY: y(0.10))
        text("12,480", .systemFont(ofSize: 260, weight: .heavy), ink, x: x(0.08) - 8, centerY: y(0.31))
        text(
            "visitors in 24 hours", .systemFont(ofSize: 52, weight: .medium), ink.withAlphaComponent(0.7), x: x(0.08),
            centerY: y(0.47))

        let values: [CGFloat] = [0.06, 0.10, 0.08, 0.17, 0.14, 0.27, 0.36, 0.33, 0.52, 0.70, 0.95]
        let left = x(0.08)
        let right = x(0.92)
        let top = y(0.56)
        let bottom = y(0.86)
        let points = values.enumerated().map { index, value in
            CGPoint(
                x: left + (right - left) * CGFloat(index) / CGFloat(values.count - 1),
                y: bottom - (bottom - top) * value)
        }
        let area = UIBezierPath()
        area.move(to: CGPoint(x: left, y: bottom))
        for point in points { area.addLine(to: point) }
        area.addLine(to: CGPoint(x: right, y: bottom))
        area.close()
        blue.withAlphaComponent(0.12).setFill()
        area.fill()
        let line = UIBezierPath()
        line.move(to: points[0])
        for point in points.dropFirst() { line.addLine(to: point) }
        stroke(line, blue, width: 10)
        if let last = points.last {
            circle(center: last, radius: 20, .white)
            circle(center: last, radius: 13, blue)
        }

        text("tally.example", .systemFont(ofSize: 36, weight: .medium), gray, x: x(0.08), centerY: y(0.93))
        text("Day 1", .systemFont(ofSize: 36, weight: .medium), gray, x: x(0.92), centerY: y(0.93), align: .right)
    }
}
