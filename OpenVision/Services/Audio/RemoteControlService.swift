// OpenVision - RemoteControlService.swift
// Becomes the Now Playing app so AirPods stem presses can reach Jarvis
// when no other app is playing. iOS delivers stem presses only to the app
// that is actively playing audio, so Jarvis plays a silent loop while claiming.

import AVFoundation
import Foundation
import MediaPlayer
import UIKit

@MainActor
final class RemoteControlService {
    static let shared = RemoteControlService()

    var onStemPress: (() -> Void)?
    private(set) var isRegistered = false

    private var silentPlayer: AVAudioPlayer?
    private var hintObserver: NSObjectProtocol?
    private var pressGate = StemPressGate()

    private init() {}

    func start() {
        UIApplication.shared.beginReceivingRemoteControlEvents()

        guard !isRegistered else {
            refreshNowPlaying()
            return
        }

        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        center.pauseCommand.isEnabled = true
        center.togglePlayPauseCommand.isEnabled = true

        let handler: (MPRemoteCommandEvent) -> MPRemoteCommandHandlerStatus = { [weak self] _ in
            Task { @MainActor in
                _ = self?.handlePress()
            }
            return .success
        }
        center.playCommand.addTarget(handler: handler)
        center.pauseCommand.addTarget(handler: handler)
        center.togglePlayPauseCommand.addTarget(handler: handler)

        hintObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.silenceSecondaryAudioHintNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshNowPlaying()
            }
        }

        isRegistered = true
        refreshNowPlaying()
        print("[RemoteControl] Stem commands registered")
        Self.log("registered otherAudio=\(AVAudioSession.sharedInstance().isOtherAudioPlaying) silenceHint=\(AVAudioSession.sharedInstance().secondaryAudioShouldBeSilencedHint)")
    }

    func refreshNowPlaying() {
        let otherPlaying = AVAudioSession.sharedInstance().isOtherAudioPlaying
            || AVAudioSession.sharedInstance().secondaryAudioShouldBeSilencedHint
        guard AirPodsControlPolicy.shouldPublishNowPlaying(listening: true, otherAppPlaying: otherPlaying) else {
            AudioSessionManager.shared.setStemClaimed(false)
            stopSilentPlayback()
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            MPNowPlayingInfoCenter.default().playbackState = .stopped
            print("[RemoteControl] Yielding stem — other audio is playing")
            Self.log("yield otherAudio=\(otherPlaying) silentPlaying=\(silentPlayer?.isPlaying == true)")
            return
        }

        AudioSessionManager.shared.setStemClaimed(true)
        startSilentPlayback()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: "Jarvis",
            MPMediaItemPropertyArtist: "Listening",
            MPNowPlayingInfoPropertyIsLiveStream: true,
            MPNowPlayingInfoPropertyPlaybackRate: 1.0,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue
        ]
        MPNowPlayingInfoCenter.default().playbackState = .playing
        print("[RemoteControl] Jarvis is Now Playing — stem presses can reach the app")
        let mixed = AVAudioSession.sharedInstance().categoryOptions.contains(.mixWithOthers)
        Self.log("claim silentPlaying=\(silentPlayer?.isPlaying == true) otherAudio=\(AVAudioSession.sharedInstance().isOtherAudioPlaying) mixed=\(mixed) category=\(AVAudioSession.sharedInstance().category.rawValue)")
    }

    func clearNowPlaying() {
        AudioSessionManager.shared.setStemClaimed(false)
        stopSilentPlayback()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        MPNowPlayingInfoCenter.default().playbackState = .stopped
    }

    private func handlePress() -> MPRemoteCommandHandlerStatus {
        refreshNowPlaying()
        let otherPlaying = AVAudioSession.sharedInstance().isOtherAudioPlaying
            || AVAudioSession.sharedInstance().secondaryAudioShouldBeSilencedHint
        guard !otherPlaying else {
            print("[RemoteControl] Stem press ignored — another app is playing")
            return .noActionableNowPlayingItem
        }
        guard pressGate.accept() else {
            print("[RemoteControl] Duplicate stem command ignored")
            return .success
        }
        print("[RemoteControl] Stem press received")
        Self.log("press callbackNil=\(onStemPress == nil)")
        onStemPress?()
        return .success
    }

    private func startSilentPlayback() {
        if silentPlayer?.isPlaying == true { return }
        do {
            let player = try AVAudioPlayer(data: Self.silentWAV())
            player.numberOfLoops = -1
            player.volume = 0.01
            player.prepareToPlay()
            player.play()
            silentPlayer = player
            print("[RemoteControl] Silent Now Playing loop started")
        } catch {
            print("[RemoteControl] Could not start silent playback: \(error)")
        }
    }

    private func stopSilentPlayback() {
        silentPlayer?.stop()
        silentPlayer = nil
    }

    static func log(_ message: String) {
        let line = "\(ISO8601DateFormatter().string(from: Date())) \(message)\n"
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("stem-debug.log")
        if let data = line.data(using: .utf8) {
            if FileManager.default.fileExists(atPath: url.path), let handle = try? FileHandle(forWritingTo: url) {
                defer { try? handle.close() }
                try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
            } else {
                try? data.write(to: url)
            }
        }
    }

    /// One second of near-silent 16-bit mono PCM. A zero-volume player often does not count as Now Playing.
    private static func silentWAV() -> Data {
        let sampleRate = 8000
        let samples = sampleRate
        var data = Data()
        func append(_ string: String) { data.append(contentsOf: string.utf8) }
        func appendUInt32(_ value: UInt32) {
            var little = value.littleEndian
            data.append(Data(bytes: &little, count: 4))
        }
        func appendUInt16(_ value: UInt16) {
            var little = value.littleEndian
            data.append(Data(bytes: &little, count: 2))
        }
        append("RIFF")
        appendUInt32(UInt32(36 + samples * 2))
        append("WAVE")
        append("fmt ")
        appendUInt32(16)
        appendUInt16(1)
        appendUInt16(1)
        appendUInt32(UInt32(sampleRate))
        appendUInt32(UInt32(sampleRate * 2))
        appendUInt16(2)
        appendUInt16(16)
        append("data")
        appendUInt32(UInt32(samples * 2))
        data.append(Data(count: samples * 2))
        return data
    }
}
