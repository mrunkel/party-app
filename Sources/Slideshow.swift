import AVFoundation
import SwiftUI

struct Slideshow: View {
    @Environment(PartyStore.self) private var party
    @Environment(MusicController.self) private var music
    @State private var slide: Slide?

    struct Slide: Identifiable {
        let id = UUID()
        let item: MediaItem
        let image: UIImage?
        let player: AVPlayer?
    }

    private let photoSeconds = 8.0
    private let videoSeconds = 30.0

    var body: some View {
        ZStack {
            if let slide {
                SlideView(slide: slide).id(slide.id).transition(.opacity)
            } else {
                Welcome(name: party.state?.name ?? "Party", connected: party.state != nil, problem: party.problem)
            }
            VStack {
                Spacer()
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 16) {
                        if let guest = slide?.item.guest {
                            Text("by \(guest)").font(.system(size: 32, weight: .semibold)).shadow(radius: 8)
                        }
                        nowPlaying
                    }
                    Spacer()
                    if let link = party.state?.joinUrl {
                        VStack(spacing: 12) {
                            QRCode(text: link).frame(width: 190, height: 190)
                            Text("Add photos & music").font(.system(size: 23, weight: .semibold)).foregroundStyle(.black)
                        }
                        .padding(18)
                        .background(.white, in: .rect(cornerRadius: 24))
                    }
                }
            }
        }
        .task { await loop() }
    }

    @ViewBuilder private var nowPlaying: some View {
        if let song = music.nowPlaying {
            HStack(spacing: 20) {
                AsyncImage(url: song.artwork) { $0.resizable() } placeholder: { Color.white.opacity(0.1) }
                    .frame(width: 96, height: 96).clipShape(.rect(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 4) {
                    Text(song.title).font(.system(size: 31, weight: .bold))
                    Text(song.guest.map { "\(song.artist) · picked by \($0)" } ?? song.artist)
                        .font(.system(size: 25)).foregroundStyle(.white.opacity(0.75))
                }
                .lineLimit(1).frame(maxWidth: 700, alignment: .leading).fixedSize(horizontal: true, vertical: false)
            }
            .padding(16)
            .background(night.opacity(0.75), in: .rect(cornerRadius: 24))
        } else if let problem = music.problem {
            Text(problem).font(.system(size: 24)).foregroundStyle(.white.opacity(0.6))
        }
    }

    private func loop() async {
        while !Task.isCancelled {
            guard let item = party.nextItem() else {
                if party.state != nil { slide = nil }
                try? await Task.sleep(for: .seconds(1))
                continue
            }
            guard let next = await load(item) else {
                try? await Task.sleep(for: .seconds(1))
                continue
            }
            if Task.isCancelled { return }
            withAnimation(.easeInOut(duration: 1)) { slide = next }
            next.player?.play()
            await wait(for: next)
            next.player?.pause()
        }
    }

    private func wait(for slide: Slide) async {
        guard let player = slide.player, let clip = player.currentItem else {
            try? await Task.sleep(for: .seconds(photoSeconds))
            return
        }
        let deadline = Date.now.addingTimeInterval(videoSeconds)
        while !Task.isCancelled, Date.now < deadline, clip.status != .failed {
            if clip.duration.isNumeric, player.currentTime() >= clip.duration { return }
            try? await Task.sleep(for: .milliseconds(200))
        }
    }

    /// Loads before showing, so guests never watch a spinner.
    private func load(_ item: MediaItem) async -> Slide? {
        if item.isVideo {
            let clip = AVPlayerItem(url: item.url)
            let player = AVPlayer(playerItem: clip)
            player.isMuted = true
            player.preventsDisplaySleepDuringVideoPlayback = true
            for _ in 0..<75 where clip.status == .unknown {
                try? await Task.sleep(for: .milliseconds(200))
            }
            return clip.status == .readyToPlay ? Slide(item: item, image: nil, player: player) : nil
        }
        let request = URLRequest(url: item.url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 15)
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let image = await UIImage(data: data)?.byPreparingForDisplay() else { return nil }
        return Slide(item: item, image: image, player: nil)
    }
}

private struct SlideView: View {
    let slide: Slideshow.Slide
    @State private var zoomed = false

    var body: some View {
        ZStack {
            if let image = slide.image {
                Color.clear
                    .overlay { Image(uiImage: image).resizable().scaledToFill().blur(radius: 60).opacity(0.45) }
                    .clipped()
                Image(uiImage: image).resizable().scaledToFit()
                    .scaleEffect(zoomed ? 1.05 : 1)
                    .animation(.linear(duration: 10), value: zoomed)
            } else if let player = slide.player {
                VideoLayer(player: player)
            }
        }
        .ignoresSafeArea()
        .onAppear { zoomed = true }
    }
}

private struct VideoLayer: UIViewRepresentable {
    let player: AVPlayer
    final class PlayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
    }
    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView()
        (view.layer as! AVPlayerLayer).player = player
        return view
    }
    func updateUIView(_ view: PlayerView, context: Context) {}
}

private struct Welcome: View {
    let name: String
    let connected: Bool
    let problem: String?
    var body: some View {
        VStack(spacing: 20) {
            Text(name).font(.system(size: 130, weight: .heavy, design: .rounded)).foregroundStyle(gold)
            Text(connected ? "Scan the code and share the first photo" : problem ?? "Connecting…")
                .font(.system(size: connected ? 44 : 36)).foregroundStyle(.white.opacity(0.8))
                .multilineTextAlignment(.center).frame(maxWidth: 1300)
        }
    }
}
