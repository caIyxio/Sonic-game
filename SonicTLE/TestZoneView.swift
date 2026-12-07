import SwiftUI
import Combine
import UIKit

struct TestZoneView: View {
    @State private var joystick = CGSize.zero
    @State private var horizontalSpeed: CGFloat = 0
    @State private var worldPosition: CGFloat = 0
    @State private var jumpHeight: CGFloat = 0
    @State private var verticalSpeed: CGFloat = 0
    @State private var jumpPressed = false
    @State private var animationTick = 0
    @State private var frameClock = 0
    @State private var previousAnimation = "idle"

    private let timer = Timer.publish(every: 1.0 / 60.0, on: .main, in: .common).autoconnect()
    private let idleFrames: [UIImage]
    private let walkFrames: [UIImage]
    private let runFrames: [UIImage]
    private let jumpFrames: [UIImage]
    private let rollFrames: [UIImage]
    private let peeloutFrames: [UIImage]

    private var isRolling: Bool { joystick.height > 0.32 }
    private var currentFrames: [UIImage] {
        if jumpHeight > 0 { return jumpFrames }
        if isRolling { return rollFrames }
        if abs(horizontalSpeed) > 2.8 { return runFrames }
        if abs(horizontalSpeed) > 0.2 { return walkFrames }
        return idleFrames
    }

    private var currentFPS: Int {
        if jumpHeight > 0 { return 12 }
        if isRolling { return 18 }
        if abs(horizontalSpeed) > 2.8 { return 16 }
        if abs(horizontalSpeed) > 0.2 { return 12 }
        return 1
    }

