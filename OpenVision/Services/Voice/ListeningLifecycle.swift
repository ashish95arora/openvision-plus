// OpenVision - ListeningLifecycle.swift
// Keeps wake-word listening alive across tabs, backgrounding, and audio interruptions.

import AVFoundation
import Foundation
import SwiftUI

@MainActor
final class ListeningLifecycle {
    static let shared = ListeningLifecycle()

    /// Set by the voice agent so lifecycle events can re-arm the same listener and callbacks.
    var rearm: (() -> Void)?
    var onListeningPaused: ((String) -> Void)?

    private var interruptionObserver: NSObjectProtocol?

    private init() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            let typeValue = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let optionsValue = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
            Task { @MainActor in
                self?.handleInterruption(typeValue: typeValue, optionsValue: optionsValue)
            }
        }
    }

    func handleScenePhase(_ phase: ScenePhase) {
        switch phase {
        case .active, .inactive, .background:
            rearmListening()
        @unknown default:
            rearmListening()
        }
    }

    func rearmListening() {
        guard let rearm else {
            onListeningPaused?("Wake word is paused.")
            return
        }
        rearm()
    }

    private func handleInterruption(typeValue: UInt?, optionsValue: UInt?) {
        guard let typeValue, let type = AVAudioSession.InterruptionType(rawValue: typeValue) else { return }
        switch type {
        case .began:
            onListeningPaused?("Wake word is paused.")
        case .ended:
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsValue ?? 0)
            if options.contains(.shouldResume) || optionsValue == nil {
                rearmListening()
            } else {
                rearmListening()
            }
        @unknown default:
            rearmListening()
        }
    }
}
