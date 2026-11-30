import Foundation
import KeyboardStore

/// What writes down what you say: a model on this iPhone, or an extension that provides voice (docs/extensions.md). It's
/// kept in `SettingsStore.voiceModel` as the model's name or `extension:` and the extension's id, so a build that knows
/// only models reads an extension as v3.
public nonisolated enum VoiceWriter: Hashable, Sendable {
    case model(SpeechModel)
    case `extension`(Extension)

    private static let prefix = "extension:"

    /// The pick, or v3 once its extension is gone or stops providing voice.
    @MainActor public static var picked: VoiceWriter {
        get {
            guard let stored = SettingsStore.voiceModel, stored.hasPrefix(prefix) else { return .model(.picked) }
            let id = String(stored.dropFirst(prefix.count))
            return ExtensionStore.voices().first { $0.id == id }.map(VoiceWriter.extension) ?? .model(.v3)
        }
        set {
            switch newValue {
            case .model(let model): SpeechModel.picked = model
            case .extension(let picked): SettingsStore.voiceModel = prefix + picked.id
            }
        }
    }

    public var title: String {
        switch self {
        case .model(let model): model.title
        case .extension(let picked): picked.name
        }
    }

    /// The model, nil for an extension.
    public var model: SpeechModel? {
        if case .model(let model) = self { model } else { nil }
    }
}

extension Extension {
    /// `recording` written down by this extension's voice, listening for `vocabulary`'s words: what it heard, before
    /// your Writing Style and Vocabulary. Throws when it doesn't provide voice or doesn't answer with words.
    public func write(_ recording: [Float], vocabulary: [String] = []) async throws -> String {
        guard let voiceURL else { throw URLError(.unsupportedURL) }
        var request = request(voiceURL)
        request.timeoutInterval = 120  // timer: a stalled dictation
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(
            Take(
                audio: Recording.wav(recording).base64EncodedString(),
                seconds: Double(recording.count) / Recording.format.sampleRate, vocabulary: vocabulary))
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status), let heard = try? JSONDecoder().decode(Heard.self, from: data) else {
            throw Unanswered(name: name, status: status)
        }
        return heard.text
    }

    /// An extension that didn't answer a dictation with words, in a line for the app to show.
    public struct Unanswered: LocalizedError {
        public let name: String
        public let status: Int
        public var errorDescription: String? {
            (200..<300).contains(status) || status == 0
                ? "\(name) didn’t answer with words." : "\(name) answered \(status) instead of words."
        }
    }

    private struct Take: Encodable {
        var audio: String
        var seconds: Double
        var vocabulary: [String]
    }

    private struct Heard: Decodable {
        var text: String
    }
}
