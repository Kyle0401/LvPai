import AVFoundation

/// Serialize engine changes off the UI thread, including on iOS 17 where the
/// audio session only provides synchronous activation and deactivation.
actor AudioGraph {
    private var engine: AVAudioEngine?
    private var input: MicrophoneStream?
    var isRunning: Bool { engine?.isRunning == true }

    func start(output: BeatOutput?, record: Bool, mode: PitchMode) throws -> MicrophoneStream? {
        // Cancelled requests may reach the actor after a newer request.
        try Task.checkCancellation()
        stop(deactivate: false)
        guard output != nil || record else { deactivate(); return nil }
        do {
            try configure(output: output, record: record, mode: mode)
            return input
        } catch {
            stop(deactivate: true)
            throw error
        }
    }

    private func configure(output: BeatOutput?, record: Bool, mode: PitchMode) throws {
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
            let stream = try MicrophoneStream(rate: format.sampleRate, mode: mode)
            input = stream
            mic.installTap(onBus: 0, bufferSize: 960, format: format) { buffer, _ in
                stream.submit(buffer, click: output?.nearClick ?? false)
            }
        }
        graph.prepare()
        try graph.start()
    }

    private func stop(deactivate release: Bool) {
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
