import Foundation
import MusicKit
import Observation

/// Plays the guest queue one song at a time, and filler while nobody has asked for anything.
@MainActor @Observable
final class MusicController {
    struct NowPlaying: Equatable {
        let title: String
        let artist: String
        let artwork: URL?
        let guest: String?
    }

    private(set) var nowPlaying: NowPlaying?
    private(set) var problem: String?

    @ObservationIgnored private let player = ApplicationMusicPlayer.shared
    @ObservationIgnored private var current: Int?
    @ObservationIgnored private var finished: Set<Int> = []
    @ObservationIgnored private var history: [Song] = []
    @ObservationIgnored private var filler: [Song] = []
    @ObservationIgnored private var fillerSource: String?
    @ObservationIgnored private var active = false
    @ObservationIgnored private var heardIt = false
    @ObservationIgnored private var startedAt = Date.distantPast

    func run(party: PartyStore) async {
        #if targetEnvironment(simulator)
        problem = "Music needs a real Apple TV"
        #else
        guard await MusicAuthorization.request() == .authorized else {
            problem = "Allow Apple Music in Settings"
            return
        }
        while !Task.isCancelled {
            await step(party)
            try? await Task.sleep(for: .seconds(1))
        }
        #endif
    }

    private func step(_ party: PartyStore) async {
        guard let state = party.state else { return }

        if active {
            let skipped = current.map { id in party.online && Date.now.timeIntervalSince(startedAt) > 8 && !state.songs.contains { $0.id == id } } ?? false
            if !skipped && !songEnded() { return }
            if let id = current {
                finished.insert(id)
                await party.report(id, "played")
            }
            active = false
            current = nil
        }

        if let next = state.songs.first(where: { !finished.contains($0.id) }) {
            await play(request: next, party)
        } else {
            await playFiller(state.fallbackPlaylist)
        }
    }

    /// The player stops and rewinds after its last song. A pause from the remote keeps its position.
    private func songEnded() -> Bool {
        if player.state.playbackStatus == .playing {
            if player.playbackTime > 1 { heardIt = true }
            return false
        }
        if heardIt { return player.playbackTime < 1 || player.queue.currentEntry == nil }
        // Never started: give up after a while, so one bad song cannot silence the party.
        return Date.now.timeIntervalSince(startedAt) > 20
    }

    private func play(request: QueuedSong, _ party: PartyStore) async {
        do {
            let lookup = MusicCatalogResourceRequest<Song>(matching: \.id, equalTo: MusicItemID(request.appleId))
            guard let song = try await lookup.response().items.first else {
                finished.insert(request.id)
                await party.report(request.id, "played")
                return
            }
            try await start(song)
            current = request.id
            history.append(song)
            nowPlaying = NowPlaying(title: request.title, artist: request.artist, artwork: request.artwork, guest: request.guest)
            await party.report(request.id, "playing")
        } catch {
            await failed(error)
        }
    }

    private func playFiller(_ playlist: String?) async {
        do {
            if let playlist, !playlist.isEmpty, fillerSource != playlist {
                let lookup = MusicCatalogResourceRequest<Playlist>(matching: \.id, equalTo: MusicItemID(playlist))
                let tracks = try await lookup.response().items.first?.with([.tracks]).tracks ?? []
                filler = tracks.compactMap { if case .song(let song) = $0 { song } else { nil } }.shuffled()
                fillerSource = playlist
            }
            let pool = filler.isEmpty ? history : filler
            guard let song = pool.randomElement() else { nowPlaying = nil; return }
            try await start(song)
            nowPlaying = NowPlaying(title: song.title, artist: song.artistName, artwork: song.artwork?.url(width: 300, height: 300), guest: nil)
        } catch {
            await failed(error)
        }
    }

    private func start(_ song: Song) async throws {
        player.queue = [song]
        player.state.repeatMode = MusicPlayer.RepeatMode.none
        try await player.play()
        problem = nil
        active = true
        heardIt = false
        startedAt = .now
    }

    private func failed(_ error: Error) async {
        nowPlaying = nil
        let canPlay = (try? await MusicSubscription.current.canPlayCatalogContent) ?? true
        problem = canPlay ? "Music: \(error.localizedDescription)" : "This Apple TV has no Apple Music subscription"
        try? await Task.sleep(for: .seconds(5))
    }
}
