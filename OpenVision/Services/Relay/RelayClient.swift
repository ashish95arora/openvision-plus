// OpenVision - RelayClient.swift
// Inbound answer relay: SSE client for receiving async replies from bots via Vercel /relay service.

import Foundation

@MainActor
final class RelayClient: ObservableObject {

    static let shared = RelayClient()

    @Published private(set) var isConnected = false
    @Published private(set) var connectionState: ConnectionState = .disconnected
    @Published private(set) var lastMessage: RelayMessage?
    @Published private(set) var lastError: String?

    /// Final bot reply, for the chat. Links are kept so the screen can show them.
    var onFinalReply: ((String) -> Void)?

    // Speech queue for incoming messages
    private var speechQueue: [RelayMessage] = []
    private var isProcessingQueue = false
    private var currentPlaybackTask: Task<Void, Never>?

    // SSE connection
    private var sseTask: Task<Void, Never>?
    private var lastEventId: String?
    private var reconnectAttempt = 0
    private let maxReconnectAttempts = 10
    private var isListeningModeActive = false
    private var listeningModeEndTime: Date?

    private init() {}

    enum ConnectionState: Equatable {
        case disconnected
        case connecting
        case connected
        case reconnecting(attempt: Int)
        case failed(String)

        var isUsable: Bool { if case .connected = self { return true }; return false }
    }

    struct RelayMessage: Identifiable, Equatable {
        let id = UUID()
        let channel: String
        let text: String
        let kind: String // "progress" or "final"
        let bot: String?
        let timestamp: Date
        let eventId: String?

        var displayText: String {
            let botName: String
            if let bot, !bot.isEmpty, bot.caseInsensitiveCompare("Elon") != .orderedSame {
                botName = bot
            } else {
                let suffix = channel.replacingOccurrences(of: "ios-openvision-", with: "")
                botName = (suffix.isEmpty || suffix == "ios-openvision") ? "Jarvis" : suffix.capitalized
            }
            return "\(botName) says: \(text)"
        }
    }

    // MARK: - Public API

    /// Start listening for relay messages based on the configured mode.
    func startListening() {
        let settings = SettingsManager.shared.settings
        guard !settings.relayURL.isEmpty,
              !settings.relaySecret.isEmpty else {
            NSLog("[Relay] Not configured")
            return
        }

        isListeningModeActive = true
        updateListeningModeEndTime()
        connectSSE()
    }

    /// Stop listening for relay messages.
    func stopListening() {
        isListeningModeActive = false
        listeningModeEndTime = nil
        sseTask?.cancel()
        sseTask = nil
        isConnected = false
        connectionState = .disconnected
    }

    /// Called when a bot command is sent (starts or extends listening).
    func onBotCommandSent() {
        isListeningModeActive = true
        updateListeningModeEndTime()
        if !isConnected {
            connectSSE()
        }
    }

    /// Called when voice conversation starts (pauses relay speech queue).
    func onVoiceConversationStarted() {
        // Pause speech queue processing
        currentPlaybackTask?.cancel()
        isProcessingQueue = true
    }

    /// Called when voice conversation ends (resumes relay speech queue).
    func onVoiceConversationEnded() {
        isProcessingQueue = false
        processSpeechQueue()
    }

    /// Check if we should be listening based on mode and time.
    private var shouldBeListening: Bool {
        let settings = SettingsManager.shared.settings
        switch settings.relayListeningMode {
        case .alwaysOn:
            return isListeningModeActive
        case .afterBotCommand:
            guard let endTime = listeningModeEndTime else { return false }
            return Date() < endTime
        }
    }

    private func updateListeningModeEndTime() {
        let settings = SettingsManager.shared.settings
        if settings.relayListeningMode == .afterBotCommand {
            listeningModeEndTime = Date().addingTimeInterval(10 * 60) // 10 minutes
        } else {
            listeningModeEndTime = nil
        }
    }

    // MARK: - SSE Connection

    /// Normalize a user-entered Relay URL to its base origin/path (strips trailing `/api/messages`, `/api/stream`, or `/`).
    nonisolated static func normalizeBaseURL(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        for suffix in ["/api/messages", "/api/stream", "/api"] {
            if s.lowercased().hasSuffix(suffix) {
                s = String(s.dropLast(suffix.count))
                break
            }
        }
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }

