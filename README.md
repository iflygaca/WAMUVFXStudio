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

- **Xcode**: Open `WAMUVFXStudio.xcodeproj` or `Package.swift` and press **Run (`⌘R`)**.
- **Command Line (SwiftPM)**:
  ```bash
  swift build -c release
  ```
