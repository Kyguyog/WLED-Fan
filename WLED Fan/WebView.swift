import SwiftUI
import WebKit

@MainActor
final class WLEDWebViewCache: NSObject, ObservableObject, WKNavigationDelegate {
    static let preloadLimit = 5

    private var webViews: [UUID: WKWebView] = [:]
    private var loadedURLs: [UUID: URL] = [:]

    func webView(for device: WLEDDevice) -> WKWebView {
        let url = URL(string: "http://\(device.ip)")
        let webView: WKWebView

        if let cached = webViews[device.id] {
            webView = cached
        } else {
            let configuration = WKWebViewConfiguration()
            webView = WKWebView(frame: .zero, configuration: configuration)
            webView.navigationDelegate = self
            webView.scrollView.bounces = false
            webView.scrollView.isScrollEnabled = true
            webViews[device.id] = webView
        }

        if let url, loadedURLs[device.id] != url {
            loadedURLs[device.id] = url
            webView.load(URLRequest(url: url))
        }

        return webView
    }

    func updatePreloadedDevices(_ devices: [WLEDDevice]) {
        let preloadedDevices = Array(
            devices
                .filter { $0.preloadWebUI == true }
                .sorted { ($0.lastUsedAt ?? .distantPast) > ($1.lastUsedAt ?? .distantPast) }
                .prefix(Self.preloadLimit)
        )
        let retainedIDs = Set(preloadedDevices.map(\.id))

        let removedIDs = webViews.keys.filter { !retainedIDs.contains($0) }
        for id in removedIDs {
            webViews.removeValue(forKey: id)
            loadedURLs.removeValue(forKey: id)
        }

        for device in preloadedDevices {
            _ = webView(for: device)
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let script = """
        var meta = document.createElement('meta');
        meta.setAttribute('name', 'viewport');
        meta.setAttribute('content', 'width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no');
        document.getElementsByTagName('head')[0].appendChild(meta);
        """
        webView.evaluateJavaScript(script, completionHandler: nil)
    }
}

struct WebView: UIViewRepresentable {
    let webView: WKWebView
    let url: URL

    func makeUIView(context: Context) -> WKWebView {
        webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        if webView.url != url {
            webView.load(URLRequest(url: url))
        }
    }
}
