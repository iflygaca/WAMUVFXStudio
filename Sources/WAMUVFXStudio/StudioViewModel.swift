import AVFoundation
import Foundation
import Observation
import SwiftUI

#if os(macOS)
import AppKit
#endif

@MainActor
@Observable
final class StudioViewModel {
    var config: GenerationConfig {
        didSet { SettingsStore.saveConfig(config) }
    }

    var inputImage: PlatformImage?
    var lastImage: PlatformImage?

    var generatedVideoURL: URL?
    var selectedHistoryItem: HistoryItem?
    var history: [HistoryItem] = []

    var player: AVPlayer?
    var isLooping: Bool {
        didSet { SettingsStore.loopPlayback = isLooping }
    }
    var appendPresetMode: Bool {
        didSet { SettingsStore.appendPresetMode = appendPresetMode }
    }

    var isGenerating = false
    var generationStage: GenerationStage = .idle
    var statusText = "Ready — add a start image to animate."
    var elapsedSeconds: Int = 0
    var errorMessage: String?
    var toastMessage: String?

    var spaceHealth: SpaceHealthStatus = .unknown
    var librarySizeFormatted: String = "0 KB"

    // Navigation & presentation state (shared across iPhone & Mac)
    var showAdvanced = false
    var showExportDialog = false
    var showResultSheetOnPhone = false

    // Multi-clip stitching state
    var isStitchMode = false
    var stitchSelection: [UUID] = []
    var isStitching = false

    // Haptic feedback counters (for SwiftUI .sensoryFeedback)
    var successTrigger = 0
    var errorTrigger = 0
    var selectionTrigger = 0

    let libraryStore = LibraryStore()
    private let gradioClient = GradioSpaceClient()
    private let serverClient = WanServerClient()

    private func backend(for config: GenerationConfig) -> any VideoBackend {
        config.backend == .hfSpace ? gradioClient : serverClient
    }

    private var activeGenerationTask: Task<Void, Never>?
    private var timerTask: Task<Void, Never>?
    private var loopObserverTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?

    init() {
        self.config = SettingsStore.loadConfig()
        self.isLooping = SettingsStore.loopPlayback
        self.appendPresetMode = SettingsStore.appendPresetMode

        Task {
            await reloadLibrary()
            await checkSpaceConnection()
        }
    }

    var canGenerate: Bool {
        !isGenerating && inputImage != nil && !config.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var formattedElapsedTime: String {
        let mins = elapsedSeconds / 60
        let secs = elapsedSeconds % 60
        return String(format: "%d:%02d", mins, secs)
    }

    var activeVideoDocument: VideoFileDocument? {
        guard let url = generatedVideoURL else { return nil }
        return VideoFileDocument(fileURL: url)
    }

    var exportFilename: String {
        let seed = selectedHistoryItem?.seed ?? config.seed
        return "wamu_vfx_\(seed)"
    }

    // MARK: - Image Handling

    func setImage(_ image: PlatformImage, forEndFrame: Bool) {
        if forEndFrame {
            lastImage = image
            showToast("End frame set (\(image.resolutionLabel))")
        } else {
            inputImage = image
            errorMessage = nil
            statusText = "Start frame ready (\(image.resolutionLabel))."
        }
        selectionTrigger += 1
    }

    func loadImage(from data: Data, forEndFrame: Bool) {
        guard let image = PlatformImage.fromData(data) else {
            errorMessage = "Could not decode the selected image."
            errorTrigger += 1
            return
        }
        setImage(image, forEndFrame: forEndFrame)
    }

    func loadImage(from url: URL, forEndFrame: Bool) {
        let needsAccess = url.startAccessingSecurityScopedResource()
        defer {
            if needsAccess { url.stopAccessingSecurityScopedResource() }
        }
        guard let data = try? Data(contentsOf: url) else {
            errorMessage = "Could not read image from \(url.lastPathComponent)."
            errorTrigger += 1
            return
        }
        loadImage(from: data, forEndFrame: forEndFrame)
    }

    func pasteImage(forEndFrame: Bool) {
        guard let image = PlatformClipboard.pasteImage() else {
            showToast("Clipboard does not contain an image.")
            return
        }
        setImage(image, forEndFrame: forEndFrame)
    }

    func swapFrames() {
        guard inputImage != nil || lastImage != nil else { return }
        let temp = inputImage
        inputImage = lastImage
        lastImage = temp
        selectionTrigger += 1
        showToast("Swapped start & end frames.")
    }

    // MARK: - Prompt & Presets

    func applyPreset(_ preset: VFXPreset) {
        if appendPresetMode {
            let trimmed = config.prompt.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                config.prompt = preset.prompt
            } else if !trimmed.localizedCaseInsensitiveContains(preset.prompt) {
                config.prompt = "\(trimmed), \(preset.prompt)"
            }
        } else {
            config.prompt = preset.prompt
        }
        if let suggested = preset.suggestedDuration {
            config.durationSeconds = suggested
        }
        selectionTrigger += 1
    }

