import AVKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Adaptive Liquid Glass Styling

extension View {
    @ViewBuilder
    func adaptiveGlassSurface(cornerRadius: CGFloat = 16) -> some View {
        if #available(iOS 26.0, macOS 26.0, *) {
            self.glassEffect(.regular, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            self
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
        }
    }

    @ViewBuilder
    func adaptiveGlassCapsule() -> some View {
        if #available(iOS 26.0, macOS 26.0, *) {
            self.glassEffect(.regular, in: Capsule())
        } else {
            self
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.1), lineWidth: 1))
        }
    }

    @ViewBuilder
    func adaptiveProminentButtonStyle() -> some View {
        if #available(iOS 26.0, macOS 26.0, *) {
            self.buttonStyle(.glassProminent)
        } else {
            self.buttonStyle(.borderedProminent)
        }
    }

    @ViewBuilder
    func adaptiveGlassButtonStyle() -> some View {
        if #available(iOS 26.0, macOS 26.0, *) {
            self.buttonStyle(.glass)
        } else {
            self.buttonStyle(.bordered)
        }
    }
}

// MARK: - Space Status Pill

struct SpaceStatusPill: View {
    let status: SpaceHealthStatus
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 6) {
                if status == .checking {
                    ProgressView()
                        .controlSize(.mini)
                } else {
                    Circle()
                        .fill(status.tintColor)
                        .frame(width: 8, height: 8)
                }
                Text(status.label)
                    .font(.caption.weight(.medium))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .adaptiveGlassCapsule()
        }
        .buttonStyle(.plain)
        .help("Tap to test or wake the Hugging Face Space")
    }
}

// MARK: - Image Slot Card (Cross-Platform: Photos, Camera, Files, Paste, Drag & Drop)

struct ImageSlotCard: View {
    let title: String
    let subtitle: String
    let image: PlatformImage?
    var height: CGFloat = 176
    let onImageData: (Data) -> Void
    let onImageURL: (URL) -> Void
    let onImageCaptured: (PlatformImage) -> Void
    let onPaste: () -> Void
    let onClear: () -> Void
    var onMacPanelPick: (() -> Void)? = nil

