import Foundation
import QuartzCore

/// The one clock of the simulation. The sun, the weather, the calendar and everything that moves in a
/// city or on a battlefield read it, so that all of them run at the speed that was picked, or stand still together.
final class SimClock {
    static let shared = SimClock()
    /// Simulated seconds since 00:00 UTC of day 1, and days of civil history, when last set.
    private var base = 0.0, civilBase = 0.0, stamp = CACurrentMediaTime()
    /// Simulated seconds for every real one; 0 while paused.
    private(set) var rate = 1.0
    /// False in the developer tools, where no world is running: the clock then runs on by itself.
    private(set) var driven = false

    private var ahead: Double { let t = max(0, CACurrentMediaTime() - stamp); return (driven ? min(t, 0.25) : t) * rate }
    var seconds: Double { base + ahead }
    /// Days of civil history, as people's birthdays and the history of the nations count them.
    var civilDay: Double { civilBase + ahead / 86400 }
    var paused: Bool { rate == 0 }

    /// Called by the running world after every step.
    func set(seconds s: Double, civil: Double, rate r: Double) { base = s; civilBase = civil; rate = r; stamp = CACurrentMediaTime(); driven = true }
    /// Developer tools: lets the free clock run at another speed.
    func run(at r: Double, civil: Double? = nil) { let (s, c) = (seconds, civil ?? civilDay); base = s; civilBase = c; rate = r; stamp = CACurrentMediaTime() }

    /// Above this nobody can follow a step or a wave any more: a frame shows many of them at once, as a long exposure does.
    static let blurred = 120.0
    /// Above this, days go by faster than the eye can take in light and dark: what is left is the light of the whole day.
    static let dayless = 2.0 * 86400
}