    private func connectSSE() {
        guard shouldBeListening else { return }

        sseTask?.cancel()
        connectionState = .connecting

        let settings = SettingsManager.shared.settings
        let baseURL = Self.normalizeBaseURL(settings.relayURL)
        var urlString = "\(baseURL)/api/stream?channel=ios-openvision"
        if let lastEventId = lastEventId {
            urlString += "&lastEventId=\(lastEventId)"
        } else {
            // Only stream new replies from just before now (avoid replaying hours of old history)
            let sinceMs = Int64((Date().timeIntervalSince1970 - 5) * 1000)
            urlString += "&since=\(sinceMs)"
        }

        guard let url = URL(string: urlString) else {
            connectionState = .failed("Invalid relay URL")
            return
        }

        var request = URLRequest(url: url)
        let secret = settings.relaySecret.trimmingCharacters(in: .whitespacesAndNewlines)
        let authValue = secret.lowercased().hasPrefix("bearer ")
            ? "Bearer \(secret.dropFirst(7).trimmingCharacters(in: .whitespaces))"
            : "Bearer \(secret)"
        request.setValue(authValue, forHTTPHeaderField: "Authorization")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 120 // > Vercel's 50s stream window (0 = immediate timeout on iOS)

        lastError = nil
        sseTask = Task { [weak self] in
            await self?.runSSEConnection(request: request)
        }
    }

    private func runSSEConnection(request: URLRequest) async {
        do {
            let (bytes, response) = try await URLSession.shared.bytes(for: request)
            guard let http = response as? HTTPURLResponse else {
                await handleDisconnect(reason: "Invalid response")
                return
            }
            guard (200...299).contains(http.statusCode) else {
                await handleDisconnect(reason: "HTTP \(http.statusCode)")
                return
            }

            await MainActor.run {
                self.isConnected = true
                self.connectionState = .connected
                self.reconnectAttempt = 0
            }

            var buffer = ""
            for try await byte in bytes {
                // Check if we should still be listening
                if !shouldBeListening {
                    break
                }

                let char = Character(UnicodeScalar(byte))
                buffer.append(char)

                if char == "\n" {
                    let line = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
                    buffer = ""
                    await processSSELine(line)
                }
            }

            // Stream ended normally
            await handleDisconnect(reason: nil)

        } catch is CancellationError {
            // Task was cancelled intentionally (stopListening or reconnect) — do not clobber state.
            return
        } catch let urlError as URLError where urlError.code == .cancelled {
            return
        } catch {
            await handleDisconnect(reason: error.localizedDescription)
        }
    }

    private func processSSELine(_ line: String) async {
        if line.hasPrefix("id:") {
            lastEventId = String(line.dropFirst(3)).trimmingCharacters(in: .whitespaces)
        } else if line.hasPrefix("data:") {
            let data = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            if let message = parseMessage(data) {
                await handleMessage(message)
            }
        } else if line.hasPrefix("event:") {
            // Could handle event types if needed
        } else if line.isEmpty {
            // Empty line = end of event
        }
    }

    private static func parseISO8601Date(_ string: String) -> Date? {
        let withFractional = ISO8601DateFormatter()
        withFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFractional.date(from: string) {
            return date
        }
        return ISO8601DateFormatter().date(from: string)
    }

