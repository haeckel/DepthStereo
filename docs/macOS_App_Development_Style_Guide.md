# macOS アプリ開発スタイル・プロジェクト標準化レポート
**〜 DepthStereo / SplatStereo プロジェクトにみる設計思想・UI/UX・ドキュメント・Web・リリース体系の考察 〜**

---

## 1. エグゼクティブ・サマリー：このプロジェクトの本質的スタイル

本プロジェクト（[DepthStereo](../README.md) および前身の [SplatStereo / SHARP](DepthStereo_構想および技術設計レポート.md)）は、単なる機能実装にとどまらず、**「Apple Silicon ネイティブの極限のパフォーマンス」「科学・人間工学に裏打ちされたプロフェッショナル UI/UX」「オンデバイス AI のクリーンな運用（BYOM & ゼロ常駐メモリ）」「アプリ・ドキュメント・Web サイトの完全三位一体リリース」** という極めて完成度の高い開発スタイルを確立しています。

今後、新規の macOS アプリケーションを開発するにあたり継承すべき「7つのコア・フィロソフィー」は以下の通りです。

```mermaid
flowchart TD
    Core["macOS App Development DNA<br>(DepthStereo Standard)"]
    
    Core --> P1["1. Dark-First & セマンティックカラー UI<br>(SwiftUI + AppKit ハイブリッド)"]
    Core --> P2["2. Zero-Friction 体験<br>(ダイレクトドロップ & スマート初期表示)"]
    Core --> P3["3. BYOM & 100% メモリ自動返却<br>(Hugging Face オンデマンド取得)"]
    Core --> P4["4. 科学・物理テレメトリーの可視化<br>(感覚値ではなく数理・人間工学指標)"]
    Core --> P5["5. OS ネイティブ統合の徹底<br>(独自拡張子 + Finder サムネイル + Quick Look)"]
    Core --> P6["6. ドキュメント駆動 & 知財・ライセンス透明性<br>(技術調査 → 設計書 → 日英ヘルプ同期)"]
    Core --> P7["7. Web・OTA・DMG のワンストップ同期<br>(update.json による自己完結エコシステム)"]
```

---

## 2. UI / UX デザインシステムと実装標準

### 2.1 ウィンドウ・アピアランス設計（Dark-First Studio UI）
クリエイティブツールとして映像や写真の視認性を最大化するため、システム設定に左右されない **強制ダークモード（Dark Aqua）** と **タイトルバー非表示（`.hiddenTitleBar`）** を基本としています。

- **ダークモードの強制固定**: [`AppDelegate.applicationDidFinishLaunching`](../SHARP/SHARPApp.swift) にて `NSApp.appearance = NSAppearance(named: .darkAqua)` を指定し、SwiftUI 側でも `.preferredColorScheme(.dark)` を全ウィンドウに適用。ファイルダイアログやシステムシートまで含めて一貫した暗室（デジタル・ラボ）体験を提供します。
- **タブバーの無効化とウィンドウ状態の非復元**: `NSWindow.allowsAutomaticWindowTabbing = false` および `NSQuitAlwaysKeepsWindows = false` により、意図しないマルチタブ化やクラッシュ後の不整合なウィンドウ復元を排除（[`SHARPApp.swift`](../SHARP/SHARPApp.swift)）。
- **4ウィンドウ構成の標準化**:
  1. **メインウィンドウ (`id: "main"`)**: 最小サイズ `1024×680`、標準 `1200×800`（[`SHARPApp.swift`](../SHARP/SHARPApp.swift)）。
  2. **ヘルプウィンドウ (`id: "help"`)**: [`HelpView`](../SHARP/HelpView.swift) でバンドル内の HTML（`help_ja.html` / `help_en.html`）を `WKWebView` にてオフライン表示。
  3. **アバウトウィンドウ (`id: "about"`)**: [`AboutView`](../SHARP/SHARPApp.swift) による専用デザインのプレミアム・モーダル風ウィンドウ（グラデーション背景、発光ボーダー、アイコンシャドウ、モノスペースのバージョン表記）。
  4. **設定ウィンドウ (`Settings`)**: [`AppSettingsView`](../SHARP/SHARPApp.swift) による「一般」＋「AI モデル管理」の2タブ構成（`⌘,`）。

