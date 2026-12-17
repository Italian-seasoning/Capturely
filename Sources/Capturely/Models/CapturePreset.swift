import Foundation

struct CapturePreset: Codable, Identifiable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        case maximumPerformance, competitiveRivals, montage, slowMotion
        case balanced
        case editing
        case storageSaver
        case custom
    }

    enum Codec: String, Codable, Sendable {
        case hevc
        case h264
    }

    var id: String
    var kind: Kind
    var displayName: String
    var replayDurationSeconds: Int
    var codec: Codec
    var maximumFramesPerSecond: Int
    var maximumHeight: Int
    var videoBitrate: Int?
    var recordsMicrophone: Bool
    var recordsSystemAudio: Bool
    var audioGains: [Double]? = nil

    var audioSources: [AudioSourceDescriptor] {
        var gains = audioGains ?? []
        var sources: [AudioSourceDescriptor] = []
        if recordsSystemAudio {
            sources.append(.system(gain: gains.isEmpty ? 1 : gains.removeFirst()))
        }
        if recordsMicrophone {
            sources.append(.microphone(deviceID: nil, gain: gains.isEmpty ? 1 : gains.removeFirst()))
        }
        return sources
    }

    var qualityScore: Double {
        switch kind {
        case .storageSaver:
            return 0.28
        case .maximumPerformance: return 0.38
        case .competitiveRivals: return 0.52
        case .montage: return 0.78
        case .slowMotion: return 0.90
        case .balanced:
            return 0.62
        case .editing:
            return 0.92
        case .custom:
            return 0.72
        }
    }

    var bitrateDescription: String {
        guard let videoBitrate else { return "Automatic" }
        return "\(videoBitrate / 1_000_000) Mbps"
    }

    var storageEstimateDescription: String {
        guard let videoBitrate else { return "Varies by scene" }
        let bytesPerMinute = Double(videoBitrate) / 8 * 60
        return "\(ByteCountFormatter.string(fromByteCount: Int64(bytesPerMinute), countStyle: .file)) / min"
    }

    private static func profile(_ id: String, _ kind: Kind, _ name: String, fps: Int, mbps: Int, seconds: Int) -> CapturePreset {
        CapturePreset(
            id: id, kind: kind, displayName: name, replayDurationSeconds: seconds,
            codec: .hevc, maximumFramesPerSecond: fps, maximumHeight: 1080,
            videoBitrate: mbps * 1_000_000, recordsMicrophone: false, recordsSystemAudio: true
        )
    }

    static let maximumPerformance = profile("maximum-performance", .maximumPerformance, "Maximum Performance", fps: 30, mbps: 8, seconds: 30)
    static let competitiveRivals = profile("competitive-rivals", .competitiveRivals, "Competitive Rivals", fps: 60, mbps: 12, seconds: 30)
    // Preserve the former Rivals identifier for saved 16 Mbps configurations.
    static let balanced = profile("balanced", .balanced, "Reactions & Highlights", fps: 60, mbps: 16, seconds: 60)
    static let montage = profile("montage", .montage, "High-Quality Montage", fps: 60, mbps: 22, seconds: 60)
    static let slowMotion = profile("slow-motion", .slowMotion, "Slow-Motion Highlights", fps: 120, mbps: 30, seconds: 30)

    static let editing = CapturePreset(
        id: "editing",
        kind: .editing,
        displayName: "Studio",
        replayDurationSeconds: 60,
        codec: .hevc,
        maximumFramesPerSecond: 60,
        maximumHeight: 1440,
        videoBitrate: 28_000_000,
        recordsMicrophone: false,
        recordsSystemAudio: true
    )

    static let storageSaver = CapturePreset(
        id: "storage-saver",
        kind: .storageSaver,
        displayName: "Light",
        replayDurationSeconds: 60,
        codec: .hevc,
        maximumFramesPerSecond: 30,
        maximumHeight: 720,
        videoBitrate: 5_000_000,
        recordsMicrophone: false,
        recordsSystemAudio: true
    )

    static let custom = CapturePreset(
        id: "custom",
        kind: .custom,
        displayName: "Custom",
        replayDurationSeconds: 60,
        codec: .hevc,
        maximumFramesPerSecond: 30,
        maximumHeight: 1080,
        videoBitrate: 10_000_000,
        recordsMicrophone: false,
        recordsSystemAudio: true
    )

    static let gamingProfiles: [CapturePreset] = [.maximumPerformance, .competitiveRivals, .balanced, .montage, .slowMotion]
    static let all: [CapturePreset] = gamingProfiles + [.storageSaver, .editing, .custom]

    var menuLabel: String {
        guard kind != .custom else { return displayName }
        return "\(displayName) · \(maximumHeight)p\(maximumFramesPerSecond) · \(bitrateDescription)"
    }

    static func preset(id: CapturePreset.ID) -> CapturePreset {
        all.first { $0.id == id } ?? .competitiveRivals
    }

    static func preset(id: CapturePreset.ID, settings: AppSettings) -> CapturePreset {
        guard id == Self.custom.id else {
            return preset(id: id)
        }

        var preset = Self.custom
        let customPreset = settings.customPreset.performanceSafe
        preset.maximumHeight = customPreset.maximumHeight
        preset.maximumFramesPerSecond = customPreset.maximumFramesPerSecond
        preset.videoBitrate = customPreset.videoBitrateMbps * 1_000_000
        preset.codec = customPreset.codec ?? .hevc
        return preset
    }

    func applying(settings: AppSettings) -> CapturePreset {
        var copy = self
        copy.replayDurationSeconds = settings.replayDurationSeconds
        copy.recordsSystemAudio = settings.recordsSystemAudio
        copy.recordsMicrophone = settings.recordsMicrophone
        copy.audioGains = (settings.recordsSystemAudio ? [settings.systemAudioMix] : [])
            + (settings.recordsMicrophone ? [settings.microphoneMix] : [])
        return copy
    }
}
