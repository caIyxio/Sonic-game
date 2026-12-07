import SwiftUI
import AVFoundation

struct LaunchSequenceView: View {
    @State private var logoOpacity: CGFloat = 0
    @State private var backgroundOpacity: CGFloat = 0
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
                genesisBlue.opacity(backgroundOpacity)

                if let segaImage {
                    VStack(spacing: 8) {
                        Text("NOT AFFILIATED WITH:")
                            .font(.system(size: geometry.size.width * 0.014, weight: .semibold, design: .rounded))
                            .tracking(1.2)
                            .foregroundColor(.white)
                            .colorMultiply(Color(
                                red: tintStrength,
                                green: tintStrength,
                                blue: 1
                            ))

                        Image(uiImage: segaImage)
                            .resizable()
                            .scaledToFit()
                            .frame(width: geometry.size.width * 0.25)
                            .colorMultiply(Color(
                                red: tintStrength,
                                green: tintStrength,
                                blue: 1
                            ))
                    }
                    .opacity(logoOpacity)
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
            let levels: [CGFloat] = [0.2, 0.4, 0.6, 0.8, 1.0]

            for (index, level) in levels.enumerated() {
                DispatchQueue.main.asyncAfter(deadline: .now() + Double(index + 1) * 0.06) {
                    backgroundOpacity = level
                    logoOpacity = level
                    tintStrength = level

                    if index == levels.count - 1 {
                        playSegaSound()
                    }
                }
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
        let levels: [CGFloat] = [0.8, 0.6, 0.4, 0.2, 0.0]

        for (index, level) in levels.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(index + 1) * 0.1) {
                backgroundOpacity = level
                logoOpacity = level
                tintStrength = level
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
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
