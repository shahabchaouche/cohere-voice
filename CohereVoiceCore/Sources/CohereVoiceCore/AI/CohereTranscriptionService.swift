import Foundation

public struct CohereTranscriptionService: TranscriptionProvider {
    public var id: TranscriptionProviderID { providerID }
    public var displayName: String { providerID.displayName }
    public var modelIdentifier: String { providerID.modelIdentifier }

    private let client: APIClient
    private let providerID: TranscriptionProviderID
    private let language: @Sendable () -> String

    public init(
        client: APIClient,
        providerID: TranscriptionProviderID = .cohere,
        language: @escaping @Sendable () -> String = { "en" }
    ) {
        self.client = client
        self.providerID = providerID
        self.language = language
    }

    public func transcribe(_ audio: RecordedAudio) async throws -> Transcript {
        var form = MultipartForm()
        form.addField(name: "model", value: providerID.modelIdentifier)
        form.addField(name: "language", value: providerID.resolvedLanguageCode(language()))
        form.addFile(name: "file", filename: "audio.wav", mimeType: "audio/wav", data: audio.wavData)

        let request = APIRequest(
            path: "/v2/audio/transcriptions",
            headers: ["Content-Type": form.contentType],
            body: form.encode()
        )

        do {
            let data = try await client.send(request)
            let decoded = try JSONDecoder().decode(TranscriptionResponse.self, from: data)
            let text = decoded.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { throw DictationError.emptySpeech }
            return Transcript(text: text)
        } catch let error as APIError {
            throw error.asDictationError(for: .transcription)
        } catch let error as DictationError {
            throw error
        } catch {
            throw DictationError.transcriptionFailed(nil)
        }
    }
}

private struct TranscriptionResponse: Decodable {
    let text: String
}
