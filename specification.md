# SplatStereo (SHARP) ソフトウェア製品仕様書 (v1.4.9)

---

## 1. 概要 (Introduction)

**SplatStereo** (内部開発コード: **SHARP**) は、3D Gaussian Splatting (3DGS) 技術をコアに据えた、macOS 向けのプロフェッショナル向け 3D ビジュアライゼーションおよびステレオ（立体視）アニメーション作成アプリケーションです。

単一の静止画から深度情報および 3D 空間を高精度に再構成し、高度なカメラ制御によるキーフレームアニメーションの作成、多様なステレオ表示方式による立体視プレビュー、および AVFoundation を用いた高品質な動画・画像エクスポートを提供します。

Apple Silicon (Mシリーズ) および Intel プロセッサを搭載した macOS 環境に最適化されており、SwiftUI によるネイティブで洗練された UI と、WebGL (Three.js) を用いたリアルタイム・レンダリングブリッジにより、滑らかでレスポンシブな操作体験（WOW体験）を実現しています。

---

## 2. 機能仕様 (Functional Specifications)

### 2.1 3DGS 生成・管理
- **単一画像からの 3DGS 生成**:
  - CoreML 推論モデルを用いて、1枚の静止画から深度情報および 3D 空間形状を抽出し、3D Gaussian Splatting モデルを生成。
  - **High Precision Mode**: 再構成の精度を極限まで高める高精度生成モードを搭載。
  - **生成の非同期キャンセル**: 推論プロセス中に「生成中止」をクリックすると、`withTaskCancellationHandler` を介してバックグラウンドの CoreML 推論プロセスを即座にリソースリークなく安全に中断・終了。
  - **初回起動セットアップ通知**: 初回起動時の CoreML モデルのコンパイル中のみ、進捗バー下部に「初回起動セットアップ通知」をフェードイン表示。2回目以降はコンパイル不要なため自動非表示。
- **モデルのインポート**:
  - 本アプリで生成された `.ply` 形式の 3DGS データをはじめ、`.splat`, `.spz`, `.ksplat` などの 3DGS ファイルフォーマットの直接インポートに対応。
- **バッチ変換 (Batch Conversion)**:
  - 複数画像の一括 3DGS 生成処理を自動で行う専用の「バッチ変換シート」を搭載。
- **プロジェクトの永続化**:
  - 読み込んだモデルのパス、カメラ座標、キーフレーム、表示設定、ライティング設定などをひとつのプロジェクトファイル（`.ssplat`）として保存・復元。

### 2.2 リアルタイム 3DGS ビューワー
- **カメラナビゲーション**:
  - Orbit Controls に基づく直感的なカメラ操作（ドラッグによる回転、ホイール/ピンチによるズーム、右クリックドラッグによる平行移動）。
  - **スイング支点（ピボット）設定**: スイング動作の物理的な回転中心をスライダーで細かく微調整可能。各軸に個別のリセットボタンを完備。
  - **スイング角度のリアルタイム算出**: カメラの絶対座標から水平スイング角度（H）および垂直スイング角度（V）をリアルタイムに計算し、インスペクターに絶対値として表示。
  - **ズーム (FOV) 調整**: 20.0° 〜 120.0° の範囲で画角をリアルタイムに変更。ズーム感度（Zoom Sensitivity）も微調整可能。
  - **ズーム時ステレオウィンドウ維持**: WebGLビューワー側で `camera.zoom` をステレオカメラの視野（size）計算に反映させるように修正。ピンチ操作やスクロールホイールによるズーム操作時にも、左右のステレオウィンドウが崩れず、完璧な立体プレビューが維持される設計。
  - **WebGLクアッド境界ノイズ除去と高画質化（v1.4.7 新機能）**: 
    - **テクスチャ境界ピクセルの厳密な破棄**: スプラットを描画するクアッドの外縁部で、引き伸ばされた不要なテクスチャ境界（clamped UV）を検出し、シェーダー内で `discard`（描画破棄）を実行。ボケた境界色が詳細な3DGSディテールに覆い被さるのを防止。
    - **Edge Fade 処理**: `smoothstep` を用いてクアッドの境界近くのアルファ値（透明度）を滑らかに減衰（Edge Fade）させることで、3DGS的弱点であるグリッド・格子状の境界ノイズを完全に除去し、解像感の高い滑らかなグラフィックス出力を実現。

