import SwiftUI
import AVFoundation

struct LaunchSequenceView: View {
    @State private var logoVisible = false
    @State private var segaPlayer: AVAudioPlayer?
    @State private var titlePlayer: AVAudioPlayer?

    private let genesisBlue = Color(red: 5 / 255, green: 20 / 255, blue: 65 / 255)

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black
                genesisBlue
                    .opacity(logoVisible ? 1 : 0)

                Image("Sega")
                    .resizable()
                    .scaledToFit()
                    .frame(
                        maxWidth: geometry.size.width * 0.82,
                        maxHeight: geometry.size.height * 0.42
                    )
                    .shadow(color: Color.blue.opacity(logoVisible ? 0.95 : 0), radius: 9)
                    .shadow(color: Color.cyan.opacity(logoVisible ? 0.65 : 0), radius: 24)
                    .opacity(logoVisible ? 1 : 0)
            }
            .ignoresSafeArea()
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .ignoresSafeArea()
        .background(Color.black)
        .onAppear(perform: beginLaunchSequence)
    }

    private func beginLaunchSequence() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
            withAnimation(.easeInOut(duration: 0.3)) {
                logoVisible = true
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

        let delayAfterSound = player.duration + 2.0
        DispatchQueue.main.asyncAfter(deadline: .now() + delayAfterSound) {
            fadeToBlackAndPlayTitle()
        }
    }

    private func fadeToBlackAndPlayTitle() {
        withAnimation(.easeInOut(duration: 0.3)) {
            logoVisible = false
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) {
            guard let url = Bundle.main.url(forResource: "Title", withExtension: "mp3"),
                  let player = try? AVAudioPlayer(contentsOf: url) else {
                return
            }

            titlePlayer = player
            player.numberOfLoops = -1
            player.prepareToPlay()
            player.play()
        }
    }
}
