// OpenVision - GrokRealtimeService.swift
// Grok Realtime Voice Mode via WebSocket (wss://api.x.ai/v1/realtime)
// Supports continuous multi-turn conversation, barge-in, and explicit end phrases.

import Foundation
import AVFoundation

@MainActor
final class GrokRealtimeService: ObservableObject {

    static let shared = GrokRealtimeService()

    /// Called with the assistant's reply text (for transcript display).
    var onAgentMessage: ((String) -> Void)?
    /// Called with each piece of the assistant reply as it arrives.
    var onAgentTranscriptDelta: ((String) -> Void)?
    /// Called with the user's transcribed speech in multi-turn Realtime mode.
    var onUserTranscript: ((String) -> Void)?
    /// Called when processing starts/stops.
    var onProcessingChanged: ((Bool) -> Void)?
    /// Called when audio data is received from the model (for playback).
    var onAudioReceived: ((Data) -> Void)?
    /// Called when the user starts speaking (barge-in) so local playback stops immediately.
    var onBargeIn: (() -> Void)?
    /// Called when a new assistant response begins.
    var onResponseStarted: (() -> Void)?
    /// Called when the session is disconnected.
    var onDisconnected: (() -> Void)?

    @Published private(set) var isConnected = false
    @Published private(set) var connectionState: ConnectionState = .disconnected

    private var webSocketTask: URLSessionWebSocketTask?
    private var urlSession: URLSession?
    private let audioCapture = AudioCaptureService()
    private let audioPlayback = AudioPlaybackService()
    private var sessionId: String?
    private var isSessionActive = false
    private var isIgnoringCurrentResponse = false
    private var reconnectAttempt = 0
    private var sentAudioChunkCount = 0
    private let maxReconnectAttempts = 3
    private var idleTimer: Timer?
    private let idleTimeout: TimeInterval = 30 // configurable via settings
    private var endPhrases = ["thanks elon", "thank you elon", "stop", "goodbye elon", "bye elon"]
    private var wakeWord = "elon"

    private init() {}

    enum ConnectionState: Equatable {
        case disconnected
        case connecting
        case connected
        case reconnecting(attempt: Int)
        case failed(String)

        var isUsable: Bool { if case .connected = self { return true }; return false }
    }

    // MARK: - Public API

    /// Connect to Grok Realtime and start a voice session.
    func connect() async throws {
        guard !isConnected else { return }

        let settings = SettingsManager.shared.settings
        guard settings.isGrokConfigured else { throw GrokRealtimeError.notConfigured }

        connectionState = .connecting
        onProcessingChanged?(true)

        let apiKey: String
        switch settings.grokAuthMode {
        case .apiKey:
            apiKey = settings.grokAPIKey
        case .superGrok:
            let creds = try await OAuthTokenStore.shared.freshCredentials(for: GrokService.provider)
            apiKey = creds.accessToken
        }
        guard !apiKey.isEmpty else { throw GrokRealtimeError.notConfigured }

        // Build WebSocket URL with model parameter
        let model = settings.grokRealtimeModel.isEmpty ? "grok-voice-latest" : settings.grokRealtimeModel
        let urlString = "wss://api.x.ai/v1/realtime?model=\(model)"
        guard let url = URL(string: urlString) else { throw GrokRealtimeError.badURL }

        var request = URLRequest(url: url)
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 30

        let config = URLSessionConfiguration.default
        urlSession = URLSession(configuration: config, delegate: nil, delegateQueue: .main)
        webSocketTask = urlSession?.webSocketTask(with: request)
        webSocketTask?.resume()

        // Send session configuration
        try await configureSession()

        // Start receiving messages
        receiveLoop()

        isConnected = true
        connectionState = .connected
        isSessionActive = true
        reconnectAttempt = 0
        onProcessingChanged?(false)
        startIdleTimer()
    }

    /// Send an initial text user turn into the active Realtime session and trigger a spoken response.
    func sendTextTurn(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isSessionActive, !trimmed.isEmpty else { return }
        let itemEvent: [String: Any] = [
            "type": "conversation.item.create",
            "event_id": UUID().uuidString,
            "item": [
                "type": "message",
                "role": "user",
                "content": [
                    ["type": "input_text", "text": trimmed]
                ]
            ]
        ]
        let responseEvent: [String: Any] = [
            "type": "response.create",
            "event_id": UUID().uuidString
        ]
        try? await sendEvent(itemEvent)
        try? await sendEvent(responseEvent)
    }

    /// Disconnect and clean up.
    func disconnect() async {
        let wasActive = isSessionActive || isConnected
        isSessionActive = false
        stopIdleTimer()
        audioCapture.stopCapture()
        audioPlayback.teardown()
        webSocketTask?.cancel(with: .goingAway, reason: nil)
        webSocketTask = nil
        urlSession?.invalidateAndCancel()
        urlSession = nil
        isConnected = false
        connectionState = .disconnected
        sessionId = nil
        if wasActive {
            onDisconnected?()
        }
    }

