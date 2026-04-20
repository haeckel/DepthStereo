import SwiftUI

struct VideoExportSheet: View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject var exporter: VideoExporter
    
    // Binding to WebView signals
    @Binding var exportFrameSignal: Int
    @Binding var exportProgress: Double
    @Binding var exportPreset: String
    
    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("video_exporting_title")
                    .font(.headline)
                Spacer()
            }
            .padding()
            .background(Color.secondary.opacity(0.1))
            
            Divider()
            
            VStack(spacing: 20) {
                ProgressView("video_rendering_msg", value: exporter.progress, total: 1.0)
                    .progressViewStyle(.linear)
                
                HStack {
                    Text("\(Int(exporter.progress * 100))%")
                        .font(.caption)
                    Spacer()
                    Text("video_frame_captured")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .padding(40)
            
            Divider()
            
            Button("video_cancel_export") {
                // In a real app we'd stop the exporter, but for now we just close
                dismiss()
            }
            .padding()
        }
        .frame(width: 350, height: 250)
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("FrameCaptured"))) { notification in
            if let image = notification.object as? NSImage {
                handleFrameCaptured(image: image)
            }
        }
    }
    
    // This is called when a frame is captured by WebViewPreview
    func handleFrameCaptured(image: NSImage) {
        if exporter.isExporting {
            exporter.appendFrame(image: image)
            if exporter.isExporting { // If not finished
                triggerNextFrame()
            }
        }
    }
    
    private func triggerNextFrame() {
        // exportPreset is already set in Sidebar
        exportProgress = exporter.progress
        exportFrameSignal += 1
    }
}

struct SectionView<Content: View>: View {
    let title: String
    let content: Content
    
    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
            content
        }
    }
}
