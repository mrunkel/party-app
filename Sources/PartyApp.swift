import AVFoundation
import SwiftUI

@main
struct PartyApp: App {
    @State private var party = PartyStore()
    @State private var music = MusicController()

    init() {
        // Ambient audio lets muted guest videos run without interrupting the music.
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
        UIApplication.shared.isIdleTimerDisabled = true
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(party)
                .environment(music)
                .task { await party.run() }
                .task { await music.run(party: party) }
                .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        }
    }
}
