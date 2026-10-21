# スイングピボット設定のGUI化 — 安全な再設計実装計画 (2026-06-26)

本計画は、スイングピボット（立体視の回転軸）の位置調整を直感的かつ安全に行うため、3Dレンダリングパイプラインを破壊することなく、HTML/CSSのDOMオーバーレイによってガイド表示を行う機能の実装計画です。

## User Review Required

> [!IMPORTANT]
> **ステレオ表示中（左右2画面等）における課題と対応策**:
> プレビュー画面が Side-by-Side (`stType == 1`) などのステレオ表示の場合、画面全体の中央にマーカーを1個配置するだけでは、左右の目それぞれのピボット位置を指し示すことができません。
> そこで、**ピボットガイド表示中（👁トグルON）は、プレビュー表示モードを強制的に「1画面 (NoEffect / 2D / stType == 6)」に切り替える** 制御を導入します。これにより、安全かつ直感的に2D画面上で回転中心を調整可能にします。👁トグルをOFFにした時点で元のステレオ表示に復帰させます。

---

## Proposed Changes

### SwiftUI UI & Synchronization

#### [MODIFY] [ContentView.swift](file:///Users/okano/%E3%83%9E%E3%82%A4%E3%83%89%E3%83%A9%E3%82%A4%E3%83%96/DEV/SplatStereo/SHARP/ContentView.swift)
- **状態変数の追加**:
  - `@State private var showPivotGuide: Bool = false`
- **プレビュー用Binding of stereoMode の動的切り替え**:
  - `stereoMode` に渡すバインディングを動的に差し替え、`showPivotGuide` が `true` の間は強制的に `6` (NoEffect) を渡し、`false` に戻った際は `settings.stereoMode` に戻す。
- **トグルUIの配置**:
  - スイングピボットスライダーのラベル行（L4726-4739付近の `HStack` 内）に、👁 アイコン（`eye.fill` / `eye`）のトグルボタンを追加。
  - `showPivotGuide` のON/OFFを切り替える。
- **`WebViewPreview` 呼び出しの更新**:
  - `WebViewPreview` の初期化引数に `showPivotGuide: $showPivotGuide` を追加。

#### [MODIFY] [WebViewPreview.swift](file:///Users/okano/%E3%83%9E%E3%82%A4%E3%83%89%E3%83%A9%E3%82%A4%E3%83%96/DEV/SplatStereo/SHARP/WebViewPreview.swift)
- **プロパティの追加**:
  - `WebViewPreview` 構造体に `@Binding var showPivotGuide: Bool` を追加。
- **Coordinator の拡張**:
  - `Coordinator` クラスに `var lastSyncedShowPivotGuide: Bool? = nil` を追加。
- **パラメータ同期**:
  - `updateNSView` 内で、`showPivotGuide` の変更を検知して `changedParams["showPivotGuide"] = showPivotGuide` を追加し、WebViewへ送信する。

---

### WebView & Rendering

#### [MODIFY] [gaus3d.html](file:///Users/okano/%E3%83%9E%E3%82%A4%E3%83%89%E3%83%A9%E3%82%A4%E3%83%96/DEV/SplatStereo/SHARP/gaus3d.html)
- **ガイドマーカーの追加**:
  - `<div id="pivot-guide">` 要素を `#container` の直前に追加.
  - SVGで「白フチ付きの細い紫の十字線＋半透明円」を描画する。
  - `position: fixed; pointer-events: none; z-index: 9999; transform: translate(-50%, -50%); display: none;` スタイルを適用。
- **パラメータ受信部の拡張**:
  - `UpdateParamsFromNative(params)` 内で `params.showPivotGuide` を受け取り、`window.showPivotGuide` に保存。表示・非表示のDOM切り替えを行う。
- **スクリーン投影更新ロジックの追加**:
  - `updatePivotGuidePosition()` 関数を追加。
  - 現在の `window.currentSwingPivot`、`window.baseDistance`、`window.trueModelTarget`、および `camera` からピボットの3D位置を計算し、`camera.project()` で2Dスクリーン座標に投影。
  - マーカーDOMの `left`/`top` スタイルを更新する。
  - `animate()` ループ内の末尾で、`window.showPivotGuide` が有効な場合のみ `updatePivotGuidePosition()` を呼び出す。

---

## Verification Plan

### Automated Tests
- 本プロジェクトには WebView/UIの自動テスト環境が含まれないため、変更適用後に手動検証を行います。

### Manual Verification
1. **トグル表示切り替え**:
   - 👁 ボタンをタップしてガイドがONになると、プレビュー画面中央に十字マーカー（白フチ付き紫）が表示されること。
   - 👁 ボタンをOFFにするとマーカーが完全に非表示になること。
2. **2D強制切り替えと復帰**:
   - ステレオ表示モード（Side-by-Sideなど）の時に 👁 ボタンをONにすると、自動的に1画面（NoEffect）に切り替わること。
   - 👁 ボタンをOFFにすると、元のステレオモード表示に復帰すること。
3. **スライダー操作時のモデル連動**:
   - 👁 ボタンON of 状態で `swingPivot` スライダーを動かすと、3Dモデルが前後にスライドし、画面中央のマーカーに重なる部位が変わることを確認。
4. **カメラドラッグ/ズーム追従**:
   - 👁 ボタンONの状態でプレビュー画面をドラッグ回転・ズーム・パン（平行移動）させたとき、マーカーがモデルの回転中心（ターゲット位置）に正しく追従して表示されること。
5. **動画エクスポートへの不干渉**:
   - 👁 ボタンONの状態で動画エクスポートを行っても、生成された動画にマーカーが写り込まないこと。