### 2.2 機能別セマンティック・カラーコーディング
複雑なパラメータ群を直感的に識別できるよう、[`Color` 拡張](../SHARP/ContentView.swift) によって**「機能カテゴリ ＝ 固有のテーマカラー」**という視覚的ルールを徹底しています。

| カラー定数 | 色相・トーン | 割り当て機能・セクション | ショートカット |
| :--- | :--- | :--- | :--- |
| `palestineGreen` / `brightTeal` | エメラルドグリーン (`#007A3D` / `#10B981`) | ブランド基調色、AI 稼働ステータス、安全帯インジケーター、書き出し (`⌘4`) | `⌘4` |
| `darkBlue` / `brightBlue` | サファイア〜アイスブルー | グローバル表示設定・ビューアー制御・アスペクト比 | `⌘1` |
| `keyframePurple` / `brightPurple` | アメジストパープル | カメラ構図・立体感（デプスカーブ・輪郭保護・ピボット） | `⌘2` |
| `motionPink` / `brightPink` | モーションピンク | モーション・軌道スイング・手ブレエフェクト | `⌘3` |
| `palestineRed` / `brightGold` | クリムゾンレッド (`#CE1126`) | 警告・エラー・視差超過アラート・画像キャプチャ強調 | — |

> [!TIP]
> **今後の継承ポイント**: ツールバーのセクション移動ボタン（[`ContentView.swift`](../SHARP/ContentView.swift)）と、右インスペクター内の各セクションヘッダー・スライダーの `.tint()`・カスタムグリッドボタンの選択グラデーション（[`InspectorGridButton`](../SHARP/ContentView.swift)）の色を完全一致させることで、ユーザーは文字を読まずとも「今どの階層のパラメータを触っているか」を空間的に把握できます。

### 2.3 マイクロインタラクションと独自 UI コンポーネント群
標準の SwiftUI コントロールをそのまま並べるのではなく、プロツールとしての操作密度と心地よさを両立する再利用可能なカスタムコンポーネント群を構築しています。

1. **スライダー ＋ 個別リセットボタン ＋ 直接数値入力の「3点セット」**:
   - すべての主要パラメータにおいて、`スライダー` の右上に [`ResetButton`](../SHARP/ContentView.swift)（デフォルト値から変更されている時のみ青く点灯し、ワンクリックで初期値へ復帰）と、`NumericInput`（Enter で確定＆フォーカス自動解除、Esc でキャンセル）をセットで配置（例：[`DepthToneCurveSectionView`](../SHARP/DepthInspectorView.swift)）。
2. **カスタム Shape による直感的アイコン描画**:
   - SF Symbols だけでは表現できない専門概念（赤青アナグリフメガネ [`AnaglyphGlassesView`](../SHARP/ContentView.swift)、斜め45°偏光スリット入りメガネ [`PolarizedGlassesView`](../SHARP/ContentView.swift)、アスペクト比の実寸矩形 [`InspectorGridButton`](../SHARP/ContentView.swift)）を SwiftUI の `Path` と `GeometryReader` でベクター描画。
3. **HUD ゲージ型コントローラー**:
   - 単なる数値スライダーではなく、カメラ・被写体ゾーン・背景の位置関係を視覚化した [`SwingPivotDepthGaugeView`](../SHARP/ContentView.swift) のような断面 HUD と「手前・中央・奥」のクイックプリセットボタンを組み合わせる設計。
4. **すりガラス製カスタムツールチップ (`CustomTooltipModifier`)**:
   - 標準 `.help()` の遅延や位置被りを解消するため、[`NSVisualEffectView(.hudWindow)`](../SHARP/ContentView.swift) を用いた 0.2秒高速表示・ショートカットキー併記の専用ツールチップを実装。
