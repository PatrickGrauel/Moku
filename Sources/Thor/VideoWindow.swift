import AppKit
import WebKit
import ThorCore

/// Plays one YouTube video and nothing else.
@MainActor
final class VideoWindow: NSObject, WKNavigationDelegate, WKUIDelegate, NSWindowDelegate {
    private var window: NSWindow?
    private(set) var web: WKWebView?
    private static let origin = "https://app.thor.focus"

    func show(_ video: StudyVideo) {
        close()
        let config = WKWebViewConfiguration()
        config.mediaTypesRequiringUserActionForPlayback = []
        let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 640, height: 360), configuration: config)
        web.navigationDelegate = self
        web.uiDelegate = self
        let w = NSWindow(contentRect: web.frame, styleMask: [.titled, .closable, .miniaturizable, .resizable],
                         backing: .buffered, defer: false)
        w.title = video.title
        w.contentView = web
        w.contentAspectRatio = NSSize(width: 16, height: 9)
        w.isReleasedWhenClosed = false
        w.delegate = self
        w.center()
        self.web = web
        window = w
        web.loadHTMLString(Self.page(video.id), baseURL: URL(string: Self.origin))
        w.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    func close() { window?.close() }

    func windowWillClose(_ notification: Notification) {
        web?.stopLoading()
        web?.loadHTMLString("", baseURL: nil) // stops the audio
        web = nil
        window = nil
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = action.request.url else { return .cancel }
        if action.targetFrame?.isMainFrame == true {
            return url.absoluteString == "about:blank" || url.absoluteString.hasPrefix(Self.origin) ? .allow : .cancel
        }
        return action.targetFrame == nil ? .cancel : .allow
    }

    /// Links that want a new window (title, YouTube logo, suggestions) go nowhere.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? { nil }

    /// `id` is safe to insert: StudyVideo only accepts [A-Za-z0-9_-]{11}.
    private static func page(_ id: String) -> String {
        """
        <!doctype html><meta name="referrer" content="strict-origin-when-cross-origin">
        <style>html,body,#p{margin:0;width:100%;height:100%;background:#000;overflow:hidden}
        #e{color:#ddd;font:15px -apple-system;padding:24px;display:none}</style>
        <div id="p"></div><div id="e"></div>
        <script src="https://www.youtube.com/iframe_api"></script>
        <script>
        const ID="\(id)"; let player; window.thorState="loading";
        function onYouTubeIframeAPIReady(){
          player=new YT.Player("p",{videoId:ID,width:"100%",height:"100%",
            playerVars:{autoplay:1,rel:0,loop:1,playlist:ID,playsinline:1,origin:"\(origin)"},
            events:{
              onReady:e=>{window.thorState="ready";e.target.playVideo()},
              onStateChange:e=>{window.thorState="state "+e.data;
                const now=e.target.getVideoData().video_id;
                if(now&&now!==ID)e.target.loadVideoById(ID)},
              onError:e=>{window.thorState="error "+e.data;
                document.getElementById("p").style.display="none";
                const box=document.getElementById("e");box.style.display="block";
                box.textContent="YouTube won't play this video here (error "+e.data+"). Its owner may not allow playback outside YouTube."}
            }});
        }
        </script>
        """
    }
}
