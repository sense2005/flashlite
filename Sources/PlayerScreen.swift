import SwiftUI
import WebKit

// MARK: - 自定义协议：App 内置网页 + 沙盒里的 swf 都当同源资源

final class FlashSchemeHandler: NSObject, WKURLSchemeHandler {
    static let scheme = "flashlite"

    private let webRoot: URL
    private let swfRoot: URL

    init(webRoot: URL, swfRoot: URL) {
        self.webRoot = webRoot
        self.swfRoot = swfRoot
    }

    static func mime(for ext: String) -> String {
        switch ext.lowercased() {
        case "html", "htm": return "text/html; charset=utf-8"
        case "js", "mjs":   return "text/javascript; charset=utf-8"
        case "css":         return "text/css; charset=utf-8"
        case "json":        return "application/json; charset=utf-8"
        case "wasm":        return "application/wasm"
        case "swf":         return "application/x-shockwave-flash"
        case "png":         return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "mp3":         return "audio/mpeg"
        case "wav":         return "audio/wav"
        case "woff2":       return "font/woff2"
        default:            return "application/octet-stream"
        }
    }

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url else { return fail(task, "bad url") }
        let host = url.host ?? "app"
        var path = url.path
        if path.hasPrefix("/") { path.removeFirst() }
        path = path.removingPercentEncoding ?? path

        let base = (host == "swf") ? swfRoot : webRoot
        var file = base.appendingPathComponent(path)
        if host != "swf" && path.isEmpty { file = base.appendingPathComponent("player.html") }

        guard FileManager.default.fileExists(atPath: file.path) else {
            fail(task, "not found: \(host)/\(path)")
            return
        }
        do {
            let data = try Data(contentsOf: file, options: .mappedIfSafe)
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                       headerFields: [
                                        "Content-Type": Self.mime(for: file.pathExtension),
                                        "Content-Length": "\(data.count)",
                                        "Access-Control-Allow-Origin": "*",
                                        "Cache-Control": "no-cache"
                                       ])!
            task.didReceive(resp)
            task.didReceive(data)
            task.didFinish()
        } catch {
            fail(task, error.localizedDescription)
        }
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}

    private func fail(_ task: WKURLSchemeTask, _ msg: String) {
        let url = task.request.url ?? URL(string: "\(Self.scheme)://app/")!
        let body = Data("{\"error\":\"\(msg)\"}".utf8)
        let resp = HTTPURLResponse(url: url, statusCode: 404, httpVersion: "HTTP/1.1",
                                   headerFields: ["Content-Type": "application/json",
                                                  "Access-Control-Allow-Origin": "*",
                                                  "Content-Length": "\(body.count)"])!
        task.didReceive(resp)
        task.didReceive(body)
        task.didFinish()
    }
}

// MARK: - WKWebView 包装

struct FlashWebView: UIViewRepresentable {
    let swfName: String
    var onExit: () -> Void
    var onRotate: () -> Void = {}

    func makeCoordinator() -> Coordinator { Coordinator(onExit: onExit, onRotate: onRotate) }

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.mediaTypesRequiringUserActionForPlayback = []

        let web = Bundle.main.resourceURL?.appendingPathComponent("web")
            ?? Bundle.main.bundleURL.appendingPathComponent("web")
        var swfDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        swfDir.appendPathComponent("SWF", isDirectory: true)
        cfg.setURLSchemeHandler(FlashSchemeHandler(webRoot: web, swfRoot: swfDir),
                                forURLScheme: FlashSchemeHandler.scheme)

        let uc = WKUserContentController()
        uc.add(context.coordinator, name: "fl")
        let js = """
        (function(){
          var m=document.querySelector('meta[name=viewport]');
          if(m) m.setAttribute('content','width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no,viewport-fit=cover');
          document.addEventListener('gesturestart', function(e){ e.preventDefault(); }, {passive:false});
          document.addEventListener('dblclick', function(e){ e.preventDefault(); }, {passive:false});
        })();
        """
        uc.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        cfg.userContentController = uc

        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.isOpaque = false
        wv.backgroundColor = .black
        wv.scrollView.isScrollEnabled = false
        wv.scrollView.bounces = false
        wv.scrollView.contentInsetAdjustmentBehavior = .never
        wv.allowsBackForwardNavigationGestures = false
        if #available(iOS 16.4, *) { wv.isInspectable = true }
        context.coordinator.webView = wv

        var comps = URLComponents()
        comps.scheme = FlashSchemeHandler.scheme
        comps.host = "app"
        comps.path = "/player.html"
        comps.queryItems = [
            URLQueryItem(name: "swf", value: swfName),
            URLQueryItem(name: "embed", value: "1")
        ]
        if let u = comps.url { wv.load(URLRequest(url: u)) }
        return wv
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.stopLoading()
        uiView.configuration.userContentController.removeAllUserScripts()
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: "fl")
    }

    final class Coordinator: NSObject, WKScriptMessageHandler {
        let onExit: () -> Void
        let onRotate: () -> Void
        weak var webView: WKWebView?
        init(onExit: @escaping () -> Void, onRotate: @escaping () -> Void) {
            self.onExit = onExit
            self.onRotate = onRotate
        }

        func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let s = message.body as? String else { return }
            switch s {
            case "close": onExit()
            case "rotate": onRotate()
            default: break
            }
        }
    }
}

// MARK: - 播放页

struct PlayerScreen: View {
    let item: SwfLibrary.Item
    @Environment(\.dismiss) private var dismiss
    @State private var showHUD = true

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            FlashWebView(swfName: item.url.lastPathComponent,
                         onExit: { dismiss() },
                         onRotate: { OrientationManager.shared.toggle() })
                .ignoresSafeArea()
            if !showHUD {
                Button { withAnimation { showHUD = true } } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 26, height: 26)
                        .background(Color.black.opacity(0.22))
                        .foregroundColor(.white.opacity(0.45))
                        .clipShape(Circle())
                }
                .padding(.top, 6)
                .padding(.trailing, 8)
            }
            if showHUD {
                HStack(spacing: 10) {
                    Button { OrientationManager.shared.toggle() } label: {
                        Image(systemName: "rectangle.landscape.rotate")
                            .font(.system(size: 13, weight: .bold))
                            .frame(width: 30, height: 30)
                            .background(Color.black.opacity(0.45))
                            .foregroundColor(.white.opacity(0.85))
                            .clipShape(Circle())
                    }
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .frame(width: 30, height: 30)
                            .background(Color.black.opacity(0.45))
                            .foregroundColor(.white.opacity(0.85))
                            .clipShape(Circle())
                    }
                }
                .padding(.top, 10)
                .padding(.trailing, 14)
            }
        }
        .modifier(HideSystemOverlays())
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            OrientationManager.shared.forceLandscape()
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
                withAnimation { showHUD = false }
            }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            OrientationManager.shared.set(.portrait)
        }
    }

}

/// iOS16+ 隐藏 Home 指示器；低版本忽略
struct HideSystemOverlays: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 16.0, *) {
            content.persistentSystemOverlays(.hidden)
        } else {
            content
        }
    }
}