import SwiftUI
import WebKit

struct HelpWebView: NSViewRepresentable {
    let helpFileName: String

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        // 同梱リソースへのアクセスを許可
        config.preferences.setValue(true, forKey: "allowFileAccessFromFileURLs")
        config.setValue(true, forKey: "allowUniversalAccessFromFileURLs")
        
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.setValue(false, forKey: "drawsBackground") // 透過背景対応
        return webView
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        if let url = Bundle.main.url(forResource: helpFileName, withExtension: "html") {
            nsView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
    }
}

struct HelpView: View {
    let isJapanese: Bool
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            HelpWebView(helpFileName: isJapanese ? "help_ja" : "help_en")
                .background(Color(NSColor.windowBackgroundColor))
                .edgesIgnoringSafeArea(.all)
                .frame(minWidth: 600, minHeight: 400)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(isJapanese ? "閉じる" : "Close") {
                            dismiss()
                        }
                    }
                }
        }
        .navigationTitle(isJapanese ? "DepthStereo ヘルプ" : "DepthStereo Help")
        .onAppear {
            // Find the window and disable state restoration so it doesn't auto-open next launch
            DispatchQueue.main.async {
                let helpTitle = isJapanese ? "DepthStereo ヘルプ" : "DepthStereo Help"
                if let window = NSApplication.shared.windows.first(where: { $0.title == helpTitle }) {
                    window.isRestorable = false
                }
            }
        }
    }
}