5. **アクセシビリティ配慮（UI 大文字モード）**:
   - [`AppSettings.useLargeTextMode`](../SHARP/AppSettings.swift) とカスタム ViewModifier（[`AppSemanticFontModifier`](../SHARP/AppSettings.swift) / [`Font.appSystem`](../SHARP/AppSettings.swift)）により、ワンクリックでアプリ全体のフォントサイズを `1.2倍` にスケーリングする老眼・高解像度モニター配慮設計。
6. **プレミアム・ランディングビュー（初期起動画面）**:
   - ファイル未読み込み時は無機質な空白にせず、発光するアプリアイコンと4ステップのインタラクティブ・ガイドボタン（[`GuideItemButton`](../SHARP/ContentView.swift)）を配置し、クリックすると磨りガラスのポップオーバーから直接ファイル選択アクションを起動できるオンボーディング UX。

### 2.4 キーボードショートカットとメニュー設計
- **修飾キーなし単キーショートカット**: プレビュー操作の即時性を高めるため、テキスト入力フォーカス時を除き `Space`（再生/停止）、`F`（フルスクリーン）、`T`（タイムライン開閉）、`S`（ステレオモード順次切替）、`X`（左右眼スワップ）を単キーで割り当て（[`SHARPApp.swift`](../SHARP/SHARPApp.swift)）。
- **メニューと状態モデルの完全リアクティブ同期**: [`MenuModel`](../SHARP/SHARPApp.swift) が `AppSettings.shared` の `@Published` プロパティを Combine で購読し、動画書き出し中やモデル推論中は競合する全メニュー項目を `.disabled(...)` で厳密にロック。

---

## 3. アーキテクチャ・AIモデル管理・メモリ設計

### 3.1 状態管理と非同期通知モデル
- **Single Source of Truth (`AppSettings` & `ViewParams`)**:
  - アプリ全体の永続化設定はシングルトン [`AppSettings.shared`](../SHARP/AppSettings.swift)（`@AppStorage` + `@Published`）に集約。
  - キーフレームとグローバル設定間で共有されるパラメータ群は値型構造体 [`ViewParams`](../SHARP/ContentView.swift) として定義し、状態の取りこぼしや不整合を防止。
- **設定の世代マイグレーション**:
  - デフォルト値をアップデートで変更する際、既存の `UserDefaults` を壊さず一度だけ新デフォルトへ移行するバージョン付きフラグ（例：`didMigrateLightingBalancedDefaults_v8`、[`SHARPApp.swift`](../SHARP/SHARPApp.swift)）を採用。

### 3.2 BYOM（Bring Your Own Model）と Hugging Face オンデマンド管理
巨大化する AI モデルをアプリ本体に同梱せず、**「軽量なアプリバイナリ配布 ＋ ライセンスクリーンなオンデマンド取得 ＋ 推論後100%メモリ解放」** を標準パターンとしています。

```mermaid
sequenceDiagram
    participant User as ユーザー
    participant UI as DepthInspectorView / Settings
    participant DL as ModelDownloader (Hugging Face API)
    participant FS as ~/Library/Application Support/<App>/Models/
    participant Runner as CoreML / Python Runner
    participant Metal as Metal Renderer (GPU)

    User->>UI: 画像をドロップ / エンジン選択
    alt モデル未導入
        UI->>DL: downloadModel(for: engine)
        DL->>DL: Hugging Face Tree API で .mlpackage / .zip 探索 (候補リポジトリ自動フォールバック)
        DL->>FS: ダウンロード & 自動展開・コンパイル
    end
    UI->>Runner: 推論リクエスト (CGImage)
    Runner->>FS: モデルロード
    Runner->>Metal: Float32 Depth / Mesh 生成
    alt メモリ優先モード (デフォルト ON)
        Runner->>Runner: 推論完了直後にモデルを即時アンロード (OSへメモリ100%返却)
    end
```

