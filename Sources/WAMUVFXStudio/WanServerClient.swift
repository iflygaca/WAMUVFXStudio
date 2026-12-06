import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// Client for the polling job API served by `wan22/backend/server.py` (contract: wan22/CONTRACT.md).
//
//   POST jobs            multipart `image` + `params` -> 202 {job_id}
//   GET  jobs/{id}       -> {stage, position, progress, error, resolved, notes}
//   GET  jobs/{id}/video -> mp4
//   GET  health

enum WanServerError: LocalizedError {
    case notConfigured
    case endFrameUnsupported
    case transport(String)
    case unauthorized
    case http(Int, String)
    case decoding(String)
    case jobFailed(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "No server URL set. Open Settings, choose your own server and enter its address."
        case .endFrameUnsupported:
            return "Your own server does not support an end frame yet. Remove the end frame or switch to the Hugging Face Space."
        case .transport(let message):
            return "Could not reach your server: \(message)"
        case .unauthorized:
            return "Your server rejected the token. Check the token in Settings."
        case .http(let code, let detail):
            return "Server returned \(code): \(detail)"
        case .decoding(let message):
            return "Unreadable server response: \(message)"
        case .jobFailed(let message):
            return message
        }
    }
}

/// Pure helpers, kept free of networking so they can be tested on their own.
enum WanServerRules {
    static let fps = 24
    static let minFrames = 5
    static let maxFrames = 121

    /// Same rule as the server: clamp to 5...121, then floor to 4k+1.
    static func snapFrames(_ value: Int) -> Int {
        let clamped = min(max(value, minFrames), maxFrames)
        return max(minFrames, ((clamped - 1) / 4) * 4 + 1)
    }

    static func frames(forSeconds seconds: Double) -> Int {
        snapFrames(Int((seconds * Double(fps)).rounded()) + 1)
    }

    /// 480 on the short side, 832 on the long side (both multiples of 32). Square input gets landscape.
    static func dimensions(pixelWidth: Int, pixelHeight: Int) -> (height: Int, width: Int) {
        pixelHeight > pixelWidth ? (832, 480) : (480, 832)
    }

    /// `my.host`, `https://my.host/`, `http://localhost:8177` -> a base URL ending in `/`.
    /// `localhost` becomes `127.0.0.1`: the server binds IPv4 only and darwin tries `::1` first.
    static func normalizedBaseURL(_ raw: String) -> URL? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if !text.contains("://") { text = "https://" + text }
        guard var parts = URLComponents(string: text),
              let scheme = parts.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = parts.host, !host.isEmpty else { return nil }
        if host == "localhost" { parts.host = "127.0.0.1" }
        if !parts.path.hasSuffix("/") { parts.path += "/" }
        parts.query = nil
        parts.fragment = nil
        return parts.url
    }

    static func multipartBody(boundary: String, image: UploadImage, paramsJSON: Data) -> Data {
        var body = Data()
        func append(_ string: String) { body.append(Data(string.utf8)) }
        // `params` must be a plain field: a part with a filename is bound as an upload and rejected (422).
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"params\"\r\n\r\n")
        body.append(paramsJSON)
        append("\r\n")
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"image\"; filename=\"\(image.filename)\"\r\n")
        append("Content-Type: \(image.mimeType)\r\n\r\n")
        body.append(image.data)
        append("\r\n--\(boundary)--\r\n")
        return body
    }

    static func params(for config: GenerationConfig, image: UploadImage) -> JobParams {
        let size = dimensions(pixelWidth: image.pixelWidth, pixelHeight: image.pixelHeight)
        let repo = config.loraRepo.trimmingCharacters(in: .whitespacesAndNewlines)
        let file = config.loraFile.trimmingCharacters(in: .whitespacesAndNewlines)
        let useLora = !repo.isEmpty && !file.isEmpty
        return JobParams(
            prompt: config.prompt,
            negativePrompt: config.negativePrompt,
            height: size.height,
            width: size.width,
            frames: frames(forSeconds: config.durationSeconds),
            steps: config.serverSteps,
            guidanceScale: config.serverGuidance,
            seed: config.randomizeSeed ? 0 : max(config.seed, 0),  // 0 = the server picks one
            loraRepo: useLora ? repo : "",
            loraFile: useLora ? file : "",
            loraStrength: config.loraStrength
        )
    }

    struct JobParams: Encodable, Equatable, Sendable {
        let prompt: String
        let negativePrompt: String
        let height: Int
        let width: Int
        let frames: Int
        let steps: Int
        let guidanceScale: Double
        let seed: Int
        let loraRepo: String
        let loraFile: String
        let loraStrength: Double

        enum CodingKeys: String, CodingKey {
            case prompt
            case negativePrompt = "negative_prompt"
            case height, width, frames, steps
            case guidanceScale = "guidance_scale"
            case seed
            case loraRepo = "lora_repo"
            case loraFile = "lora_file"
            case loraStrength = "lora_strength"
        }
    }
}

struct WanServerClient: VideoBackend {
    private let session: URLSession
    private let pollInterval: Duration

