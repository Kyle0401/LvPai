import AVFoundation
import AudioToolbox
import CoreAudio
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

/// Taps may contain any number of frames. Read the first microphone channel,
/// convert unusual hardware rates on the analysis queue and retain partial hops.
final class MicrophoneStream: @unchecked Sendable {
    private struct Analysis {
        var mode: PitchMode
        var revision = 0
        var sound = Sound()
    }

    private let queue = DispatchQueue(label: "cn.lvpai.analysis", qos: .userInitiated)
    private let capacity = DispatchSemaphore(value: 4)
    private let analysis: OSAllocatedUnfairLock<Analysis>
    private let sampleRate: Int
    // Only the serial analysis queue touches the active detector and partial buffers.
    private var activeRevision = 0
    private var pitch: PitchEngine
    private let converter: AVAudioConverter?
    private var hop: [Float] = []
    private var nearClick = false
    var sound: Sound { analysis.withLock { $0.sound } }

    init(rate: Double, mode: PitchMode = .single) throws {
        let native = rate == 44100 || rate == 48000
        sampleRate = native ? Int(rate) : 48000
        analysis = OSAllocatedUnfairLock(initialState: Analysis(mode: mode))
        pitch = PitchEngine(sampleRate: sampleRate, mode: mode)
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

    // Invalidate the old reading immediately without interrupting the input tap or metronome.
    func setMode(_ mode: PitchMode) {
        analysis.withLock {
            guard $0.mode != mode else { return }
            $0 = Analysis(mode: mode, revision: $0.revision + 1)
        }
    }

    func submit(_ buffer: AVAudioPCMBuffer, click: Bool) {
        guard let channel = buffer.floatChannelData?[0], buffer.frameLength > 0,
            let revision = analysis.withLockIfAvailable({ $0.revision }),
            capacity.wait(timeout: .now()) == .success
        else { return }
        let samples = Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
        queue.async { [self] in
            defer { capacity.signal() }
            let current = analysis.withLock { ($0.mode, $0.revision) }
            guard revision == current.1 else { return }
            if revision != activeRevision {
                activeRevision = revision
                pitch = PitchEngine(sampleRate: sampleRate, mode: current.0)
                converter?.reset()
                hop.removeAll(keepingCapacity: true)
                nearClick = false
            }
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
        // The converter may request more input more than once. Transfer ownership
        // exactly once without a captured mutable variable in the sendable callback.
        let packet = OSAllocatedUnfairLock(uncheckedState: Optional(input))
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, state in
            let buffer = packet.withLockUnchecked { pending -> AVAudioPCMBuffer? in
                defer { pending = nil }
                return pending
            }
            state.pointee = buffer == nil ? .noDataNow : .haveData
            return buffer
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
                analysis.withLock {
                    if $0.revision == activeRevision { $0.sound = newSound }
                }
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
