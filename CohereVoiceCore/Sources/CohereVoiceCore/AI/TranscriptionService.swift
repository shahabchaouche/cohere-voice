/// Low-level transcription call. Prefer `TranscriptionProvider` at dictation
/// call sites so the selected model can change without rewriting the pipeline.
public protocol TranscriptionService: Sendable {
    func transcribe(_ audio: RecordedAudio) async throws -> Transcript
}