### 2.3 自動ステレオウィンドウ調整機能 (Auto Stereo Window Adjustment) [v1.4.6 新機能]
- **アンカー基準比例調整アルゴリズム**:
  - SplatMeshのバウンディングボックス（AABB）を用いて最も手前にある被写体までの物理的な限界最短距離を自動検出。
  - 視野角（FOV）やズーム倍率に完全に連動させたアンカー基準比例公式により、最適なステレオウィンドウ（左右像の収束面）位置をリアルタイムに自動算出。
  - あらゆるカメラ座標、ステレオベース、ズーム状態においても、被写体の奥行きにステレオウィンドウを100%正確に自動アライメントし、ステレオ立体視における二重像を瞬時に解消。
  - 初期起動直後やドラッグ前のタイミングにおいて、ベースとなるカメラ状態および注視点（`target`）の同期処理を即座に確定するよう `RestoreTrueTarget()` 周りのライフサイクルを改善し、自動アライメントの実行安定性を保証。

### 2.4 3DGS カスタムライティング (光源制御)
3DGS モデルに対して擬似的な法線（Splatの最小スケール軸）を設定し、高品質なカスタムライティング（陰影表現）を実現します。
- **ハーフランバート陰影モデル**:
  - 極端な黒つぶれや白飛びを防ぐため、以下のハーフランバート式（Half-Lambert）を用いて陰影を計算。
    $$\text{halfLambert} = (\vec{N} \cdot \vec{L}) \times 0.5 + 0.5$$
    $$\text{lightFactor} = \max(\text{halfLambert}, 0.0)^{\text{uShadowContrast}}$$
  - 光源方位角（Azimuth: 0〜360°）、高度（Elevation: 0〜90°）、平行光強度（Light Intensity: 0.0〜4.0）、環境光強度（Ambient Intensity: 0.0〜4.0）、シャドウコントラスト（Shadow Contrast: 0.0〜4.0）を調整可能。
- **直感的な光源ドラッグ制御**:
  - プレビュー画面上で **`Shift` キーを押しながらマウスを左ドラッグ** することで、光源の方位角と高度をマウスの動きに合わせてリアルタイムかつ直感的に制御可能。
- **キーフレーム単位のライティング保持・補間**:
  - 各キーフレーム（Bookmark）にカスタムライティングの状態を個別に保存。
  - アニメーション再生時には、キーフレーム間で光源位置や強度のパラメータを時間経過に合わせて線形・または滑らかにリアルタイム補間し、ダイナミックな影の演出効果を実現。
- **初期デフォルト値の最適化**:
  - 3DGSモデルの暗部沈みを防ぐため、標準状態の光源強度を `2.10`、環境光強度を `2.20` に調整（マイグレーション用キー `didMigrateLightingBalancedDefaults_v8` による移行処理を完備）。
