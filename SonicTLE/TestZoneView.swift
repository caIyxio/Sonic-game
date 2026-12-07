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
    @State private var rollJumpLocked = false
    @State private var animationTick = 0
    @State private var frameClock = 0
    @State private var previousAnimation = "idle"

    private enum Physics {
        // Sonic 1-style Genesis constants, in pixels per frame at 60 Hz.
        static let groundAcceleration: CGFloat = 12.0 / 256.0
        static let groundDeceleration: CGFloat = 128.0 / 256.0
        static let groundFriction: CGFloat = 12.0 / 256.0
        static let topSpeed: CGFloat = 6.0
        static let airAcceleration: CGFloat = 24.0 / 256.0
        static let jumpForce: CGFloat = 6.5
        static let gravity: CGFloat = 56.0 / 256.0
        static let jumpReleaseCap: CGFloat = 4.0
        static let rollFriction: CGFloat = 6.0 / 256.0
        static let rollDeceleration: CGFloat = 32.0 / 256.0
        static let rollThreshold: CGFloat = 0.5
        static let rollSpeedCap: CGFloat = 16.0
    }

    private let timer = Timer.publish(every: 1.0 / 60.0, on: .main, in: .common).autoconnect()
    private let idleFrames: [UIImage]
    private let walkFrames: [UIImage]
    private let runFrames: [UIImage]
    private let dashFrames: [UIImage]
    private let peeloutFrames: [UIImage]
    private let jumpFrames: [UIImage]
    private let crouchFrames: [UIImage]
    private let rollFrames: [UIImage]

    private var isDownHeld: Bool { joystick.height > 0.32 && jumpHeight <= 0 }
    private var isRolling: Bool { isDownHeld && abs(horizontalSpeed) >= Physics.rollThreshold }
    private var isCrouching: Bool { isDownHeld && !isRolling }

    private var currentFrames: [UIImage] {
        if jumpHeight > 0 { return jumpFrames }
        if isRolling { return rollFrames }
        if isCrouching { return crouchFrames }
        if abs(horizontalSpeed) > 5.2 { return dashFrames }
        if abs(horizontalSpeed) > 2.8 { return runFrames }
        if abs(horizontalSpeed) > 0.15 { return walkFrames }
        return idleFrames
    }

    private var currentFPS: Int {
        if jumpHeight > 0 { return 12 }
        if isRolling { return 18 }
        if isCrouching { return 7 }
        if abs(horizontalSpeed) > 5.2 { return 18 }
        if abs(horizontalSpeed) > 2.8 { return 16 }
        if abs(horizontalSpeed) > 0.15 { return 12 }
        return 1
    }

    init() {
        let path = Bundle.main.path(forResource: "Sonic", ofType: "png")
        let atlas = path.flatMap { UIImage(contentsOfFile: $0) }

        func cellFrames(rowY: Int, columns: [Int], height: Int = 45) -> [UIImage] {
            guard let cg = atlas?.cgImage else { return [] }
            return columns.compactMap { column in
                let rect = CGRect(x: column * 49, y: rowY, width: 49, height: height)
                guard let cropped = cg.cropping(to: rect) else { return nil }
                let keyed = Self.removingGreenKey(from: cropped)
                return Self.pixelCanvas(for: keyed, sourceWidth: 49, sourceHeight: height)
            }
        }

        func rawRollFrames() -> [UIImage] {
            guard let cg = atlas?.cgImage else { return [] }
            // Preserve the already-approved in-game roll sequence exactly.
            return (4..<20).compactMap { index in
                let rect = CGRect(x: index * 49, y: 264, width: 49, height: 49)
                guard let cropped = cg.cropping(to: rect) else { return nil }
                return Self.removingGreenKey(from: cropped)
            }
        }

        // All coordinates are 49px atlas columns, checked against the labels in Sonic.png.
        // Rows are cropped below their label bands so text can never enter a sprite.
        idleFrames = cellFrames(rowY: 15, columns: Array(0..<17), height: 49)
        walkFrames = cellFrames(rowY: 85, columns: Array(0..<12))
        // The actual Run strip begins at column 10 of the row labelled Run.
        runFrames = cellFrames(rowY: 220, columns: Array(10..<18))
        // Dash is the actual top-speed strip, separate from normal Run and Peelout.
        dashFrames = cellFrames(rowY: 220, columns: Array(18..<24))
        // Peelout is its own four-frame strip, separate from the Run and Dash rows.
        peeloutFrames = cellFrames(rowY: 280, columns: Array(0..<4), height: 40)
        // The Jump strip alternates spin-effect orbs and curled Sonic poses.
        // Use only the eight Sonic poses, not the decorative blue orb cells.
        jumpFrames = cellFrames(rowY: 280, columns: [6, 7, 10, 11, 14, 15, 18, 19], height: 40)
        // Crouch is on the Walk row, at the far-right end of the sheet.
        crouchFrames = cellFrames(rowY: 85, columns: Array(20..<25))
        // Keep the previously approved roll crop unchanged.
        rollFrames = rawRollFrames()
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
                        .interpolation(.none)
                        .position(
                            x: (size.width * 0.42).rounded(),
                            y: (groundY - 2.5 - jumpHeight).rounded()
                        )
                        .transaction { $0.animation = nil }
                        .scaleEffect(x: horizontalSpeed < -0.05 ? -1 : 1, y: 1)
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
                        Text(String(format: "SPEED  %.2f", abs(horizontalSpeed)))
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
                        if jumpHeight <= 0 && verticalSpeed <= 0 {
                            rollJumpLocked = isRolling
                            verticalSpeed = Physics.jumpForce
                        }
                    }
                }
                .onEnded { _ in jumpPressed = false }
        )
    }

    private func updateGame() {
        let airborne = jumpHeight > 0 || verticalSpeed > 0
        let horizontalInput = abs(joystick.width) > 0.12 ? joystick.width : 0

        if !airborne {
            if isRolling {
                // Rolling cannot accelerate; it only loses speed through roll friction.
                if horizontalInput != 0 && horizontalInput * horizontalSpeed < 0 {
                    horizontalSpeed = Self.moveToward(horizontalSpeed, 0, by: Physics.rollDeceleration)
                } else {
                    horizontalSpeed = Self.moveToward(horizontalSpeed, 0, by: Physics.rollFriction)
                }
                horizontalSpeed = max(-Physics.rollSpeedCap, min(Physics.rollSpeedCap, horizontalSpeed))
                if abs(horizontalSpeed) < Physics.rollThreshold {
                    horizontalSpeed = 0
                }
            } else if horizontalInput == 0 {
                // Genesis ground friction: coast down smoothly instead of snapping to zero.
                horizontalSpeed = Self.moveToward(horizontalSpeed, 0, by: Physics.groundFriction)
            } else if horizontalSpeed != 0 && horizontalInput * horizontalSpeed < 0 {
                let nextSpeed = horizontalSpeed + (horizontalInput > 0 ? Physics.groundDeceleration : -Physics.groundDeceleration)
                if horizontalSpeed > 0 && nextSpeed <= 0 {
                    horizontalSpeed = -Physics.groundDeceleration
                } else if horizontalSpeed < 0 && nextSpeed >= 0 {
                    horizontalSpeed = Physics.groundDeceleration
                } else {
                    horizontalSpeed = nextSpeed
                }
            } else if abs(horizontalSpeed) < Physics.topSpeed {
                horizontalSpeed += horizontalInput * Physics.groundAcceleration
                horizontalSpeed = max(-Physics.topSpeed, min(Physics.topSpeed, horizontalSpeed))
            }
        } else {
            if !rollJumpLocked && horizontalInput != 0 {
                horizontalSpeed += horizontalInput * Physics.airAcceleration
                horizontalSpeed = max(-Physics.rollSpeedCap, min(Physics.rollSpeedCap, horizontalSpeed))
            }
            if !jumpPressed && verticalSpeed > Physics.jumpReleaseCap {
                verticalSpeed = Physics.jumpReleaseCap
            }
            jumpHeight += verticalSpeed
            verticalSpeed -= Physics.gravity
            if jumpHeight <= 0 {
                jumpHeight = 0
                verticalSpeed = 0
                rollJumpLocked = false
            }
        }

        worldPosition += horizontalSpeed

        let animationName = jumpHeight > 0 ? "jump" : (isRolling ? "roll" : (isCrouching ? "crouch" : (abs(horizontalSpeed) > 5.2 ? "dash" : (abs(horizontalSpeed) > 2.8 ? "run" : (abs(horizontalSpeed) > 0.15 ? "walk" : "idle")))))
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

    private static func moveToward(_ value: CGFloat, _ target: CGFloat, by amount: CGFloat) -> CGFloat {
        if value > target { return max(target, value - amount) }
        return min(target, value + amount)
    }

    private static func pixelCanvas(for image: UIImage, sourceWidth: Int, sourceHeight: Int) -> UIImage? {
        guard let source = image.cgImage,
              let context = CGContext(
                data: nil,
                width: 49,
                height: 49,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return nil }
        context.clear(CGRect(x: 0, y: 0, width: 49, height: 49))
        context.interpolationQuality = .none
        context.setShouldAntialias(false)
        let x = (49 - sourceWidth) / 2
        let y = 49 - sourceHeight
        context.draw(source, in: CGRect(x: x, y: y, width: sourceWidth, height: sourceHeight))
        guard let result = context.makeImage() else { return nil }
        return UIImage(cgImage: result, scale: 1, orientation: .up)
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
            return UIImage(cgImage: image, scale: 1, orientation: .up)
        }
        context.interpolationQuality = .none
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        for offset in stride(from: 0, to: pixels.count, by: 4) {
            let red = Int(pixels[offset])
            let green = Int(pixels[offset + 1])
            let blue = Int(pixels[offset + 2])
            let isAtlasGreen =
                (red == 0 && green == 138 && blue == 0) ||
                (red == 0 && green == 170 && blue == 0) ||
                (red == 0 && green == 240 && blue == 0)
            if isAtlasGreen {
                pixels[offset] = 0
                pixels[offset + 1] = 0
                pixels[offset + 2] = 0
                pixels[offset + 3] = 0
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
            return UIImage(cgImage: image, scale: 1, orientation: .up)
        }
        return UIImage(cgImage: keyed, scale: 1, orientation: .up)
    }
}
