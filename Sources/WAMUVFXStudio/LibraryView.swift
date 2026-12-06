import AVKit
import SwiftUI

// MARK: - Async Disk Thumbnail Loader

struct ClipThumbnailView: View {
    let thumbnailURL: URL?
    @State private var loadedImage: PlatformImage?

    var body: some View {
        ZStack {
            Color.black.opacity(0.85)
            if let loadedImage {
                Image(platformImage: loadedImage)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "film")
                    .font(.title2)
                    .foregroundStyle(.white.opacity(0.45))
            }
        }
        .clipped()
        .task(id: thumbnailURL) {
            guard let thumbnailURL else {
                loadedImage = nil
                return
            }
            loadedImage = await Task.detached(priority: .utility) {
                guard let data = try? Data(contentsOf: thumbnailURL) else { return nil }
                return PlatformImage.fromData(data)
            }.value
        }
    }
}

// MARK: - Compact Horizontal Filmstrip (macOS / iPad Cinema Stage Tray)

struct HistoryFilmstripView: View {
    @Bindable var vm: StudioViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Recent Renders (\(vm.history.count))", systemImage: "film.stack")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(vm.librarySizeFormatted)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.tertiary)
            }

            if vm.history.isEmpty {
                Text("Generated clips will automatically save here so you can replay, remix, or extend them anytime.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(vm.history) { item in
                            let isSelected = vm.selectedHistoryItem?.id == item.id
                            Button {
                                vm.selectHistoryItem(item)
                            } label: {
                                ZStack(alignment: .bottomLeading) {
                                    ClipThumbnailView(thumbnailURL: vm.libraryStore.thumbnailURL(for: item))
                                        .frame(width: 132, height: 78)
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                                    LinearGradient(
                                        colors: [.clear, .black.opacity(0.75)],
                                        startPoint: .center,
                                        endPoint: .bottom
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                                    HStack {
                                        Text(String(format: "%.1fs", item.durationSeconds))
                                            .font(.caption2.monospacedDigit().weight(.semibold))
                                        Spacer()
                                        Text("#\(item.seed)")
                                            .font(.caption2.monospacedDigit())
                                            .lineLimit(1)
                                    }
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 5)
                                }
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(isSelected ? Color.accentColor : Color.white.opacity(0.15), lineWidth: isSelected ? 2.5 : 1)
                                )
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button {
                                    vm.selectHistoryItem(item)
                                } label: {
                                    Label("Play Clip", systemImage: "play.fill")
                                }

                                Button {
                                    vm.useLastFrameAsInput(from: item)
                                } label: {
                                    Label("Extend from Last Frame", systemImage: "arrow.uturn.backward.circle")
                                }

                                Button {
                                    vm.remixHistoryItem(item)
                                } label: {
                                    Label("Remix Prompt & Settings", systemImage: "slider.horizontal.3")
                                }

                                ShareLink(item: vm.libraryStore.videoURL(for: item)) {
                                    Label("Share MP4", systemImage: "square.and.arrow.up")
                                }

                                Divider()

                                Button(role: .destructive) {
                                    vm.deleteHistoryItem(item)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .padding(12)
        .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - Full Clip Library Gallery (iPhone Tab & Full Browser)

struct LibraryGalleryView: View {
    @Bindable var vm: StudioViewModel
    let onSwitchToStudio: () -> Void

    @State private var searchText = ""
    @State private var previewItem: HistoryItem?

    private var filteredHistory: [HistoryItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return vm.history }
        return vm.history.filter {
            $0.prompt.localizedCaseInsensitiveContains(query) ||
            String($0.seed).contains(query) ||
            $0.scheduler.displayName.localizedCaseInsensitiveContains(query)
        }
    }

    private let columns = [
        GridItem(.adaptive(minimum: 158), spacing: 12)
    ]

    var body: some View {
        Group {
            if vm.history.isEmpty {
                ContentUnavailableView(
                    "No VFX Clips Yet",
                    systemImage: "film.stack",
                    description: Text("Generated videos automatically appear in your Studio Library for playback, remixing, and chaining.")
                )
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(filteredHistory) { item in
                            libraryCard(for: item)
                        }
                    }
                    .padding()
                }
                .searchable(text: $searchText, prompt: "Search prompts or seeds")
            }
        }
        .navigationTitle("Library")
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Text(vm.librarySizeFormatted)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .sheet(item: $previewItem) { item in
            ClipDetailSheet(
                vm: vm,
                item: item,
                onExtend: {
                    vm.useLastFrameAsInput(from: item)
                    previewItem = nil
                    onSwitchToStudio()
                },
                onRemix: {
                    vm.remixHistoryItem(item)
                    previewItem = nil
                    onSwitchToStudio()
                }
            )
        }
    }

    private func libraryCard(for item: HistoryItem) -> some View {
        Button {
            vm.selectHistoryItem(item, autoPlay: true)
            previewItem = item
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .bottomLeading) {
                    ClipThumbnailView(thumbnailURL: vm.libraryStore.thumbnailURL(for: item))
                        .frame(height: 120)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                    LinearGradient(
                        colors: [.clear, .black.opacity(0.75)],
                        startPoint: .center,
                        endPoint: .bottom
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                    HStack {
                        Label(String(format: "%.1fs", item.durationSeconds), systemImage: "play.fill")
                            .font(.caption2.monospacedDigit().weight(.semibold))
                        Spacer()
                        Text("Seed \(item.seed)")
                            .font(.caption2.monospacedDigit())
                            .lineLimit(1)
                    }
                    .foregroundStyle(.white)
                    .padding(8)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(item.shortPrompt)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    Text(item.createdAt, style: .relative)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 4)
                .padding(.bottom, 4)
            }
            .padding(6)
            .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                vm.useLastFrameAsInput(from: item)
                onSwitchToStudio()
            } label: {
                Label("Extend from Last Frame", systemImage: "arrow.uturn.backward.circle")
            }

            Button {
                vm.remixHistoryItem(item)
                onSwitchToStudio()
            } label: {
                Label("Remix Prompt & Settings", systemImage: "slider.horizontal.3")
            }

            #if os(iOS)
            Button {
                vm.saveVideoToPhotos(url: vm.libraryStore.videoURL(for: item))
            } label: {
                Label("Save to Photos", systemImage: "square.and.arrow.down")
            }
            #endif

            ShareLink(item: vm.libraryStore.videoURL(for: item)) {
                Label("Share MP4", systemImage: "square.and.arrow.up")
            }

            Divider()

            Button(role: .destructive) {
                vm.deleteHistoryItem(item)
            } label: {
                Label("Delete Clip", systemImage: "trash")
            }
        }
    }
}

// MARK: - Clip Detail Player Sheet (iPhone / iPad)

struct ClipDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var vm: StudioViewModel
    let item: HistoryItem
    let onExtend: () -> Void
    let onRemix: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VideoStageView(vm: vm, compact: true)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Prompt")
                            .font(.headline)
                        Text(item.prompt)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                        HStack(spacing: 12) {
                            Label(String(format: "%.1fs", item.durationSeconds), systemImage: "clock")
                            Label("\(item.steps) steps", systemImage: "bolt.fill")
                            Label(item.scheduler.displayName, systemImage: "waveform")
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                    HStack(spacing: 10) {
                        Button(action: onExtend) {
                            Label("Extend Clip", systemImage: "arrow.uturn.backward.circle")
                                .frame(maxWidth: .infinity)
                        }
                        .adaptiveGlassButtonStyle()

                        Button(action: onRemix) {
                            Label("Remix Settings", systemImage: "slider.horizontal.3")
                                .frame(maxWidth: .infinity)
                        }
                        .adaptiveGlassButtonStyle()
                    }
                }
                .padding()
            }
            .navigationTitle("Seed \(item.seed)")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
