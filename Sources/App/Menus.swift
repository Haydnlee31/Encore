import AppKit

extension App {
    @discardableResult func item(_ parent: NSMenu, _ title: String, _ action: Selector?, _ shortcut: String = "",
                                 checked: Bool = false, tag: Int = 0) -> NSMenuItem {
        let entry = NSMenuItem(title: title,action: action,keyEquivalent: shortcut)
        entry.target = self
        entry.tag = tag
        entry.state = checked ? .on : .off
        parent.addItem(entry)
        return entry
    }

    func submenu(_ menu: NSMenu, _ name: String) -> NSMenu {
        let child = NSMenu(title: name)
        let parent = NSMenuItem(title: name,action: nil,keyEquivalent: "")
        menu.addItem(parent)
        parent.submenu = child
        return child
    }

    func installMenu() {
        let main = NSMenu()
        let app = submenu(main,"ENCORE")
        item(app,"Show Options…",#selector(optionsMenu),",")
        item(app,"Controls & Listening…",#selector(help))
        app.addItem(.separator())
        app.addItem(withTitle:"Hide ENCORE",action:#selector(NSApplication.hide(_:)),keyEquivalent:"h")
        app.addItem(withTitle:"Quit ENCORE",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let audio = submenu(main,"Audio")
        item(audio,"Last Light · Full Band",#selector(demo),"d")
        item(audio,"After Rain · Nocturne",#selector(nocturne),"d").keyEquivalentModifierMask = [.command,.shift]
        item(audio,"Open Song…",#selector(openSong),"o")
        item(audio,"Listen to Mac Audio…",#selector(listenMenu),"l")
        audio.addItem(.separator())
        item(audio,"Play / Pause",#selector(toggle))
        item(audio,"Stop",#selector(stop),".")
        item(audio,"Replay Last Passage",#selector(replay))
        let display = submenu(main,"View")
        item(display,"Companion",#selector(companion),"e")
        item(display,"Toggle Full Screen",#selector(fullScreen),"f").keyEquivalentModifierMask = [.command,.control]
        item(display,"Diagnostics",#selector(toggleDiagnostics),"i")
        display.addItem(.separator())
        item(display,"Director’s Camera",#selector(chooseCamera(_:)),"0",tag: -1)
        for (index,shot) in Shot.allCases.enumerated() { item(display,shot.rawValue,#selector(chooseCamera(_:)),String(index+1),tag: index) }
        let windows = submenu(main,"Window")
        windows.addItem(withTitle:"Minimize",action:#selector(NSWindow.miniaturize(_:)),keyEquivalent:"m")
        windows.addItem(withTitle:"Close",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        NSApp.windowsMenu = windows
        NSApp.mainMenu = main
    }

    func popup(_ menu: NSMenu, at button: NSButton) {
        showControls()
        let origin = view.convert(NSPoint(x: 0,y: button.bounds.maxY + 8),from: button)
        menu.popUp(positioning: nil,at: origin,in: view)
        window.makeFirstResponder(view)
    }

    @objc func listenMenu() {
        let menu = NSMenu()
        item(menu,"MAC AUDIO  ·  LOCAL ANALYSIS ONLY",nil)
        item(menu,"Use only audio you may analyze.",nil)
        item(menu,"A browser may include other tabs.",nil)
        menu.addItem(.separator())
        let processes = AudioTap.sources()
        for source in [TapSource.system] + processes {
            let entry = item(menu,source.title,#selector(selectSource(_:)),checked: transport.currentSource == source)
            entry.representedObject = source
            if source == .system { menu.addItem(.separator()) }
        }
        if processes.isEmpty { item(menu,"Start playback in an app, then reopen this menu.",nil) }
        menu.addItem(.separator())
        if transport.state == .listening { item(menu,"Stop Listening",#selector(stop)) }
        item(menu,"Test With a Separate Player…",#selector(checkLine))
        item(menu,"Access & Troubleshooting…",#selector(help))
        popup(menu,at: listenButton)
    }

    @objc func selectSource(_ sender: NSMenuItem) {
        guard let source = sender.representedObject as? TapSource else { return }
        transport.listen(source)
    }

    @objc func checkLine() {
        let alert = NSAlert()
        alert.messageText = "Test live listening with Last Light?"
        alert.informativeText = """
        This replaces the current source and plays one minute of music at 25% gain through macOS’s afplay. Check your output volume first.

        ENCORE will request audio only from that new player. macOS may ask for System Audio Recording access. Nothing is saved. Click Listening or press ⌘. to stop both.
        """
        alert.addButton(withTitle:"Start Soundcheck")
        alert.addButton(withTitle:"Cancel").keyEquivalent = "\u{1b}"
        alert.beginSheetModal(for:window) { [weak self] response in
            if response == .alertFirstButtonReturn { self?.transport.startLineCheck() }
        }
    }

    @objc func optionsMenu() {
        let menu = NSMenu()
        item(menu,"Last Light · Full Band",#selector(demo))
        item(menu,"After Rain · Nocturne",#selector(nocturne))
        if transport.canReplay { item(menu,"Replay Last Passage   R",#selector(replay)) }
        let camera = submenu(menu,"Camera")
        item(camera,"Director’s Camera   0",#selector(chooseCamera(_:)),checked: settings.camera == nil,tag: -1)
        for (index,shot) in Shot.allCases.enumerated() {
            item(camera,"\(shot.rawValue)   \(index+1)",#selector(chooseCamera(_:)),checked: settings.camera == shot,tag: index)
        }
        let volume = submenu(menu,"Playback Volume")
        for value in [0,15,30,50,68,85,100] {
            item(volume,"\(value)%",#selector(setVolume(_:)),checked: Int((transport.volume*100).rounded()) == value,tag: value)
        }
        let sync = submenu(menu,"Visual Timing")
        item(sync,"Positive leads the audio  ·  [ / ] for 10 ms",nil)
        for offset in [-300,-150,-100,-50,0,50,100,150,300] {
            item(sync,String(format:"%+d ms",offset),#selector(setOffset(_:)),checked: abs(transport.offset*1000-Double(offset)) < 1,tag: offset)
        }
        menu.addItem(.separator())
        item(menu,"Concert View   F",#selector(fullScreen),checked: window.styleMask.contains(.fullScreen))
        item(menu,"Companion   C",#selector(companion),checked: settings.companion)
        item(menu,"Keep Companion on Top",#selector(preference(_:)),checked: floating,tag: 0)
        item(menu,"Transparent Surroundings",#selector(preference(_:)),checked: cutout,tag: 1)
        item(menu,"Reduced Motion",#selector(preference(_:)),checked: settings.reducedMotion,tag: 2)
        item(menu,"Gentle Lighting",#selector(preference(_:)),checked: settings.gentleLighting,tag: 3)
        menu.addItem(.separator())
        item(menu,"Diagnostics   D",#selector(toggleDiagnostics),checked: showDiagnostics)
        let ideas = submenu(menu,"Experiments")
        item(ideas,"Audio changes apply to the next source.",nil)
        let titles = ["Limb planning","Instrument evidence","Phrase memory","Crowd waves","One-take camera","Rooftop city","Local instant replay"]
        for (index,name) in titles.enumerated() {
            item(ideas,name,#selector(experiment(_:)),checked: settings.options.contains(Experiments(rawValue: 1 << index)),tag: index)
        }
        item(menu,"Controls & Listening…",#selector(help))
        popup(menu,at: menuButton)
    }

    @objc func chooseCamera(_ item: NSMenuItem) { setCamera(item.tag < 0 ? nil : Shot.allCases[item.tag]) }
    @objc func setVolume(_ item: NSMenuItem) { transport.volume = Float(item.tag) / 100; saveSettings() }
    @objc func setOffset(_ item: NSMenuItem) { transport.offset = Double(item.tag) / 1000; timing(0) }
    @objc func preference(_ item: NSMenuItem) {
        switch item.tag {
        case 0: floating.toggle()
        case 1: cutout.toggle()
        case 2: settings.reducedMotion.toggle()
        default: settings.gentleLighting.toggle()
        }
        if settings.companion { setCompanion(true) }
        saveSettings()
    }
    @objc func experiment(_ item: NSMenuItem) {
        settings.options.formSymmetricDifference(Experiments(rawValue: 1 << item.tag))
        transport.options = settings.options
        saveSettings()
    }
    @objc func help() {
        let alert = NSAlert()
        alert.messageText = "Welcome to the Green Room"
        alert.informativeText = """
        Space plays or pauses. ⌘D starts Soundcheck. Drop a local song into the room or press ⌘O. ⌘. stops everything.

        C companion  ·  F full screen  ·  H controls  ·  D diagnostics
        0 auto camera  ·  1–8 lock a shot  ·  R local replay
        [ / ] shift motion in 10 ms steps. Positive leads the sound.

        For permitted Mac audio, start playback first, then choose Listen (⌘L). A browser can include other tabs. System audio includes alerts and calls. Nothing is recorded or sent anywhere. Protected sources may be silent.

        No signal? In System Settings → Privacy & Security → Screen & System Audio Recording, allow ENCORE to receive system audio only. Reopen the app and choose the source again. No microphone or screen images are needed.
        """
        alert.addButton(withTitle:"Got it")
        alert.beginSheetModal(for: window)
    }
}
