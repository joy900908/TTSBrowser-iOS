import Foundation
import AVFoundation
import Combine
import CryptoKit

final class TTSManager: NSObject, ObservableObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    @Published var isSpeaking = false
    @Published var rate: Float = 0.52 // 0.42 = slow, 0.52 = normal, 0.62 = fast
    @Published var useNeuralVoice = false

    private let synthesizer = AVSpeechSynthesizer()
    private var audioPlayer: AVAudioPlayer?
    private var webSocketTask: URLSessionWebSocketTask?
    private var sentences: [String] = []
    private var currentIndex = 0
    private var activeSessionId = UUID()

    private let edgeTrustedToken = "6A5AA1D4EAFF4E9FB37E23D68491D6F4"

    override init() {
        super.init()
        synthesizer.delegate = self
        configureAudioSession()
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
    }

    func speak(text: String) {
        stop()
        configureAudioSession()
        let cleaned = text
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }

        sentences = cleaned
            .components(separatedBy: CharacterSet(charactersIn: ".!?\n"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        if sentences.isEmpty {
            sentences = [cleaned]
        }
        currentIndex = 0
        activeSessionId = UUID()
        isSpeaking = true
        speakNext()
    }

    func stop() {
        activeSessionId = UUID()
        webSocketTask?.cancel(with: .goingAway, reason: nil)
        webSocketTask = nil
        audioPlayer?.stop()
        audioPlayer = nil
        synthesizer.stopSpeaking(at: .immediate)
        sentences = []
        currentIndex = 0
        isSpeaking = false
    }

    private func speakNext() {
        guard isSpeaking, currentIndex < sentences.count else {
            DispatchQueue.main.async { self.isSpeaking = false }
            return
        }
        let chunk = sentences[currentIndex]
        currentIndex += 1
        let lang = detectLanguage(for: chunk)
        let sessionId = activeSessionId

        if useNeuralVoice {
            synthesizeWithEdgeNeural(text: chunk, lang: lang, sessionId: sessionId) { [weak self] audioData in
                guard let self = self, self.activeSessionId == sessionId, self.isSpeaking else { return }
                if let data = audioData, !data.isEmpty {
                    DispatchQueue.main.async {
                        self.playAudioData(data, fallbackText: chunk, lang: lang)
                    }
                } else {
                    DispatchQueue.main.async {
                        self.speakWithSystemVoice(text: chunk, lang: lang)
                    }
                }
            }
        } else {
            speakWithSystemVoice(text: chunk, lang: lang)
        }
    }

    private func playAudioData(_ data: Data, fallbackText: String, lang: String) {
        do {
            let player = try AVAudioPlayer(data: data)
            player.delegate = self
            player.prepareToPlay()
            self.audioPlayer = player
            if !player.play() {
                speakWithSystemVoice(text: fallbackText, lang: lang)
            }
        } catch {
            speakWithSystemVoice(text: fallbackText, lang: lang)
        }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async {
            if self.isSpeaking {
                self.speakNext()
            }
        }
    }

    // MARK: - Microsoft Edge Neural TTS (Free High-Quality AI Voice)

    private func generateSecMsGec() -> String {
        // Windows file time ticks rounded down to nearest 5 minutes
        let unixSeconds = Date().timeIntervalSince1970
        let winEpochSeconds = unixSeconds + 11644473600.0
        let rounded = floor(winEpochSeconds / 300.0) * 300.0
        let ticks = Int64(rounded * 10_000_000.0)
        let strToHash = "\(ticks)\(edgeTrustedToken)"
        let digest = SHA256.hash(data: Data(strToHash.utf8))
        return digest.map { String(format: "%02X", $0) }.joined()
    }

    private func neuralRateString() -> String {
        if rate <= 0.45 { return "-20%" }
        if rate >= 0.58 { return "+22%" }
        return "+0%"
    }

    private func escapeXML(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    private func synthesizeWithEdgeNeural(text: String, lang: String, sessionId: UUID, completion: @escaping (Data?) -> Void) {
        let gec = generateSecMsGec()
        let urlStr = "wss://speech.platform.bing.com/consumer/speech/synthesize/readaloud/edge/v1?TrustedClientToken=\(edgeTrustedToken)&Sec-MS-GEC=\(gec)&Sec-MS-GEC-Version=1-130.0.2849.68"
        guard let url = URL(string: urlStr) else {
            completion(nil)
            return
        }

        var request = URLRequest(url: url)
        request.setValue("chrome-extension://jdiccldimpdaibmpdkjnbmckianbfold", forHTTPHeaderField: "Origin")
        request.setValue("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36 Edg/130.0.0.0", forHTTPHeaderField: "User-Agent")

        let task = URLSession.shared.webSocketTask(with: request)
        self.webSocketTask = task
        task.resume()

        let voiceName = (lang == "ko-KR") ? "ko-KR-SunHiNeural" : "en-US-JennyNeural"
        let reqId = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        let timestamp = ISO8601DateFormatter().string(from: Date())

        let configMsg = "X-Timestamp:\(timestamp)\r\nContent-Type:application/json; charset=utf-8\r\nPath:speech.config\r\n\r\n{\"context\":{\"synthesis\":{\"audio\":{\"metadataoptions\":{\"sentenceBoundaryEnabled\":\"false\",\"wordBoundaryEnabled\":\"false\"},\"outputFormat\":\"audio-24khz-48kbitrate-mono-mp3\"}}}}"

        let ssml = "<speak version='1.0' xmlns='http://www.w3.org/2001/10/synthesis' xml:lang='\(lang)'><voice name='\(voiceName)'><prosody pitch='+0Hz' rate='\(neuralRateString())' volume='+0%'>\(escapeXML(text))</prosody></voice></speak>"
        let ssmlMsg = "X-RequestId:\(reqId)\r\nContent-Type:application/ssml+xml\r\nX-Timestamp:\(timestamp)Z\r\nPath:ssml\r\n\r\n\(ssml)"

        var collectedAudio = Data()
        var finished = false
        let finishOnce: (Data?) -> Void = { result in
            guard !finished else { return }
            finished = true
            task.cancel(with: .normalClosure, reason: nil)
            completion(result)
        }

        // Timeout safety (6 seconds) -> fallback to local voice
        DispatchQueue.global().asyncAfter(deadline: .now() + 6.0) {
            if !finished {
                finishOnce(nil)
            }
        }

        func receiveLoop() {
            task.receive { [weak self] result in
                guard let self = self, self.activeSessionId == sessionId, !finished else { return }
                switch result {
                case .success(let message):
                    switch message {
                    case .string(let str):
                        if str.contains("Path:turn.end") {
                            finishOnce(collectedAudio.isEmpty ? nil : collectedAudio)
                            return
                        }
                    case .data(let data):
                        if data.count > 2 {
                            let headerLen = Int(data[0]) * 256 + Int(data[1])
                            let audioStart = 2 + headerLen
                            if audioStart < data.count {
                                collectedAudio.append(data.subdata(in: audioStart..<data.count))
                            }
                        }
                    @unknown default:
                        break
                    }
                    receiveLoop()
                case .failure:
                    finishOnce(nil)
                }
            }
        }

        task.send(.string(configMsg)) { err in
            if err != nil {
                finishOnce(nil)
                return
            }
            task.send(.string(ssmlMsg)) { err2 in
                if err2 != nil {
                    finishOnce(nil)
                    return
                }
                receiveLoop()
            }
        }
    }

    // MARK: - High-Quality Local iOS Voice Fallback (Premium > Enhanced > Default)

    private func bestSystemVoice(for language: String) -> AVSpeechSynthesisVoice? {
        let voices = AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language.lowercased().hasPrefix(language.prefix(2).lowercased())
        }
        if #available(iOS 16.0, *) {
            if let premium = voices.first(where: { $0.quality == .premium || $0.identifier.lowercased().contains("premium") }) {
                return premium
            }
        }
        if let enhanced = voices.first(where: { $0.quality == .enhanced || $0.identifier.lowercased().contains("enhanced") }) {
            return enhanced
        }
        return AVSpeechSynthesisVoice(language: language)
    }

    private func speakWithSystemVoice(text: String, lang: String) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = rate
        utterance.voice = bestSystemVoice(for: lang)
        synthesizer.speak(utterance)
    }

    private func detectLanguage(for text: String) -> String {
        for scalar in text.unicodeScalars {
            if (0xAC00...0xD7AF).contains(scalar.value) || (0x3130...0x318F).contains(scalar.value) {
                return "ko-KR"
            }
        }
        return "en-US"
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async {
            if self.isSpeaking {
                self.speakNext()
            }
        }
    }
}