    @State private var photosItem: PhotosPickerItem?
    @State private var showFileImporter = false
    @State private var showCamera = false
    @State private var isDropTargeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.headline)
                    if let image, !image.resolutionLabel.isEmpty {
                        Text(image.resolutionLabel)
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    } else {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                if image != nil {
                    Button(role: .destructive, action: onClear) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear \(title)")
                }

                sourceMenu
            }

            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isDropTargeted ? Color.accentColor.opacity(0.14) : Color.secondary.opacity(0.08))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(
                                isDropTargeted ? Color.accentColor : Color.secondary.opacity(0.32),
                                style: StrokeStyle(lineWidth: isDropTargeted ? 2 : 1.2, dash: image == nil ? [6, 5] : [])
                            )
                    )

                if let image {
                    Image(platformImage: image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .padding(8)
                } else {
                    emptyPlaceholder
                }
            }
            .frame(height: height)
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .dropDestination(for: Data.self) { items, _ in
                guard let first = items.first, PlatformImage.fromData(first) != nil else { return false }
                onImageData(first)
                return true
            } isTargeted: { targeted in
                isDropTargeted = targeted
            }
            .onDrop(of: [.fileURL, .image], isTargeted: $isDropTargeted) { providers in
                handleDrop(providers: providers)
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.image],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let first = urls.first {
                    onImageURL(first)
                }
            }
            .onChange(of: photosItem) { _, newValue in
                guard let newValue else { return }
                Task {
                    if let data = try? await newValue.loadTransferable(type: Data.self) {
                        onImageData(data)
                    }
                    photosItem = nil
                }
            }
            #if os(iOS)
            .fullScreenCover(isPresented: $showCamera) {
                CameraPickerView { captured in
                    onImageCaptured(captured)
                }
                .ignoresSafeArea()
            }
            #endif
        }
    }

    @ViewBuilder
    private var emptyPlaceholder: some View {
        #if os(iOS)
        PhotosPicker(selection: $photosItem, matching: .images, photoLibrary: .shared()) {
            VStack(spacing: 8) {
                Image(systemName: "photo.badge.plus")
                    .font(.system(size: 28, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                Text("Tap to pick from Photos")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                Text("Or use Camera, Files, or Paste above")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(.plain)
        #else
        VStack(spacing: 8) {
            Image(systemName: "photo.badge.plus")
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(Color.accentColor)
            Text("Drop an image here or click to choose")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
            Text("PNG, JPG, HEIC, WebP • Paste with ⌘V")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onTapGesture {
            if let onMacPanelPick {
                onMacPanelPick()
            } else {
                showFileImporter = true
            }
        }
        #endif
    }

    @ViewBuilder
    private var sourceMenu: some View {
        HStack(spacing: 6) {
            PhotosPicker(selection: $photosItem, matching: .images) {
                Label("Photos", systemImage: "photo.on.rectangle")
                    .labelStyle(.iconOnly)
                    .font(.callout)
            }
            .adaptiveGlassButtonStyle()
            .controlSize(.small)
            .help("Choose from Photos Library")

            #if os(iOS)
            if CameraPickerView.isCameraAvailable {
                Button {
                    showCamera = true
                } label: {
                    Label("Camera", systemImage: "camera")
                        .labelStyle(.iconOnly)
                        .font(.callout)
                }
                .adaptiveGlassButtonStyle()
                .controlSize(.small)
            }
            #endif

            Menu {
                Button {
                    #if os(macOS)
                    if let onMacPanelPick {
                        onMacPanelPick()
                    } else {
                        showFileImporter = true
                    }
                    #else
                    showFileImporter = true
                    #endif
                } label: {
                    Label("Browse Files…", systemImage: "folder")
                }

                Button(action: onPaste) {
                    Label("Paste from Clipboard", systemImage: "doc.on.clipboard")
                }

                if image != nil {
                    Divider()
                    Button(role: .destructive, action: onClear) {
                        Label("Clear Image", systemImage: "trash")
                    }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.callout)
            }
            .menuStyle(.borderlessButton)
            .frame(width: 28, height: 28)
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }

        if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                let resolvedURL: URL?
                if let url = item as? URL {
                    resolvedURL = url
                } else if let data = item as? Data {
                    resolvedURL = URL(dataRepresentation: data, relativeTo: nil)
                } else {
                    resolvedURL = nil
                }
                if let resolvedURL {
                    Task { @MainActor in
                        onImageURL(resolvedURL)
                    }
                }
            }
            return true
        }

        if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                if let data {
                    Task { @MainActor in
                        onImageData(data)
                    }
                }
            }
            return true
        }

        return false
    }
}

// MARK: - Camera Motion Chips

struct CameraMotionChipsView: View {
    let isActive: (CameraMotionChip) -> Bool
    let onToggle: (CameraMotionChip) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(CameraMotionChip.all) { chip in
                    let active = isActive(chip)
                    Button {
                        onToggle(chip)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: chip.icon)
                                .font(.caption)
                            Text(chip.label)
                                .font(.caption.weight(.medium))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            active
                                ? Color.accentColor.opacity(0.22)
                                : Color.secondary.opacity(0.1),
                            in: Capsule()
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(active ? Color.accentColor : Color.clear, lineWidth: 1)
                        )
                        .foregroundStyle(active ? Color.accentColor : .primary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }
}

// MARK: - VFX Preset Browser

struct PresetBrowserView: View {
    @Binding var appendMode: Bool
    let onSelect: (VFXPreset) -> Void

    @State private var selectedCategory: VFXCategory = .all

