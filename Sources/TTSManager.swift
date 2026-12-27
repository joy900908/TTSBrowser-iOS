import Foundation
import AVFoundation
import Combine

final class TTSManager: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    @Published var isSpeaking = false
    @Published var rate: Float = 0.52 // Default natural speed

    private let synthesizer = AVSpeechSynthesizer()
    private var sentences: [String] = []
    private var currentIndex = 0

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func speak(text: String) {
        stop()
        let cleaned = text
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }

        // Split into manageable sentences for smooth playback
        sentences = cleaned
            .components(separatedBy: CharacterSet(charactersIn: ".!?\n"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        if sentences.isEmpty {
            sentences = [cleaned]
        }
        currentIndex = 0
        isSpeaking = true
        speakNext()
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        sentences = []
        currentIndex = 0
        isSpeaking = false
    }

    private func speakNext() {
        guard currentIndex < sentences.count else {
            isSpeaking = false
            return
        }
        let chunk = sentences[currentIndex]
        currentIndex += 1

        let utterance = AVSpeechUtterance(string: chunk)
        utterance.rate = rate
        utterance.voice = AVSpeechSynthesisVoice(language: detectLanguage(for: chunk))
        synthesizer.speak(utterance)
    }

    private func detectLanguage(for text: String) -> String {
        // Detect Hangul characters for Korean, otherwise English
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
