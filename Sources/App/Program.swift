import AppKit
import MetalKit

@main struct Program {
    @MainActor static func main() {
        let args = Arguments()
        if args.has("--trace") || args.has("--render") || args.has("--bench") || args.has("--raw") {
            do { try Lab(args).run() }
            catch { FileHandle.standardError.write(Data("ENCORE: \(error.localizedDescription)\n".utf8)); exit(1) }
            return
        }
        let app = NSApplication.shared
        let delegate = App(args: args)
        app.setActivationPolicy(args.has("--smoke") ? .accessory : .regular)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

final class App: NSObject, NSApplicationDelegate, NSWindowDelegate, MTKViewDelegate {
    let args: Arguments
    let transport = Transport()
    let theater = Theater()
    var settings = ShowSettings()
    var window: StageWindow!
    var view: StageScreen!
    var renderer: StageRenderer!
    let controls = Capsule()
    var playButton: BackstageButton!
    var demoButton: BackstageButton!
    var listenButton: BackstageButton!
    var fileButton: BackstageButton!
    var menuButton: BackstageButton!
    var compactButton: BackstageButton!
    var stopButton: BackstageButton!
    var listeningBadge: BackstageButton!
    let diagnostic = NSTextField(wrappingLabelWithString: "")
    let toast = NSTextField(wrappingLabelWithString: "")
    var visibleUntil: Double = 0
    var toastUntil: Double = 0
    var nextDiagnostic = 0.0
    var controlsShown = true
    var showDiagnostics = false
    var floating = true
    var cutout = false
    let draws = Sampler()
    let gpuCost = Sampler()
    let cpuCost = Sampler()
    let scheduleCost = Sampler()
    let display = DisplayClock()
    let inspection = PlaybackInspection()
    var lastFrameTime = 0.0
    var drawn = 0
    var unavailable = 0
    var lastState: Chapter?
    var lastStatus = ""
    var smoke: Bool { args.has("--smoke") }
    lazy var recordTimeline = smoke && args.has("--timeline")

    init(args: Arguments) { self.args = args }

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            guard let device = MTLCreateSystemDefaultDevice() else { throw RenderError.unavailable("ENCORE requires a Mac with Metal support.") }
            renderer = try StageRenderer(device: device,shader: Assets.shader)
            view = StageScreen(frame: .zero,device: device)
            view.colorPixelFormat = .bgra8Unorm
            view.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
            view.framebufferOnly = true
            view.autoResizeDrawable = false
            view.preferredFramesPerSecond = 60
            view.registerForDraggedTypes([.fileURL])
            view.handle = { [weak self] event in self?.handleKey(event) == true }
            view.dropped = { [weak self] url in self?.transport.play(url) }
            view.activity = { [weak self] in self?.showControls() }
            window = StageWindow(screen: view,testing: smoke)
            window.delegate = self
            loadSettings()
            if smoke {
                transport.volume = 0
                transport.offset = min(0.5,max(-0.5,args.number("--offset",0)))
                floating = false
            }
            setupControls()
            installMenu()
            transport.onChange = { [weak self] in self?.sourceChanged() }
            sourceChanged()
            if args.has("--companion") { setCompanion(true) }
            resize()
            let withoutDraws = smoke && args.has("--without-draws")
            view.isPaused = withoutDraws
            if !withoutDraws { view.delegate = self }
            window.makeFirstResponder(view)
            if smoke {
                if args.has("--present") {
                    window.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary]
                    if let bounds = window.screen?.visibleFrame {
                        window.setFrameOrigin(NSPoint(x:max(bounds.minX,bounds.maxX-window.frame.width-22),y:bounds.minY+22))
                    }
                    window.orderFront(nil)
                } else { window.orderBack(nil) }
                scheduleSmoke()
            } else {
                window.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps: true)
            }
            if smoke && args.has("--soak") { inspection.exercise(self) }
            else if args.has("--file") { transport.play(args.file) }
            else if args.has("--nocturne") { nocturne() }
            else if args.has("--demo") { demo() }
            NSWorkspace.shared.notificationCenter.addObserver(self,selector: #selector(sleeping),name: NSWorkspace.willSleepNotification,object: nil)
            NSWorkspace.shared.notificationCenter.addObserver(self,selector: #selector(woke),name: NSWorkspace.didWakeNotification,object: nil)
        } catch { fatal(error) }
    }

