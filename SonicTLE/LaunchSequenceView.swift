import SwiftUI
import AVFoundation

struct LaunchSequenceView: View {
    @State private var logoVisible = false
    @State private var backgroundVisible = false
    @State private var tintStrength: CGFloat = 0
    @State private var segaPlayer: AVAudioPlayer?
    @State private var titlePlayer: AVAudioPlayer?

    private let genesisBlue = Color(red: 0.015, green: 0.035, blue: 0.20)

    private var segaImage: UIImage? {
        guard let url = Bundle.main.url(forResource: "Sega", withExtension: "png") else {
            return nil
        }
        return UIImage(contentsOfFile: url.path)
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black
                genesisBlue.opacity(backgroundVisible ? 1 : 0)

                if let segaImage {
                    Image(uiImage: segaImage)
                        .resizable()
                        .scaledToFit()
                        .frame(
                            maxWidth: geometry.size.width * 0.82,
                            maxHeight: geometry.size.height * 0.42
                        )
                        // Red and green return after blue during the palette fade.
                        .colorMultiply(Color(
                            red: tintStrength,
                            green: tintStrength,
                            blue: 1
                        ))
                        .opacity(logoVisible ? 1 : 0)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .ignoresSafeArea()
        }
        .ignoresSafeArea()
        .background(Color.black)
        .onAppear(perform: beginLaunchSequence)
    }

    private func beginLaunchSequence() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
            backgroundVisible = true
            logoVisible = true
            tintStrength = 0

            withAnimation(.easeInOut(duration: 0.3)) {
                tintStrength = 1
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                playSegaSound()
            }
        }
    }

    private func playSegaSound() {
        guard let url = Bundle.main.url(forResource: "sega", withExtension: "mp3"),
              let player = try? AVAudioPlayer(contentsOf: url) else {
            fadeToBlackAndPlayTitle()
            return
        }

        segaPlayer = player
        player.prepareToPlay()
        player.play()

        DispatchQueue.main.asyncAfter(deadline: .now() + player.duration + 2.0) {
            fadeToBlackAndPlayTitle()
        }
    }

    private func fadeToBlackAndPlayTitle() {
        // Fade red and green first, leaving a distinctly blue image briefly.
        withAnimation(.easeInOut(duration: 0.2)) {
            tintStrength = 0
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            withAnimation(.easeInOut(duration: 0.1)) {
                logoVisible = false
                backgroundVisible = false
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) {
            guard let url = Bundle.main.url(forResource: "Title", withExtension: "mp3"),
                  let player = try? AVAudioPlayer(contentsOf: url) else {
                return
            }

            titlePlayer = player
            player.prepareToPlay()
            player.play()
        }
    }
}
