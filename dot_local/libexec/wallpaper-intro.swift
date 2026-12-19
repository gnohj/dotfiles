// Shows the wallpaper above the desktop: wallpaper-intro <still> <intro|-> <loop|->. One stays running, and each later call hands it the next wallpaper, which crossfades in.
import AppKit
import AVFoundation
import IOKit.ps

// A built loop opens on the intro's frame this long before its end, and dissolves in over the same span.
let handoff = 1.25
let crossfade = 0.3
let stateDir = URL(fileURLWithPath: ProcessInfo.processInfo.environment["XDG_STATE_HOME"] ?? NSHomeDirectory() + "/.local/state").appendingPathComponent("wallpaper-intro")
let requestFile = stateDir.appendingPathComponent("request")
let pidFile = stateDir.appendingPathComponent("player.pid")

struct Request: Equatable {
    let still: URL
    let intro: URL?
    let loop: URL?

    init?(_ fields: [String]) {
        guard fields.count >= 3, !fields[0].isEmpty else { return nil }
        still = URL(fileURLWithPath: fields[0])
        intro = fields[1] == "-" || fields[1].isEmpty ? nil : URL(fileURLWithPath: fields[1])
        loop = fields[2] == "-" || fields[2].isEmpty ? nil : URL(fileURLWithPath: fields[2])
    }

    init(still: URL, intro: URL?, loop: URL?) {
        self.still = still
        self.intro = intro
        self.loop = loop
    }

    static func saved() -> (Request, Date)? {
        guard let text = try? String(contentsOf: requestFile, encoding: .utf8),
              let request = Request(text.components(separatedBy: "\n")) else { return nil }
        let date = (try? requestFile.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
        return (request, date)
    }

    func save() {
        let temp = stateDir.appendingPathComponent("request.\(getpid())")
        let text = [still.path, intro?.path ?? "-", loop?.path ?? "-"].joined(separator: "\n") + "\n"
        guard (try? text.write(to: temp, atomically: false, encoding: .utf8)) != nil else { return }
        _ = rename(temp.path, requestFile.path)
    }
}

// Decoded at the screens' own resolution, so a 6K still costs no more than the display needs.
func decode(_ url: URL, screens: [CGSize]) -> CGImage? {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
          let width = props[kCGImagePropertyPixelWidth] as? CGFloat,
          let height = props[kCGImagePropertyPixelHeight] as? CGFloat, width > 0, height > 0 else { return nil }
    let scale = min(1, screens.map { max($0.width / width, $0.height / height) }.max() ?? 1)
    let options: [CFString: Any] = [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceShouldCacheImmediately: true,
        kCGImageSourceThumbnailMaxPixelSize: Int((max(width, height) * scale).rounded(.up)),
    ]
    return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
}

@MainActor
final class Scene {
    let request: Request
    unowned let owner: Player
    let introPlayer = AVPlayer()
    let loopPlayer = AVQueuePlayer()
    var looper: AVPlayerLooper?
    var containers: [CALayer] = []
    var stillLayers: [CALayer] = []
    var introLayers: [AVPlayerLayer] = []
    var loopLayers: [AVPlayerLayer] = []
    var watches: [NSKeyValueObservation] = []
    var boundary: Any?
    var ended: NSObjectProtocol?
    var stillReady = false
    var introStarted = false
    var introGone = false
    var revealed = false
    var looping = false
    var dead = false

    init(_ request: Request, owner: Player, roots: [CALayer]) {
        self.request = request
        self.owner = owner
        for player in [introPlayer, loopPlayer] {
            player.isMuted = true
            player.preventsDisplaySleepDuringVideoPlayback = false
        }
        introPlayer.actionAtItemEnd = .pause
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for root in roots {
            let container = CALayer()
            container.frame = root.bounds
            container.opacity = 0
            let still = CALayer()
            still.frame = root.bounds
            still.contentsGravity = .resizeAspectFill
            still.masksToBounds = true
            container.addSublayer(still)
            let intro = AVPlayerLayer(player: introPlayer)
            let loop = AVPlayerLayer(player: loopPlayer)
            for layer in [intro, loop] {
                layer.videoGravity = .resizeAspectFill
                layer.frame = root.bounds
                container.addSublayer(layer)
            }
            loop.opacity = 0
            root.addSublayer(container)
            containers.append(container)
            stillLayers.append(still)
            introLayers.append(intro)
            loopLayers.append(loop)
        }
        CATransaction.commit()
    }