- **画質調整機能（明るさ・コントラスト・ブラックポイント）（v1.4.9 機能強化）**:
  - 3DGSモデルの表示全体に対して、「明るさ（Brightness）」および「コントラスト（Contrast）」の微調整、および「ブラックポイント」の -1.0〜+1.0 の広範囲調整を可能にするスライダーと数値入力を新設。
  - WebGLフラグメントシェーダー内にユニフォーム変数 `uBrightness`, `uContrast`, `uRestoreBlackPoint` を追加し、リアルタイムでのピクセル補正処理を以下のように実装。
    - 明るさ補正式:
      $$\text{rgba.rgb} = \text{clamp}(\text{rgba.rgb} + \text{uBrightness}, 0.0, 1.0)$$
    - コントラスト補正式:
      $$\text{factor} = 1.0 + \text{uContrast}$$
      $$\text{rgba.rgb} = \text{clamp}((\text{rgba.rgb} - 0.5) \times \text{factor} + 0.5, 0.0, 1.0)$$
    - ブラックポイント補正式:
      - `uRestoreBlackPoint > 0.0` の場合（暗部引き締め・白飛び抑制）:
        $$\text{rgba.rgb} = \text{clamp}((\text{rgba.rgb} - \text{uRestoreBlackPoint}) / (1.0 - \text{uRestoreBlackPoint}), 0.0, 1.0)$$
      - `uRestoreBlackPoint < 0.0` の場合（暗部ディテール復元）:
        $$\text{absBP} = -\text{uRestoreBlackPoint}$$
        $$\text{rgba.rgb} = \text{clamp}(\text{rgba.rgb} \times (1.0 - \text{absBP}) + \text{absBP}, 0.0, 1.0)$$

### 2.5 ステレオ（立体視）表示モード
多様な立体視環境および 2D 表示のプレビューと出力をサポートします。
1. **2D**: 立体視効果を適用しない標準的な 2D 表示（左右の画像のズレを完全に解消）。
2. **Side-by-Side (SBS)**: 左右のビューを左右に並べて配置する標準立体視方式。
3. **LRRL (左右反転 SBS)**: SBSの左右チャンネルを反転させた交差法用などの立体視方式。
4. **Dubois Anaglyph**: Dubois アルゴリズムに基づく高品質な赤青アナグリフ表示。
5. **Color Anaglyph**: カラー情報を保持した赤青アナグリフ。
6. **Gray Anaglyph**: グレースケールに変換した赤青アナグリフ。
7. **Interlaced**: 偏光3Dモニター等に対応する行単位のインターレース（走査線交互）立体視。
- **表示カスタマイズ**:
  - **境界線の色と太さ**: SBS/LRRL モード時の境界線の太さ（0〜10px）および境界線色（ColorPickerによるRGBA）を正確にプレビューと出力に反映。
  - **アスペクト比トリミング**: Native, 16:9, 4:3, 1:1, 5:6 に加え、任意の幅と高さを指定できる「カスタムアスペクト比」機能を搭載。
  - **背景表示**: 単色（Solid Color）またはグラデーション（Gradient）モードに対応し、ピッカーで選んだ色がリアルタイムに描画に同期。
  - **左右スワップ（v1.4.9 改善）**: 左右チャンネルの物理的配置をワンクリックで切り替えるトグルスイッチを装備。デフォルト初期ステレオモードは「4」（Side-by-Side）に最適化され、左右画像表示を必要としないステレオモード（アナグリフや2Dなど）が選択された場合は、左右スワップ機能が自動的に無効（false）化されて表示崩れを防ぐガードロジックを実装。

### 2.6 キーフレーム・タイムラインアニメーション
- **キーフレーム編集エリアの分割**:
  - 従来の「キーフレーム設定」をUI上で以下の2つに論理分割し、パラメータ過密による操作迷子を解消。
    - **キーフレーム：カメラ＆立体感**（イメージカラー: パープル）: 座標、ターゲット、FOV、ロール、ステレオウィンドウ（Stereo Window）、奥行き（Depth）、補間、FPS設定などカメラパラメータを中心に編集。
    - **キーフレーム：モーション**（イメージカラー: モーションピンク）: 手ブレ（Camera Shake）、循環スイング（Circular Swing / Orbit）、軸移動（Move Axis）、リピートなどの動きの効果を編集。