    private var filteredPresets: [VFXPreset] {
        if selectedCategory == .all {
            return VFXPreset.all
        }
        return VFXPreset.all.filter { $0.category == selectedCategory }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("VFX Presets")
                    .font(.headline)
                Spacer()
                Toggle("Append", isOn: $appendMode)
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .labelsHidden()
                Text(appendMode ? "Append" : "Replace")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(VFXCategory.allCases) { category in
                        let selected = selectedCategory == category
                        Button {
                            withAnimation(.snappy(duration: 0.2)) {
                                selectedCategory = category
                            }
                        } label: {
                            Label(category.rawValue, systemImage: category.icon)
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    selected ? Color.accentColor : Color.secondary.opacity(0.12),
                                    in: Capsule()
                                )
                                .foregroundStyle(selected ? .white : .primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(filteredPresets) { preset in
                        Button {
                            onSelect(preset)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Image(systemName: preset.icon)
                                        .font(.title3)
                                        .foregroundStyle(preset.tintColor)
                                        .frame(width: 30, height: 30)
                                        .background(preset.tintColor.opacity(0.15), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    Spacer()
                                    if let dur = preset.suggestedDuration {
                                        Text(String(format: "%.1fs", dur))
                                            .font(.caption2.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                }

                                Text(preset.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                Text(preset.subtitle)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .padding(10)
                            .frame(width: 152, alignment: .leading)
                            .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(preset.tintColor.opacity(0.24), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }
}

// MARK: - Generation Progress Overlay

struct GenerationProgressOverlay: View {
    let stage: GenerationStage
    let statusText: String
    let elapsedTime: String
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .stroke(Color.accentColor.opacity(0.2), lineWidth: 4)
                    .frame(width: 64, height: 64)
                ProgressView()
                    .controlSize(.large)
            }

            VStack(spacing: 6) {
                Text(statusText)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                Text("Elapsed \(elapsedTime)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                ForEach(GenerationStage.activeSteps, id: \.rawValue) { step in
                    let isDone = stage.rawValue > step.rawValue
                    let isCurrent = stage == step
                    VStack(spacing: 4) {
                        Image(systemName: isDone ? "checkmark.circle.fill" : step.icon)
                            .font(.callout)
                            .foregroundStyle(isDone ? .green : (isCurrent ? Color.accentColor : .secondary.opacity(0.5)))
                        Text(step.title)
                            .font(.caption2.weight(isCurrent ? .semibold : .regular))
                            .foregroundStyle(isCurrent ? .primary : .secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 8)

            Button(role: .destructive, action: onCancel) {
                Label("Cancel Render", systemImage: "stop.circle")
                    .font(.subheadline.weight(.medium))
            }
            .adaptiveGlassButtonStyle()
        }
        .padding(24)
        .frame(maxWidth: 360)
        .adaptiveGlassSurface(cornerRadius: 22)
        .shadow(color: .black.opacity(0.2), radius: 24, y: 10)
    }
}

// MARK: - Video Cinema Stage

struct VideoStageView: View {
    @Bindable var vm: StudioViewModel
    var compact: Bool = false

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.black.opacity(0.9))

                if let player = vm.player {
                    VideoPlayer(player: player)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "film.stack")
                            .font(.system(size: compact ? 38 : 52, weight: .light))
                            .foregroundStyle(.white.opacity(0.45))
                        Text("Your VFX render will appear here")
                            .font(compact ? .subheadline.weight(.medium) : .title3.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.85))
                        Text("Pick a start frame, tune your prompt, and tap Generate.")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.55))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }
                }

                if vm.isGenerating {
                    Color.black.opacity(0.55)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    GenerationProgressOverlay(
                        stage: vm.generationStage,
                        statusText: vm.statusText,
                        elapsedTime: vm.formattedElapsedTime,
                        onCancel: { vm.cancelGeneration() }
                    )
                    .padding()
                }
            }
            .frame(maxWidth: .infinity, minHeight: compact ? 260 : 380, maxHeight: .infinity)
            .overlay(alignment: .topTrailing) {
                if vm.generatedVideoURL != nil && !vm.isGenerating {
                    HStack(spacing: 8) {
                        if let item = vm.selectedHistoryItem {
                            Text("Seed \(item.seed)")
                                .font(.caption2.monospacedDigit().weight(.medium))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .adaptiveGlassCapsule()
                        }

                        Button {
                            vm.isLooping.toggle()
                        } label: {
                            Label(vm.isLooping ? "Loop On" : "Loop Off", systemImage: "repeat")
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .foregroundStyle(vm.isLooping ? Color.accentColor : .primary)
                                .adaptiveGlassCapsule()
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(12)
                }
            }

            if let errorMessage = vm.errorMessage {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                    Text(errorMessage)
                        .font(.callout)
                        .foregroundStyle(.red)
                    Spacer()
                    Button {
                        vm.errorMessage = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption.bold())
                            .foregroundStyle(.red.opacity(0.75))
                    }
                    .buttonStyle(.plain)
                }
                .padding(12)
                .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            actionBar
        }
    }

