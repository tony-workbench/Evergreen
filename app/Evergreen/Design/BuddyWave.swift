import Foundation

/// The pine buddy's hello: the arm comes up, waves a few times and goes back down. Today and the tour draw it.
enum BuddyWave {
    /// Arm up, swinging, arm down.
    static let raiseTime = 0.3
    static let swingTime = 1.3
    static let greeting = raiseTime + swingTime + raiseTime
    /// Hand swings per second.
    static let swingRate = 2.0
    /// The end of the swing, over which it dies down.
    private static let fadeTime = 0.25

    /// How far the arm is up (0…1) and where the hand is in its swing (-1…1).
    static func arm(at time: TimeInterval) -> (raise: Double, wave: Double) {
        func easeOut(_ x: Double) -> Double { 1 - (1 - x) * (1 - x) }
        switch time {
        case ..<raiseTime:
            return (easeOut(time / raiseTime), 0)
        case ..<(raiseTime + swingTime):
            let swing = time - raiseTime
            // Fades the last swing back to center so the arm comes down cleanly.
            let fade = min(1, (swingTime - swing) / fadeTime)
            return (1, sin(swing * 2 * .pi * swingRate) * fade)
        case ..<greeting:
            return (1 - easeOut((time - raiseTime - swingTime) / raiseTime), 0)
        default:
            return (0, 0)
        }
    }
}
