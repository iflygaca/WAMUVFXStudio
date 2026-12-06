import Foundation
import SwiftUI

enum VFXCategory: String, CaseIterable, Identifiable, Sendable {
    case all = "All"
    case particles = "Particles"
    case energy = "Energy"
    case elements = "Elements"
    case cinematic = "Cinematic"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .particles: return "sparkles"
        case .energy: return "bolt.fill"
        case .elements: return "flame.fill"
        case .cinematic: return "film"
        }
    }
}

struct VFXPreset: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let subtitle: String
    let icon: String
    let category: VFXCategory
    let tintName: String
    let prompt: String
    let suggestedDuration: Double?

    var tintColor: Color {
        switch tintName {
        case "amber": return .orange
        case "cyan": return .cyan
        case "red": return .red
        case "indigo": return .indigo
        case "purple": return .purple
        case "teal": return .teal
        case "mint": return .mint
        case "pink": return .pink
        case "blue": return .blue
        default: return .accentColor
        }
    }

    static let all: [VFXPreset] = [
        VFXPreset(
            id: "particles",
            name: "Golden Embers",
            subtitle: "Volumetric sparks & push-in",
            icon: "sparkles",
            category: .particles,
            tintName: "amber",
            prompt: "cinematic slow camera push-in, glowing golden embers and luminous particles swirling through the air, dramatic volumetric lighting, ultra detailed VFX",
            suggestedDuration: 3.0
        ),
        VFXPreset(
            id: "energy",
            name: "Energy Surge",
            subtitle: "Electric arcs & shockwave",
            icon: "bolt.fill",
            category: .energy,
            tintName: "cyan",
            prompt: "crackling electric blue energy arcs pulsing outward, luminous shockwave ripple in the air, dynamic lighting reflections, sci-fi visual effects",
            suggestedDuration: 3.0
        ),
        VFXPreset(
            id: "fire",
            name: "Smoke & Fire",
            subtitle: "Rising flames & heat haze",
            icon: "flame.fill",
            category: .elements,
            tintName: "red",
            prompt: "glowing warm firelight with drifting dark smoke clouds and rising sparks, heat shimmer distortion, cinematic action visual effects",
            suggestedDuration: 3.5
        ),
        VFXPreset(
            id: "atmosphere",
            name: "Time-Lapse Sky",
            subtitle: "Drifting clouds & sunbeams",
            icon: "cloud.sun.fill",
            category: .elements,
            tintName: "blue",
            prompt: "smooth cinematic motion, swirling mist and dramatic clouds drifting rapidly across the sky, shifting volumetric sunlight rays, atmospheric depth",
            suggestedDuration: 4.0
        ),
        VFXPreset(
            id: "hologram",
            name: "Cyber Hologram",
            subtitle: "Scanlines & neon data",
            icon: "cube.transparent",
            category: .energy,
            tintName: "purple",
            prompt: "futuristic neon cyan and magenta holographic scanlines sweeping across the scene, floating translucent digital particles, subtle chromatic aberration, cyberpunk VFX",
            suggestedDuration: 3.0
        ),
        VFXPreset(
            id: "portal",
            name: "Portal Rift",
            subtitle: "Swirling arcane vortex",
            icon: "hurricane",
            category: .energy,
            tintName: "indigo",
            prompt: "swirling dimensional portal opening with glowing fiery orange spark rings and gravitational air distortion, dramatic lens flare, blockbuster VFX",
            suggestedDuration: 3.5
        ),
        VFXPreset(
            id: "storm",
            name: "Lightning Storm",
            subtitle: "Rain sheets & thunder flash",
            icon: "cloud.bolt.rain.fill",
            category: .elements,
            tintName: "teal",
            prompt: "heavy cinematic rain falling in slow motion with bright flashes of distant lightning illuminating wet surfaces, moody mist and storm atmosphere",
            suggestedDuration: 3.5
        ),
        VFXPreset(
            id: "snowfall",
            name: "Magic Snowfall",
            subtitle: "Soft bokeh & drifting snow",
            icon: "snowflake",
            category: .particles,
            tintName: "mint",
            prompt: "gentle slow-motion snowfall with glowing frost particles catching soft moonlight, shallow depth of field bokeh, dreamy cinematic winter atmosphere",
            suggestedDuration: 4.0
        ),
        VFXPreset(
            id: "underwater",
            name: "Aquatic Caustics",
            subtitle: "Light ripples & bubbles",
            icon: "drop.fill",
            category: .elements,
            tintName: "cyan",
            prompt: "shimmering underwater caustic light rays dancing across surfaces, tiny glowing air bubbles rising slowly, weightless aquatic drift, cinematic color grade",
            suggestedDuration: 3.5
        ),
        VFXPreset(
            id: "dolly",
            name: "Cinematic Dolly",
            subtitle: "Smooth filmic camera glide",
            icon: "video.fill",
            category: .cinematic,
            tintName: "amber",
            prompt: "silky smooth cinematic dolly camera movement with subtle parallax depth, natural anamorphic lens flare, subtle dust motes in warm directional light, 35mm film look",
            suggestedDuration: 3.5
        ),
        VFXPreset(
            id: "glitch",
            name: "Reality Glitch",
            subtitle: "RGB split & digital warp",
            icon: "waveform.path.ecg",
            category: .cinematic,
            tintName: "pink",
            prompt: "stylized temporal reality glitch with crisp RGB channel separation, digital pixel shimmer, brief chromatic distortion pulses, high-contrast sci-fi visual effects",
            suggestedDuration: 2.5
        ),
        VFXPreset(
            id: "stardust",
            name: "Nebula Stardust",
            subtitle: "Cosmic aurora & shimmer",
            icon: "wand.and.stars",
            category: .particles,
            tintName: "purple",
            prompt: "ethereal ribbons of cosmic stardust and violet aurora light flowing gracefully around the subject, sparkling constellations, magical fantasy visual effects",
            suggestedDuration: 4.0
        ),
    ]
}

