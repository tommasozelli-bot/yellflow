import AVFoundation
import AppKit
import Foundation

// Entry point.
//   YellFlow                             -> launch the menu-bar widget (packaged app)
//   YellFlow --model M.bin --wav A.wav   -> offline self-test, no permissions needed
//                                           (a .gguf model runs Parakeet, a .bin Whisper)
//   YellFlow --self-check                -> the text rules checked against known cases
//   YellFlow --model M.bin --wav-dir D   -> every audio file in D (and its subfolders),
//                                           one "name<TAB>transcript" line each: replays
//                                           the saved recordings through a new engine

// MARK: - Offline self-test helpers

func makeEngine(modelPath: String) throws -> SpeechEngine {
    modelPath.hasSuffix(".gguf") ? try ParakeetEngine(modelPath: modelPath) : try WhisperEngine(modelPath: modelPath)
}

func loadAudioFileAs16kMono(url: URL) throws -> [Float] {
    let file = try AVAudioFile(forReading: url)
    let target = AVAudioFormat(
        commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false
    )!
    guard let converter = AVAudioConverter(from: file.processingFormat, to: target) else {
        throw NSError(domain: "yellflow.selftest", code: 1,
                      userInfo: [NSLocalizedDescriptionKey: "cannot build converter"])
    }
    let inBuf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 8192)!
    var out: [Float] = []
    var reachedEnd = false
    while true {
        let outBuf = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: 8192)!
        var convError: NSError?
        let status = converter.convert(to: outBuf, error: &convError) { _, outStatus in
            if reachedEnd { outStatus.pointee = .endOfStream; return nil }
            inBuf.frameLength = 0
            do { try file.read(into: inBuf) } catch {
                reachedEnd = true; outStatus.pointee = .endOfStream; return nil
            }
            if inBuf.frameLength == 0 {
                reachedEnd = true; outStatus.pointee = .endOfStream; return nil
            }
            outStatus.pointee = .haveData
            return inBuf
        }
        if outBuf.frameLength > 0, let channel = outBuf.floatChannelData {
            out.append(contentsOf: UnsafeBufferPointer(start: channel[0], count: Int(outBuf.frameLength)))
        }
        if status == .endOfStream || status == .error || convError != nil { break }
    }
    return out
}

func runSelfTest(modelPath: String, wavPath: String, language: String, background: Bool) -> Never {
    func work() -> Int32 {
        do {
            let engine = try makeEngine(modelPath: modelPath)
            print("Engine: \(engine.name)")
            let samples = try loadAudioFileAs16kMono(url: URL(fileURLWithPath: wavPath))
            print("Loaded \(samples.count) samples (\(String(format: "%.1f", Double(samples.count) / 16_000))s)")
            var raw = ""
            for pass in ["cold", "warm"] {
                let t0 = Date()
                raw = engine.transcribe(samples: samples, language: language, vocabulary: Vocabulary.prompt())
                print("\(pass): \(String(format: "%.2f", Date().timeIntervalSince(t0)))s")
            }
            print("Transcript: \(Corrections.apply(TextCleanup.clean(raw)))")
            return raw.isEmpty ? 2 : 0
        } catch {
            print("❌ Self-test failed: \(error)")
            return 1
        }
    }
    if !background { exit(work()) }

    // Faithfully mirror the GUI: engine created on MAIN, transcription on a background
    // queue while a run loop spins on main.
    guard let engine = try? makeEngine(modelPath: modelPath),
          let samples = try? loadAudioFileAs16kMono(url: URL(fileURLWithPath: wavPath)) else {
        print("❌ setup failed"); exit(1)
    }
    print("Loaded \(samples.count) samples")
    let qosName = ProcessInfo.processInfo.environment["YELLFLOW_QOS"] ?? "userInitiated"
    let qos: DispatchQoS.QoSClass = (qosName == "ui") ? .userInteractive : .userInitiated
    var finished = false
    let t0 = Date()
    DispatchQueue.global(qos: qos).async {
        let raw = engine.transcribe(samples: samples, language: language, vocabulary: Vocabulary.prompt())
        DispatchQueue.main.async {
            print("Transcript: \(Corrections.apply(TextCleanup.clean(raw)))  [\(String(format: "%.1f", Date().timeIntervalSince(t0)))s, qos=\(qosName)]")
            finished = true
            CFRunLoopStop(CFRunLoopGetMain())
        }
    }
    CFRunLoopRunInMode(.defaultMode, 120, false)
    if !finished { print("⏱️ TIMEOUT: background transcribe hung"); exit(3) }
    exit(0)
}

/// Replays a folder of recordings: the measure of a new engine, model or
/// vocabulary on the user's own voice (see Recordings).
func runFolder(modelPath: String, folder: String, language: String) -> Never {
    do {
        let engine = try makeEngine(modelPath: modelPath)
        let root = URL(fileURLWithPath: folder)
        let audio = Set(["m4a", "wav", "mp3", "aiff", "caf"])
        let files = (FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL } ?? [])
            .filter { audio.contains($0.pathExtension.lowercased()) }
            .sorted { $0.path < $1.path }
        for file in files {
            guard let samples = try? loadAudioFileAs16kMono(url: file) else { continue }
            let raw = autoreleasepool { engine.transcribe(samples: samples, language: language, vocabulary: Vocabulary.prompt()) }
            print("\(file.deletingPathExtension().lastPathComponent)\t\(Corrections.apply(TextCleanup.clean(raw)))")
        }
        exit(0)
    } catch {
        print("❌ \(error)")
        exit(1)
    }
}

// MARK: - Dispatch

let argv = CommandLine.arguments
if argv.contains("--self-check") { exit(SelfCheck.run() ? 0 : 1) }
if let dirIdx = argv.firstIndex(of: "--wav-dir"), dirIdx + 1 < argv.count,
   let mIdx = argv.firstIndex(of: "--model"), mIdx + 1 < argv.count {
    var lang = "auto"
    if let lIdx = argv.firstIndex(of: "--lang"), lIdx + 1 < argv.count { lang = argv[lIdx + 1] }
    runFolder(modelPath: argv[mIdx + 1], folder: argv[dirIdx + 1], language: lang)
}
if let wavIdx = argv.firstIndex(of: "--wav"), wavIdx + 1 < argv.count {
    var model = ""
    if let mIdx = argv.firstIndex(of: "--model"), mIdx + 1 < argv.count { model = argv[mIdx + 1] }
    guard !model.isEmpty else {
        print("Usage: YellFlow --model <ggml-model.bin | parakeet.gguf> --wav <audio-file> [--lang auto|it|en]")
        exit(1)
    }
    var lang = "auto"
    if let lIdx = argv.firstIndex(of: "--lang"), lIdx + 1 < argv.count { lang = argv[lIdx + 1] }
    runSelfTest(modelPath: model, wavPath: argv[wavIdx + 1], language: lang, background: argv.contains("--bg"))
}

// GUI: menu-bar widget, no Dock icon.
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
