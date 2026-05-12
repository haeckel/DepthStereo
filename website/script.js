document.addEventListener('DOMContentLoaded', () => {
    // Translation Data
    const translations = {
        'ja': {
            'meta-desc': 'SplatStereo - 次世代 AI 3D 空間再構成 & 立体視動画制作ツール',
            'title': 'SplatStereo | 次世代 AI 3D 空間再構成',
            'nav-features': '機能',
            'nav-tech': 'テクノロジー',
            'nav-download': 'ダウンロード',
            'btn-get-beta': 'ベータ版を入手',
            'hero-title': '次元を超え、<br>空間を再構築する。',
            'hero-version': 'v5.12.1β (2026.05.12)',
            'hero-subtitle': 'SplatStereo は、1枚の画像からシネマティックな 3D 空間を生成し、高度なカメラワークと立体視での体験を可能にする macOS 専用アプリケーションです。',
            'about-desc': 'このアプリは、Apple社の1枚の写真から立体的な3Dシーンを高速に生成するAI技術である「<a href="https://apple.github.io/ml-sharp/" target="_blank" class="tech-link">ml-sharp (SHARP)</a>」(Sharp Monocular View Synthesis in Less Than a Second) がリリースされたことを期に作成したアプリで、最先端の3D表現技術である 3D Gaussian Splatting を、ステレオスコピック（立体視）で体験・編集・書き出しすることに特化したツールです。',
            'btn-try-free': '無料で試す',
            'feat-header-title': '研ぎ澄まされた機能',
            'feat-header-subtitle': 'AI とグラフィックス技術の結晶が、クリエイティビティを加速させます。',
            'feat-1-title': '1枚の画像から 3D 空間を',
            'feat-1-desc': 'CoreML を活用した独自の AI モデルにより、静止画から一瞬で高精細な 3D Gaussian Splatting モデルを生成します。',
            'feat-2-title': '没入感を極める立体視',
            'feat-2-desc': 'SBS、アナグリフ、インターレースなど、多彩なステレオモードに対応。空間の奥行きをダイレクトに体験できます。',
            'feat-3-title': 'プロフェッショナルなカメラワーク',
            'feat-3-desc': '直感的なキーフレームエディタで、複雑なカメラパス、ズーム、フォーカス、深度を自由に操り、動画として書き出せます。',
            'feat-4-title': 'シームレスなプロジェクト管理',
            'feat-4-desc': 'すべての設定、カメラパス、AI モデルを一つのプロジェクトファイルに保存。いつでも作業を再開し、一括変換も可能です。',
            'tech-header-title': 'Powered by State-of-the-Art Tech',
            'tech-header-subtitle': 'Appleの「SHARP」テクノロジーを核とし、Appleシリコンに最適化された至高のパフォーマンス。',
            'about-sharp-content': `<p>SplatStereo は、Appleの研究チームが開発した最先端AI技術「<a href="https://apple.github.io/ml-sharp/" target="_blank" class="tech-link">SHARP</a>」 (Sharp Monocular View Synthesis in Less Than a Second) を中核に据えています。1枚の静止画から一瞬で3D空間を構築し、100 FPSを超える滑らかな描画と正確な奥行き表現を実現します。</p>`,
            'upd-header-title': '更新履歴',
            'upd-header-subtitle': '安定性とパフォーマンスの向上のため、進化し続けます。',
            'upd-505b-1': 'High Precision Mode（高精度モード）を搭載。入力画像への補正により3D再構成の精度を向上。',
            'upd-505b-2': 'Circular Swing アニメーションの最大強度を 1.0 に制限し、表示の破綻を防止。',
            'upd-505b-3': 'ビデオ書き出しキャンセル時のビューワー状態（解像度等）の復元ロジックを修正。',
            'upd-504b-1': '1440x900 解像度（MacBook等）へのUI最適化。短縮ラベルにより視認性を向上。',
            'upd-504b-2': '高速カスタム・ツールチップ (0.2s) を導入。ポインターとの重なりも解消。',
            'upd-504b-3': 'ウィンドウのデフォルト・最小サイズ制約を追加し、小画面での表示切れを防止。',
            'upd-504b-4': '新規プロジェクト時に「モデルをロード中...」と誤表示される問題を修正。',
            'upd-503b-1': '空間の躍動感を高める新アニメーションスタイル「手持ちカメラ」および「円形スイング」を搭載。回転半径や方向の精密制御に対応。',
            'upd-503b-2': '「単体キーフレーム再生」機能を実装。個別のブックマークに対してアニメーション設定の即時プレビューが可能に。',
            'upd-503b-3': 'アニメーション同期エンジンを刷新。相対モーションオフセット方式により、複雑なキーフレーム間でも一貫した挙動を保証。',
            'upd-503b-4': 'インスペクターの動的状態管理を最適化。プレビュー停止後の編集モード復帰における堅牢性を大幅に向上。',
            'upd-502b-1': 'モデル読み込み・初期キャプチャ中のインスペクター操作制限を追加',
            'upd-502b-2': 'キーフレームの常時選択状態を保証（選択なしの状態を廃止）',
            'upd-502b-3': 'サイドバーへのバージョン番号およびプロジェクト保存状態の表示を追加',
            'upd-111b-1': '新しい「スイング」アニメーションのバリエーション追加（前景・背景の固定モード）',
            'upd-111b-2': '「Sync Focus & Pivot」機能の実装（注視点と回転ピボットの同期）',
            'upd-111b-3': 'フォーカスオフセットの「キャプチャ」機能追加',
            'upd-111b-4': 'コマ落とし設定のプレビュー時における反映精度の向上',
            'upd-111b-5': 'アニメーション設定におけるスライダー値の同期バグを修正。円形スイング（Circular Swing）などのモーション調整と、UIでのスライダー表示のミスマッチを全面的に解消しました。',
            'upd-112b-1': 'キーフレーム設定における「動画スタイル：手持ちカメラ」を動画スタイルから除外し、個別にON/OFFおよび詳細設定（手振れ速度・手振れの大きさ）可能な独立した機能へと変更しました。',
            'upd-110b-1': 'GPU レンダリングの安定性向上（システムフリーズの防止）',
            'upd-110b-2': 'キーフレーム編集 UI の改善（ビデオスタイルの個別設定化）',
            'upd-110b-3': 'プレビュー停止ショートカットの追加（Command + .）',
            'upd-110b-4': 'レンダリング・デッドロックの解消とメモリ管理の厳格化',
            'upd-108b-1': 'ステレオスコピック境界線の太さをアスペクト比に依存しない絶対値に固定',
            'upd-107b-1': 'ステレオスコピック表示の外枠境界線（Outer Stereo Borders）を追加',
            'upd-107b-2': 'プロジェクト設定（アスペクト比、立体視モード）の保存・復元に対応',
            'upd-107b-3': 'デフォルトの立体視モードを「グレースケール・アナグリフ」に変更',
            'upd-107b-4': 'キーフレームの「静止時間」および「コマ落とし」設定の反映精度を向上',
            'upd-107b-5': '初期キーフレーム生成時の重複および黒画面の発生を防止',
            'upd-107b-6': '深度マップレンダリングの安定性向上（Metalバリデーションの修正）',
            'upd-106b-1': 'キーフレームのサムネイル生成時の安定性向上（黒画面キャプチャの修正）',
            'upd-106b-2': 'インスペクターのナビゲーションを相互排他的なデザインに刷新',
            'upd-106b-3': 'ツールバーのアイコン色を各セクションのアクセントカラーと同期',
            'upd-106b-4': 'サイドバーのスクロール動作と展開ロジックの堅牢化',
            'upd-105b-1': '大容量モデルのロード最適化（非同期読込によるフリーズ防止）',
            'upd-105b-2': 'シーンロード時の安定性改善（ロード直後に画面が真っ暗になる競合の修正）',
            'upd-105b-3': 'ビューワーへのモデル注入プロセスの堅牢性向上',
            'upd-105b-4': 'アプリケーションアイコンを刷新（視認性の向上）',
            'upd-104b-1': 'Undo/Redo機能の安定化および全パラメータへの対応',
            'upd-104b-2': 'GPUメモリ最適化（HydraRenderingServiceの肥大化防止）',
            'upd-104b-3': 'アプリ終了時およびプロジェクト切替時のクリーンアップ処理の改善',
            'dl-title': '体験を、今すぐ。',
            'dl-subtitle': 'SplatStereo v5.12.1β は現在パブリックテスト中です。（最終更新: 2026年5月12日）',
            'btn-download': 'SplatStereo をダウンロード',
            'dl-support': 'Supported on macOS 13.0+ (Apple Silicon Recommended)',
            'foot-doc': '公式ドキュメント',
            'foot-privacy': 'プライバシーポリシー',
            'foot-credits': '謝辞',
            'lang-toggle': 'English',
            'dl-security': `<h3>インストール後の初回起動について</h3><div class="security-steps"><p>SplatStereo β版は現在開発中のため、Appleによる公証（Notarization）をスキップして配布しています。初回起動時にはmacOSのセキュリティ機能（Gatekeeper）により実行が制限されるため、以下のいずれかの手順で起動を行ってください。</p><h4>手順A：コンテキストメニューから開く（推奨）</h4><ol><li><strong>アプリの移動</strong><br>ダウンロードした <code>SplatStereo.app</code> を「アプリケーション」フォルダへ移動します。</li><li><strong>右クリックで実行</strong><br>アプリを通常のダブルクリックではなく、<strong>[右クリック（または Control + クリック）]</strong> し、メニューから <strong>[開く]</strong> を選択します。</li><li><strong>起動の承認</strong><br>「開発元を確認できませんが、開いてもよろしいですか？」というダイアログが表示されたら、<strong>[開く]</strong> をクリックしてください。</li></ol><h4>手順B：システム設定から許可する</h4><p>手順Aで「開く」が表示されない場合は、以下の操作を行ってください。</p><ol><li><code>SplatStereo.app</code> を一度ダブルクリックし、警告が表示されたら <strong>[キャンセル]</strong> で閉じます。</li><li><strong>[システム設定] &gt; [プライバシーとセキュリティ]</strong> を開きます。</li><li>セキュリティのセクションにある <strong>「"SplatStereo.app"は開発元を確認できないためブロックされました」</strong> という表示を確認し、<strong>[そのまま開く]</strong> をクリックします。</li></ol><h4>最終手段：ターミータルで属性を削除する（xattrコマンド）</h4><p>上記の方法でも起動できない場合、macOSがファイルに付与した「隔離属性（Quarantine）」をコマンドで直接削除することで解決できます。</p><ol><li>ターミナル.app（アプリケーション ＞ ユーティリティ内）を起動します。</li><li>以下のコマンドを入力し、最後に半角スペースを入れます（まだ Enter は押さないでください）。<br><code>sudo xattr -dr com.apple.quarantine </code></li><li>アプリケーションフォルダにある <code>SplatStereo.app</code> を、ターミナルのウィンドウ内へドラッグ＆ドロップします。パスが自動入力されます。</li><li>Enterキー を押し、Macのログインパスワードを入力します（入力中の文字は画面に表示されませんが、そのまま打ち込んで確定してください）。</li></ol><p>実行例：<br><code>sudo xattr -dr com.apple.quarantine /Applications/SplatStereo.app</code></p><p>以上の操作により、以降は通常のダブルクリックで起動できるようになります。</div>`
        },
        'en': {
            'meta-desc': 'SplatStereo - Next-Gen AI 3D Spatial Reconstruction & Stereoscopic Video Production Tool',
            'title': 'SplatStereo | Next-Gen AI 3D Spatial Reconstruction',
            'nav-features': 'Features',
            'nav-tech': 'Technology',
            'nav-download': 'Download',
            'btn-get-beta': 'Get Beta',
            'hero-title': 'Beyond Dimensions,<br>Reconstruct Space.',
            'hero-version': 'v5.12.1β (2026.05.12)',
            'hero-subtitle': 'SplatStereo is a macOS-exclusive application that generates cinematic 3D spaces from a single image, enabling advanced camera work and stereoscopic experiences.',
            'about-desc': 'Developed following the release of Apple\'s "<a href="https://apple.github.io/ml-sharp/" target="_blank" class="tech-link">ml-sharp (SHARP)</a>" (Sharp Monocular View Synthesis in Less Than a Second), an AI technology that rapidly generates 3D scenes from a single photograph, SplatStereo is a specialized tool for experiencing, editing, and exporting state-of-the-art 3D Gaussian Splatting in stereoscopic view.',
            'btn-try-free': 'Try for Free',
            'feat-header-title': 'Refined Features',
            'feat-header-subtitle': 'The fusion of AI and graphics technology accelerates your creativity.',
            'feat-1-title': '3D Spaces from a Single Image',
            'feat-1-desc': 'Generate high-definition 3D Gaussian Splatting models from stills in seconds using our proprietary CoreML-powered AI model.',
            'feat-2-title': 'Immersive Stereoscopic Vision',
            'feat-2-desc': 'Supports various stereo modes including SBS, Anaglyph, and Interlaced. Experience spatial depth directly.',
            'feat-3-title': 'Professional Camera Work',
            'feat-3-desc': 'Freely control complex camera paths, zoom, focus, and depth with an intuitive keyframe editor and export them as videos.',
            'feat-4-title': 'Seamless Project Management',
            'feat-4-desc': 'Save all settings, camera paths, and AI models in a single project file. Resume work anytime and batch convert with ease.',
            'tech-header-title': 'Powered by State-of-the-Art Tech',
            'tech-header-subtitle': 'Optimized for Apple Silicon, centered around Apple Research\'s "SHARP" technology.',
            'about-sharp-content': `<p>SplatStereo is built upon the cutting-edge "<a href="https://apple.github.io/ml-sharp/" target="_blank" class="tech-link">SHARP</a>" (Sharp Monocular View Synthesis in Less Than a Second) technology. It enables instant 3D reconstruction from a single photo with 100+ FPS rendering and precise metric depth.</p>`,
            'upd-header-title': 'What\'s New',
            'upd-header-subtitle': 'Continuous evolution for stability and performance.',
            'upd-505b-1': 'Introduced "High Precision Mode" to improve 3D reconstruction accuracy through input image adjustment.',
            'upd-505b-2': 'Capped "Circular Swing" animation magnitude at 1.0 to prevent visual artifacts.',
            'upd-505b-3': 'Fixed viewer state restoration logic (resolution, etc.) when cancelling video exports.',
            'upd-504b-1': 'UI optimization for 1440x900 resolution (MacBook, etc.) with shortened labels for better visibility.',
            'upd-504b-2': 'Introduced high-speed custom tooltips (0.2s) with optimized pointer offset.',
            'upd-504b-3': 'Added default/minimum window size constraints to prevent overflow on small screens.',
            'upd-504b-4': 'Fixed an issue where "Loading model..." was displayed incorrectly on new projects.',
            'upd-503b-1': 'Introduced "Handheld" and "Circular Swing" animation styles with precise control over radius and rotational direction.',
            'upd-503b-2': 'Implemented "Single Keyframe Playback," enabling instantaneous preview of animation parameters for individual bookmarks.',
            'upd-503b-3': 'Re-engineered the animation sync engine with relative motion offsets to ensure consistent behavior across complex keyframe sequences.',
            'upd-503b-4': 'Optimized inspector state management, significantly improving robustness when resuming edit mode after previewing.',
            'upd-502b-1': 'Restricted inspector interaction during model loading and initial capture.',
            'upd-502b-2': 'Ensured persistent keyframe selection (Removed "no selection" state).',
            'upd-502b-3': 'Added version number and project dirty state indicator to the sidebar.',
            'upd-111b-1': 'Added new "Swing" animation variations (Foreground/Background stationary modes).',
            'upd-111b-2': 'Implemented "Sync Focus & Pivot" feature for stereoscopic visualization.',
            'upd-111b-3': 'Added "Capture Focal Point" functionality for Focal Offset sliders.',
            'upd-111b-4': 'Improved precision of "Frame Drop" effect during preview playback.',
            'upd-111b-5': 'Fixed slider synchronization bugs in animation settings, fully resolving mismatches between motion adjustments (e.g. Circular Swing) and UI slider displays.',
            'upd-112b-1': 'Removed "Handheld Camera" from the video preset styles and turned it into an independent toggle with detailed controls (shake speed and amount) per keyframe.',
            'upd-110b-1': 'Improved GPU rendering stability (prevented system freezes).',
            'upd-108b-1': 'Fixed stereoscopic border thickness to absolute pixel values, independent of aspect ratio.',
            'upd-107b-1': 'Added outer stereo borders for enhanced stereoscopic visualization.',
            'upd-107b-2': 'Enabled persistence of project display settings (Aspect Ratio, Stereo Mode).',
            'upd-107b-3': 'Set "Gray Anaglyph" as the default stereoscopic mode.',
            'upd-107b-4': 'Improved precision of "Wait Time" and "Frame Drop" effects during playback.',
            'upd-107b-5': 'Prevented duplicate keyframe creation and black thumbnail issues.',
            'upd-107b-6': 'Fixed Metal validation errors in depth map rendering for better stability.',
            'upd-106b-1': 'Fixed initial keyframe thumbnail rendering (Resolved black frame issue).',
            'upd-106b-2': 'Simplified inspector navigation to a mutually exclusive tab system.',
            'upd-106b-3': 'Synchronized toolbar icon colors with inspector section accents.',
            'upd-106b-4': 'Stabilized sidebar scrolling and expansion synchronization logic.',
            'upd-105b-1': 'Optimized large model loading (Async backend to prevent UI freezing).',
            'upd-105b-2': 'Improved scene loading stability (Fixed race conditions causing blank screens).',
            'upd-105b-3': 'Enhanced robustness of the model injection process into the 3D viewer.',
            'upd-105b-4': 'Refreshed application icon for better visibility.',
            'upd-104b-1': 'Undo/Redo stability fixes and full parameter support.',
            'upd-104b-2': 'GPU memory optimization for long-term stability.',
            'upd-104b-3': 'Improved app termination and project switching cleanup.',
            'dl-title': 'Experience it, Right Now.',
            'dl-subtitle': 'SplatStereo v5.12.1β is currently in public testing. (Last Update: May 12, 2026)',
            'btn-download': 'Download SplatStereo',
            'dl-support': 'Supported on macOS 13.0+ (Apple Silicon Recommended)',
            'foot-doc': 'Documentation',
            'foot-privacy': 'Privacy Policy',
            'foot-credits': 'Acknowledgments',
            'lang-toggle': '日本語',
            'about-sharp-content': `<h3>About ml-sharp (SHARP) Technology</h3><p>At its core, SplatStereo utilizes the cutting-edge AI technology "<a href="https://apple.github.io/ml-sharp/" target="_blank" class="tech-link">SHARP</a>" (Sharp Monocular View Synthesis in Less Than a Second) developed by Apple Research.</p><div class="sharp-features"><ul><li><strong>Ultra-Fast Generation</strong>: Reconstructs a full 3D scene from a single photograph in less than a second using instantaneous neural network inference.</li><li><strong>Real-Time Rendering</strong>: The resulting 3D Gaussian Splatting models can be rendered at over 100 FPS on standard GPUs with photorealistic quality.</li><li><strong>Metric Accuracy</strong>: Maintains absolute metric scale, supporting authentic depth experiences and precise camera movements.</li><li><strong>Next-Gen Generalization</strong>: Leverages robust zero-shot learning to deliver consistent, high-quality reconstruction across any scene.</li></ul></div>`,
            'dl-security': `<h3>About First-time Launch Security</h3><div class="security-steps"><p>SplatStereo β is currently in development and is distributed without Apple Notarization. As a result, macOS security (Gatekeeper) may restrict its execution on the first launch. Please follow one of the procedures below to open the app.</p><h4>Procedure A: Open from Context Menu (Recommended)</h4><ol><li><strong>Move the App</strong><br>Move the downloaded <code>SplatStereo.app</code> to your "Applications" folder.</li><li><strong>Execute with Right-Click</strong><br>Instead of a normal double-click, <strong>[Right-Click (or Control + Click)]</strong> the app and select <strong>[Open]</strong> from the menu.</li><li><strong>Approve Launch</strong><br>When the dialog "macOS cannot verify the developer of SplatStereo.app. Are you sure you want to open it?" appears, click <strong>[Open]</strong>.</li></ol><h4>Procedure B: Allow from System Settings</h4><p>If the "Open" option does not appear in Procedure A, follow these steps:</p><ol><li>Double-click <code>SplatStereo.app</code> once, and when the warning appears, click <strong>[Cancel]</strong> to close it.</li><li>Open <strong>[System Settings] &gt; [Privacy & Security]</strong>.</li><li>Look for the message <strong>"SplatStereo.app" was blocked from use because it is not from an identified developer</strong> in the Security section, and click <strong>[Open Anyway]</strong>.</li></ol><h4>Final Resort: Remove Attribute via Terminal (xattr command)</h4><p>If the above methods still don't work, you can resolve the issue by manually removing the "Quarantine" attribute that macOS attaches to the file.</p><ol><li>Launch Terminal.app (located in Applications &gt; Utilities).</li><li>Type the following command followed by a space (do not press Enter yet):<br><code>sudo xattr -dr com.apple.quarantine </code></li><li>Drag and drop <code>SplatStereo.app</code> from the Applications folder into the Terminal window. The path will be automatically entered.</li><li>Press Enter and enter your Mac login password (characters will not be shown as you type).</li></ol><p>Example:<br><code>sudo xattr -dr com.apple.quarantine /Applications/SplatStereo.app</code></p><p>After these steps, you will be able to launch the app normally by double-clicking.</div>`
        }
    };

    let currentLang = localStorage.getItem('preferred-lang') || 'ja';

    const updateContent = (lang) => {
        document.querySelectorAll('[data-i18n]').forEach(element => {
            const key = element.getAttribute('data-i18n');
            if (translations[lang][key]) {
                if (element.tagName === 'META') {
                    element.setAttribute('content', translations[lang][key]);
                } else {
                    element.innerHTML = translations[lang][key];
                }
            }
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
    


    console.log('SplatStereo landing page active with dynamic CounterAPI support.');
});
