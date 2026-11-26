import AVFoundation
import SwiftUI
import UIKit

/// Беззвучный зацикленный трейлер для фона шапки.
@MainActor
final class TrailerController: ObservableObject {
    let player = AVQueuePlayer()
    /// Видео реально пошло — можно проявлять поверх кадра.
    @Published private(set) var isRendering = false

    private var looper: AVPlayerLooper?
    private var currentURL: URL?
    private var statusObservation: NSKeyValueObservation?

    init() {
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
    }

    func play(_ url: URL) {
        if currentURL == url {
            player.play()
            return
        }
        stop()
        currentURL = url
        let item = AVPlayerItem(url: url)
        item.preferredForwardBufferDuration = 4
        looper = AVPlayerLooper(player: player, templateItem: item)
        statusObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            let playing = player.timeControlStatus == .playing
            Task { @MainActor in
                guard let self else { return }
                if playing, !self.isRendering { self.isRendering = true }
            }
        }
        player.play()
    }

    func pause() {
        player.pause()
    }

    func stop() {
        player.pause()
        player.removeAllItems()
        looper = nil
        currentURL = nil
        statusObservation = nil
        isRendering = false
    }
}

/// Слой AVPlayerLayer без контролов — заполняет шапку.
struct TrailerSurface: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerLayerView {
        let view = PlayerLayerView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspectFill
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: PlayerLayerView, context: Context) {
        if view.playerLayer.player !== player {
            view.playerLayer.player = player
        }
    }

    final class PlayerLayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}
