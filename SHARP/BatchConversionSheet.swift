import SwiftUI

/// 3DGS 一括生成シートのレガシースタブ
@available(*, deprecated, message: "3DGS batch generation has been removed.")
public struct BatchConversionSheet: View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject var runner: SHARPModelRunner

    public init(runner: SHARPModelRunner) {
        self.runner = runner
    }

    public var body: some View {
        VStack(spacing: 16) {
            Text("一括生成機能は削除されました。")
                .font(.headline)
            Button("閉じる") {
                dismiss()
            }
        }
        .padding(30)
    }
}