    func toggleMotionChip(_ chip: CameraMotionChip) {
        let current = config.prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if current.localizedCaseInsensitiveContains(chip.fragment) {
            let cleaned = current
                .replacingOccurrences(of: ", \(chip.fragment)", with: "", options: .caseInsensitive)
                .replacingOccurrences(of: "\(chip.fragment), ", with: "", options: .caseInsensitive)
                .replacingOccurrences(of: chip.fragment, with: "", options: .caseInsensitive)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            config.prompt = cleaned
        } else if current.isEmpty {
            config.prompt = chip.fragment
        } else {
            config.prompt = "\(current), \(chip.fragment)"
        }
        selectionTrigger += 1
    }

    func isMotionChipActive(_ chip: CameraMotionChip) -> Bool {
        config.prompt.localizedCaseInsensitiveContains(chip.fragment)
    }

    func resetAdvancedDefaults() {
        let savedURL = config.spaceURL
        let savedToken = config.hfToken
        let savedPrompt = config.prompt
        var fresh = GenerationConfig()
        fresh.spaceURL = savedURL
        fresh.hfToken = savedToken
        fresh.backend = config.backend
        fresh.serverURL = config.serverURL
        fresh.serverToken = config.serverToken
        fresh.loraRepo = config.loraRepo
        fresh.loraFile = config.loraFile
        fresh.prompt = savedPrompt
        config = fresh
        selectionTrigger += 1
        showToast("Advanced parameters reset to defaults.")
    }

    // MARK: - Generation

    func generate() {
        guard !isGenerating else { return }
        guard let inputImage,
              let preparedInput = VideoUtils.prepareUploadImage(from: inputImage, baseName: "input") else {
            errorMessage = "Please select a start image first."
            errorTrigger += 1
            return
        }

        let preparedLast = lastImage.flatMap { VideoUtils.prepareUploadImage(from: $0, baseName: "last_frame") }
        let currentConfig = config
        let activeBackend = backend(for: currentConfig)
        let pixels = inputImage.pixelSize
        let upload = UploadImage(
            data: preparedInput.data,
            filename: preparedInput.filename,
            mimeType: preparedInput.mimeType,
            pixelWidth: Int(pixels.width.rounded()),
            pixelHeight: Int(pixels.height.rounded())
        )
        let lastUpload = preparedLast.flatMap { prepared in
            lastImage.map { image in
                UploadImage(
                    data: prepared.data,
                    filename: prepared.filename,
                    mimeType: prepared.mimeType,
                    pixelWidth: Int(image.pixelSize.width.rounded()),
                    pixelHeight: Int(image.pixelSize.height.rounded())
                )
            }
        }

        isGenerating = true
        generationStage = .uploading
        errorMessage = nil
        elapsedSeconds = 0
        statusText = "Starting generation…"
        selectionTrigger += 1

        startElapsedTimer()

        activeGenerationTask?.cancel()
        activeGenerationTask = Task { [weak self] in
            guard let self else { return }
            defer {
                self.stopElapsedTimer()
                self.isGenerating = false
                self.generationStage = .idle
                self.activeGenerationTask = nil
            }

            do {
                let result = try await activeBackend.generate(
                    input: upload,
                    last: lastUpload,
                    config: currentConfig
                ) { [weak self] update in
                    Task { @MainActor [weak self] in
                        self?.generationStage = update.stage
                        self?.statusText = update.message
                    }
                }

                let saved = try await self.libraryStore.saveNewClip(
                    temporaryVideoURL: result.localVideoURL,
                    config: currentConfig.recordedForHistory,
                    seedUsed: result.seedUsed
                )

                self.config.seed = result.seedUsed
                self.history.insert(saved.item, at: 0)
                self.selectedHistoryItem = saved.item
                self.loadPlayer(with: saved.savedVideoURL)
                self.statusText = "Rendered clip • Seed \(result.seedUsed) (\(self.formattedElapsedTime))"
                self.spaceHealth = .online
                self.successTrigger += 1
                self.showResultSheetOnPhone = true
                await self.refreshLibraryDiskUsage()
            } catch is CancellationError {
                self.statusText = "Generation cancelled."
                self.showToast("Generation cancelled.")
            } catch {
                self.errorMessage = error.localizedDescription
                self.statusText = "Generation failed."
                self.errorTrigger += 1
            }
        }
    }

