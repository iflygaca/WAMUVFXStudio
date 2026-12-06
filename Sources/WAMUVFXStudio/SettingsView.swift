import SwiftUI

struct SettingsView: View {
    @Environment(\.openURL) private var openURL
    @Bindable var vm: StudioViewModel

    @State private var revealToken = false
    @State private var confirmClearLibrary = false

    var body: some View {
        Form {
            Section {
                Picker("Video Backend", selection: $vm.config.backend) {
                    ForEach(VideoBackendKind.allCases) { kind in
                        Text(kind.displayName).tag(kind)
                    }
                }
                .onChange(of: vm.config.backend) {
                    Task { await vm.checkSpaceConnection() }
                }
            } header: {
                Text("Backend")
            } footer: {
                Text("The Space is the quick path (4-step Lightning). Your own server runs Wan 2.2 5B with an optional LoRA; see wan22/backend/setup.md to start one.")
            }

            if vm.config.backend == .hfSpace {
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
            } else {
                serverSections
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
                LabeledContent("Engine", value: vm.config.backend == .hfSpace ? "WAN 2.2 I2V Lightning" : "WAN 2.2 TI2V 5B")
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

    @ViewBuilder
    private var serverSections: some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Text("Server URL")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                TextField("https://my-tunnel.example.com/", text: $vm.config.serverURL)
                    .textFieldStyle(.roundedBorder)
                    #if os(iOS)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    #endif
            }

            HStack(spacing: 8) {
                if revealToken {
                    TextField("Token (optional)", text: $vm.config.serverToken)
                        .textFieldStyle(.roundedBorder)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        #endif
                } else {
                    SecureField("Token (optional)", text: $vm.config.serverToken)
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

            HStack {
                SpaceStatusPill(status: vm.spaceHealth) {
                    Task { await vm.checkSpaceConnection() }
                }
                Spacer()
                Button("Test Connection") {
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
                    Label("Open Server UI in Browser", systemImage: "safari")
                }
            }
        } header: {
            Text("Your Server")
        } footer: {
            Text("Address of a running wan22 backend. Use https (a tunnel URL works); the token must match WAN_API_TOKEN on the server. The token is kept in the Keychain.")
        }

        Section {
            TextField("Hugging Face repo, e.g. owner/name", text: $vm.config.loraRepo)
                .textFieldStyle(.roundedBorder)
                #if os(iOS)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                #endif
            TextField("File, e.g. style.safetensors", text: $vm.config.loraFile)
                .textFieldStyle(.roundedBorder)
                #if os(iOS)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                #endif
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("LoRA Strength")
                    Spacer()
                    Text(String(format: "%.2f", vm.config.loraStrength))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Slider(value: $vm.config.loraStrength, in: 0.0...2.0, step: 0.05)
            }
        } header: {
            Text("LoRA (Optional)")
        } footer: {
            Text("Leave the repo or file empty to run without a LoRA. It must target Wan 2.2 5B; 14B adapters fail on the server.")
        }

        Section {
            Stepper("Inference Steps: \(vm.config.serverSteps)", value: $vm.config.serverSteps, in: 4...50)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Guidance")
                    Spacer()
                    Text(String(format: "%.1f", vm.config.serverGuidance))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Slider(value: $vm.config.serverGuidance, in: 1.0...10.0, step: 0.1)
            }
        } header: {
            Text("Generation (Own Server)")
        } footer: {
            Text("Clips are 24 fps, at most 5 seconds. The server picks 832×480 or 480×832 from your image's shape. End frames are not supported on this backend.")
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
