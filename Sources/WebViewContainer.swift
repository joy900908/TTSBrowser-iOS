import SwiftUI
import WebKit

struct WebViewContainer: UIViewRepresentable {
    @Binding var urlString: String
    @Binding var canGoBack: Bool
    @Binding var canGoForward: Bool
    let onUserInteraction: () -> Void
    let coordinatorRef: (Coordinator) -> Void

    func makeCoordinator() -> Coordinator {
        let c = Coordinator(parent: self)
        coordinatorRef(c)
        return c
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        context.coordinator.webView = webView

        // Detect taps on the WebView without blocking links/buttons
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap))
        tap.cancelsTouchesInView = false
        tap.delegate = context.coordinator
        webView.addGestureRecognizer(tap)

        if let url = URL(string: urlString) {
            webView.load(URLRequest(url: url))
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, UIGestureRecognizerDelegate {
        var parent: WebViewContainer
        weak var webView: WKWebView?

        init(parent: WebViewContainer) {
            self.parent = parent
        }

        @objc func handleTap() {
            DispatchQueue.main.async {
                self.parent.onUserInteraction()
            }
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            true
        }

        func load(urlString: String) {
            var trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.hasPrefix("http://") && !trimmed.hasPrefix("https://") {
                if trimmed.contains(".") && !trimmed.contains(" ") {
                    trimmed = "https://" + trimmed
                } else {
                    let q = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmed
                    trimmed = "https://www.google.com/search?q=\(q)"
                }
            }
            if let url = URL(string: trimmed) {
                webView?.load(URLRequest(url: url))
            }
        }

        func goBack() { webView?.goBack() }
        func goForward() { webView?.goForward() }
        func reload() { webView?.reload() }

        func extractPageOrSelectionText(completion: @escaping (String) -> Void) {
            let js = """
            (function() {
              var sel = window.getSelection ? window.getSelection().toString().trim() : '';
              if (sel && sel.length > 0) return sel;
              var article = document.querySelector('article, main, #content, .content');
              var raw = (article ? article.innerText : document.body.innerText) || '';
              return raw.slice(0, 12000);
            })();
            """
            webView?.evaluateJavaScript(js) { res, _ in
                completion((res as? String) ?? "")
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            DispatchQueue.main.async {
                self.parent.urlString = webView.url?.absoluteString ?? self.parent.urlString
                self.parent.canGoBack = webView.canGoBack
                self.parent.canGoForward = webView.canGoForward
            }
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if navigationAction.targetFrame == nil {
                webView.load(navigationAction.request)
            }
            return nil
        }
    }
}
