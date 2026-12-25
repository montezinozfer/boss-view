import AVFoundation
import QuartzCore

public enum BackgroundError: Error, LocalizedError, Equatable {
    case notPlayable(URL)

    public var errorDescription: String? {
        switch self {
        case .notPlayable(let url):
            "\(url.lastPathComponent) is not a playable video."
        }
    }
}

/// Background layer of the output: one video looping seamlessly.
///
/// Changing the video keeps the old one on screen until the new one has a
/// frame ready, then crossfades. A file that cannot be played leaves the
/// background exactly as it was.
@MainActor
public final class BackgroundLayer {
    public let layer = CALayer()

    private final class Slot {
        let id = UUID()
        let player: AVQueuePlayer
        let looper: AVPlayerLooper
        let playerLayer: AVPlayerLayer
        var readyObservation: NSKeyValueObservation?
        var isRevealed = false

        init(player: AVQueuePlayer, looper: AVPlayerLooper, playerLayer: AVPlayerLayer) {
            self.player = player
            self.looper = looper
            self.playerLayer = playerLayer
        }
    }

    /// Back to front. More than one only while a change is in progress.
    private var slots: [Slot] = []
    private var generation = 0

    public init() {
        layer.masksToBounds = true
    }

    /// Throws `BackgroundError.notPlayable` unless `url` is a video AVFoundation can play.
    public nonisolated static func validate(_ url: URL) async throws {
        let asset = AVURLAsset(url: url)
        let isUsable: Bool
        do {
            let isPlayable = try await asset.load(.isPlayable)
            let videoTracks = try await asset.loadTracks(withMediaType: .video)
            isUsable = isPlayable && !videoTracks.isEmpty
        } catch {
            isUsable = false
        }
        guard isUsable else {
            throw BackgroundError.notPlayable(url)
        }
    }

    /// Starts looping the video at `url`, muted, and fades it in once a frame is ready.
    public func play(_ url: URL, fadeDuration: TimeInterval) async throws {
        generation += 1
        let token = generation
        try await Self.validate(url)
        // A newer play() or clear() arrived while validating.
        guard token == generation else { return }

        let player = AVQueuePlayer()
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = true
        let looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))

        let playerLayer = AVPlayerLayer(player: player)
        playerLayer.videoGravity = .resizeAspectFill
        playerLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        playerLayer.opacity = 0

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer.frame = layer.bounds
        layer.addSublayer(playerLayer)
        CATransaction.commit()

        let slot = Slot(player: player, looper: looper, playerLayer: playerLayer)
        slots.append(slot)

        let id = slot.id
        slot.readyObservation = playerLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) {
            [weak self] _, change in
            guard change.newValue == true else { return }
            Task { @MainActor [weak self] in
                self?.reveal(id, fadeDuration: fadeDuration)
            }
        }
        player.play()
    }

    /// Fades the background out to nothing.
    public func clear(fadeDuration: TimeInterval) {
        generation += 1
        let ids = slots.map(\.id)
        for slot in slots {
            slot.readyObservation = nil
        }
        animate(fadeDuration) {
            for slot in slots {
                slot.playerLayer.opacity = 0
            }
        }
        retire(ids, after: fadeDuration)
    }

    private func reveal(_ id: UUID, fadeDuration: TimeInterval) {
        guard let index = slots.firstIndex(where: { $0.id == id }), !slots[index].isRevealed else { return }
        let slot = slots[index]
        slot.isRevealed = true
        slot.readyObservation = nil
        animate(fadeDuration) {
            slot.playerLayer.opacity = 1
        }
        // Everything behind the new video can go once it is fully covered.
        retire(slots[..<index].map(\.id), after: fadeDuration)
    }

    private func retire(_ ids: [UUID], after delay: TimeInterval) {
        guard !ids.isEmpty else { return }
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            self?.remove(ids)
        }
    }

    private func remove(_ ids: [UUID]) {
        for slot in slots where ids.contains(slot.id) {
            slot.readyObservation = nil
            slot.player.pause()
            slot.looper.disableLooping()
            slot.playerLayer.removeFromSuperlayer()
            slot.playerLayer.player = nil
        }
        slots.removeAll { ids.contains($0.id) }
    }

    private func animate(_ duration: TimeInterval, _ changes: () -> Void) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(duration)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeInEaseOut))
        changes()
        CATransaction.commit()
    }
}
