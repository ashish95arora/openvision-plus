// OpenVision - AudioSessionManager.swift
// Manages AVAudioSession configuration for different modes

import AVFoundation

/// Manages audio session configuration
@MainActor
final class AudioSessionManager {
    // MARK: - Singleton

    static let shared = AudioSessionManager()

    // MARK: - Properties

    private let audioSession = AVAudioSession.sharedInstance()

    /// Current audio mode
    private(set) var currentMode: AudioMode = .inactive

    /// True while Jarvis is the Now Playing app and should receive AirPods stem presses.
    private var stemClaimed = false
    private var configuredCategory: AVAudioSession.Category?
    private var configuredMode: AVAudioSession.Mode = .default
    private var configuredOptions: AVAudioSession.CategoryOptions = []

    // MARK: - Audio Modes

    enum AudioMode {
        /// No audio session active
        case inactive

        /// Voice chat mode (aggressive echo cancellation for iPhone mic)
        case voiceChat

        /// Video chat mode (mild echo cancellation for glasses mic)
        case videoChat

        /// Measurement mode (for wake word detection)
        case measurement
    }

    // MARK: - Initialization

    private init() {}

    // MARK: - Configuration

    /// Configure audio session for specified mode
    func configure(for mode: AudioMode) throws {
        guard mode != currentMode else { return }

        switch mode {
        case .inactive:
            try deactivate()

        case .voiceChat:
            try configureVoiceChat()

        case .videoChat:
            try configureVideoChat()

        case .measurement:
            try configureMeasurement()
        }

        currentMode = mode
        print("[AudioSession] Configured for \(mode)")
    }

    /// Deactivate audio session
    func deactivate() throws {
        try audioSession.setActive(false, options: .notifyOthersOnDeactivation)
        currentMode = .inactive
        configuredCategory = nil
    }

    /// Claim or release the non-mixable session AirPods stem presses require.
    /// A mixable session is not Now Playing eligible, so the press never reaches the app.
    func setStemClaimed(_ claimed: Bool) {
        stemClaimed = claimed
        reapplyMixPolicy()
    }

    private func otherAudioPlaying() -> Bool {
        audioSession.isOtherAudioPlaying || audioSession.secondaryAudioShouldBeSilencedHint
    }

    private func resolvedOptions(_ options: AVAudioSession.CategoryOptions) -> AVAudioSession.CategoryOptions {
        guard options.contains(.mixWithOthers) else { return options }
        let mix = AirPodsControlPolicy.shouldMixWithOtherAudio(
            claimingStem: stemClaimed,
            otherAppPlaying: otherAudioPlaying(),
            cameraStreaming: GlassesManager.shared.isStreaming
        )
        var resolved = options
        if !mix {
            resolved.remove(.mixWithOthers)
        }
        return resolved
    }

    private func applyCategory(
        _ category: AVAudioSession.Category,
        mode: AVAudioSession.Mode,
        options: AVAudioSession.CategoryOptions,
        activateOptions: AVAudioSession.SetActiveOptions? = nil
    ) throws {
        configuredCategory = category
        configuredMode = mode
        configuredOptions = options
        try audioSession.setCategory(category, mode: mode, options: resolvedOptions(options))
        if let activateOptions {
            try audioSession.setActive(true, options: activateOptions)
        } else {
            try audioSession.setActive(true)
        }
    }

    private func reapplyMixPolicy() {
        guard let category = configuredCategory, currentMode != .inactive else { return }
        let desired = resolvedOptions(configuredOptions)
        guard audioSession.categoryOptions != desired else { return }
        do {
            try audioSession.setCategory(category, mode: configuredMode, options: desired)
            try audioSession.setActive(true)
            print("[AudioSession] Stem claim=\(stemClaimed) mix=\(desired.contains(.mixWithOthers))")
        } catch {
            print("[AudioSession] Could not update stem mix policy: \(error)")
        }
    }

    // MARK: - Mode Configurations

    /// Configure for voice chat (iPhone mic, aggressive AEC)
    private func configureVoiceChat() throws {
        try applyCategory(
            .playAndRecord,
            mode: .voiceChat,
            options: [
                .defaultToSpeaker,
                .allowBluetoothHFP,
                .allowBluetoothA2DP,
                .mixWithOthers,
                .duckOthers
            ]
        )
    }