    func begin() {
        let url = request.still
        let screens = owner.screenPixels
        DispatchQueue.global(qos: .userInteractive).async {
            let image = decode(url, screens: screens)
            DispatchQueue.main.async { MainActor.assumeIsolated { self.stillDecoded(image) } }
        }
        if let intro = request.intro {
            playIntro(intro)
        } else {
            introGone = true
            awaitLoop(until: Date().addingTimeInterval(120))
        }
    }

    func stillDecoded(_ image: CGImage?) {
        guard !dead else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for layer in stillLayers { layer.contents = image }
        CATransaction.commit()
        stillReady = true
        if introGone { reveal() }
    }

    func reveal() {
        guard !revealed, !dead else { return }
        revealed = true
        owner.revealed(self)
    }

    func playIntro(_ url: URL) {
        let item = AVPlayerItem(url: url)
        introPlayer.replaceCurrentItem(with: item)
        watches.append(introLayers[0].observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] layer, _ in
            guard layer.isReadyForDisplay else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.introReady() } }
        })
        watches.append(item.observe(\.status, options: [.new]) { [weak self] item, _ in
            let status = item.status
            let length = item.duration
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if status == .failed { self?.dropIntro() }
                    if status == .readyToPlay { self?.handOffBefore(length) }
                }
            }
        })
        // By its string, since the symbol's replacement only exists in the macOS 27 SDK.
        ended = NotificationCenter.default.addObserver(forName: Notification.Name("AVPlayerItemDidPlayToEndTimeNotification"), object: item, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.awaitLoop(until: Date().addingTimeInterval(120)) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            MainActor.assumeIsolated {
                if let self, !self.introStarted { self.dropIntro() }
            }
        }
    }

    func introReady() {
        guard !introStarted, !introGone, !dead else { return }
        introStarted = true
        // The old wallpaper gives way to the clip's first frame, which only then starts to move.
        reveal()
        DispatchQueue.main.asyncAfter(deadline: .now() + crossfade) { [weak self] in
            MainActor.assumeIsolated { self?.introPlayer.play() }
        }
    }

    // An intro that cannot play, or a loop that never arrives after it, leaves the still.
    func dropIntro() {
        guard !introGone, !dead else { return }
        introGone = true
        CATransaction.begin()
        CATransaction.setAnimationDuration(introStarted ? 0.4 : 0)
        CATransaction.setCompletionBlock { [weak self] in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.introPlayer.replaceCurrentItem(with: nil) } }
        }
        for layer in introLayers { layer.opacity = 0 }
        CATransaction.commit()
        if stillReady { reveal() }
    }

    func handOffBefore(_ length: CMTime) {
        guard boundary == nil, let url = request.loop, length.isNumeric, length.seconds > handoff * 2 else { return }
        let at = CMTimeSubtract(length, CMTime(seconds: handoff, preferredTimescale: 600))
        boundary = introPlayer.addBoundaryTimeObserver(forTimes: [NSValue(time: at)], queue: .main) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.dead, self.looper == nil, FileManager.default.fileExists(atPath: url.path) else { return }
                self.startLoop(url)
            }
        }
    }

    // A loop still being downloaded or built appears later; until then the still or the intro's last frame shows.
    func awaitLoop(until deadline: Date) {
        guard !dead, looper == nil else { return }
        guard let url = request.loop else {
            if introStarted { dropIntro() }
            return
        }
        if FileManager.default.fileExists(atPath: url.path) {
            startLoop(url)
        } else if Date() > deadline {
            dropIntro()
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                MainActor.assumeIsolated { self?.awaitLoop(until: deadline) }
            }
        }
    }

    func startLoop(_ url: URL) {
        looper = AVPlayerLooper(player: loopPlayer, templateItem: AVPlayerItem(url: url))
        watches.append(loopLayers[0].observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] layer, _ in
            guard layer.isReadyForDisplay else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.loopReady() } }
        })
    }

    func loopReady() {
        guard !looping, !dead else { return }
        looping = true
        let fromIntro = introStarted && !introGone
        if owner.onACPower() {
            CATransaction.begin()
            CATransaction.setAnimationDuration(fromIntro ? handoff : (revealed ? crossfade : 0))
            CATransaction.setCompletionBlock { [weak self] in
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.introPlayer.replaceCurrentItem(with: nil) } }
            }
            for layer in loopLayers { layer.opacity = 1 }
            CATransaction.commit()
            introGone = true
        } else {
            dropIntro()
        }
        if stillReady { reveal() }
        owner.update()
    }

    // The loop runs only while it can be seen and costs nothing on battery; there the still shows, as Omarchy does.
    func motion(ac: Bool, running: Bool) {
        guard looping else { return }
        let want: Float = ac ? 1 : 0
        if loopLayers.first?.opacity != want {
            if ac { loopPlayer.seek(to: .zero) }
            CATransaction.begin()
            CATransaction.setAnimationDuration(0.4)
            for layer in loopLayers { layer.opacity = want }
            CATransaction.commit()
        }
        if ac && running { loopPlayer.play() } else { loopPlayer.pause() }
    }

    func tearDown() {
        dead = true
        watches.removeAll()
        if let boundary { introPlayer.removeTimeObserver(boundary) }
        boundary = nil
        if let ended { NotificationCenter.default.removeObserver(ended) }
        introPlayer.pause()
        loopPlayer.pause()
        looper = nil
        introPlayer.replaceCurrentItem(with: nil)
        loopPlayer.removeAllItems()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for container in containers { container.removeFromSuperlayer() }
        CATransaction.commit()
    }
}

