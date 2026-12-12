import Foundation
import QuartzCore

struct StreamStudy {
    let seed: UInt64

    func measure() throws -> AnalysisMetrics {
        let (pcm,rate) = try readMono("Resources/Soundcheck.wav")
        let live = ListeningSession(options:.standard)
        let local = ListeningSession(decoder:try Decoder(url:URL(fileURLWithPath:"Resources/AfterRain.wav")),options:.standard)
        local.request(through:16)
        var noise = FixtureNoise(state:seed)
        let first = CACurrentMediaTime()-1000
        var position = 0
        let pattern = [192,384,512,128,512,960,128,256,480,384]
        var packetCount = 0
        var queuePeak = 0
        var errors: [Double] = []
        var scheduleTime: [Double] = []
        var lookahead: [Double] = []
        var analysisTime: [Double] = []
        var maxStored = 0.0
        var seen = Set<DrumVoice>()
        var last = Chapter.idle
        var arrivals: [Double] = []
        var replayChecks = 0
        let ticks = Int(60 * Double(pcm.count) / rate)
        for tick in 0..<ticks {
            let time = Double(tick)/60
            let jitter = 0.005 + 0.004*noise.next()
            while position < pcm.count {
                let end = min(pcm.count,position + pattern[packetCount%pattern.count])
                if Double(end)/rate + jitter > time { break }
                let stamp = first + Double(position)/rate + 0.00025*noise.next()
                let depth = max(0,Int((time - Double(end)/rate-jitter)*rate/384))
                let chunk = TapPacket(samples:Array(pcm[position..<end]),sampleRate:rate,hostTime:stamp,drops:0,queueDepth:depth)
                live.receive(chunk)
                analysisTime.append(live.snapshot().analysisMS)
                queuePeak = max(queuePeak,depth)
                position = end
                packetCount += 1
            }
            let now = first+time
            let began = CACurrentMediaTime()
            let (frame,stats) = live.sample(position:nil,host:now,offset:0,clock:Float(time))
            scheduleTime.append((CACurrentMediaTime()-began)*1000)
            if stats.packets > 0 {
                precondition(stats.discontinuities == 0 && stats.analyzed <= time && stats.packets == packetCount)
                lookahead.append((stats.analyzed-time)*1000)
                errors.append((frame.time-time)*1000)
                for hit in stats.recent { seen.insert(hit.voice) }
                maxStored = max(maxStored,stats.analyzed - stats.history)
            }
            if last != frame.moment.chapter && frame.moment.chapter == .peak { arrivals.append(roundedMetric(time)) }
            last = frame.moment.chapter
            if tick % 211 == 0, time > 3 {
                let earlier = live.snapshot().analyzed
                precondition(live.reprise(endingAt:time) == nil)
                if local.snapshot().analyzed >= 15 {
                    let replay = local.reprise(endingAt:15)!
                    let clip = local.sample(position:replay.start,host:now,offset:0,clock:0)
                    precondition(clip.1.packets == 0 && clip.0.moment.arena == 0)
                    replayChecks += 1
                }
                let later = live.sample(position:nil,host:now,offset:0,clock:Float(time))
                precondition(earlier == later.1.analyzed && later.0.moment.feature.time == frame.moment.feature.time)
                let delayed = live.sample(position:nil,host:now,offset:-0.12,clock:0)
                let led = live.sample(position:nil,host:now,offset:0.12,clock:0)
                precondition(abs(led.0.time-delayed.0.time-0.24) < 1e-6)
            }
        }
        print("Injected live",packetCount,"packets",arrivals,"peaks",seen.count,"voices",maxStored,"retained",replayChecks,"isolation checks")
        precondition(arrivals.count == 1 && abs(arrivals[0]-33.4) < 0.11 && last == .idle)
        precondition(maxStored <= 6.1 && replayChecks > 0 && seen.count >= 6)
        precondition(errors.allSatisfy { abs($0) < 0.3 })
        let restart = first+64
        let data = Array(pcm[Int(rate*37)..<Int(rate*39)])
        for index in stride(from:0,to:data.count,by:512) {
            let end = min(data.count,index+512)
            live.receive(TapPacket(samples:Array(data[index..<end]),sampleRate:rate,hostTime:restart+Double(index)/rate,drops:4))
        }
        let resumed = live.sample(position:nil,host:restart+2,offset:0,clock:66)
        precondition(resumed.0.moment.ready > 0.96 && resumed.1.discontinuities == 1 && resumed.1.drops == 4)
        precondition(abs(resumed.0.time-2)<0.006 && resumed.0.moment.arena == 0)
        let stale = live.sample(position:nil,host:restart+4,offset:0,clock:68)
        precondition(stale.0.moment.chapter == .idle && stale.1.recent.isEmpty)
        live.receive(TapPacket(samples:[Float](repeating:0,count:1024),sampleRate:48000,hostTime:restart+4,drops:4))
        let switched = live.sample(position:nil,host:restart+4.023,offset:0,clock:68.023)
        precondition(switched.1.discontinuities == 2 && switched.0.time < 0.03 && switched.1.recent.isEmpty)
        precondition(switched.0.moment.feature.isSilent && switched.0.moment.feature.confidence == 0)
        live.stop()
        live.receive(TapPacket(samples:Array(data.prefix(512)),sampleRate:48000,hostTime:restart+4.02133,drops:4))
        precondition(live.snapshot().packets == switched.1.packets)
        local.stop()
        return ["seed":seed,"source":"injected synthetic TapPacket timestamps, no HAL, display or speaker",
                "frameRate":60,"packetFrames":pattern,"virtualDeliveryJitterMs":[1,9],"hostStampNoiseMs":0.25,
                "packets":packetCount,"maxSyntheticQueue":queuePeak,"maxRetainedSeconds":roundedMetric(maxStored),
                "hostToTimelineErrorMs":errorSummary(errors),"analysisLagBehindVirtualNowMs":errorSummary(lookahead.map { -$0 }),
                "sessionPublishMs":errorSummary(analysisTime),"sampleMs":errorSummary(scheduleTime),
                "voicesObserved":seen.map(\.rawValue).sorted(),"peakStarts":arrivals,"endsIdle":last == .idle,
                "independentLocalReplayChecks":replayChecks,"clockResets":switched.1.discontinuities,
                "forcedDrops":switched.1.drops,"staleInputFallsIdle":true,"offsetDeltaMs":240]
    }
}