- **Hugging Face API ツリー自動解析ダウンローダー**:
  - [`DepthAnythingModelDownloader`](../SHARP/ModelDownloader.swift) は `https://huggingface.co/api/models/{repoId}/tree/main?recursive=true` を叩き、リポジトリ内の `.mlpackage` ディレクトリ構造または `.zip` アーカイブを自動判別してバッチ取得。プライマリリポジトリが応答しない場合は `candidateHuggingFaceRepos` へ自動フォールバックする高い堅牢性を持ちます。
- **保存先の一元化と Finder 連携**:
  - 全モデルを `~/Library/Application Support/DepthStereo/Models/` に統一配置し、設定画面に「モデル保存フォルダを Finder で表示」ボタン（[`SHARPApp.swift`](../SHARP/SHARPApp.swift)）を常設してブラックボックス化を回避。
- **ゼロ常駐メモリ哲学 (`releaseAIModelsAfterGeneration`)**:
  - 推論完了直後に Core ML モデルやサブプロセスを即座に破棄し、数GBの VRAM/RAM を OS へ 100% 返却する「メモリ優先モード」をデフォルト有効化（[`AppSettings.swift`](../SHARP/AppSettings.swift)）。連続作業向けに「速度優先（常駐）」へのトグル切替と「今すぐ手動解放」ボタンも併設。

### 3.3 OS ネイティブ統合（独自プロジェクト形式 & Quick Look Extension）
- **JSON ベースの非破壊プロジェクトフォーマット (`.dstereo` / `.ssplat`)**:
  - [`Info.plist`](../SHARP/Info.plist) にて `UTExportedTypeDeclarations`（`com.okano.depthstereo.project`）を定義。すべての Codable プロパティを `decodeIfPresent` + デフォルト値フォールバックで実装し、**過去バージョンのプロジェクトファイルとの100%後方互換性**を保証（[`Bookmark.init(from:)`](../SHARP/ContentView.swift)）。
- **専用 Thumbnail Extension (`DepthStereoThumbnail`)**:
  - [`ThumbnailProvider.swift`](../DepthStereoThumbnail/ThumbnailProvider.swift) にて `QLThumbnailProvider` を実装。保存された先頭キーフレームのサムネイル画像を `CGImageSource` で高速デコードし、右下に CoreGraphics / CoreText で **ブランドカラーの丸バッジ（エメラルドグリーンの「DS」バッジ）** を動的オーバーレイ描画して Finder アイコンおよび Quick Look に表示。
- **エクスポート時のスマート・ファイル名サフィックス自動付与**:
  - 書き出し設定に応じて `_sbs`, `_hsbs`, `_lrrl`, `_spatial`, `_portrait`, `_x` 等の識別サフィックスを出力ファイル名へ自動付加し、クリエイターのファイル管理ミスを防止。

---

## 4. ドキュメント体系と知識管理ワークフロー

本プロジェクトの大きな特徴は、**「実装前に徹底的な学術・数理・技術調査を行い、それを設計書・仕様書・マニュアル・Web・アプリ内ヘルプへと一気通貫で昇華させる」** ドキュメント駆動開発にあります。

### 4.1 `docs/` ディレクトリの4層構造
[`docs/`](./) 内のドキュメントは、明確に以下の4つの役割に分かれています。

