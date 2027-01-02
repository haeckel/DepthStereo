# DepthStereo ユーザーマニュアル (v0.5.2)

> DepthStereo は現在開発中（開発初期段階）の macOS 専用（Apple Silicon 最適化）AI 2.5D 立体視＆空間ビデオ制作スタジオです。  
> アプリ内ヘルプ（`help_ja.html`）および公式オンラインマニュアル（https://depthstereo.p-media.jp/docs.html）に準拠しています。

---

## 1. イントロダクション

DepthStereo は、1 枚の 2D 写真から先端 AI 深度推定モデルで高精度な奥行きマップを生成し、元画像の RGB 解像度を保持したまま高密度 2.5D デプスメッシュ＆2層 LDI（Layered Depth Image）で立体視・空間ビデオを制作できるアプリケーションです。

- **完全ローカル実行**: 深度推論・Metal レンダリング・空間メディア書き出しはすべて Mac 上で完結します。
- **Stereo Studio 連携**: 共通パッケージ `StereoStudioCore` を介して、AI モデルキャッシュや Studio Handoff をシリーズ間（ViewStereo / SplatStereo / DepthStereo / PanorStereo）で共有します。

---

## 2. セットアップとモデル準備

- **動作環境**: macOS 27.0 以降（Apple Silicon Mac 必須。macOS 14〜26 環境では最終互換版 v0.4.2 をご利用ください）。
- **AI モデル管理（BYOM & 自動メモリ解放）**:
  - モデルは `~/Library/Application Support/DepthStereo/Models/` に保存されます。v0.4.0 以降は全 5 アプリ共通フォルダ `~/Library/Application Support/StereoStudio/Models/` および他の StereoStudio アプリのフォルダを最優先で自動探索し、ダウンロード済みモデルを再ダウンロードなしで共有利用します。
  - 推論完了後はメモリを自動解放し、長時間の制作作業でも省メモリで安定動作します。

---

## 3. 写真の読み込みと AI 深度推定

### 3.1 対応画像フォーマット
- JPEG / PNG / TIFF / HEIC（iPhone ポートレート深度内蔵 HEIC の優先利用に対応）
- RGB+D 画像（カラー＋16bit 深度マップ）
- プロジェクトファイル（`.dstereo`）

### 3.2 深度モデルエンジン（統合エンジン群）
- **Apple Depth Pro (1536px)**: 静止画・作品制作向けの高密度メッシュ＆絶対スケール推定。
- **Apple Depth Pro 2 (Core ML: Small / Base / Large)**: 動画一貫性と実寸深度を両立。2%〜98% パーセンタイル外れ値除去による統一視差正規化に対応。
- **Depth Anything V2 / Depth Anything 3 / MoGe-2**: 用途・速度・精細度に応じて環境設定または深度インスペクターから切り替え可能。

### 3.3 深度インスペクターによる微調整
右側の 5 タブ構成 Studio インスペクター（**「立体視・深度」タブ `⌘4`**）からリアルタイムに調整できます。

- **深度スケール (Depth Strength)**: 全体の奥行きの深さ（飛び出し・奥行き幅）を調整。
- **深度ガンマ (Depth Gamma)**: 奥行きの配分カーブを調整。
- **深度コントラスト (Depth Contrast)**: 前景と背景の境界落差を強調。
- **深度反転 (Invert Depth)**: 前後関係を反転。
- **輪郭オクルージョン保護 / 2層 LDI エッジ分離補完**: 遮蔽境界の引き伸ばしを抑える 2 層 LDI レンダリングと境界フェザー（滑らかさ）制御。
- **LaMa AI背景インペイント2層分離**: 2層 LDI エッジ分離補完モード時のオプション。ON にすると前景背後の遮蔽領域を LaMa Core ML モデルで背景補完した 2層 LDI を生成します。OFF 時、または LaMa モデル未導入時は即時の Push-Pull ベースライン補完へ自動フォールバックします。

### 3.4 AI 周辺拡張 (LaMa) とカラー化 (DDColor) の連携
- **AI 周辺拡張 (LaMa)**: カメラスイングや傾き時に生じる外側の余白を周囲の風景テクスチャから外挿補完。
- **AI モノクロカラー化 (DDColor)**: 輝度保持（Luminance Lock）によりピントを損なわず白黒・セピア写真をカラー化して立体視化。

---

## 4. ビューアーと立体視方式

- **立体視モード（ショートカット: `S`）**: 2D、Side-by-Side（平行法 / 交差法）、LR/RL、アナグリフ（Dubois / Color / Gray）、インターレース（偏光）などに対応。
- **人間工学セーフティ・インジケーター（StereoSafetyIndicatorView）**: ポップアウト比率（`stereoPopOutRatio`）に応じたダイナミックゲージ表示で、視覚疲労の少ない快適視差域をガイドします。
- **アスペクト比保持**: 元画像比率（Original）の保持および Fit / Fill 表示切替に対応。

---

## 5. アニメーション制作とキーフレーム

- **キーフレーム・ワークフロー**: 視点・ズーム・視差・深度パラメータをキーフレーム登録し、イージングやモーションプリセット（ドリー・スイング・オービット等）で滑らかな立体動画を制作可能。
- **シングルフレーム・モーションモード**: 1 枚の静止画から手軽に立体アニメーションを生成。

---

## 6. 動画・空間ビデオ・画像書き出し

- **動画・空間ビデオ**: Apple Vision Pro 互換の空間ビデオ（MV-HEVC `.mov`）、Full/Half Side-by-Side 3D 動画、アナグリフ 3D 動画の書き出しに対応。
- **静止画・空間写真**: 空間写真（MV-HEVC HEIC）、Side-by-Side、RGB+D 画像などの書き出しに対応。

---

## 7. プロジェクト管理（`.dstereo`）と Studio 連携

- **元画像同梱保存**: `.dstereo` 保存時に元画像バイナリを同梱可能（既定 ON）。元ファイルの移動・削除後も再推論なしで編集を再開できます。
- **Studio Handoff**: URL スキーム連携により、他 Stereo Studio アプリからの受け渡し・連携に対応します。
- **Finder サムネイル拡張**: `DepthStereoThumbnail` により Finder 上で `.dstereo` ファイルのサムネイルを表示します。

---

## 8. 公式リンク
- 公式サイト: https://depthstereo.p-media.jp/
- オンラインマニュアル（日本語）: https://depthstereo.p-media.jp/docs.html
- オンラインマニュアル（English）: https://depthstereo.p-media.jp/docs_en.html
