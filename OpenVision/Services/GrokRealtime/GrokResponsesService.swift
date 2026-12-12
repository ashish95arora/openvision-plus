// OpenVision - GrokResponsesService.swift
// Grok text backend using xAI Responses API with server-side web_search and x_search tools.

import Foundation

@MainActor
final class GrokResponsesService: ObservableObject {

    static let shared = GrokResponsesService()

    /// Called with the assistant's reply text.
    var onAgentMessage: ((String) -> Void)?
    /// Called when processing starts/stops.
    var onProcessingChanged: ((Bool) -> Void)?

    @Published private(set) var isConnected = false

    private init() {}

    /// Lightweight connect: validate config.
    func connect() async throws {
        let settings = SettingsManager.shared.settings
        guard settings.isGrokConfigured else { throw GrokResponsesError.notConfigured }
        isConnected = true
    }

    /// Generate a reply using the Responses API with server-side tools and return it.
    func generateReply(_ text: String, imageData: Data? = nil) async throws -> String {
        let settings = SettingsManager.shared.settings
        guard settings.isGrokConfigured else { throw GrokResponsesError.notConfigured }

        let model = settings.grokModel.isEmpty ? GrokService.defaultModel : settings.grokModel
        return try await responsesAPIReply(
            text: text,
            imageData: imageData,
            model: model
        )
    }

    /// Send a prompt using the Responses API with server-side tools.
    func sendMessage(_ text: String, imageData: Data? = nil) async throws {
        // Record the utterance for the tool registry's relative-time guard.
        NativeToolContext.shared.set(text)

        onProcessingChanged?(true)
        defer { onProcessingChanged?(false) }

        let reply = try await generateReply(text, imageData: imageData)
        ConversationContext.shared.record(user: text, assistant: reply)
        onAgentMessage?(reply)
    }

    /// Send a prompt to the xAI Responses API with server-side tools.
    private func responsesAPIReply(
        text: String,
        imageData: Data?,
        model: String
    ) async throws -> String {

        let settings = SettingsManager.shared.settings

        // Build input
        var input: [[String: Any]] = []

        // System prompt with location
        let systemPrompt = buildSystemPrompt()
        if !systemPrompt.isEmpty {
            input.append(["role": "system", "content": [["type": "input_text", "text": systemPrompt]]])
        }

        // Document focus context
        if let docContext = DocumentFocus.shared.contextForQuery(text) {
            input.append(["role": "system", "content": [["type": "input_text", "text": docContext]]])
        }

        // Prior turns
        for turn in ConversationContext.shared.turns {
            let role = turn.role == "user" ? "user" : "assistant"
            input.append(["role": role, "content": [["type": "input_text", "text": turn.content]]])
        }

        // Current user message (with optional image)
        if let imageData = imageData {
            let dataURL = "data:image/jpeg;base64,\(imageData.base64EncodedString())"
            input.append([
                "role": "user",
                "content": [
                    ["type": "input_text", "text": text.isEmpty ? "Describe what you see." : text],
                    ["type": "input_image", "image_url": dataURL]
                ]
            ])
        } else {
            input.append(["role": "user", "content": [["type": "input_text", "text": text]]])
        }

        // Build request body with server-side tools
        var body: [String: Any] = [
            "model": model,
            "input": input,
            "tools": [
                ["type": "web_search"],
                ["type": "x_search"]
            ],
            "tool_choice": "auto",
            "max_output_tokens": 400
        ]

        // Add voice brevity instruction if enabled
        if settings.voiceBrevityEnabled {
            body["instructions"] = "Keep responses to 1-3 short sentences. No markdown formatting. Do not read URLs aloud."
        }

        let apiKey: String
        switch settings.grokAuthMode {
        case .apiKey:
            apiKey = settings.grokAPIKey
        case .superGrok:
            let creds = try await OAuthTokenStore.shared.freshCredentials(for: GrokService.provider)
            apiKey = creds.accessToken
        }

        let url = URL(string: "\(GrokService.baseURL)/responses")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.timeoutInterval = 120

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw GrokResponsesError.noResponse }
        guard (200...299).contains(http.statusCode) else {
            let detail = GrokResponsesService.errorMessage(from: data) ?? "HTTP \(http.statusCode)"
            throw GrokResponsesError.api(detail)
        }