| レイヤー | ドキュメント種別 | 実例ファイル | 目的・スタイル |
| :--- | :--- | :--- | :--- |
| **Layer 1: 基礎研究・数理調査** | 学術論文・数理モデル・競合技術の体系的調査レポート | ・`単眼深度推定と3D空間復元技術の調査.pdf`<br>・`DIBR数理モデルとMetal実装調査.pdf`<br>・`立体視における撮影幾何学、視差設計、および生体適合性の体系的分析.pdf`<br>・[Appleの機械学習モデル「ml-sharp」と「ml-depth-pro」に関する技術分析.md](Appleの機械学習モデル「ml-sharp」と「ml-depth-pro」に関する技術分析：Depth%20Map生成と3D空間処理のメカニズム.md) | 感覚的な実装を避け、ベルコヴィッツ方程式やパーシバル快適帯、2層LDI、再投影一貫性などの数理的根拠を固める。 |
| **Layer 2: 構想・実装計画** | アーキテクチャ刷新・機能単位の実装計画書 | ・[DepthStereo_構想および技術設計レポート.md](DepthStereo_構想および技術設計レポート.md)<br>・[2026-06-26_swing_pivot_gui_implementation_plan.md](2026-06-26_swing_pivot_gui_implementation_plan.md)<br>・[gl_vs_metal_comparison_report.md](gl_vs_metal_comparison_report.md) | 既存資産の流用率計算、Mermaid によるモジュール構成図、Phase 1〜3 の段階的ロードマップを定義。 |
| **Layer 3: 製品仕様・マニュアル** | ソフトウェア仕様書・ユーザーマニュアル | ・[specification.md](specification.md)<br>・[manual_ja.md](manual_ja.md)<br>・[レンチキュラー写真用画像の作成ガイド.md](レンチキュラー写真用画像の作成ガイド.md) | 機能仕様、JSON スキーマ定義、UI セクション構成、バージョン別改善履歴を網羅的に記述。 |
| **Layer 4: 対外発信・エッセイ** | note 記事ドラフト・チュートリアル | ・[note_draft_stereo_tutorial.md](note_draft_stereo_tutorial.md) | 技術の裏側にある思想やストーリーを一般クリエイター向けに翻訳し、Web サイト（`#story`）と連携。 |

> [!IMPORTANT]
> **Git 管理における公開・非公開の境界制御 ([`.gitignore`](../.gitignore))**:
> `docs/*.docx` や `docs/note_draft.md`、`docs/*レポート.md` などの執筆中ドラフトや内部検討ドキュメントは `.gitignore` で除外設定しつつ、完成した仕様書やガイド、PDF、公式 README・ライセンス通知のみをリポジトリにクリーンにコミットする運用がなされています。

### 4.2 5大ドキュメントの日英完全同期ルール
機能追加やバージョンアップの際には、以下の5箇所のドキュメントが**単一のリリースコミット内で同時に更新**されます（コミット `8f15eef` 参照）。

1. **[`README.md`](../README.md)**: GitHub 向けの英語プロフェッショナル概要（Shields.io バッジ、コア機能、Tech Stack 表、インストール手順、ドキュメントリンク）。
2. **[`Readme.text`](../Readme.text)**: 日英併記の時系列リリースノート（最新バージョンの変更点を先頭に追記）。
3. **[`THIRD_PARTY_NOTICES.md`](../THIRD_PARTY_NOTICES.md) & [`website/credits.html`](../website/credits.html)**: 使用している全 OSS・AI モデルのライセンス全文（MIT, Apache 2.0, Apple ML Research License 等）と Core ML 変換者へのクレジット表記。
4. **アプリ同梱オフラインヘルプ ([`SHARP/help_ja.html`](../SHARP/help_ja.html) / [`SHARP/help_en.html`](../SHARP/help_en.html))**: アプリの「ヘルプ」メニューからインターネット接続なしで閲覧できる HTML マニュアル。
5. **Web オンラインマニュアル ([`website/docs.html`](../website/docs.html) / [`website/docs_en.html`](../website/docs_en.html))**: アプリ同梱ヘルプと同じ CSS デザインシステムを共有しつつ、左サイドバー目次（Sticky TOC）とホーム帰還リンクを備えた Web 版ドキュメント。

---

## 5. Web サイト設計とデザインシステム (`website/`)

[`website/`](../website) ディレクトリは、React や Next.js などの複雑なビルドツールに依存しない **Pure HTML5 + CSS Variables + Vanilla JS** で構築されており、メンテナンス性と表示速度が極限まで高められています。

### 5.1 ビジュアル・アイデンティティ（Obsidian & Spatial Emerald）
[`website/styles.css`](../website/styles.css) で定義されているデザイントークンは、アプリのダーク UI と完全に統一されています。

- **配色パレット**:
  - `--bg-dark: #08090C`（深遠なオブシディアンブラック＋微細な SVG フラクタルノイズオーバーレイ）
  - `--bg-glass: rgba(8, 9, 12, 0.88)` + `backdrop-filter: blur(25px)`（すりガラスナビゲーション＆パネル）
  - `--accent-emerald: #10B981` / `--accent-cyan: #06B6D4`（空間・視差を象徴するグラデーション `--gradient-spatial`）
