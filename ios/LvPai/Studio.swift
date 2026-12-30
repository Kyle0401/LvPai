import AVFoundation
import Combine
import MediaPlayer
import UIKit

enum Playback { case stopped, playing, paused }

struct Readings: Equatable {
    var low: Pitch?
    var high: Pitch?
    var level = 0.0
    var intervals: [IntervalReading] = []
}

private struct Preferences: Codable {
    var tuning = Tuning()
    var rhythm = Rhythm()
    var dial = false

    static func load() -> Preferences {
        guard let data = UserDefaults.standard.data(forKey: "practice.v1"),
            let saved = try? JSONDecoder().decode(Preferences.self, from: data),
            saved.rhythm.isValid, Tuning.keys.contains(saved.tuning.key)
        else { return Preferences() }
        return saved
    }
}

@MainActor
final class Studio: ObservableObject {
    @Published var tuning: Tuning {
        didSet {
            scale = Scale(tuning)
            readings = Readings()
            if simulated { refresh() }
            save()
        }
    }
    @Published var rhythm: Rhythm {
        didSet {
            guard rhythm != oldValue else { return }
            output?.update(rhythm)
            save()
            updateNowPlaying()
        }
    }
    @Published var dial: Bool { didSet { save() } }
    // Start each launch in single mode, independent of the saved double-stop display.
    @Published var pitchMode: PitchMode = .single {
        didSet {
            guard pitchMode != oldValue else { return }
            readings = Readings()
            input?.setMode(pitchMode)
            #if DEBUG
                if simulated {
                    testSignal = Self.signalCheck(mode: pitchMode)
                    refresh()
                }
            #endif
        }
    }
    @Published private(set) var playback = Playback.stopped
    @Published private(set) var tick: Tick?
    @Published private(set) var microphone = false
    @Published private(set) var requesting = false
    @Published private(set) var readings = Readings()
    @Published var alertText: String?
    private(set) var showSettings = false
    private var scale: Scale
    private var output: BeatOutput?
    private let audio = AudioGraph()
    private var audioTask: Task<Void, Never>?
    private var input: MicrophoneStream?
    private var poll: Timer?
    private var subscriptions = Set<AnyCancellable>()
    private var commands: [(MPRemoteCommand, Any)] = []
    private var tapper = Tapper()
    private var foreground = true
    private var permissionGeneration = 0
    private var routeTask: Task<Void, Never>?
    private var lastDescription = ""
    private var testSignal: Sound?

