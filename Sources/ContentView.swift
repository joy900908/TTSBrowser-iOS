import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var tts = TTSManager()
    @State private var urlString = "https://www.google.com"
    @State private var canGoBack = false
    @State private var canGoForward = false
    @State private var webCoordinator: WebViewContainer.Coordinator?

    @State private var showBars = true
    @State private var hideTask: DispatchWorkItem?
    @FocusState private var isUrlFieldFocused: Bool

    // Integrated Document Reader state
    @State private var showDocImporter = false
    @State private var isViewingDocument = false
    @State private var documentTitle = ""
    @State private var documentText = ""

    var body: some View {
        ZStack {
            if isViewingDocument {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(documentTitle)
                            .font(.headline)
                            .padding(.top, 56)
                        Text(documentText.isEmpty ? "문서에서 텍스트를 추출하지 못했습니다." : documentText)
                            .font(.body)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.bottom, 70)
                    }
                    .padding(.horizontal, 16)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    revealBarsAndScheduleHide()
                }
            } else {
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
            }

            // Auto-hiding Top & Bottom Overlay Bars
            VStack(spacing: 0) {
                if showBars {
                    // Top URL & Navigation Bar
                    HStack(spacing: 8) {
                        if isViewingDocument {
                            Button(action: {
                                tts.stop()
                                isViewingDocument = false
                                revealBarsAndScheduleHide()
                            }) {
                                Label("웹", systemImage: "globe")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(Color.blue.opacity(0.15))
                                    .cornerRadius(8)
                            }
                        } else {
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
                        }

                        TextField("URL 또는 검색어 입력", text: $urlString, onCommit: {
                            isViewingDocument = false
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
                            showDocImporter = true
                            revealBarsAndScheduleHide()
                        }) {
                            Image(systemName: "folder")
                        }

                        if !isViewingDocument {
                            Button(action: {
                                webCoordinator?.reload()
                                revealBarsAndScheduleHide()
                            }) {
                                Image(systemName: "arrow.clockwise")
                            }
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
                            } else if isViewingDocument {
                                tts.speak(text: documentText)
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
        .fileImporter(
            isPresented: $showDocImporter,
            allowedContentTypes: [.pdf, .plainText, .html, .rtf, .data],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                tts.stop()
                documentTitle = url.lastPathComponent
                documentText = DocumentTextExtractor.extractText(from: url)
                isViewingDocument = true
                revealBarsAndScheduleHide()
            }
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