    /// Interrupt the current generation (barge-in).
    func interrupt() async {
        // Send a cancel event to stop the model's response
        let cancelEvent: [String: Any] = [
            "type": "response.cancel",
            "event_id": UUID().uuidString
        ]
        try? await sendEvent(cancelEvent)

        // Also stop local audio playback
        audioPlayback.teardown()
        try? await startAudioCapture() // Restart capture for next turn
    }

    /// Update idle timeout from settings.
    func updateIdleTimeout(_ timeout: TimeInterval) {
        if isSessionActive {
            startIdleTimer()
        }
    }

    /// Update end phrases from settings.
    func updateEndPhrases(_ phrases: [String]) {
        endPhrases = phrases.map { $0.lowercased() }
    }

    /// Update wake word from settings.
    func updateWakeWord(_ word: String) {
        wakeWord = word.lowercased()
    }

    // MARK: - Session Configuration

    private func configureSession() async throws {
        let settings = SettingsManager.shared.settings

        // Build system prompt with location
        let assistantName = settings.wakeWord.isEmpty ? "OpenVision" : settings.wakeWord
        var systemPrompt = "You are \(assistantName), a helpful voice assistant on Meta Ray-Ban glasses. Answer conversationally and briefly (1-3 sentences). "
        if settings.locationEnabled, !settings.cachedLocation.isEmpty {
            systemPrompt += settings.cachedLocation + " "
        }
        systemPrompt += "The current time is \(ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: [.withInternetDateTime]))."
        systemPrompt += "\n\n" + Personalization.appendix(settings: settings)

        let voice = settings.grokRealtimeVoice.isEmpty ? "ara" : settings.grokRealtimeVoice
        let sessionConfig: [String: Any] = [
            "type": "session.update",
            "event_id": UUID().uuidString,
            "session": [
                "modalities": ["text", "audio"],
                "instructions": systemPrompt,
                "voice": voice,
                "input_audio_format": "pcm16",
                "output_audio_format": "pcm16",
                "input_audio_transcription": [
                    "model": "grok-voice-latest"
                ],
                "turn_detection": [
                    "type": "server_vad",
                    "threshold": 0.3,
                    "prefix_padding_ms": 300,
                    "silence_duration_ms": 600
                ],
                "tools": [
                    ["type": "web_search"],
                    ["type": "x_search"]
                ]
            ]
        ]
        try await sendEvent(sessionConfig)
    }

    // MARK: - WebSocket Communication

    private func sendEvent(_ event: [String: Any]) async throws {
        guard let webSocketTask, webSocketTask.state == .running else { throw GrokRealtimeError.notConnected }
        let data = try JSONSerialization.data(withJSONObject: event)
        let message = URLSessionWebSocketTask.Message.string(String(data: data, encoding: .utf8)!)
        try await webSocketTask.send(message)
    }

    private func receiveLoop() {
        guard let webSocketTask else { return }
        webSocketTask.receive { [weak self] result in
            Task { @MainActor in
                guard let self, self.isSessionActive else { return }
                switch result {
                case .success(let message):
                    await self.handleMessage(message)
                    self.receiveLoop() // Continue receiving
                case .failure(let error):
                    NSLog("[GrokRealtime] Receive error: %@", "\(error)")
                    await self.handleDisconnect(error: error)
                }
            }
        }
    }

    private func handleMessage(_ message: URLSessionWebSocketTask.Message) async {
        switch message {
        case .string(let text):
            await handleTextMessage(text)
        case .data(let data):
            handleBinaryMessage(data)
        @unknown default:
            break
        }
    }

