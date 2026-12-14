// OpenVision - StreamingVoicePolicy.swift
// Streaming replies speak in the Settings voice. The model's own audio is not played.

import Foundation

enum StreamingVoicePolicy {
    /// Cloud live video and realtime replies are spoken from their text, not from model audio.
    static let shouldPlayModelAudio = false

    /// Same fallback a normal reply uses when the chosen voice cannot speak.
    static func usesAppleVoice(chosenVoiceReady: Bool) -> Bool {
        !chosenVoiceReady
    }
}

/// Collects streaming answer text and hands over each finished sentence.
struct StreamingReplyBuffer {
    private(set) var text = ""
    private var spokenCount = 0

    mutating func ingest(_ fragment: String) {
        guard !fragment.isEmpty else { return }
        if !text.isEmpty, fragment.hasPrefix(text) {
            text = fragment
        } else if text.hasSuffix(fragment) {
            return
        } else {
            text += fragment
        }
    }

    /// Finished sentences that have not been handed over yet.
    mutating func takeCompletedSentences() -> [String] {
        let pending = pendingText()
        guard let boundary = TextChunking.lastSentenceBoundary(in: pending) else { return [] }
        let completed = String(pending[..<boundary])
        let sentences = TextChunking.sentences(completed).filter { $0.count >= 2 }
        spokenCount += pending.distance(from: pending.startIndex, to: boundary)
        return sentences
    }

    /// Words left after the last finished sentence. Nil when nothing remains.
    mutating func finish() -> String? {
        let leftover = pendingText().trimmingCharacters(in: .whitespacesAndNewlines)
        spokenCount = text.count
        return leftover.isEmpty ? nil : leftover
    }

    mutating func interrupt() {
        text = ""
        spokenCount = 0
    }

    private func pendingText() -> String {
        let clamped = min(spokenCount, text.count)
        let start = text.index(text.startIndex, offsetBy: clamped)
        return String(text[start...])
    }
}
