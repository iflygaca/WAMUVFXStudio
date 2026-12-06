import AVKit
import SwiftUI
import UniformTypeIdentifiers

enum StudioTab: Hashable {
    case studio
    case library
    case settings
}

struct ContentView: View {
    @Environment(\.openURL) private var openURL
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    @Bindable var vm: StudioViewModel

    @State private var selectedTab: StudioTab = .studio
    @State private var showMacSettingsSheet = false
    @FocusState private var isPromptFocused: Bool

    private var usesCompactPhoneLayout: Bool {
        #if os(iOS)
        return horizontalSizeClass == .compact
        #else
        return false
        #endif
    }

    var body: some View {
        Group {
            if usesCompactPhoneLayout {
                iPhoneTabLayout
            } else {
                desktopStudioLayout
            }
        }
        .overlay(alignment: .top) {
            if let toast = vm.toastMessage {
                ToastBannerView(message: toast)
                    .padding(.top, 12)
                    .zIndex(100)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: vm.toastMessage)
        .sensoryFeedback(.success, trigger: vm.successTrigger)
        .sensoryFeedback(.error, trigger: vm.errorTrigger)
        .sensoryFeedback(.selection, trigger: vm.selectionTrigger)
        .fileExporter(
            isPresented: $vm.showExportDialog,
            document: vm.activeVideoDocument,
            contentType: .mpeg4Movie,
            defaultFilename: vm.exportFilename
        ) { result in
            switch result {
            case .success(let url):
                vm.showToast("Saved to \(url.lastPathComponent)")
                vm.successTrigger += 1
            case .failure(let error):
                vm.errorMessage = "Export failed: \(error.localizedDescription)"
                vm.errorTrigger += 1
            }
        }
    }

    // MARK: - iPhone Native TabView Experience

    private var iPhoneTabLayout: some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                iPhoneStudioScrollView
            }
            .tabItem {
                Label("Studio", systemImage: "wand.and.stars")
            }
            .tag(StudioTab.studio)

            NavigationStack {
                LibraryGalleryView(vm: vm) {
                    selectedTab = .studio
                }
            }
            .tabItem {
                Label("Library", systemImage: "film.stack")
            }
            .badge(vm.history.count)
            .tag(StudioTab.library)