    func cancelGeneration() {
        activeGenerationTask?.cancel()
        activeGenerationTask = nil
        stopElapsedTimer()
        isGenerating = false
        generationStage = .idle
        statusText = "Generation cancelled."
        selectionTrigger += 1
    }

    // MARK: - Playback & Looping

    func loadPlayer(with url: URL, autoPlay: Bool = true) {
        generatedVideoURL = url
        loopObserverTask?.cancel()

        let item = AVPlayerItem(url: url)
        let avPlayer = AVPlayer(playerItem: item)
        avPlayer.actionAtItemEnd = .none
        player = avPlayer

        loopObserverTask = Task { [weak self, weak avPlayer] in
            let notifications = NotificationCenter.default.notifications(
                named: .AVPlayerItemDidPlayToEndTime,
                object: item
            )
            for await _ in notifications {
                guard !Task.isCancelled, let self, let avPlayer else { break }
                if self.isLooping {
                    await avPlayer.seek(to: .zero)
                    avPlayer.play()
                }
            }
        }

        if autoPlay {
            avPlayer.play()
        }
    }

    // MARK: - Frame Extraction & Chaining

    func useLastFrameAsInput(from item: HistoryItem? = nil) {
        let targetURL = item.map { libraryStore.videoURL(for: $0) } ?? generatedVideoURL
        guard let targetURL else { return }

        Task {
            do {
                let frame = try await VideoUtils.extractLastFrame(from: targetURL)
                inputImage = frame
                lastImage = nil
                statusText = "Loaded last frame as new start image — ready to extend!"
                showToast("Last frame loaded to extend clip.")
                selectionTrigger += 1
            } catch {
                errorMessage = "Could not extract last frame: \(error.localizedDescription)"
                errorTrigger += 1
            }
        }
    }

    func useCurrentFrameAsInput() {
        guard let targetURL = generatedVideoURL else { return }
        let currentSeconds = player.map { CMTimeGetSeconds($0.currentTime()) } ?? 0

        Task {
            do {
                let frame = try await VideoUtils.extractFrame(from: targetURL, at: currentSeconds)
                inputImage = frame
                statusText = String(format: "Loaded frame at %.1fs as new start image.", max(0, currentSeconds))
                showToast(String(format: "Captured frame at %.1fs.", max(0, currentSeconds)))
                selectionTrigger += 1
            } catch {
                errorMessage = "Could not extract frame: \(error.localizedDescription)"
                errorTrigger += 1
            }
        }
    }

    // MARK: - Library Management

    func reloadLibrary() async {
        let items = await libraryStore.loadHistory()
        history = items
        if generatedVideoURL == nil, let latest = items.first {
            selectedHistoryItem = latest
            loadPlayer(with: libraryStore.videoURL(for: latest), autoPlay: false)
        }
        await refreshLibraryDiskUsage()
    }

    func selectHistoryItem(_ item: HistoryItem, autoPlay: Bool = true) {
        selectedHistoryItem = item
        let url = libraryStore.videoURL(for: item)
        loadPlayer(with: url, autoPlay: autoPlay)
        statusText = "Loaded clip • Seed \(item.seed)"
        selectionTrigger += 1
    }

    func remixHistoryItem(_ item: HistoryItem) {
        config.prompt = item.prompt
        config.negativePrompt = item.negativePrompt
        config.durationSeconds = min(max(0.5, (item.durationSeconds * 2).rounded() / 2), 10.0)
        config.steps = item.steps
        config.scheduler = item.scheduler
        config.seed = item.seed
        config.randomizeSeed = false
        showToast("Loaded prompt & settings from Seed \(item.seed).")
        selectionTrigger += 1
    }

    func deleteHistoryItem(_ item: HistoryItem) {
        Task {
            let updated = await libraryStore.deleteClip(item)
            history = updated
            if selectedHistoryItem?.id == item.id {
                if let next = updated.first {
                    selectHistoryItem(next, autoPlay: false)
                } else {
                    selectedHistoryItem = nil
                    generatedVideoURL = nil
                    player?.pause()
                    player = nil
                }
            }
            await refreshLibraryDiskUsage()
            showToast("Deleted clip from library.")
        }
    }

    func clearLibrary() {
        Task {
            await libraryStore.clearAll()
            history = []
            stitchSelection = []
            isStitchMode = false
            selectedHistoryItem = nil
            generatedVideoURL = nil
            player?.pause()
            player = nil
            await refreshLibraryDiskUsage()
            showToast("Cleared all saved clips.")
        }
    }

