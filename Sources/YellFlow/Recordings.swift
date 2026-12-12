import AVFoundation
import Foundation

/// The audio of every dictation, next to its text.
///
/// A misheard word can only be studied with its audio, and until 2.5 the app
/// kept the last take alone (last-recording.wav): in December 2026 six weeks
/// of dictations showed dozens of wrong words and not one could be replayed
/// through a new engine or a new vocabulary. Each take is now saved as
/// Application Support/YellFlow/recordings/<yyyy-MM>/<history id>.m4a — the id
/// of its entry in history.json, which holds the text it became. AAC at
/// 32 kbit/s is about 15 MB per hour of speech, so nothing is ever pruned.
/// Replay a folder with `YellFlow --model … --wav-dir …`.
enum Recordings {

    static let folder: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("YellFlow/recordings", isDirectory: true)
    }()

    /// Samples are 16 kHz mono Float32. Call off the main thread.
    static func save(samples: [Float], id: UUID, date: Date) {
        write(samples: samples, to: url(id: id, date: date, in: folder))
    }

    static func url(id: UUID, date: Date, in root: URL) -> URL {
        let month = DateFormatter()
        month.dateFormat = "yyyy-MM"
        return root.appendingPathComponent(month.string(from: date), isDirectory: true)
            .appendingPathComponent("\(id.uuidString).m4a")
    }

    static func write(samples: [Float], to url: URL) {
        guard !samples.isEmpty else { return }
        let dir = url.deletingLastPathComponent()
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 32_000,
        ]
        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData else { return }
        samples.withUnsafeBufferPointer { channel[0].update(from: $0.baseAddress!, count: samples.count) }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
            try file.write(from: buffer)
        } catch {
            Log.write("⚠️ recording not saved: \(error.localizedDescription)")
        }
    }
}
