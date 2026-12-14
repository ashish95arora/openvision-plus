// Spoken stop and barge-in while Jarvis is talking.
// The microphone also hears the reply, so a stop has to be a short request and a
// new question has to be words that are not just the reply coming back.

import Foundation

enum SpeechInterrupt {
    private static let stopWords: Set<String> = [
        "stop", "quiet", "silence", "enough", "cancel"
    ]
    private static let stopPhrases = [
        "be quiet", "shut up", "stop talking", "stop it", "okay stop", "ok stop"
    ]

    /// The part of the transcript that is not the reply the microphone is hearing.
    static func spokenOverReply(_ heard: String, reply: String) -> String {
        let rest = remainder(afterDroppingEcho: heard, reply: reply)
        if !rest.isEmpty { return rest }
        return isMostlyEcho(heard, reply: reply) ? "" : heard
    }

    static func isStop(_ text: String, wakeWord: String) -> Bool {
        let lower = text.lowercased()
        if lower.contains("video") || lower.contains("stream") { return false }
        let spoken = remainder(afterDroppingEcho: lower, reply: "")
        let withoutWake = stripWake(spoken, wakeWord: wakeWord)
        let words = tokens(withoutWake)
        guard !words.isEmpty, words.count <= 5 else { return false }
        if words.contains(where: { stopWords.contains($0) }) { return true }
        return stopPhrases.contains { withoutWake.contains($0) }
    }

    /// Words the user said over the reply. Nil when the mic only heard the reply.
    static func interruption(heard: String, reply: String, wakeWord: String) -> String? {
        let spoken = remainder(afterDroppingEcho: heard, reply: reply)
        let command = stripWake(spoken, wakeWord: wakeWord)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard command.count >= 4 else { return nil }
        if isStop(command, wakeWord: wakeWord) { return nil }
        if isMostlyEcho(command, reply: reply) { return nil }
        return command
    }

    static func isMostlyEcho(_ heard: String, reply: String) -> Bool {
        let heardWords = tokens(heard)
        let replyWords = Set(tokens(reply))
        guard !heardWords.isEmpty, !replyWords.isEmpty else { return false }
        let overlap = heardWords.filter { replyWords.contains($0) }.count
        return Double(overlap) / Double(heardWords.count) >= 0.7
    }

    private static func remainder(afterDroppingEcho heard: String, reply: String) -> String {
        let heardWords = tokens(heard)
        let replyWords = tokens(reply)
        guard !heardWords.isEmpty else { return "" }
        var index = 0
        while index < heardWords.count, index < replyWords.count, heardWords[index] == replyWords[index] {
            index += 1
        }
        return heardWords.dropFirst(index).joined(separator: " ")
    }

    private static func stripWake(_ text: String, wakeWord: String) -> String {
        var spoken = text.lowercased()
        let wakes = [wakeWord.lowercased(), "hey \(wakeWord.lowercased())", "ok vision", "okay vision", "hey vision"]
        for wake in wakes where !wake.isEmpty {
            if spoken.hasPrefix(wake) {
                spoken = String(spoken.dropFirst(wake.count))
                break
            }
            if let range = spoken.range(of: wake) {
                spoken = String(spoken[range.upperBound...])
                break
            }
        }
        return spoken.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func tokens(_ text: String) -> [String] {
        text.lowercased().split { !$0.isLetter }.map(String.init).filter { !$0.isEmpty }
    }
}
