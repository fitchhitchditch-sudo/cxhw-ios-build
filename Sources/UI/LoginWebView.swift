import SwiftUI
import WebKit

struct LoginWebView: View {
    enum Mode {
        case login
        case antispider
    }

    let mode: Mode
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var statusText: String = ""
    @State private var isExtracting = false

    private var targetURL: URL {
        switch mode {
        case .login:
            return URL(string: "https://passport2.chaoxing.com/login?fid=&refer=https%3A%2F%2Fi.chaoxing.com")!
        case .antispider:
            return URL(string: "https://mooc1.chaoxing.com/antispiderShowVerify.ac")!
        }
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                ChaoxingWebViewRepresentable(
                    url: targetURL,
                    mode: mode,
                    onStatus: { statusText = $0 },
                    onCookiesCaptured: { jar in
                        Task {
                            await store.applyLoginCookie(jar)
                            dismiss()
                        }
                    }
                )
                .ignoresSafeArea(edges: .bottom)

                if !statusText.isEmpty {
                    Text(statusText)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .glassEffect(.regular, in: .capsule)
                        .padding(.bottom, 16)
                }
            }
            .navigationTitle(mode == .login ? "登录学习通" : "风控验证")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(mode == .login ? "我已登录" : "我已过验证") {
                        Task {
                            isExtracting = true
                            let jar = await ChaoxingCookieBridge.collectChaoxingCookies()
                            await store.applyLoginCookie(jar)
                            isExtracting = false
                            dismiss()
                        }
                    }
                    .disabled(isExtracting)
                }
            }
        }
    }
}

private enum ChaoxingCookieBridge {
    static let hosts: Set<String> = [
        "chaoxing.com",
        "passport2.chaoxing.com",
        "i.chaoxing.com",
        "mooc1.chaoxing.com",
        "mooc1-1.chaoxing.com",
        "mooc1-2.chaoxing.com",
        "mooc2-ans.chaoxing.com",
        "notice.chaoxing.com",
        "mooc1-api.chaoxing.com",
        "mobilelearn.chaoxing.com"
    ]

    @MainActor
    static func collectChaoxingCookies() async -> String {
        let store = WKWebsiteDataStore.default().httpCookieStore
        let all = await store.allCookies()
        var merged: [String: String] = [:]
        for cookie in all {
            let dom = cookie.domain.lowercased()
            let matches = hosts.contains { dom == $0 || dom == ".\($0)" || dom.hasSuffix(".chaoxing.com") }
            if matches {
                merged[cookie.name] = cookie.value
            }
        }
        return merged.map { "\($0.key)=\($0.value)" }.joined(separator: "; ")
    }
}

private struct ChaoxingWebViewRepresentable: UIViewRepresentable {
    let url: URL
    let mode: LoginWebView.Mode
    let onStatus: (String) -> Void
    let onCookiesCaptured: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(mode: mode, onStatus: onStatus, onCookiesCaptured: onCookiesCaptured)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = context.coordinator
        web.customUserAgent = ChaoxingHTTP.uaPC
        web.load(URLRequest(url: url))
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate {
        let mode: LoginWebView.Mode
        let onStatus: (String) -> Void
        let onCookiesCaptured: (String) -> Void
        private var finishedOnce = false

        init(mode: LoginWebView.Mode, onStatus: @escaping (String) -> Void, onCookiesCaptured: @escaping (String) -> Void) {
            self.mode = mode
            self.onStatus = onStatus
            self.onCookiesCaptured = onCookiesCaptured
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            let current = webView.url?.absoluteString ?? ""
            Task { @MainActor in
                let jar = await ChaoxingCookieBridge.collectChaoxingCookies()
                if mode == .login {
                    if jar.contains("_uid=") && !current.contains("passport2.chaoxing.com/login") && !finishedOnce {
                        finishedOnce = true
                        onStatus("检测到已登录，正在保存凭证…")
                        onCookiesCaptured(jar)
                    } else if jar.contains("_uid=") {
                        onStatus("已检测到登录态，点右上角「我已登录」完成")
                    } else {
                        onStatus("请完成学习通账号/扫码登录")
                    }
                } else {
                    if !current.lowercased().contains("antispider") && jar.contains("_uid=") && !finishedOnce {
                        finishedOnce = true
                        onStatus("验证已通过，正在返回…")
                        onCookiesCaptured(jar)
                    } else {
                        onStatus("请完成图形验证后点右上角「我已过验证」")
                    }
                }
            }
        }
    }
}