struct CameraMotionChip: Identifiable, Hashable, Sendable {
    let id: String
    let label: String
    let icon: String
    let fragment: String

    static let all: [CameraMotionChip] = [
        CameraMotionChip(id: "push", label: "Slow Push-In", icon: "arrow.up.forward.circle", fragment: "slow cinematic camera push-in"),
        CameraMotionChip(id: "orbit", label: "Orbit", icon: "rotate.3d", fragment: "smooth orbital camera arc around the subject"),
        CameraMotionChip(id: "pull", label: "Drone Pull-Back", icon: "arrow.down.backward.circle", fragment: "sweeping aerial pull-back shot"),
        CameraMotionChip(id: "crane", label: "Crane Rise", icon: "arrow.up.circle", fragment: "majestic upward crane camera rise"),
        CameraMotionChip(id: "handheld", label: "Handheld", icon: "hand.raised", fragment: "subtle organic handheld camera motion"),
        CameraMotionChip(id: "static", label: "Locked Tripod", icon: "camera.metering.center.weighted", fragment: "locked-off static camera with all motion inside the scene"),
        CameraMotionChip(id: "slowmo", label: "Slow-Mo", icon: "tortoise", fragment: "ultra-smooth high frame rate slow motion"),
        CameraMotionChip(id: "anamorphic", label: "Anamorphic", icon: "sun.max", fragment: "anamorphic widescreen lens flare and shallow depth of field"),
    ]
}

enum WanScheduler: String, CaseIterable, Identifiable, Codable, Sendable {
    case uniPC = "UniPCMultistep"
    case flowMatchEuler = "FlowMatchEulerDiscrete"
    case dpmSolver = "DPMSolverMultistep"
    case deis = "DEISMultistep"
    case saSolver = "SASolver"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .uniPC: return "UniPC Multistep"
        case .flowMatchEuler: return "FlowMatch Euler"
        case .dpmSolver: return "DPM Solver"
        case .deis: return "DEIS Multistep"
        case .saSolver: return "SA Solver"
        }
    }

    var shortNote: String {
        switch self {
        case .uniPC: return "Fast & sharp for 4-step Lightning"
        case .flowMatchEuler: return "Smooth flow-matching motion"
        case .dpmSolver: return "High detail consistency"
        case .deis: return "Balanced low-step convergence"
        case .saSolver: return "Stochastic organic texture"
        }
    }
}

enum VideoBackendKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case hfSpace
    case wanServer

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .hfSpace: return "Hugging Face Space"
        case .wanServer: return "My own server"
        }
    }
}

struct GenerationConfig: Codable, Equatable, Sendable {
    static let defaultSpaceURL = "https://huggingface.co/spaces/flygaca/wamu-wan22-i2v-lightning"
    static let defaultPrompt = "cinematic camera movement, dramatic volumetric lighting, glowing particles drifting through the air, smooth high-resolution visual effects animation"
    static let defaultNegativePrompt = "blurry, low quality, chaotic, deformed, watermark, bad anatomy, static frame, shaky camera, artifacts"

    var spaceURL: String = GenerationConfig.defaultSpaceURL
    var hfToken: String = ""
    var prompt: String = GenerationConfig.defaultPrompt
    var negativePrompt: String = GenerationConfig.defaultNegativePrompt
    var durationSeconds: Double = 3.0
    var steps: Int = 4
    var guidanceScale: Double = 1.0
    var guidanceScale2: Double = 1.0
    var scheduler: WanScheduler = .uniPC
    var flowShift: Double = 5.0
    var quality: Int = 6
    var seed: Int = 42
    var randomizeSeed: Bool = true

    // Own-server backend (wan22/backend). Steps/guidance are separate from the Lightning ones above
    // because the 5B model wants ~30 steps where the Lightning Space wants 4.
    var backend: VideoBackendKind = .hfSpace
    var serverURL: String = ""
    var serverToken: String = ""
    var loraRepo: String = ""
    var loraFile: String = ""
    var loraStrength: Double = 1.0
    var serverSteps: Int = 30
    var serverGuidance: Double = 5.0

