import KeyboardCore
import KeyboardStore
import KeyboardUI
import UIKit

/// Voice typing, as a keyboard extension: the mic in the bar and the Record Key, dictation in place while the app keeps
/// the microphone on, and in the keyboard itself while it's off (`LocalDictation`), typing what's heard where you are.
@MainActor final class VoiceExtension: KeyboardExtension {
    private unowned let surface: KeyboardSurface
    /// The record button in the bottom row, where Settings › Layout › Record Key puts it in the globe's place.
    let button = MicButton()
    /// Dictation in the keyboard itself while the app's microphone is off: a tap on the mic hears and writes down what
    /// you say without the app ever coming to the front.
    private let local: LocalDictation
    private var dictation = Dictation.Status()
    private var micIsOn = false
    /// How much the app has recorded of the dictation it's making, in seconds.
    private(set) var recorded: Double = 0
    private var observers: [Int32] = []
    private var superseded = false

    init(surface: KeyboardSurface, host: UIView) {
        self.surface = surface
        local = LocalDictation(host: host)
        local.onLevel = { [weak self] level, recorded in
            guard let self else { return }
            self.recorded = recorded
            self.surface.hear(level, recorded: recorded)
            button.hear(level)
        }
        local.onWritten = { [weak self] text, plain, id in
            guard let self else { return }
            if self.superseded {
                KeyboardHealth.note("a dictation finished after another keyboard appeared")
            }
            self.surface.write(
                .dictated(text, plain: plain, id: self.surface.fieldIsPrivate ? nil : id.uuidString))
            self.surface.redraw()
        }
        local.onStartFailure = { [weak self] in self?.openAppToDictate() }
        local.onNotice = { [weak self] message in
            self?.surface.notice = message
            self?.surface.redraw()
        }
        local.onChange = { [weak self] in self?.surface.redraw() }
    }

    /// The mic as it shows, in the bar and on the Record Key.
    var phase: MicButton.Phase {
        if local.isRecording { return local.hears ? .listening : .starting }
        if dictation.listening { return .listening }
        if !local.writing.isEmpty || !dictation.writing.isEmpty { return .writing }
        return micIsOn ? .on : .off
    }

    /// Dictations being written down, the app's and the keyboard's.
    var writing: [Double] { dictation.writing + local.writing }

    /// What the dictations wait for, like the model getting ready, nil when nothing.
    var waiting: String? { dictation.waiting ?? local.waiting }

    func willAppear() {
        superseded = false
        guard surface.hasFullAccess else { return }
        if observers.isEmpty {
            observers = [
                Dictation.observe(.changed) { [weak self] in self?.changed() },
                Dictation.observeLevel { [weak self] level, recorded in
                    guard let self else { return }
                    self.recorded = recorded
                    surface.hear(level, recorded: recorded)
                    button.hear(level)
                },
            ]
        }
        changed()
    }

    func drewFirstFrame() {
        if surface.hasFullAccess, !Dictation.micIsOn { local.prepare() }
    }

    func fieldChanged(to field: String?) {
        local.appeared(in: field)
    }

    func hostLeft() {
        local.keyboardWillHide()
    }

    func hostCameBack(in field: String?) {
        local.appeared(in: field)
        if surface.hasFullAccess, !Dictation.micIsOn { local.prepare() }
    }

    func willDisappear() {
        local.keyboardWillHide()
        anotherAppeared()
    }

    func memoryWarning() {
        local.memoryWarning()
    }

    func anotherAppeared() {
        superseded = true
        if dictation.listening || !dictation.writing.isEmpty || local.isRecording || !local.writing.isEmpty {
            KeyboardHealth.note("another keyboard appeared while a dictation was still active")
        }
        observers.forEach(Dictation.stopObserving)
        observers = []
    }

    /// Stops a dictation in progress, so what was heard is typed. Otherwise starts one, even while the last is
    /// still being written: in place while the app keeps the microphone on, and in the keyboard itself while it's
    /// off, in the Writing Style picked for this app. Only a tap the keyboard can't hear or write (the app not yet given
    /// the microphone or Parakeet, a capture that won't start) opens the app. A chat keeps its keys as they were, up or
    /// down, while what you say lands in its box.
    func toggle() {
        guard surface.hasFullAccess else {
            surface.notice = "Voice needs Allow Full Access in Settings › Apps › iikb › Keyboards"
            return surface.redraw()
        }
        let app = surface.currentApp()
        surface.closeMenu()
        Dictation.host = app
        if local.isRecording { return local.stop() }
        if dictation.listening { return Dictation.send(.finish, from: surface.appearance) }
        surface.notice = nil
        micIsOn = Dictation.micIsOn
        if micIsOn {
            local.disarm()
            return Dictation.send(.start)
        }
        local.start(for: app, style: surface.settings.dictation(in: app))
        surface.redraw()
    }

    /// A finger came down on the mic: the keyboard starts hearing for a dictation it would make itself, so the first
    /// word isn't lost while the touch becomes a tap.
    func arm() {
        guard surface.hasFullAccess, !local.isRecording, !dictation.listening, !Dictation.micIsOn else { return }
        let app = surface.currentApp()
        local.arm(for: app, style: surface.settings.dictation(in: app))
    }

    /// The finger left the mic without tapping it.
    func disarm() {
        local.disarm()
    }

    /// The bar's cancel: drops the dictation being recorded, the keyboard's or the app's.
    func cancel() {
        if local.isRecording { local.cancel() } else { Dictation.send(.cancel) }
    }

    /// Opens the app to dictate, for a tap the keyboard couldn't hear or write itself: only from a host it can bring
    /// you back to, never from one that leaving would close; from one it can't, it says the mic must be turned on in
    /// iikb first.
    private func openAppToDictate() {
        let app = surface.app
        guard KeyboardHost.returns(to: app, apps: surface.knownApps) else {
            surface.notice = "Turn on the mic in iikb first"
            return surface.redraw()
        }
        surface.redraw()
        surface.open(Dictation.Request(host: app).url)
    }

    /// The app listened, or left notes: types what you said in this keyboard, once each, and says so when what you
    /// said in a keyboard that has since closed isn't typed here. A status without the app's microphone lock was left by
    /// an app that ended mid-dictation, so the mic starts a new one.
    private func changed() {
        var status = Dictation.status
        micIsOn = Dictation.micIsOn
        if !micIsOn { (status.listening, status.writing, status.waiting) = (false, [], nil) }
        dictation = status
        recorded = Dictation.level.recorded
        for (file, note) in Dictation.notes where Dictation.take(file) {
            switch note {
            case .heard(let text, let plain, let keyboard, let id)
            where keyboard == nil || keyboard == surface.appearance:
                surface.write(.dictated(text, plain: plain, id: surface.fieldIsPrivate ? nil : id?.uuidString))
            case .heard:
                KeyboardHealth.note("a dictation from the app wasn't typed: it belonged to another keyboard")
                surface.notice = "Saved to Transcripts"
            case .notice(let notice):
                surface.notice = notice
            }
        }
        surface.redraw()
    }
}