            NavigationStack {
                SettingsView(vm: vm)
            }
            .tabItem {
                Label("Settings", systemImage: "gearshape")
            }
            .tag(StudioTab.settings)
        }
        .sheet(isPresented: $vm.showResultSheetOnPhone) {
            NavigationStack {
                ScrollView {
                    VStack(spacing: 16) {
                        VideoStageView(vm: vm, compact: true)
                    }
                    .padding()
                }
                .navigationTitle("VFX Render")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") {
                            vm.showResultSheetOnPhone = false
                        }
                    }
                }
            }
        }
    }

    private var iPhoneStudioScrollView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if vm.isGenerating {
                    GenerationProgressOverlay(
                        stage: vm.generationStage,
                        statusText: vm.statusText,
                        elapsedTime: vm.formattedElapsedTime,
                        onCancel: { vm.cancelGeneration() }
                    )
                    .frame(maxWidth: .infinity)
                } else if vm.generatedVideoURL != nil {
                    latestResultBanner
                }

                if let errorMessage = vm.errorMessage {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                        Text(errorMessage)
                            .font(.subheadline)
                            .foregroundStyle(.red)
                        Spacer()
                        Button {
                            vm.errorMessage = nil
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption.bold())
                                .foregroundStyle(.red)
                        }
                    }
                    .padding(12)
                    .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                controlsContent(compact: true)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 100)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            iPhoneBottomGenerateBar
        }
        .navigationTitle("WAMU VFX")
        .toolbar {
            ToolbarItem(placement: .automatic) {
                SpaceStatusPill(status: vm.spaceHealth) {
                    Task { await vm.checkSpaceConnection() }
                }
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    isPromptFocused = false
                }
            }
        }
    }

    private var latestResultBanner: some View {
        Button {
            vm.showResultSheetOnPhone = true
        } label: {
            HStack(spacing: 12) {
                if let item = vm.selectedHistoryItem {
                    ClipThumbnailView(thumbnailURL: vm.libraryStore.thumbnailURL(for: item))
                        .frame(width: 64, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                } else {
                    Image(systemName: "play.circle.fill")
                        .font(.title)
                        .foregroundStyle(Color.accentColor)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Latest Render Ready")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(vm.statusText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(10)
            .adaptiveGlassSurface(cornerRadius: 14)
        }
        .buttonStyle(.plain)
    }

    private var iPhoneBottomGenerateBar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                if vm.isGenerating {
                    Button(role: .destructive) {
                        vm.cancelGeneration()
                    } label: {
                        Label("Cancel", systemImage: "stop.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .adaptiveGlassButtonStyle()
                } else {
                    Button {
                        isPromptFocused = false
                        vm.generate()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "bolt.fill")
                            Text("Generate VFX (\(String(format: "%.1fs", vm.config.durationSeconds)))")
                                .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    }
                    .adaptiveProminentButtonStyle()
                    .disabled(!vm.canGenerate)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.bar)
        }
    }

    // MARK: - macOS & iPad Regular Split Studio Workspace

    private var desktopStudioLayout: some View {
        NavigationSplitView {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("WAMU VisualEffects")
                            .font(.title2.bold())
                        Text(vm.config.backend == .hfSpace ? "WAN 2.2 I2V Lightning • ZeroGPU 4-Step Studio" : "WAN 2.2 5B • your own server")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    controlsContent(compact: false)

                    generateActionButton
                }
                .padding(18)
            }
            .navigationSplitViewColumnWidth(min: 370, ideal: 430, max: 520)
        } detail: {
            VStack(spacing: 14) {
                VideoStageView(vm: vm, compact: false)
                HistoryFilmstripView(vm: vm)
            }
            .padding(20)
        }
        #if os(macOS)
        .frame(minWidth: 980, minHeight: 700)
        #endif
        .toolbar {
            ToolbarItem(placement: .automatic) {
                SpaceStatusPill(status: vm.spaceHealth) {
                    Task { await vm.checkSpaceConnection() }
                }
            }

            ToolbarItem(placement: .automatic) {
                Button {
                    showMacSettingsSheet = true
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
            }

            if let url = vm.spaceBrowserURL {
                ToolbarItem(placement: .automatic) {
                    Button {
                        openURL(url)
                    } label: {
                        Label(vm.config.backend == .hfSpace ? "Open Space" : "Open Server UI", systemImage: "safari")
                    }
                }
            }
        }
        .sheet(isPresented: $showMacSettingsSheet) {
            NavigationStack {
                SettingsView(vm: vm)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showMacSettingsSheet = false }
                        }
                    }
            }
            #if os(macOS)
            .frame(minWidth: 500, minHeight: 540)
            #endif
        }
    }

    // MARK: - Shared Controls Stack

    @ViewBuilder
    private func controlsContent(compact: Bool) -> some View {
        ImageSlotCard(
            title: "Start Image",
            subtitle: "First frame to animate",
            image: vm.inputImage,
            height: compact ? 190 : 176,
            onImageData: { vm.loadImage(from: $0, forEndFrame: false) },
            onImageURL: { vm.loadImage(from: $0, forEndFrame: false) },
            onImageCaptured: { vm.setImage($0, forEndFrame: false) },
            onPaste: { vm.pasteImage(forEndFrame: false) },
            onClear: { vm.inputImage = nil },
            onMacPanelPick: macPanelPickerClosure(forEndFrame: false)
        )

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Prompt")
                    .font(.headline)
                Spacer()
                if !vm.config.prompt.isEmpty {
                    Button("Clear") {
                        vm.config.prompt = ""
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .buttonStyle(.plain)
                }
            }

            TextEditor(text: $vm.config.prompt)
                .font(.body)
                .focused($isPromptFocused)
                .frame(minHeight: compact ? 86 : 82, maxHeight: 120)
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(isPromptFocused ? Color.accentColor : Color.secondary.opacity(0.25), lineWidth: 1)
                )

            CameraMotionChipsView(
                isActive: { vm.isMotionChipActive($0) },
                onToggle: { vm.toggleMotionChip($0) }
            )
        }

        PresetBrowserView(
            appendMode: $vm.appendPresetMode,
            onSelect: { vm.applyPreset($0) }
        )

        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("Duration", systemImage: "timer")
                    .font(.headline)
                Spacer()
                Text(String(format: "%.1f s", vm.config.durationSeconds))
                    .font(.subheadline.monospacedDigit().weight(.semibold))
                    .foregroundStyle(Color.accentColor)
            }
            Slider(value: $vm.config.durationSeconds, in: 0.5...10.0, step: 0.5)
            HStack {
                Text("0.5s Quick")
                Spacer()
                Text("3.0s Sweet Spot")
                Spacer()
                Text("10.0s Long")
            }
            .font(.caption2)
            .foregroundStyle(.tertiary)
        }
        .padding(12)
        .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

        DisclosureGroup(isExpanded: $vm.showAdvanced) {
            advancedSettingsBody(compact: compact)
                .padding(.top, 10)
        } label: {
            Label("Advanced & End Frame", systemImage: "slider.horizontal.3")
                .font(.headline)
        }
        .padding(12)
        .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    @ViewBuilder
    private func advancedSettingsBody(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ImageSlotCard(
                title: "End Frame (Optional)",
                subtitle: "Guide where the animation lands",
                image: vm.lastImage,
                height: 124,
                onImageData: { vm.loadImage(from: $0, forEndFrame: true) },
                onImageURL: { vm.loadImage(from: $0, forEndFrame: true) },
                onImageCaptured: { vm.setImage($0, forEndFrame: true) },
                onPaste: { vm.pasteImage(forEndFrame: true) },
                onClear: { vm.lastImage = nil },
                onMacPanelPick: macPanelPickerClosure(forEndFrame: true)
            )

            if vm.inputImage != nil && vm.lastImage != nil {
                Button {
                    vm.swapFrames()
                } label: {
                    Label("Swap Start & End Frames", systemImage: "arrow.up.arrow.down")
                        .frame(maxWidth: .infinity)
                }
                .adaptiveGlassButtonStyle()
                .controlSize(.small)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Negative Prompt")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                TextField("Artifacts to avoid…", text: $vm.config.negativePrompt, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(2...3)
            }

            if vm.config.backend == .wanServer {
                Text("Steps, guidance and LoRA for your own server are in Settings.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
            Stepper("Inference Steps: \(vm.config.steps)", value: $vm.config.steps, in: 1...10)
            Stepper("Video Quality: \(vm.config.quality)", value: $vm.config.quality, in: 1...10)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Guidance (High)")
                        .font(.caption)
                    Spacer()
                    Text(String(format: "%.1f", vm.config.guidanceScale))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(value: $vm.config.guidanceScale, in: 0.0...5.0, step: 0.1)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Guidance (Low)")
                        .font(.caption)
                    Spacer()
                    Text(String(format: "%.1f", vm.config.guidanceScale2))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(value: $vm.config.guidanceScale2, in: 0.0...5.0, step: 0.1)
            }

            VStack(alignment: .leading, spacing: 4) {
                Picker("Scheduler", selection: $vm.config.scheduler) {
                    ForEach(WanScheduler.allCases) { sched in
                        Text(sched.displayName).tag(sched)
                    }
                }
                Text(vm.config.scheduler.shortNote)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Flow Shift")
                        .font(.caption)
                    Spacer()
                    Text(String(format: "%.1f", vm.config.flowShift))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(value: $vm.config.flowShift, in: 0.5...15.0, step: 0.1)
            }
            }

            HStack {
                TextField("Seed", value: $vm.config.seed, format: .number)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 110)
                    .disabled(vm.config.randomizeSeed)
                Spacer()
                Toggle("Random Seed", isOn: $vm.config.randomizeSeed)
            }

            Button("Reset Advanced Defaults") {
                vm.resetAdvancedDefaults()
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private var generateActionButton: some View {
        HStack(spacing: 10) {
            if vm.isGenerating {
                Button(role: .destructive) {
                    vm.cancelGeneration()
                } label: {
                    Label("Cancel Render (\(vm.formattedElapsedTime))", systemImage: "stop.fill")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .adaptiveGlassButtonStyle()
            } else {
                Button {
                    vm.generate()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "bolt.fill")
                        Text("Generate VFX Video")
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .adaptiveProminentButtonStyle()
                .disabled(!vm.canGenerate)
            }
        }
    }

    #if os(macOS)
    private func macPanelPickerClosure(forEndFrame: Bool) -> (() -> Void)? {
        { vm.pickImageWithPanel(forEndFrame: forEndFrame) }
    }
    #else
    private func macPanelPickerClosure(forEndFrame: Bool) -> (() -> Void)? {
        nil
    }
    #endif
}

#if DEBUG && !SWIFT_PACKAGE
#Preview("WAMU VFX Studio") {
    ContentView(vm: StudioViewModel())
}
#endif

#if os(iOS)
#Preview("iPhone Compact", traits: .fixedLayout(width: 393, height: 852)) {
    ContentView(vm: StudioViewModel())
        .environment(\.horizontalSizeClass, .compact)
}
#endif
