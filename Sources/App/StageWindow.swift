import AppKit
import MetalKit
import UniformTypeIdentifiers

final class StageScreen: MTKView {
    var handle: ((NSEvent) -> Bool)?
    var activity: (() -> Void)?
    var dropped: ((URL) -> Void)?
    override var acceptsFirstResponder: Bool { true }
    override var mouseDownCanMoveWindow: Bool { true }
    override func keyDown(with event: NSEvent) {
        if handle?(event) != true { super.keyDown(with: event) }
    }
    override func mouseDown(with event: NSEvent) { activity?(); super.mouseDown(with: event) }
    override func mouseMoved(with event: NSEvent) { activity?() }
    override func mouseEntered(with event: NSEvent) { activity?() }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas where area.owner === self { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(rect: .zero,options: [.mouseMoved,.mouseEnteredAndExited,.activeAlways,.inVisibleRect],owner: self))
    }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        sender.draggingPasteboard.availableType(from: [.fileURL]) == nil ? [] : .copy
    }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let url = (sender.draggingPasteboard.readObjects(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly: true]) as? [URL])?.first else { return false }
        dropped?(url)
        return true
    }
}

final class BackstageButton: NSButton {
    var bright = false
    var hovered = false
    init(_ title: String, symbol: String, tip: String, target: AnyObject, action: Selector, bright: Bool = false) {
        super.init(frame: .zero)
        self.bright = bright
        self.target = target
        self.action = action
        self.title = title
        self.toolTip = tip
        isBordered = false
        wantsLayer = true
        font = .systemFont(ofSize: 12.5,weight: .semibold)
        setButtonType(.momentaryChange)
        setAccessibilityLabel(tip)
        setIcon(symbol)
        focusRingType = .none
        updateColors()
    }
    required init?(coder: NSCoder) { nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    func setIcon(_ name: String) {
        let config = NSImage.SymbolConfiguration(pointSize: 13,weight: .semibold)
        image = NSImage(systemSymbolName: name,accessibilityDescription: nil)?.withSymbolConfiguration(config)
        imagePosition = title.isEmpty ? .imageOnly : .imageLeading
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas where area.owner === self { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(rect: .zero,options: [.mouseEnteredAndExited,.inVisibleRect,.activeAlways],owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hovered = true; updateColors() }
    override func mouseExited(with event: NSEvent) { hovered = false; updateColors() }
    override func layout() { super.layout(); layer?.cornerRadius = bounds.height / 2 }
    func updateColors() {
        let tint = bright ? NSColor(srgbRed: 0.145,green: 0.103,blue: 0.122,alpha: 1) : .white
        contentTintColor = tint
        attributedTitle = NSAttributedString(string: title,attributes: [.foregroundColor:tint,.font:font ?? NSFont.systemFont(ofSize: 13)])
        let amber = NSColor(srgbRed: 1,green: hovered ? 0.85 : 0.766,blue: hovered ? 0.49 : 0.35,alpha: 1)
        layer?.backgroundColor = (bright ? amber : NSColor.white.withAlphaComponent(hovered ? 0.15 : 0.005)).cgColor
    }
}

final class Capsule: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor(srgbRed: 0.065,green: 0.059,blue: 0.095,alpha: 0.92).cgColor
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.white.withAlphaComponent(0.155).cgColor
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOffset = CGSize(width: 0,height: -4)
        layer?.shadowOpacity = 0.26
        layer?.shadowRadius = 14
    }
    required init?(coder: NSCoder) { nil }
    override func layout() { super.layout(); layer?.cornerRadius = min(24,bounds.height * 0.5) }
}

final class StageWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    var compact = false
    private var normalFrame: NSRect?
    private var compactFrame: NSRect?
    var savePlacement = true

    init(screen: StageScreen, testing: Bool) {
        let bounds = NSScreen.main?.visibleFrame ?? NSRect(x: 0,y: 0,width: 1440,height: 900)
        let width = min(1136,bounds.width * 0.84,bounds.height * 1.38)
        let rect = NSRect(x: bounds.midX-width/2,y: bounds.midY-width*0.30,width: width,height: width*0.60)
        super.init(contentRect: rect,styleMask: [.titled,.fullSizeContentView,.closable,.miniaturizable,.resizable],backing: .buffered,defer: false)
        isReleasedWhenClosed = false
        title = "ENCORE"
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isMovableByWindowBackground = true
        acceptsMouseMovedEvents = true
        appearance = NSAppearance(named: .darkAqua)
        backgroundColor = NSColor(srgbRed: 0.06,green: 0.04,blue: 0.09,alpha: 1)
        contentView = screen
        minSize = NSSize(width: 480,height: 310)
        collectionBehavior = [.fullScreenPrimary]
        savePlacement = !testing
        if !testing, let stored = UserDefaults.standard.string(forKey: "roomFrame") {
            setFrame(visible(NSRectFromString(stored),fallback: rect),display: true)
        }
    }

    func visible(_ requested: NSRect, fallback: NSRect) -> NSRect {
        guard requested.width >= minSize.width, requested.height >= minSize.height,
              let display = NSScreen.screens.max(by: { first,second in
                  first.visibleFrame.intersection(requested).width < second.visibleFrame.intersection(requested).width
              }),display.visibleFrame.intersects(requested) else { return fallback }
        let bounds = display.visibleFrame
        let width = min(bounds.width,requested.width)
        let height = min(bounds.height,requested.height)
        return NSRect(x: max(bounds.minX,min(requested.minX,bounds.maxX-width)),
                      y: max(bounds.minY,min(requested.minY,bounds.maxY-height)),width: width,height: height)
    }

    func remember() {
        guard savePlacement,!styleMask.contains(.fullScreen),!isMiniaturized else { return }
        UserDefaults.standard.set(NSStringFromRect(frame),forKey: compact ? "ampFrame" : "roomFrame")
    }

    func setCompanion(_ enabled: Bool, floating: Bool, transparent: Bool) {
        guard !styleMask.contains(.fullScreen) else { return }
        if enabled != compact {
            remember()
            let bounds = screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? frame
            if enabled {
                normalFrame = frame
                minSize = NSSize(width: 320,height: 218)
                let fallback = NSRect(x: bounds.maxX - 464,y: bounds.minY + 22,width: 442,height: 278)
                let stored = savePlacement ? UserDefaults.standard.string(forKey: "ampFrame").map(NSRectFromString) : nil
                setFrame(visible(compactFrame ?? stored ?? fallback,fallback: fallback),display: true)
            } else {
                compactFrame = frame
                minSize = NSSize(width: 480,height: 310)
                let fallback = NSRect(x: bounds.midX-450,y: bounds.midY-275,width: 900,height: 550)
                setFrame(visible(normalFrame ?? fallback,fallback: fallback),display: true)
            }
            compact = enabled
        }
        level = compact && floating ? .floating : .normal
        collectionBehavior = compact ? [.canJoinAllSpaces,.fullScreenAuxiliary] : [.fullScreenPrimary]
        isOpaque = !(compact && transparent)
        backgroundColor = isOpaque ? NSColor(srgbRed: 0.06,green: 0.04,blue: 0.09,alpha: 1) : .clear
        hasShadow = isOpaque
    }
}
