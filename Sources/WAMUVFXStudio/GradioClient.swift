import Foundation

enum GradioClientError: LocalizedError {
    case invalidBaseURL
    case uploadFailed(String)
    case apiCallFailed(String)
    case streamFailed(String)
    case missingOutputVideo

    var errorDescription: String? {
        switch self {
        case .invalidBaseURL:
            return "Invalid Hugging Face Space URL. Check Settings and try again."
        case .uploadFailed(let msg):
            return "Image upload failed: \(msg)"
        case .apiCallFailed(let msg):
            return "Generation request failed: \(msg)"
        case .streamFailed(let msg):
            return GradioClientError.friendlyStreamMessage(msg)
        case .missingOutputVideo:
            return "Generation finished, but no output video URL was returned."
        }
    }

    private static func friendlyStreamMessage(_ raw: String) -> String {
        let lower = raw.lowercased()
        if lower.contains("zerogpu") && (lower.contains("quota") || lower.contains("exceeded") || lower.contains("limit")) {
            return "ZeroGPU daily quota reached. Add a Hugging Face PRO token in Settings or try again shortly."
        }
        if lower.contains("503") || lower.contains("sleeping") || lower.contains("building") {
            return "The Hugging Face Space is waking up or rebuilding. Wait a moment and try again."
        }
        if raw.isEmpty || raw == "null" {
            return "The Space returned an unexpected error. Try testing the Space connection in Settings."
        }
        return "Space returned an error: \(raw)"
    }
}

