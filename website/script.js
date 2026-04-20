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
            'hero-subtitle': 'SplatStereo は、1枚の画像からシネマティックな 3D 空間を生成し、高度なカメラワークと立体視での体験を可能にする macOS 専用アプリケーションです。',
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
            'upd-header-title': '更新履歴',
            'upd-header-subtitle': '安定性とパフォーマンスの向上のため、進化し続けます。',
            'upd-104b-1': 'Undo/Redo機能の安定化および全パラメータへの対応',
            'upd-104b-2': 'GPUメモリ最適化（HydraRenderingServiceの肥大化防止）',
            'upd-104b-3': 'アプリ終了時およびプロジェクト切替時のクリーンアップ処理の改善',
            'dl-title': '体験を、今すぐ。',
            'dl-subtitle': 'SplatStereo v1.0.4β は現在パブリックテスト中です。（最終更新: 2026年4月20日）',
            'btn-download': 'SplatStereo をダウンロード',

            'dl-support': 'Supported on macOS 13.0+ (Apple Silicon Recommended)',
            'foot-doc': '公式ドキュメント',
            'foot-privacy': 'プライバシーポリシー',
            'foot-credits': '謝辞',
            'lang-toggle': 'English',
            'dl-security': `<h3>インストール後の初回起動について</h3><div class="security-steps"><p>SplatStereo β版は現在開発中のため、Appleによる公証（Notarization）をスキップして配布しています。初回起動時にはmacOSのセキュリティ機能（Gatekeeper）により実行が制限されるため、以下のいずれかの手順で起動を行ってください。</p><h4>手順A：コンテキストメニューから開く（推奨）</h4><ol><li><strong>アプリの移動</strong><br>ダウンロードした <code>SplatStereo.app</code> を「アプリケーション」フォルダへ移動します。</li><li><strong>右クリックで実行</strong><br>アプリを通常のダブルクリックではなく、<strong>[右クリック（または Control + クリック）]</strong> し、メニューから <strong>[開く]</strong> を選択します。</li><li><strong>起動の承認</strong><br>「開発元を確認できませんが、開いてもよろしいですか？」というダイアログが表示されたら、<strong>[開く]</strong> をクリックしてください。</li></ol><h4>手順B：システム設定から許可する</h4><p>手順Aで「開く」が表示されない場合は、以下の操作を行ってください。</p><ol><li><code>SplatStereo.app</code> を一度ダブルクリックし、警告が表示されたら <strong>[キャンセル]</strong> で閉じます。</li><li><strong>[システム設定] &gt; [プライバシーとセキュリティ]</strong> を開きます。</li><li>セキュリティのセクションにある <strong>「"SplatStereo.app"は開発元を確認できないためブロックされました」</strong> という表示を確認し、<strong>[そのまま開く]</strong> をクリックします。</li></ol><h4>最終手段：ターミナルで属性を削除する（xattrコマンド）</h4><p>上記の方法でも起動できない場合、macOSがファイルに付与した「隔離属性（Quarantine）」をコマンドで直接削除することで解決できます。</p><ol><li>ターミナル.app（アプリケーション ＞ ユーティリティ内）を起動します。</li><li>以下のコマンドを入力し、最後に半角スペースを入れます（まだ Enter は押さないでください）。<br><code>sudo xattr -dr com.apple.quarantine </code></li><li>アプリケーションフォルダにある <code>SplatStereo.app</code> を、ターミナルのウィンドウ内へドラッグ＆ドロップします。パスが自動入力されます。</li><li>Enterキー を押し、Macのログインパスワードを入力します（入力中の文字は画面に表示されませんが、そのまま打ち込んで確定してください）。</li></ol><p>実行例：<br><code>sudo xattr -dr com.apple.quarantine /Applications/SplatStereo.app</code></p><p>以上の操作により、以降は通常のダブルクリックで起動できるようになります。</div>`
        },
        'en': {
            'meta-desc': 'SplatStereo - Next-Gen AI 3D Spatial Reconstruction & Stereoscopic Video Production Tool',
            'title': 'SplatStereo | Next-Gen AI 3D Spatial Reconstruction',
            'nav-features': 'Features',
            'nav-tech': 'Technology',
            'nav-download': 'Download',
            'btn-get-beta': 'Get Beta',
            'hero-title': 'Beyond Dimensions,<br>Reconstruct Space.',
            'hero-subtitle': 'SplatStereo is a macOS-exclusive application that generates cinematic 3D spaces from a single image, enabling advanced camera work and stereoscopic experiences.',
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
            'upd-header-title': 'What\'s New',
            'upd-header-subtitle': 'Continuous evolution for stability and performance.',
            'upd-104b-1': 'Undo/Redo stability fixes and full parameter support.',
            'upd-104b-2': 'GPU memory optimization for long-term stability.',
            'upd-104b-3': 'Improved app termination and project switching cleanup.',
            'dl-title': 'Experience it, Right Now.',
            'dl-subtitle': 'SplatStereo v1.0.4β is currently in public testing. (Last Update: April 20, 2026)',
            'btn-download': 'Download SplatStereo',

            'dl-support': 'Supported on macOS 13.0+ (Apple Silicon Recommended)',
            'foot-doc': 'Documentation',
            'foot-privacy': 'Privacy Policy',
            'foot-credits': 'Acknowledgments',
            'lang-toggle': '日本語',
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
