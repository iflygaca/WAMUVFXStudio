import Foundation
import Security

enum KeychainHelper {
    private static let service = "com.flygaca.wamu-vfx-studio"
    private static let hfTokenAccount = "huggingface-api-token"
    private static let serverTokenAccount = "wan-server-token"

    static func saveHFToken(_ token: String) { save(token, account: hfTokenAccount) }
    static func loadHFToken() -> String { load(account: hfTokenAccount) }
    static func saveServerToken(_ token: String) { save(token, account: serverTokenAccount) }
    static func loadServerToken() -> String { load(account: serverTokenAccount) }

    private static func save(_ token: String, account: String) {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]

        SecItemDelete(baseQuery as CFDictionary)
        guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8) else { return }

        var addQuery = baseQuery
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(addQuery as CFDictionary, nil)
    }

    private static func load(account: String) -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess,
              let data = result as? Data,
              let token = String(data: data, encoding: .utf8) else {
            return ""
        }
        return token
    }
}

enum SettingsStore {
    private static let configKey = "wamu.studio.savedConfig.v1"
    private static let loopKey = "wamu.studio.loopPlayback.v1"
    private static let appendPresetKey = "wamu.studio.appendPresets.v1"

    static func loadConfig() -> GenerationConfig {
        var config: GenerationConfig
        if let data = UserDefaults.standard.data(forKey: configKey),
           let decoded = try? JSONDecoder().decode(GenerationConfig.self, from: data) {
            config = decoded
        } else {
            config = GenerationConfig()
        }
        config.hfToken = KeychainHelper.loadHFToken()
        config.serverToken = KeychainHelper.loadServerToken()
        return config
    }

    static func saveConfig(_ config: GenerationConfig) {
        KeychainHelper.saveHFToken(config.hfToken)
        KeychainHelper.saveServerToken(config.serverToken)
        var sanitized = config
        sanitized.hfToken = ""
        sanitized.serverToken = ""
        if let encoded = try? JSONEncoder().encode(sanitized) {
            UserDefaults.standard.set(encoded, forKey: configKey)
        }
    }

    static var loopPlayback: Bool {
        get {
            if UserDefaults.standard.object(forKey: loopKey) == nil {
                return true
            }
            return UserDefaults.standard.bool(forKey: loopKey)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: loopKey)
        }
    }

    static var appendPresetMode: Bool {
        get { UserDefaults.standard.bool(forKey: appendPresetKey) }
        set { UserDefaults.standard.set(newValue, forKey: appendPresetKey) }
    }
}

actor LibraryStore {
    private let fileManager = FileManager.default
    private let clipsDirectory: URL
    private let metadataURL: URL

    init() {
        let fm = FileManager.default
        let baseDir = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.temporaryDirectory
        let appDir = baseDir.appendingPathComponent("WAMUVFXStudio", isDirectory: true)
        self.clipsDirectory = appDir.appendingPathComponent("Clips", isDirectory: true)
        self.metadataURL = appDir.appendingPathComponent("history.json")
        try? fm.createDirectory(at: clipsDirectory, withIntermediateDirectories: true)
    }

    nonisolated func videoURL(for item: HistoryItem) -> URL {
        let baseDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return baseDir
            .appendingPathComponent("WAMUVFXStudio", isDirectory: true)
            .appendingPathComponent("Clips", isDirectory: true)
            .appendingPathComponent(item.videoFilename)
    }

    nonisolated func thumbnailURL(for item: HistoryItem) -> URL? {
        guard let thumb = item.thumbnailFilename else { return nil }
        let baseDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return baseDir
            .appendingPathComponent("WAMUVFXStudio", isDirectory: true)
            .appendingPathComponent("Clips", isDirectory: true)
            .appendingPathComponent(thumb)
    }

    func loadHistory() -> [HistoryItem] {
        guard let data = try? Data(contentsOf: metadataURL),
              let items = try? JSONDecoder().decode([HistoryItem].self, from: data) else {
            return []
        }
        // Only keep items whose video still exists on disk
        return items.filter { item in
            fileManager.fileExists(atPath: clipsDirectory.appendingPathComponent(item.videoFilename).path)
        }
    }

    func saveNewClip(
        temporaryVideoURL: URL,
        config: GenerationConfig,
        seedUsed: Int
    ) async throws -> (item: HistoryItem, savedVideoURL: URL) {
        try fileManager.createDirectory(at: clipsDirectory, withIntermediateDirectories: true)

        let id = UUID()
        let videoFilename = "wamu_\(id.uuidString).mp4"
        let destVideoURL = clipsDirectory.appendingPathComponent(videoFilename)

        if fileManager.fileExists(atPath: destVideoURL.path) {
            try fileManager.removeItem(at: destVideoURL)
        }
        try fileManager.copyItem(at: temporaryVideoURL, to: destVideoURL)
        try? fileManager.removeItem(at: temporaryVideoURL)

        var thumbnailFilename: String? = nil
        if let thumbImage = try? await VideoUtils.extractThumbnail(from: destVideoURL),
           let thumbData = thumbImage.encodedJPEGData(quality: 0.82) {
            let name = "thumb_\(id.uuidString).jpg"
            let thumbURL = clipsDirectory.appendingPathComponent(name)
            try? thumbData.write(to: thumbURL, options: .atomic)
            thumbnailFilename = name
        }

        let actualDuration = await VideoUtils.videoDuration(of: destVideoURL) ?? config.durationSeconds

        let item = HistoryItem(
            id: id,
            videoFilename: videoFilename,
            thumbnailFilename: thumbnailFilename,
            prompt: config.prompt,
            negativePrompt: config.negativePrompt,
            seed: seedUsed,
            durationSeconds: actualDuration,
            steps: config.steps,
            scheduler: config.scheduler,
            createdAt: Date()
        )

        var current = loadHistory()
        current.insert(item, at: 0)
        persistMetadata(current)
        return (item, destVideoURL)
    }

    func deleteClip(_ item: HistoryItem) -> [HistoryItem] {
        try? fileManager.removeItem(at: clipsDirectory.appendingPathComponent(item.videoFilename))
        if let thumb = item.thumbnailFilename {
            try? fileManager.removeItem(at: clipsDirectory.appendingPathComponent(thumb))
        }
        var current = loadHistory()
        current.removeAll { $0.id == item.id }
        persistMetadata(current)
        return current
    }

    func clearAll() {
        let items = loadHistory()
        for item in items {
            try? fileManager.removeItem(at: clipsDirectory.appendingPathComponent(item.videoFilename))
            if let thumb = item.thumbnailFilename {
                try? fileManager.removeItem(at: clipsDirectory.appendingPathComponent(thumb))
            }
        }
        persistMetadata([])
    }

    func totalDiskUsageBytes() -> Int64 {
        guard let urls = try? fileManager.contentsOfDirectory(
            at: clipsDirectory,
            includingPropertiesForKeys: [.fileSizeKey]
        ) else {
            return 0
        }
        var total: Int64 = 0
        for url in urls {
            if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                total += Int64(size)
            }
        }
        return total
    }

    private func persistMetadata(_ items: [HistoryItem]) {
        guard let encoded = try? JSONEncoder().encode(items) else { return }
        try? encoded.write(to: metadataURL, options: .atomic)
    }
}
