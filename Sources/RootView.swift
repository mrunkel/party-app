import CoreImage.CIFilterBuiltins
import SpriteKit
import SwiftUI

let gold = Color(red: 1, green: 0.82, blue: 0.45)
let night = Color(red: 0.03, green: 0.05, blue: 0.13)

struct RootView: View {
    @Environment(PartyStore.self) private var party
    /// How long the fireworks run before the photos come back.
    private let showLength: TimeInterval = 300

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { context in
            let left = party.secondsLeft(at: context.date)
            ZStack {
                night.ignoresSafeArea()
                if left <= 0 && left > -showLength {
                    FireworksShow().transition(.opacity)
                } else if left > 0 && left <= 60 {
                    FinalMinute(left: left).transition(.opacity)
                } else {
                    Slideshow().transition(.opacity)
                    if left > 60 && left <= 300 {
                        CornerCountdown(left: left)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    }
                }
            }
        }
    }
}

struct CornerCountdown: View {
    let left: TimeInterval
    var body: some View {
        let seconds = Int(left.rounded(.up))
        Text(String(format: "%d:%02d", seconds / 60, seconds % 60))
            .font(.system(size: 96, weight: .bold, design: .rounded).monospacedDigit())
            .foregroundStyle(gold)
            .padding(.horizontal, 44).padding(.vertical, 16)
            .background(night.opacity(0.75), in: .rect(cornerRadius: 32))
    }
}

struct FinalMinute: View {
    let left: TimeInterval
    var body: some View {
        let seconds = Int(left.rounded(.up))
        ZStack {
            Circle().stroke(.white.opacity(0.1), lineWidth: 26)
            Circle().trim(from: 0, to: left / 60)
                .stroke(gold, style: .init(lineWidth: 26, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(seconds)")
                .font(.system(size: seconds <= 10 ? 560 : 440, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(seconds <= 10 ? gold : .white)
                .contentTransition(.numericText(countsDown: true))
                .animation(.snappy(duration: 0.3), value: seconds)
        }
        .frame(width: 900, height: 900)
    }
}

struct FireworksShow: View {
    @State private var scene = FireworksScene(size: CGSize(width: 1920, height: 1080))
    @Environment(PartyStore.self) private var party
    var body: some View {
        // Half a year on is the new year in every time zone, also in a rehearsal.
        let year = Calendar.current.component(.year, from: party.midnight.addingTimeInterval(180 * 86400))
        ZStack {
            SpriteView(scene: scene).ignoresSafeArea()
            VStack(spacing: 0) {
                Text("Happy New Year").font(.system(size: 110, weight: .bold, design: .rounded)).foregroundStyle(.white)
                Text(String(year)).font(.system(size: 340, weight: .heavy, design: .rounded)).foregroundStyle(gold)
            }
            .shadow(color: .black.opacity(0.7), radius: 30)
        }
    }
}

struct QRCode: View {
    let text: String
    var body: some View {
        if let image = Self.image(text) {
            Image(uiImage: image).interpolation(.none).resizable().scaledToFit()
        }
    }

    private static func image(_ text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage, let image = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: image)
    }
}