- **多彩な補間（イージング）方式**:
  - キーフレーム間を遷移する際のアニメーション補間に、以下の9つのイージング方式を搭載。
    - *デフォルト*, *スムーズ*, *直線*, *イーズイン (Ease In)*, *イーズアウト (Ease Out)*, *エラスティック (Elastic / バネ)*, *バウンス (Bounce / 弾む)*, *ステップ (Step / 瞬間切替)*, *バレットタイム (Bullet Time / 時間変調)*
- **タイムライン同期と操作安全性**:
  - キーフレーム選択時には、インスペクターの数値や WebGL のカメラ・ライティングの状態が即座に同期。
  - キーフレームを複数選択した際には、誤操作による設定上書きを防止するため、インスペクターの「表示設定」を一括で自動ロック（グレーアウト）する安全保護機能を搭載。
  - タイムライン上で現在選択中のキーフレームを目立たせるため、外枠線を鮮やかな `Color.brightPurple` にし、太さ `3.5`、グロー効果半径 `10px` に強化。

### 2.7 エクスポート (書き出し) 機能
- **「書き出し」セクションの統合**:
  - 従来の「動画書き出し」と「画像書き出し」の2つのセクションを「書き出し」セクション（イメージカラー: ビデオティール）に一元化。その中に動画と画像のサブセクションを美しく配置。
- **動画書き出し (Video Export)**:
  - キーフレームタイムラインを走査し、AVFoundation を用いて高品質な H.264/HEVC 動画ファイル（.mp4/.mov）としてエクスポート。
  - 解像度（720p, 1080p, 4K, カスタムなど）および FPS（24, 30, 60fps 等）をサポート。
  - **連続再生 (Play Continuously) の標準化**: デフォルトで有効化（`true`）され、シーケンス再生や書き出しがよりスムーズに行われます。
  - **物理モーション強度の破綻防止制限**: スイングや手ブレなどの動きの強度が極端な値になり、3DGSの背景が破綻するのを防ぐため、エクスポート時には自動的にモーションパラメータの適用強度を安全圏内に制限。
- **スナップショット (画像書き出し)**:
  - ビューワーに描画されている現在の静止画を高解像度で瞬時にエクスポート。
  - **連続保存 of 安定化**: レンダリングのスレッド競合による2回目以降の書き出し不具合を完全に排除するため、トリガーロジックを累積カウンター方式（Intシグナル）に刷新。
- **ポートレート写真 (深度付きHEIC) エクスポート**:
  - 3DGS 空間から立体視情報を反映した深度マップ（Depth Map）を生成し、システムテンプレート `portrait_template.heic` と合成して、Appleの写真アプリ等で動的なポートレート効果（ボケ調整など）を適用可能な「深度付きHEIC写真」を書き出す。
- **空間写真 (Spatial Photo) エクスポート**:
  - Vision Pro 等の空間コンピューティングデバイスに対応したステレオ空間写真フォーマットでのエクスポートをサポート。

### 2.8 非同期通知Undoシステム [v1.4.6 根本解消・v1.4.7 連携強化]
- **クロージャ自己キャプチャ競合の排除**:
  - SwiftUIの `UndoManager` がクロージャ内で `self`（ContentView）を直接キャプチャして状態復元を行うことによる、構造体コピー時の予期せぬ状態固定や描画同期の競合バグを排除。
  - `NotificationCenter` を経由した非同期イベント通知モデルへと完全刷新（`undoApplyBookmarks`, `undoApplyCameraTheta`, `undoApplyCameraPhi`）。
- **高速 Undo/Redo 連打に対する同期の堅牢化（v1.4.7 新機能）**:
  - ユーザーが Undo/Redo を連続で行った際、WebGL（JS）側から非同期に遅れて送られてくる古い状態フィードバックによって SwiftUI のパラメータが上書き（汚染）され、描画が白く濁るなどの描画クラッシュ・破損バグを解決。
  - `undoManager.isUndoing` または `isRedoing` が真である間は JS からのパラメータフィードバックを完全に無視するミュートガードを WebViewPreview 内に導入。
  - Swift から JS へのパラメータ送信直後に競合が発生するのを防ぐため、送信したパラメータごとに一定時間（0.8秒）のフィードバック上書きを無視する時間ベースの「クールダウン・上書きガード（`lastParamSentTimes`）」を実装。
