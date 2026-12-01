import KeyboardCore
import KeyboardStore
import UIKit

/// What the keyboard offers a feature built on it: the one way a feature (a `KeyboardExtension`) reaches the field, the
/// bar and the host app, so the keyboard knows no feature by name and a feature knows nothing else of the keyboard.
@MainActor protocol KeyboardSurface: AnyObject {
    var hasFullAccess: Bool { get }
    var settings: KeyboardSettings { get }
    /// The app you're typing in, as last looked up.
    var app: String? { get }
    /// The app you're typing in, looked up again first: for a tap, never for drawing.
    func currentApp() -> String?
    /// The apps you've typed in, newest knowledge the keyboard has.
    var knownApps: [String] { get }
    /// Whether the field keeps nothing, like a password's.
    var fieldIsPrivate: Bool { get }
    /// Who this keyboard is to the app, new each time it appears.
    var appearance: UInt64 { get }
    /// Hands `event` to the engine where you're typing (the app's field, or a chat's box), without drawing.
    func write(_ event: KeyboardEvent)
    /// A line in the bar until you tap it or a key, drawn at the next `redraw`.
    var notice: String? { get set }
    /// Shows how loud what's being recorded is, and for how long it's been recorded.
    func hear(_ level: Float, recorded: Double)
    func redraw()
    func closeMenu()
    func open(_ url: URL)
}

/// A feature of the keyboard, told of the keyboard's life through these and reaching it only through its
/// `KeyboardSurface`. Each has a page in the app and keeps its own data.
@MainActor protocol KeyboardExtension: AnyObject {
    /// The keyboard came on screen, its field and app known.
    func willAppear()
    /// The keys drew their first frame: time for work that would have slowed them.
    func drewFirstFrame()
    func fieldChanged(to field: String?)
    func hostLeft()
    func hostCameBack(in field: String?)
    func willDisappear()
    /// iOS is short of memory; this comes once per warning however many keyboards are alive.
    func memoryWarning()
    /// Another keyboard appeared, so this one stops listening to the app.
    func anotherAppeared()
}

extension KeyboardExtension {
    func willAppear() {}
    func drewFirstFrame() {}
    func fieldChanged(to field: String?) {}
    func hostLeft() {}
    func hostCameBack(in field: String?) {}
    func willDisappear() {}
    func memoryWarning() {}
    func anotherAppeared() {}
}
