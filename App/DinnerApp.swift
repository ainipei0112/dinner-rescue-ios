import SwiftUI
import UIKit
import WebKit

@main
struct DinnerApp: App {
    @State private var share: ShareItem?
    var body: some Scene {
        WindowGroup {
            DinnerScreen { share = ShareItem(text: $0) }
                .background(Color(red: 1, green: 0.97, blue: 0.93).ignoresSafeArea())
                .onOpenURL { url in
                    guard url.scheme == "dinnerrescue", url.host == "share",
                          let name = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "meal" })?.value,
                          !name.isEmpty, name.count <= 200 else { return }
                    share = ShareItem(text: "我用晚餐救星抽到了「\(name)」！")
                }
                .sheet(item: $share) { ShareSheet(text: $0.text) }
        }
    }
}

struct ShareItem: Identifiable { let id = UUID(); let text: String }
struct ShareSheet: UIViewControllerRepresentable {
    let text: String
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [text, Menu.site], applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct DinnerScreen: UIViewRepresentable {
    let share: (String) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(share: share) }
    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        for channel in Coordinator.channels {
            config.userContentController.addScriptMessageHandler(context.coordinator, contentWorld: .page, name: channel)
        }
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.loadFileURL(Coordinator.page, allowingReadAccessTo: Coordinator.page)
        return view
    }
    func updateUIView(_ view: WKWebView, context: Context) {}
    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        for channel in Coordinator.channels {
            view.configuration.userContentController.removeScriptMessageHandler(forName: channel, contentWorld: .page)
        }
    }

    @MainActor final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandlerWithReply {
        static let page = Bundle.main.url(forResource: "index", withExtension: "html")!
        static let channels = ["dinnerRPC", "dinnerShare", "dinnerMenu"]
        let share: (String) -> Void
        init(share: @escaping (String) -> Void) { self.share = share }

        func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = action.request.url else { decisionHandler(.cancel); return }
            if url == Self.page, action.targetFrame?.isMainFrame == true { decisionHandler(.allow); return }
            decisionHandler(.cancel)
            if action.sourceFrame.isMainFrame, url.scheme == "https",
               url.host == "accounts.google.com" || (url.host == "www.google.com" && url.path.hasPrefix("/maps")) {
                UIApplication.shared.open(url)
            }
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage,
                                   replyHandler: @escaping (Any?, String?) -> Void) {
            guard message.frameInfo.isMainFrame, message.frameInfo.request.url == Self.page else {
                replyHandler(nil, "無法使用"); return
            }
            do {
                switch message.name {
                case "dinnerShare":
                    guard let text = message.body as? String else { replyHandler(nil, "缺少分享內容"); return }
                    share(text); replyHandler(true, nil)
                case "dinnerMenu":
                    let data = try JSONSerialization.data(withJSONObject: message.body)
                    try Menu.save(JSONDecoder().decode([Meal].self, from: data))
                    replyHandler(true, nil)
                case "dinnerRPC":
                    guard let body = message.body as? [String: Any], let method = body["method"] as? String,
                          ["getDinnerCatalog", "syncFoods", "syncDinnerGoogleFoods", "beginDinnerGoogleLogin", "finishDinnerGoogleLogin", "endDinnerGoogleLogin"].contains(method),
                          body["args"] is [Any] else { replyHandler(nil, "無效的同步請求"); return }
                    var request = URLRequest(url: Menu.site.appendingPathComponent("api/rpc"))
                    request.httpMethod = "POST"
                    request.timeoutInterval = 25
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    request.setValue("https://dinner-rescue.ainipei0112.workers.dev", forHTTPHeaderField: "Origin")
                    request.httpBody = try JSONSerialization.data(withJSONObject: body)
                    Task {
                        do {
                            let (data, response) = try await URLSession.shared.data(for: request)
                            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
                            replyHandler(try JSONSerialization.jsonObject(with: data), nil)
                        } catch { replyHandler(nil, "無法同步，請稍後再試。") }
                    }
                default: replyHandler(nil, "無效操作")
                }
            } catch { replyHandler(nil, "無法讀取清單") }
        }

        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            guard let root = webView.window?.rootViewController, root.presentedViewController == nil else {
                completionHandler(false); return
            }
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in completionHandler(false) })
            alert.addAction(UIAlertAction(title: "確認", style: .default) { _ in completionHandler(true) })
            root.present(alert, animated: true)
        }
    }
}
