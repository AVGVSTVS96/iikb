import Foundation

/// What went wrong with the keyboard itself (FullKeyboard's `KeyboardHealth`): its main thread stalling, memory running
/// short, controllers outliving the app they served. Its last 500 lines and a week back at most, in the group's
/// `Library/Application Support`, which the backup carries.
nonisolated public enum KeyboardHealthLog {
    public struct Line: Codable, Sendable {
        public var at: Date
        public var text: String
    }

    private static var file: StoredFile<[Line]>? {
        AppGroup.library.map { StoredFile($0.appending(path: "Application Support/keyboard-health.json")) }
    }

    private static let queue = DispatchQueue(label: "com.shahidy.iikb.keyboard-health-log", qos: .utility)

    public static func write(_ text: String) {
        let line = Line(at: .now, text: text)
        queue.async {
            guard let file else { return }
            let kept = (file.read().value ?? []).filter { line.at.timeIntervalSince($0.at) < 7 * 86_400 }.suffix(499)
            file.save(kept + [line])
        }
    }

    public static func read() -> [Line] {
        file?.read().value ?? []
    }
}
