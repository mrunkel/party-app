import Foundation
import Observation

struct MediaItem: Codable, Identifiable, Equatable {
    let id: Int
    let type: String
    let url: URL
    let guest: String?
    var isVideo: Bool { type == "video" }
}

struct QueuedSong: Codable, Identifiable, Equatable {
    let id: Int
    let appleId: String
    let title: String
    let artist: String
    let artwork: URL?
    let guest: String?
    let status: String
}

struct PartyState: Codable {
    let now: Double
    let midnight: Double
    let name: String
    let joinUrl: String
    let fallbackPlaylist: String?
    let media: [MediaItem]
    let songs: [QueuedSong]
}

/// Polls the website and picks which photo comes next.
@MainActor @Observable
final class PartyStore {
    private(set) var state: PartyState?
    private(set) var online = false
    /// Why the website cannot be reached, in words for the screen.
    private(set) var problem: String?
    private(set) var midnight: Date

    /// Uploads that arrived while running. Each is shown once, ahead of the random mix.
    @ObservationIgnored private var fresh: [MediaItem] = []
    @ObservationIgnored private var bag: [Int] = []
    @ObservationIgnored private var newestSeen: Int?
    @ObservationIgnored private var lastShown: Int?
    @ObservationIgnored private var clockOffset: TimeInterval = 0
    @ObservationIgnored private var rehearsal = false

    private static let base = URL(string: Bundle.main.object(forInfoDictionaryKey: "PartyServerURL") as? String ?? "")
    private static let address = base?.absoluteString ?? "the website"
    private static let token = Bundle.main.object(forInfoDictionaryKey: "PartyTVToken") as? String ?? ""

    init() {
        // Works without the server: start from the last known time, else the next 1 January here.
        let saved = UserDefaults.standard.double(forKey: "savedMidnight")
        let nextYear = Calendar.current.nextDate(after: .now, matching: DateComponents(month: 1, day: 1, hour: 0, minute: 0, second: 0), matchingPolicy: .nextTime)
        midnight = saved > 0 ? Date(timeIntervalSince1970: saved) : (nextYear ?? .distantFuture)

        // Rehearsal: launch with "-midnightIn 330" to see the whole show.
        let seconds = UserDefaults.standard.double(forKey: "midnightIn")
        if seconds > 0 {
            midnight = Date.now.addingTimeInterval(seconds)
            rehearsal = true
        }
    }

    func secondsLeft(at date: Date) -> TimeInterval {
        midnight.timeIntervalSince(date) - (rehearsal ? 0 : clockOffset)
    }

    func run() async {
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(for: .seconds(3))
        }
    }

    func refresh() async {
        guard let request = Self.request("api/tv/state") else { return }
        let sent = Date.now
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard status == 200 else {
                online = false
                problem = status == 403
                    ? "\(Self.address) refused this TV. PARTY_TV_TOKEN must be the same in the app and on the site."
                    : "\(Self.address) answered with error \(status)."
                return
            }
            let new = try JSONDecoder().decode(PartyState.self, from: data)
            let received = Date.now
            // A slow answer says little about the time, so only quick ones set the clock.
            if received.timeIntervalSince(sent) < 2 {
                let middle = sent.addingTimeInterval(received.timeIntervalSince(sent) / 2)
                clockOffset = new.now / 1000 - middle.timeIntervalSince1970
            }
            if !rehearsal {
                let when = Date(timeIntervalSince1970: new.midnight / 1000)
                if when != midnight { midnight = when }
                UserDefaults.standard.set(when.timeIntervalSince1970, forKey: "savedMidnight")
            }
            if let seen = newestSeen {
                fresh += new.media.filter { $0.id > seen }.sorted { $0.id < $1.id }
            }
            newestSeen = max(newestSeen ?? 0, new.media.map(\.id).max() ?? 0)
            state = new
            online = true
            problem = nil
        } catch {
            online = false
            problem = "Can't reach \(Self.address). \(error.localizedDescription)"
        }
    }

    /// Newest unseen upload first, otherwise a shuffled pass through everything.
    func nextItem() -> MediaItem? {
        guard let media = state?.media, !media.isEmpty else { return nil }
        let live = Dictionary(uniqueKeysWithValues: media.map { ($0.id, $0) })
        while let item = fresh.popLast() {
            if live[item.id] != nil {
                bag.removeAll { $0 == item.id }
                lastShown = item.id
                return item
            }
        }
        bag.removeAll { live[$0] == nil }
        if bag.isEmpty {
            bag = live.keys.shuffled()
            if bag.count > 1, bag.last == lastShown { bag.swapAt(0, bag.count - 1) }
        }
        lastShown = bag.popLast()
        return lastShown.flatMap { live[$0] }
    }

    func report(_ song: Int, _ status: String) async {
        guard var request = Self.request("api/tv/songs/\(song)") else { return }
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONEncoder().encode(["status": status])
        _ = try? await URLSession.shared.data(for: request)
    }

    private static func request(_ path: String) -> URLRequest? {
        guard let base else { return nil }
        var request = URLRequest(url: base.appending(path: path), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }
}