    private func handleTextMessage(_ text: String) async {
        guard let data = text.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = json["type"] as? String else { return }

        switch type {
        case "session.created":
            if let session = json["session"] as? [String: Any],
               let id = session["id"] as? String {
                sessionId = id
                NSLog("[GrokRealtime] Session created: %@", id)
            }
        case "session.updated":
            NSLog("[GrokRealtime] Session updated")
        case "conversation.item.created":
            if let item = json["item"] as? [String: Any],
               let role = item["role"] as? String,
               role == "assistant",
               let content = item["content"] as? [[String: Any]] {
                for c in content {
                    if let t = c["type"] as? String, t == "text",
                       let text = c["text"] as? String {
                        onAgentMessage?(text)
                        checkForEndPhrase(text)
                    }
                }
            }
        case "response.created":
            isIgnoringCurrentResponse = false
            onResponseStarted?()
        case "input_audio_buffer.speech_started":
            NSLog("[GrokRealtime] Speech started (barge-in)")
            stopIdleTimer()
            isIgnoringCurrentResponse = true
            onBargeIn?()
            Task {
                let cancelEvent: [String: Any] = [
                    "type": "response.cancel",
                    "event_id": UUID().uuidString
                ]
                try? await self.sendEvent(cancelEvent)
            }
        case "input_audio_buffer.speech_stopped":
            NSLog("[GrokRealtime] Speech stopped")
        case "response.output_audio.delta", "response.audio.delta":
            guard !isIgnoringCurrentResponse else { return }
            stopIdleTimer()
            if let base64 = json["delta"] as? String,
               let audioData = Data(base64Encoded: base64),
               !audioData.isEmpty {
                onAudioReceived?(audioData)
            }
        case "response.output_audio_transcript.delta", "response.audio_transcript.delta":
            if let delta = json["delta"] as? String, !delta.isEmpty {
                onAgentTranscriptDelta?(delta)
            }
        case "response.output_audio_transcript.done", "response.audio_transcript.done":
            if let transcript = json["transcript"] as? String, !transcript.isEmpty {
                NSLog("[GrokRealtime] Assistant: %@", transcript)
                onAgentMessage?(transcript)
            }
        case "conversation.item.input_audio_transcription.completed":
            if let transcript = json["transcript"] as? String, !transcript.isEmpty {
                NSLog("[GrokRealtime] User: %@", transcript)
                onUserTranscript?(transcript)
                checkForEndPhrase(transcript)
            }
        case "response.done", "response.output_audio.done":
            // Response complete — arm idle timer for next turn
            startIdleTimer()
        case "ping", "conversation.created", "input_audio_buffer.committed",
             "response.output_item.added", "response.output_item.done",
             "response.content_part.added", "response.content_part.done",
             "conversation.item.added", "conversation.item.input_audio_transcription.updated":
            break
        case "error":
            if let error = json["error"] as? [String: Any],
               let message = error["message"] as? String {
                NSLog("[GrokRealtime] Server error: %@", message)
            }
        default:
            NSLog("[GrokRealtime] Unhandled event: %@", type)
        }
    }

    private func handleBinaryMessage(_ data: Data) {
        // Audio data from the model - send to playback
        onAudioReceived?(data)
    }

    private func checkForEndPhrase(_ text: String) {
        let lower = text.lowercased()
        for phrase in endPhrases {
            if lower.contains(phrase) {
                NSLog("[GrokRealtime] End phrase detected: %@", phrase)
                Task { await self.disconnect() }
                break
            }
        }
    }

    // MARK: - Audio Capture

    private func startAudioCapture() async throws {
        audioCapture.targetSampleRate = 24000 // Grok expects 24kHz PCM16
        audioCapture.onAudioCaptured = { [weak self] data in
            Task { @MainActor in
                await self?.sendAudio(data)
            }
        }
        try audioCapture.startCapture()
    }

    func sendAudio(_ data: Data) async {
        guard isSessionActive, let webSocketTask, webSocketTask.state == .running, !data.isEmpty else { return }

        // xAI Realtime API expects base64 PCM16 audio inside input_audio_buffer.append JSON events.
        let event: [String: Any] = [
            "type": "input_audio_buffer.append",
            "audio": data.base64EncodedString()
        ]
        do {
            try await sendEvent(event)
            sentAudioChunkCount += 1
            if sentAudioChunkCount == 1 || sentAudioChunkCount % 50 == 0 {
                NSLog("[GrokRealtime] Sent audio chunk #%d (%d bytes)", sentAudioChunkCount, data.count)
            }
        } catch {
            NSLog("[GrokRealtime] Send audio error: %@", "\(error)")
        }
    }

    // MARK: - Idle Timer

    private func startIdleTimer() {
        stopIdleTimer()
        let settings = SettingsManager.shared.settings
        let timeout = settings.grokRealtimeIdleTimeout > 0 ? settings.grokRealtimeIdleTimeout : 30
        idleTimer = Timer.scheduledTimer(withTimeInterval: timeout, repeats: false) { [weak self] _ in
            Task { @MainActor in
                NSLog("[GrokRealtime] Idle timeout - disconnecting")
                await self?.disconnect()
            }
        }
    }

    private func stopIdleTimer() {
        idleTimer?.invalidate()
        idleTimer = nil
    }

    // MARK: - Reconnection

    private func handleDisconnect(error: Error?) async {
        guard isSessionActive else { return }
        isConnected = false

        if reconnectAttempt < maxReconnectAttempts {
            reconnectAttempt += 1
            connectionState = .reconnecting(attempt: reconnectAttempt)
            NSLog("[GrokRealtime] Reconnecting (attempt %d)...", reconnectAttempt)
            try? await Task.sleep(nanoseconds: UInt64(pow(2.0, Double(reconnectAttempt)) * 1_000_000_000))
            try? await connect()
        } else {
            connectionState = .failed(error?.localizedDescription ?? "Max reconnect attempts reached")
            onDisconnected?()
            onProcessingChanged?(false)
        }
    }
}

// MARK: - Errors

enum GrokRealtimeError: LocalizedError {
    case notConfigured
    case notConnected
    case badURL

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "Grok Realtime not configured. Add an xAI API key or sign in to SuperGrok."
        case .notConnected: return "Not connected to Grok Realtime."
        case .badURL: return "Invalid WebSocket URL."
        }
    }
}