    enum CodingKeys: String, CodingKey {
        case spaceURL, hfToken, prompt, negativePrompt, durationSeconds, steps
        case guidanceScale, guidanceScale2, scheduler, flowShift, quality, seed, randomizeSeed
        case backend, serverURL, serverToken, loraRepo, loraFile, loraStrength, serverSteps, serverGuidance
    }

    /// The numbers the app records in the library for a clip, as the chosen backend actually used them.
    var recordedForHistory: GenerationConfig {
        guard backend == .wanServer else { return self }
        var copy = self
        copy.steps = serverSteps
        copy.guidanceScale = serverGuidance
        return copy
    }
}

// Decoding tolerates missing keys so configs saved by older versions still load.
extension GenerationConfig {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = GenerationConfig.defaults
        spaceURL = try c.decodeIfPresent(String.self, forKey: .spaceURL) ?? d.spaceURL
        hfToken = try c.decodeIfPresent(String.self, forKey: .hfToken) ?? d.hfToken
        prompt = try c.decodeIfPresent(String.self, forKey: .prompt) ?? d.prompt
        negativePrompt = try c.decodeIfPresent(String.self, forKey: .negativePrompt) ?? d.negativePrompt
        durationSeconds = try c.decodeIfPresent(Double.self, forKey: .durationSeconds) ?? d.durationSeconds
        steps = try c.decodeIfPresent(Int.self, forKey: .steps) ?? d.steps
        guidanceScale = try c.decodeIfPresent(Double.self, forKey: .guidanceScale) ?? d.guidanceScale
        guidanceScale2 = try c.decodeIfPresent(Double.self, forKey: .guidanceScale2) ?? d.guidanceScale2
        scheduler = try c.decodeIfPresent(WanScheduler.self, forKey: .scheduler) ?? d.scheduler
        flowShift = try c.decodeIfPresent(Double.self, forKey: .flowShift) ?? d.flowShift
        quality = try c.decodeIfPresent(Int.self, forKey: .quality) ?? d.quality
        seed = try c.decodeIfPresent(Int.self, forKey: .seed) ?? d.seed
        randomizeSeed = try c.decodeIfPresent(Bool.self, forKey: .randomizeSeed) ?? d.randomizeSeed
        backend = try c.decodeIfPresent(VideoBackendKind.self, forKey: .backend) ?? d.backend
        serverURL = try c.decodeIfPresent(String.self, forKey: .serverURL) ?? d.serverURL
        serverToken = try c.decodeIfPresent(String.self, forKey: .serverToken) ?? d.serverToken
        loraRepo = try c.decodeIfPresent(String.self, forKey: .loraRepo) ?? d.loraRepo
        loraFile = try c.decodeIfPresent(String.self, forKey: .loraFile) ?? d.loraFile
        loraStrength = try c.decodeIfPresent(Double.self, forKey: .loraStrength) ?? d.loraStrength
        serverSteps = try c.decodeIfPresent(Int.self, forKey: .serverSteps) ?? d.serverSteps
        serverGuidance = try c.decodeIfPresent(Double.self, forKey: .serverGuidance) ?? d.serverGuidance
    }

    private static let defaults = GenerationConfig()
}

enum GenerationStage: Int, CaseIterable, Sendable {
    case idle = 0
    case uploading = 1
    case queueing = 2
    case generating = 3
    case downloading = 4

    var title: String {
        switch self {
        case .idle: return "Ready"
        case .uploading: return "Upload"
        case .queueing: return "Queue"
        case .generating: return "GPU"
        case .downloading: return "Download"
        }
    }

    var icon: String {
        switch self {
        case .idle: return "sparkles"
        case .uploading: return "arrow.up.circle.fill"
        case .queueing: return "clock.fill"
        case .generating: return "bolt.circle.fill"
        case .downloading: return "arrow.down.circle.fill"
        }
    }

    static var activeSteps: [GenerationStage] {
        [.uploading, .queueing, .generating, .downloading]
    }
}

struct GenerationResult: Sendable {
    let localVideoURL: URL
    let seedUsed: Int
}

struct HistoryItem: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    let videoFilename: String
    let thumbnailFilename: String?
    let prompt: String
    let negativePrompt: String
    let seed: Int
    let durationSeconds: Double
    let steps: Int
    let scheduler: WanScheduler
    let createdAt: Date

    var shortPrompt: String {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count <= 64 { return trimmed }
        return String(trimmed.prefix(61)) + "…"
    }
}

enum SpaceHealthStatus: Equatable, Sendable {
    case unknown
    case checking
    case online
    case sleeping
    case error(String)

    var label: String {
        switch self {
        case .unknown: return "Not Checked"
        case .checking: return "Checking…"
        case .online: return "Online"
        case .sleeping: return "Waking Up"
        case .error: return "Unreachable"
        }
    }

    var tintColor: Color {
        switch self {
        case .unknown: return .secondary
        case .checking: return .blue
        case .online: return .green
        case .sleeping: return .orange
        case .error: return .red
        }
    }
}
