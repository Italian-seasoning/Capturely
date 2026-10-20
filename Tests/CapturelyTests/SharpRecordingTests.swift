import Foundation
import AVFoundation
import ScreenCaptureKit
import Testing
@testable import Capturely

@Test func studioHardwareRecordingPreserves1440p60FineDetail() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let pixelBuffer = try sharpRecordingPixelBuffer()
    var format: CMVideoFormatDescription?
    try #require(CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: pixelBuffer, formatDescriptionOut: &format) == noErr)
    let videoFormat = try #require(format)
    let samples = try (0..<60).map { frame in
        var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 60),
                                        presentationTimeStamp: CMTime(value: Int64(frame), timescale: 60),
                                        decodeTimeStamp: .invalid)
        var sample: CMSampleBuffer?
        try #require(CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: pixelBuffer,
                                                            formatDescription: videoFormat, sampleTiming: &timing,
                                                            sampleBufferOut: &sample) == noErr)
        return try #require(sample)
    }
    let writer = ReplaySegmentWriter(directory: directory, maximumDurationSeconds: 60)
    try writer.startRecording(preset: .editing)
    for sample in samples {
        writer.append(sampleBuffer: sample, type: .screen)
        // Feed at capture speed so this tests fidelity rather than realtime encoder backpressure.
        try await Task.sleep(for: .milliseconds(17))
    }
    await writer.stopRecording()
    #expect(writer.healthMetrics.performance.videoSamplesAppended == 60)
    #expect(writer.healthMetrics.performance.videoInputBackpressureDrops == 0)
    let segments = writer.recentSegments(forReplayDuration: 60)
    #expect(segments.count == 1)
    let asset = AVURLAsset(url: try #require(segments.first).url)
    let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
    #expect(try await track.load(.naturalSize) == CGSize(width: 2560, height: 1440))
    #expect(abs(try await track.load(.nominalFrameRate) - 60) < 0.1)
    #expect(abs(try await asset.load(.duration).seconds - 1) < 0.05)
    let encodedFormat = try #require(try await track.load(.formatDescriptions).first)
    #expect(CMFormatDescriptionGetMediaSubType(encodedFormat) == kCMVideoCodecType_HEVC)

    let reader = try AVAssetReader(asset: asset)
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
    ])
    output.alwaysCopiesSampleData = false
    try #require(reader.canAdd(output))
    reader.add(output)
    try #require(reader.startReading())
    defer { reader.cancelReading() }
    let decodedSample = try #require(output.copyNextSampleBuffer())
    let decoded = try #require(CMSampleBufferGetImageBuffer(decodedSample))
    #expect(CVPixelBufferGetWidth(decoded) == 2560)
    #expect(CVPixelBufferGetHeight(decoded) == 1440)
    try #require(CVPixelBufferLockBaseAddress(decoded, .readOnly) == kCVReturnSuccess)
    defer { CVPixelBufferUnlockBaseAddress(decoded, .readOnly) }
    let luma = try #require(CVPixelBufferGetBaseAddressOfPlane(decoded, 0)).assumingMemoryBound(to: UInt8.self)
    let rowBytes = CVPixelBufferGetBytesPerRowOfPlane(decoded, 0)
    var minimumContrast = 255
    for row in [31, 719, 1409] {
        for x in stride(from: 4, to: 2560 - 8, by: 16) {
            let black = Int(luma[row * rowBytes + x])
            let white = Int(luma[row * rowBytes + x + 8])
            minimumContrast = min(minimumContrast, white - black)
        }
    }
    #expect(minimumContrast > 160, "Eight-pixel detail lost luma contrast: \(minimumContrast)")
}

private func sharpRecordingPixelBuffer() throws -> CVPixelBuffer {
    var pixelBuffer: CVPixelBuffer?
    try #require(CVPixelBufferCreate(nil, 2560, 1440, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                                   [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary,
                                   &pixelBuffer) == kCVReturnSuccess)
    let buffer = try #require(pixelBuffer)
    try #require(CVPixelBufferLockBaseAddress(buffer, []) == kCVReturnSuccess)
    defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
    let luma = try #require(CVPixelBufferGetBaseAddressOfPlane(buffer, 0))
    let chroma = try #require(CVPixelBufferGetBaseAddressOfPlane(buffer, 1))
    let rowBytes = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
    let row = (0..<2560).map { UInt8(($0 / 8).isMultiple(of: 2) ? 16 : 235) }
    row.withUnsafeBytes { bytes in
        for y in 0..<1440 {
            memcpy(luma.advanced(by: y * rowBytes), bytes.baseAddress!, row.count)
        }
    }
    memset(chroma, 128, CVPixelBufferGetBytesPerRowOfPlane(buffer, 1) * CVPixelBufferGetHeightOfPlane(buffer, 1))
    return buffer
}