- **タイポグラフィ**:
  - 見出し：`'Outfit', sans-serif`（Weight 700〜900、レタースペーシング `-0.02em`）
  - 本文：`'Inter', 'Noto Sans JP', sans-serif`
  - 和のアクセント：画面右端に固定配置された縦書きキャッチコピー（`.tategaki`：`writing-mode: vertical-rl`、`'Noto Serif JP'`、「空間を、再定義する。」）が独自の美学を演出（[`index.html`](../website/index.html)、[`styles.css`](../website/styles.css)）。
- **アニメーション演出**:
  - アプリアイコンの浮遊アニメーション（`@keyframes heroIconFloat`）とホバー時のシアン発光。
  - スクロール連動のフェードイン（`.reveal` クラスと `revealOnScroll` 関数）。

### 5.2 ランディングページの標準セクション構成 ([`website/index.html`](../website/index.html))
今後の macOS アプリ公式サイトでもそのままテンプレート化できる黄金構成です。

1. **macOS 専用固定トップバナー (`.mac-exclusive-banner`)**: 「 DepthStereo は macOS 専用アプリケーションです。」を最上部に常時表示。
2. **グラスモーフィズム・ナビゲーション (`nav`)**: ロゴ、アンカーリンク（機能・テクノロジー・ダウンロード）、オンラインマニュアルリンク、日英切替トグル（`#lang-toggle`）、無料ダウンロード CTA。
3. **ヒーローセクション (`.hero`)**: 大判アプリアイコン（クリックで `#download` へスクロール）＋ 左ボーダー付きすりガラスパネル（バージョンバッジ、キャッチコピー、メイン CTA）。
4. **プロジェクト概要 & 開発ストーリー (`.about-project` / `.dev-story`)**: アプリの核となる価値提案と、開発背景を綴った note エッセイへの誘導カード。
5. **4大機能ギャラリー (`.feature-gallery`)**: 「AI 生成」「立体視」「カメラワーク」「プロジェクト管理」の4項目を、バッジ＋解説＋スクリーンショット（`feat_*.png`）のカードで視覚的に紹介。
6. **テクノロジーグリッド (`.tech`)**: `CoreML Inference`, `Metal Native`, `AVFoundation`, `SwiftUI Native` の4つの技術ピラーと研究論文へのリンク、および「メモリ100%自動解放」の安心設計アピール。
7. **ダウンロード CTA (`.download`)**: `DepthStereo.dmg` への直接リンクとシステム要件（`macOS 14.0+ / Apple Silicon Required`）。
8. **更新履歴 (`.updates`)**: バージョンタグ・リリース日・変更点リスト。
9. **免責事項・BYOM ライセンス明記 (`.disclaimer`)**: 非商用・実験プロジェクトであること、および AI モデルが BYOM 方式であることの透明な開示。
10. **フッター (`footer`)**: ロゴ、SNS リンク（Instagram）、プライバシーポリシー（[`privacy.html`](../website/privacy.html)：オンデバイス処理・テレメトリ収集なしの明記）、謝辞（[`credits.html`](../website/credits.html)）。

### 5.3 クライアントサイド i18n と動的「本日更新！」バッジ ([`website/script.js`](../website/script.js))
- **`data-i18n` 属性による瞬時日英切替**: HTML 要素に `data-i18n="key"` を付与し、`script.js` 内の `translations` オブジェクト（`ja` / `en`）で `<meta>` タグから本文、マニュアルリンク先（`docs.html` ⇄ `docs_en.html`）まで一括置換。選択言語は `localStorage.getItem('preferred-lang')` に保存。
- **リリース日判定による自動バッジ付与**: `hero-version` 内の日付（`YYYY.MM.DD`）を正規表現でパースし、閲覧者のローカル日付と一致する場合は自動的に **`本日更新！` / `Updated Today!`** バッジを動的に挿入（[`script.js`](../website/script.js)）。
- **キャッシュバスティングの徹底**: バージョンアップ時は `styles.css?v=0.2.1`、`script.js?v=0.2.1`、`share.jpg?v=0.2.1` のようにクエリパラメータを全更新してブラウザ・SNS キャッシュを確実に無効化。

