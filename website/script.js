document.addEventListener('DOMContentLoaded', () => {
    // Translation Data
    const translations = {
        'ja': {
            'meta-desc': 'DepthStereo - 2D写真から創る高精度AI 2.5D立体視 & Apple Vision Pro空間ビデオ制作スタジオ',
            'title': 'DepthStereo | AI 2.5D 立体視 & 空間ビデオ制作スタジオ',
            'mac-exclusive': ' DepthStereo は macOS 専用アプリケーションです。',
            'nav-features': '機能',
            'nav-tech': 'テクノロジー',
            'nav-download': 'ダウンロード',
            'btn-get-beta': '無料ダウンロード',
            'hero-title': '<span>次元を超え、</span><br><span>写真が立体に目覚める。</span>',
            'hero-version': 'v0.2.4 (2026.11.21)',
            'dev-status-badge': '開発初期・現在開発中',
            'hero-subtitle': 'DepthStereo は、1枚の2D写真から先端AIが高精度な奥行きを自動解析し、無劣化2.5D立体視・スイング視差・Apple Vision Pro空間ビデオを生成する macOS 専用アプリケーションです。',
            'about-desc': 'DepthStereo は、最先端の単眼深度推定AI技術（MoGe-2 / Depth Anything 3 & V2 / Apple Depth Pro）を活用し、元写真の解像度とディテールを100%無劣化で保ったまま高品質な立体視（ステレオスコピック）と空間ビデオ（MV-HEVC）を制作・鑑賞することに特化した、macOS専用のクリエイティブスタジオです。',
            'btn-try-free': '今すぐ無料ダウンロード',
            'story-badge': 'Development Story',
            'story-title': '書割の背後に広がる虚無を塗りつぶす作業について【じじネタ】',
            'story-description': '一枚の平面写真から立体映像を合成する最新技術は、被写体の裏側に生じる「空白の穴」や輪郭の滲みを埋めるために、涙ぐましいほどの数理的隠蔽工作を繰り返している。見てもいない裏側をもっともらしく捏造する技術の進化と、私たちが生きる社会の書割性について。',
            'story-btn-text': '開発エッセイを読む (note)',
            'feat-header-title': '研ぎ澄まされた機能',
            'feat-header-subtitle': 'AI とグラフィックス技術の結晶が、クリエイティビティを加速させます。',
            'feat-1-title': '1枚の写真から無劣化2.5D空間へ',
            'feat-1-desc': 'MoGe-2、Depth Anything 3、Depth Anything V2、Apple Depth Pro (最大1536px) により、元写真の解像度を1ピクセルも損なうことなく高精細な立体空間を瞬時に立ち上げます。',
            'feat-2-title': '没入感を極める立体視',
            'feat-2-desc': '裸眼で自然な立体感を感じられるスイング（ウォブル）をはじめ、Side-by-Side、アナグリフに対応。パーシバル快適帯に準拠した安全設計。',
            'feat-3-title': 'シネマティックなカメラワーク',
            'feat-3-desc': '直感的なタイムラインキーフレームで動きをデザイン。Apple Vision Pro対応の空間ビデオ (MV-HEVC) や4Kステレオ動画として直接書き出し。',
            'feat-4-title': '新プロジェクト形式 .dstereo',
            'feat-4-desc': '深度パラメータ、カメラパス、視差設定を新形式「.dstereo」に非破壊保存。FinderサムネイルやQuick Lookにも完全対応。',
            'tech-header-title': 'Powered by State-of-the-Art Tech',
            'tech-header-subtitle': 'Apple Depth Pro、MoGe-2、Depth Anything と Metal レンダリング技術を核とし、Appleシリコンに最適化された至高のパフォーマンス。',
            'about-sharp-content': `<p>DepthStereo は、マイクロソフト研究部門による幾何学重視の「<a href="https://github.com/microsoft/MoGe" target="_blank" class="tech-link">MoGe-2</a>」、最新世代「<a href="https://github.com/ByteDance-Seed/Depth-Anything-3" target="_blank" class="tech-link">Depth Anything 3</a>」、「<a href="https://github.com/DepthAnything/Depth-Anything-V2" target="_blank" class="tech-link">Depth Anything V2</a>」、Apple ML Research の「<a href="https://apple.github.io/ml-depth-pro/" target="_blank" class="tech-link">Apple Depth Pro</a>」に対応しています。最大 1536×1536 の超高精細深度メッシュをリアルタイムに生成し、MetalKit による 60fps+ の極めて滑らかな立体視描画を実現します。<br><span style="font-size: 0.9rem; color: #10b981; display: block; margin-top: 10px;">※本アプリは推論完了と同時にモデルメモリを100%自動解放する安心設計を採用しており、アプリ本体の動作を常に軽量に保ちます。</span></p>`,
            'upd-header-title': '更新履歴',
            'upd-header-subtitle': '安定性とパフォーマンスの向上のため、進化し続けます。',
            'upd-024-1': '【DepthStereo 0.2.4 アップデート】次世代「Apple Depth Pro 2 (Core ML)」深度エンジンの新搭載：動画一貫性と実寸深度を両立する Small (超高速・約51MB)、Base (バランス・約188MB)、Large (超高精細・約891MB) の3モデルを新サポート。',
            'upd-024-2': '深度外れ値除去と視差正規化の最適化：2%〜98%パーセンタイル外れ値除去により、極端な白飛び・黒潰れを抑制した高品位な立体視空間を生成。',
            'upd-024-3': 'インスペクターパレットおよび環境設定画面の深度モデル選択UIを拡張。',
            'upd-023-1': '【DepthStereo 0.2.3 アップデート】プロジェクトファイル (.dstereo) への元画像同梱機能：プロジェクト保存時に元画像バイナリを内部に同梱する機能を追加（一般設定および保存ダイアログで ON/OFF 切り替え可能、デフォルト ON）。',
            'upd-023-2': 'リンク切れ時の自動復元：元画像が移動・削除された場合でも、プロジェクトファイル単体から元画像とデプスマップを自動復元し、AI 再推論なしで即座に編集再開可能。',
            'upd-021-1': '【DepthStereo 0.2.1 アップデート】動的視点連動デプスレンダリングの最適化：Metalシェーダー内のパイプライン順序を改善し、DIBRレイトレーシングおよびカメラモーション計算後にデプス可視化パスを実行。立体視モード「Depth」やポートレート写真出力において、視点移動やアニメーションにリアルタイム連動する正確な深度マップ生成を実現。',
            'upd-021-2': '輪郭保護（エッジマージン）統合：視点デプスパスにエッジ境界保護アルゴリズムを適用し、被写体輪郭の不自然なアーティファクトを抑制。',
            'upd-021-3': 'カスタム解像度＆オフスクリーン書き出しのカラーグレーディング完全反映：オフスクリーンレンダリングパスにおいて、明度・コントラスト・黒レベル復元および背景グラデーション設定が確実に反映されるようパイプラインを堅牢化。',
            'upd-020-1': '【DepthStereo 0.2.0 メジャーアップデート】Z-Depth 表示モードの追加：ビューアーの立体視表示モードに「Depth」を新設。リアルタイムにZ-Depthマップを直接プレビュー・確認可能に。',
            'upd-020-2': 'デプスマップ＆RGB+D画像・動画の全面書き出し対応：元画像基準（16-bit Lossless PNG / RGB+D Side-by-Side）および現在のカメラ視点基準でのデプス・RGB+D書き出し、RGB+Dビデオおよびデプスパス動画の書き出しを完全サポート。',
            'upd-020-3': 'シングルフレーム・モーションモードの導入：キーフレーム1枚でもタイムライン不要で直感的にWiggle・カメラモーションを設計・プレビュー・書き出し可能に。',
            'upd-020-4': '新シネマティック・モーションプリセット：ドリー＆スイング、フローティング、デプス呼吸の追加、およびECG心拍リズム（単発・二段・三段拍動）を新設。',
            'upd-013-1': '【DepthStereo 0.1.3 アップデート】新世代アプリアイコンの刷新：macOS 14+ に最適化された高精細な新アプリアイコンおよび Welcome 画面ビジュアルを導入。',
            'upd-013-2': '自動アップデート機能の全面強化：DMGダウンロード完了後に専用の「インストーラを開きました」完了画面を表示し、FinderでのApplicationsフォルダへのドラッグ上書き手順を案内。',
            'upd-013-3': '上書きインストールを確実に実行できるよう「アプリを終了して更新」ボタンを新設し、アプリ終了処理の信頼性を向上。',
            'upd-013-4': 'セマンティックバージョニング比較ロジックの堅牢化（接頭辞サニタイズ）および、手動アップデート確認時のスキップバイパス機能の追加。',
            'upd-011-1': '【DepthStereo 0.1.1 アップデート】カメラ操作体系の大幅強化：Command（⌘）+ドラッグや中クリックでのパン移動、矢印キー（←/→/↑/↓）によるダイレクトパンに対応。',
            'upd-011-2': '環境設定に「ズームのスクロール方向を反転」オプションを追加。最大ズーム倍率を10.0倍まで拡大し、カメラ回転可動域も水平±40°・垂直±24°へ拡張。',
            'upd-011-3': 'Metal レンダラーと SwiftUI のプロパティ同期を完全化し、アスペクト比や深度トーンカーブ等の変更を即時反映。',
            'upd-011-4': '初期表示における輪郭保護設定の最適化および、スイングピボット幾何学逆写像の数理的整合性向上による操作精度改善。',
            'upd-010-1': '【DepthStereo 0.1.0 メジャーアップデート】元画像比率（Original Aspect Ratio: 7）のデフォルト適用およびスマート・フィル（Fill: 1）表示モードの標準化。',
            'upd-010-2': '写真読み込み時の近似アスペクト比（16:9等）への強制丸めを撤廃し、あらゆる画像サイズ・比率を歪みなくピクセル等倍で忠実に再現。',
            'upd-010-3': '立体視境界の視認性を高め眼精疲労を軽減するステレオベゼル（stereoBorderSize）の初期値を 5.0 に最適化し、原画没入感を重視して DFW をデフォルトでオフに調整。',
            'upd-010-4': '深度トーンカーブ、輪郭保護、シネマティックカメラリグ、書き出し解像度、パレットUI開閉状態の完全網羅的なプロジェクト初期化（resetProjectSettings）に対応。',
            'upd-003-1': '【DepthStereo 0.0.3 アップデート】統合単眼深度推定エンジンの大幅拡充：MoGe-2（ViT-B / ViT-L 1104px）、Depth Anything 3 Mono-Large、Depth Anything V2 Large/Small、Apple Depth Pro（1536px）の6系統を完全サポート。',
            'upd-003-2': 'Hugging Face API による Core ML モデルのオンデマンド自動ダウンロードおよびモデルキャッシュ管理機能を追加。',
            'upd-003-3': '元画像アスペクト比（Original）の自動保持とフィット/フィル表示モードに対応し、ウィンドウ拡縮や比率変更時の画像幾何学的歪みを完全解消。',
            'upd-003-4': '2層 LDI のディソクルージョン境界におけるサブピクセルスムースアルファフェザリングおよび 2.5D DIBR & パーシバル快適帯域準拠のステレオベース安全リミッター・DFW精密数値入力を導入。',
            'upd-002-1': '【DepthStereo 0.0.2 アップデート】真の2層LDI（Layered Depth Image）エッジ保護パイプラインを実装。前景RGBAとクリーンプレート完全背景の自動分離・合成に対応。',
            'upd-002-2': 'Metalシェーダーにおける「再投影一貫性チェック（Reprojection Consistency Check）」により、オクルージョン境界のテクスチャ引き伸ばし（Streaking）を根本根絶。',
            'upd-002-3': 'マルチスケール Push-Pull Inpainting の高品質バイリニア補間化により、拡大表示時の背景ブロックモザイクを解消。',
            'upd-002-4': 'ズーム拡大時の深度レイマーチングを最適化し、等高線段差・モアレのない滑らかな立体視描画を実現。',
            'upd-001-1': '【DepthStereo 0.0.1 初期プレビュー公開】2D写真の直接ドロップによる高精度AI 2.5D立体視・空間ビデオ制作スタジオへのフルリブランディング。',
            'upd-001-2': 'デュアル深度エンジン統合：最大1536px超高精細の「Apple Depth Pro」と、高速・軽量な「Depth Anything V2」をGUIからワンクリックで切り替えて推論可能。',
            'upd-001-3': '新プロジェクト形式「.dstereo」完全対応：全設定を非破壊で保存し、Finderでの専用立体視バッジ付きカスタムサムネイルとQuick Lookプレビューに対応。',
            'upd-001-4': 'Apple Vision Pro空間ビデオ（MV-HEVC）および4K Side-by-Side動画・スイング立体動画・深度付きポートレートHEIC写真の直接書き出しに対応。',
            'dl-title': '体験を、今すぐ。',
            'dl-subtitle': 'DepthStereo v0.2.4 がリリースされました。',
            'btn-download': 'DepthStereo をダウンロード',
            'dl-support': 'Supported on macOS 14.0+ (Apple Silicon Required)',
            'dev-notice-box': '<strong>【開発初期・開発中のソフトウェアに関するご注意】</strong><p>DepthStereo は現在開発中であり、特に開発初期段階（v0.2系）にあります。ダウンロードしてご利用いただくユーザーには、アプリの仕様向上およびデバッグ作業にお付き合いいただく形となります。動作の不安定さや予期せぬ不具合、今後の仕様変更の可能性がありますので、あらかじめご了承のうえお試しください。</p>',
            'foot-doc': 'オンラインマニュアル',
            'foot-privacy': 'プライバシーポリシー',
            'foot-credits': '謝辞',
            'foot-instagram': 'Instagram',
            'disclaimer-title': '免責事項 / 開発状況・ライセンスに関するご注意',
            'disclaimer-content': '本アプリケーション（DepthStereo）は、現在開発中（開発初期段階）の実験的な個人開発プロジェクトであり、いかなる商業的活動も行っておらず、将来的な商用化も意図していません。ダウンロードしてご利用いただくユーザーには、アプリの仕様向上およびデバッグ作業にお付き合いいただく形となりますため、動作の不安定さや不具合、今後の仕様変更の可能性をあらかじめご了承ください。本アプリで使用される AI 技術（Apple Depth Pro、Depth Anything V2 等）およびそのモデルファイルは、各提供元の研究・実験目的ライセンスに準拠しています。アプリ内にモデルのバイナリや重みデータ（Weights）は同梱されておらず、ユーザー自身でダウンロードしてご利用いただく「Bring Your Own Model (BYOM)」方式を採用しています。',
            'lang-toggle': 'English'
        },        'en': {
            'meta-desc': 'DepthStereo - High-Fidelity AI 2.5D Stereoscopic & Apple Vision Pro Spatial Video Studio',
            'title': 'DepthStereo | AI 2.5D Stereoscopic & Spatial Video Studio',
            'mac-exclusive': ' DepthStereo is exclusively designed for macOS.',
            'nav-features': 'Features',
            'nav-tech': 'Technology',
            'nav-download': 'Download',
            'btn-get-beta': 'Free Download',
            'hero-title': '<span>Beyond Dimensions,</span><br><span>Photos Awaken in 3D.</span>',
            'hero-version': 'v0.2.4 (2026.11.21)',
            'dev-status-badge': 'Early Development',
            'hero-subtitle': 'DepthStereo transforms standard 2D photos into high-fidelity stereoscopic 3D scenes, Wigglegram swings, and Apple Vision Pro Spatial Videos using advanced AI monocular depth estimation.',
            'about-desc': 'DepthStereo harnesses cutting-edge AI depth models (MoGe-2, Depth Anything 3 & V2, Apple Depth Pro) to craft pristine stereoscopic 3D and immersive Spatial Video (MV-HEVC) while preserving 100% of original photo clarity and resolution.',
            'btn-try-free': 'Download for Free',
            'story-badge': 'Development Story',
            'story-title': 'On the Task of Filling in the Void Behind the Scenery [Current Events]',
            'story-description': 'Cutting-edge techniques for synthesizing 3D stereoscopic imagery from a single 2D photo perform meticulous mathematical maneuvers to fill disoccluded voids and edge halos. An authentic essay on the evolution of hallucinating unseen perspectives and the theatrical scenery of our modern society.',
            'story-btn-text': 'Read Essay (note)',
            'feat-header-title': 'Refined Features',
            'feat-header-subtitle': 'Where AI depth meets native Metal graphics performance.',
            'feat-1-title': 'Single Photo to Pristine 2.5D',
            'feat-1-desc': 'MoGe-2, Depth Anything 3, Depth Anything V2, and Apple Depth Pro (up to 1536px) construct pixel-accurate 3D surface meshes without sacrificing a single pixel of original image sharpness.',
            'feat-2-title': 'Immersive Stereo Views',
            'feat-2-desc': 'Enjoy naked-eye 3D with Wigglegram Swing, or view with Side-by-Side and Anaglyph modes with scientific Percival comfort zone monitoring.',
            'feat-3-title': 'Cinematic Camera Direction',
            'feat-3-desc': 'Design fluid camera motion paths along the timeline, and render directly to Apple Vision Pro Spatial Video (MV-HEVC) or 4K stereo video.',
            'feat-4-title': 'Unified .dstereo Project',
            'feat-4-desc': 'All parameters, camera paths, and depth calibrations are non-destructively preserved in .dstereo with custom Finder thumbnails.',
            'tech-header-title': 'Powered by State-of-the-Art Tech',
            'tech-header-subtitle': 'Powered by Apple Depth Pro, MoGe-2, Depth Anything, and hardware-accelerated Metal rendering on Apple Silicon.',
            'about-sharp-content': `<p>DepthStereo supports Microsoft Research's geometry-focused <a href="https://github.com/microsoft/MoGe" target="_blank" class="tech-link">MoGe-2</a>, ByteDance's latest <a href="https://github.com/ByteDance-Seed/Depth-Anything-3" target="_blank" class="tech-link">Depth Anything 3</a>, <a href="https://github.com/DepthAnything/Depth-Anything-V2" target="_blank" class="tech-link">Depth Anything V2</a>, and Apple ML Research's <a href="https://apple.github.io/ml-depth-pro/" target="_blank" class="tech-link">Apple Depth Pro</a>. It constructs up to 1536px ultra-high-resolution surface meshes in real-time, rendered smoothly at 60fps+ with Apple Silicon Metal.<br><span style="font-size: 0.9rem; color: #10b981; display: block; margin-top: 10px;">*Inference automatically returns 100% of memory to macOS upon completion, ensuring your Mac remains fast and responsive.</span></p>`,
            'upd-header-title': 'Changelog',
            'upd-header-subtitle': 'Continuous evolution for peak stability and performance.',
            'upd-024-1': '[DepthStereo 0.2.4 Update] Next-Gen Apple Depth Pro 2 (Core ML) Depth Engines: Added support for Small (~51MB ultra-fast), Base (~188MB balanced), and Large (~891MB ultra-sharp) models combining temporal video consistency with metric depth.',
            'upd-024-2': 'Robust Percentile Disparity Normalization: Clamps 2%-98% outliers to eliminate extreme depth artifacts for high-fidelity spatial reconstruction.',
            'upd-024-3': 'Expanded Depth Engine Selection UI in Depth Visualization Inspector and App Settings.',
            'upd-023-1': '[DepthStereo 0.2.3 Update] Project File (.dstereo) Source Image Embedding: Added optional embedding of source image binary data into project files (configurable in General Settings and Save panel, enabled by default).',
            'upd-023-2': 'Automatic Offline Restoration: Automatically recovers embedded source image and depth map even when external links are broken, allowing immediate editing resumption without AI re-inference.',
            'upd-021-1': '[DepthStereo 0.2.1 Update] Dynamic Perspective Depth Rendering Optimization: Refactored Metal shader pipeline to execute the depth visualization pass after DIBR raytracing and camera motion synthesis. Real-time Depth display mode and Portrait photo export now accurately track dynamic camera viewpoints and animation loops.',
            'upd-021-2': 'Edge Guard Integration: Applied boundary edge protection to the perspective depth pass to eliminate border artifacts.',
            'upd-021-3': 'Full Color Grading & Background Pass-Through on Offscreen Export: Ensured brightness, contrast, black point restoration, and gradient background settings are faithfully applied during custom resolution and offscreen rendering exports.',
            'upd-020-1': '[DepthStereo 0.2.0 Major Update] Z-Depth Display Mode: Added real-time "Depth" preview mode in the viewport to inspect grayscale Z-depth maps directly.',
            'upd-020-2': 'Comprehensive Depth Map & RGB+D Export: Supports 16-bit lossless grayscale PNG, RGB+D Side-by-Side photos, current viewpoint depth/RGB+D, and RGB+D/depth video export.',
            'upd-020-3': 'Single-Frame Motion Mode: Easily design, preview, and render Wigglegram loops without timeline keyframing.',
            'upd-020-4': 'New Cinematic Motion Presets: Introduced Dolly & Swing, Floating, Depth Breathing, and refreshed Pulse with ECG heartbeat rhythms (Single, Double, Triple beats).',
            'upd-013-1': '[DepthStereo 0.1.3 Update] Next-Gen Visual Assets & App Icon: Refreshed high-resolution AppIcon suite and Welcome imagery optimized for macOS 14+ Sonoma and Sequoia.',
            'upd-013-2': 'Overhauled In-App Auto-Update Workflow: Introduced a dedicated completion dialog guiding drag-and-drop installation into the Applications folder in Finder.',
            'upd-013-3': 'Added a prominent "Quit App to Install" button ensuring smooth overwrite in Finder without "resource in use" conflicts, hardening process termination.',
            'upd-013-4': 'Hardened semantic version comparison with automatic prefix sanitization and improved manual update check behavior.',
            'upd-011-1': '[DepthStereo 0.1.1 Update] Significantly enhanced camera navigation: added Command (⌘) + drag and middle-click pan, plus direct arrow key (←/→/↑/↓) pan shortcuts.',
            'upd-011-2': 'Added "Invert Scroll Zoom Direction" in Preferences, expanded zoom limit up to 10.0x, and doubled 2.5D camera rotation range to horizontal ±40° and vertical ±24°.',
            'upd-011-3': 'Perfected reactive property synchronization between SwiftUI and Metal renderer for zero-latency parameter updates.',
            'upd-011-4': 'Optimized default edge protection state and aligned swing pivot inverse mapping mathematics for higher camera manipulation precision.',
            'upd-010-1': '[DepthStereo 0.1.0 Major Update] Standardized native Original Aspect Ratio (7) as the default viewport mode with edge-to-edge Fill (1) framing.',
            'upd-010-2': 'Eliminated forced aspect snapping (e.g. 16:9) on image import, preserving authentic source geometry and pixel fidelity without distortion.',
            'upd-010-3': 'Optimized default stereoscopic bezel border size to 5.0 for reduced eye strain, and set DFW to Off by default for pristine visual immersion.',
            'upd-010-4': 'Implemented comprehensive project settings reset covering Depth Tone Curves, LDI Edge Guard, Cinematic Camera Rig, export profiles, and UI palette states.',
            'upd-003-1': '[DepthStereo 0.0.3 Update] Significantly expanded unified monocular depth engines: full support for MoGe-2 (ViT-B / ViT-L 1104px), Depth Anything 3 Mono-Large, Depth Anything V2 Large/Small, and Apple Depth Pro (1536px).',
            'upd-003-2': 'Added on-demand automatic Core ML model downloader and model cache manager via Hugging Face.',
            'upd-003-3': 'Added original aspect ratio preservation and Fit/Fill display modes, completely eliminating viewport distortion during resizing.',
            'upd-003-4': 'Implemented sub-pixel smooth alpha feathering at disocclusion boundaries for 2-layer LDI, and introduced stereoscopic ergonomics safety limiter and DFW numeric inputs.',
            'upd-002-1': '[DepthStereo 0.0.2 Update] Implemented true 2-layer LDI (Layered Depth Image) edge protection pipeline with automatic foreground RGBA and clean-plate background separation.',
            'upd-002-2': 'Reprojection consistency check in MSL shader completely eliminates occlusion edge streaking and artifact ghosting.',
            'upd-002-3': 'High-quality bilinear interpolation in multi-scale Push-Pull Inpainting eliminates background block artifacts under extreme zoom.',
            'upd-002-4': 'Optimized depth ray-marching to eliminate contour banding and moire patterns during high zoom magnification.',
            'upd-001-1': '[DepthStereo 0.0.1 Initial Early Preview] Rebranded and re-engineered as an AI-powered 2.5D stereoscopic and spatial video creation studio.',
            'upd-001-2': 'Dual Depth Engine: Switch between ultra-HD Apple Depth Pro (1536px) and fast Depth Anything V2 with a single click.',
            'upd-001-3': 'Native .dstereo Project Format: Non-destructive saves with custom Finder thumbnails and Quick Look integration.',
            'upd-001-4': 'Direct export support for Apple Vision Pro Spatial Video (MV-HEVC), 4K Side-by-Side, Wigglegram swings, and Portrait HEIC photos.',
            'dl-title': 'Experience it, Right Now.',
            'dl-subtitle': 'DepthStereo v0.2.4 has been released.',
            'btn-download': 'Download DepthStereo',
            'dl-support': 'Supported on macOS 14.0+ (Apple Silicon Required)',
            'dev-notice-box': '<strong>[Early Development Notice]</strong><p>DepthStereo is currently under active development and is in an early stage of development (v0.2.x). Users who download and use this application will be participating in improving its specifications and debugging. Please expect potential instability, bugs, and breaking changes as development progresses.</p>',
            'foot-doc': 'Online Manual',
            'foot-privacy': 'Privacy Policy',
            'foot-credits': 'Acknowledgments',
            'foot-instagram': 'Instagram',
            'disclaimer-title': 'Disclaimer, Development Status & Licensing Note',
            'disclaimer-content': 'DepthStereo is a personal, experimental project currently in an early stage of development. It is strictly non-commercial and is not intended for any commercial activities. Users who download and use this application will be participating in ongoing specification improvements and debugging; please expect potential bugs, instability, or specification changes. The AI technologies (Apple Depth Pro, Depth Anything V2, etc.) and pre-trained models used for depth estimation are subject to their respective research and experimental licenses. Model files are not bundled with this application; it utilizes a Bring Your Own Model (BYOM) framework where users download and install models individually under their own responsibility.',
            'lang-toggle': '日本語'
        }
    };

    const urlLang = new URLSearchParams(window.location.search).get('lang');
    let currentLang = (urlLang === 'ja' || urlLang === 'en')
        ? urlLang
        : (localStorage.getItem('preferred-lang') || 'ja');

    const updateContent = (lang) => {
        document.querySelectorAll('[data-i18n]').forEach(element => {
            const key = element.getAttribute('data-i18n');
            if (translations[lang][key]) {
                if (element.tagName === 'META') {
                    element.setAttribute('content', translations[lang][key]);
                } else {
                    element.innerHTML = translations[lang][key];
                }

                // Handle version badge
                if (key === 'hero-version') {
                    const versionText = translations[lang][key];
                    const dateMatch = versionText.match(/(\d{4})\.(\d{2})\.(\d{2})/);
                    if (dateMatch) {
                        const [_, year, month, day] = dateMatch;
                        const today = new Date();
                        // Use local date for comparison
                        const isToday = today.getFullYear() === parseInt(year) && 
                                        (today.getMonth() + 1) === parseInt(month) && 
                                        today.getDate() === parseInt(day);
                        
                        if (isToday) {
                            const badgeText = lang === 'ja' ? '本日更新！' : 'Updated Today!';
                            element.innerHTML = `${versionText} <span class="new-update-badge">${badgeText}</span>`;
                        }
                    }
                }
            }
        });
        
        // Update documentation link based on language
        document.querySelectorAll('[data-i18n="foot-doc"]').forEach(link => {
            link.href = lang === 'ja' ? 'docs.html' : 'docs_en.html';
        });

        // Update story note link based on language
        document.querySelectorAll('.btn-story').forEach(link => {
            link.href = lang === 'ja' 
                ? 'https://note.com/haeckel/n/nb026906c1fec' 
                : 'https://note.com/haeckel/n/nb026906c1fec?hl=en';
        });
        
        const langToggle = document.getElementById('lang-toggle');
        if (langToggle) {
            langToggle.textContent = translations[lang]['lang-toggle'];
        }
        
        document.documentElement.lang = lang;
        localStorage.setItem('preferred-lang', lang);
    };

    const langToggleBtn = document.getElementById('lang-toggle');
    if (langToggleBtn) {
        langToggleBtn.addEventListener('click', () => {
            currentLang = currentLang === 'ja' ? 'en' : 'ja';
            updateContent(currentLang);
        });
    }

    // Initialize content
    updateContent(currentLang);

    // Reveal elements on scroll
    const revealElements = document.querySelectorAll('.reveal');
    
    const revealOnScroll = () => {
        const windowHeight = window.innerHeight;
        const revealPoint = 150;
        
        revealElements.forEach(element => {
            const revealTop = element.getBoundingClientRect().top;
            
            if (revealTop < windowHeight - revealPoint) {
                element.classList.add('active');
            }
        });
    };
    
    window.addEventListener('scroll', revealOnScroll);
    revealOnScroll();
    
    // Smooth scrolling
    document.querySelectorAll('a[href^="#"]').forEach(anchor => {
        anchor.addEventListener('click', function (e) {
            e.preventDefault();
            const targetId = this.getAttribute('href');
            if (targetId === '#') return;
            const targetElement = document.querySelector(targetId);
            if (targetElement) {
                window.scrollTo({
                    top: targetElement.offsetTop - 80,
                    behavior: 'smooth'
                });
            }
        });
    });
    


    console.log('DepthStereo landing page active with dynamic CounterAPI support.');
});
