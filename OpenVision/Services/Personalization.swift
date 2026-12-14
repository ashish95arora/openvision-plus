// Personal instructions, memory, and the reply shape sent to Jarvis and to Elon.

import Foundation

enum Personalization {
    /// Always sent with a bot request, including the default Elon bot.
    static let defaultBotInstructions = """
    Reply in a short, structured answer.
    Start with the answer in one or two sentences.
    If there are a few points, put each point on its own line.
    Do not say source counts such as 1/2, 2/3, or [1].
    Do not put links in the spoken answer.
    If there are links, add a final line that says Links, then put each URL on its own line under it.
    """

    static func appendix(settings: AppSettings) -> String {
        var parts: [String] = [defaultBotInstructions]
        let name = settings.userName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty {
            parts.append("The user's name is \(name).")
        }
        let about = settings.aboutMe.trimmingCharacters(in: .whitespacesAndNewlines)
        if !about.isEmpty {
            parts.append("About the user: \(about)")
        }
        let custom = settings.userPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if !custom.isEmpty {
            parts.append(custom)
        }
        if settings.memoryEnabled, !settings.memories.isEmpty {
            let lines = settings.memories.keys.sorted().map { key in
                "- \(key): \(settings.memories[key] ?? "")"
            }
            parts.append("Things to remember about the user:\n" + lines.joined(separator: "\n"))
        }
        if settings.memoryEnabled {
            parts.append("When the user shares a lasting fact about themselves, call the remember tool.")
        }
        return parts.joined(separator: "\n\n")
    }

    static func botInstructions(settings: AppSettings) -> String {
        appendix(settings: settings)
    }
}

enum ReplyFormat {
    struct Parsed: Equatable {
        var body: String
        var links: [String]
    }

    static func parse(_ text: String) -> Parsed {
        var links: [String] = []
        let pattern = #"https?://[^\s\]\)>]+"#
        let regex = try? NSRegularExpression(pattern: pattern)
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        if let regex {
            for match in regex.matches(in: text, range: range) {
                guard let matchRange = Range(match.range, in: text) else { continue }
                let url = String(text[matchRange]).trimmingCharacters(in: CharacterSet(charactersIn: ".,;"))
                if !links.contains(url) { links.append(url) }
            }
        }

        var body = text
        if let regex {
            body = regex.stringByReplacingMatches(in: body, range: NSRange(body.startIndex..<body.endIndex, in: body), withTemplate: "")
        }
        body = body.replacingOccurrences(of: #"\[([^\]]+)\]\(\s*\)"#, with: "$1", options: .regularExpression)
        body = stripCitations(body)
        body = body.replacingOccurrences(of: #"(?im)^\s*links\s*:?\s*$"#, with: "", options: .regularExpression)
        body = body.replacingOccurrences(of: #"[ \t]+\n"#, with: "\n", options: .regularExpression)
        body = body.replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
        body = body.trimmingCharacters(in: .whitespacesAndNewlines)
        return Parsed(body: body, links: links)
    }

    /// Text that should be spoken. Links and source counts stay out of the voice reply.
    static func spoken(_ text: String) -> String {
        let parsed = parse(text)
        return parsed.body.isEmpty ? text : parsed.body
    }

    private static func stripCitations(_ text: String) -> String {
        var result = text
        result = result.replacingOccurrences(of: #"\[\d+\]"#, with: "", options: .regularExpression)
        // Source counters such as "1/2" or "2/3". Dates like 1/2/2026 stay.
        result = result.replacingOccurrences(of: #"(?<![\d/])\b[1-9]\d?/[1-9]\d?\b(?!/)"#, with: "", options: .regularExpression)
        result = result.replacingOccurrences(of: #"[ \t]{2,}"#, with: " ", options: .regularExpression)
        result = result.replacingOccurrences(of: #"\s+([.,!?])"#, with: "$1", options: .regularExpression)
        return result
    }
}