    init() {
        #if DEBUG
            let prefs = ProcessInfo.processInfo.arguments.contains("-ui-test") ? Preferences() : Preferences.load()
        #else
            let prefs = Preferences.load()
        #endif
        tuning = prefs.tuning
        rhythm = prefs.rhythm
        dial = prefs.dial
        scale = Scale(prefs.tuning)
        observeAudio()
        #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-signal-check") {
                // The synthetic fixture is a double stop so the debug UI test
                // can exercise both display styles. Normal launches remain single-note.
                pitchMode = .doubleStop
                testSignal = Self.signalCheck(mode: pitchMode)
                tuning = Tuning(temperament: .just)
                scale = Scale(tuning)
                dial = ProcessInfo.processInfo.arguments.contains("-interval")
                microphone = true
                refresh()
            }
        #endif
    }

    var tempo: Int { rhythm.tempo(at: tick?.position.bar ?? 0) }
    var playing: Bool { playback == .playing }
    var simulated: Bool { testSignal != nil }

    private func save() {
        #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-ui-test") { return }
        #endif
        guard !simulated else { return }
        let prefs = Preferences(tuning: tuning, rhythm: rhythm, dial: dial)
        if let data = try? JSONEncoder().encode(prefs) { UserDefaults.standard.set(data, forKey: "practice.v1") }
    }

    func setTempo(_ bpm: Int) { rhythm.bpm = min(400, max(20, bpm)) }

    func tap() {
        if let bpm = tapper.tap(CACurrentMediaTime()) { setTempo(bpm) }
    }

    func toggleMicrophone() {
        if simulated {
            microphone.toggle()
            refresh()
            return
        }
        if microphone {
            microphone = false
            restartAudio()
            return
        }
        guard !requesting, foreground else { return }
        requesting = true
        permissionGeneration += 1
        let generation = permissionGeneration
        AVAudioApplication.requestRecordPermission { [weak self] granted in
            Task { @MainActor in
                guard let self, generation == self.permissionGeneration else { return }
                self.requesting = false
                guard self.foreground else { return }
                if granted {
                    self.microphone = true
                    self.restartAudio()
                } else {
                    self.showSettings = true
                    self.alertText = "调音需要麦克风权限。请在系统设置中允许「律拍」使用麦克风。节拍器可以单独使用。"
                }
            }
        }
    }

    func play() {
        guard !playing else { return }
        if output == nil { output = BeatOutput(rhythm) }
        playback = .playing
        restartAudio()
    }

    func pause() {
        guard playing else { return }
        playback = .paused
        tick = output?.tick
        restartAudio()
    }

    func stop() {
        guard playback != .stopped else { return }
        playback = .stopped
        output = nil
        tick = nil
        restartAudio()
    }

    func sceneChanged(background: Bool) {
        foreground = !background
        if background {
            permissionGeneration += 1
            requesting = false
            if microphone {
                microphone = false
                restartAudio()
            }
        } else if playing && audioTask == nil {
            Task { [weak self, audio] in
                guard !(await audio.isRunning), let self, self.foreground, self.playing,
                    self.audioTask == nil else { return }
                self.restartAudio()
            }
        }
        updateDisplay()
    }

    /// Reuse the renderer and its fractional clock when the session changes category.
    /// A failed input start must not take a running metronome down with it.
    private func restartAudio() {
        routeTask?.cancel()
        audioTask?.cancel()
        input = nil
        let source = playing ? output : nil
        let record = microphone && !simulated
        let mode = pitchMode
        audioTask = Task { [weak self, audio] in
            do {
                let stream = try await audio.start(output: source, record: record, mode: mode)
                guard !Task.isCancelled, let self else { return }
                // A choice made while the audio session was starting takes priority.
                stream?.setMode(self.pitchMode)
                self.input = stream
                self.audioTask = nil
            } catch {
                guard !Task.isCancelled, let self else { return }
                self.audioTask = nil
                self.showSettings = false
                self.alertText = (record ? "无法启动调音。" : "无法播放节拍。") + error.localizedDescription
                if record { self.microphone = false }
                if record && self.playing {
                    self.restartAudio()
                } else {
                    if self.playing { self.playback = .paused }
                    self.updateDisplay()
                    self.updateNowPlaying()
                }
            }
        }
        updateDisplay()
        updateNowPlaying()
    }

    private func updateDisplay() {
        UIApplication.shared.isIdleTimerDisabled = foreground && (playing || microphone)
        poll?.invalidate()
        poll = nil
        refresh()
        guard playing || microphone else { return }
        // Playback never depends on this timer, including during scrolling and lock screen.
        let timer = Timer(timeInterval: foreground ? 0.02 : 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        RunLoop.main.add(timer, forMode: .common)
        poll = timer
    }

    private func refresh() {
        if playing, let event = output?.tick, event != tick {
            tick = event
            updateNowPlaying()
        }
        let sound = microphone ? (testSignal ?? input?.sound ?? Sound()) : Sound()
        let next = Readings(
            low: scale.pitch(sound.low, previous: readings.low?.midi),
            high: scale.pitch(sound.high, previous: readings.high?.midi),
            level: sound.level,
            intervals: Scale.intervals(sound.low, sound.high))
        if next != readings { readings = next }
    }

    private func interrupt() {
        guard playing || microphone || requesting else { return }
        permissionGeneration += 1
        requesting = false
        microphone = false
        if playing { playback = .paused; tick = output?.tick }
        restartAudio()
    }

    private func observeAudio() {
        let center = NotificationCenter.default
        center.publisher(for: AVAudioSession.interruptionNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                if let value = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                    AVAudioSession.InterruptionType(rawValue: value) == .began
                {
                    self?.interrupt()
                }
            }.store(in: &subscriptions)
        center.publisher(for: AVAudioSession.mediaServicesWereResetNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.interrupt() }.store(in: &subscriptions)
        center.publisher(for: AVAudioSession.routeChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                guard let self, self.playing || self.microphone,
                    let value = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
                else { return }
                switch AVAudioSession.RouteChangeReason(rawValue: value) {
                case .oldDeviceUnavailable, .noSuitableRouteForCategory:
                    self.interrupt()
                case .newDeviceAvailable, .routeConfigurationChange, .override:
                    self.routeTask?.cancel()
                    self.routeTask = Task { @MainActor [weak self] in
                        try? await Task.sleep(nanoseconds: 180_000_000)
                        guard let self, !Task.isCancelled, self.playing || self.microphone else { return }
                        self.restartAudio()
                    }
                default: break
                }
            }.store(in: &subscriptions)
    }

    private func installCommands() {
        guard commands.isEmpty else { return }
        let center = MPRemoteCommandCenter.shared()
        func register(_ command: MPRemoteCommand, _ action: @escaping @MainActor (Studio) -> Void) {
            let target = command.addTarget { [weak self] _ in
                Task { @MainActor in
                    if let self, self.playback != .stopped { action(self) }
                }
                return .success
            }
            command.isEnabled = true
            commands.append((command, target))
        }
        register(center.playCommand) { $0.play() }
        register(center.pauseCommand) { $0.pause() }
        register(center.togglePlayPauseCommand) { $0.playing ? $0.pause() : $0.play() }
        register(center.stopCommand) { $0.stop() }
    }

    private func updateNowPlaying() {
        let center = MPNowPlayingInfoCenter.default()
        guard playback != .stopped else {
            if !commands.isEmpty {
                for (command, target) in commands { command.removeTarget(target) }
                commands.removeAll()
                center.nowPlayingInfo = nil
                lastDescription = ""
            }
            return
        }
        installCommands()
        let title = "\(tempo) BPM · \(rhythm.meter) · \(rhythm.timbre.rawValue)"
        let state = playing ? "律拍 · 节拍器" : "律拍 · 已暂停"
        guard lastDescription != title + state else { return }
        lastDescription = title + state
        center.nowPlayingInfo = [
            MPMediaItemPropertyTitle: title, MPMediaItemPropertyArtist: state,
            MPNowPlayingInfoPropertyIsLiveStream: true,
            MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0,
        ]
    }

    #if DEBUG
        private static func signalCheck(mode: PitchMode) -> Sound {
            let pitch = PitchEngine(sampleRate: 48000, mode: mode)
            let a = 442 * exp2(-3.0 / 1200), b = 552.5 * exp2(5.0 / 1200)
            var result = Sound()
            for n in 0..<14 {
                let pcm = (0..<pitch.hop).map { i -> Float in
                    let t = 2 * Double.pi * Double(n * pitch.hop + i) / 48000
                    let pair = sin(t * a) + sin(t * b) + 0.35 * sin(t * a * 2) + 0.37 * sin(t * b * 2)
                    return Float(7000 * pair / 32768)
                }
                result = pitch.accept(pcm)
            }
            return result
        }
    #endif
}