@MainActor
final class Player {
    var windows: [NSWindow] = []
    var roots: [CALayer] = []
    var current: Scene?
    var pending: Scene?
    var instant = false
    var screensAsleep = false
    var screenPixels: [CGSize] = []

    func buildWindows() {
        for screen in NSScreen.screens {
            let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.setFrame(screen.frame, display: false)
            // One above the wallpaper and under the desktop icons, on every Space, invisible to the window manager and the mouse.
            window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            window.ignoresMouseEvents = true
            window.isOpaque = false
            window.hasShadow = false
            window.backgroundColor = .clear
            window.isReleasedWhenClosed = false
            let bounds = CGRect(origin: .zero, size: screen.frame.size)
            let root = CALayer()
            root.frame = bounds
            let view = NSView(frame: bounds)
            view.layer = root
            view.wantsLayer = true
            window.contentView = view
            window.orderFrontRegardless()
            windows.append(window)
            roots.append(root)
            NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.update() }
            }
        }
        screenPixels = NSScreen.screens.map { CGSize(width: $0.frame.width * $0.backingScaleFactor, height: $0.frame.height * $0.backingScaleFactor) }
    }

    func show(_ request: Request, instant: Bool = false) {
        var request = request
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            request = Request(still: request.still, intro: nil, loop: nil)
        }
        if request.intro == nil, request == (pending ?? current)?.request { return }
        pending?.tearDown()
        let scene = Scene(request, owner: self, roots: roots)
        pending = scene
        self.instant = instant
        scene.begin()
    }

    func revealed(_ scene: Scene) {
        guard scene === pending else { return }
        pending = nil
        let old = current
        current = scene
        CATransaction.begin()
        CATransaction.setAnimationDuration(instant ? 0 : crossfade)
        CATransaction.setCompletionBlock { [weak self] in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    old?.tearDown()
                    self?.setDesktop(scene.request.still)
                    self?.releaseStill(scene, until: Date().addingTimeInterval(8))
                }
            }
        }
        for container in scene.containers { container.opacity = 1 }
        CATransaction.commit()
        instant = false
        update()
    }

    // The desktop's own picture follows, so a quit player or a new Space shows the same wallpaper.
    func setDesktop(_ still: URL) {
        let options: [NSWorkspace.DesktopImageOptionKey: Any] = [
            .imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue,
            .allowClipping: true,
        ]
        for screen in NSScreen.screens where NSWorkspace.shared.desktopImageURL(for: screen)?.standardizedFileURL.path != still.standardizedFileURL.path {
            try? NSWorkspace.shared.setDesktopImageURL(still, for: screen, options: options)
        }
    }

    // Once the desktop shows the same picture, the scene's own copy of the still is only memory.
    func releaseStill(_ scene: Scene, until deadline: Date) {
        guard scene === current else { return }
        let target = scene.request.still.standardizedFileURL.path
        if NSScreen.screens.allSatisfy({ NSWorkspace.shared.desktopImageURL(for: $0)?.standardizedFileURL.path == target }) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
                MainActor.assumeIsolated {
                    guard scene === self?.current else { return }
                    CATransaction.begin()
                    CATransaction.setDisableActions(true)
                    for layer in scene.stillLayers { layer.contents = nil }
                    CATransaction.commit()
                }
            }
        } else if Date() < deadline {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                MainActor.assumeIsolated { self?.releaseStill(scene, until: deadline) }
            }
        }
    }

    func onACPower() -> Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let source = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else { return true }
        return (source as String) == kIOPMACPowerKey
    }

    func update() {
        let ac = onACPower()
        let visible = windows.contains { $0.occlusionState.contains(.visible) }
        for scene in [current, pending].compactMap({ $0 }) {
            scene.motion(ac: ac, running: visible && !screensAsleep)
        }
    }

    func takeRequest() {
        if let (request, _) = Request.saved() { show(request) }
    }

    // A display added or removed changes every window's frame; the wallpaper comes back on the new ones at once.
    func rebuild() {
        guard let request = (pending ?? current)?.request else { return }
        pending?.tearDown()
        current?.tearDown()
        pending = nil
        current = nil
        for window in windows { window.orderOut(nil) }
        windows.removeAll()
        roots.removeAll()
        buildWindows()
        show(Request(still: request.still, intro: nil, loop: request.loop), instant: true)
    }

    func observeSystem() {
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.screensAsleep = true
                self?.update()
            }
        }
        workspace.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.screensAsleep = false
                self?.update()
            }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuild() }
        }
        if let source = IOPSNotificationCreateRunLoopSource({ _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { running?.update() } }
        }, nil)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
        }
    }
}

