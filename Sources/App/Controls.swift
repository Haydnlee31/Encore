import AppKit
import MetalKit
import UniformTypeIdentifiers

extension App {
    func loadSettings() {
        settings.reducedMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        guard !smoke else { return }
        let defaults = UserDefaults.standard
        func flag(_ name: String, _ fallback: Bool) -> Bool { defaults.object(forKey: name) as? Bool ?? fallback }
        floating = flag("floating",true)
        cutout = flag("cutout",false)
        settings.gentleLighting = flag("gentle",settings.reducedMotion)
        settings.reducedMotion = flag("quiet",settings.reducedMotion)
        settings.camera = defaults.string(forKey: "shot").flatMap(Shot.init(rawValue:))
        if let bits = defaults.object(forKey: "experiments") as? Int { settings.options = Experiments(rawValue: bits) }
        transport.options = settings.options
        transport.offset = max(-0.5,min(0.5,defaults.double(forKey: "offset")))
        transport.volume = defaults.object(forKey: "volume") as? Float ?? 0.68
    }

    func saveSettings() {
        guard !smoke else { return }
        let defaults = UserDefaults.standard
        defaults.set(floating,forKey: "floating")
        defaults.set(cutout,forKey: "cutout")
        defaults.set(settings.gentleLighting,forKey: "gentle")
        defaults.set(settings.reducedMotion,forKey: "quiet")
        defaults.set(settings.camera?.rawValue,forKey: "shot")
        defaults.set(settings.options.rawValue,forKey: "experiments")
        defaults.set(transport.offset,forKey: "offset")
        defaults.set(transport.volume,forKey: "volume")
    }

