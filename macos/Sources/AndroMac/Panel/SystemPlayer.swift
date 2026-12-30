// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AppKit
import Combine
import MediaPlayer

/// What the phone plays in the Mac's own Now Playing: its capsule in the menu bar (macOS 27.3),
/// Control Center and the media keys. As with any player, the one that started last has it.
@MainActor
final class SystemPlayer {
    static let shared = SystemPlayer()

    private struct Track: Equatable {
        let peer: String
        var media: AppState.Media
    }
    private var shown: Track?
    private var watching: AnyCancellable?
    /// Lets go of a paused song. As long as AndroMac is the Mac's player, headphones that are put on,
    /// the play key and Siri all start the phone's.
    private var letGo: Task<Void, Never>?
    private static let pausedFor: Duration = .seconds(60)
    /// A media key pressed from a phone is for the Mac's own players and never goes back to a phone.
    private var deafUntil = Date.distantPast
    private lazy var commands: Void = listen()

    /// Called once at launch. Only a change of the track or a play, pause or seek gets here: the
    /// system counts the seconds itself.
    func start() {
        guard !DemoMode.isOn else { return }
        watching = AppState.shared.$devices.merge(with: AppState.shared.mediaChanged).sink { devices in
            MainActor.assumeIsolated { SystemPlayer.shared.follow(devices) }
        }
    }

    /// After the switch in Settings has moved.
    func refresh() { follow(AppState.shared.devices) }

    private func follow(_ devices: [AppState.DeviceState]) {
        let live = LiveActivities.shared
        let devices = devices.filter { !live.isOff($0.id) }
        func track(_ device: AppState.DeviceState) -> Track? { device.controls.media.map { Track(peer: device.id, media: $0) } }
        // A paused song that was never playing here does not push the Mac's own player aside.
        let next = !live.enabled || !live.inMenuBar || !live.musicOn ? nil
            : devices.first { $0.controls.media?.playing == true }.flatMap(track)
                ?? devices.first { $0.id == shown?.peer }.flatMap(track)
        guard next != shown else { return }
        let before = shown
        shown = next
        letGo?.cancel()
        letGo = next.map { $0.media.playing } == false ? Task { [weak self] in
            guard (try? await Task.sleep(for: Self.pausedFor)) != nil, let self else { return }
            shown = nil
            Self.clear()
        } : nil
        let center = MPNowPlayingInfoCenter.default()
        guard let next else {
            Self.clear()
            return
        }
        _ = commands
        let media = next.media
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: media.title,
            MPMediaItemPropertyArtist: media.artist.isEmpty ? media.app : media.artist,
            MPNowPlayingInfoPropertyPlaybackRate: media.playing ? media.progress?.speed ?? 1 : 0,
        ]
        if let progress = media.progress {
            info[MPMediaItemPropertyPlaybackDuration] = progress.duration
            info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = progress.position(playing: media.playing, now: Date())
        }
        if let art = media.art {
            info[MPMediaItemPropertyArtwork] = before?.media.art == art
                ? center.nowPlayingInfo?[MPMediaItemPropertyArtwork] ?? Self.artwork(art) : Self.artwork(art)
        }
        center.nowPlayingInfo = info
        center.playbackState = media.playing ? .playing : .paused
        MPRemoteCommandCenter.shared().changePlaybackPositionCommand.isEnabled = media.progress?.seekable == true
    }

    private static func clear() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        MPNowPlayingInfoCenter.default().playbackState = .stopped
    }

    func ignoreKeys() { deafUntil = Date().addingTimeInterval(1) }

    /// The system asks for the picture on a queue of its own.
    private nonisolated static func artwork(_ data: Data) -> MPMediaItemArtwork {
        let size = NSImage(data: data)?.size ?? CGSize(width: 1, height: 1)
        return MPMediaItemArtwork(boundsSize: size) { _ in NSImage(data: data) ?? NSImage() }
    }

    private func listen() {
        let center = MPRemoteCommandCenter.shared()
        func on(_ command: MPRemoteCommand, _ act: @escaping @MainActor @Sendable (Track) -> Void) {
            command.addTarget(handler: Self.handler(act))
        }
        on(center.playCommand) { AppState.shared.setPlaying(true, on: $0.peer) }
        on(center.pauseCommand) { AppState.shared.setPlaying(false, on: $0.peer) }
        on(center.togglePlayPauseCommand) { AppState.shared.setPlaying(!$0.media.playing, on: $0.peer) }
        on(center.nextTrackCommand) { AppState.shared.media("next", on: $0.peer) }
        on(center.previousTrackCommand) { AppState.shared.media("previous", on: $0.peer) }
        center.changePlaybackPositionCommand.addTarget(handler: Self.seek)
    }

    private nonisolated static func handler(_ act: @escaping @MainActor @Sendable (Track) -> Void)
        -> @Sendable (MPRemoteCommandEvent) -> MPRemoteCommandHandlerStatus {
        { _ in
            Task { @MainActor in if let track = shared.shown, Date() > shared.deafUntil { act(track) } }
            return .success
        }
    }

    private nonisolated static let seek: @Sendable (MPRemoteCommandEvent) -> MPRemoteCommandHandlerStatus = { event in
        guard let position = (event as? MPChangePlaybackPositionCommandEvent)?.positionTime else { return .commandFailed }
        Task { @MainActor in
            if let track = shared.shown { AppState.shared.seek(to: position, on: track.peer) }
        }
        return .success
    }
}