- **数値入力（NumericInput）および Undo ショートカットキーの統合（v1.4.7 新機能）**:
  - インスペクター内の数値入力フィールドフォーカス時においても、`Cmd + Z` / `Cmd + Shift + Z` のショートカットキー入力を安全にトラップし、フォーカスを外しつつ確実に SwiftUI の `UndoManager` を駆動するイベントハンドリングを導入。
  - 数値手動入力時における変更に対しても、Undo履歴への登録と表示の完全な双方向同期を保証。

---

## 3. ユーザーインターフェース (UI/UX) 設計

### 3.1 インスペクターサイドバーの構成
インスペクターサイドバー（Inspector Sidebar）は、機能別に分類されたアコーディオン形式の4つのセクションで構成されており、スムーズなタブ切り替えと情報の整理を極めて高いレベルで実現しています。

1. **表示設定 (Viewer Settings)**: アスペクト比、ステレオモード、背景、左右スワップなどの表示基本設定。
2. **カメラ＆立体感 (Camera & Depth)**: FOV、ステレオウィンドウ、デプス、キーフレームの座標、ライティング補間などの静的なカメラ＆ライティング状態の設定。（イメージ色：パープル）
3. **モーション (Motion Settings)**: 手ブレ、軌道スイング、軸移動などの動的カメラ効果の設定。（イメージ色：モーションピンク）
4. **書き出し設定 (Export Settings)**: 動画・静止画・ポートレート写真・空間写真の出力解像度やフォーマット設定。（イメージ色：ビデオティール）

### 3.2 UI 操作性の最適化
- **新UIテーマカラー「モーションピンク」とティントカラー刷新**:
  - 新たに `motionPink` および発光感のある `brightPink` を定義し、モーション設定の各スライダーやトグルに適用。画像書き出しには `brightTeal` を適用してカラーテーマの洗練度を向上。
- **グローバルショートカット (⌘1〜4) の再割り当て**:
  - インスペクターセクションの切り替えに以下のショートカットをアサインし、キーボードから片手で操作可能に。
    - **`⌘1`**: 表示設定 (Viewer Settings)
    - **`⌘2`**: カメラ＆立体感 (Camera & Depth)
    - **`⌘3`**: モーション (Motion Settings)
    - **`⌘4`**: 書き出し設定 (Export Settings)
- **サイドバータイトルのレスポンシブ自動縮小**:
  - サイドバー各セクションのヘッダータイトルに `.lineLimit(1)` および `.minimumScaleFactor(0.8)` を適用。ウィンドウ幅の縮小や、各国語翻訳テキストの長さに応じてタイトルフォントサイズを動的に自動縮小し、レイアウト崩れや文字切れを防止。
- **表示文字サイズ拡大機能 (大文字モード)**:
  - 視覚サポートや高解像度ディスプレイ向けに、UI 全体の文字サイズを **約1.2倍** に拡大する「表示文字サイズを拡大」設定を搭載。セマンティックフォントシステム (`Font.appSemantic`, `Font.appSystem`) により、拡大時にも崩れないプレミアムなレイアウトを維持。
- **パラメータ個別リセットボタン**:
  - スライダーや入力フィールドの横に、クリック一つで標準値に戻せる「個別リセットボタン（反時計回り矢印アイコン）」を配置。
- **画質調整（明るさ・コントラスト・ブラックポイント）スライダーの追加（v1.4.9 機能強化）**:
  - インスペクターサイドバーの「カメラ＆立体感」セクション内の「ライティングを有効化」トグルの直上に、明るさ（-1.0〜+1.0）、コントラスト（-1.0〜+1.0）の各調整スライダーと、ブラックポイント（-1.0〜+1.0、有効化トグル付き）の調整スライダーを配置。スライダーおよび数値入力（NumericInput）の両方で完全に双方向同期し、Undo/Redo動作をシームレスにサポート。