    init() {
        let path = Bundle.main.path(forResource: "Sonic", ofType: "png")
        let atlas = path.flatMap { UIImage(contentsOfFile: $0) }
        func frames(_ positions: [(Int, Int)]) -> [UIImage] {
            guard let cg = atlas?.cgImage else { return [] }
            return positions.compactMap { x, y in
                let rect = CGRect(x: x, y: y, width: 49, height: 49)
                guard let cropped = cg.cropping(to: rect) else { return nil }
                return Self.removingGreenKey(from: cropped)
            }
        }
        // Atlas rows are irregularly spaced vertically; these coordinates follow the labels in the supplied sheet.
        idleFrames = frames((0..<4).map { ($0 * 49, 0) })
        walkFrames = frames((0..<10).map { ($0 * 49, 66) })
        runFrames = frames((10..<18).map { ($0 * 49, 198) })
        peeloutFrames = frames((0..<4).map { ($0 * 49, 264) })
        jumpFrames = frames((4..<20).map { ($0 * 49, 264) })
        // Rolling uses the curled-ball jump frames, not the dedicated SpinDash row.
        rollFrames = frames((4..<20).map { ($0 * 49, 264) })
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let groundY = size.height * 0.77
            ZStack {
                Color(red: 0.48, green: 0.78, blue: 0.96)

                Canvas { context, canvasSize in
                    let ground = CGRect(x: 0, y: groundY + 22, width: canvasSize.width, height: canvasSize.height - groundY)
                    context.fill(Path(ground), with: .color(Color(red: 0.18, green: 0.58, blue: 0.22)))
                    var top = Path()
                    top.move(to: CGPoint(x: 0, y: groundY + 22))
                    top.addLine(to: CGPoint(x: canvasSize.width, y: groundY + 22))
                    context.stroke(top, with: .color(Color(red: 0.08, green: 0.32, blue: 0.12)), lineWidth: 4)

                    let spacing: CGFloat = 100
                    let phase = worldPosition.truncatingRemainder(dividingBy: spacing)
                    for index in -2...Int(canvasSize.width / spacing) + 2 {
                        let x = CGFloat(index) * spacing - phase
                        var line = Path()
                        line.move(to: CGPoint(x: x, y: groundY + 24))
                        line.addLine(to: CGPoint(x: x, y: canvasSize.height))
                        context.stroke(line, with: .color(Color.white.opacity(0.12)), lineWidth: 1)
                    }
                }

                if let sprite = displayedSprite {
                    Image(uiImage: sprite)
                        .resizable()
                        .interpolation(.none)
                        .frame(width: isRolling ? 82 : 88, height: isRolling ? 82 : 88)
                        .scaleEffect(x: horizontalSpeed < -0.15 ? -1 : 1, y: 1)
                        .position(x: size.width * 0.42, y: groundY - (isRolling ? 19 : 27) - jumpHeight)
                } else {
                    Text("Sonic.png not found")
                        .foregroundColor(.white)
                        .position(x: size.width * 0.42, y: groundY - 40)
                }

                VStack {
                    HStack {
                        Text("TEST ZONE")
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .tracking(2)
                        Spacer()
                        Text(String(format: "SPEED  %.1f", abs(horizontalSpeed)))
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 22)
                    .padding(.top, 14)
                    Spacer()
                    HStack(alignment: .bottom) {
                        joystickControl
                        Spacer()
                        jumpControl
                    }
                    .padding(.horizontal, 28)
                    .padding(.bottom, 22)
                }
            }
            .frame(width: size.width, height: size.height)
            .ignoresSafeArea()
            .onReceive(timer) { _ in updateGame() }
        }
        .ignoresSafeArea()
    }

    private var displayedSprite: UIImage? {
        guard !currentFrames.isEmpty else { return nil }
        return currentFrames[animationTick % currentFrames.count]
    }

    private var joystickControl: some View {
        ZStack {
            Circle().fill(Color.black.opacity(0.24))
            Circle().stroke(Color.white.opacity(0.55), lineWidth: 2)
            Circle()
                .fill(Color.white.opacity(0.82))
                .frame(width: 58, height: 58)
                .overlay(Circle().stroke(Color.black.opacity(0.15), lineWidth: 1))
                .offset(x: joystick.width * 43, y: joystick.height * 43)
        }
        .frame(width: 142, height: 142)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let x = (value.location.x - 71) / 48
                    let y = (value.location.y - 71) / 48
                    let length = max(1, sqrt(x * x + y * y))
                    joystick = CGSize(width: max(-1, min(1, x / length)), height: max(-1, min(1, y / length)))
                }
                .onEnded { _ in joystick = .zero }
        )
    }

    private var jumpControl: some View {
        ZStack {
            Circle().fill(Color(red: 0.12, green: 0.38, blue: 0.95))
            Circle().stroke(Color.white.opacity(0.85), lineWidth: 3)
            Image(systemName: "arrow.up")
                .font(.system(size: 38, weight: .black))
                .foregroundColor(.white)
        }
        .frame(width: 112, height: 112)
        .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !jumpPressed {
                        jumpPressed = true
                        if jumpHeight <= 0 {
                            verticalSpeed = 11
                        }
                    }
                }
                .onEnded { _ in jumpPressed = false }
        )
    }

    private func updateGame() {
        let acceleration: CGFloat = isRolling ? 0.12 : 0.18
        if abs(joystick.width) > 0.08 {
            horizontalSpeed += joystick.width * acceleration
        } else {
            horizontalSpeed *= 0.985
        }
        let topSpeed: CGFloat = isRolling ? 13.5 : 12.0
        horizontalSpeed = max(-topSpeed, min(topSpeed, horizontalSpeed))

        if isRolling && jumpHeight > 0 {
            jumpHeight = 0
            verticalSpeed = 0
        }
        worldPosition += horizontalSpeed

        if jumpHeight > 0 || verticalSpeed > 0 {
            jumpHeight += verticalSpeed
            verticalSpeed -= 0.48
            if jumpHeight <= 0 {
                jumpHeight = 0
                verticalSpeed = 0
            }
        }

        let animationName = jumpHeight > 0 ? "jump" : (isRolling ? "roll" : (abs(horizontalSpeed) > 8.5 ? "peelout" : (abs(horizontalSpeed) > 3.0 ? "run" : (abs(horizontalSpeed) > 0.2 ? "walk" : "idle"))))
        if animationName != previousAnimation {
            previousAnimation = animationName
            animationTick = 0
            frameClock = 0
        }
        frameClock += 1
        let interval = max(1, 60 / max(1, currentFPS))
        if frameClock >= interval {
            frameClock = 0
            animationTick += 1
        }
    }

    private static func removingGreenKey(from image: CGImage) -> UIImage {
        let width = image.width
        let height = image.height
        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 0, count: height * bytesPerRow)
        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ) else {
            return UIImage(cgImage: image)
        }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        for offset in stride(from: 0, to: pixels.count, by: 4) {
            let red = Int(pixels[offset])
            let green = Int(pixels[offset + 1])
            let blue = Int(pixels[offset + 2])
            if green > 65 && green > red * 13 / 10 && green > blue * 12 / 10 {
                pixels[offset + 3] = 0
                pixels[offset] = 0
                pixels[offset + 1] = 0
                pixels[offset + 2] = 0
            }
        }
        guard let keyed = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        )?.makeImage() else {
            return UIImage(cgImage: image)
        }
        return UIImage(cgImage: keyed)
    }
}
