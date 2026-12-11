// OpenVision - VoiceBrevity.swift
// Sanitization for brief spoken replies (1-3 sentences, no markdown, no raw URLs).

import Foundation

enum VoiceBrevity {

    /// Sanitize a reply for TTS when voice brevity is enabled.
    /// - Limits to 1-3 sentences
    /// - Strips markdown formatting
    /// - Removes raw URLs (keeps domain names only)
    /// - Truncates if too long
    static func sanitize(_ text: String, maxSentences: Int = 3, maxChars: Int = 500) -> String {
        var result = text

        // Strip markdown
        result = stripMarkdown(result)

        // Replace URLs with domain names
        result = replaceURLs(result)

        // Split into sentences
        let sentences = splitIntoSentences(result)

        // Take first N sentences
        let limited = Array(sentences.prefix(maxSentences)).joined(separator: " ")

        // Truncate if still too long
        if limited.count > maxChars {
            let truncated = String(limited.prefix(maxChars))
            // Try to end at a sentence boundary
            if let lastPeriod = truncated.lastIndex(of: ".") {
                return String(truncated[...lastPeriod])
            }
            return truncated + "..."
        }

        return limited
    }

    /// Strip common markdown formatting.
    private static func stripMarkdown(_ text: String) -> String {
        var result = text

        // Bold/italic: **text**, *text*, __text__, _text_
        result = result.replacingOccurrences(of: "\\*\\*(.+?)\\*\\*", with: "$1", options: .regularExpression)
        result = result.replacingOccurrences(of: "\\*(.+?)\\*", with: "$1", options: .regularExpression)
        result = result.replacingOccurrences(of: "__(.+?)__", with: "$1", options: .regularExpression)
        result = result.replacingOccurrences(of: "_(.+?)_", with: "$1", options: .regularExpression)

        // Code: `code` or ```code```
        result = result.replacingOccurrences(of: "`{1,3}(.+?)`{1,3}", with: "$1", options: .regularExpression)

        // Links: [text](url) -> text
        result = result.replacingOccurrences(of: "\\[(.+?)\\]\\(.+?\\)", with: "$1", options: .regularExpression)

        // Headers: # text
        result = result.replacingOccurrences(of: "^#{1,6}\\s+", with: "", options: .regularExpression)

        // Blockquotes: > text
        result = result.replacingOccurrences(of: "^>\\s+", with: "", options: .regularExpression)

        // Lists: - text or 1. text
        result = result.replacingOccurrences(of: "^\\s*[-*+]\\s+", with: "", options: .regularExpression)
        result = result.replacingOccurrences(of: "^\\s*\\d+\\.\\s+", with: "", options: .regularExpression)

        // Horizontal rules: ---
        result = result.replacingOccurrences(of: "^\\s*---+\\s*$", with: "", options: .regularExpression)

        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Replace raw URLs with domain names.
    private static func replaceURLs(_ text: String) -> String {
        let pattern = #"https?://([^\s/]+)(?:/[^\s]*)?"#
        let regex = try? NSRegularExpression(pattern: pattern, options: [])
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let regex = regex else { return text }

        var result = text
        let matches = regex.matches(in: text, options: [], range: range)
        // Process in reverse to maintain indices
        for match in matches.reversed() {
            guard match.numberOfRanges > 1,
                  let domainRange = Range(match.range(at: 1), in: text),
                  let fullRange = Range(match.range(at: 0), in: text) else { continue }
            let domain = String(text[domainRange])
            result.replaceSubrange(fullRange, with: domain)
        }
        return result
    }

    /// Split text into sentences (naive but works for spoken output).
    private static func splitIntoSentences(_ text: String) -> [String] {
        // Split on . ! ? followed by space or end of string
        let pattern = #"(?<=[.!?])\s+"#
        let regex = try? NSRegularExpression(pattern: pattern, options: [])
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let regex = regex else { return [text] }

        var sentences: [String] = []
        var lastIndex = text.startIndex

        for match in regex.matches(in: text, options: [], range: range) {
            if let matchRange = Range(match.range, in: text) {
                let sentence = String(text[lastIndex..<matchRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !sentence.isEmpty { sentences.append(sentence) }
                lastIndex = matchRange.upperBound
            }
        }

        // Add remaining
        let remaining = String(text[lastIndex..<text.endIndex]).trimmingCharacters(in: .whitespacesAndNewlines)
        if !remaining.isEmpty { sentences.append(remaining) }

        return sentences.isEmpty ? [text] : sentences
    }
}