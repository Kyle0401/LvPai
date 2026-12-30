import AVFoundation
import Testing
@testable import LvPaiCore

// Offline hardware adapters only. No microphone or loudspeaker is opened by the tests.
@Test func inputPacketSizesAndResampling() async throws {
    for rate in [16000.0, 44100, 48000, 96000] {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1))
        let stream = try MicrophoneStream(rate: rate, mode: .doubleStop)
        var offset = 0
        for time in [0.059, 0.047, 0.071, 0.062] {
            let n = Int(rate * time)
            let pcm = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(n)))
            pcm.frameLength = pcm.frameCapacity
            let samples = try #require(pcm.floatChannelData?[0])
            for i in 0..<n {
                let t = Double(offset + i) * 2 * Double.pi / rate
                samples[i] = Float(0.12 * (sin(442 * t) + sin(663 * t)))
            }
            stream.submit(pcm, click: false)
            offset += n
        }
        for _ in 0..<200 {
            if stream.sound.high > 0 { break }
            try await Task.sleep(for: .milliseconds(5))
        }
        let s = stream.sound
        #expect(abs(s.low - 442) < 0.2)
        #expect(abs(s.high - 663) < 0.2)
    }
}

@Test func outputKeepsTimeAcrossReconnection() throws {
    let beat = BeatOutput(Rhythm(bpm: 120))
    let mono = try #require(AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 1))
    var starts: [Int] = []
    var block = 0
    // A simulated route switch in the middle of a beat must not rewind to the downbeat.
    for length in [173, 227] {
        let graph = AVAudioEngine()
        let source = beat.makeSource(format: mono)
        graph.attach(source)
        graph.connect(source, to: graph.mainMixerNode, format: mono)
        try graph.enableManualRenderingMode(.offline, format: mono, maximumFrameCount: 480)
        try graph.start()
        defer { graph.stop() }
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: 480))
        for _ in 0..<length {
            let status = try graph.renderOffline(480, to: buffer)
            try #require(status == .success)
            let samples = try #require(buffer.floatChannelData?[0])
            if (0..<480).contains(where: { abs(samples[$0]) > 0.12 }) { starts.append(block) }
            block += 1
        }
    }
    #expect(starts == [0, 50, 100, 150, 200, 250, 300, 350])
    #expect(beat.tick?.position == BeatPosition(bar: 1, beat: 3))
}