    /// Configure for video chat (glasses mic, mild AEC)
    private func configureVideoChat() throws {
        try applyCategory(
            .playAndRecord,
            mode: .videoChat,
            options: [
                .defaultToSpeaker,
                .allowBluetoothHFP,
                .allowBluetoothA2DP,
                .mixWithOthers
            ]
        )
    }

    /// Configure for measurement (wake word detection)
    private func configureMeasurement() throws {
        try audioSession.setCategory(
            .playAndRecord,
            mode: .measurement,
            options: [
                .defaultToSpeaker,
                .allowBluetoothHFP,
                .duckOthers
            ]
        )
        try audioSession.setActive(true)
    }

    // MARK: - Bluetooth HFP Routing

    /// Configure the audio session for the glasses' Bluetooth HFP mic + speaker.
    /// Returns `true` only if an HFP input was actually found and selected (i.e. the glasses are
    /// connected as an audio device); `false` means no glasses audio is present and the caller
    /// should fall back to the phone. NOTE: we must set the category with `.allowBluetoothHFP` and
    /// activate the session *first* — only then does iOS expose the HFP input in `availableInputs`
    /// (this is what previously made the glasses mic undetectable: the phone route disallows HFP).
    @discardableResult
    func configureForGlasses() throws -> Bool {
        // Match OpenGlasses: `.default` mode + `.mixWithOthers` so the recognizer's session COEXISTS
        // with the glasses camera's Bluetooth stream instead of taking exclusive HFP control. With
        // `.voiceChat` + `.duckOthers` the camera stream killed the HFP mic (and iOS wouldn't revive
        // it); `.mixWithOthers` keeps the glasses mic alive through photo capture.
        try applyCategory(
            .playAndRecord,
            mode: .default,
            options: [.mixWithOthers, .allowBluetoothHFP, .allowBluetoothA2DP, .defaultToSpeaker],
            activateOptions: .notifyOthersOnDeactivation
        )

        // Now that HFP is allowed + the session is active, the glasses mic should be listed.
        guard let hfpInput = findBluetoothHFPInput() else {
            print("[AudioSession] No Bluetooth HFP input — glasses not connected as an audio device. Inputs: \(availableInputsDescription)")
            return false
        }
        try audioSession.setPreferredInput(hfpInput)
        currentMode = .voiceChat
        print("[AudioSession] ✓ Configured for glasses (Bluetooth HFP): \(hfpInput.portName) — route: \(currentRouteDescription)")
        return true
    }

    /// Names + types of every input iOS currently reports — for diagnosing mic routing.
    var availableInputsDescription: String {
        (audioSession.availableInputs ?? []).map { "\($0.portName)[\($0.portType.rawValue)]" }.joined(separator: ", ")
    }

    /// Configure audio for phone-only use (no glasses): record from the built-in mic and play
    /// spoken responses out of the LOUD speaker. Without `.defaultToSpeaker`, `.playAndRecord`
    /// routes output to the quiet earpiece — which is why phone-only audio was inaudible.
    /// `.allowBluetoothA2DP` still lets AirPods / other Bluetooth audio work when present.
    func configureForPhone() throws {
        try configureForPhoneOrAirPods()
    }

    /// Conversation route that keeps the built-in iPhone mic and loud speaker.
    func configureForPhoneOnly() throws {
        try applyCategory(
            .playAndRecord,
            mode: .default,
            options: [.defaultToSpeaker, .allowBluetoothA2DP, .mixWithOthers]
        )
        if let builtIn = audioSession.availableInputs?.first(where: { $0.portType == .builtInMic }) {
            try audioSession.setPreferredInput(builtIn)
        }
        if audioSession.currentRoute.outputs.contains(where: { $0.portType == .builtInReceiver }) {
            try? audioSession.overrideOutputAudioPort(.speaker)
        }
        currentMode = .voiceChat
        print("[AudioSession] Configured for phone only — route: \(currentRouteDescription)")
    }