### 3.3 サンドボックス環境下でのドラッグ＆ドロップ物理隔離システム
macOS 14 (Sonoma) 以降のサンドボックス環境下で発生する、WKWebView の AppKit ドラッグシステムと OS Drag IPC 間のメモリ競合クラッシュ（os/kern failure 0x5, pid port right 権限エラー）を完全に撲滅するため、以下の物理隔離アーキテクチャを採用しています。
- **`Transferable` プロトコルの採用**:
  - 古い `NSItemProvider` による非同期ファイル読み込みを廃止し、SwiftUI の最新仕様である `Transferable` プロトコル（`.dropDestination`）を用いた同期的な安全ロードロジックに移行。
- **WebView の物理的登録解除と非表示化**:
  - AI Studio 等のモーダルシートが表示されている間は、WKWebView を AppKit ドラッグシステムから完全に「物理登録解除（`unregisterDraggedTypes()`）」し、同時にビュー階層上で `isHidden = true` に設定して完全に物理分離。これにより、ドラッグ操作の競合クラッシュを永久に根絶。

---

## 4. ソフトウェアアーキテクチャとデータフロー

### 4.1 全体コンポーネント構成
アプリケーションは以下の4つのコアモジュールが連携するブリッジ構成となっています。

```mermaid
graph TD
    A[SwiftUI App / UI] <-->|evaluateJavaScript / messageHandler| B[WKWebView / WebGL Renderer]
    A -->|実行指示 / キャンセル| C[CoreML推論 / SHARPModelRunner]
    C -->|生成された .ply| B
    A -->|画像・動画生成| D[AVFoundation / VideoExporter]
    B -->|フレームデータ抽出| D
```

- **SwiftUI App (`SplatStereoApp`, `ContentView`)**:
  - アプリのライフサイクル、状態管理、インスペクターUI、ショートカット、オートセーブなどを担当。
- **WKWebView Bridge (`WebViewPreview`)**:
  - SwiftUI と JavaScript (WebGL/Three.js) 間の双方向通信を仲介。
  - JavaScript 側から Swift 側へのコールバック（`frameReady`, `bookmarkReady`, `paramUpdate`）をハンドリング。
- **CoreML Model Runner (`SHARPModelRunner`)**:
  - AIモデル（ml-sharp / ml-depth-pro）をロード、コンパイル、実行し、1枚の画像から 3DGS 点群データを生成。
- **AVFoundation Exporter (`VideoExporter`)**:
  - WebGL が描画した連続フレーム（CVPixelBuffer）をキャプチャし、AVAssetWriter を用いて MP4/MOV ビデオファイルにエンコード。

### 4.2 オートセーブ (Auto-Save) の高精度物理ドラッグ検知
意図しないタイミングでの頻繁なオートセーブによるファイル書き込み負荷を抑えるため、高精度なトリガー判定エンジンを搭載しています。
- **不要な初期オートセーブの抑止**: アプリ起動時やモデル切り替え時に発生していた初期化による `isDirty` トリガーを完全にブロック。
- **厳密な物理ドラッグ判定**: マウスの単なるクリック操作を無視し、カーソルが実際に動いた「物理的なドラッグ操作」だけをオートセーブのトリガーとして検知。

---

## 5. データ構造・ファイルフォーマット仕様

### 5.1 プロジェクトファイル (`.ssplat`) フォーマット
SplatStereo プロジェクトは、人間が読める JSON 形式で保存されます。ファイル内は `plyPath`、`bookmarks`、`settings`、および書き出し設定の4つの主要ブロックで構成されています。

