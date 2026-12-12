import AppKit
import Darwin

private struct Usage {
    let cpu: Double
    let peakMB: Double
    let residentMB: Double

    init() {
        var usage = rusage()
        getrusage(RUSAGE_SELF,&usage)
        let user = Double(usage.ru_utime.tv_sec) + Double(usage.ru_utime.tv_usec)*1e-6
        let system = Double(usage.ru_stime.tv_sec) + Double(usage.ru_stime.tv_usec)*1e-6
        cpu = user + system
        peakMB = Double(usage.ru_maxrss)/1048576
        var info = mach_task_basic_info()
        var words = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.stride/4)
        let code = withUnsafeMutablePointer(to:&info) { pointer in
            pointer.withMemoryRebound(to:integer_t.self,capacity:Int(words)) { storage in
                task_info(mach_task_self_,task_flavor_t(MACH_TASK_BASIC_INFO),storage,&words)
            }
        }
        residentMB = code == KERN_SUCCESS ? Double(info.resident_size)/1048576 : -1
    }
}

final class PlaybackInspection {
    private let started = CACurrentMediaTime()
    private let initial = Usage()
    private var nextMark = 30.0
    private var maxRetention = 0.0
    private var maxAhead = 0.0
    private var lowWater = Double.infinity
    private var starved = 0
    private var sources = 0
    private var replays = 0
    private var checks = 0
    private var failures = 0
    private var expectedFailure = false
    private var previous = Transport.State.stopped
    private let analysis = Sampler()
    private var lastAnalysis = 0.0

    func observe(_ app: App, now: Double) {
        let transport = app.transport
        let stats = transport.stats
        if transport.state != previous {
            if transport.state == .failed && !expectedFailure { verify(false,"unexpected decode failure") }
            previous = transport.state
        }
        if transport.state == .playing {
            let ahead = stats.analyzed - transport.position
            maxRetention = max(maxRetention,stats.analyzed-stats.history)
            maxAhead = max(maxAhead,ahead)
            lowWater = min(lowWater,ahead)
            if ahead < 0.2 { starved += 1 }
            if stats.analyzed != lastAnalysis {
                analysis.add(stats.analysisMS)
                lastAnalysis = stats.analyzed
            }
        }
        if now-started > nextMark {
            let usage = Usage()
            print(String(format:"%.0fs RSS %.1f MiB · ahead %.2f · history %.2f · %d frames",now-started,usage.residentMB,stats.analyzed-transport.position,stats.analyzed-stats.history,app.drawn))
            fflush(stdout)
            nextMark += 30
        }
    }

    private func verify(_ condition: Bool, _ label: String) {
        checks += 1
        if !condition { failures += 1; print("CHECK FAILED · \(label)") }
    }

    func exercise(_ app: App) {
        let transport = app.transport
        let seconds = app.args.number("--smoke",8)
        func after(_ delay: Double, _ work: @escaping () -> Void) {
            let deadline = delay + 3
            guard deadline < seconds else { return }
            DispatchQueue.main.asyncAfter(deadline:.now()+deadline,execute:work)
        }
        expectedFailure = true
        transport.play(Assets.shader)
        after(1.1) { [self] in
            verify(transport.state == .failed && !transport.message.isEmpty,"invalid audio")
            expectedFailure = false
            app.demo()
        }
        for index in 0..<8 {
            after(2.3 + Double(index)*0.129) { [self] in
                transport.toggle()
                verify(transport.state == (index.isMultiple(of:2) ? .paused : .playing),"rapid pause")
            }
        }
        after(7.3) { [self] in
            transport.replay()
            verify(transport.replayEnd != nil && transport.position < 0.01,"early replay")
            transport.replay()
            verify(transport.replayEnd != nil && !transport.canReplay,"nested replay")
        }
        after(13.8) { [self] in
            verify(transport.replayEnd == nil && transport.position > 5,"replay exited")
            app.sleeping()
            verify(!transport.isActive && transport.stats.analyzed == 0,"sleep handler")
        }
        after(14.2) {
            app.woke()
            app.nocturne()
            app.demo()
            app.nocturne()
        }
        after(15.5) { [self] in
            verify(transport.state == .playing && transport.lastFile == Assets.nocturne && transport.position < 2,"source generations")
        }
        var playlist = [(Assets.demo,68.0),(Assets.nocturne,52.0)]
        if let path = app.args.value("--playlist") {
            let folder = URL(fileURLWithPath:path,isDirectory:true)
            playlist += [(folder.appendingPathComponent("jump.wav"),27),(folder.appendingPathComponent("set.wav"),177)]
        }
        var start = 17.0
        var index = 0
        while start < seconds {
            let choice = playlist[index % playlist.count]
            let compact = index % 3 == 1
            let replay = index % 4 == 3
            let shift = [0.0,0.08,-0.05,0.0][index % 4]
            after(start) { [self] in
                app.cutout = compact && sources % 2 == 0
                app.setCompanion(compact)
                app.window.orderBack(nil)
                transport.offset = shift
                transport.play(choice.0)
                sources += 1
                print("Start #\(sources) · \(app.view.drawableSize) · offset \(shift)")
            }
            after(start+2) { [self] in
                verify(transport.state == .playing && transport.position > 0.25 && transport.volume == 0,"muted playback")
                verify(transport.stats.analyzed < 8 && transport.stats.packets == 0,"source reset")
            }
            if replay {
                let point = start + min(118,choice.1-21)
                after(point) { [self] in
                    let original = transport.position
                    transport.replay()
                    verify(transport.replayEnd != nil && original-transport.position >= 3 && transport.position >= transport.stats.history,"bounded replay")
                    replays += 1
                }
            }
            if index.isMultiple(of:3) {
                after(start+6) { app.toggleDiagnostics() }
                after(start+11) { app.toggleDiagnostics() }
            }
            start += choice.1
            index += 1
            if index.isMultiple(of:playlist.count) { playlist.swapAt(0,1) }
        }
    }

    func finish() {
        let usage = Usage()
        let elapsed = CACurrentMediaTime()-started
        print(String(format:"%.2f s elapsed · %.2f%% of one CPU · peak %.1f MiB · final %.1f MiB",elapsed,100*(usage.cpu-initial.cpu)/elapsed,usage.peakMB,usage.residentMB))
        if lowWater.isFinite {
            print(String(format:"Buffered history max %.3f s · ahead min %.3f max %.3f s · %d frames <200 ms ahead",maxRetention,lowWater,maxAhead,starved))
        }
        print("Last decode + direction per observed advance ms \(analysis.report())")
        print("Inspection · \(sources) playlist loads · \(replays) reprises · \(checks) checks · \(failures) failures")
    }
}
