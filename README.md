# WAMU VFX Studio

Native macOS SwiftUI app for generating 4-step Image-to-Video visual effects powered by the [`flygaca/wamu-wan22-i2v-lightning`](https://huggingface.co/spaces/flygaca/wamu-wan22-i2v-lightning) Hugging Face Space ([`TestOrganizationPleaseIgnore/WAMU-Merge-VisualEffects_WAN2.2_I2V_LIGHTNING`](https://huggingface.co/TestOrganizationPleaseIgnore/WAMU-Merge-VisualEffects_WAN2.2_I2V_LIGHTNING)).

## Features

- Native macOS SwiftUI interface (macOS 14.0+, Swift 6.0)
- Start image and optional end-frame pickers
- One-click VFX prompt presets (*Cinematic Particles*, *Energy Surge*, *Smoke & Fire*, *Time-Lapse Atmosphere*)
- Full advanced controls (duration, Lightning steps, dual guidance scales, scheduler, flow shift, quality, seed, optional HF token)
- Gradio 6 upload & SSE client (`GradioClient.swift`)
- Native `AVKit` video playback, MP4 export, and **Use Last Frame** extraction for chaining clips

## Video backends

Settings > **Backend** switches where clips are generated:

| | Hugging Face Space | My own server |
|---|---|---|
| Model | Wan 2.2 I2V Lightning (4 steps) | Wan 2.2 TI2V 5B (~30 steps) + optional LoRA |
| Needs | nothing (ZeroGPU quota applies) | a running `wan22/backend` (Kaggle/Colab T4 or any CUDA card) |
| End frame | yes | no (the server refuses it with a clear error) |
| Settings | Space URL, HF token | server URL, token, LoRA repo/file/strength, steps, guidance |

Both implement the `VideoBackend` protocol (`VideoBackend.swift`); `WanServerClient.swift` speaks the
polling job API documented in `wan22/CONTRACT.md`. Use an `https` URL (a tunnel works): plain `http` to
a non-local host is blocked by App Transport Security. The server token lives in the Keychain.

## Open & Build

- **Xcode**: Open `WAMUVFXStudio.xcodeproj` (shared `WAMUVFXStudio` scheme) or `Package.swift` and press **Run (`⌘R`)**.
- **Command Line (SwiftPM)**:
  ```bash
  swift build -c release
  ```

## Automated CI & Releases

- **CI (`.github/workflows/ci.yml`)**: Builds macOS (Xcode Release + SwiftPM) and iOS Simulator on every push and PR, uploading a signed `WAMUVFXStudio-macOS.zip` artifact on `main`.
- **Releases (`.github/workflows/release.yml`)**: Push a version tag (`git tag v1.0.0 && git push origin v1.0.0`) or trigger manually from GitHub Actions to publish a GitHub Release with `WAMUVFXStudio-<tag>-macOS.dmg`, `.zip`, and `SHA256SUMS.txt`.