actor GradioSpaceClient {
    private let session: URLSession
    private let healthSession: URLSession

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 600
        config.timeoutIntervalForResource = 600
        self.session = URLSession(configuration: config)

        let healthConfig = URLSessionConfiguration.default
        healthConfig.timeoutIntervalForRequest = 15
        healthConfig.timeoutIntervalForResource = 20
        self.healthSession = URLSession(configuration: healthConfig)
    }

    nonisolated static func resolveBaseURL(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !trimmed.isEmpty else { return nil }

        // Convert https://huggingface.co/spaces/<owner>/<repo> -> https://<owner>-<repo>.hf.space
        if let url = URL(string: trimmed),
           let host = url.host?.lowercased(),
           host == "huggingface.co" || host == "www.huggingface.co" {
            let parts = url.pathComponents.filter { $0 != "/" }
            if parts.count >= 3, parts[0].lowercased() == "spaces" {
                let slug = "\(parts[1])-\(parts[2])"
                    .lowercased()
                    .replacingOccurrences(of: "_", with: "-")
                    .replacingOccurrences(of: ".", with: "-")
                return URL(string: "https://\(slug).hf.space")
            }
        }

        // Convert shorthand owner/repo -> https://<owner>-<repo>.hf.space
        if !trimmed.contains("://") {
            let parts = trimmed.split(separator: "/")
            if parts.count == 2 {
                let slug = "\(parts[0])-\(parts[1])"
                    .lowercased()
                    .replacingOccurrences(of: "_", with: "-")
                    .replacingOccurrences(of: ".", with: "-")
                return URL(string: "https://\(slug).hf.space")
            }
        }

        return URL(string: trimmed)
    }

    nonisolated static func browserURL(from raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") {
            return URL(string: trimmed)
        }
        let parts = trimmed.split(separator: "/")
        if parts.count == 2 {
            return URL(string: "https://huggingface.co/spaces/\(parts[0])/\(parts[1])")
        }
        return URL(string: trimmed)
    }

    func checkSpaceHealth(spaceURL: String, token: String) async -> SpaceHealthStatus {
        guard let baseURL = Self.resolveBaseURL(spaceURL) else {
            return .error("Invalid Space URL")
        }

        let infoURL = baseURL.appendingPathComponent("gradio_api/info")
        var request = URLRequest(url: infoURL)
        request.httpMethod = "GET"
        let trimmedToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedToken.isEmpty {
            request.setValue("Bearer \(trimmedToken)", forHTTPHeaderField: "Authorization")
        }

        do {
            let (_, response) = try await healthSession.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return .error("No HTTP response")
            }
            switch http.statusCode {
            case 200...299:
                return .online
            case 503, 504:
                return .sleeping
            case 401, 403:
                return .error("Auth error (HTTP \(http.statusCode))")
            default:
                return .error("HTTP \(http.statusCode)")
            }
        } catch {
            return .error(error.localizedDescription)
        }
    }

    func generateVideo(
        inputImageData: Data,
        inputImageFilename: String = "input.png",
        inputImageMimeType: String = "image/png",
        lastImageData: Data? = nil,
        lastImageFilename: String = "last_frame.png",
        lastImageMimeType: String = "image/png",
        config: GenerationConfig,
        onUpdate: @escaping @Sendable (GenerationProgressUpdate) -> Void
    ) async throws -> GenerationResult {
        try Task.checkCancellation()

        guard let baseURL = Self.resolveBaseURL(config.spaceURL) else {
            throw GradioClientError.invalidBaseURL
        }

        let token = config.hfToken.trimmingCharacters(in: .whitespacesAndNewlines)

        onUpdate(GenerationProgressUpdate(stage: .uploading, message: "Uploading start frame…"))
        let uploadedInputPath = try await uploadFile(
            data: inputImageData,
            filename: inputImageFilename,
            mimeType: inputImageMimeType,
            baseURL: baseURL,
            token: token
        )
        try Task.checkCancellation()

        var uploadedLastPath: String? = nil
        if let lastData = lastImageData {
            onUpdate(GenerationProgressUpdate(stage: .uploading, message: "Uploading end frame…"))
            uploadedLastPath = try await uploadFile(
                data: lastData,
                filename: lastImageFilename,
                mimeType: lastImageMimeType,
                baseURL: baseURL,
                token: token
            )
            try Task.checkCancellation()
        }

        onUpdate(GenerationProgressUpdate(stage: .queueing, message: "Queueing job on ZeroGPU…"))
        let eventID = try await submitJob(
            baseURL: baseURL,
            token: token,
            inputPath: uploadedInputPath,
            lastPath: uploadedLastPath,
            config: config
        )
        try Task.checkCancellation()

        onUpdate(GenerationProgressUpdate(stage: .generating, message: "Generating \(config.steps)-step Lightning VFX…"))
        let (remoteVideoURL, seedUsed) = try await awaitCompletion(
            baseURL: baseURL,
            token: token,
            eventID: eventID,
            fallbackSeed: config.seed,
            onUpdate: onUpdate
        )
        try Task.checkCancellation()

        onUpdate(GenerationProgressUpdate(stage: .downloading, message: "Downloading MP4 clip…"))
        let localURL = try await downloadVideo(from: remoteVideoURL, token: token)
        try Task.checkCancellation()

        return GenerationResult(localVideoURL: localURL, seedUsed: seedUsed)
    }

    private func uploadFile(
        data: Data,
        filename: String,
        mimeType: String,
        baseURL: URL,
        token: String
    ) async throws -> String {
        let uploadURL = baseURL.appendingPathComponent("gradio_api/upload")
        let boundary = "Boundary-\(UUID().uuidString)"

        var request = URLRequest(url: uploadURL)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        if !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        var body = Data()
        if let header = "--\(boundary)\r\nContent-Disposition: form-data; name=\"files\"; filename=\"\(filename)\"\r\nContent-Type: \(mimeType)\r\n\r\n".data(using: .utf8),
           let footer = "\r\n--\(boundary)--\r\n".data(using: .utf8) {
            body.append(header)
            body.append(data)
            body.append(footer)
        }
        request.httpBody = body

        let (respData, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let text = String(data: respData, encoding: .utf8) ?? "Unknown HTTP error"
            throw GradioClientError.uploadFailed(text)
        }

        guard let paths = try JSONSerialization.jsonObject(with: respData) as? [String],
              let firstPath = paths.first else {
            throw GradioClientError.uploadFailed("Unexpected upload response format.")
        }
        return firstPath
    }

    private func submitJob(
        baseURL: URL,
        token: String,
        inputPath: String,
        lastPath: String?,
        config: GenerationConfig
    ) async throws -> String {
        let callURL = baseURL.appendingPathComponent("gradio_api/call/generate_video")
        var request = URLRequest(url: callURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let inputFileObj: [String: Any] = [
            "path": inputPath,
            "meta": ["_type": "gradio.FileData"]
        ]
        let lastFileObj: Any = lastPath.map {
            ["path": $0, "meta": ["_type": "gradio.FileData"]] as [String: Any]
        } ?? NSNull()

        let payload: [String: Any] = [
            "data": [
                inputFileObj,
                config.prompt,
                config.durationSeconds,
                lastFileObj,
                config.negativePrompt,
                config.steps,
                config.guidanceScale,
                config.guidanceScale2,
                config.scheduler.rawValue,
                config.flowShift,
                config.quality,
                config.seed,
                config.randomizeSeed,
            ]
        ]

        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (respData, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
            if statusCode == 503 || statusCode == 504 {
                throw GradioClientError.streamFailed("HTTP 503 Space waking up")
            }
            let text = String(data: respData, encoding: .utf8) ?? "HTTP error (\(statusCode))"
            throw GradioClientError.apiCallFailed(text)
        }

        guard let json = try JSONSerialization.jsonObject(with: respData) as? [String: Any],
              let eventID = json["event_id"] as? String else {
            throw GradioClientError.apiCallFailed("Missing event_id in response.")
        }
        return eventID
    }

    private func awaitCompletion(
        baseURL: URL,
        token: String,
        eventID: String,
        fallbackSeed: Int,
        onUpdate: @escaping @Sendable (GenerationProgressUpdate) -> Void
    ) async throws -> (URL, Int) {
        let streamURL = baseURL.appendingPathComponent("gradio_api/call/generate_video/\(eventID)")
        var request = URLRequest(url: streamURL)
        request.httpMethod = "GET"
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        if !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw GradioClientError.streamFailed("Failed to connect to SSE stream.")
        }

        var currentEvent = ""
        for try await line in bytes.lines {
            try Task.checkCancellation()

            if line.hasPrefix("event:") {
                currentEvent = line.replacingOccurrences(of: "event:", with: "")
                    .trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("data:") {
                let dataStr = line.replacingOccurrences(of: "data:", with: "")
                    .trimmingCharacters(in: .whitespaces)

                switch currentEvent {
                case "heartbeat":
                    onUpdate(GenerationProgressUpdate(stage: .generating, message: "Rendering frames on ZeroGPU…"))
                case "generating":
                    onUpdate(GenerationProgressUpdate(stage: .generating, message: "Synthesizing VFX motion…"))
                case "error":
                    throw GradioClientError.streamFailed(dataStr)
                case "complete":
                    return try parseCompletePayload(
                        dataStr,
                        baseURL: baseURL,
                        fallbackSeed: fallbackSeed
                    )
                default:
                    break
                }
            }
        }

        throw GradioClientError.streamFailed("Connection closed before rendering completed.")
    }

    private func parseCompletePayload(
        _ jsonString: String,
        baseURL: URL,
        fallbackSeed: Int
    ) throws -> (URL, Int) {
        guard let data = jsonString.data(using: .utf8),
              let array = try JSONSerialization.jsonObject(with: data) as? [Any],
              !array.isEmpty else {
            throw GradioClientError.missingOutputVideo
        }

        let seedUsed: Int
        if array.count >= 3, let s = array[2] as? Int {
            seedUsed = s
        } else if array.count >= 3, let d = array[2] as? Double {
            seedUsed = Int(d)
        } else {
            seedUsed = fallbackSeed
        }

        var extractedURLString: String? = nil

        if let videoDict = array[0] as? [String: Any] {
            if let nested = videoDict["video"] as? [String: Any], let u = nested["url"] as? String {
                extractedURLString = u
            } else if let u = videoDict["url"] as? String {
                extractedURLString = u
            } else if let p = videoDict["path"] as? String {
                extractedURLString = baseURL.appendingPathComponent("gradio_api/file=\(p)").absoluteString
            }
        }

        if extractedURLString == nil, array.count >= 2, let fileDict = array[1] as? [String: Any] {
            if let u = fileDict["url"] as? String {
                extractedURLString = u
            } else if let p = fileDict["path"] as? String {
                extractedURLString = baseURL.appendingPathComponent("gradio_api/file=\(p)").absoluteString
            }
        }

        guard let urlStr = extractedURLString, let url = URL(string: urlStr) else {
            throw GradioClientError.missingOutputVideo
        }
        return (url, seedUsed)
    }

    private func downloadVideo(from url: URL, token: String) async throws -> URL {
        var request = URLRequest(url: url)
        if !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let (tempURL, response) = try await session.download(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw GradioClientError.streamFailed("Failed to download generated MP4.")
        }

        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("wamu_\(UUID().uuidString).mp4")
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.moveItem(at: tempURL, to: destination)
        return destination
    }
}

extension GradioSpaceClient: VideoBackend {
    func generate(
        input: UploadImage,
        last: UploadImage?,
        config: GenerationConfig,
        onUpdate: @escaping @Sendable (GenerationProgressUpdate) -> Void
    ) async throws -> GenerationResult {
        try await generateVideo(
            inputImageData: input.data,
            inputImageFilename: input.filename,
            inputImageMimeType: input.mimeType,
            lastImageData: last?.data,
            lastImageFilename: last?.filename ?? "last_frame.png",
            lastImageMimeType: last?.mimeType ?? "image/png",
            config: config,
            onUpdate: onUpdate
        )
    }

    func checkHealth(config: GenerationConfig) async -> SpaceHealthStatus {
        await checkSpaceHealth(spaceURL: config.spaceURL, token: config.hfToken)
    }

    nonisolated func browserURL(config: GenerationConfig) -> URL? {
        Self.browserURL(from: config.spaceURL)
    }
}
