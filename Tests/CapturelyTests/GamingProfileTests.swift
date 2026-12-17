import Foundation
import Testing
@testable import Capturely

@Test func competitiveRivalsIsTheDefaultForNewAndMissingSettings() throws {
    let empty = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
    for settings in [AppSettings.defaults, empty] {
        #expect(settings.selectedPresetID == "competitive-rivals")
        #expect(settings.replayDurationSeconds == 30)
        let preset = CaptureBackend.resolvedPreset(for: Game(displayName: "Roblox"), settings: settings)
        #expect(preset.id == "competitive-rivals")
        #expect(preset.videoBitrate == 12_000_000)
    }
    #expect(CapturePreset.preset(id: "unknown") == .competitiveRivals)
}

@Test func gamingProfilesApplyVideoAndDurationWithoutChangingAudioOrCustomSettings() throws {
    let expected = [
        ("maximum-performance", 30, 8, 30),
        ("competitive-rivals", 60, 12, 30),
        ("balanced", 60, 16, 60),
        ("montage", 60, 22, 60),
        ("slow-motion", 120, 30, 30)
    ]
    var settings = AppSettings.defaults
    settings.recordsMicrophone = true
    settings.reactionClippingEnabled = true
    settings.customPreset.videoBitrateMbps = 31
    #expect(Set(CapturePreset.all.map(\.id)).count == 8)
    for (id, fps, mbps, duration) in expected {
        settings.replayDurationSeconds = 300
        settings.selectPreset(id)
        let preset = CaptureBackend.resolvedPreset(for: nil, settings: settings)
        #expect(preset.id == id)
        #expect(preset.maximumHeight == 1080)
        #expect(preset.maximumFramesPerSecond == fps)
        #expect(preset.videoBitrate == mbps * 1_000_000)
        #expect(preset.replayDurationSeconds == duration)
        #expect(preset.codec == .hevc)
        #expect(preset.recordsMicrophone && settings.reactionClippingEnabled)
        #expect(settings.customPreset.videoBitrateMbps == 31)
        settings.replayDurationSeconds = 120
        let saved = try JSONEncoder().encode(settings)
        let restored = try JSONDecoder().decode(AppSettings.self, from: saved)
        #expect(restored.selectedPresetID == id)
        #expect(CaptureBackend.resolvedPreset(for: nil, settings: restored).replayDurationSeconds == 120)
    }
}
