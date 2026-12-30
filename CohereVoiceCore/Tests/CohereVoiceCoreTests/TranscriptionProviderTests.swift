import Foundation
import Testing
@testable import CohereVoiceCore

@Suite(.serialized)
struct TranscriptionProviderTests {
    private func makeClient() -> APIClient {
        APIClient(
            keyProvider: StaticKeyProvider(),
            session: MockURLProtocol.makeSession()
        )
    }

    private func sampleAudio() -> RecordedAudio {
        RecordedAudio(wavData: Data([1, 2]), duration: 1, didDetectSpeech: true)
    }

    @Test func catalogListsBothCohereModelsAndDefaultsToTranscribe() {
        #expect(TranscriptionProviderFactory.available == [.cohere, .cohereTranscribe2])
        #expect(TranscriptionProviderID.allCases == [.cohere, .cohereTranscribe2])
        #expect(TranscriptionProviderID.default == .cohere)
        #expect(TranscriptionProviderID.cohere.displayName == "Cohere Transcribe")
        #expect(TranscriptionProviderID.cohere.modelIdentifier == "cohere-transcribe-03-2026")
        #expect(TranscriptionProviderID.cohereTranscribe2.displayName == "Cohere Transcribe 2")
        #expect(TranscriptionProviderID.cohereTranscribe2.modelIdentifier == "cohere-transcribe-2.0")
        #expect(TranscriptionProviderID.cohere.requiresAPIKey)
        #expect(TranscriptionProviderID.cohereTranscribe2.requiresAPIKey)
        #expect(TranscriptionProviderID.cohere.supportedLanguages == TranscriptionLanguage.explicitCases)
        #expect(TranscriptionProviderID.cohereTranscribe2.supportedLanguages == TranscriptionLanguage.explicitCases + [.auto])
        #expect(!TranscriptionProviderID.cohere.supportsAutomaticLanguageDetection)
        #expect(TranscriptionProviderID.cohereTranscribe2.supportsAutomaticLanguageDetection)
    }

    @Test func unknownStoredProviderFallsBackToCohere() {
        #expect(TranscriptionProviderID.from(stored: "whisper") == .cohere)
        #expect(TranscriptionProviderID.from(stored: "") == .cohere)
        #expect(TranscriptionProviderID.from(stored: "cohere") == .cohere)
        #expect(TranscriptionProviderID.from(stored: "cohereTranscribe2") == .cohereTranscribe2)
    }

    @Test func firstGenerationModelRejectsAutoLanguage() {
        #expect(TranscriptionProviderID.cohere.resolvedLanguageCode("auto") == "en")
        #expect(TranscriptionProviderID.cohere.resolvedLanguageCode("fr") == "fr")
        #expect(TranscriptionProviderID.cohereTranscribe2.resolvedLanguageCode("auto") == "auto")
        #expect(TranscriptionProviderID.cohereTranscribe2.resolvedLanguageCode("fr") == "fr")
    }

    @Test func factoryBuildsCohereProvider() {
        let provider = TranscriptionProviderFactory.make(
            configuration: TranscriptionProviderConfiguration(client: makeClient())
        )
        #expect(provider.id == .cohere)
        #expect(provider.displayName == "Cohere Transcribe")
        #expect(provider.modelIdentifier == CohereModels.transcribe)
    }

    @Test func factoryBuildsTranscribe2Provider() {
        let provider = TranscriptionProviderFactory.make(
            id: .cohereTranscribe2,
            configuration: TranscriptionProviderConfiguration(client: makeClient())
        )
        #expect(provider.id == .cohereTranscribe2)
        #expect(provider.displayName == "Cohere Transcribe 2")
        #expect(provider.modelIdentifier == CohereModels.transcribe2)
    }