        return try parseResponse(data)
    }

    private func buildSystemPrompt() -> String {
        let settings = SettingsManager.shared.settings
        let today = ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: [.withInternetDateTime])
        var parts = ["You are OpenVision, a helpful voice assistant for smart glasses. Answer conversationally and briefly (1-3 short sentences) since your reply is spoken aloud. Use the web_search and x_search tools for current or real-time information — never say you can't access real-time data.",
                     "You can also handle productivity hands-free by calling the matching tool: set_timer, start_pomodoro, create_reminder, calendar (read/add events), note (save/search notes auto-tagged with place and time), copy_to_clipboard, search_docs (search the user's imported manuals/recipes/guides — use it whenever they ask about their documents, and answer only from what it returns), meetings (the user's recorded meeting notes — use it for questions about their meetings, decisions or action items), and get_weather (current conditions, today's high/low, next few hours). For a specific time of day (e.g. '6pm', '9:30am') pass the tool's hour (24-hour) and minute, plus day_offset (0=today, 1=tomorrow) — let the tool do the date math. Use minutes_from_now only for 'in N minutes'. The current time is \(today).",
                     "After a tool runs, briefly confirm what you did in one sentence."]

        if settings.locationEnabled, !settings.cachedLocation.isEmpty {
            parts.append(settings.cachedLocation)
        }

        let custom = settings.userPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if !custom.isEmpty { parts.append(custom) }
        return parts.joined(separator: "\n\n")
    }

    private func parseResponse(_ data: Data) throws -> String {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let output = json["output"] as? [[String: Any]] else {
            throw GrokResponsesError.invalidResponse
        }

        // Find the final message (not tool calls)
        for item in output.reversed() {
            if let type = item["type"] as? String, type == "message",
               let content = item["content"] as? [[String: Any]] {
                for c in content {
                    if let t = c["type"] as? String, t == "output_text",
                       let text = c["text"] as? String {
                        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty { return trimmed }
                    }
                }
            }
        }
        throw GrokResponsesError.emptyReply
    }

    static func errorMessage(from data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let error = json["error"] as? [String: Any], let message = error["message"] as? String {
            return message
        }
        return json["error"] as? String
    }

    // MARK: - Models

    static func fetchModels() async throws -> [String] {
        let settings = SettingsManager.shared.settings
        guard settings.isGrokConfigured else { throw GrokResponsesError.notConfigured }

        let apiKey: String
        switch settings.grokAuthMode {
        case .apiKey: apiKey = settings.grokAPIKey
        case .superGrok:
            let creds = try await OAuthTokenStore.shared.freshCredentials(for: GrokService.provider)
            apiKey = creds.accessToken
        }

        let url = URL(string: "\(GrokService.baseURL)/models")!
        var request = URLRequest(url: url)
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 20

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw GrokResponsesError.api(GrokResponsesService.errorMessage(from: data) ?? "couldn't load models")
        }
        return GrokService.parseModels(data)
    }
}

enum GrokResponsesError: LocalizedError {
    case notConfigured
    case noResponse
    case invalidResponse
    case emptyReply
    case api(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "Grok Responses API not configured. Add an xAI API key or sign in to SuperGrok."
        case .noResponse: return "No response from Grok Responses API."
        case .invalidResponse: return "Invalid response from Grok Responses API."
        case .emptyReply: return "Grok Responses API returned an empty reply."
        case .api(let detail): return "Grok Responses API error: \(detail)"
        }
    }
}