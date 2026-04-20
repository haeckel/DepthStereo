import SwiftUI

struct BatchConversionSheet: View {
    @Environment(\.dismiss) var dismiss
    @StateObject private var batchProcessor = BatchProcessor()
    @ObservedObject var runner: SHARPModelRunner
    
    @State private var showConflictAlert = false
    @State private var showStopConfirm = false
    @State private var modelLoadingError: String? = nil
    
    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                HStack(spacing: 12) {
                    Image(systemName: "square.stack.3d.up.fill")
                        .foregroundStyle(LinearGradient(colors: [.blue, Color(red: 0.4, green: 0.8, blue: 1.0)], startPoint: .top, endPoint: .bottom))
                        .font(.title2)
                    
                    Text("batch_conversion_title")
                        .font(.system(.headline, design: .rounded))
                }
                
                Spacer()
                
                if batchProcessor.state != .processing {
                    Button(action: { dismiss() }) {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.secondary)
                            .padding(8)
                            .background(Circle().fill(Color.secondary.opacity(0.15)))
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.escape, modifiers: [])
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 24) // Increased top padding
            .padding(.bottom, 20)
            
            Divider()
            
            if batchProcessor.state == .processing || batchProcessor.state == .completed || batchProcessor.state == .cancelled {
                processingView
            } else {
                settingsView
            }
        }
        .frame(width: 580, height: 520) // Increased height from 500 to 520
        .background(Color(NSColor.windowBackgroundColor))
        .alert("batch_collision_title", isPresented: $showConflictAlert) {
            Button("batch_overwrite", role: .destructive) {
                batchProcessor.startProcessing(runner: runner, collisionOption: .overwrite)
            }
            Button("batch_skip") {
                batchProcessor.startProcessing(runner: runner, collisionOption: .skip)
            }
            Button("batch_cancel_btn", role: .cancel) { }
        } message: {
            Text("batch_collision_message")
        }
        .confirmationDialog("batch_stop_confirm_title", isPresented: $showStopConfirm) {
            Button("batch_stop_confirm_ok", role: .destructive) {
                batchProcessor.stop()
            }
            Button("batch_stop_confirm_cancel", role: .cancel) { }
        } message: {
            Text("batch_stop_confirm_message")
        }
    }
    
    // MARK: - Subviews
    
    private var settingsView: some View {
        VStack(alignment: .leading, spacing: 24) { // Slightly reduced spacing
            // Description Card
            HStack(spacing: 16) {
                Image(systemName: "info.circle.fill")
                    .foregroundColor(Color(red: 0.6, green: 0.85, blue: 1.0))
                    .font(.title3)
                
                Text("batch_description")
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundColor(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .background(Color.blue.opacity(0.05))
            .cornerRadius(12)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.blue.opacity(0.1), lineWidth: 1)
            )
            
            VStack(alignment: .leading, spacing: 18) { // Refined spacing
                // Input Section
                VStack(alignment: .leading, spacing: 10) {
                    Label("input_files_label", systemImage: "folder.badge.plus")
                        .font(.system(.subheadline, design: .rounded).bold())
                        .foregroundColor(.primary)
                    
                    HStack(spacing: 12) {
                        HStack {
                            if batchProcessor.inputURLs.isEmpty {
                                Text("not_selected")
                                    .foregroundColor(.secondary.opacity(0.6))
                            } else {
                                Text("files_count \(batchProcessor.totalFiles)")
                                    .fontWeight(.semibold)
                                    .foregroundColor(.blue)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 40)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.1)))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.1), lineWidth: 1))
                        
                        Button(action: { selectInputs() }) {
                            Text("select_inputs_btn")
                                .font(.system(.body, design: .rounded).bold())
                                .padding(.horizontal, 16)
                                .frame(height: 40)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                
                // Output Section
                VStack(alignment: .leading, spacing: 10) {
                    Label("output_folder_label", systemImage: "folder.fill.badge.plus")
                        .font(.system(.subheadline, design: .rounded).bold())
                        .foregroundColor(.primary)
                    
                    HStack(spacing: 12) {
                        HStack {
                            if let out = batchProcessor.outputDirectory {
                                Text(out.path)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                    .fontWeight(.semibold)
                                    .foregroundColor(.blue)
                            } else {
                                Text("not_selected")
                                    .foregroundColor(.secondary.opacity(0.6))
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 40)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.1)))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.1), lineWidth: 1))
                        
                        Button(action: { selectOutput() }) {
                            Text("select_output_btn")
                                .font(.system(.body, design: .rounded).bold())
                                .padding(.horizontal, 16)
                                .frame(height: 40)
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
            
            Spacer(minLength: 20)
            
            // Interaction Zone
            VStack(spacing: 16) {
                if !runner.isModelLoaded {
                    let modelExists = !AppSettings.shared.modelPath.isEmpty && FileManager.default.fileExists(atPath: AppSettings.shared.modelPath)
                    
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(.orange)
                            
                            Text(modelExists ? "Model point is valid, click to load" : "model_not_installed")
                                .font(.system(.caption, design: .rounded).bold())
                            
                            Spacer()
                            
                            if modelExists {
                                Button(action: { loadModel() }) {
                                    Text("Load Model")
                                        .font(.system(.caption, design: .rounded).bold())
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 4)
                                }
                                .buttonStyle(.bordered)
                                .tint(.blue)
                            } else {
                                Button(action: {
                                    NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
                                }) {
                                    Label("goto_settings", systemImage: "gearshape.fill")
                                        .font(.system(.caption, design: .rounded).bold())
                                }
                                .buttonStyle(.bordered)
                                .tint(.blue)
                            }
                        }
                        
                        if !modelExists {
                            Text("model_description")
                                .font(.system(.caption2, design: .rounded))
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.orange.opacity(0.1)))
                }
                
                Button(action: {
                    if !runner.isModelLoaded {
                        loadModel()
                        return
                    }
                    
                    if batchProcessor.checkConflicts() {
                        showConflictAlert = true
                    } else {
                        batchProcessor.startProcessing(runner: runner, collisionOption: .overwrite)
                    }
                }) {
                    ZStack {
                        if batchProcessor.totalFiles > 0 && batchProcessor.outputDirectory != nil {
                            LinearGradient(
                                colors: [Color.blue, Color(red: 0.3, green: 0.6, blue: 1.0)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        } else {
                            Color.secondary.opacity(0.2)
                        }
                        
                        Text("batch_start_btn")
                            .font(.system(.headline, design: .rounded).bold())
                            .foregroundColor(
                                (batchProcessor.totalFiles == 0 || batchProcessor.outputDirectory == nil) 
                                ? .secondary 
                                : .white
                            )
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .cornerRadius(12)
                    .shadow(color: (batchProcessor.totalFiles == 0 || batchProcessor.outputDirectory == nil) ? .clear : Color.blue.opacity(0.3), radius: 8, x: 0, y: 4)
                }
                .buttonStyle(.plain)
                .disabled(batchProcessor.totalFiles == 0 || batchProcessor.outputDirectory == nil)
            }
        }
        .padding(.horizontal, 32)
        .padding(.bottom, 32)
        .onAppear {
            if !runner.isModelLoaded && !AppSettings.shared.modelPath.isEmpty {
                loadModel()
            }
        }
    }
    
    private func loadModel() {
        let path = AppSettings.shared.modelPath
        guard !path.isEmpty else { return }
        Task {
            do {
                try await runner.loadModel(at: URL(fileURLWithPath: path))
            } catch {
                await MainActor.run {
                    self.modelLoadingError = error.localizedDescription
                }
            }
        }
    }
    
    private var processingView: some View {
        VStack(spacing: 30) {
            Spacer()
            
            VStack(spacing: 12) {
                Text(batchProcessor.statusMessage)
                    .font(.headline)
                
                ProgressView(value: batchProcessor.progress)
                    .progressViewStyle(.linear)
                    .frame(width: 300)
                
                Text(String(format: "%.1f%%", batchProcessor.progress * 100))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            if batchProcessor.state == .processing {
                Button(action: {
                    showStopConfirm = true
                }) {
                    Label("batch_stop_btn", systemImage: "stop.fill")
                        .padding(.horizontal, 20)
                }
                .buttonStyle(.bordered)
                .tint(.red)
            } else {
                Button("OK") {
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .frame(width: 100)
            }
            
            Spacer()
        }
        .padding()
    }
    
    // MARK: - Helper Methods
    
    private func selectInputs() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.image]
        
        if panel.runModal() == .OK {
            batchProcessor.inputURLs = panel.urls
            Task {
                await batchProcessor.scanFiles()
            }
        }
    }
    
    private func selectOutput() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        
        if panel.runModal() == .OK {
            batchProcessor.outputDirectory = panel.url
        }
    }
}