#### JSON 構造定義例 (`ProjectData`):
```json
{
  "plyPath": "/Users/user/Documents/model.ply",
  "exportPreset": "bookmark",
  "exportDuration": 5.0,
  "exportRepeats": 1,
  "isSmoothTransition": true,
  "isPlayContinuously": true,
  "isLoopSequence": true,
  "exportFrameDrop": 60,
  "useFrameDrop": false,
  "settings": {
    "stereoMode": 0,
    "focus": 0.0,
    "depth": 30.0,
    "roll": 0.0,
    "bgMode": 0,
    "backgroundColor": "#000000FF",
    "backgroundColorBottom": "#333333FF",
    "displayMode": 0,
    "stereoBorderSize": 2.0,
    "stereoBorderColor": "#000000FF",
    "fov": 45.0,
    "isSwapped": false,
    "modelOffset": 0.0,
    "modelOffsetX": 0.0,
    "modelOffsetY": 0.0,
    "lightingEnabled": false,
    "lightAzimuth": 45.0,
    "lightElevation": 50.0,
    "lightIntensity": 2.10,
    "restoreBlackPointEnabled": false,
    "restoreBlackPoint": 0.0,
    "brightness": 0.0,
    "contrast": 0.0
  },
  "bookmarks": [
    {
      "id": "A4FB23CE-981D-49EC-88F4-EEBDCE4C9C12",
      "thumbnail": "iVBORw0KGgoAAAANSUhEUgAA...",
      "position": [0.0, 0.0, 5.0],
      "target": [0.0, 0.0, 0.0],
      "up": [0.0, 1.0, 0.0],
      "fov": 45.0,
      "roll": 0.0,
      "focus": 0.0,
      "depth": 30.0,
      "duration": 5.0,
      "waitTime": 0.0,
      "interpolation": "smooth",
      "fps": 10,
      "useFrameDrop": false,
      "useCameraShake": false,
      "shakeSpeed": 5,
      "shakeAmount": 0.5,
      "videoPreset": "bookmark",
      "orbitAngle": 20.0,
      "orbitDirection": 1,
      "moveAxis": "horizontal",
      "moveAmount": 1.5,
      "repeats": 1.0,
      "modelOffset": 0.0,
      "modelOffsetX": 0.0,
      "modelOffsetY": 0.0,
      "swingPivot": 0.0,
      "isLocked": false,
      "lightingEnabled": true,
      "lightAzimuth": 45.0,
      "lightElevation": 50.0,
      "lightIntensity": 2.10,
      "ambientIntensity": 2.20,
      "shadowContrast": 2.0,
      "restoreBlackPoint": 0.0,
      "brightness": 0.0,
      "contrast": 0.0
    }
  ]
}
```

### 5.2 サムネイル付きファイルアイコンと Quick Look (`SplatStereoThumbnail`)
- **カスタムファイルアイコン**:
  - プロジェクト保存時、最初のキーフレーム（Bookmark）のレンダリングサムネイルをファイルアイコンとして自動的に埋め込み。Finder 上で一目でプロジェクトの内容が識別可能。右下に「SS」マークの入った赤バッジが付与されます。
- **Quick Look Extension（v1.4.9 安定化・スレッド安全化）**:
  - App Extension 「`SplatStereoThumbnail`」を統合。Finder 上で `.ssplat` ファイルを選択してスペースキーを押すだけで、専用のプレビュー画像を瞬時に Quick Look 表示可能。
  - 本バージョン（v1.4.9）では、メインスレッドへの依存やスレッド競合が発生しやすかった `NSGraphicsContext` や `NSImage` の使用を完全に廃止し、スレッド安全な `CGImageSource` 、 `CGContext` および CoreText (`CTLineDraw`) を用いた純粋なCGContext描画処理へと移行。これにより、Finder上で複数ファイルを選択した際のフリーズやクラッシュ（スレッドデッドロック）を完全に防止。

---

## 6. ディレクトリ・主要ファイル構成

ワークスペース内の主要なソースコードの構成と役割は以下の通りです。