    func setupControls() {
        view.addSubview(controls)
        playButton = BackstageButton("Play demo",symbol:"play.fill",tip:"Play or pause  ·  Space",target:self,action:#selector(toggle),bright:true)
        demoButton = BackstageButton("",symbol:"play.circle",tip:"Play the original demo  ·  ⌘D",target:self,action:#selector(demo))
        fileButton = BackstageButton("",symbol:"folder",tip:"Open a local song  ·  ⌘O",target:self,action:#selector(openSong))
        listenButton = BackstageButton("Listen",symbol:"waveform",tip:"Choose a Mac audio source  ·  ⌘L",target:self,action:#selector(listenMenu))
        stopButton = BackstageButton("",symbol:"stop.fill",tip:"Stop  ·  ⌘.",target:self,action:#selector(stop))
        menuButton = BackstageButton("",symbol:"slider.horizontal.3",tip:"Show options  ·  ⌘,",target:self,action:#selector(optionsMenu))
        compactButton = BackstageButton("",symbol:"pip.enter",tip:"Toggle companion  ·  C",target:self,action:#selector(companion))
        for button: BackstageButton in [playButton,demoButton,fileButton,listenButton,stopButton,menuButton,compactButton] { controls.addSubview(button) }
        listeningBadge = BackstageButton("Listening",symbol:"stop.circle.fill",tip:"Stop listening",target:self,action:#selector(stop))
        listeningBadge.isHidden = true
        view.addSubview(listeningBadge)
        for label in [toast,diagnostic] {
            label.isHidden = true
            label.textColor = .white
            label.wantsLayer = true
            label.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.81).cgColor
            label.layer?.cornerRadius = 9
            label.layer?.masksToBounds = true
            label.maximumNumberOfLines = 0
            label.lineBreakMode = .byWordWrapping
            view.addSubview(label)
        }
        diagnostic.font = .monospacedSystemFont(ofSize: 11,weight: .medium)
        toast.font = .systemFont(ofSize: 13,weight: .medium)
        toast.alignment = .center
        layoutControls()
    }

    func layoutControls() {
        let bounds = view.bounds
        let small = bounds.width < 600 || settings.companion
        let narrow = bounds.width < 396
        let idle = transport.state == .stopped || transport.state == .failed || transport.state == .ending
        let listening = transport.state == .listening
        let loaded = !idle && !listening
        let demoFirst = idle && transport.lastFile == nil
        let title = transport.state == .loading ? "Cancel" : transport.state == .paused ? "Resume" : transport.state == .playing ? "Pause" : demoFirst ? "Play demo" : "Play again"
        playButton.title = narrow || (!idle && small) ? "" : title
        playButton.setIcon(transport.state == .loading ? "xmark" : transport.state == .playing ? "pause.fill" : "play.fill")
        playButton.updateColors()
        listenButton.title = narrow ? "" : (listening ? "Source" : "Listen")
        listenButton.setIcon("waveform")
        listenButton.updateColors()
        compactButton.setIcon(settings.companion ? "pip.exit" : "pip.enter")
        let height: CGFloat = small ? 30 : 35
        let icon: CGFloat = small ? 33 : 39
        let cells: [(BackstageButton,CGFloat,Bool)] = [
            (playButton,playButton.title.isEmpty ? icon : 112,!listening),
            (stopButton,icon,loaded || listening),
            (demoButton,icon,!demoFirst && !small),
            (listenButton,listenButton.title.isEmpty ? icon : 87,true),
            (fileButton,icon,true),(compactButton,icon,true),(menuButton,icon,true)
        ]
        var cursor: CGFloat = 6
        for (button,width,enabled) in cells {
            button.isHidden = !enabled
            if enabled {
                button.frame = NSRect(x: cursor,y: 6,width: width,height: height)
                cursor += width + (small ? 1 : 3)
            }
        }
        let total = cursor + (small ? 5 : 3)
        controls.frame = NSRect(x: round((bounds.width-total)/2),y: small ? 10 : 19,width: total,height: height+12)
        listeningBadge.frame = NSRect(x: bounds.width - 129,y: bounds.height - 40,width: 115,height: 28)
        listeningBadge.contentTintColor = .systemMint
        listeningBadge.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.76).cgColor
        diagnostic.frame = NSRect(x: 14,y: max(5,bounds.height - 195),width: min(bounds.width-28,420),height: 154)
        if !toast.isHidden { layoutToast() }
    }

    func layoutToast() {
        let width = min(view.bounds.width-36,620)
        toast.preferredMaxLayoutWidth = width-14
        let height = min(view.bounds.height-80,toast.fittingSize.height + 14)
        toast.frame = NSRect(x: (view.bounds.width-width)/2,y: view.bounds.height-height-43,width: width,height: height)
    }

    func notify(_ message: String, seconds: Double = 2.8) {
        toastUntil = CACurrentMediaTime() + seconds
        toast.isHidden = false
        toast.stringValue = "\n" + message
        layoutToast()
    }

    func showControls() {
        visibleUntil = CACurrentMediaTime() + 2.6
        if !controlsShown { setControls(true) }
    }

    func setControls(_ visible: Bool) {
        controlsShown = visible
        controls.isHidden = !visible
        for kind in [NSWindow.ButtonType.closeButton,.miniaturizeButton,.zoomButton] {
            window.standardWindowButton(kind)?.isHidden = !visible
        }
    }

    func sourceChanged() {
        layoutControls()
        showControls()
        listeningBadge.isHidden = transport.state != .listening
        toast.isHidden = true
        if !transport.message.isEmpty { notify(transport.message,seconds: 12) }
        else if transport.state == .listening { notify("Listening to \(transport.title)  ·  Click Listening to stop.") }
        else if transport.state == .playing && transport.replayEnd != nil {
            let automatic = settings.camera == nil && !settings.companion && !settings.reducedMotion
            notify(automatic ? "Instant replay  ·  A second angle" : "Instant replay")
        }
        else if transport.state == .playing && transport.position < 0.15 { notify(transport.title,seconds: 2) }
        adjustFrameRate()
    }

    func adjustFrameRate() {
        view.preferredFramesPerSecond = settings.companion || !transport.isActive ? 30 : 60
    }

    func updateOverlay(_ frame: BandFrame, now: Double) {
        if !toast.isHidden && now > toastUntil { toast.isHidden = true }
        if controlsShown && now > visibleUntil && (transport.isActive || settings.companion) {
            let mouse = window.mouseLocationOutsideOfEventStream
            if !controls.frame.contains(mouse) { setControls(false) }
        }
        if transport.state == .listening, lastStatus != transport.status {
            lastStatus = transport.status
            listeningBadge.title = lastStatus.contains("Quiet") ? "Quiet · stop" : "Listening"
            listeningBadge.toolTip = "\(transport.title) — \(lastStatus). Click to stop."
            listeningBadge.updateColors()
            layoutControls()
        }
        guard showDiagnostics,now >= nextDiagnostic else { return }
        nextDiagnostic = now + 0.14
        let audio = frame.moment.feature
        let stats = transport.stats
        let db = 20 * log10(max(audio.rms,0.00001))
        let events = stats.recent.prefix(5).map(\.voice.rawValue).joined(separator:" · ")
        let source = String(transport.title.prefix(32))
        let label = transport.state == .listening ? "tap" : "file"
        let interval = display.interval.latest
        let timing = interval > 0 ? String(format:"display %.1f",interval) : String(format:"draw %.1f",draws.latest)
        diagnostic.stringValue = ["", "   \(transport.status)  /  \(source)",
            String(format:"   %6.2fs  %@  %5.1f dBFS  ·  %@",frame.time,frame.moment.chapter.rawValue,db,label),
            String(format:"   %5.1f BPM  conf %4.2f  phase %4.2f  alt %5.1f",audio.bpm,audio.confidence,audio.phase,audio.alternateBPM),
            String(format:"   bands %.2f · %.2f · %.2f    flux %.2f",audio.low,audio.mid,audio.high,audio.flux),
            "   hits  \(events.isEmpty ? "—" : events)",
            String(format:"   queue %d · drops %d · capture %.1f ms",stats.queueDepth,stats.drops,stats.captureMS),
            String(format:"   DSP %.2f ms  ·  ahead %.2fs  ·  output %.1f ms",stats.analysisMS,stats.analyzed-frame.time,transport.latencyMS),
            String(format:"   %@ ms · GPU %.1f ms · offset %+.0f ms",timing,gpuCost.latest,transport.offset*1000),
            "   \(renderer.instances) instances · \(renderer.missedFrames) missed · \(stats.discontinuities) resets"
        ].joined(separator:"\n")
    }

    @objc func demo() { transport.play(Assets.demo,title:"Last Light  /  The Green Room Quartet") }
    @objc func nocturne() { transport.play(Assets.nocturne,title:"After Rain  /  The Green Room Quartet") }
    @objc func toggle() {
        if (transport.state == .stopped || transport.state == .failed) && transport.lastFile == nil { demo() }
        else { transport.toggle() }
    }
    @objc func stop() { transport.stop() }
    @objc func replay() {
        guard transport.replayEnd == nil else { notify("Already replaying this passage."); return }
        guard transport.options.contains(.replay) else { notify("Enable Local instant replay in Experiments first."); return }
        guard transport.canReplay else { notify("Play at least three seconds of a local song first."); return }
        transport.replay()
    }
    @objc func openSong() {
        let panel = NSOpenPanel()
        panel.title = "Choose a song"
        panel.allowedContentTypes = [.audio]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.beginSheetModal(for: window) { [weak self] result in
            if result == .OK, let url = panel.url { self?.transport.play(url) }
        }
    }
    @objc func toggleDiagnostics() { showDiagnostics.toggle(); diagnostic.isHidden = !showDiagnostics; toast.isHidden = true }
    @objc func companion() { setCompanion(!settings.companion) }
    func setCompanion(_ enabled: Bool) {
        guard !window.styleMask.contains(.fullScreen) else { notify("Leave full screen first."); return }
        settings.companion = enabled
        settings.transparent = enabled && cutout
        window.setCompanion(enabled,floating: floating,transparent: settings.transparent)
        view.layer?.isOpaque = !settings.transparent
        adjustFrameRate()
        showControls()
        resize()
    }
    @objc func fullScreen() {
        if settings.companion { setCompanion(false) }
        window.toggleFullScreen(nil)
    }

    func setCamera(_ shot: Shot?) {
        settings.camera = shot
        saveSettings()
        notify(shot?.rawValue ?? "Director’s camera")
    }
    func timing(_ step: Double) {
        transport.offset = min(0.5,max(-0.5,transport.offset + step))
        saveSettings()
        notify(String(format: "Visual timing  %+.0f ms  ·  Positive leads the audio",transport.offset * 1000))
    }

    func handleKey(_ event: NSEvent) -> Bool {
        guard event.modifierFlags.intersection([.command,.option,.control]).isEmpty,
              let key = event.charactersIgnoringModifiers?.lowercased() else { return false }
        if event.isARepeat && !["[","]"].contains(key) { return true }
        switch key {
        case " ": toggle()
        case "c": companion()
        case "f": fullScreen()
        case "d": toggleDiagnostics()
        case "r": replay()
        case "k": setCamera(settings.camera == nil ? .house : nil)
        case "h": if controlsShown { visibleUntil = 0; setControls(false) } else { showControls() }
        case "[": timing(-0.01)
        case "]": timing(0.01)
        case "0": setCamera(nil)
        case "1"..."8": if let number = Int(key) { setCamera(Shot.allCases[number-1]) }
        case "\u{1b}":
            if window.styleMask.contains(.fullScreen) { fullScreen() }
            else if settings.companion { setCompanion(false) }
            else { showControls() }
        default: return false
        }
        return true
    }
}