---

## 6. ビルド・パッケージング・OTA アップデート機構

Sparkle 等の外部フレームワークに依存せず、**純正 API と静的 JSON だけで完結する軽量・堅牢な配布＆自動更新エコシステム**を構築しています。

```mermaid
flowchart LR
    subgraph Dev["ローカル開発環境"]
        Xcode["xcodebuild (Release / arm64)"] --> App["DepthStereo.app"]
        App --> DMGScript["build_dmg.sh (create-dmg)"]
        DMGScript --> DMG["website/DepthStereo.dmg"]
        UpdateJSON["website/update.json"]
    end

    subgraph Server["Web サーバー (depthstereo.p-media.jp)"]
        HostedJSON["/update.json"]
        HostedDMG["/DepthStereo.dmg"]
    end

    subgraph Client["ユーザー環境 (DepthStereo.app)"]
        UM["UpdateManager.swift"]
        DLDir["~/Downloads/DepthStereo.dmg"]
        Workspace["NSWorkspace.shared.open()"]
    end

    DMG -->|デプロイ| HostedDMG
    UpdateJSON -->|デプロイ| HostedJSON
    UM -->|1. バージョン確認| HostedJSON
    UM -->|2. アプリ内直接DL| HostedDMG
    UM -->|3. 保存| DLDir
    DLDir -->|4. 自動マウント & アプリ終了| Workspace
```

### 6.1 ワンコマンド DMG ビルドスクリプト ([`build_dmg.sh`](../build_dmg.sh))
1. 古いビルド成果物（`build_derived` および `*.dmg`）をクリーンアップ。
2. `xcodebuild -project DepthStereo.xcodeproj -scheme DepthStereo -configuration Release -arch arm64` で Apple Silicon ネイティブバイナリをビルド。
3. `create-dmg` を用いてウィンドウサイズ（`600×400`）、アプリアイコン座標（`150, 150`）、Applications ドロップリンク座標（`450, 150`）を整えた美しいインストーラ DMG を生成。
4. 生成された DMG をそのまま `website/DepthStereo.dmg` へ自動コピーし、Web デプロイ準備を完了。

### 6.2 アプリ内自己完結型 OTA アップデーター ([`UpdateManager.swift`](../SHARP/UpdateManager.swift))
1. **メタデータ取得**: `https://depthstereo.p-media.jp/update.json`（[`website/update.json`](../website/update.json)）をキャッシュ無視（`.reloadIgnoringLocalAndRemoteCacheData`）で取得し、セマンティックバージョニング比較を実行。
2. **「このバージョンをスキップ」機能**: `UserDefaults`（`DepthStereo_SkippedVersion`）で特定バージョンの通知スキップをサポート。
3. **ブラウザ不要のアプリ内インストーラ起動**:
   - [`UpdateNotificationSheet`](../SHARP/UpdateManager.swift) 上で日英リリースノートを表示し、「今すぐアップデート」を押すと `URLSessionDownloadDelegate` で進捗バー（MB 表示付き）を描画しながら `~/Downloads/DepthStereo.dmg` へ直接ダウンロード。
   - ダウンロード完了と同時に `NSWorkspace.shared.open(destinationURL)` で DMG を自動マウントして Finder で開き、1.2秒後に `NSApplication.shared.terminate(nil)` で自身を安全に終了してドラッグ＆ドロップ上書きを促すシームレスな UX。

---

## 7. 次期 macOS アプリ開発に向けた継承チェックリスト（テンプレート指針）

今後、新しい macOS アプリプロジェクトを立ち上げる際は、以下の構成とワークフローをそのままボイラープレートとして採用することで、DepthStereo と同等の品質・ブランド統一感を最速で実現できます。

