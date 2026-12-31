import SpriteKit
import UIKit

/// Rockets climb, burst and fall. Runs until the view goes away.
final class FireworksScene: SKScene {
    private let colors: [UIColor] = [
        UIColor(red: 1, green: 0.8, blue: 0.3, alpha: 1), UIColor(red: 1, green: 0.3, blue: 0.45, alpha: 1),
        UIColor(red: 0.3, green: 0.8, blue: 1, alpha: 1), UIColor(red: 0.45, green: 1, blue: 0.5, alpha: 1),
        UIColor(red: 0.75, green: 0.45, blue: 1, alpha: 1), UIColor(red: 1, green: 0.55, blue: 0.2, alpha: 1),
    ]

    private static let spark: SKTexture = {
        let size = CGSize(width: 32, height: 32)
        return SKTexture(image: UIGraphicsImageRenderer(size: size).image { context in
            let stops = [UIColor.white.cgColor, UIColor.white.withAlphaComponent(0.35).cgColor, UIColor.white.withAlphaComponent(0).cgColor]
            guard let gradient = CGGradient(colorsSpace: nil, colors: stops as CFArray, locations: [0.2, 0.45, 1]) else { return }
            let center = CGPoint(x: 16, y: 16)
            context.cgContext.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: 16, options: [])
        })
    }()

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.03, green: 0.05, blue: 0.13, alpha: 1)
        scaleMode = .aspectFill
        removeAllChildren()
        removeAllActions()
        // A salvo at the stroke of midnight, then a steady show.
        for i in 0..<7 {
            run(.sequence([.wait(forDuration: Double(i) * 0.12), .run { [weak self] in self?.launch() }]))
        }
        run(.repeatForever(.sequence([.wait(forDuration: 0.42, withRange: 0.4), .run { [weak self] in self?.launch() }])))
    }

    private func launch() {
        let start = CGPoint(x: .random(in: size.width * 0.12...size.width * 0.88), y: -20)
        let end = CGPoint(x: start.x + .random(in: -140...140), y: .random(in: size.height * 0.5...size.height * 0.9))

        let rocket = SKSpriteNode(texture: Self.spark, size: CGSize(width: 18, height: 18))
        rocket.position = start
        rocket.blendMode = .add
        addChild(rocket)

        let trail = emitter(color: UIColor(red: 1, green: 0.85, blue: 0.55, alpha: 1))
        trail.targetNode = self
        trail.particleBirthRate = 90
        trail.particleLifetime = 0.5
        trail.particleSpeed = 20
        trail.particleScale = 0.3
        trail.particleAlphaSpeed = -2
        rocket.addChild(trail)

        let climb = SKAction.move(to: end, duration: .random(in: 0.9...1.3))
        climb.timingMode = .easeOut
        rocket.run(.sequence([climb, .run { [weak self] in self?.burst(at: end) }, .removeFromParent()]))
    }

    private func burst(at point: CGPoint) {
        let color = colors.randomElement()!
        let power = CGFloat.random(in: 0.8...1.25)
        // An outer shell and a paler core, so each burst looks round and full.
        for (tint, count, speed) in [(color, 190, 400 * power), (UIColor.white, 60, 190 * power)] {
            let shell = emitter(color: tint)
            shell.position = point
            shell.particleBirthRate = 6000
            shell.numParticlesToEmit = count
            shell.particleLifetime = 2.1
            shell.particleLifetimeRange = 0.8
            shell.particleSpeed = speed
            shell.particleSpeedRange = speed * 0.45
            shell.yAcceleration = -170
            shell.particleScale = 0.75
            shell.particleScaleRange = 0.3
            shell.particleScaleSpeed = -0.24
            shell.particleAlphaSpeed = -0.42
            addChild(shell)
            shell.run(.sequence([.wait(forDuration: 3), .removeFromParent()]))
        }
        let flash = SKSpriteNode(texture: Self.spark, size: CGSize(width: 520, height: 520))
        flash.position = point
        flash.color = color
        flash.colorBlendFactor = 0.6
        flash.blendMode = .add
        flash.alpha = 0.8
        addChild(flash)
        flash.run(.sequence([.fadeOut(withDuration: 0.35), .removeFromParent()]))
    }

    private func emitter(color: UIColor) -> SKEmitterNode {
        let node = SKEmitterNode()
        node.particleTexture = Self.spark
        node.particleColor = color
        node.particleColorBlendFactor = 1
        node.particleBlendMode = .add
        node.emissionAngleRange = .pi * 2
        return node
    }
}
