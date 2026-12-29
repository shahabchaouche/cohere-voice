import Foundation

/// Stable identifier for a transcription backend.
///
/// Add a case here when a new model is implemented, then register it in
/// `TranscriptionProviderFactory`. Dictation, settings, and a later benchmark
/// runner all select providers through this id.
public enum TranscriptionProviderID: String, CaseIterable, Identifiable, Sendable, Codable {
    case cohere

    public var id: String { rawValue }

    public static let `default` = TranscriptionProviderID.cohere

    public var displayName: String {
        switch self {
        case .cohere: "Cohere Transcribe"
        }
    }

    /// Model name recorded by a future benchmark run. Dictation does not
    /// display this value.
    public var modelIdentifier: String {
        switch self {
        case .cohere: CohereModels.transcribe
        }
    }

    public var requiresAPIKey: Bool {
        switch self {
        case .cohere: true
        }
    }

    public var supportedLanguages: [TranscriptionLanguage] {
        switch self {
        case .cohere: TranscriptionLanguage.allCases
        }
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

/// Builds the selected transcription provider. Cohere Transcribe is the only
/// implemented backend in this change.
public enum TranscriptionProviderFactory: Sendable {
    public static var available: [TranscriptionProviderID] {
        TranscriptionProviderID.allCases
    }

    public static func make(
        id: TranscriptionProviderID = .default,
        configuration: TranscriptionProviderConfiguration
    ) -> any TranscriptionProvider {
        switch id {
        case .cohere:
            CohereTranscriptionService(
                client: configuration.client,
                language: configuration.language
            )
        }
    }
}
