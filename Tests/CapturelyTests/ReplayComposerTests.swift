import Testing
import Foundation
import AVFoundation
@testable import Capturely

@Test func replayComposerKeepsDefaultGainOnPassthroughPath() {
    #expect(!ReplayComposer.shouldPreferFFmpegAudioOnlyExport(audioGain: 1.0, ffmpegAvailable: true))
    #expect(!ReplayComposer.shouldPreferFFmpegAudioOnlyExport(audioGain: 1.0004, ffmpegAvailable: true))
}

@Test func replayComposerPrefersAudioOnlyFFmpegWhenGainChanges() {
    #expect(ReplayComposer.shouldPreferFFmpegAudioOnlyExport(audioGain: 0.8, ffmpegAvailable: true))
    #expect(ReplayComposer.shouldPreferFFmpegAudioOnlyExport(audioGain: 1.2, ffmpegAvailable: true))
    #expect(!ReplayComposer.shouldPreferFFmpegAudioOnlyExport(audioGain: 0.8, ffmpegAvailable: false))
}

@Test func replayComposerPrefersFFmpegStreamCopyForMultiSegmentDefaultGain() {
    let first = ReplaySegment(
        url: URL(fileURLWithPath: "/tmp/segment-1.mov"),
        startedAt: Date(timeIntervalSince1970: 0),
        durationSeconds: 10
    )
    let second = ReplaySegment(
        url: URL(fileURLWithPath: "/tmp/segment-2.mov"),
        startedAt: Date(timeIntervalSince1970: 10),
        durationSeconds: 10
    )

    #expect(ReplayComposer.shouldPreferFFmpegStreamCopy(segments: [first, second], audioGain: 1, ffmpegAvailable: true))
    #expect(!ReplayComposer.shouldPreferFFmpegStreamCopy(segments: [first], audioGain: 1, ffmpegAvailable: true))
    #expect(!ReplayComposer.shouldPreferFFmpegStreamCopy(segments: [first, second], audioGain: 0.8, ffmpegAvailable: true))
    #expect(!ReplayComposer.shouldPreferFFmpegStreamCopy(segments: [first, second], audioGain: 1, ffmpegAvailable: false))
}

@Test func replayComposerCanCopySingleUntrimmedSegmentWithoutExport() {
    let segment = ReplaySegment(
        url: URL(fileURLWithPath: "/tmp/segment.mov"),
        startedAt: Date(timeIntervalSince1970: 0),
        durationSeconds: 10
    )

    #expect(ReplayComposer.canCopySingleSegmentWithoutExport(segments: [segment], targetDurationSeconds: nil, audioGain: 1))
    #expect(ReplayComposer.canCopySingleSegmentWithoutExport(segments: [segment], targetDurationSeconds: 10, audioGain: 1))
    #expect(ReplayComposer.canCopySingleSegmentWithoutExport(segments: [segment], targetDurationSeconds: 30, audioGain: 1))
}

@Test func replayComposerDoesNotCopyWhenTrimOrAudioProcessingIsNeeded() {
    let segment = ReplaySegment(
        url: URL(fileURLWithPath: "/tmp/segment.mov"),
        startedAt: Date(timeIntervalSince1970: 0),
        durationSeconds: 10
    )
    let secondSegment = ReplaySegment(
        url: URL(fileURLWithPath: "/tmp/segment-2.mov"),
        startedAt: Date(timeIntervalSince1970: 10),
        durationSeconds: 10
    )

    #expect(!ReplayComposer.canCopySingleSegmentWithoutExport(segments: [segment], targetDurationSeconds: 5, audioGain: 1))
    #expect(!ReplayComposer.canCopySingleSegmentWithoutExport(segments: [segment], targetDurationSeconds: nil, audioGain: 0.8))
    #expect(!ReplayComposer.canCopySingleSegmentWithoutExport(segments: [segment, secondSegment], targetDurationSeconds: nil, audioGain: 1))
}

