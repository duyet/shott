import XCTest

/// Captures for the launch film. Each `film-*` attachment lands in the ui-screenshots CI artifact under its name. The
/// fixtures are drawn by `FilmFixture` in the app (`-filmFixture <name>`). The tests run in name order and build on
/// each other: the share test runs first, the receipt test clears Recent, each in-app test keeps one edit there, and
/// the fifth ends on Home with the five film edits, newest first. The editor opens with its dock folded
/// (`-dockAtRest`), as everyone sees it, and a tap on the page around the picture brings it up when a tool is needed.
/// CI runs this class only in a run started with `gh workflow run ci.yml -f film=true`; everyday runs skip it.
@MainActor
final class FilmCaptureTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        executionTimeAllowance = 600
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "The film is shot on an iPhone")
    }

    /// From another app: Photos shows the stat card, the share sheet lists Edit in Shott, and the extension opens it.
    func test0ShareFromPhotos() {
        // Launch once so the system registers the extension.
        let shott = XCUIApplication()
        shott.launchArguments = ["-uitest"]
        shott.launch()
        shott.terminate()

        let photos = XCUIApplication(bundleIdentifier: "com.apple.mobileslideshow")
        photos.terminate()
        photos.launch()
        let continueButton = photos.buttons["Continue"]
        if continueButton.waitForExistence(timeout: 10) { continueButton.tap() }
        for label in ["Not Now", "OK", "Continue"] where photos.buttons[label].waitForExistence(timeout: 3) {
            photos.buttons[label].tap()
        }
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let dontAllow = springboard.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Don")).firstMatch
        if dontAllow.waitForExistence(timeout: 5) { dontAllow.tap() }

        // CI adds the stat card last, so it is the newest photo, the last tile in the grid.
        let images = photos.images.matching(NSPredicate(format: "label BEGINSWITH %@", "Photo"))
        XCTAssertTrue(images.firstMatch.waitForExistence(timeout: 15), "Photos shows no photo")
        images.element(boundBy: images.count - 1).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let share = photos.buttons["Share"]
        XCTAssertTrue(share.waitForExistence(timeout: 10), "The photo has no Share button")
        Thread.sleep(forTimeInterval: 1.5)
        film("film-share-01", photos)

        share.tap()
        let action = photos.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "Edit in Shott")).firstMatch
        if !action.waitForExistence(timeout: 5) || !action.isHittable {
            photos.swipeUp()
        }
        XCTAssertTrue(action.waitForExistence(timeout: 10), "The share sheet has no Edit in Shott")
        Thread.sleep(forTimeInterval: 1)
        film("film-share-02", photos)

        action.tap()
        // The extension does not run under -uitest, so its dock is folded: the picture and the action row.
        let editor = photos.anyElement("editor.canvas")
        XCTAssertTrue(editor.waitForExistence(timeout: 20), "Edit in Shott did not open the editor")
        waitOutTheHint(photos)
        film("film-share-03", photos)
        photos.anyElement("editor.done").tap()
        XCTAssertTrue(editor.waitForNonExistence(timeout: 15), "Back should close Edit in Shott")
        photos.terminate()
    }

    /// The hook: the receipt with its private details hidden and the toast that says so, then at rest, then bare.
    func test1Receipt() {
        clearRecents()
        let (app, exports) = launch("receipt")
        filmHiddenDetails("film-receipt-02", app)
        waitOutTheHint(app)
        film("film-receipt-03", app)
        undoAutoHide(app)
        film("film-receipt-01", app)
        redo(app)
        copy(app, exports, as: "film-export-receipt")
    }

    /// Dark: a terminal bare, then with its secrets hidden and the toast.
    func test2Terminal() {
        let (app, exports) = launch("terminal", dark: true)
        filmHiddenDetails("film-terminal-02", app)
        waitOutTheHint(app)
        undoAutoHide(app)
        film("film-terminal-01", app)
        redo(app)
        copy(app, exports, as: "film-export-terminal")
    }

    /// A drag over the name in the chat's header draws a box, which fits the name and gets its bar, then a new style.
    func test3Chat() {
        let (app, exports) = launch("chat")
        XCTAssertNotNil(hiddenDetailsToast(app), "Auto-hide should hide the phone number")
        waitOutTheHint(app)
        film("film-chat-01", app)

        let image = canvas(app).frame
        let frames = dragFilming(
            from: point(app, in: image, 0.19, 0.068), to: point(app, in: image, 0.63, 0.102), velocity: 50, hold: 1.5)
        for (index, png) in frames.picks(4).enumerated() { attach(png, "film-chat-0\(index + 2)") }
        attachDistinct(frames, as: "film-chat-drag")

        XCTAssertTrue(app.buttons["redact.scope"].waitForExistence(timeout: 10), "The drawn box shows its bar")
        settle()
        film("film-chat-06", app)
        app.buttons["redact.style.pixelate"].tap()
        settle()
        film("film-chat-07", app)
        app.buttons["redact.style.solid"].tap()
        let dark = app.buttons["redact.tint.ink"]
        XCTAssertTrue(dark.waitForExistence(timeout: 5), "Redact offers its colors")
        dark.tap()
        settle()
        film("film-chat-08", app)
        copy(app, exports, as: "film-export-chat")
    }

    /// The dashboard opens with nothing hidden. An arrow points at the wrong total and bends, then the crop keeps the
    /// two cards.
    func test4Bug() {
        let (app, exports) = launch("bug")
        waitOutTheHint(app)
        XCTAssertTrue(canvas(app).label.contains("no hidden areas"), "The dashboard has nothing private to hide")
        film("film-bug-arrow-01", app)

        showDock(app)
        XCTAssertTrue(app.openTool("arrow"), "A tap on Arrow opens it")
        let surface = app.anyElement("editor.arrowSurface")
        XCTAssertTrue(surface.waitForExistence(timeout: 5), "The Arrow tool offers the image to draw on")
        settle()
        let drawn = surface.frame
        point(app, in: drawn, 0.30, 0.33).press(forDuration: 0.2, thenDragTo: point(app, in: drawn, 0.64, 0.468))
        XCTAssertTrue(app.anyElement("editor.arrow.0").waitForExistence(timeout: 10))
        settle()
        film("film-bug-arrow-02", app)

        // A tap on the open tool puts it away and lets go of the arrow. A tap on the arrow picks it again, and the
        // tray shows its options.
        XCTAssertTrue(app.closeTool("arrow"), "A tap on the open tool puts it away")
        let delete = app.buttons["arrow.delete"]
        XCTAssertTrue(delete.waitForNonExistence(timeout: 5), "Closing the tool lets go of the arrow")
        settle()
        var image = canvas(app).frame
        // On the shaft, a quarter of the way along, clear of the handles.
        point(app, in: image, 0.385, 0.365).tap()
        XCTAssertTrue(delete.waitForExistence(timeout: 5), "A tap on the arrow picks it")
        settle()
        film("film-bug-arrow-03", app)

        // The middle handle sits halfway along the straight arrow.
        image = canvas(app).frame
        let bend = dragFilming(
            from: point(app, in: image, 0.47, 0.399), to: point(app, in: image, 0.52, 0.36), velocity: 5, hold: 1)
        let picks = bend.picks(3)
        if picks.count == 3 {
            attach(picks[0], "film-bug-arrow-04")
            attach(picks[1], "film-bug-arrow-05")
        }
        attachDistinct(bend, as: "film-bug-arrow-bend")
        XCTAssertTrue(delete.waitForExistence(timeout: 5), "The arrow stays picked after the bend")
        settle()
        film("film-bug-arrow-06", app)

        // A tap on the page around the picture lets go. A tap on the picture could land on a word and hide it.
        app.tapMargin()
        XCTAssertTrue(delete.waitForNonExistence(timeout: 5), "A tap on the page lets go of the arrow")
        settle()
        film("film-bug-arrow-07", app)

        showDock(app)
        XCTAssertTrue(app.openTool("crop"), "A tap on Crop opens it")
        XCTAssertTrue(app.buttons["crop.rotate"].waitForExistence(timeout: 5), "The Crop tray offers Turn")
        settle()
        film("film-bug-crop-01", app)
        // While cropping the canvas shows the whole picture above the dock, so its corners are the crop's.
        let whole = canvas(app).frame
        var topLeft = CGVector(dx: 0, dy: 0)
        var bottomRight = CGVector(dx: 1, dy: 1)
        for step in 1...4 {
            let share = CGFloat(step) / 4
            let nextBottomRight = CGVector(dx: 1 - 0.03 * share, dy: 1 - 0.45 * share)
            point(app, in: whole, bottomRight).press(
                forDuration: 0.1, thenDragTo: point(app, in: whole, nextBottomRight))
            let nextTopLeft = CGVector(dx: 0.03 * share, dy: 0.105 * share)
            point(app, in: whole, topLeft).press(forDuration: 0.1, thenDragTo: point(app, in: whole, nextTopLeft))
            topLeft = nextTopLeft
            bottomRight = nextBottomRight
            settle()
            film("film-bug-crop-0\(step + 1)", app)
        }
        XCTAssertTrue(app.closeTool("crop"), "A tap on the open tool puts Crop away")
        settle()
        print("film bug crop size: \(app.staticTexts["editor.size"].label)")
        film("film-bug-crop-06", app)
        copy(app, exports, as: "film-export-bug")
    }

    /// The stat card through four backdrops, then Copy and Home with the five film edits.
    func test5Post() {
        let (app, exports) = launch("post")
        waitOutTheHint(app)
        // Opening the panel puts the first backdrop on, so the bare card is filmed just before.
        film("film-post-00", app)
        showDock(app)
        XCTAssertTrue(app.openTool("backdrop"), "A tap on Backdrop opens it")
        XCTAssertTrue(app.buttons["gradient.0"].waitForExistence(timeout: 5), "The tray shows the swatches")
        settle()
        film("film-post-01", app)

        app.buttons["Colormix"].tap()
        tapWhenThere(app.buttons["gradient.0"])
        film("film-post-02", app)
        app.buttons["Image"].tap()
        tapWhenThere(app.buttons["wallpaper.meadow"])
        film("film-post-03", app)
        app.buttons["Colormix"].tap()
        tapWhenThere(app.buttons["gradient.2"])
        film("film-post-04", app)
        // The sliders are behind the tray's More, and the tray scrolls to the shadow's row.
        app.expandOptions("backdrop.advanced")
        let shadow = app.sliders["backdrop.slider.shadow"]
        XCTAssertTrue(shadow.waitForExistence(timeout: 5))
        app.revealInTray(shadow)
        shadow.adjust(toNormalizedSliderPosition: 1)
        settle()
        film("film-post-05", app)
        XCTAssertTrue(app.closeTool("backdrop"), "A tap on the open tool puts Backdrop away")
        settle()
        film("film-post-06", app)

        // Copy's confirmation is gone within a second, so the screen is filmed from another thread while it runs.
        let copyButton = app.buttons["export.copy"]
        XCTAssertTrue(copyButton.waitForExistence(timeout: 5))
        let burst = Burst(screen: XCUIScreen.main)
        burst.start()
        copyButton.press(forDuration: 0.3)
        XCTAssertTrue(app.buttons["home.photos"].waitForExistence(timeout: 15), "Copy goes back to Home")
        Thread.sleep(forTimeInterval: 0.5)
        let frames = FilmedFrames(baseline: Data(), frames: burst.stop())
        let distinct = frames.distinct
        print("film copy: \(frames.frames.count) frames, \(distinct.count) distinct")
        if distinct.count > 1 {
            for pick in 0..<5 {
                attach(distinct[pick * (distinct.count - 2) / 4], "film-copy-0\(pick + 1)")
            }
        }
        attachDistinct(frames, as: "film-copy-burst")

        XCTAssertTrue(app.buttons["recent.0"].waitForExistence(timeout: 10), "Copy keeps the edit in Recent")
        settle()
        film("film-copy-06", app)
        print("film home recents: \(recentTiles(app).count)")
        film("film-home-recent", app)
        attachExport(exports, as: "film-export-post")
    }

    // MARK: Steps

    /// Opens a film fixture in the editor. Each Copy writes its PNG to the returned folder (`FilmFixture.keepExport`).
    private func launch(_ fixture: String, dark: Bool = false) -> (XCUIApplication, URL) {
        let exports = FileManager.default.temporaryDirectory
            .appendingPathComponent("film-\(fixture)-\(UUID().uuidString)", isDirectory: true)
        XCTAssertNoThrow(try FileManager.default.createDirectory(at: exports, withIntermediateDirectories: true))
        let app = XCUIApplication()
        app.launchArguments = [
            "-uitest", "-dockAtRest", "-filmFixture", fixture, "-filmExportDir", exports.path,
            "-appearance", dark ? "dark" : "light",
        ]
        app.launch()
        XCTAssertTrue(canvas(app).waitForExistence(timeout: 15), "\(fixture) should open the editor")
        return (app, exports)
    }

    /// The film's editor opens with the dock folded. A tap on the page around the picture brings it up.
    private func showDock(_ app: XCUIApplication) {
        let tool = app.buttons["tool.backdrop"]
        if !tool.exists { app.tapMargin() }
        XCTAssertTrue(tool.waitForExistence(timeout: 5), "A tap on the page shows the dock")
        settle()
    }

    /// Earlier test classes leave Recent edits behind, and Home must end with only the film's five.
    /// The film's edits stay in Recent once the post is filmed. Later classes count Recent tiles, so they are cleared.
    func test6LeaveNoRecents() {
        clearRecents()
    }

    private func clearRecents() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest"]
        app.launch()
        let settings = app.buttons["home.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()
        XCTAssertTrue(app.staticTexts["settings.title"].waitForExistence(timeout: 5))
        let clear = app.buttons["settings.clearRecents"]
        var swipes = 0
        while !(clear.exists && clear.isHittable) && swipes < 4 {
            app.swipeUp()
            swipes += 1
        }
        if clear.exists && clear.isHittable && clear.isEnabled {
            clear.tap()
            let confirm = app.alerts.buttons["Clear"]
            if confirm.waitForExistence(timeout: 5) { confirm.tap() }
            _ = waitUntil { clear.label == "Recent edits cleared" }
        }
        app.buttons["panel.done"].tap()
        app.terminate()
    }

    /// Films the editor once auto-hide has put its boxes on, while its toast still shows. The toast stays under two
    /// seconds, and `app.screenshot()` can wait for the app to idle, so the screen is read at once.
    private func filmHiddenDetails(_ name: String, _ app: XCUIApplication) {
        let toast = hiddenDetailsToast(app)
        XCTAssertNotNil(toast, "Auto-hide should say what it hid")
        print("film \(name): \(toast ?? "no toast")")
        // The preview renders the boxes just after the toast appears.
        Thread.sleep(forTimeInterval: 0.6)
        attach(XCUIScreen.main.screenshot().pngRepresentation, name)
    }

    /// The label of auto-hide's "Hid N private details" toast, once it shows.
    private func hiddenDetailsToast(_ app: XCUIApplication) -> String? {
        let toast = labelled(app, matching: ".*Hid [0-9]+ private detail.*")
        return toast.waitForExistence(timeout: 20) ? toast.label : nil
    }

    /// Every `-uitest` launch shows the first-run hint (`EditorModel.gestureHint`) once auto-hide is done. Waits for it
    /// to come and go, so a capture shows the editor at rest. The share extension keeps its own settings, so there it
    /// may not show at all. The dock's own line ("Tap a word to hide it. Drag ...") stays, so only the toast counts.
    private func waitOutTheHint(_ app: XCUIApplication) {
        let hint = app.staticTexts["Tap a word to hide it, or drag over an area"]
        if hint.waitForExistence(timeout: 12) {
            XCTAssertTrue(hint.waitForNonExistence(timeout: 8), "The hint should go by itself")
        }
        settle()
    }

    private func undoAutoHide(_ app: XCUIApplication) {
        app.buttons["editor.undo"].tap()
        XCTAssertTrue(waitUntil { self.canvas(app).label.contains("no hidden areas") }, "Undo takes the boxes off")
        settle()
    }

    private func redo(_ app: XCUIApplication) {
        app.buttons["editor.redo"].tap()
        XCTAssertTrue(waitUntil { !self.canvas(app).label.contains("no hidden areas") }, "Redo puts the boxes back")
        settle()
    }

    /// Copy, back on Home, and the PNG it made attached as `name`.
    private func copy(_ app: XCUIApplication, _ exports: URL, as name: String) {
        let copy = app.buttons["export.copy"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        copy.tap()
        XCTAssertTrue(app.buttons["home.photos"].waitForExistence(timeout: 15), "Copy goes back to Home")
        attachExport(exports, as: name)
    }

    private func attachExport(_ exports: URL, as name: String) {
        let file = exports.appendingPathComponent("export-1.png")
        XCTAssertTrue(
            waitUntil(10) { FileManager.default.fileExists(atPath: file.path) }, "Copy wrote no PNG to \(exports.path)")
        guard let png = try? Data(contentsOf: file) else { return XCTFail("Could not read \(file.path)") }
        attach(png, name)
    }

    /// Drags with the finger held still at the end, filming from another thread the whole time.
    private func dragFilming(
        from start: XCUICoordinate, to end: XCUICoordinate, velocity: CGFloat, hold: TimeInterval
    ) -> FilmedFrames {
        let baseline = XCUIScreen.main.screenshot().pngRepresentation
        let burst = Burst(screen: XCUIScreen.main)
        burst.start()
        start.press(
            forDuration: 0.1, thenDragTo: end, withVelocity: XCUIGestureVelocity(rawValue: velocity),
            thenHoldForDuration: hold)
        let frames = FilmedFrames(baseline: baseline, frames: burst.stop())
        print("film drag: \(frames.frames.count) frames, \(frames.distinct.count) distinct")
        return frames
    }

    private func tapWhenThere(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), "\(element) is missing")
        element.tap()
        settle()
    }

    // MARK: Queries

    /// The picture itself: the canvas's identifier is on the image, so its frame is the picture's.
    private func canvas(_ app: XCUIApplication) -> XCUIElement {
        app.anyElement("editor.canvas")
    }

    /// The first element whose whole label matches the regular expression `pattern`, such as a toast's.
    private func labelled(_ app: XCUIApplication, matching pattern: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label MATCHES %@", pattern)).firstMatch
    }

    private func recentTiles(_ app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "recent."))
    }

    /// A point on the image, from fractions of it from its top-left corner.
    private func point(_ app: XCUIApplication, in frame: CGRect, _ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.minX + x * frame.width, dy: frame.minY + y * frame.height))
    }

    private func point(_ app: XCUIApplication, in frame: CGRect, _ fraction: CGVector) -> XCUICoordinate {
        point(app, in: frame, fraction.dx, fraction.dy)
    }

    // MARK: Waiting and attaching

    /// The preview renders off the main thread after each change, so a capture waits a moment for it.
    private func settle() {
        Thread.sleep(forTimeInterval: 0.6)
    }

    private func waitUntil(_ timeout: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            Thread.sleep(forTimeInterval: 0.2)
        }
        return condition()
    }

    private func film(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func attach(_ png: Data, _ name: String) {
        let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Every distinct frame of a burst, so a better one can be picked by eye.
    private func attachDistinct(_ frames: FilmedFrames, as name: String) {
        for (index, png) in frames.distinct.enumerated() {
            attach(png, "\(name)-\(String(format: "%02d", index + 1))")
        }
    }
}

/// Frames filmed while a gesture ran. A frame that differs from the screen before the gesture shows the finger
/// moving, and the first frame that repeats is the finger held still at the end.
private struct FilmedFrames {
    let baseline: Data
    let frames: [Data]

    /// Each run of equal frames once, in order.
    var distinct: [Data] {
        frames.reduce(into: [Data]()) { result, frame in
            if result.last != frame { result.append(frame) }
        }
    }

    /// `count` frames spread evenly over the move, the last one with the finger held at the end. Empty when no frame
    /// shows the move.
    func picks(_ count: Int) -> [Data] {
        guard let first = frames.firstIndex(where: { $0 != baseline }) else { return [] }
        let repeated = frames.indices.dropFirst(first + 1).first { frames[$0] == frames[$0 - 1] }
        let held = repeated.map { $0 - 1 } ?? frames.count - 1
        return (1...count).map { step in frames[first + (held - first) * step / count] }
    }
}

/// Films the screen from another thread. `XCUIScreen.screenshot()` does not wait for the app to idle, so these frames
/// show a finger still on the glass while the main thread runs the gesture, which `app.screenshot()` never can. The
/// calls go through the Objective-C runtime because Swift isolates the XCUI types to the main actor.
private final class Burst: @unchecked Sendable {
    private let screen: NSObject
    private let lock = NSLock()
    private var frames: [Data] = []
    private var isStopping = false
    private var isDone = false

    init(screen: NSObject) {
        self.screen = screen
    }

    func start() {
        let thread = Thread { [self] in
            while !lock.withLock({ isStopping }) {
                autoreleasepool {
                    if let png = capture() { lock.withLock { frames.append(png) } }
                }
            }
            lock.withLock { isDone = true }
        }
        thread.start()
    }

    /// Stops filming and gives the frames. Runs the main run loop while it waits, in case a capture needs it.
    func stop() -> [Data] {
        lock.withLock { isStopping = true }
        let deadline = Date().addingTimeInterval(10)
        while !lock.withLock({ isDone }), Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        return lock.withLock { frames }
    }

    private func capture() -> Data? {
        let shot = screen.perform(NSSelectorFromString("screenshot"))?.takeUnretainedValue() as? NSObject
        return shot?.value(forKey: "PNGRepresentation") as? Data
    }
}