    /// Idle listening route: iPhone mic, or AirPods when they are connected. Never selects the
    /// glasses Bluetooth mic, even if the glasses are the current Bluetooth audio device.
    func configureForPhoneOrAirPods() throws {
        try applyCategory(
            .playAndRecord,
            mode: .default,
            options: [.defaultToSpeaker, .allowBluetoothA2DP, .allowBluetoothHFP, .mixWithOthers]
        )

        if let headset = preferredHeadsetInput() {
            try audioSession.setPreferredInput(headset)
            print("[AudioSession] Configured for headset mic: \(headset.portName) — route: \(currentRouteDescription)")
        } else if let builtIn = audioSession.availableInputs?.first(where: { $0.portType == .builtInMic }) {
            try audioSession.setPreferredInput(builtIn)
            print("[AudioSession] Configured for phone mic — route: \(currentRouteDescription)")
        } else {
            print("[AudioSession] Configured for phone (no preferred input) — route: \(currentRouteDescription)")
        }

        if audioSession.currentRoute.outputs.contains(where: { $0.portType == .builtInReceiver }) {
            try? audioSession.overrideOutputAudioPort(.speaker)
        }
        currentMode = .voiceChat
    }

    /// True when AirPods, or another non-glasses headset, are available to this session.
    var hasHeadsetInput: Bool {
        preferredHeadsetInput() != nil || isUsingHeadsetInput
    }

    /// AirPods and other headsets, excluding Meta glasses HFP ports.
    private func preferredHeadsetInput() -> AVAudioSessionPortDescription? {
        (audioSession.availableInputs ?? []).first { input in
            input.portType == .bluetoothHFP && !Self.isGlassesPortName(input.portName)
        }
    }

    static func isGlassesPortName(_ name: String) -> Bool {
        let lowered = name.lowercased()
        return ["ray-ban", "rayban", "meta", "oakley", "glasses"].contains { lowered.contains($0) }
    }

    /// Find Bluetooth HFP input port
    private func findBluetoothHFPInput() -> AVAudioSessionPortDescription? {
        for input in audioSession.availableInputs ?? [] {
            if input.portType == .bluetoothHFP {
                return input
            }
        }
        return nil
    }

    /// Route that is currently carrying the microphone.
    var currentConversationRoute: ConversationRoute {
        if isUsingGlassesInput { return .glasses }
        if isUsingHeadsetInput { return .airPods }
        return .phone
    }

    /// True when the current input is AirPods or another non-glasses headset.
    var isUsingHeadsetInput: Bool {
        audioSession.currentRoute.inputs.contains { input in
            input.portType == .bluetoothHFP && !Self.isGlassesPortName(input.portName)
        }
    }

    /// True when the current input is a Meta glasses HFP port.
    var isUsingGlassesInput: Bool {
        audioSession.currentRoute.inputs.contains { input in
            input.portType == .bluetoothHFP && Self.isGlassesPortName(input.portName)
        }
    }

    /// Check if Bluetooth HFP is currently active
    var isBluetoothHFPActive: Bool {
        let inputs = audioSession.currentRoute.inputs
        let outputs = audioSession.currentRoute.outputs

        let hasHFPInput = inputs.contains { $0.portType == .bluetoothHFP }
        let hasHFPOutput = outputs.contains { $0.portType == .bluetoothHFP }

        return hasHFPInput || hasHFPOutput
    }

    /// Get current audio route description
    var currentRouteDescription: String {
        let inputs = audioSession.currentRoute.inputs.map { $0.portName }.joined(separator: ", ")
        let outputs = audioSession.currentRoute.outputs.map { $0.portName }.joined(separator: ", ")
        return "Input: \(inputs.isEmpty ? "none" : inputs), Output: \(outputs.isEmpty ? "none" : outputs)"
    }

    // MARK: - Utilities

    /// Get current input sample rate
    var inputSampleRate: Double {
        audioSession.sampleRate
    }

    /// Get current output sample rate
    var outputSampleRate: Double {
        audioSession.sampleRate
    }

    /// Check if Bluetooth audio is available
    var isBluetoothAvailable: Bool {
        audioSession.availableInputs?.contains { port in
            port.portType == .bluetoothHFP || port.portType == .bluetoothA2DP
        } ?? false
    }

    /// Check if using built-in mic
    var isUsingBuiltInMic: Bool {
        audioSession.currentRoute.inputs.contains { port in
            port.portType == .builtInMic
        }
    }
}
