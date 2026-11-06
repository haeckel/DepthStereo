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
            'hero-version': 'v0.0.2 (2026.11.07)',
            'hero-subtitle': 'DepthStereo は、1枚の2D写真から先端AIが高精度な奥行きを自動解析し、無劣化2.5D立体視・スイング視差・Apple Vision Pro空間ビデオを生成する macOS 専用アプリケーションです。',
            'about-desc': 'DepthStereo は、最先端の単眼深度推定AI技術（Apple Depth Pro / Depth Anything V2）を活用し、元写真の解像度とディテールを100%無劣化で保ったまま高品質な立体視（ステレオスコピック）と空間ビデオ（MV-HEVC）を制作・鑑賞することに特化した、macOS専用のクリエイティブスタジオです。',
            'btn-try-free': '無料で試す',
            'story-badge': 'Development Story',
            'story-title': 'AIと二人三脚で挑んだ、<br>奇妙で愛おしい開発の裏側。',
            'story-description': 'Macアプリ「DepthStereo」をAI任せの「バイブコーディング」で開発した結果、作者の身に何が起きたのか？ ドタバタな更新履歴の裏に隠された、AIとの対話と情熱が織りなす開発エピソードをお届けします。',
            'story-btn-text': '開発ストーリーを読む (note)',
            'feat-header-title': '研ぎ澄まされた機能',
            'feat-header-subtitle': 'AI とグラフィックス技術の結晶が、クリエイティビティを加速させます。',
            'feat-1-title': '1枚の写真から無劣化2.5D空間へ',
            'feat-1-desc': 'Apple Depth Pro (最大1536px) および Depth Anything V2 により、元写真の解像度を1ピクセルも損なうことなく高精細な立体空間を瞬時に立ち上げます。',
            'feat-2-title': '没入感を極める立体視',
            'feat-2-desc': '裸眼で自然な立体感を感じられるスイング（ウォブル）をはじめ、Side-by-Side、アナグリフに対応。パーシバル快適帯に準拠した安全設計。',
            'feat-3-title': 'シネマティックなカメラワーク',
            'feat-3-desc': '直感的なタイムラインキーフレームで動きをデザイン。Apple Vision Pro対応の空間ビデオ (MV-HEVC) や4Kステレオ動画として直接書き出し。',
            'feat-4-title': '新プロジェクト形式 .dstereo',
            'feat-4-desc': '深度パラメータ、カメラパス、視差設定を新形式「.dstereo」に非破壊保存。FinderサムネイルやQuick Lookにも完全対応。',
            'tech-header-title': 'Powered by State-of-the-Art Tech',
            'tech-header-subtitle': 'Apple Depth Pro と Metal レンダリング技術を核とし、Appleシリコンに最適化された至高のパフォーマンス。',
            'about-sharp-content': `<p>DepthStereo は、Apple ML Research が開発した「<a href="https://apple.github.io/ml-depth-pro/" target="_blank" class="tech-link">Apple Depth Pro</a>」および「<a href="https://github.com/DepthAnything/Depth-Anything-V2" target="_blank" class="tech-link">Depth Anything V2</a>」に対応しています。最大 1536×1536 の超高精細深度メッシュをリアルタイムに生成し、MetalKit による 60fps+ の極めて滑らかな立体視描画を実現します。<br><span style="font-size: 0.9rem; color: #10b981; display: block; margin-top: 10px;">※本アプリは推論完了と同時にモデルメモリを100%自動解放する安心設計を採用しており、アプリ本体の動作を常に軽量に保ちます。</span></p>`,
            'upd-header-title': '更新履歴',
            'upd-header-subtitle': '安定性とパフォーマンスの向上のため、進化し続けます。',
            'upd-002-1': '【DepthStereo 0.0.2 アップデート】真の2層LDI（Layered Depth Image）エッジ保護パイプラインを実装。前景RGBAとクリーンプレート完全背景の自動分離・合成に対応。',
            'upd-002-2': 'Metalシェーダーにおける「再投影一貫性チェック（Reprojection Consistency Check）」により、オクルージョン境界のテクスチャ引き伸ばし（Streaking）を根本根絶。',
            'upd-002-3': 'マルチスケール Push-Pull Inpainting の高品質バイリニア補間化により、拡大表示時の背景ブロックモザイクを解消。',
            'upd-002-4': 'ズーム拡大時の深度レイマーチングを最適化し、等高線段差・モアレのない滑らかな立体視描画を実現。',
            'upd-001-1': '【DepthStereo 0.0.1 正式リリース】2D写真の直接ドロップによる高精度AI 2.5D立体視・空間ビデオ制作スタジオへのフルリブランディング。',
            'upd-001-2': 'デュアル深度エンジン統合：最大1536px超高精細の「Apple Depth Pro」と、高速・軽量な「Depth Anything V2」をGUIからワンクリックで切り替えて推論可能。',
            'upd-001-3': '新プロジェクト形式「.dstereo」完全対応：全設定を非破壊で保存し、Finderでの専用立体視バッジ付きカスタムサムネイルとQuick Lookプレビューに対応。',
            'upd-001-4': 'Apple Vision Pro空間ビデオ（MV-HEVC）および4K Side-by-Side動画・スイング立体動画・深度付きポートレートHEIC写真の直接書き出しに対応。',
            'dl-title': '体験を、今すぐ。',
            'dl-subtitle': 'DepthStereo v0.0.2 がリリースされました。',
            'btn-download': 'DepthStereo をダウンロード',
            'dl-support': 'Supported on macOS 14.0+ (Apple Silicon Required)',
            'foot-doc': 'オンラインマニュアル',
            'foot-privacy': 'プライバシーポリシー',
            'foot-credits': '謝辞',
            'foot-instagram': 'Instagram',
            'disclaimer-title': '免責事項 / ライセンスに関するご注意',
            'disclaimer-content': '本アプリケーション（DepthStereo）は、個人の実験的開発プロジェクトであり、いかなる商業的活動も行っておらず、将来的な商用化も意図していません。本アプリで使用される AI 技術（Apple Depth Pro、Depth Anything V2 等）およびそのモデルファイルは、各提供元の研究・実験目的ライセンスに準拠しています。アプリ内にモデルのバイナリや重みデータ（Weights）は同梱されておらず、ユーザー自身でダウンロードしてご利用いただく「Bring Your Own Model (BYOM)」方式を採用しています。',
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
            'hero-version': 'v0.0.2 (2026.11.07)',
            'hero-subtitle': 'DepthStereo transforms standard 2D photos into high-fidelity stereoscopic 3D scenes, Wigglegram swings, and Apple Vision Pro Spatial Videos using advanced AI monocular depth estimation.',
            'about-desc': 'DepthStereo harnesses cutting-edge AI depth models (Apple Depth Pro & Depth Anything V2) to craft pristine stereoscopic 3D and immersive Spatial Video (MV-HEVC) while preserving 100% of original photo clarity and resolution.',
            'btn-try-free': 'Try for Free',
            'story-badge': 'Development Story',
            'story-title': 'Behind the Scenes of Building DepthStereo with AI.',
            'story-description': 'How an AI-driven development journey produced DepthStereo. An authentic look into conversations, iterations, and passion that built this stereoscopic tool.',
            'story-btn-text': 'Read Story (note)',
            'feat-header-title': 'Refined Features',
            'feat-header-subtitle': 'Where AI depth meets native Metal graphics performance.',
            'feat-1-title': 'Single Photo to Pristine 2.5D',
            'feat-1-desc': 'Apple Depth Pro (up to 1536px) and Depth Anything V2 construct pixel-accurate 3D surface meshes without sacrificing a single pixel of original image sharpness.',
            'feat-2-title': 'Immersive Stereo Views',
            'feat-2-desc': 'Enjoy naked-eye 3D with Wigglegram Swing, or view with Side-by-Side and Anaglyph modes with scientific Percival comfort zone monitoring.',
            'feat-3-title': 'Cinematic Camera Direction',
            'feat-3-desc': 'Design fluid camera motion paths along the timeline, and render directly to Apple Vision Pro Spatial Video (MV-HEVC) or 4K stereo video.',
            'feat-4-title': 'Unified .dstereo Project',
            'feat-4-desc': 'All parameters, camera paths, and depth calibrations are non-destructively preserved in .dstereo with custom Finder thumbnails.',
            'tech-header-title': 'Powered by State-of-the-Art Tech',
            'tech-header-subtitle': 'Powered by Apple Depth Pro and hardware-accelerated Metal rendering on Apple Silicon.',
            'about-sharp-content': `<p>DepthStereo supports the world-class <a href="https://apple.github.io/ml-depth-pro/" target="_blank" class="tech-link">Apple Depth Pro</a> and <a href="https://github.com/DepthAnything/Depth-Anything-V2" target="_blank" class="tech-link">Depth Anything V2</a>. It constructs up to 1536px ultra-high-resolution surface meshes in real-time, rendered smoothly at 60fps+ with Apple Silicon Metal.<br><span style="font-size: 0.9rem; color: #10b981; display: block; margin-top: 10px;">*Inference automatically returns 100% of memory to macOS upon completion, ensuring your Mac remains fast and responsive.</span></p>`,
            'upd-header-title': 'Changelog',
            'upd-header-subtitle': 'Continuous evolution for peak stability and performance.',
            'upd-002-1': '[DepthStereo 0.0.2 Update] Implemented true 2-layer LDI (Layered Depth Image) edge protection pipeline with automatic foreground RGBA and clean-plate background separation.',
            'upd-002-2': 'Reprojection consistency check in MSL shader completely eliminates occlusion edge streaking and artifact ghosting.',
            'upd-002-3': 'High-quality bilinear interpolation in multi-scale Push-Pull Inpainting eliminates background block artifacts under extreme zoom.',
            'upd-002-4': 'Optimized depth ray-marching to eliminate contour banding and moire patterns during high zoom magnification.',
            'upd-001-1': '[DepthStereo 0.0.1 Official Release] Rebranded and re-engineered as an AI-powered 2.5D stereoscopic and spatial video creation studio.',
            'upd-001-2': 'Dual Depth Engine: Switch between ultra-HD Apple Depth Pro (1536px) and fast Depth Anything V2 with a single click.',
            'upd-001-3': 'Native .dstereo Project Format: Non-destructive saves with custom Finder thumbnails and Quick Look integration.',
            'upd-001-4': 'Direct export support for Apple Vision Pro Spatial Video (MV-HEVC), 4K Side-by-Side, Wigglegram swings, and Portrait HEIC photos.',
            'dl-title': 'Experience it, Right Now.',
            'dl-subtitle': 'DepthStereo v0.0.2 has been released.',
            'btn-download': 'Download DepthStereo',
            'dl-support': 'Supported on macOS 14.0+ (Apple Silicon Required)',
            'foot-doc': 'Online Manual',
            'foot-privacy': 'Privacy Policy',
            'foot-credits': 'Acknowledgments',
            'foot-instagram': 'Instagram',
            'disclaimer-title': 'Disclaimer & Licensing Note',
            'disclaimer-content': 'DepthStereo is a personal, experimental project. It is strictly non-commercial and is not intended for any commercial activities. The AI technologies (Apple Depth Pro, Depth Anything V2, etc.) and pre-trained models used for depth estimation are subject to their respective research and experimental licenses. Model files are not bundled with this application; it utilizes a Bring Your Own Model (BYOM) framework where users download and install models individually under their own responsibility.',
            'lang-toggle': '日本語'
        }
    };

    let currentLang = localStorage.getItem('preferred-lang') || 'ja';
    let isOlderUpdatesOpen = false;

    const updateToggleBtnText = (lang) => {
        const key = isOlderUpdatesOpen ? 'upd-hide-older' : 'upd-show-older';
        const text = translations[lang] && translations[lang][key] 
            ? translations[lang][key] 
            : (isOlderUpdatesOpen ? '過去の更新履歴を閉じる' : '過去の更新履歴を表示する (v1.x)');
        document.querySelectorAll('.toggle-older-text').forEach(el => {
            el.textContent = text;
        });
    };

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
        
        // Update story link based on language
        document.querySelectorAll('.btn-story').forEach(link => {
            link.href = lang === 'ja' ? 'https://note.com/haeckel/n/na40e7c213262?sub_rt=share_sb' : 'https://note.com/haeckel/n/na40e7c213262?hl=en';
        });
        
        const langToggle = document.getElementById('lang-toggle');
        if (langToggle) {
            langToggle.textContent = translations[lang]['lang-toggle'];
        }
        
        document.documentElement.lang = lang;
        localStorage.setItem('preferred-lang', lang);
        updateToggleBtnText(lang);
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
    


    // Toggle older updates (v1.x)
    const toggleOlderBtn = document.getElementById('toggleOlderUpdatesBtn');
    const toggleOlderBtnBottom = document.getElementById('toggleOlderUpdatesBottomBtn');
    const olderUpdates = document.getElementById('olderUpdates');

    const toggleOlderUpdates = () => {
        if (!olderUpdates) return;
        isOlderUpdatesOpen = !isOlderUpdatesOpen;
        if (isOlderUpdatesOpen) {
            olderUpdates.style.display = 'block';
            olderUpdates.classList.add('open');
            toggleOlderBtn?.classList.add('open');
            toggleOlderBtn?.setAttribute('aria-expanded', 'true');
            toggleOlderBtnBottom?.classList.add('open');
            toggleOlderBtnBottom?.setAttribute('aria-expanded', 'true');
        } else {
            olderUpdates.style.display = 'none';
            olderUpdates.classList.remove('open');
            toggleOlderBtn?.classList.remove('open');
            toggleOlderBtn?.setAttribute('aria-expanded', 'false');
            toggleOlderBtnBottom?.classList.remove('open');
            toggleOlderBtnBottom?.setAttribute('aria-expanded', 'false');
            // 閉じた際にトグルボタン位置へスムーズにスクロール
            if (toggleOlderBtn) {
                const rect = toggleOlderBtn.getBoundingClientRect();
                if (rect.top < 0 || rect.bottom > window.innerHeight) {
                    toggleOlderBtn.scrollIntoView({ behavior: 'smooth', block: 'center' });
                }
            }
        }
        updateToggleBtnText(currentLang);
    };

    if (toggleOlderBtn) {
        toggleOlderBtn.addEventListener('click', toggleOlderUpdates);
    }
    if (toggleOlderBtnBottom) {
        toggleOlderBtnBottom.addEventListener('click', toggleOlderUpdates);
    }

    console.log('DepthStereo landing page active with dynamic CounterAPI support.');
});