```
/SplatStereo
│
├── specification.md                 # 本製品仕様書
├── manual_ja.md                     # アプリケーション操作マニュアル（日本語）
│
└── /SHARP                           # アプリケーションソースコードのメインディレクトリ
    ├── SHARPApp.swift               # アプリの起動、メニューコマンド、アップデート通知遷移の管理
    ├── ContentView.swift            # 300KBを超えるメインUI、インスペクター、状態監視、オートセーブ
    ├── AppSettings.swift            # グローバル設定、UI大文字モード用のカスタムフォント定義
    ├── SHARPModelRunner.swift       # CoreMLを用いた 3DGS 推論・生成・キャンセル制御
    ├── WebViewPreview.swift         # SwiftUI と WebGL (WKWebView) を繋ぐメッセージブリッジ
    ├── VideoExporter.swift          # WebGL描画フレームをキャプチャし動画へエンコードする処理
    ├── PortraitPhotoExporter.swift  # 深度データ付き HEIC 縦位置ボケ写真をエクスポートする処理
    ├── SpatialPhotoExporter.swift   # Vision Pro対応の空間写真エクスポート処理
    ├── UpdateManager.swift          # アプリのアップデート検知・通知シートのロジックカプセル化
    ├── BatchProcessor.swift         # 複数画像の一括 3DGS 自動生成バッチ処理
    │
    ├── gaus3d.html                  # WebGL/Three.js を用いた 3DGS レンダラー本体、カスタムシェーダー
    ├── OrbitControls3d.js           # 3DGS ビューワー用に最適化されたカメラ軌道コントロール
    ├── help_ja.html                 # アプリ内ヘルプ（日本語、FAQアコーディオン内蔵）
    └── portrait_template.heic       # ポートレート写真書き出し用メタデータ内蔵HEICテンプレート
```

---

## 7. ヘルプ・Q&A仕様

アプリ内ヘルプ画面 (`help_ja.html`, `help_en.html`) には、アコーディオン形式の美しい FAQ セクションが実装されており、以下のトラブルシューティングを網羅しています。

- **CoreML モデルのダウンロードと配置**: 初回実行時のモデルファイルのダウンロード場所や、手動配置の手順。
- **バッチ処理時のリソース管理**: 複数ファイル生成時の進行管理と安全なキャンセルの仕組み。
- **Finder 上での PLY ファイルプレビュー制限**: システムの負荷を防ぐため、カラム表示やアイコン表示ではなく「リスト表示」を推奨する旨のガイダンス。
- **暗部復元モードの調整**: 暗い画像から 3DGS を生成する際のパラメータ設定のコツ。
- **インスペクターUIの動的ロック**: 複数キーフレーム選択時やモデルロード時に誤操作を防ぐために UI が自動ロックされる仕様の解説。
- **レスポンシブな縦潰れ対策メニュー**: ウィンドウ幅が最小600pxまで縮小された場合でも、メニュー文字が縦に崩れるのを防ぐためのプレミアムレスポンシブデザイン（`white-space: nowrap` と `flex-wrap: wrap` の併用）。

---

## 8. 今後の課題・ロードマップ

1. **ネイティブ Metal レンダラーへの移行**:
   - `WKWebView` / WebGL 経由の 3D 描画から、Apple のネイティブグラフィックスAPI「Metal」によるレンダラーへ完全移行し、更なる描画速度の向上とメモリ負荷の軽減を検討。
2. **複数モデルの同時配置・合成**:
   - シーン内に複数の 3DGS モデル（.ply）を同時に読み込み、個別に位置・回転・スケールを制御してひとつのシーンとして再構築・合成する機能の検討。
3. **ポリゴンメッシュ（OBJ / USDZ）エクスポート**:
   - 3DGS のガウシアン点群データから、一般的な 3D ソフト（Blender や Unity）や AR 表示で活用できるポリゴンメッシュ（.obj, .usdz 形式）に変換・書き出しを行う機能の設計・検討。

---
© 2026 SplatStereo Project. All rights reserved.
