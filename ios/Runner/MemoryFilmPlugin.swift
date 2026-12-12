import Flutter
import UIKit
import AVFoundation
import Photos

/// Offline H.264 writer. Runs off the UI thread, one acknowledged frame at a time.
final class MemoryFilmPlugin: NSObject, FlutterPlugin {
  private let queue = DispatchQueue(label: "fr.jusquanous.memory-film")
  private var writer: AVAssetWriter?
  private var input: AVAssetWriterInput?
  private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
  private var width = 0, height = 0, fps = 24, nextFrame = 0
  private var output: URL?

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "jusqua_nous/memory_film", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(MemoryFilmPlugin(), channel: channel)
  }
  private func failure(_ text: String) -> NSError {
    NSError(domain: "MemoryFilm", code: 1, userInfo: [NSLocalizedDescriptionKey: text])
  }
  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    if call.method == "save" {
      guard let path = args["path"] as? String, FileManager.default.fileExists(atPath: path) else {
        result(FlutterError(code: "file", message: "Film indisponible.", details: nil)); return
      }
      PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
        guard status == .authorized || status == .limited else {
          DispatchQueue.main.async { result(FlutterError(code: "permission", message: "Autorise l’ajout aux photos.", details: nil)) }; return
        }
        PHPhotoLibrary.shared().performChanges({
          PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: URL(fileURLWithPath: path))
        }) { success, _ in
          DispatchQueue.main.async { result(success ? true : FlutterError(code: "save", message: "Enregistrement impossible.", details: nil)) }
        }
      }
      return
    }
    if call.method == "start" { UIApplication.shared.isIdleTimerDisabled = true }
    queue.async {
      do {
        switch call.method {
        case "start": try self.start(args)
        case "frame": try self.frame(args)
        case "finish": try self.finish(args)
        case "cancel": self.reset(remove: true)
        default: DispatchQueue.main.async { result(FlutterMethodNotImplemented) }; return
        }
        DispatchQueue.main.async {
          if call.method == "finish" || call.method == "cancel" { UIApplication.shared.isIdleTimerDisabled = false }
          result(nil)
        }
      } catch {
        self.reset(remove: true)
        DispatchQueue.main.async {
          UIApplication.shared.isIdleTimerDisabled = false
          result(FlutterError(code: "film", message: "La création du film a échoué.", details: nil))
        }
      }
    }
  }
  private func start(_ args: [String: Any]) throws {
    guard writer == nil, let path = args["path"] as? String,
      let w = args["width"] as? Int, let h = args["height"] as? Int,
      let rate = args["fps"] as? Int, w == 720, h == 1280, rate == 24 else { throw failure("Invalid export") }
    width = w; height = h; fps = rate; nextFrame = 0
    let url = URL(fileURLWithPath: path); output = url
    let video = try AVAssetWriter(outputURL: url, fileType: .mp4)
    let track = AVAssetWriterInput(mediaType: .video, outputSettings: [
      AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: w, AVVideoHeightKey: h,
      AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 5_000_000, AVVideoExpectedSourceFrameRateKey: rate, AVVideoMaxKeyFrameIntervalKey: rate * 2]
    ])
    track.expectsMediaDataInRealTime = false
    guard video.canAdd(track) else { throw failure("Unsupported writer") }
    video.add(track)
    let pixels = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: track, sourcePixelBufferAttributes: [
      kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
      kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h,
      kCVPixelBufferIOSurfacePropertiesKey as String: [:]
    ])
    writer = video; input = track; adaptor = pixels
    guard video.startWriting() else { throw failure("Cannot start") }
    video.startSession(atSourceTime: .zero)
  }
  private func frame(_ args: [String: Any]) throws {
    guard let writer = writer, let input = input, let adaptor = adaptor,
      let bytes = args["rgba"] as? FlutterStandardTypedData, let index = args["index"] as? Int,
      index == nextFrame, bytes.data.count == width * height * 4 else { throw failure("Invalid frame") }
    let deadline = Date().addingTimeInterval(10)
    while !input.isReadyForMoreMediaData {
      guard writer.status == .writing, Date() < deadline else { throw failure("Encoder stalled") }
      Thread.sleep(forTimeInterval: 0.002)
    }
    guard let pool = adaptor.pixelBufferPool else { throw failure("Missing pixel pool") }
    var buffer: CVPixelBuffer?
    guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) == kCVReturnSuccess, let pixel = buffer else { throw failure("Pixel allocation") }
    CVPixelBufferLockBaseAddress(pixel, [])
    let stride = CVPixelBufferGetBytesPerRow(pixel)
    let destination = CVPixelBufferGetBaseAddress(pixel)!.assumingMemoryBound(to: UInt8.self)
    bytes.data.withUnsafeBytes { raw in
      let source = raw.bindMemory(to: UInt8.self)
      for y in 0..<height {
        for x in 0..<width {
          let s = (y * width + x) * 4, d = y * stride + x * 4
          destination[d] = source[s + 2]; destination[d + 1] = source[s + 1]
          destination[d + 2] = source[s]; destination[d + 3] = 255
        }
      }
    }
    CVPixelBufferUnlockBaseAddress(pixel, [])
    guard adaptor.append(pixel, withPresentationTime: CMTime(value: Int64(index), timescale: Int32(fps))) else { throw failure("Cannot append") }
    nextFrame += 1
  }
  private func finish(_ args: [String: Any]) throws {
    guard let writer = writer, let input = input, let url = output,
      let count = args["frames"] as? Int, count == nextFrame, count > 0 else { throw failure("Incomplete film") }
    let duration = CMTime(value: Int64(count), timescale: Int32(fps))
    writer.endSession(atSourceTime: duration)
    input.markAsFinished()
    let done = DispatchSemaphore(value: 0)
    writer.finishWriting { done.signal() }
    guard done.wait(timeout: .now() + 60) == .success, writer.status == .completed else { throw failure("Cannot finish") }
    if let audio = args["audio"] as? String {
      let composition = AVMutableComposition()
      let movie = AVURLAsset(url: url), sound = AVURLAsset(url: URL(fileURLWithPath: audio))
      guard let originalVideo = movie.tracks(withMediaType: .video).first,
        let originalAudio = sound.tracks(withMediaType: .audio).first,
        let videoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
        let audioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw failure("Tracks missing") }
      try videoTrack.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: originalVideo, at: .zero)
      try audioTrack.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: originalAudio, at: .zero)
      let mixed = url.deletingLastPathComponent().appendingPathComponent("mixed.mp4")
      guard let export = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else { throw failure("Mix unavailable") }
      export.outputURL = mixed; export.outputFileType = .mp4; export.shouldOptimizeForNetworkUse = true
      let mixedDone = DispatchSemaphore(value: 0)
      export.exportAsynchronously { mixedDone.signal() }
      guard mixedDone.wait(timeout: .now() + 90) == .success, export.status == .completed else { export.cancelExport(); throw failure("Mix failed") }
      try FileManager.default.removeItem(at: url)
      try FileManager.default.moveItem(at: mixed, to: url)
    }
    reset(remove: false)
  }
  private func reset(remove: Bool) {
    if writer?.status == .writing { writer?.cancelWriting() }
    writer = nil; input = nil; adaptor = nil
    if remove, let output = output { try? FileManager.default.removeItem(at: output) }
    output = nil
  }
}
