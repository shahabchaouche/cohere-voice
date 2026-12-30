import Foundation

/// Stable identifier for a transcription backend.
///
/// Add a case here when a new model is implemented, then register it in
/// `TranscriptionProviderFactory`. Dictation, settings, and a later benchmark
/// runner all select providers through this id.
public enum TranscriptionProviderID: String, CaseIterable, Identifiable, Sendable, Codable {
    case cohere
    case cohereTranscribe2

    public var id: String { rawValue }

    public static let `default` = TranscriptionProviderID.cohere

    public var displayName: String {
        switch self {
        case .cohere: "Cohere Transcribe"
        case .cohereTranscribe2: "Cohere Transcribe 2"
        }
    }

    /// Model name recorded by a future benchmark run. Dictation does not
    /// display this value.
    public var modelIdentifier: String {
        switch self {
        case .cohere: CohereModels.transcribe
        case .cohereTranscribe2: CohereModels.transcribe2
        }
    }

    public var requiresAPIKey: Bool {
        switch self {
        case .cohere, .cohereTranscribe2: true
        }
    }

    public var supportsAutomaticLanguageDetection: Bool {
        switch self {
        case .cohere: false
        case .cohereTranscribe2: true
        }
    }

    public var supportedLanguages: [TranscriptionLanguage] {
        if supportsAutomaticLanguageDetection {
            TranscriptionLanguage.explicitCases + [.auto]
        } else {
            TranscriptionLanguage.explicitCases
        }
    }

    /// Language code sent to the transcription API. Transcribe 2 may use
    /// `auto`; the first-generation model always needs an ISO-639-1 code.
    public func resolvedLanguageCode(_ stored: String) -> String {
        let language = TranscriptionLanguage.from(stored: stored)
        if supportedLanguages.contains(language) {
            return language.rawValue
        }
        return TranscriptionLanguage.english.rawValue
    }

    public static func from(stored: String) -> TranscriptionProviderID {
        TranscriptionProviderID(rawValue: stored) ?? .default
    }
}

/// Model-agnostic transcription backend. Dictation talks to this protocol
/// instead of a concrete vendor service.
public protocol TranscriptionProvider: TranscriptionService {
    var id: TranscriptionProviderID { get }
    var displayName: String { get }
    var modelIdentifier: String { get }
}

/// Inputs a provider may need. Cloud providers use `client`; a later on-device
/// provider can ignore it.
public struct TranscriptionProviderConfiguration: Sendable {
    public var client: APIClient
    public var language: @Sendable () -> String

    public init(
        client: APIClient,
        language: @escaping @Sendable () -> String = { "en" }
    ) {
        self.client = client
        self.language = language
    }
}

/// Builds the selected transcription provider.
public enum TranscriptionProviderFactory: Sendable {
    public static var available: [TranscriptionProviderID] {
        TranscriptionProviderID.allCases
    }

    public static func make(
        id: TranscriptionProviderID = .default,
        configuration: TranscriptionProviderConfiguration
    ) -> any TranscriptionProvider {
        switch id {
        case .cohere, .cohereTranscribe2:
            CohereTranscriptionService(
                client: configuration.client,
                providerID: id,
                language: configuration.language
            )
        }
    }
}
