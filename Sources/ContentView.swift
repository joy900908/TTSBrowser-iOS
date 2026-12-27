import SwiftUI

struct ContentView: View {
    @StateObject private var tts = TTSManager()
    @State private var urlString = "https://www.google.com"
    @State private var canGoBack = false
    @State private var canGoForward = false
    @State private var webCoordinator: WebViewContainer.Coordinator?

    var body: some View {
        VStack(spacing: 0) {
            // Top URL & Navigation Bar
            HStack(spacing: 8) {
                Button(action: { webCoordinator?.goBack() }) {
                    Image(systemName: "chevron.left")
                }
                .disabled(!canGoBack)

                Button(action: { webCoordinator?.goForward() }) {
                    Image(systemName: "chevron.right")
                }
                .disabled(!canGoForward)

                TextField("URL 또는 검색어 입력", text: $urlString, onCommit: {
                    webCoordinator?.load(urlString: urlString)
                })
                .textFieldStyle(.roundedBorder)
                .autocapitalization(.none)
                .disableAutocorrection(true)
                .keyboardType(.URL)

                Button(action: { webCoordinator?.reload() }) {
                    Image(systemName: "arrow.clockwise")
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color(.systemGray6))

            // WebView
            WebViewContainer(
                urlString: $urlString,
                canGoBack: $canGoBack,
                canGoForward: $canGoForward,
                coordinatorRef: { coord in
                    DispatchQueue.main.async {
                        self.webCoordinator = coord
                    }
                }
            )

            // Bottom TTS Control Bar
            HStack(spacing: 14) {
                Button(action: {
                    if tts.isSpeaking {
                        tts.stop()
                    } else {
                        webCoordinator?.extractPageOrSelectionText { text in
                            tts.speak(text: text)
                        }
                    }
                }) {
                    Label(tts.isSpeaking ? "정지" : "읽기 (TTS)", systemImage: tts.isSpeaking ? "stop.fill" : "speaker.wave.2.fill")
                        .font(.headline)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(tts.isSpeaking ? Color.red : Color.blue)
                        .foregroundColor(.white)
                        .cornerRadius(20)
                }

                Spacer()

                HStack(spacing: 6) {
                    Text("속도")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Button("느리게") { tts.rate = 0.42 }
                        .font(.caption)
                        .buttonStyle(.bordered)
                    Button("보통") { tts.rate = 0.52 }
                        .font(.caption)
                        .buttonStyle(.bordered)
                    Button("빠르게") { tts.rate = 0.62 }
                        .font(.caption)
                        .buttonStyle(.bordered)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(.systemGray6))
        }
    }
}