@Test func replayComposerCopiesSingleUntrimmedSegmentDirectly() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    let source = directory.appendingPathComponent("segment.mov")
    let output = directory.appendingPathComponent("clip.mov")
    try Data("already-encoded-segment".utf8).write(to: source)
    let segment = ReplaySegment(url: source, startedAt: Date(timeIntervalSince1970: 0), durationSeconds: 10)

    let result = try await ReplayComposer().compose(
        segments: [segment],
        outputURL: output,
        targetDurationSeconds: 30,
        audioGain: 1
    )

    #expect(try Data(contentsOf: output) == Data("already-encoded-segment".utf8))
    #expect(result.strategy == .directSegmentCopy)
    #expect(result.elapsedMilliseconds >= 0)
}

private let replayComposerTestFFmpegURL = ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg", "/usr/bin/ffmpeg"]
    .map(URL.init(fileURLWithPath:))
    .first { FileManager.default.isExecutableFile(atPath: $0.path) }

struct ReplayComposerTimingTests {
    @Test(.enabled(if: replayComposerTestFFmpegURL != nil), arguments: [true, false])
    func trimsBetweenKeyframesWithoutDelayingVideo(preservesAudioTracks: Bool) async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("segment.mov")
        let output = directory.appendingPathComponent("clip.mov")
        let process = Process()
        process.executableURL = replayComposerTestFFmpegURL
        process.arguments = [
            "-nostdin", "-hide_banner", "-loglevel", "error",
            "-threads", "1", "-filter_threads", "1", "-filter_complex_threads", "1",
            "-f", "lavfi", "-i", "testsrc2=size=160x90:rate=60",
            "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000",
            "-f", "lavfi", "-i", "sine=frequency=880:sample_rate=48000",
            "-t", "4", "-map", "0:v:0", "-map", "1:a:0", "-map", "2:a:0",
            "-c:v", "hevc_videotoolbox", "-b:v", "1M", "-g", "120", "-bf", "0", "-tag:v", "hvc1",
            "-c:a", "aac", source.path
        ]
        let errorPipe = Pipe()
        process.standardError = errorPipe
        process.standardOutput = FileHandle.nullDevice
        try process.run()
        let diagnostics = errorPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        try #require(process.terminationStatus == 0, "\(String(decoding: diagnostics, as: UTF8.self))")
        let sourceAsset = AVURLAsset(url: source)
        let sourceFrame = try? await AVAssetImageGenerator(asset: sourceAsset).image(at: CMTime(seconds: 1.5, preferredTimescale: 60))
        try #require(sourceFrame?.image.width == 160, "HEVC source fixture must decode before trimming")

        let segments = [0.0, 4.0].map {
            ReplaySegment(url: source, startedAt: Date(timeIntervalSince1970: $0), durationSeconds: 4, audioGains: [0.4, 0.7])
        }
        let result = try await ReplayComposer(preservesAudioTracks: preservesAudioTracks).compose(
            segments: segments, outputURL: output, targetDurationSeconds: 2.5
        )
        #expect(result.strategy == (preservesAudioTracks ? .ffmpegStreamCopy : .ffmpegAudioOnly))

        let asset = AVURLAsset(url: output)
        #expect(abs(try await asset.load(.duration).seconds - 2.5) < 0.025)
        let videoTrack = try #require(try await asset.loadTracks(withMediaType: .video).first)
        #expect(try await videoTrack.load(.timeRange).start.seconds < 1.0 / 60)
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        #expect(audioTracks.count == (preservesAudioTracks ? 2 : 1))
        for track in audioTracks {
            #expect(abs(try await track.load(.timeRange).start.seconds) < 0.025)
        }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = CMTime(value: 1, timescale: 60)
        let firstImage = try await generator.image(at: .zero)
        #expect(firstImage.actualTime.seconds < 1.0 / 60)
    }
}