@MainActor var running: Player?

let args = CommandLine.arguments
guard args.count == 4, let asked = Request(Array(args[1...])) else {
    FileHandle.standardError.write("usage: wallpaper-intro <still> <intro|-> <loop|->\n".data(using: .utf8)!)
    exit(2)
}
// Ignored before anything else, so a hand-off that lands while this starts up cannot kill it.
signal(SIGUSR1, SIG_IGN)
try? FileManager.default.createDirectory(at: stateDir, withIntermediateDirectories: true)
let launched = Date()
let lock = open(stateDir.appendingPathComponent("player.lock").path, O_CREAT | O_RDWR, 0o644)
if lock < 0 || flock(lock, LOCK_EX | LOCK_NB) != 0 {
    // A player already owns the screens: hand it this wallpaper instead.
    asked.save()
    if let text = try? String(contentsOf: pidFile, encoding: .utf8), let pid = pid_t(text.trimmingCharacters(in: .whitespacesAndNewlines)) {
        kill(pid, SIGUSR1)
    }
    exit(0)
}
try? "\(getpid())\n".write(to: pidFile, atomically: true, encoding: .utf8)

MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let player = Player()
    running = player
    player.buildWindows()
    player.observeSystem()
    let handoffs = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)
    handoffs.setEventHandler { MainActor.assumeIsolated { player.takeRequest() } }
    handoffs.resume()
    // A newer wallpaper may have been asked for while this one started, before its signal had a handler.
    if let (saved, at) = Request.saved(), saved != asked, at >= launched {
        player.show(saved)
    } else {
        player.show(asked)
    }
    withExtendedLifetime(handoffs) { app.run() }
}
