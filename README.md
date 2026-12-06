# WAMU VFX Studio

Native macOS SwiftUI app for generating 4-step Image-to-Video visual effects powered by the [`flygaca/wamu-wan22-i2v-lightning`](https://huggingface.co/spaces/flygaca/wamu-wan22-i2v-lightning) Hugging Face Space ([`TestOrganizationPleaseIgnore/WAMU-Merge-VisualEffects_WAN2.2_I2V_LIGHTNING`](https://huggingface.co/TestOrganizationPleaseIgnore/WAMU-Merge-VisualEffects_WAN2.2_I2V_LIGHTNING)).

## Features

- Native macOS SwiftUI interface (macOS 14.0+, Swift 6.0)
- Start image and optional end-frame pickers
- One-click VFX prompt presets (*Cinematic Particles*, *Energy Surge*, *Smoke & Fire*, *Time-Lapse Atmosphere*)
- Full advanced controls (duration, Lightning steps, dual guidance scales, scheduler, flow shift, quality, seed, optional HF token)
- Gradio 6 upload & SSE client (`GradioClient.swift`)
- Native `AVKit` video playback, MP4 export, and **Use Last Frame** extraction for chaining clips

## Open & Build

- **Xcode**: Open `WAMUVFXStudio.xcodeproj` (shared `WAMUVFXStudio` scheme) or `Package.swift` and press **Run (`⌘R`)**.
- **Command Line (SwiftPM)**:
  ```bash
  swift build -c release
  ```

## Automated CI & Releases

- **CI (`.github/workflows/ci.yml`)**: Builds macOS (Xcode Release + SwiftPM) and iOS Simulator on every push and PR, uploading a signed `WAMUVFXStudio-macOS.zip` artifact on `main`.
- **Releases (`.github/workflows/release.yml`)**: Push a version tag (`git tag v1.0.0 && git push origin v1.0.0`) or trigger manually from GitHub Actions to publish a GitHub Release with `WAMUVFXStudio-<tag>-macOS.dmg`, `.zip`, and `SHA256SUMS.txt`.
