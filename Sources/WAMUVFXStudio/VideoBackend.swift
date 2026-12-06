import Foundation

/// An image ready to upload, plus its pixel size so a backend can pick a matching aspect ratio.
struct UploadImage: Sendable {
    let data: Data
    let filename: String
    let mimeType: String
    let pixelWidth: Int
    let pixelHeight: Int
}

struct GenerationProgressUpdate: Sendable {
    let stage: GenerationStage
    let message: String
}

/// Where image-to-video generation happens. The app talks to this, not to a concrete client,
/// so the Hugging Face Space and a self-hosted server are interchangeable in Settings.
protocol VideoBackend: Sendable {
    func generate(
        input: UploadImage,
        last: UploadImage?,
        config: GenerationConfig,
        onUpdate: @escaping @Sendable (GenerationProgressUpdate) -> Void
    ) async throws -> GenerationResult

    func checkHealth(config: GenerationConfig) async -> SpaceHealthStatus

    /// A page the user can open to see the backend in a browser, if there is one.
    func browserURL(config: GenerationConfig) -> URL?
}
