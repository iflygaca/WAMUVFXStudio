import SwiftUI

#if os(macOS)
import AppKit
#endif

@main
struct WAMUVFXStudioApp: App {
    @State private var viewModel = StudioViewModel()

    init() {
        #if os(macOS)
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
        #endif
    }

    var body: some Scene {
        WindowGroup("WAMU VFX Studio") {
            ContentView(vm: viewModel)
        }
        #if os(macOS)
        .windowResizability(.contentMinSize)
        .commands {
            CommandMenu("Studio") {
                Button("Generate VFX Video") {
                    viewModel.generate()
                }
                .keyboardShortcut("g", modifiers: .command)
                .disabled(!viewModel.canGenerate)

                Button("Cancel Generation") {
                    viewModel.cancelGeneration()
                }
                .keyboardShortcut(".", modifiers: .command)
                .disabled(!viewModel.isGenerating)

                Divider()

                Button("Paste Start Image") {
                    viewModel.pasteImage(forEndFrame: false)
                }
                .keyboardShortcut("v", modifiers: [.command, .shift])

                Button("Extend from Last Frame") {
                    viewModel.useLastFrameAsInput()
                }
                .keyboardShortcut("e", modifiers: .command)
                .disabled(viewModel.generatedVideoURL == nil || viewModel.isGenerating)

                Button("Save MP4…") {
                    viewModel.showExportDialog = true
                }
                .keyboardShortcut("s", modifiers: .command)
                .disabled(viewModel.generatedVideoURL == nil)
            }
        }
        #endif

        #if os(macOS)
        Settings {
            SettingsView(vm: viewModel)
                .frame(minWidth: 460, minHeight: 500)
        }
        #endif
    }
}
