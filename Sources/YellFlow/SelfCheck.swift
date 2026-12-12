import Foundation

/// `YellFlow --self-check`: the text rules against cases taken from real
/// dictations. The Command Line Tools have no XCTest, so the checks live in
/// the binary; they load no model and leave the personal dictionaries alone.
enum SelfCheck {

    static func run() -> Bool {
        var failed = 0
        func check(_ name: String, _ got: String, _ want: String) {
            if got == want { return }
            failed += 1
            print("❌ \(name): \"\(got)\" instead of \"\(want)\"")
        }
        func word(_ text: String, _ confidence: Float = 1) -> SoundAlike.Word { .init(text: text, confidence: confidence) }
        func words(_ text: String, unsure: Set<String> = []) -> [SoundAlike.Word] {
            text.split(separator: " ").map { word(String($0), unsure.contains(String($0)) ? 0.5 : 1) }
        }

        // Pieces of one take: a full stop before a lowercase start was the cut, not the sentence.
        check("join comma", TextCleanup.join(["sulle cose rotte.", "quindi col multimetro."]), "sulle cose rotte, quindi col multimetro.")
        check("join sentence", TextCleanup.join(["Prima frase.", "Seconda frase."]), "Prima frase. Seconda frase.")
        check("join ellipsis", TextCleanup.join(["non lo so...", "vediamo"]), "non lo so... vediamo")
        check("join empty", TextCleanup.join(["", "  ", "Ciao.", ""]), "Ciao.")
        check("join question", TextCleanup.join(["Cosa sarebbe?", "non lo so"]), "Cosa sarebbe? non lo so")

        // Vocabulary by sound: W said the Italian way, applied even when the model is sure.
        let terms = ["Mobile Watt", "Yell Flow", "Hoffman", "powerbank", "Vercel"]
        check("vatt", SoundAlike.apply(words("la pagina di Mobile Vatt."), terms: terms), "la pagina di Mobile Watt.")
        check("vat", SoundAlike.apply(words("come mobile vat, capito"), terms: terms), "come Mobile Watt, capito")
        check("el flow", SoundAlike.apply(words("apri El Flow adesso", unsure: ["El"]), terms: terms), "apri Yell Flow adesso")
        check("sure words stay", SoundAlike.apply(words("un bel flusso di lavoro"), terms: terms), "un bel flusso di lavoro")
        check("silent h", SoundAlike.apply(words("quella di Ofman e basta", unsure: ["Ofman"]), terms: terms), "quella di Hoffman e basta")
        check("power bank", SoundAlike.apply(words("il power bank è scarico"), terms: terms), "il powerbank è scarico")

        // What reaches the decoder: names, never acronyms.
        check("boostable", ParakeetEngine.boostable(["Mobile Watt", "API", "QR", "MQTT", "NASA", "hero", "Vercel", "IBM Italia", "Zigbee IoT", "macos", "UNESCO"]).joined(separator: "|"),
              "Mobile Watt|Vercel|Zigbee IoT|macos")

        // Phantoms in another language.
        check("cyrillic", SpeechGate.finish("Привез окей, дай.", speechSeconds: 18, gate: true), "")
        check("slavic short", SpeechGate.finish("Priestov, mislim česia obi umjeno.", speechSeconds: 3, gate: true), "")
        check("italian accents", SpeechGate.finish("Perché è così, più o meno, là.", speechSeconds: 3, gate: true), "Perché è così, più o meno, là.")
        check("french name", SpeechGate.finish("Ho chiamato François e Günther.", speechSeconds: 3, gate: true), "Ho chiamato François e Günther.")
        check("phantom grazie", SpeechGate.finish("Grazie.", speechSeconds: 0.5, gate: true), "")
        check("real grazie", SpeechGate.finish("Grazie.", speechSeconds: 1.4, gate: true), "Grazie.")

        check("fillers", TextCleanup.clean("ehm, allora  vediamo ."), "Allora vediamo.")

        // A recording comes back from disk as long as it went in.
        let id = UUID()
        let tone = (0..<32_000).map { Float(sin(Double($0) * 0.05)) * 0.2 }
        let url = Recordings.url(id: id, date: Date(timeIntervalSince1970: 0), in: FileManager.default.temporaryDirectory.appendingPathComponent("yellflow-check"))
        Recordings.write(samples: tone, to: url)
        let back = (try? loadAudioFileAs16kMono(url: url))?.count ?? 0
        if abs(back - tone.count) > 3_200 {
            failed += 1
            print("❌ recording: \(back) samples back instead of \(tone.count)")
        }
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent().deletingLastPathComponent())

        print(failed == 0 ? "SELF-CHECK: OK" : "SELF-CHECK: \(failed) FAILED")
        return failed == 0
    }
}