    // MARK: - Multi-Clip Stitching

    func stitchOrderIndex(for item: HistoryItem) -> Int? {
        guard let idx = stitchSelection.firstIndex(of: item.id) else { return nil }
        return idx + 1
    }

    func toggleStitchSelection(_ item: HistoryItem) {
        if !isStitchMode {
            isStitchMode = true
        }
        if let idx = stitchSelection.firstIndex(of: item.id) {
            stitchSelection.remove(at: idx)
        } else {
            stitchSelection.append(item.id)
        }
        selectionTrigger += 1
    }

    func cancelStitchMode() {
        isStitchMode = false
        stitchSelection = []
        selectionTrigger += 1
    }

    func stitchSelectedClips() {
        guard !isStitching else { return }
        let selectedItems: [HistoryItem] = stitchSelection.compactMap { id in
            history.first { $0.id == id }
        }
        guard selectedItems.count >= 2 else {
            showToast("Select at least 2 clips in order to stitch.")
            return
        }

        let urls = selectedItems.map { libraryStore.videoURL(for: $0) }
        isStitching = true
        errorMessage = nil
        statusText = "Stitching \(selectedItems.count) clips into a single MP4…"
        selectionTrigger += 1

        Task { [weak self] in
            guard let self else { return }
            defer { self.isStitching = false }

            do {
                let stitchedTempURL = try await VideoUtils.stitchVideos(urls: urls)
                var stitchedConfig = self.config
                let seedSummary = selectedItems.map { "#\($0.seed)" }.joined(separator: " → ")
                stitchedConfig.prompt = "Stitched (\(selectedItems.count) clips: \(seedSummary)) • \(selectedItems.first?.prompt ?? self.config.prompt)"
                stitchedConfig.durationSeconds = selectedItems.reduce(0) { $0 + $1.durationSeconds }

                let saved = try await self.libraryStore.saveNewClip(
                    temporaryVideoURL: stitchedTempURL,
                    config: stitchedConfig,
                    seedUsed: selectedItems.first?.seed ?? self.config.seed
                )

                self.history.insert(saved.item, at: 0)
                self.selectedHistoryItem = saved.item
                self.loadPlayer(with: saved.savedVideoURL, autoPlay: true)
                self.isStitchMode = false
                self.stitchSelection = []
                self.statusText = String(format: "Stitched %d clips (%.1fs)", selectedItems.count, saved.item.durationSeconds)
                self.showToast("Stitched \(selectedItems.count) clips into one MP4!")
                self.successTrigger += 1
                await self.refreshLibraryDiskUsage()
            } catch {
                self.errorMessage = error.localizedDescription
                self.statusText = "Clip stitching failed."
                self.errorTrigger += 1
            }
        }
    }

    func refreshLibraryDiskUsage() async {
        let bytes = await libraryStore.totalDiskUsageBytes()
        librarySizeFormatted = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    // MARK: - Export & Platform Actions

    #if os(iOS)
    func saveVideoToPhotos(url: URL? = nil) {
        guard let targetURL = url ?? generatedVideoURL else { return }
        Task {
            do {
                try await PhotosSaver.saveVideo(at: targetURL)
                showToast("Saved MP4 to Photos!")
                successTrigger += 1
            } catch {
                errorMessage = error.localizedDescription
                errorTrigger += 1
            }
        }
    }
    #endif

    #if os(macOS)
    func revealCurrentVideoInFinder() {
        guard let url = generatedVideoURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func pickImageWithPanel(forEndFrame: Bool) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .webP, .heic, .tiff]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.title = forEndFrame ? "Choose Optional End Frame" : "Choose Start Image"

        if panel.runModal() == .OK, let url = panel.url {
            loadImage(from: url, forEndFrame: forEndFrame)
        }
    }
    #endif

    // MARK: - Space Connection

    func checkSpaceConnection() async {
        spaceHealth = .checking
        let result = await backend(for: config).checkHealth(config: config)
        spaceHealth = result
    }

    var spaceBrowserURL: URL? {
        backend(for: config).browserURL(config: config)
    }

    // MARK: - Timers & Toasts

    func showToast(_ message: String) {
        toastTask?.cancel()
        toastMessage = message
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.8))
            guard !Task.isCancelled else { return }
            self?.toastMessage = nil
        }
    }

    private func startElapsedTimer() {
        timerTask?.cancel()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { break }
                self?.elapsedSeconds += 1
            }
        }
    }

    private func stopElapsedTimer() {
        timerTask?.cancel()
        timerTask = nil
    }
}
