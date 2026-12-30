import AVFoundation
import os

/// The audio render thread owns the clock. The display only samples completed beats.
/// Try-locks let the hardware continue with its previous settings during a UI edit.
final class BeatOutput: @unchecked Sendable {
    private let settings: OSAllocatedUnfairLock<Rhythm>
    private let status = OSAllocatedUnfairLock(initialState: (tick: Tick?.none, nearClick: false))
    private var active: Rhythm
    private let renderer = BeatRenderer(rate: 48000)

    init(_ rhythm: Rhythm) {
        active = rhythm
        settings = OSAllocatedUnfairLock(initialState: rhythm)
    }

    var tick: Tick? { status.withLock { $0.tick } }
    var nearClick: Bool { status.withLock { $0.nearClick } }
    func update(_ value: Rhythm) { settings.withLock { $0 = value } }

    func makeSource(format: AVAudioFormat) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { [self] _, _, frameCount, output in
            let list = UnsafeMutableAudioBufferListPointer(output)
            guard let data = list.first?.mData?.assumingMemoryBound(to: Float.self) else { return kAudio_ParamError }
            if let new = settings.withLockIfAvailable({ $0 }) { active = new }
            let buffer = UnsafeMutableBufferPointer(start: data, count: Int(frameCount))
            renderer.render(buffer, rhythm: active)
            let tick = renderer.current, nearClick = renderer.nearClick
            _ = status.withLockIfAvailable { $0 = (tick, nearClick) }
            return noErr
        }
    }
}

/// Taps may contain any number of frames. Downmix to the first microphone channel,
/// convert unusual hardware rates on the analysis queue and retain partial hops.
final class MicrophoneStream: @unchecked Sendable {
    private let queue = DispatchQueue(label: "cn.lvpai.analysis", qos: .userInitiated)
    private let capacity = DispatchSemaphore(value: 4)
    private let result = OSAllocatedUnfairLock(initialState: Sound())
    private let pitch: PitchEngine
    private let converter: AVAudioConverter?
    private var hop: [Float] = []
    private var nearClick = false
    var sound: Sound { result.withLock { $0 } }

    init(rate: Double) throws {
        let native = rate == 44100 || rate == 48000
        pitch = PitchEngine(sampleRate: native ? Int(rate) : 48000)
        if native {
            converter = nil
        } else {
            guard rate >= 8000, rate <= 384000,
                let from = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
                let to = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 1),
                let resampler = AVAudioConverter(from: from, to: to)
            else { throw AudioFailure.input }
            converter = resampler
        }
        hop.reserveCapacity(pitch.hop)
    }

    func submit(_ buffer: AVAudioPCMBuffer, click: Bool) {
        guard let channel = buffer.floatChannelData?[0], buffer.frameLength > 0,
            capacity.wait(timeout: .now()) == .success
        else { return }
        let samples = Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
        queue.async { [self] in
            defer { capacity.signal() }
            if let converter {
                resample(samples, using: converter, click: click)
            } else {
                samples.withUnsafeBufferPointer { consume($0, click: click) }
            }
        }
    }

    private func resample(_ samples: [Float], using converter: AVAudioConverter, click: Bool) {
        let ratio = converter.outputFormat.sampleRate / converter.inputFormat.sampleRate
        let size = AVAudioFrameCount(ceil(Double(samples.count) * ratio) + 128)
        guard
            let input = AVAudioPCMBuffer(
                pcmFormat: converter.inputFormat, frameCapacity: AVAudioFrameCount(samples.count)),
            let output = AVAudioPCMBuffer(pcmFormat: converter.outputFormat, frameCapacity: size),
            let data = input.floatChannelData?[0]
        else { return }
        input.frameLength = input.frameCapacity
        samples.withUnsafeBufferPointer { data.update(from: $0.baseAddress!, count: $0.count) }
        var sent = false
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, state in
            if sent { state.pointee = .noDataNow; return nil }
            sent = true
            state.pointee = .haveData
            return input
        }
        guard status != .error, let out = output.floatChannelData?[0] else { return }
        consume(UnsafeBufferPointer(start: out, count: Int(output.frameLength)), click: click)
    }

    private func consume(_ samples: UnsafeBufferPointer<Float>, click: Bool) {
        var start = 0
        while start < samples.count {
            nearClick = nearClick || click
            let end = min(start + pitch.hop - hop.count, samples.count)
            hop.append(contentsOf: samples[start..<end])
            if hop.count == pitch.hop {
                let newSound = pitch.accept(hop, nearClick: nearClick)
                result.withLock { $0 = newSound }
                hop.removeAll(keepingCapacity: true)
                nearClick = false
            }
            start = end
        }
    }
}

enum AudioFailure: LocalizedError {
    case input, output
    var errorDescription: String? {
        switch self {
        case .input: "麦克风暂时不可用，请检查音频设备和录音权限。"
        case .output: "当前没有可用的音频输出设备。"
        }
    }
}

@MainActor
final class AudioGraph {
    private var engine: AVAudioEngine?
    private var input: MicrophoneStream?
    var sound: Sound { input?.sound ?? Sound() }
    var isRunning: Bool { engine?.isRunning == true }

    func start(output: BeatOutput?, record: Bool) throws {
        stop(deactivate: false)
        guard output != nil || record else { deactivate(); return }
        let session = AVAudioSession.sharedInstance()
        if record {
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothA2DP])
        } else {
            try session.setCategory(.playback, mode: .default)
        }
        try? session.setPreferredSampleRate(48000)
        try? session.setPreferredIOBufferDuration(0.01)
        try session.setActive(true)

        let graph = AVAudioEngine()
        engine = graph
        if let output {
            guard graph.outputNode.outputFormat(forBus: 0).channelCount > 0,
                let mono = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 1)
            else {
                throw AudioFailure.output
            }
            let source = output.makeSource(format: mono)
            graph.attach(source)
            graph.connect(source, to: graph.mainMixerNode, format: mono)
        }
        if record {
            let mic = graph.inputNode
            let format = mic.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0, !format.isInterleaved,
                format.commonFormat == .pcmFormatFloat32
            else { throw AudioFailure.input }
            let stream = try MicrophoneStream(rate: format.sampleRate)
            input = stream
            mic.installTap(onBus: 0, bufferSize: 960, format: format) { buffer, _ in
                stream.submit(buffer, click: output?.nearClick ?? false)
            }
        }
        graph.prepare()
        try graph.start()
    }

    func stop(deactivate release: Bool = true) {
        engine?.stop()
        if input != nil { engine?.inputNode.removeTap(onBus: 0) }
        input = nil
        engine = nil
        if release { deactivate() }
    }

    private func deactivate() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