    func fatal(_ error: Error) {
        if smoke { print("FATAL \(error.localizedDescription)"); exit(1) }
        view?.isPaused = true
        let alert = NSAlert(error: error)
        alert.runModal()
        NSApp.terminate(nil)
    }

    @objc func sleeping() { transport.stop(); view.isPaused = true }
    @objc func woke() { view.isPaused = false; notify("Welcome back. Choose a source to resume.") }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ notification: Notification) {
        window?.remember()
        transport.onChange = nil
        transport.stop()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }
    func windowDidResize(_ notification: Notification) { resize() }
    func windowDidChangeScreen(_ notification: Notification) { resize() }
    func windowWillClose(_ notification: Notification) { window.remember(); transport.stop() }
    func windowDidEnterFullScreen(_ notification: Notification) { showControls(); resize() }
    func windowDidExitFullScreen(_ notification: Notification) { showControls(); resize() }
    func mtkView(_ view: MTKView,drawableSizeWillChange size: CGSize) {}
    func resize() {
        guard let view,view.bounds.width > 0,view.bounds.height > 0 else { return }
        let cap: CGFloat = settings.companion ? 820 : 1664
        let scale = min(view.window?.backingScaleFactor ?? 2,cap / view.bounds.width,1110 / view.bounds.height)
        view.drawableSize = CGSize(width: max(2,(view.bounds.width*scale).rounded()),height: max(2,(view.bounds.height*scale).rounded()))
        if playButton != nil { layoutControls() }
    }

    func draw(in surface: MTKView) {
        let now = CACurrentMediaTime()
        let lead = display.delay
        let frame = transport.frame(at: now,displayDelay: lead)
        scheduleCost.add((CACurrentMediaTime()-now)*1000)
        updateOverlay(frame,now: now)
        if smoke { inspection.observe(self,now:now) }
        guard let drawable = surface.currentDrawable else { unavailable += 1; return }
        let began = CACurrentMediaTime()
        if lastFrameTime > 0 { draws.add((began-lastFrameTime)*1000) }
        lastFrameTime = began
        let local = transport.state == .playing
        let row = recordTimeline && local ? "\(drawn),\(now),\(transport.position),\(frame.time),\(transport.offset),\(transport.stats.analyzed-transport.position),\(transport.stats.analysisMS),\(transport.latencyMS),\(frame.moment.chapter.rawValue),\(frame.clock)" : nil
        drawable.addPresentedHandler { [display] result in
            display.displayed(result.presentedTime,submitted:now,lead:lead,local:local,row:row)
        }
        theater.compose(frame,settings: settings,aspect: Float(drawable.texture.width) / Float(drawable.texture.height))
        do {
            if try renderer.render(theater.set,lens: theater.lens,lighting: theater.lighting,into: drawable.texture,drawable: drawable,finished: { [gpuCost] cost in gpuCost.add(cost) }) { drawn += 1 }
            cpuCost.add((CACurrentMediaTime()-began) * 1000)
            if smoke, lastState != frame.moment.chapter {
                lastState = frame.moment.chapter
                print(String(format:"%.3f · ",transport.position) + frame.moment.chapter.rawValue)
            }
        } catch { fatal(error) }
    }

    func scheduleSmoke() {
        let seconds = min(10800,max(1,args.number("--smoke",8)))
        if args.has("--interrupt") {
            for delay in [1.1,1.5,1.64,1.9,2.2,2.6] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.transport.toggle() }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self else { return }
            print("Smoke \(self.view.drawableSize) · \(self.transport.status) at \(self.transport.position) · \(self.drawn) frames · \(self.renderer.missedFrames) missed · \(self.unavailable) unavailable")
            print("Draw interval ms \(self.draws.report())\nSchedule ms \(self.scheduleCost.report())\nCPU encode ms \(self.cpuCost.report())\nGPU ms \(self.gpuCost.report())")
            print(self.display.summary())
            print("Window visible to compositor: \(self.window.occlusionState.contains(.visible)) · scale \(self.window.backingScaleFactor)")
            self.inspection.finish()
            if self.args.has("--without-draws") && self.args.has("--demo") {
                let delta = self.transport.stats.analyzed - self.transport.position
                let passed = self.transport.position > seconds - 2 && delta > 0 && self.drawn == 0
                print("Without draws · \(passed ? "PASS" : "FAIL") · \(delta) s ahead")
            }
            if let path = self.args.value("--timeline") {
                do { try self.display.write(to:path) } catch { self.fatal(error) }
            }
            if self.transport.state == .failed { print(self.transport.message) }
            NSApp.terminate(nil)
        }
    }
}
