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

    @Test func catalogListsOnlyCohere() {
        #expect(TranscriptionProviderFactory.available == [.cohere])
        #expect(TranscriptionProviderID.allCases == [.cohere])
        #expect(TranscriptionProviderID.default == .cohere)
        #expect(TranscriptionProviderID.cohere.displayName == "Cohere Transcribe")
        #expect(TranscriptionProviderID.cohere.modelIdentifier == CohereModels.transcribe)
        #expect(TranscriptionProviderID.cohere.requiresAPIKey)
        #expect(TranscriptionProviderID.cohere.supportedLanguages == TranscriptionLanguage.allCases)
    }

    @Test func unknownStoredProviderFallsBackToCohere() {
        #expect(TranscriptionProviderID.from(stored: "whisper") == .cohere)
        #expect(TranscriptionProviderID.from(stored: "") == .cohere)
        #expect(TranscriptionProviderID.from(stored: "cohere") == .cohere)
    }

    @Test func factoryBuildsCohereProvider() {
        let provider = TranscriptionProviderFactory.make(
            configuration: TranscriptionProviderConfiguration(client: makeClient())
        )
        #expect(provider.id == .cohere)
        #expect(provider.displayName == "Cohere Transcribe")
        #expect(provider.modelIdentifier == CohereModels.transcribe)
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
