import Combine
import SwiftUI
import WebKit

@MainActor
public final class InAppBrowserController: NSObject, ObservableObject {
    @Published public private(set) var canGoBack: Bool = false
    @Published public private(set) var canGoForward: Bool = false
    @Published public private(set) var isLoading: Bool = false
    @Published public private(set) var pageTitle: String = "YouTube"
    @Published public private(set) var currentURLString: String = "https://m.youtube.com"
    @Published public var isExpandedFullScreen: Bool = false

    public let webView: WKWebView

    public override init() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = WKWebsiteDataStore.default() // Persists YouTube login & playlists
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.allowsPictureInPictureMediaPlayback = true

        let wv = WKWebView(frame: .zero, configuration: config)
        wv.overrideUserInterfaceStyle = .dark
        wv.allowsBackForwardNavigationGestures = true
        wv.customUserAgent = "Mozilla/5.0 (iPad; CPU OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
        self.webView = wv

        super.init()
        wv.navigationDelegate = self
        wv.uiDelegate = self
        load(urlString: "https://m.youtube.com")
    }

    public func load(urlString: String) {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let normalized: String
        if trimmed.contains("://") {
            normalized = trimmed
        } else if trimmed.contains(".") && !trimmed.contains(" ") {
            normalized = "https://\(trimmed)"
        } else {
            let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmed
            normalized = "https://m.youtube.com/results?search_query=\(encoded)"
        }
        guard let url = URL(string: normalized),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            return
        }
        currentURLString = url.absoluteString
        webView.load(URLRequest(url: url))
    }

    public func goBack() {
        if webView.canGoBack { webView.goBack() }
    }

    public func goForward() {
        if webView.canGoForward { webView.goForward() }
    }

    public func reload() {
        webView.reload()
    }

    fileprivate func syncState() {
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
        isLoading = webView.isLoading
        if let title = webView.title, !title.isEmpty { pageTitle = title }
        if let url = webView.url?.absoluteString { currentURLString = url }
    }
}

extension InAppBrowserController: WKNavigationDelegate, WKUIDelegate {
    public nonisolated func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        Task { @MainActor [weak self] in self?.syncState() }
    }

    public nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor [weak self] in self?.syncState() }
    }

    public nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor [weak self] in self?.syncState() }
    }

    public func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        // Keep target=_blank links inside the same in-app browser
        if navigationAction.targetFrame == nil, let url = navigationAction.request.url {
            webView.load(URLRequest(url: url))
        }
        return nil
    }
}

public struct PersistentWKWebView: UIViewRepresentable {
    public let webView: WKWebView

    public func makeUIView(context: Context) -> WKWebView { webView }
    public func updateUIView(_ uiView: WKWebView, context: Context) {}
}

public struct InAppTheaterWebView: View {
    @EnvironmentObject var env: AppEnvironment
    @ObservedObject var browser: InAppBrowserController
    @State private var urlInput: String = ""
    @State private var showExternalButton: Bool = true

    public init(browser: InAppBrowserController, showExternalButton: Bool = true) {
        self.browser = browser
        _showExternalButton = State(initialValue: showExternalButton)
    }

    public var body: some View {
        let palette = env.palette

        VStack(spacing: 8) {
            if browser.isExpandedFullScreen {
                Button {
                    browser.isExpandedFullScreen = false
                } label: {
                    Label(env.language == .arabic ? "تصغير" : "Exit full screen", systemImage: "arrow.down.right.and.arrow.up.left")
                        .frame(minHeight: 44)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, 12)
            } else {
            HStack(spacing: 8) {
                navIcon("chevron.backward", enabled: browser.canGoBack, palette: palette) { browser.goBack() }
                navIcon("chevron.forward", enabled: browser.canGoForward, palette: palette) { browser.goForward() }
                navIcon("arrow.clockwise", enabled: true, palette: palette) { browser.reload() }

                siteChip("YouTube", url: "https://m.youtube.com", palette: palette)
                siteChip("Shahid", url: "https://shahid.mbc.net", palette: palette)
                siteChip("Google", url: "https://www.google.com", palette: palette)

                TextField(env.language == .arabic ? "رابط أو بحث يوتيوب..." : "URL or YouTube search...", text: $urlInput)
                    .textFieldStyle(.plain)
                    .foregroundStyle(palette.primaryText)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 10).fill(palette.surfaceElevated))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .onSubmit {
                        browser.load(urlString: urlInput)
                        urlInput = ""
                    }

                Button {
                    browser.load(urlString: urlInput)
                    urlInput = ""
                } label: {
                    Text(env.language == .arabic ? "فتح" : "Go")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 10).fill(palette.accent))
                }
                .buttonStyle(.plain)

                if showExternalButton {
                    navIcon(browser.isExpandedFullScreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right", enabled: true, palette: palette) {
                        browser.isExpandedFullScreen.toggle()
                    }
                    navIcon("safari", enabled: true, palette: palette) {
                        env.openExternalURL(primary: browser.currentURLString, fallback: "https://m.youtube.com")
                    }
                }
            }

            }

            ZStack(alignment: .top) {
                PersistentWKWebView(webView: browser.webView)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(palette.border, lineWidth: 1)
                    )
                if browser.isLoading {
                    ProgressView()
                        .progressViewStyle(.linear)
                        .tint(palette.accent)
                        .padding(.horizontal, 14)
                        .padding(.top, 2)
                }
            }
        }
    }

    private func navIcon(_ icon: String, enabled: Bool, palette: AltimaPalette, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(enabled ? palette.primaryText : palette.secondaryText.opacity(0.4))
                .frame(width: 36, height: 34)
                .background(RoundedRectangle(cornerRadius: 10).fill(palette.surfaceElevated))
        }
        .disabled(!enabled)
        .buttonStyle(.plain)
    }

    private func siteChip(_ title: String, url: String, palette: AltimaPalette) -> some View {
        let active = browser.currentURLString.lowercased().contains(title.lowercased())
        return Button {
            browser.load(urlString: url)
        } label: {
            Text(title)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(active ? .white : palette.primaryText)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(active ? palette.accent : palette.surfaceElevated)
                )
        }
        .buttonStyle(.plain)
    }
}