    @Test func dictationCanTranscribeThroughTheProviderInterface() async throws {
        try await withIsolatedMockNetwork {
            MockURLProtocol.reset()
            MockURLProtocol.queue = [.success((200, Data(#"{"text":"  hello from adapter \n"}"#.utf8)))]
            let provider: any TranscriptionProvider = TranscriptionProviderFactory.make(
                id: .cohere,
                configuration: TranscriptionProviderConfiguration(client: makeClient()) { "fr" }
            )
            let transcript = try await provider.transcribe(sampleAudio())
            #expect(transcript.text == "hello from adapter")
            let request = try #require(MockURLProtocol.requests.first)
            #expect(request.url?.path == "/v2/audio/transcriptions")
            let body = String(decoding: MockURLProtocol.body(of: request), as: UTF8.self)
            #expect(body.contains("fr"))
            #expect(body.contains(CohereModels.transcribe))
            #expect(!body.contains(CohereModels.transcribe2))
        }
    }

    @Test func transcribe2SendsDocumentedModelAndAutoLanguage() async throws {
        try await withIsolatedMockNetwork {
            MockURLProtocol.reset()
            MockURLProtocol.queue = [.success((200, Data(#"{"text":"bonjour"}"#.utf8)))]
            let provider = TranscriptionProviderFactory.make(
                id: .cohereTranscribe2,
                configuration: TranscriptionProviderConfiguration(client: makeClient()) { "auto" }
            )
            let transcript = try await provider.transcribe(sampleAudio())
            #expect(transcript.text == "bonjour")
            let request = try #require(MockURLProtocol.requests.first)
            #expect(request.url?.path == "/v2/audio/transcriptions")
            let body = String(decoding: MockURLProtocol.body(of: request), as: UTF8.self)
            #expect(body.contains("name=\"model\""))
            #expect(body.contains("cohere-transcribe-2.0"))
            #expect(body.contains("name=\"language\""))
            #expect(body.contains("auto"))
            #expect(!body.contains("transcript_mode"))
            #expect(!body.contains("verbose_json"))
            #expect(!body.contains("cohere-transcribe-03-2026"))
        }
    }

    @Test func transcribe2StillAcceptsAnExplicitLanguage() async throws {
        try await withIsolatedMockNetwork {
            MockURLProtocol.reset()
            MockURLProtocol.queue = [.success((200, Data(#"{"text":"bonjour"}"#.utf8)))]
            let provider = TranscriptionProviderFactory.make(
                id: .cohereTranscribe2,
                configuration: TranscriptionProviderConfiguration(client: makeClient()) { "fr" }
            )
            _ = try await provider.transcribe(sampleAudio())
            let body = String(decoding: MockURLProtocol.body(of: try #require(MockURLProtocol.requests.first)), as: UTF8.self)
            #expect(body.contains("cohere-transcribe-2.0"))
            #expect(body.contains("fr"))
            #expect(!body.contains("auto"))
        }
    }

    @Test func firstGenerationRequestNeverSendsAuto() async throws {
        try await withIsolatedMockNetwork {
            MockURLProtocol.reset()
            MockURLProtocol.queue = [.success((200, Data(#"{"text":"hello"}"#.utf8)))]
            let provider = TranscriptionProviderFactory.make(
                id: .cohere,
                configuration: TranscriptionProviderConfiguration(client: makeClient()) { "auto" }
            )
            _ = try await provider.transcribe(sampleAudio())
            let body = String(decoding: MockURLProtocol.body(of: try #require(MockURLProtocol.requests.first)), as: UTF8.self)
            #expect(body.contains("cohere-transcribe-03-2026"))
            #expect(body.contains("en"))
            #expect(!body.contains("auto"))
        }
    }

    @Test func fakeProviderCanStandInForDictation() async throws {
        let provider: any TranscriptionProvider = FakeTranscriptionProvider(text: "local transcript")
        let transcript = try await provider.transcribe(sampleAudio())
        #expect(transcript.text == "local transcript")
        #expect(provider.id == .cohere)
        #expect(provider.modelIdentifier == "fake-model")
    }

    @Test func existingPreferencesDefaultToCohere() throws {
        let encoded = try JSONEncoder().encode(AppPreferences.default)
        var oldValues = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        oldValues.removeValue(forKey: "transcriptionProvider")
        let oldData = try JSONSerialization.data(withJSONObject: oldValues)

        let restored = try JSONDecoder().decode(AppPreferences.self, from: oldData)
        #expect(restored.transcriptionProvider == TranscriptionProviderID.cohere.rawValue)
        #expect(TranscriptionProviderID.from(stored: restored.transcriptionProvider) == .cohere)
    }
}

/// Test double showing how a later model implements the same protocol.
private struct FakeTranscriptionProvider: TranscriptionProvider {
    var id: TranscriptionProviderID { .cohere }
    var displayName: String { "Fake" }
    var modelIdentifier: String { "fake-model" }
    var text: String

    func transcribe(_ audio: RecordedAudio) async throws -> Transcript {
        _ = audio
        return Transcript(text: text)
    }
}
