import SwiftUI

struct SettingsView: View {
    @Environment(\.openURL) private var openURL
    @Bindable var vm: StudioViewModel

    @State private var revealToken = false
    @State private var confirmClearLibrary = false

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Hugging Face Space URL")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    TextField("https://huggingface.co/spaces/...", text: $vm.config.spaceURL)
                        .textFieldStyle(.roundedBorder)
                        #if os(iOS)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        #endif
                }

                HStack {
                    SpaceStatusPill(status: vm.spaceHealth) {
                        Task { await vm.checkSpaceConnection() }
                    }
                    Spacer()
                    Button("Test & Wake") {
                        Task { await vm.checkSpaceConnection() }
                    }
                    .disabled(vm.spaceHealth == .checking)
                }

                if case .error(let detail) = vm.spaceHealth {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                if let url = vm.spaceBrowserURL {
                    Button {
                        openURL(url)
                    } label: {
                        Label("Open Space in Browser", systemImage: "safari")
                    }
                }
            } header: {
                Text("ZeroGPU Backend")
            } footer: {
                Text("Supports full Hugging Face Space URLs, direct .hf.space links, or owner/repo shorthand.")
            }

            Section {
                HStack(spacing: 8) {
                    if revealToken {
                        TextField("hf_...", text: $vm.config.hfToken)
                            .textFieldStyle(.roundedBorder)
                            #if os(iOS)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            #endif
                    } else {
                        SecureField("hf_...", text: $vm.config.hfToken)
                            .textFieldStyle(.roundedBorder)
                    }

                    Button {
                        revealToken.toggle()
                    } label: {
                        Image(systemName: revealToken ? "eye.slash" : "eye")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }

                if !vm.config.hfToken.isEmpty {
                    Button("Remove Saved Token", role: .destructive) {
                        vm.config.hfToken = ""
                        vm.showToast("Removed HF Token from Keychain.")
                    }
                }
            } header: {
                Text("Hugging Face Token (Optional)")
            } footer: {
                Text("Stored securely in your device Keychain. Provide a Hugging Face PRO token for higher ZeroGPU quota and private Spaces.")
            }

            Section("Playback & Studio Preferences") {
                Toggle("Loop Video Previews", isOn: $vm.isLooping)
                Toggle("Append Presets to Existing Prompt", isOn: $vm.appendPresetMode)

                Button("Reset Advanced Parameters to Defaults") {
                    vm.resetAdvancedDefaults()
                }
            }

            Section {
                LabeledContent("Saved Clips", value: "\(vm.history.count)")
                LabeledContent("Storage Used", value: vm.librarySizeFormatted)

                Button("Clear All Saved Clips", role: .destructive) {
                    confirmClearLibrary = true
                }
                .disabled(vm.history.isEmpty)
            } header: {
                Text("Local Clip Library")
            }

            Section("About") {
                LabeledContent("App", value: "WAMU VFX Studio")
                LabeledContent("Engine", value: "WAN 2.2 I2V Lightning")
                LabeledContent("Platform", value: platformLabel)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
        .confirmationDialog(
            "Delete all saved VFX clips?",
            isPresented: $confirmClearLibrary,
            titleVisibility: .visible
        ) {
            Button("Delete All Clips", role: .destructive) {
                vm.clearLibrary()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes \(vm.history.count) clip(s) (\(vm.librarySizeFormatted)) from this device. Videos already saved to Photos or exported will not be affected.")
        }
    }

    private var platformLabel: String {
        #if os(macOS)
        return "macOS"
        #else
        return UIDevice.current.userInterfaceIdiom == .pad ? "iPadOS" : "iOS (iPhone)"
        #endif
    }
}