    private func parseMessage(_ data: String) -> RelayMessage? {
        guard let jsonData = data.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any],
              let channel = json["channel"] as? String,
              let text = json["text"] as? String,
              let kind = json["kind"] as? String else {
            return nil
        }
        let timestamp = (json["timestamp"] as? String).flatMap(Self.parseISO8601Date) ?? Date()
        return RelayMessage(
            channel: channel,
            text: text,
            kind: kind,
            bot: json["bot"] as? String,
            timestamp: timestamp,
            eventId: (json["eventId"] as? String) ?? lastEventId
        )
    }

    private func handleMessage(_ message: RelayMessage) async {
        await MainActor.run {
            self.lastMessage = message
            // Only queue final messages for speech
            if message.kind == "final" {
                self.onFinalReply?(message.text)
                self.speechQueue.append(message)
                self.processSpeechQueue()
            }
        }
    }

    private func processSpeechQueue() {
        guard !isProcessingQueue, !speechQueue.isEmpty else { return }

        let message = speechQueue.removeFirst()
        isProcessingQueue = true

        currentPlaybackTask = Task { @MainActor in
            // Speak through TTS
            let settings = SettingsManager.shared.settings

            let spoken = message.displayText.replacingOccurrences(of: message.text, with: ReplyFormat.spoken(message.text))
            if let neuralEngine = NeuralSpeech.active(settings) {
                await neuralEngine.speak(spoken)
                while NeuralSpeech.isAnySpeaking {
                    try? await Task.sleep(nanoseconds: 100_000_000)
                }
            } else {
                TTSService.shared.speak(spoken)
                // Wait for speech to finish
                while TTSService.shared.isSpeaking {
                    try? await Task.sleep(nanoseconds: 100_000_000)
                }
            }

            self.isProcessingQueue = false
            self.processSpeechQueue()
        }
    }

    private func handleDisconnect(reason: String?) async {
        await MainActor.run {
            self.isConnected = false
            self.sseTask = nil
            if let reason {
                self.lastError = reason
            }
        }

        // Check if we should reconnect
        if shouldBeListening && reconnectAttempt < maxReconnectAttempts {
            reconnectAttempt += 1
            await MainActor.run {
                self.connectionState = .reconnecting(attempt: self.reconnectAttempt)
            }
            // Exponential backoff
            let delay = min(pow(2.0, Double(reconnectAttempt)) * 1_000_000_000, 30_000_000_000)
            try? await Task.sleep(nanoseconds: UInt64(delay))
            connectSSE()
        } else if shouldBeListening {
            await MainActor.run {
                self.connectionState = .failed("Max reconnect attempts reached")
            }
        } else {
            await MainActor.run {
                self.connectionState = .disconnected
            }
        }
    }

    // MARK: - Connection Test & Polling Fallback

    /// Test the relay connection and authentication, returning the number of queued messages on 200 OK.
    func testConnection(relayURL: String, relaySecret: String) async throws -> Int {
        let baseURL = Self.normalizeBaseURL(relayURL)
        let secret = relaySecret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !baseURL.isEmpty, let url = URL(string: "\(baseURL)/api/messages?channel=ios-openvision") else {
            throw NSError(domain: "RelayClient", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid Relay URL."])
        }
        guard !secret.isEmpty else {
            throw NSError(domain: "RelayClient", code: -2, userInfo: [NSLocalizedDescriptionKey: "Relay Secret is empty."])
        }

        var request = URLRequest(url: url)
        let authValue = secret.lowercased().hasPrefix("bearer ") ? "Bearer \(secret.dropFirst(7).trimmingCharacters(in: .whitespaces))" : "Bearer \(secret)"
        request.setValue(authValue, forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 15

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw NSError(domain: "RelayClient", code: -3, userInfo: [NSLocalizedDescriptionKey: "No HTTP response."])
        }
        guard (200...299).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? ""
            let msg = body.isEmpty ? "HTTP \(http.statusCode)" : "HTTP \(http.statusCode): \(body)"
            throw NSError(domain: "RelayClient", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: msg])
        }
        let messages = (try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]) ?? []
        return messages.count
    }

    /// Poll for messages as a fallback when SSE is not available.
    func pollMessages(since: Date? = nil) async -> [RelayMessage] {
        let settings = SettingsManager.shared.settings
        guard !settings.relayURL.isEmpty,
              !settings.relaySecret.isEmpty else { return [] }

        let baseURL = Self.normalizeBaseURL(settings.relayURL)
        var urlString = "\(baseURL)/api/messages?channel=ios-openvision"
        if let since = since {
            let formatter = ISO8601DateFormatter()
            urlString += "&since=\(formatter.string(from: since))"
        }

        guard let url = URL(string: urlString) else { return [] }

        var request = URLRequest(url: url)
        request.setValue("Bearer \(settings.relaySecret)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 10

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return []
            }
            guard let json = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
                return []
            }
            return json.compactMap { dict in
                guard let channel = dict["channel"] as? String,
                      let text = dict["text"] as? String,
                      let kind = dict["kind"] as? String else {
                    return nil
                }
                let timestamp = (dict["timestamp"] as? String).flatMap(Self.parseISO8601Date) ?? Date()
                return RelayMessage(channel: channel, text: text, kind: kind, bot: dict["bot"] as? String, timestamp: timestamp, eventId: dict["eventId"] as? String)
            }
        } catch {
            NSLog("[Relay] Poll error: %@", "\(error)")
            return []
        }
    }
}