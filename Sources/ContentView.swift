import SwiftUI

struct ContentView: View {
    @StateObject private var tts = TTSManager()
    @State private var urlString = "https://www.google.com"
    @State private var canGoBack = false
    @State private var canGoForward = false
    @State private var webCoordinator: WebViewContainer.Coordinator?

    @State private var showBars = true
    @State private var hideTask: DispatchWorkItem?
    @FocusState private var isUrlFieldFocused: Bool

    var body: some View {
        ZStack {
            // Fullscreen WebView
            WebViewContainer(
                urlString: $urlString,
                canGoBack: $canGoBack,
                canGoForward: $canGoForward,
                onUserInteraction: {
                    revealBarsAndScheduleHide()
                },
                coordinatorRef: { coord in
                    DispatchQueue.main.async {
                        self.webCoordinator = coord
                    }
                }
            )
            .ignoresSafeArea(.container, edges: .bottom)

            // Auto-hiding Top & Bottom Overlay Bars
            VStack(spacing: 0) {
                if showBars {
                    // Top URL & Navigation Bar
                    HStack(spacing: 8) {
                        Button(action: {
                            webCoordinator?.goBack()
                            revealBarsAndScheduleHide()
                        }) {
                            Image(systemName: "chevron.left")
                        }
                        .disabled(!canGoBack)

                        Button(action: {
                            webCoordinator?.goForward()
                            revealBarsAndScheduleHide()
                        }) {
                            Image(systemName: "chevron.right")
                        }
                        .disabled(!canGoForward)

                        TextField("URL 또는 검색어 입력", text: $urlString, onCommit: {
                            webCoordinator?.load(urlString: urlString)
                            isUrlFieldFocused = false
                            revealBarsAndScheduleHide()
                        })
                        .focused($isUrlFieldFocused)
                        .textFieldStyle(.roundedBorder)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        .keyboardType(.URL)

                        Button(action: {
                            webCoordinator?.reload()
                            revealBarsAndScheduleHide()
                        }) {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }

                Spacer()

                if showBars {
                    // Bottom TTS Control Bar
                    HStack(spacing: 10) {
                        Button(action: {
                            if tts.isSpeaking {
                                tts.stop()
                            } else {
                                webCoordinator?.extractPageOrSelectionText { text in
                                    tts.speak(text: text)
                                }
                            }
                            revealBarsAndScheduleHide()
                        }) {
                            Label(tts.isSpeaking ? "정지" : "읽기 (AI)", systemImage: tts.isSpeaking ? "stop.fill" : "speaker.wave.2.fill")
                                .font(.subheadline.bold())
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(tts.isSpeaking ? Color.red : Color.blue)
                                .foregroundColor(.white)
                                .cornerRadius(20)
                        }

                        Spacer()

                        HStack(spacing: 4) {
                            Button("느리게") {
                                tts.rate = 0.42
                                revealBarsAndScheduleHide()
                            }
                            .font(.caption)
                            .buttonStyle(.bordered)
                            .tint(tts.rate <= 0.45 ? .blue : .secondary)

                            Button("보통") {
                                tts.rate = 0.52
                                revealBarsAndScheduleHide()
                            }
                            .font(.caption)
                            .buttonStyle(.bordered)
                            .tint(tts.rate > 0.45 && tts.rate < 0.58 ? .blue : .secondary)

                            Button("빠르게") {
                                tts.rate = 0.62
                                revealBarsAndScheduleHide()
                            }
                            .font(.caption)
                            .buttonStyle(.bordered)
                            .tint(tts.rate >= 0.58 ? .blue : .secondary)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.25), value: showBars)
        }
        .onAppear {
            scheduleHideBars()
        }
        .onChange(of: isUrlFieldFocused) { focused in
            if focused {
                hideTask?.cancel()
                showBars = true
            } else {
                scheduleHideBars()
            }
        }
    }

    private func revealBarsAndScheduleHide() {
        if !showBars {
            withAnimation(.easeInOut(duration: 0.25)) {
                showBars = true
            }
        }
        scheduleHideBars()
    }

    private func scheduleHideBars() {
        hideTask?.cancel()
        guard !isUrlFieldFocused else { return }
        let task = DispatchWorkItem {
            if !isUrlFieldFocused {
                withAnimation(.easeInOut(duration: 0.25)) {
                    showBars = false
                }
            }
        }
        hideTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5, execute: task)
    }
}