    init(session: URLSession? = nil, pollInterval: Duration = .seconds(2)) {
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.default
            configuration.timeoutIntervalForRequest = 60
            configuration.timeoutIntervalForResource = 300
            self.session = URLSession(configuration: configuration)
        }
        self.pollInterval = pollInterval
    }

    // MARK: VideoBackend

    func browserURL(config: GenerationConfig) -> URL? {
        WanServerRules.normalizedBaseURL(config.serverURL)?.appendingPathComponent("ui/")
    }

    func checkHealth(config: GenerationConfig) async -> SpaceHealthStatus {
        guard let base = WanServerRules.normalizedBaseURL(config.serverURL) else {
            return .error(WanServerError.notConfigured.localizedDescription)
        }
        do {
            var request = URLRequest(url: base.appendingPathComponent("health"))
            request.timeoutInterval = 15
            let (data, response) = try await perform(request)
            try Self.throwIfBad(data: data, response: response)
            let health = try? JSONDecoder().decode(Health.self, from: data)
            if health?.ok == false {
                return .error(health?.error ?? "The server is up but cannot generate.")
            }
            return .online
        } catch {
            return .error(error.localizedDescription)
        }
    }

    func generate(
        input: UploadImage,
        last: UploadImage?,
        config: GenerationConfig,
        onUpdate: @escaping @Sendable (GenerationProgressUpdate) -> Void
    ) async throws -> GenerationResult {
        if last != nil { throw WanServerError.endFrameUnsupported }
        guard let base = WanServerRules.normalizedBaseURL(config.serverURL) else {
            throw WanServerError.notConfigured
        }
        let token = config.serverToken.trimmingCharacters(in: .whitespacesAndNewlines)
        try Task.checkCancellation()

        onUpdate(GenerationProgressUpdate(stage: .uploading, message: "Uploading start frame to your server…"))
        let jobID = try await submit(base: base, token: token, image: input, params: WanServerRules.params(for: config, image: input))

        var finished: JobStatus?
        while finished == nil {
            try Task.checkCancellation()
            let status = try await fetchStatus(base: base, token: token, jobID: jobID)
            switch status.stage {
            case "queued":
                let ahead = status.position ?? 0
                onUpdate(GenerationProgressUpdate(
                    stage: .queueing,
                    message: ahead > 0 ? "Waiting in queue — \(ahead) job(s) ahead…" : "Waiting for the GPU…"
                ))
            case "generating":
                let percent = Int(((status.progress ?? 0) * 100).rounded())
                onUpdate(GenerationProgressUpdate(stage: .generating, message: "Generating on your server… \(percent)%"))
            case "succeeded":
                finished = status
                continue
            case "failed":
                throw WanServerError.jobFailed(status.error ?? "The server reported a failure without a message.")
            default:
                break
            }
            try await Task.sleep(for: pollInterval)
        }

        var message = "Downloading MP4 clip…"
        if let reduced = finished?.notes?.filter({ $0.hasPrefix("Reduced") }), !reduced.isEmpty {
            message += " (" + reduced.joined(separator: " ") + ")"
        }
        onUpdate(GenerationProgressUpdate(stage: .downloading, message: message))
        let localURL = try await download(base: base, token: token, jobID: jobID)
        return GenerationResult(localVideoURL: localURL, seedUsed: finished?.resolved?.seed ?? config.seed)
    }

    // MARK: Requests

    private func request(_ path: String, base: URL, token: String, method: String = "GET") -> URLRequest {
        var request = URLRequest(url: base.appendingPathComponent(path))
        request.httpMethod = method
        if !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    private func submit(base: URL, token: String, image: UploadImage, params: WanServerRules.JobParams) async throws -> String {
        let boundary = "wamu-\(UUID().uuidString)"
        var request = request("jobs", base: base, token: token, method: "POST")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = WanServerRules.multipartBody(
            boundary: boundary,
            image: image,
            paramsJSON: try JSONEncoder().encode(params)
        )
        let (data, response) = try await perform(request)
        try Self.throwIfBad(data: data, response: response, expected: 202)
        do {
            return try JSONDecoder().decode(Accepted.self, from: data).jobId
        } catch {
            throw WanServerError.decoding(String(describing: error))
        }
    }

    private func fetchStatus(base: URL, token: String, jobID: String) async throws -> JobStatus {
        let (data, response) = try await perform(request("jobs/\(jobID)", base: base, token: token))
        try Self.throwIfBad(data: data, response: response)
        do {
            return try JSONDecoder().decode(JobStatus.self, from: data)
        } catch {
            throw WanServerError.decoding(String(describing: error))
        }
    }

    private func download(base: URL, token: String, jobID: String) async throws -> URL {
        let (data, response) = try await perform(request("jobs/\(jobID)/video", base: base, token: token))
        try Self.throwIfBad(data: data, response: response)
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent("wamu-server-\(jobID).mp4")
        try data.write(to: destination, options: .atomic)
        return destination
    }

    private func perform(_ request: URLRequest) async throws -> (Data, URLResponse) {
        do {
            return try await session.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            throw WanServerError.transport(error.localizedDescription)
        }
    }

    private static func throwIfBad(data: Data, response: URLResponse, expected: Int = 200) throws {
        guard let http = response as? HTTPURLResponse else { return }
        if http.statusCode == expected { return }
        if http.statusCode == 401 { throw WanServerError.unauthorized }
        let detail = (try? JSONDecoder().decode(ErrorBody.self, from: data))?.detail
            ?? String(data: data.prefix(300), encoding: .utf8)
            ?? "<\(data.count) bytes>"
        throw WanServerError.http(http.statusCode, detail)
    }

    // MARK: Wire types

    private struct Accepted: Decodable {
        let jobId: String
        enum CodingKeys: String, CodingKey { case jobId = "job_id" }
    }

    private struct ErrorBody: Decodable {
        let detail: String
    }

    private struct Health: Decodable {
        let ok: Bool?
        let error: String?
    }

    struct JobStatus: Decodable, Sendable {
        let stage: String
        let position: Int?
        let progress: Double?
        let error: String?
        let resolved: Resolved?
        let notes: [String]?

        struct Resolved: Decodable, Sendable {
            let seed: Int?
        }
    }
}