### 📁 推奨ディレクトリ構造テンプレート
```text
<ProjectName>/
├── <ProjectName>.xcodeproj/
├── <ProjectName>/                      # メインアプリターゲット
│   ├── <ProjectName>App.swift          # AppDelegate (DarkAqua固定), MenuModel, SettingsView, AboutView
│   ├── ContentView.swift               # メインビュー, ランディング画面, ツールバー, インスペクター, カスタムUI部品
│   ├── AppSettings.swift               # @AppStorage / @Published 一元管理 + フォントスケーリング拡張
│   ├── UpdateManager.swift             # update.json 連携 OTA アップデーター + 通知シート
│   ├── ModelDownloader.swift           # Hugging Face API オンデマンド Core ML ダウンローダー
│   ├── HelpView.swift                  # WKWebView オフラインヘルプビューアー
│   ├── help_ja.html / help_en.html     # アプリ同梱オフラインマニュアル (日英)
│   ├── ja.lproj / en.lproj             # Localizable.strings (日英ローカライズ)
│   └── Info.plist                      # 独自プロジェクト拡張子 (UTExportedTypeDeclarations)
├── <ProjectName>Thumbnail/             # Finder サムネイル & Quick Look 拡張ターゲット
│   └── ThumbnailProvider.swift         # QLThumbnailProvider + ブランド丸バッジ CoreGraphics 描画
├── scripts/
│   └── model_conversion/               # PyTorch -> Core ML (.mlpackage) 変換スクリプト群
├── docs/                               # 4層ドキュメント (基礎調査PDF / 設計書 / 仕様書 / マニュアル)
├── website/                            # 公式サイト & OTA 配信ディレクトリ
│   ├── index.html                      # ランディングページ (data-i18n 対応)
│   ├── styles.css                      # Obsidian & アクセントカラー CSS Variables
│   ├── script.js                       # 日英翻訳辞書 + 本日更新バッジ自動判定
│   ├── docs.html / docs_en.html        # オンラインマニュアル (Sticky サイドバー付き)
│   ├── credits.html / privacy.html     # OSS/AI謝辞 & オンデバイス・プライバシーポリシー
│   ├── update.json                     # OTA アップデート用メタデータ
│   └── assets/                         # アイコン, OGP (share.jpg), 機能紹介画像
├── README.md                           # GitHub 向け英語 README (バッジ・技術スタック付き)
├── Readme.text                         # 日英併記リリースノート履歴
├── THIRD_PARTY_NOTICES.md              # OSS / AI モデルライセンス全文
└── build_dmg.sh                        # Release ビルド + create-dmg + website 配置スクリプト
```

### ✅ リリース時の「10点同期チェックリスト」
新バージョン（`vX.Y.Z`）をリリースする際は、以下の10項目を一括更新してタグ付きコミット（`chore: release <App> vX.Y.Z ...`）を作成します。

1. [ ] `SHARP/Info.plist` および `<Thumbnail>/Info.plist` の `CFBundleShortVersionString` / `CFBundleVersion`
2. [ ] `UpdateManager.swift` のフォールバックバージョン文字列
3. [ ] `ja.lproj/Localizable.strings` および `en.lproj/Localizable.strings` の新規 UI キー追加
4. [ ] `THIRD_PARTY_NOTICES.md` および `website/credits.html`（新規 AI モデルや OSS 追加時）
5. [ ] `SHARP/help_ja.html` および `SHARP/help_en.html`（アプリ内ヘルプの更新）
6. [ ] `website/docs.html` および `website/docs_en.html`（オンラインマニュアルの更新）
7. [ ] `website/index.html`（`?v=X.Y.Z` キャッシュバスター、更新履歴枠の追加）および `website/script.js`（`hero-version` と日英更新履歴テキスト）
8. [ ] `website/update.json`（`latest_version`, `release_date`, 日英 `changelog`）
9. [ ] `README.md`（バージョンバッジ・機能一覧）および `Readme.text`（日英リリースノート追記）
10. [ ] `build_dmg.sh` の `VERSION` を更新して実行し、`website/<App>.dmg` を生成