    @ViewBuilder
    private var actionBar: some View {
        let hasVideo = vm.generatedVideoURL != nil

        if compact {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    Button {
                        vm.useLastFrameAsInput()
                    } label: {
                        Label("Extend", systemImage: "arrow.uturn.backward.circle")
                            .frame(maxWidth: .infinity)
                    }
                    .adaptiveGlassButtonStyle()
                    .disabled(!hasVideo || vm.isGenerating)

                    Button {
                        vm.useCurrentFrameAsInput()
                    } label: {
                        Label("Grab Frame", systemImage: "camera.viewfinder")
                            .frame(maxWidth: .infinity)
                    }
                    .adaptiveGlassButtonStyle()
                    .disabled(!hasVideo || vm.isGenerating)
                }

                HStack(spacing: 8) {
                    #if os(iOS)
                    Button {
                        vm.saveVideoToPhotos()
                    } label: {
                        Label("Save to Photos", systemImage: "square.and.arrow.down")
                            .frame(maxWidth: .infinity)
                    }
                    .adaptiveProminentButtonStyle()
                    .disabled(!hasVideo)
                    #endif

                    if let videoURL = vm.generatedVideoURL {
                        ShareLink(item: videoURL) {
                            Label("Share", systemImage: "square.and.arrow.up")
                                .frame(maxWidth: .infinity)
                        }
                        .adaptiveGlassButtonStyle()
                    }
                }
            }
        } else {
            HStack(spacing: 10) {
                Text(vm.statusText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer()

                Button {
                    vm.useCurrentFrameAsInput()
                } label: {
                    Label("Use Current Frame", systemImage: "camera.viewfinder")
                }
                .adaptiveGlassButtonStyle()
                .disabled(!hasVideo || vm.isGenerating)

                Button {
                    vm.useLastFrameAsInput()
                } label: {
                    Label("Extend Last Frame", systemImage: "arrow.uturn.backward.circle")
                }
                .adaptiveGlassButtonStyle()
                .disabled(!hasVideo || vm.isGenerating)

                #if os(macOS)
                Button {
                    vm.revealCurrentVideoInFinder()
                } label: {
                    Label("Finder", systemImage: "folder")
                }
                .adaptiveGlassButtonStyle()
                .disabled(!hasVideo)
                #endif

                if let videoURL = vm.generatedVideoURL {
                    ShareLink(item: videoURL) {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    .adaptiveGlassButtonStyle()
                }

                Button {
                    vm.showExportDialog = true
                } label: {
                    Label("Save MP4", systemImage: "square.and.arrow.down")
                }
                .adaptiveProminentButtonStyle()
                .disabled(!hasVideo)
            }
        }
    }
}

// MARK: - Toast Banner

struct ToastBannerView: View {
    let message: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
            Text(message)
                .font(.subheadline.weight(.medium))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .adaptiveGlassCapsule()
        .shadow(color: .black.opacity(0.18), radius: 12, y: 6)
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}
