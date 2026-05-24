# **AppleのiOS/macOSエコシステムにおけるポートレート写真生成技術および深度データハンドリングに関する詳細技術調査レポート**

## **1\. 深度データの取得メカニズムとデータ構造**

Appleのハードウェアエコシステムにおける深度データの取得メカニズムは、カメラハードウェアの物理的な進化に伴い、複数のアプローチが混在している。開発者は、取得されたデータが物理的にどのように生成され、ソフトウェア上でどのようなデータ構造として表現されるかを正確に理解し、それらを適切にハンドリングする必要がある。

### **1.1. 深度情報の生成プロセス（Disparity vs Depth）**

深度情報の生成手法は、搭載されるセンサーアーキテクチャの物理的特性により「Disparity（視差）」と「Absolute Depth（絶対深度）」の2種類に大別される 1。これらのデータは、その性質と算出される単位が根本的に異なる。

* **デュアルカメラによるDisparity（視差）の算出プロセスと数学的背景** デュアルカメラシステム（広角レンズと望遠レンズ、あるいは超広角レンズの組み合わせ）では、2つのカメラで同時に撮影された画像間のピクセルズレ（ステレオマッチング）に基づき、エピポーラ幾何学を用いて視差マップを生成する。この視差データの単位は 1/meters（メートルの逆数）で表現される。これは、視差（ピクセルのシフト量）と被写体までの距離が反比例の関係にあるというステレオビジョンの基本原理に基づいている 1。具体的な計算式は (pixelShift / (pixelFocalLength \* baselineInMeters)) と定義される。ここで、pixelShift は2画像間の特定特徴点のピクセル移動量、pixelFocalLength はピクセル単位の焦点距離、baselineInMeters は2つのカメラレンズ間の物理的な距離（ベースライン）を示す 1。この計算モデルにより、カメラに近いオブジェクトほど視差値が大きく、遠方のオブジェクトほど値が小さく（0に漸近する）なる特性を持つ。  
* **LiDARおよびTrueDepthカメラによるAbsolute Depth（絶対深度）の計測プロセス** iPhoneの背面LiDARスキャナや前面TrueDepthカメラは、Time-of-Flight（ToF）や構造化光（Structured Light）技術を利用して、赤外線レーザーが被写体に反射してセンサーに戻ってくるまでの時間をナノ秒単位で計測する 3。このアプローチによって得られるデータの単位は物理的な meters（メートル）であり、カメラのセンサー平面から被写体までの絶対的な直線距離を直接的に示す 1。ステレオマッチングに依存しないため、テクスチャのない平坦な壁面や暗所においても極めて高精度なデプス計測が可能である。

### **1.2. AVDepthDataの内部構造と非直線性（Nonrectilinear）データ**

取得された深度情報は、AVFoundationフレームワーク内において AVDepthData クラスのインスタンスとしてカプセル化され、システム全体で統一的に取り扱われる 3。

* **ピクセルバッファとフォーマット** AVDepthData のコアプロパティである depthDataMap は、単一チャンネル（グレースケール）の CVPixelBuffer としてメモリ上に保持される 6。システムは要求される精度とメモリフットプリントのバランスに応じて、以下の4つの主要なピクセルフォーマットを提供する 1。  
  * kCVPixelFormatType\_DisparityFloat16 ('hdis'): IEEE754-2008準拠の16ビット半精度浮動小数点（視差）。  
  * kCVPixelFormatType\_DisparityFloat32 ('fdis'): 32ビット単精度浮動小数点（視差）。  
  * kCVPixelFormatType\_DepthFloat16 ('hdep'): 16ビット半精度浮動小数点（絶対深度）。  
  * kCVPixelFormatType\_DepthFloat32 ('fdep'): 32ビット単精度浮動小数点（絶対深度）。  
* **フィルタリングと欠損値処理** 取得された生の深度データには、計測不能な領域（鏡面反射、オクルージョン、吸収素材など）が存在することがあり、それらのピクセルには非数（NaN: Not a Number）が格納される 8。AVDepthData の isDepthDataFiltered プロパティは、システムがこれらの欠損値を周囲の有効なピクセルを用いて補間（穴埋め）し、時間的・空間的な平滑化フィルタを適用したかどうかを示す 8。コンピュータビジョンのタスクにおいて生の計測値を必要とする場合は、意図的にアンフィルタリングのデータを要求する必要がある。  
* **非直線性（Nonrectilinear）の制約** AVDepthData に格納されるデータは、デフォルトで非直線性（Nonrectilinear）である。これは、カメラレンズの物理的な特性である放射状の幾何学的歪み（Radial Distortion）が補正されず、そのまま保持されていることを意味する 5。この設計の最大の理由は、ポートレートのボケ効果などに代表される画像処理フィルタを適用する際、取得したRGB画像（同様にレンズ歪みを含んだままセンサーから出力される）とピクセル単位での完全な座標一致を保証するためである 5。したがって、深度データをコンピュータビジョンによる解析や3D空間への投影（Point Cloudの生成など）に利用する場合は、後述する cameraCalibrationData を用いて、深度マップを直線化（Rectify）し、歪みのない座標系へ変換するプロセスが必須となる 5。

### **1.3. AVCameraCalibrationDataを利用した3D空間座標へのマッピング手法**

AVDepthData には、撮影時のカメラの物理的特性および幾何学的モデルを詳細に記述した AVCameraCalibrationData オブジェクトが cameraCalibrationData プロパティとして付随する 8。これを用いて、2Dのピクセル情報を正確な3D空間座標へ変換する。

* **固有パラメータ（intrinsicMatrix）** 理想的なピンホールカメラモデルを基準としたカメラの内部特性を示す3x3のマトリクスである 8。行列の要素には、ピクセル単位の焦点距離（![][image1]）と、光学中心の座標（![][image2]）が含まれる 8。通常、iPhoneのイメージセンサーのピクセルは正方形であるため、![][image3] と ![][image4] は非常に近い値、あるいは同一の値をとる 8。  
* **外部パラメータ（extrinsicMatrix）** 世界座標系（または基準となる別のカメラ座標系）に対するカメラの位置と向きを示す4x3（または同次座標系への拡張を前提とした）の行列である 12。デュアルカメラ構成におけるワイドレンズとテレレンズ間のベースラインの算出や、ARKit等の空間トラッキングにおいてカメラポーズを定義するために利用される 15。iOS 13以降、デバイスレベルでの提供が強化され、マルチカメラセッションにおけるシームレスな視点移動の計算基盤となっている 15。  
* **歪みマトリクス（lensDistortionLookupTable）と補正の数学的プロセス** 放射状歪みを補正するためのモデルとして、Appleは多項式ベースの歪み係数ではなく、32ビット浮動小数点値の1次元配列（Data 型としてカプセル化）である lensDistortionLookupTable および inverseLensDistortionLookupTable を提供している 8。配列のインデックスは光学中心からの距離（半径）に比例し、各値はその半径における拡大・縮小の係数（マグニフィケーション）を示す 8。値が正の場合は半径が伸びる（糸巻き型歪み）、負の場合は縮む（樽型歪み）ことを意味し、0.0の場合は歪みがないことを示す 8。  
  非直線の歪んだ2Dピクセル座標 ![][image5] から、直線化された3D空間座標 ![][image6] への変換は以下のベクトル計算ステップを踏む 14。  
  1. 光学中心からのベクトルと最大半径の決定: 入力ピクセルの光学中心からのベクトル ![][image7] と、その半径 ![][image8] を算出する 17。  
  2. 補間によるマグニフィケーションの取得: inverseLensDistortionLookupTable の配列長と画像の最大半径の比率から、現在の ![][image9] が位置するインデックスを浮動小数点で求め、隣接する2つの配列値間で線形補間（Linear Interpolation）を行い、局所的なマグニフィケーション係数を計算する 17。  
  3. 補正ベクトルへの適用: 元のベクトルにマグニフィケーション係数を乗算し、光学中心の座標に加算することで、直線化された2D座標 ![][image10] を導出する 17。  
  4. 3D投影: 補正された座標 ![][image10] と、そのピクセルにおける絶対深度値 ![][image11] を用い、intrinsicMatrix の逆関数を適用して空間座標を算出する。すなわち、![][image12]、![][image13] となる。

## **2\. 高精度セグメンテーション（Matte）技術**

iOS 12で導入された AVPortraitEffectsMatte に続き、iOS 13では被写体の特定の意味的領域を機械学習を用いてピクセル単位で分離する AVSemanticSegmentationMatte が実装された 15。これらは単純な深度データの閾値処理ではなく、Apple Neural Engineの計算能力を前提とした高度な生成パイプラインを持つ。

### **2.1. セグメンテーションマットの種類とオーバーラップ特性**

提供されるマット画像は、利用目的と抽出対象に応じて構造化されている。

* **AVPortraitEffectsMatte (PEM)** 人物全体を背景から切り出すための包括的なマット画像である 19。深度情報（低解像度）とRGB画像（高解像度）を組み合わせたディープラーニングモデルにより、深度マップ単体では解像度不足で表現できない髪の毛の境界や、複雑な輪郭、被写体と背景の境界線におけるアルファブレンディングを高精度にシミュレーションする 19。  
* **AVSemanticSegmentationMatte (SSM)** 人物の特定の部位や環境の意味的領域をカプセル化するオブジェクトである 22。AVSemanticSegmentationMatte.MatteType 列挙型として定義され、以下の部位が提供される 23。  
  * .hair: 髪の毛の領域。背景との精緻な境界の保持が求められるため、PEMとは異なるチューニングが施されている 15。  
  * .skin: 肌の領域。肌の露出部分を特定し、バーチャルメイクアップやスキントーン補正などのエフェクト適用を可能にする 15。  
  * .teeth: 歯の領域。ホワイトニングエフェクトなどの局所的処理に利用される 15。  
  * .glasses: 眼鏡およびサングラスの領域 24。  
  * （iOS 14以降等において、.sky (空) などの環境マットも追加されているが、これらは被写体が人物以外の場合にも機能するよう拡張されている 25）。

これらSSMの重要な特性は、各領域が独立したピクセルベースのアルファ値（0.0〜1.0。例えば0.7の場合はそのピクセルが70%肌であることを示す）として表現され、1つの画像内で複数のマットがピクセルを共有（オーバーラップ）することが前提として設計されている点である 15。たとえば、肌のマットと顔全体を覆うポートレートエフェクトマットは、同一ピクセルにおいて高い確率で重なり合う。

### **2.2. Apple Neural Engineによる生成パイプラインと深度ガイド最適化**

セグメンテーションマットの生成には、限られた時間内（シャッター押下から画像保存までのミリ秒単位の期間）に膨大なピクセルを処理するため、特有の推論アーキテクチャが存在する 15。

* **フル解像度入力とスペクトラルグラフ理論** カメラセンサーから取得したオリジナルサイズ（フル解像度）のRGB画像は、ダウンスケールされることなく直接Apple Neural Engine (ANE) に入力される 15。ANE内部では、機械学習モデルとスペクトラルグラフ理論（Spectral Graph Theory）を組み合わせた高度なセグメンテーションネットワークが実行され、ピクセル間の色の類似性や空間的な連続性を解析して、境界のエッジを高精度に推論する 15。  
* **解像度の最適化（Quarter Resolution）** 高精度な境界を計算する一方で、最終的に出力されるマット画像の CVPixelBuffer は、パフォーマンス要件およびコンテナファイル（HEIF/JPEG）保存時のデータサイズ（ストレージ消費）を最適化するため、オリジナルのRGB画像の幅および高さのそれぞれ半分のサイズ（ピクセル面積として1/4の解像度）で意図的に生成される 15。アプリケーションレイヤーやCore Image等のパイプラインでこれらのマットを利用する際には、提供されるAPIや CGAffineTransform を用いて、元のRGB解像度へアップスケール（BilinearまたはBicubic補間）を行う必要がある 15。  
* **Depth-Guided Refinement（深度に基づく境界最適化）** ポートレートマットのアルゴリズムは、人物セグメンテーションネットワーク単体に依存するのではなく、並行して取得された低解像度の深度データをガイドとして使用する「Depth-guided refinement」プロセスを内包している 19。これにより、被写体と背景の色が酷似している場合のエッジ誤検出を防ぎ、奥行き方向の整合性を担保することで、髪の毛の1本1本にまで至る細部のディテールを保持したセグメンテーションマスクの出力を実現している 19。このため、ポートレートエフェクトマットの生成を要求する場合、システムは強制的に深度データの同時取得（Embedded depth data delivery）を求める仕様となっている 21。

## **3\. AVFoundationによるリアルタイム/キャプチャ実装**

深度データおよびセグメンテーションマットをリアルタイムのストリーミングあるいは高品質な静止画としてキャプチャするためには、AVFoundationフレームワークのデリゲートコールバックに依存した厳密なセッション構成が必要となる。マルチメディアの多重化処理において、不適切な設定は直ちにフレームドロップやメモリクラッシュを引き起こす。

### **3.1. セッション構成と出力オブジェクトの設計戦略**

* **静止画キャプチャ（AVCapturePhotoOutput）** 高解像度のRGB画像とそれに付随するメタデータ群（深度、マット）を単一のイベントとして取得するには、AVCaptureSession に AVCapturePhotoOutput クラスを追加する 3。構成時に photoOutput.isDepthDataDeliveryEnabled \= true を設定し、ハードウェアが深度情報の生成をサポートしているデバイス（AVCaptureDeviceTypeBuiltInDualCamera、または AVCaptureDeviceTypeBuiltInTrueDepthCamera など）を明示的に入力ソースとしてルーティングしなければならない 3。  
* **動画/リアルタイムストリーミングと同期機構（AVCaptureDataOutputSynchronizer）** 拡張現実（AR）やリアルタイムのビジュアルエフェクトにおいて深度マップのストリーミングが必要な場合は、AVCaptureDepthDataOutput を用いる 4。しかし、カメラセンサーからのRGBフレーム（AVCaptureVideoDataOutput）の読み出しと、ISPやNeural Engineを経由する深度データの生成プロセスは、レイテンシが異なり物理的に非同期で到着する。これを解決するため、AVCaptureDataOutputSynchronizer クラスを用いて両方の出力をラップし、同一のプレゼンテーションタイムスタンプ（PTS）を持つRGBと深度データのバッファをペアリングして取り出す実装が不可欠である 3。  
* **マルチカメラキャプチャの制約（AVCaptureMultiCamSession）** iOS 13以降で導入された AVCaptureMultiCamSession を用いると、前面カメラと背面カメラなど、複数の物理カメラから同時にストリームを取得できる 15。ただし、iOSのメディアアーキテクチャではシグナルの混合（Media Mixing）がサポートされていないため、一つの出力を複数のカメラにバインドすることはできず、addInputWithNoConnections などを利用して接続を手動で明示的に定義し、セッション内でストリームが交差しないよう厳格に管理する必要がある 15。

### **3.2. キャプチャ時の設定プロセスとライフサイクル管理**

静止画のキャプチャリクエストは、以下の状態遷移とライフサイクルに従って制御される 15。

1. **要件定義と構成 (AVCaptureSession.beginConfiguration())** アプリケーションの初期化時、セッションの構成ブロック内において、将来的に要求する可能性のあるマットデータの種類（Hair, Skin等）のスーパーセットをシステムに対して事前に宣言しておく必要がある 15。  
2. **キャプチャ設定オブジェクトの生成 (AVCapturePhotoSettings)** ユーザーアクション等でシャッターがトリガーされたタイミングで、都度 AVCapturePhotoSettings インスタンスを生成する。この設定オブジェクトに対し、isDepthDataDeliveryEnabled \= true を指定し、さらに enabledSemanticSegmentationMatteTypes プロパティへ、その特定のショットで必要なマットの配列を指定する 26。また、ファイルサイズと品質の観点からコーデックとしてHEVC等を指定する（\`\`）ことが推奨される 28。  
3. **解決フェーズ (willBeginCaptureFor コールバック)** キャプチャシーケンスが開始される直前、システムはシーンを事前解析し、設定が解決（Resolve）される。このフェーズの役割は極めて重要である。もし構図内に人物の顔や身体が検出されない場合、要求したセマンティックセグメンテーションマットの寸法は「0」として動的に解決（すなわち生成のスキップ）される。これにより、無駄なニューラルエンジンへのタスクオフロードが回避され、電力と処理時間が動的に節約される 15。  
4. **処理完了フェーズ (didFinishProcessingPhoto コールバック)** 全パイプラインの処理が完了すると、デリゲートに AVCapturePhoto オブジェクトが渡される。開発者はこのオブジェクトから、depthData プロパティや semanticSegmentationMatte(for:) メソッドを介して、最終的なピクセルバッファとメタデータ群にアクセスする 6。

### **3.3. パフォーマンス最適化とメモリフットプリント抑制**

* **ピクセルフォーマットの選定とダウンキャスト** AVCaptureDepthDataOutput において取得する深度データのフォーマットは、デフォルトでFloat32（fdis/fdep）が選択される場合がある。しかし、多くのアプリーケーション（特にボケ表現や大まかなセグメンテーション）においては、16ビット精度で十分である。フォーマットをFloat16（kCVPixelFormatType\_DepthFloat16 等）にダウングレードすることで、ピクセルバッファが占有するメモリフットプリントを半減させることができる 1。これはiOSデバイスにおけるUnified Memory（統合メモリアーキテクチャ）上のバス帯域幅消費を大幅に抑制し、リアルタイムレンダリング時のGPUテクスチャフェッチのキャッシュヒット率を向上させる。  
* **同期ロックと非同期キューの分離** デリゲートコールバックは特定のシリアルキューで実行される。コールバック内で CVPixelBuffer に対するCPU側からのロック（CVPixelBufferLockBaseAddress）を行い、Float32配列へのパースや画像変換を行う場合、処理が長引くとカメラパイプライン全体がブロックされ、致命的なフレームドロップが発生する。そのため、取得したバッファに対する読み取りや重い変換処理は、必ずGCD（Grand Central Dispatch）を用いたバックグラウンドのコンカレントキュー（DispatchQueue.global(qos:.userInitiated)）にオフロードしなければならない 29。

### **3.4. 実装例（Swiftコードスニペット）**

以下は、深度データとマットデータを要求し、コールバックから安全に抽出するための包括的な実装例である。

Swift  
import AVFoundation

class PortraitCaptureProcessor: NSObject, AVCapturePhotoCaptureDelegate {  
      
    // 1\. AVCapturePhotoOutputへのキャプチャリクエスト送信  
    func capturePhotoWithDepthAndMattes(photoOutput: AVCapturePhotoOutput) {  
        // HEVCコーデックでのキャプチャ設定  
        let photoSettings \= AVCapturePhotoSettings(format:)  
          
        // 深度データの要求  
        if photoOutput.isDepthDataDeliverySupported {  
            photoSettings.isDepthDataDeliveryEnabled \= true  
        }  
          
        // iOS 13以降のセマンティックセグメンテーションマットの要求  
        if \#available(iOS 13.0, \*) {  
            let availableMattes \= photoOutput.availableSemanticSegmentationMatteTypes  
            if\!availableMattes.isEmpty {  
                // サポートされているすべてのマットを要求  
                photoSettings.enabledSemanticSegmentationMatteTypes \= availableMattes  
            }  
        }  
          
        // キャプチャの実行  
        photoOutput.capturePhoto(with: photoSettings, delegate: self)  
    }  
      
    // 2\. キャプチャ完了後のコールバックハンドリング  
    func photoOutput(\_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {  
        guard error \== nil else {   
            print("Capture error: \\(String(describing: error))")  
            return   
        }  
          
        // 取得したデータの処理はバックグラウンドキューへオフロードする  
        DispatchQueue.global(qos:.userInitiated).async {  
              
            // 深度データの抽出とFloat32視差フォーマットへの正規化変換  
            if let depthData \= photo.depthData {  
                let disparityData \= depthData.depthDataType\!= kCVPixelFormatType\_DisparityFloat32?   
                                    depthData.converting(toDepthDataType: kCVPixelFormatType\_DisparityFloat32) : depthData  
                let depthPixelBuffer \= disparityData.depthDataMap  
                // 独自のメタルレンダリングや3Dマッピング処理への引き渡し...  
            }  
              
            // ヘアマットデータの抽出  
            if \#available(iOS 13.0, \*) {  
                if let hairMatte \= photo.semanticSegmentationMatte(for:.hair) {  
                    // EXIFオリエンテーションを適用したバッファの取得  
                    // ※ CVPixelBufferをそのまま使用することも可能  
                    let hairPixelBuffer \= hairMatte.mattingImage  
                    // マスク合成処理への引き渡し...  
                }  
            }  
        }  
    }  
}

## **4\. Image I/Oによる静止画コンテナ（HEIF/JPEG）の構造解析**

AVFoundationのキャプチャシステムから生成された多重化データ（高解像度RGB、低解像度深度マップ、複数のセグメンテーションマット、およびキャリブレーション等のメタデータ）は、永続化される際に特定のコンテナフォーマット（主にHEIF、または下位互換のためのJPEG）に一つのファイルとしてパッケージングされる。Image I/Oフレームワークを利用することで、これら多重化された「Auxiliary Data（補助データ）」をバイナリレベルから透過的かつ正確に抽出することが可能である 1。

### **4.1. HEIF (ISOBMFF) におけるデータ格納構造と多重化（Multiplexing）**

Appleが採用するHEIF（High Efficiency Image File Format）コンテナは、標準規格であるISOベースメディアファイルフォーマット（ISOBMFF）に準拠した複雑なボックス構造を持っている 31。

* **Auxiliary Image Itemによる論理的パッケージング** コンテナ内部において、被写体を映した主たるRGB画像（Base Image Item）とは独立して、深度データやマットデータのピクセルバッファは「補助画像（Auxiliary Image）」アイテムとして定義される 31。これらのアイテムへの物理的なファイル内バイトオフセットやサイズ情報は、メタデータの中核である meta ボックス内の iloc (Item Location Box) や iinf (Item Info Box) によって階層的に管理されている 31。  
* **auxC（Auxiliary Type Property）ボックスとURN識別子** 特定の補助画像アイテムが、深度マップなのかヘアマットなのかをソフトウェアが識別するため、プロパティボックス内に auxC (Auxiliary Type Property) が関連付けられる 31。この auxC の中には、MPEG標準等で規定されたURN（Uniform Resource Name）が文字列として記述される。例えば、深度情報の場合は urn:mpeg:mpegB:cicp:systems:auxiliary:depth という標準化されたURNが与えられ、Apple固有の独自データ（Portrait Effects Matteなど）の場合は urn:apple:... 形式のカスタムURNが採用されるケースがある 32。  
* **メタデータの独立した多重化** 各補助データのピクセルバッファに加え、前述の cameraCalibrationData のような行列データや、データの非直線性を示すフラグは、標準のEXIFデータとは独立したXMP（Extensible Metadata Platform）形式、あるいはApple独自のプロパティリストバイナリとして、同じコンテナ内に多重化（Multiplexing）されている 35。これにより、元のカメラの物理特性情報を画像ファイルが移動しても失われないアーキテクチャとなっている。

### **4.2. Image I/O APIを用いた補助データの抽出アルゴリズム**

iOS/macOS上で静止画コンテナからこれらのデータを安全にパース・抽出するには、高レベルの UIImage 等ではなく、Core Graphics傘下の CGImageSource クラスを用いた低レイヤーAPIの操作が必要である 1。

* **抽出の中核関数（CGImageSourceCopyAuxiliaryDataInfoAtIndex）** この関数は、指定された画像インデックス（通常はメイン画像を指す 0）から、引数として要求された特定の補助データの情報を CFDictionary 形式で展開して返す 1。ファイルフォーマットがJPEG、HEIF、DNGのいずれであっても透過的に動作する 1。  
* **指定する補助データタイプの定数（kCGImageAuxiliaryDataType）** 抽出したいデータを指定するため、以下のような定数が ImageIO フレームワークで定義されている 25。  
  * kCGImageAuxiliaryDataTypeDepth: 絶対深度データ（ToF/LiDAR由来等）。  
  * kCGImageAuxiliaryDataTypeDisparity: 視差データ（デュアルカメラ由来等）。  
  * kCGImageAuxiliaryDataTypePortraitEffectsMatte: 人物全体のポートレートエフェクトマット。  
  * kCGImageAuxiliaryDataTypeSemanticSegmentationHairMatte: ヘアセグメンテーションマット。  
  * kCGImageAuxiliaryDataTypeSemanticSegmentationSkinMatte: スキンセグメンテーションマット。  
* **返却される辞書（CFDictionary）のバイナリ構造**  
  関数が成功した場合に返される辞書には、以下のキーとデータがマッピングされている。  
  * kCGImageAuxiliaryDataInfoData: メモリ上にマッピングされたピクセルデータ本体を保持する CFData（バイト配列） 1。  
  * kCGImageAuxiliaryDataInfoDataDescription: データの寸法や構造を示すメタデータ辞書。ここには kCGImagePropertyWidth、kCGImagePropertyHeight、および1行あたりのバイト数を示す kCGImagePropertyBytesPerRow などが格納され、生のバイト配列からピクセルバッファを再構築するために不可欠な情報となる 1。  
  * kCGImageAuxiliaryDataInfoMetadata: カメラキャリブレーションマトリクスやフィルタリングの有無など、追加の拡張情報を格納する CGImageMetadata オブジェクト 1。  
* **AVFoundationオブジェクトへの復元** 抽出されたこの生の辞書をそのまま AVDepthData(fromDictionaryRepresentation:) や AVSemanticSegmentationMatte(fromDictionaryRepresentation:) のイニシャライザに渡すことで、内部でバイト列から CVPixelBuffer へのデコードと、AVCameraCalibrationData オブジェクトの復元が自動的に実行され、直ちに利用可能なオブジェクトが生成される 19。

### **4.3. 実装例（Swiftコードスニペット）**

以下は、HEIFまたはJPEGファイルへのURLから、Image I/Oを用いて深度マップとヘアマットのバイナリを正確に抽出し、AVFoundationオブジェクトとして復元するセーフティな実装例である 30。

Swift  
import ImageIO  
import AVFoundation

@available(iOS 13.0, \*)  
func extractAuxiliaryData(from imageURL: URL) \-\> (depth: AVDepthData?, hairMatte: AVSemanticSegmentationMatte?) {  
    // 1\. URLからCGImageSourceを生成（遅延読み込み）  
    guard let source \= CGImageSourceCreateWithURL(imageURL as CFURL, nil) else {  
        print("Failed to create image source.")  
        return (nil, nil)  
    }  
      
    var extractedDepth: AVDepthData? \= nil  
    var extractedHairMatte: AVSemanticSegmentationMatte? \= nil  
      
    // 2\. 視差データ（Disparity）の抽出  
    // まず視差データの存在を確認する。  
    if let disparityInfo \= CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, 0, kCGImageAuxiliaryDataTypeDisparity) as? \[AnyHashable: Any\] {  
        extractedDepth \= try? AVDepthData(fromDictionaryRepresentation: disparityInfo)  
    }   
    // 視差データが存在しない場合、LiDAR等による絶対深度（Depth）データへのフォールバックを試みる  
    else if let depthInfo \= CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, 0, kCGImageAuxiliaryDataTypeDepth) as? \[AnyHashable: Any\] {  
        extractedDepth \= try? AVDepthData(fromDictionaryRepresentation: depthInfo)  
    }  
      
    // 3\. ヘアセグメンテーションマットの抽出  
    // kCGImageAuxiliaryDataTypeSemanticSegmentationHairMatteキーを使用する  
    if let hairMatteInfo \= CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, 0, kCGImageAuxiliaryDataTypeSemanticSegmentationHairMatte) as? \[AnyHashable: Any\] {  
        extractedHairMatte \= try? AVSemanticSegmentationMatte(  
            fromImageSourceAuxiliaryDataType: kCGImageAuxiliaryDataTypeSemanticSegmentationHairMatte,  
            dictionaryRepresentation: hairMatteInfo  
        )  
    }  
      
    return (extractedDepth, extractedHairMatte)  
}

## **5\. 後処理（Post-processing）とレンダリング**

取得・抽出された深度データや高精度なセグメンテーションマットデータは、そのままでは単なる数値の配列に過ぎず、最終的にユーザーへ視覚的な価値を提供するためには高度な後処理（Post-processing）レンダリングパイプラインへ送られる必要がある。Appleのエコシステムにおいては、画像処理に特化したCore Imageフレームワークと、ハードウェアレベルの高速化を担うMetalフレームワークがその中核技術となる。

### **5.1. Core Imageによる被写界深度（ボケ）エフェクトの実装手法**

Core Imageフレームワークは、標準カメラアプリの「ポートレートモード」と同等の、高品質かつ光学的に妥当なボケ味をサードパーティアプリでも再現できるようにするための組み込みフィルタ CIDepthBlurEffect を提供している 35。

* **CIDepthBlurEffectのパラメータチューニング**  
  このフィルタは単純なガウスぼかし（Gaussian Blur）とは異なり、距離に基づく深度のレイヤー化をシミュレーションする。開発者は以下のキーパラメータを制御する。  
  * inputImage: ベースとなるフル解像度のRGB画像 35。  
  * inputDisparityImage: 深度データ。ボケの計算においては距離の逆数である視差マップ（Disparity）かつ、RGB画像とピクセル座標を一致させるため非直線性（Nonrectilinear）のデータが推奨される 35。  
  * inputFocusRect: 合焦させる（ピントを最もシャープに合わせる）領域を画像の正規化座標（CGRect）で指定する。これにより、Lytroカメラのように、撮影後から任意の被写体へのピント変更を動的に行うことが可能になる 35。  
  * inputAperture: 仮想的な絞り値（F値）を設定する。値が小さいほど被写界深度が浅くなり、背景および前景のボケの半径が非線形に拡大する 35。  
  * inputLeftEyePositions / inputRightEyePositions / inputNosePositions 等: Visionフレームワークの顔認識アルゴリズムの出力をこれらにバインドすることで、被写体の顔の特定パーツ（目や鼻）に対して局所的なピントの微調整や、顔の輪郭付近での深度推定エラーに起因するアーティファクト（不自然なエッジの削れ）の抑制を自動化する高度な補助パラメータである 35。  
* **ハーフフロート中間バッファによる精度担保** 深度情報を扱うレンダリングプロセスでは、ピクセル値がクリッピング（0.0〜1.0への丸め）されると深度の連続性が失われ、バンディングノイズが発生する。これを防ぐためのベストプラクティスとして、CIContext を生成する際に、画像処理の作業カラースペース（Working Format）として kCIFormatRGBAh（16ビットハーフフロート）を明示的に指定することが推奨されている 35。

### **5.2. カスタムMetalシェーダーへのパイプライン統合と制約**

組み込みフィルタの制約を超えるクリエイティブな表現（例：特定のセグメンテーションマットを用いた部分的なカラーグレーディングや、深度に基づいた背景の完全な3D空間的置換など）を実現するには、Metal Shading Language (MSL) を用いたカスタム CIKernel の実装が必要である 29。

* **CIKLの非推奨化とMetalカーネルの設計** Appleは過去の独自言語であったCIKL（Core Image Kernel Language）を非推奨としたため、現代の開発者は .metal ファイル内でMSLを使用してシェーダーを記述する必要がある 29。Metalカーネルでは、\[\[coreimage::destination\]\] 属性等を用いて出力ピクセルを定義し、RGBのテクスチャサンプラー、非直線性の深度テクスチャサンプラー、およびアップスケールされたマットデータのテクスチャサンプラーを同時にバインドして、GPU上で並列にコンポジット演算を実行する。  
* **スパースレンダリング（Sparse Rendering）とフォールバックの落とし穴** カスタム処理を組み込む際、特に CIDepthBlurEffect のような高度な組み込みフィルタとMetalカーネルをチェーン接続する場合、実行環境の制約に注意する必要がある。これらの高度なフィルタは内部で極めて最適化されたMetalのスパースレンダリング関数（例：sparserendering\_xhlrb\_scan、sparserendering\_xhlrb\_diffuse）を利用している 29。iOSデバイスにおいて、アプリがバックグラウンドに遷移しGPUへのアクセスが制限された場合、Core ImageはCPUでのソフトウェアレンダリングへのフォールバックを試みる。しかし、これらの高度なMetal専用関数はCPU用の実装を持たないため、Metal関数のコンパイルエラーや実行時クラッシュが発生するリスクが報告されている 29。この問題を防ぐため、レンダリングコンテキストの管理には状態監視による排他制御や、バックグラウンド遷移時のスレッドキュー処理の一時停止といった堅牢な設計が求められる。

### **5.3. コンピュータビジョンおよび3D空間表現への応用可能性**

深度データを単なる2D画像のボケ味用フィルタリングプロキシとして使用するフェーズを越え、3次元空間の再構築や没入型表示への応用が学術および産業分野で活発化している 43。

* **ステレオスコピック（Stereoscopic）表示の実装** 取得された視差マップ（Disparity）のピクセル値は、左右の目から見た際の像のズレを直接的に表している。この特性を利用し、RGB画像の各ピクセルを、対応する視差値と想定される瞳孔間距離（IPD）の係数に基づいて水平方向にオフセット（シフト）させることで、1枚の単眼静止画から、左目用・右目用の仮想カメラからの視点を再構築できる。これにより、Apple Vision Pro向けなどの3Dステレオペア画像や、アナグリフ表示を動的に生成するパイプラインが構築可能である 7。  
* **Point Cloud生成と3D Gaussian Splattingの前処理** 前述のセクション1.3で解説した cameraCalibrationData による直線化（Rectification）と3D座標マッピングのベクトル数式を、深度マップ内の全ての有効なピクセルに適用することで、シーン全体の密なPoint Cloud（点群データ）を抽出可能である 13。 さらに、近年コンピュータグラフィックス分野で大きなブレイクスルーとなっている3D Gaussian Splatting等のニューラルレンダリング技術においては、iPhoneから取得されたデータが極めて高い価値を持つ。一般的な写真測量（Photogrammetry）やNeRF（Neural Radiance Fields）では、特徴点マッチングによる初期カメラポーズ（SfM: Structure from Motion）の推定に莫大な計算コストを要する。しかし、iPhoneのキャプチャデータには、高精度な深度データに加え、ARKitやデバイスセンサーから得られた正確なカメラ外部パラメータ（Extrinsics）が初めから付随している。開発者は、フラッシュ撮影とノンフラッシュ撮影のリファレンス画像群 13 と共に、これらの extrinsicMatrix を初期値としてニューラルパイプラインに供給することで、空間再構築におけるポーズ最適化アルゴリズムを大幅に短縮、あるいは完全にスキップさせることが可能となり、モバイルデバイス上でのリアルタイムな3D空間生成の基盤となる 13。

#### **引用文献**

1. Creating auxiliary depth data manually | Apple Developer Documentation, 5月 22, 2026にアクセス、 [https://developer.apple.com/documentation/avfoundation/creating-auxiliary-depth-data-manually](https://developer.apple.com/documentation/avfoundation/creating-auxiliary-depth-data-manually)  
2. \#WWDC17 Brad Ford, Purveyor of Deep Thoughts Media \- Videos, 5月 22, 2026にアクセス、 [https://devstreaming-cdn.apple.com/videos/wwdc/2017/507koao27wdpt/507/507\_capturing\_depth\_in\_iphone\_photography.pdf](https://devstreaming-cdn.apple.com/videos/wwdc/2017/507koao27wdpt/507/507_capturing_depth_in_iphone_photography.pdf)  
3. Capturing depth using the LiDAR camera | Apple Developer Documentation, 5月 22, 2026にアクセス、 [https://developer.apple.com/documentation/AVFoundation/capturing-depth-using-the-lidar-camera](https://developer.apple.com/documentation/AVFoundation/capturing-depth-using-the-lidar-camera)  
4. Streaming depth data from the TrueDepth camera | Apple Developer Documentation, 5月 22, 2026にアクセス、 [https://developer.apple.com/documentation/AVFoundation/streaming-depth-data-from-the-truedepth-camera](https://developer.apple.com/documentation/AVFoundation/streaming-depth-data-from-the-truedepth-camera)  
5. AVDepthData | Apple Developer Documentation, 5月 22, 2026にアクセス、 [https://developer.apple.com/documentation/avfoundation/avdepthdata](https://developer.apple.com/documentation/avfoundation/avdepthdata)  
6. How to capture depth data from camera in iOS 11 and Swift 4? \- Stack Overflow, 5月 22, 2026にアクセス、 [https://stackoverflow.com/questions/44506934/how-to-capture-depth-data-from-camera-in-ios-11-and-swift-4](https://stackoverflow.com/questions/44506934/how-to-capture-depth-data-from-camera-in-ios-11-and-swift-4)  
7. Image Depth Maps Tutorial for iOS: Getting Started \- Iyar \- WordPress.com, 5月 22, 2026にアクセス、 [https://iyarweb.wordpress.com/2017/11/08/image-depth-maps-tutorial-for-ios-getting-started/](https://iyarweb.wordpress.com/2017/11/08/image-depth-maps-tutorial-for-ios-getting-started/)  
8. Capturing Depth in iPhone Photography \- WWDC17 \- Videos ..., 5月 22, 2026にアクセス、 [https://developer.apple.com/videos/play/wwdc2017/507/](https://developer.apple.com/videos/play/wwdc2017/507/)  
9. AVDepthData | Apple Developer Documentation, 5月 22, 2026にアクセス、 [https://developer.apple.com/documentation/avfoundation/avdepthdata?language=objc](https://developer.apple.com/documentation/avfoundation/avdepthdata?language=objc)  
10. On the Issues of TrueDepth Sensor Data for Computer Vision Tasks Across Different iPad Generations \- arXiv, 5月 22, 2026にアクセス、 [https://arxiv.org/pdf/2201.10865](https://arxiv.org/pdf/2201.10865)  
11. (PDF) On the Issues of TrueDepth Sensor Data for Computer Vision Tasks Across Different iPad Generations \- ResearchGate, 5月 22, 2026にアクセス、 [https://www.researchgate.net/publication/358142377\_On\_the\_Issues\_of\_TrueDepth\_Sensor\_Data\_for\_Computer\_Vision\_Tasks\_Across\_Different\_iPad\_Generations](https://www.researchgate.net/publication/358142377_On_the_Issues_of_TrueDepth_Sensor_Data_for_Computer_Vision_Tasks_Across_Different_iPad_Generations)  
12. AVCameraCalibrationData | Apple Developer Documentation, 5月 22, 2026にアクセス、 [https://developer.apple.com/documentation/avfoundation/avcameracalibrationdata?language=objc](https://developer.apple.com/documentation/avfoundation/avcameracalibrationdata?language=objc)  
13. Shape and Albedo Recovery by Your Phone using Stereoscopic Flash and No-flash Photography, 5月 22, 2026にアクセス、 [http://cvl.ist.osaka-u.ac.jp/wp-content/uploads/2022/04/cao2022shape.pdf](http://cvl.ist.osaka-u.ac.jp/wp-content/uploads/2022/04/cao2022shape.pdf)  
14. TrueDepth to real point cloud \- Stack Overflow, 5月 22, 2026にアクセス、 [https://stackoverflow.com/questions/77083046/truedepth-to-real-point-cloud](https://stackoverflow.com/questions/77083046/truedepth-to-real-point-cloud)  
15. Introducing Photo Segmentation Mattes \- WWDC19 \- Videos \- Apple Developer, 5月 22, 2026にアクセス、 [https://developer.apple.com/videos/play/wwdc2019/260/](https://developer.apple.com/videos/play/wwdc2019/260/)  
16. AVCameraCalibrationData | Apple Developer Documentation, 5月 22, 2026にアクセス、 [https://developer.apple.com/documentation/avfoundation/avcameracalibrationdata](https://developer.apple.com/documentation/avfoundation/avcameracalibrationdata)  
17. iOS-SDKs/iPhoneOS13.0.sdk/System/Library/Frameworks ... \- GitHub, 5月 22, 2026にアクセス、 [https://github.com/xybp888/iOS-SDKs/blob/master/iPhoneOS13.0.sdk/System/Library/Frameworks/AVFoundation.framework/Headers/AVCameraCalibrationData.h](https://github.com/xybp888/iOS-SDKs/blob/master/iPhoneOS13.0.sdk/System/Library/Frameworks/AVFoundation.framework/Headers/AVCameraCalibrationData.h)  
18. Estimating Vehicle Speed with Consumer Grade Mobile LiDAR Ming Wang \- DSpace@MIT, 5月 22, 2026にアクセス、 [https://dspace.mit.edu/bitstream/handle/1721.1/144817/Wang-mingwang-meng-eecs-2022-thesis.pdf?sequence=1\&isAllowed=y](https://dspace.mit.edu/bitstream/handle/1721.1/144817/Wang-mingwang-meng-eecs-2022-thesis.pdf?sequence=1&isAllowed=y)  
19. AVPortraitEffectsMatte | Apple Developer Documentation, 5月 22, 2026にアクセス、 [https://developer.apple.com/documentation/avfoundation/avportraiteffectsmatte](https://developer.apple.com/documentation/avfoundation/avportraiteffectsmatte)  
20. and Photo Segmentation \- Huihoo, 5月 22, 2026にアクセス、 [https://docs.huihoo.com/apple/wwdc/2019/225\_advances\_in\_camera\_capture\_\_photo\_segmentation.pdf](https://docs.huihoo.com/apple/wwdc/2019/225_advances_in_camera_capture__photo_segmentation.pdf)  
21. Configuring camera capture to collect a Portrait Effects matte \- Apple Developer, 5月 22, 2026にアクセス、 [https://developer.apple.com/documentation/avfoundation/configuring-camera-capture-to-collect-a-portrait-effects-matte](https://developer.apple.com/documentation/avfoundation/configuring-camera-capture-to-collect-a-portrait-effects-matte)  
22. AVSemanticSegmentationMatte | Apple Developer Documentation, 5月 22, 2026にアクセス、 [https://developer.apple.com/documentation/avfoundation/avsemanticsegmentationmatte](https://developer.apple.com/documentation/avfoundation/avsemanticsegmentationmatte)  
23. hair | Apple Developer Documentation, 5月 22, 2026にアクセス、 [https://developer.apple.com/documentation/avfoundation/avsemanticsegmentationmatte/mattetype-swift.struct/hair](https://developer.apple.com/documentation/avfoundation/avsemanticsegmentationmatte/mattetype-swift.struct/hair)  
24. AVSemanticSegmentationMatteT, 5月 22, 2026にアクセス、 [https://developer.apple.com/documentation/avfoundation/avsemanticsegmentationmatte/mattetype-swift.struct/teeth?language=objc](https://developer.apple.com/documentation/avfoundation/avsemanticsegmentationmatte/mattetype-swift.struct/teeth?language=objc)  
25. Individual Image Properties | Apple Developer Documentation, 5月 22, 2026にアクセス、 [https://developer.apple.com/documentation/imageio/individual-image-properties](https://developer.apple.com/documentation/imageio/individual-image-properties)  
26. how to produce image with semanticSegmentationSkyMatteImage information on iOS?, 5月 22, 2026にアクセス、 [https://stackoverflow.com/questions/76821110/how-to-produce-image-with-semanticsegmentationskymatteimage-information-on-ios](https://stackoverflow.com/questions/76821110/how-to-produce-image-with-semanticsegmentationskymatteimage-information-on-ios)  
27. Advances in Camera Capture & Photo Segmentation \- WWDC19 \- Videos \- Apple Developer, 5月 22, 2026にアクセス、 [https://developer.apple.com/videos/play/wwdc2019/225/](https://developer.apple.com/videos/play/wwdc2019/225/)  
28. Capturing photos with depth | Apple Developer Documentation, 5月 22, 2026にアクセス、 [https://developer.apple.com/documentation/avfoundation/capturing-photos-with-depth?language=objc](https://developer.apple.com/documentation/avfoundation/capturing-photos-with-depth?language=objc)  
29. Core Image | Apple Developer Forums, 5月 22, 2026にアクセス、 [https://developer.apple.com/forums/tags/core-image](https://developer.apple.com/forums/tags/core-image)  
30. CGImageSource+Depth.swift \- GitHub, 5月 22, 2026にアクセス、 [https://github.com/shu223/iOS-Depth-Sampler/blob/master/iOS-Depth-Sampler/Utils/CGImageSource%2BDepth.swift](https://github.com/shu223/iOS-Depth-Sampler/blob/master/iOS-Depth-Sampler/Utils/CGImageSource%2BDepth.swift)  
31. av1-avif/index.bs at main \- GitHub, 5月 22, 2026にアクセス、 [https://github.com/AOMediaCodec/av1-avif/blob/main/index.bs](https://github.com/AOMediaCodec/av1-avif/blob/main/index.bs)  
32. AV1 Image File Format (AVIF), 5月 22, 2026にアクセス、 [https://aomediacodec.github.io/av1-avif/v1.2.0.html](https://aomediacodec.github.io/av1-avif/v1.2.0.html)  
33. mp4box: GPAC command-line media packager | Man Page \- ManKier, 5月 22, 2026にアクセス、 [https://www.mankier.com/1/mp4box](https://www.mankier.com/1/mp4box)  
34. AV1 Image File Format (AVIF) \- Alliance for Open Media, 5月 22, 2026にアクセス、 [https://aomedia.org/docs/AV1%20Image%20File%20Format%20(AVIF)%20v1.2.0.pdf](https://aomedia.org/docs/AV1%20Image%20File%20Format%20\(AVIF\)%20v1.2.0.pdf)  
35. WWDC 2017 \- Image Editing with Depth \- Huihoo, 5月 22, 2026にアクセス、 [https://docs.huihoo.com/apple/wwdc/2017/508\_image\_editing\_with\_depth.pdf](https://docs.huihoo.com/apple/wwdc/2017/508_image_editing_with_depth.pdf)  
36. cgimagesource \- Getting Depth Data from UIImagePickerController \- Stack Overflow, 5月 22, 2026にアクセス、 [https://stackoverflow.com/questions/50240637/getting-depth-data-from-uiimagepickercontroller](https://stackoverflow.com/questions/50240637/getting-depth-data-from-uiimagepickercontroller)  
37. Does swift 5 support to extract depth data from .HEIC image format? \- Stack Overflow, 5月 22, 2026にアクセス、 [https://stackoverflow.com/questions/66815345/does-swift-5-support-to-extract-depth-data-from-heic-image-format](https://stackoverflow.com/questions/66815345/does-swift-5-support-to-extract-depth-data-from-heic-image-format)  
38. Advances in Core Image: Filters, Metal, Vision, and More \- WWDC 2017 \- Nonstrict, 5月 22, 2026にアクセス、 [https://nonstrict.eu/wwdcindex/wwdc2017/510/](https://nonstrict.eu/wwdcindex/wwdc2017/510/)  
39. Getting started with Core Image \- Create with Swift, 5月 22, 2026にアクセス、 [https://www.createwithswift.com/getting-started-with-core-image/](https://www.createwithswift.com/getting-started-with-core-image/)  
40. WWDC 2017 Notes \- Kevin Chen, 5月 22, 2026にアクセス、 [https://kevinchen.co/blog/wwdc-2017-notes/](https://kevinchen.co/blog/wwdc-2017-notes/)  
41. Newest 'cifilter' Questions \- Page 4 \- Stack Overflow, 5月 22, 2026にアクセス、 [https://stackoverflow.com/questions/tagged/cifilter?tab=Newest\&page=4](https://stackoverflow.com/questions/tagged/cifilter?tab=Newest&page=4)  
42. Metal | Apple Developer Forums, 5月 22, 2026にアクセス、 [https://developer.apple.com/forums/tags/metal?page=3](https://developer.apple.com/forums/tags/metal?page=3)  
43. Stereo Photo Creation from Depth Images \- STRV, 5月 22, 2026にアクセス、 [https://www.strv.com/blog/stereo-photo-from-depth-photo-engineering-ios](https://www.strv.com/blog/stereo-photo-from-depth-photo-engineering-ios)  
44. Image Depth Maps Tutorial for iOS: Getting Started \- Kodeco, 5月 22, 2026にアクセス、 [https://www.kodeco.com/8246240-image-depth-maps-tutorial-for-ios-getting-started](https://www.kodeco.com/8246240-image-depth-maps-tutorial-for-ios-getting-started)

[image1]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAC8AAAAaCAYAAAAnkAWyAAACGElEQVR4Xu2XzUtVQRjG3zIwQsgWRbpQo6VGH9AHbUwQs0UEQWVEVERu3EUUgkFCILioTVQLF4JEhJAgQZs+KBf+CSEGglALQSramabP03sOd85zP0zvOWBxf/DjzLzv3JlxzpxzRrMKFSr8NyzADrgMD0guTZrhC3gdjkluXZyEr2GP+eQvJNOpMgmPwTn4SXJrZgv8Bs9oIgNumS9Oahwy77BJ4lkwbilNfic8Cp+bd3g8qmfBQfOtwnEoy0cSLdbIkOU6C80CHSO1sVLr6C/gOK80WA7scFGDGcGx7muwHNjhiAYzYL/5WHs1UQ7s8KYGM+Aq/A43SXzdtMHfcLsmwD14F26DvXBXImu2FZ6TWCk+wAcaBCdgS1CvDcol4YpPaxAchmfhbfMv4hXzV2rIO/O7tkfiheBq/4CXJH4RPoSfLXdH3ubSpeHnuVtidfB8VO6CrVG5JrrG3IBf4FOJF4LHDf6humU6YRV8GdXjs9WqcDJLcLcmAp7Aag0K/F6sxqAVnxQnzEUiA1a83R9mzBvcia5KIxyFDZbMcxspOyz/WQjhK/gr/AnnJRfzJij/go+Deh6cEH0PpyRH+swH5TWefL3l33LyTAMCfz8bXa9JLmY4KLNdvGULctp8ZXm+KMbmoMxnoBB8UPdpUOg3f7D5ZioG32ZN5m0mkqmNzSPzf4LIZfPD4T/DKfjRfCe0S67ChmAFLHFqDXqVM0sAAAAASUVORK5CYII=>

[image2]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAC0AAAAaCAYAAAAjZdWPAAAB10lEQVR4Xu2WSyhFURSGl/cjMfAqJa9SngOZmOhKUWbkNRGGJgYMlZIyISai5DEwM5KpIiFMFKUMDWRiIo8BCf+y93HX3ffI3d2DOzhffe2z1zpnn2U/zkXk4+Pj4+PzB+TCCThoJjxmCI7DbDNhyyp8g0twGw6EZL2hGu6TGp/fcwPrQu6IkEp4C3tEjPunou8FvfARlul+FXyHs193WHBM6mEJz0LAiEVDHryHIyKWATdgkYhFDBf8ZAY95prCJyYqeDDeY78Jv8PzokfNIGjQbQLsgF26PwNb9LWkEyabQQ0fcLeieYvUwiTYR2obOZSL6zB4sHUjlk7Bg7gGp+El3ITtpA6UpJHUOItG3OGM3Is+h3NwgVTRKzqeRuHvCKEYHsIjeAIPYL/IZ+qWi96FJbA+mP4kh9QX59mIS9rgA9zT7ZbI8RelBg7r/hS5/5FhBGCzGRTwIPyD8B28xD8daF7+VnLfRlxogb7mCbwQOWuWdfsCU0ktnZwlh0k4bwYteBXXPEHdom9FIqkCs0gtfxypGWmSN2nuYIUZtOBKt7xiXHR+MGUPP8ynnCmVCYN4M2ABP5tCavxCUqsW8/BXhPcxw18QXtmYZwzukCrY+d/E51/5ABmIU2mIJ64/AAAAAElFTkSuQmCC>

[image3]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAABMAAAAbCAYAAACeA7ShAAABFUlEQVR4XmNgGAWDGkwC4qdAfAJdglSQCMQzgLgHiP8DsR6qNGlgNwPEwEwg/oUmRxLwZIC4hh1dghxQxQAxjCKwigFiCDo+hKyIWMAJxCJA/JcBYogoFIPEyQYgg16iC5ILQIbtQhckF4AM60QXJAcoM0AMU0eXIAcEA/FnIGZClwACJQZIspEG4nogzkeVxgRbgbgfXRAIzgCxMBCbMEBcbgql8YLnQByALsgAcTEIpDJADGEBYg+ENAKwArE2EPszELYNVIqsRxdEBo8YIIa0QWlsYDUQWzJA5IuhYo0IaQQApfijDJDSQR9NDgZAYTkTiHOB+CYDxHBxFBVQEAjE64DYEF0CCYBiVxHKFkCWGAXkAwDNWTUC/Q82wgAAAABJRU5ErkJggg==>

[image4]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAABMAAAAaCAYAAABVX2cEAAABIklEQVR4XmNgGAWDFjAC8VsgdgTiu0AshCpNGkgE4hlA3APE/4FYD1WaeCAIxL+B2BDKZ0OSIxl4MkBcw44uQQqQBGJzIN7JADHMEspXQ1ZELFjFADEEHR9CVkQqgBlCFQAy6CW6ILkAZFgnuiA5AJRYQYZFoEuQA4KB+DMQM6GJCwNxBRCzIIk5I7GxgmYgPowuCATbGSBZKxDKD2IgIpKeA3EAuiAQMANxKRArQ/m3gHg3QhoTSDFAbONCl4CCM0hskLpaJD4cPGKASLZBaWzAiQFV7gcQcyDx4QCWSM8C8Wk0ORjQAOK/ULYiEB9ASKECUKCuY0CUEtgAJwMk2YCCIgOIDVClSQMfgbiBAeK1x6hSpINlDJDSpJEBR1gNXgAAd0c1bUg/bAgAAAAASUVORK5CYII=>

[image5]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAADAAAAAaCAYAAADxNd/XAAACVElEQVR4Xu2WO2gVQRiFf9/iA8UXiEYRBSUaxEZU0JAijdiENBLwARaCjUU0gXQp08SAjSAqgmKhFj4Qu1gGFMFKUCGFYkTFBwoqCnqOM6O/J3t398bk3uZ+cLj3/2Z39s7dmdk1a9BgStiILFdZQ3j9FSqr4RWyTmUN2Y88V1mGxchTlXViDnIPmS0+l5vIB5V15CfSqzKPH8galXWEU4mDKMUyZFhlneH0+aKyEreQvSoj7chJlWAuslJlCY4hm109Dznqas8AclxlFmPIEpWRN8g1pF/8a+STuCJOW7jTfmqcifVM5xIdyA2VylbLnmuzkJfx+wEL2+u0v82/zznr6iK4Ne5DDlk4N/W1FnmLbIi1hy79hoq0WvYA2pBn8Tv/hUuujRfnOQedK2IUmY7ctvHXG0RmiCNLkW8qFc597dBzxEI753yC8/KFq6uBfX0Ud1XqBBcyj1+gDZ7tlj8ALnBtv45cEVcW9nXZ1XyAfna1h68U31Uqi2z8D/SwzbdviTU/SY9ra7Z/75TCdyyeu9O5+0iXqz07kEcqs+BCWaUywn/AD2Ao1lwHfOSnrXRX9BdjnQXXAI/Z7dyD6LPgwM6pzOIwckplZD5yx8Iu8s7Cbe2zsCgfuuO4Dd+18PBZ77zCDYGD4PmPpU1h/3l9/WG1hVuZxx4LxyVakYWuTry38EqcRxOyzbL3/gT75utNaXjwBZUT4LyKCcIt/InKPPjjv6qskk0WHoyTAadZp8oieGtPqKwCPmn/F24OXHOVFnYhXKwtKmtINzKiskGDKeAXN91pOweq33oAAAAASUVORK5CYII=>

[image6]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAFUAAAAaCAYAAADG+xDjAAADP0lEQVR4Xu2YSehOURjGX0PImHFhyKwQGRaibGSODSlSFrJQkpQsKCk2SlnYIBKRsrBRpqQshKSwkQghczLL7H167/3fcx93/s63+u6vnsV93nvPuffcc94ziNTU1NTEGKvqy2aLMo2NqjxXDWKzRbml2sFmGdA7H7Lp8FH1R/XX0aEgNoJ8qCgXVN8k/uyX2B3GaYniv1V74uHCrJOoHHwP6v6geu/4XdvuFlmumutcl+Ks6i2bRCeJKh5JsdeBP1uqpY8fYs/P4IAD4tdUvThQgnOqn2I/Bd8T0kOsfDQy80LiDV0YfNRANhM4JVb5esebStdVQI9AuTc5oHRX3Va140BJlor1TuaoWN0bOBBwX/WGzTwGqM6zmcJ8sRe4E1yjx76KwpVBT/gsVvYYx28vNvSvO15VDqvOsCnR6EsDeTUrnggqmsNmBtvEKjkh9sEd4+HKLBQr957jIZdPcK4bYYWqg3O9WPVLdVnV2fGZ3pLcwzNBPuzJZgaDJfq7lXJNCvg5bq+ZJ9bQzQITIupCo+VxV2y5WYgpUqFrS/6QqUpY7lPVXor5or/qgdgomESxNE6qVrGZxiwp3zhI6C/FnptMsUZ5IlYuUpI7VH2C/Iw6yqS8A6qNbKaxSMo16lfVErEUgHyENV632B2N8U7KvU9Z9omVv5V8TNajyHPZrdrJZhrTpfhHIFWsda7DBflqx2uUZqUVsEWs7P0cUDaxQRyU/Hva6CPFPgK7LRTsguFZpBG6qMaxmQLKwpq5DONVy9gksClB2Tc4IDa0877hkmoBm1lgnYnunwZ2OdjJJC2dijTqRbG0MZoDRPiTrnIgh7x3mCiWptAx+Dv7iT37jHzmsfz/bCZrVLvIQwNgO4cZEkKjYBIJWSm2pfsUxLFwT9riAZSPiS08K2Bmii1v3LLQCEPdmzLA+QF2PEM4EPBdLP+HjR8Ka0+cI+C9s06ksBPL+mmJ4OWvsOmZzaojbHoEvXw4m57AOUHpRgX4Y0kJ3BeY1YucLVRlOxseQYPm5exEjokN8WZxnA2PYBJEumgGOMRJm08KgeGD80bfDGPDM1hr4+DFN2GubxjMgu4pUSvzSOwQpqampiaPf5cZyxYHH5TFAAAAAElFTkSuQmCC>

[image7]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAM0AAAAaCAYAAAAUh9j+AAAFdElEQVR4Xu2ad+gkNRTHn/WwYDkrdsUuFuwNO9ixd9SzoaiIKGJXrNhFPVGxoYIIig1sh+CPU1CwK4qCen+I2Hvvvs8l+U323WyZ+e1md7x84MtOXmZ3U16Sl8yIZDKZTCaTyWQyjWNea8g0js2tITM4LlfNY42ZxvG66jJrzPSfX1X7WmOmsRyo2tUaM/1jYdU0a8w0ni9UC1hjZuLMqfpQNYfNyDSe91VfW2Nm4uyp+tcaM/8LLpQ+9u0aqnWM7QRvn934QfWXNXo4FDhJtbTNUBa0hoQcoLpItbbN6AOj5huLiavrMTajBxZS/S19iCJuUn0kbgSeF9lJfx+lZxeo9xvWKK7BX1VNl1kHFRvMx4wtBYuqbhNXrtvFDfhTWu6YGKPmG9QVp6euT0u9ur6tWs8aqzC3and/bRviG28bVQ4Wt1lvJxr1KdWTqidUD0lvm0DqfJ81imsbVpO7pLVd2AN9qzoosqWAmZ5yHBnZSM+I0hNhlHyDun4urXVl30ldq64a90u9VWqcHcR1OlhnuVGGM5sMG9qBulvu8J9sJGOH2dCnl4lsKXhB9YyxvaTazdjqMkq+QV3tIL1O6tX1ZtWZ1lgH4vTvpPXp9yOqk6N0HahUlRl4kupSa0wMndOpDOSzigUe97ZunFNBe/vvtONecf85n80YAHV8g7DR1qmTukFdf7PGmlyhutIa6zBNZg1JflItYWyDZkdxYdcwoYOYjcqYS1z+sZGN0KyXQdNP3pV0/zkKvkFdx6yxJreqzrbGqiwprlCbGTtPUAObqLbx11NVR0V5sILqFmmNOTlhOStKb6S6wV+vqrpE3O8CcenxqrfEfe8wb+/E4qotK4gwqhdoC/ZBZbACMOvGcP9n4kKZL03eoGDj327QbOU/GeCEUYeIe/fqmvE7Cjht4+StHb34RgooQ5mjh7rim3F0wN5zuygdwySwlzVWhc7+RYoCADFf2GBxxPeouNdK2ASv69OBU1WfqNYXF/dP9nYG1vPhJuVZ1bXiKs9m7DjVPz5vfnHLJo1zgbTO5KmhDDwEK2Nn1e9ShCp8cv/Dqq2l/NRtEFwv5YOG/vlAXN/dqdpC3GnRK6o9VJsWt86E3yj7nUA330gFZXzA2AjlqSuPAZgcGDRhD8ZJ5jv+2sJ3lrXGOuDoFOxjcUt/3LjEtJyk4OAMIOD04QhxA4WTqQCFflDcXoaz/bhDaGgqR7wLrDxx/sUmPSzukc7lwAFpix/FlZlVifv5XsqXO1ndGcBs/n9WvSiFM08R9yoQhIG8nP+M4SDhK9XKNiOik2+kgroyAVNX6omITGA1cX73qU8D5bXRELDCdOrbyiwv7sSEAVLGm9E1M922/pPZN7CxuPANrlL9GeUB4VeADWBcgemq96L0sCA07NawxPPBKYFOHQYcBNAPYTKz4PBhNW8HDofjdaKbb6SCuu5kjeLKFvcZ16tE6cDV0r1v+wYP7/b31+H5ABAfBmhQQgGWTeCe/cStPLCPtwW4PkPcbMcMSfpQ1eriHqoNE0LHw62xQZyoulvcppeHgcAqGMKXmPOtoYHgQ6yCQMhsDy4C+Bh7vCRwRHe6vx5TPeevt5dilmIUx6sRR4RUgHuAVemPIntmBTaQotNIszGlAcpmiZTgYK9J+ti9X7D/JGzmgSBvCcC5RfY4a0na5y2Dgv0bhzFwmuroKC9AX74siUJoXh8Jr42UbaAozJrWKC50WDFKLyXuRCfArLdSlOZ3hj1YYlhd2QQ3FU6+Au3CKg4H4j5pKhwkAVEOk52FQ5qkfUnDJosDR4wpUoSbmdGFvfMi4o7Py3x1hvT2GKNvEIqNSbUn+5lMSjhE4ph5F5uRyWQymUyz+A/AECxW8+2gcwAAAABJRU5ErkJggg==>

[image8]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAOQAAAAmCAYAAADUdzcyAAAG00lEQVR4Xu2cd+gcRRTHn72hKHZF8zMqJBbsBWwYsCPGEo2o+IstNrA3FIOiRrEhdlFD7NhFkdiIiQgq9j9ERKNGUbBjw67zYWb8vZ27397dXtv77fvAY2fe7JV9O+U7s3MnYnSDrZ3tY1Z5M0rAcs6eFN8oJ5pV2owSsI6zo1OnYRj9YZKzFVKnYRi9Z1Vnl6ZOwzD6w2bOnk+dhmH0hyudXZM6DcPoPYs4+8DZxmlBE5zm7B1nbzk7ISkzarF4GQ1Zytn81NkkM8U/LrnN2b9JmVGLxctoCM+dJqTOJtjS2S/OFg35p5ydM1JsJFi8jKYourqK1J2q8o84O0DljSwWL6Mhmzr7NXUW4CwxCdYKFi+jLjOczUudBfjR2QWpc0A5NHV0gbEUL6OD/OVsp9TZAss7e0XlJ6v0ILKEdHfkGmvxMjrMs6mjRR53tofKT1HpQYQV5242yLEWrxo+dzbb2SfOxjv70Nktzp5Q5xj1IV6s/NXjemcLxFfOC5Wf/M8hvXPIa1smlA0qfP8iDbKq8arh5nDk4n53trSz/Zz97Wy1eFIJmd6ireJf1lEOc7ZY6gy8KX5/K3H9SvljRRqrFG2QVY1XBhoe0Ai56GNCftjZ7iFdFIL7QupswLKpo48cmTrq8HrqCOwqI8/KiOu9qoztdbHHH4sUaZBVjlcGGiKwKEEg1lJl7bKXsz9SZw7MPT5OnX3kUxldjsL+MnqHw7XAyuLjuq8qO9fZXJUfZM53dn9iD4q/5tSPXexfVkNV4tU0z8mIdO0X3KxWe9Zuca347zInLVC85Gxa6kx4RrK9PdDbr5H4WgX10eoPodlu1guKjJCRKsarBpap2Y50SFoQ2MbZFSHN5umjxO+YiKzr7GTxMjfKDkZeerbVQx6uEz8pX1/8dqftgp/34j3fdfaDs8ODvxFftmhRnjfiCPF/w8EcOk8qLZT8v2ogrmwYSDdAU+naBfXRyrM+RqCiu4lapWiDrGq8aqDh5AVwN/ESIq58kY7n89qtQppFEyox84F7xE/S4/MiGvTB4l8XGzPpi0I65vW2qH6xufi5LHKb66kHCznTJX+Fj86JCqafUZ4Z/L0G9dHJ6UgeRRtkVeNVAxt08wK4uPgGxbAPw+LP5we5PBSP0NAI6N7ONgjnnB7KThQ/QurzKcev82uqfL/5Sfx34vpTDhSvHBpxn7M7Q5oO6TtVBrzHLiF9g3iloEF9MJUYVr7jxXeEEea5xBZQH5dIVn3QcaA+eN1o6oOH7VeLbwwopcuzxS1RtEHCIMSL+sDqupbRQyrdNuMkX6Nzs/5U+TfESzmOOvB6byEjCLJP84/4H/FG3lZpJC4/pykT8ZnXHYmfeLCpWcvxPPjjq0lS27CRRKgPPkOrDzozwK/VB5UP9QGoj8j24isvD8ypUHHFPMJr8hrIrTKyiPKRsyXF35uiK97tNEgoe7zuDsdXw3FbyT+/4+wp2Q+kYZ0iXtt/rfz0KvNDGs1+kGT/8In3YPSEDcX3WsgRjCDQ68CN4dhvthC/X/IhyVZO/nNznsoX5STxlY54avUxTbz6eDr4gIrzqPj4bSTZ+0EZPf5KIY/k1uVMC/IqzKnhyOujRM9bXW5Euw1yNMoSLzqACc7ODvlGU76OQ0/A7h2Ws18TP/mOzBAvHThHy81NxK+WURZ5TKXpwfj/GUYaoOE+LOXbHYTkZieTXoa/XbLX1Q6MtuxQiaA6VgzHWGEA9UEHB19IVn3wqIBKGmE00OrjN2lOfaRTijJSlnjxeREWRJHaPYObxKi1tviLT6G3qLdEPC7JI2M1Q5JdrR2v0mWBkYIbdJfyzZKRkb5dUB9TQhrVECuKXllkVEB9xGfG9MZUNjowmBx8EdL02uyxRX2QR33w/lF96CnKTeIVz3syUtHKeC+gDPECdrRFOP84le8q6Hk+cIe0oCKgBrj+BSFPD83o2KnFJ5QFSgL1cZ5k1QdqhM+iXH8eCx34IigNrT4WBl9cAX5ffGWM8ymgEbKYAUg7PmdH8a+dI+X90W8Z4gXsYmMuiaL7TPm7Dr3Gi85eTvxVgRGcBvl9yDMfYYdOJ0CmR4mI+kjhs1EfKfT8Wn2wuKTVB738kMrzPvVGvJkqvV44piqmTJQlXpzPc0pWaHmvuGJr9AjmuTRKbvax0vzqaiMeEP++jLq9hgpa5sZXj7LEi+/AQhIy9Zv/zzB6Bqtp3ASOVyVl7TBXvPqYmvh7AbuRBo2yxAupzHeZJfVHZKPLMLnn+RyLO51aXTUMoyAsp1/m7FtnZyRlhmH0ATYJsMA1MS0wDKP3sAo5W2q3cxmGYRiGYRiGYVSF/wBGKuWGpMhHOwAAAABJRU5ErkJggg==>

[image9]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAACsAAAAaCAYAAAAue6XIAAAB9ElEQVR4Xu2VO0gdQRSGT9D4fmGhEFQiFhpio42gzQU7Y2MlirESDYIPsAwJYiKiiA8QRBA1YCwUrAxELRIiRgSNoKBguqBWYpkiRON/PGe8k8GN5nKLFfaDjzlzztzd2bmzs0QBAQEBAQEOybAFJmq/Er6ED65H+IhjOAMPYT48gONwwhrjC9JgocZ/4I7G+6qvqNE2hWSytdpvg+Ua+443cMtNRoFTmOsm/8FPWOEmXb7AQTcZBRLcxC1cwEw3aRMi2QIZTt5QBvs1LoH1Vo15DDtgHYVPkEfwNXyofYZ/l6dxH2y3as3wBVzX1pNXJJP1YhG+hdOwBy7DWa3x5I5IJsK5ryRH4Sf4DDbouOdwCO7BEfgUvtcaww+2AKc09oSPqjM3aREDh0lODqaT5OF4lX+bQSBe85MwlmS1n2itSVteOUM3zLb6ds0TPluz3KTDthXzZHhSo9oaQtrv1f63cOkKvgf/M4YNK06Cv6x+xFTT35PiuBGuwhMr/x1+IFlVfln55lUkK8yMUfgr2UVynVI4QLLNzD1atY0IvrG5UBxc0pg/yybPW2WTZL8ya3AFzsNUze1qy8zBHyT1YviO5MELSBYhYs5J9mwOTHdqTBHJ3+jibi0+IWzMQxj+95i7EV4986XzNR/hZ7rjmxpwH7kE8CxZiUVntM4AAAAASUVORK5CYII=>

[image10]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAGIAAAAaCAYAAABM1ImiAAAEBUlEQVR4Xu2ZeahNURTGl1nmzPN7hsxDSsj0QiSZM88Zi6KEEKKkRCFDoSiEPyhDyX+SSIiQeUqEzCUiwvpae3f3W++c8+4577rPq/2rr3v3d899d++z915r7fOIPB6Pp8TQmlVHm5606aGNpLxhNdOmJ21usDZoMw41WI+06UnEWNYQbabLKdZnbXoS845VRZvp8IvVVJuexNxjfdRmYdRmndOmp0isYf3RZmGcpvCYNpC1VJtMRVYDbf4HzGL1c9qlWCOddraoShJlSusPonjNqqlNA2LdMdY65b9lfVFecTOedZTyr8QJpp2xsjIGN1ldtBlGZwreQuVYr8z7qSRlLVaXBd/Z67SLmyOszawckr51NT7GcZE127SzySHWXG2GkUfBE4Ht/di8P0nyRy2YEHxnmuMVNz9YLVhLSPrmhoThrO5OO1tsZ63QZhjIDUETYUHMxefICZZFrJdOO5NUYD3TZgzQVz2eBaqdCRByvmpTgYMddmladKOCHXdBItefHycJBf8C7ET9e3HAd/UiuazamQA5s7B+7mKt0mYY1Sn6D+oV1sG08QqWmVdUVlh5OKGjk+5hpjxrE2ut41lw7VaScDeTdYvkYDnFvciAZ2D1talA39xwgBW5x2mvZ41htWJtcXyAMn4HyY53qcbaSXJT65HE/e+sK6z+znWas6xR2owCSbmRNg0/Kf9E4KahjRuHMGJL2HEkFdZ5kpLXTlBP1gPzOoBVy/hIosg7g1m9SAZna+8LrDnmOksl1ifWU4ouCfH91U77PaXGhj5PJLnmMGs0SUQASOYfWJ1YC40H0OfnJEXNNlY7SvXzAMlYw3jIaqLNKGZQwdVhqcw6w3pBclKsy1pJEsevm2vQOfh2wlBD25uFWrotScI8YTyAa1GNgYYkE2P9sPMJkh/6gLwVxkaSxH2b5Ma6jCBZMLafueYV/b1DMoZJrKvGL0vy/M1Wi0PNK7jvvA8C442KNIE0ptSPh9GX5DpLHskALNju+odxQxGvD5Jsd0yYBTsNYUyD3RMFKrh52lTgTNSbgp/1IPTgt11w1sBT030kOxMhCgwjCakaFC67tanAgtD3Iy2wcvdrMwY4vFxSHp5duWEC4OZgt+Dg5ZJLkqgnmzZichBPtBGT31TwMTXK8D7KA4tZbbRJktdsuMMOCgKTYMcSC0wCElBSggaILY2EZUG8tbvqLqXCFzzkiums9iRhqqX5zAUrcb42Y4IbNEh5KACWO21MQBmSkIrdAjAW/DZ8u2Cx0BC+NLj2GkmRkggkFhyIkoBqIowcyn8qt6BiQw5yaa7aLkjqRQUVUBC4oUGrH/3Gfy01bph2QR+/aTMJSModtelJGxQxQaW3x+PxlCT+AncQtN3NiQbRAAAAAElFTkSuQmCC>

[image11]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAABAAAAAZCAYAAAA4/K6pAAAA10lEQVR4Xu2SPQ4BURSFrwSdiBYtItag0KjUJKITEo1YiUX424FCNHagsAEsQGiIxN95uTGeMzOZWcB8yVe8e+7cm7w3IhF+tGAbdnws/1rdFODb8g4v8GzVGk63BxvY4yIYiX485cAmAx9cBE34gmuYoOyPORxTrSK6eU91T+owa51z8AhPEnBxXiRFNz85CEMMLkQHDCkLxfe5zCCbGZ1dVOEN7mCasiIsUc2FuSyzOc+BBLx/Cm5F/7oaZXF4FR3sy0q0YQm7sA8HcCL6jCY7ON0REcQHyE8uLAqjY0QAAAAASUVORK5CYII=>

[image12]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAI4AAAAfCAYAAAAxx/XuAAAEoUlEQVR4Xu2aZ4gsRRDHy4Q5Z8xZFMGEGd4zJ0ygqKiIGNAPImLO75uIERURURQUfSoqCCbUD2YMqJgD6Bk+mEVFxWz9rrrZmnqz7/bm9t4tM/2DP9tdze3OzFVX11S3SHvYKhpayNGqxaKx0Jx3VadEYwtZRPVWNDbgv6SnVI+rvkv9zvG6auFobCmzVZtF4yR5TXWo6/+tesn1O8EZ0bAAmSln/VO1tOvvplrB9TN7R4NyvmtvofpBtb6zdYaHokE5TnWA65P/LOf6w+JLsQjQlP1Ul6iWjwMTwLKyv+vvqnrO9WFx1ZHBBnu49ueqn1y/U/wc+ieo1pTqmk17XdcfFmPRMCBrqL5y/W9Vi7r+RHyvuiUalVfEvvtR1VFhzLOE6lmpd6xOsLLMm9SdrTox2Mdce3PVJql9jmpTN7akah+xB7qMs/MmQ3Q4SSw6HKw6RPW8VHOFVVXbz0ckt/C0VK9pG9feSXpRgXvZ0Y1lXlY9GI1iS9arMn+ngQek+nz2de1G7C69jNsr80+wk1St6MYXNKzr0XGA67o+tXdQnZzal0vvHq9TfSK9UH2E6srU5p6+SG1m8IWpzUwnOsDFqnVSe7Lw+wdGo3Jz+rxV9a/qWqm/vzHVNdGoPKM6TCzyrB3GMhep7lIt5Gw+72kE6yKzEW/mgj8Vqx1kdlF9o/pabG3ewI3NBNz8X9Eodu35us8Vews5XHWB2KzHsVZS7aXaUrWUmFPwuZbqRbGoQ/JLdMiR4hjpRQfsTeH6iHyZjdLnKumTqPGGamOp5moZJvDpwUYkJArC1mJRKcIyzm/7WhCRcKpvaRUeE/uRU53tA9Xdrj8KXB0NYk5NNOHhHat6WMxpAIe5IrUzLAl1M/syqbfPknr7oOCUn6luEss1Yn7Ddx8UbB6i0Xquf5pqT9fPcP0ZlmH+7jfVL6rfU59JNFTwXm6AGgmw5uNMo1a5nC2WW0RIAHM4zjMauC/yFc/xMq8j8Dd1DoXdOxRRqAlc24bBlpcq/qEswzhU3VsjRbuRhoeD7hGrzo4q1DW2i8Y+PBkNCWY40fROsWUgL09EB/IhosN5Yv9Mwju5EUt6v1yiCber7hUrxvHdcyqjxh1SzU9GkpwME1aH+YCGDcvpC9HYh9WjwcFaXxe9sMfoQD44bFZTLZvadfnjzqqPonEU4S0Ex3kzDgwIbzNEqqh3kth3QXw/ySA5SV0FtA4S9aLp0ZQhgcobYLzWjhJ5GS0avqbELLFCEu/9fNlt1eEZhyJZ0fSoMdRp5rj+UDyx0G4ogPEG4WnqOCStH05C74lVatsCWxq+gNpa3pb6RJgHgOPMjQOFvtyvulT1RxxoC9QEqE/cJ+YcH1eHx8vw1BYYo8p4lnTjmOZUoPj4q1jNh0p1oTAh1F9uFJto7KJPx3GOQgth15t8jc1Xdui3rQ4XCv1hI5GtC88g52wKHYdl6kzXv0rMkYhEnLWhPvajGy8UxmF3O+85waDnbAod5/1oSPBWWnd+qFAY30mPh7AGPWdT6Cg3iB0Ko46T4VzPE2IH4Th5R5+CKkdZC4VxHhGrFkcmOmdTKBQKhb78D86mckCZ1OyiAAAAAElFTkSuQmCC>

[image13]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAIoAAAAgCAYAAADNAODsAAAEs0lEQVR4Xu2bZ4glRRDHy5xzVvTOACZUzAHFFb+o6CEKKpjAnFHECGZUzKIIRhTxgx/uOO9QUUFuDRi+GMGAGFAQUQRzOGP9rO59NfVm93aej32pf/Bnu6vnzZs3U11d3dMrMvgcEg1DxEWqtaKx0JwvVUdE45DxQjR0wD9J96vuUb2R6kv7g4aZ56NhCNlJtXs0NuQDqUben1Qfu/pQc1k0zBArR8MM8KdqTVffTrWfq2dOUS0VbGOuvJ7qI9Vezjb0LIwG5RLVSa6+ryt3gxVUn0ZjQ4gOd6qOjA1TwDBxuKuvJvVD0hXRoGzmyq+LOd1IQfj0nKZaX/V3qtOzXms1d4VrxR5ap3wm9pDPl2bn+Ub1QDQqr6gOFss7uLapID+5PhqHHUJovNFnqs4K9nvTX2YPZ4uF72tUq04cIbK86hbV1c4GJHq3q24Uczoi1Tuq71THueM414FTaIN03KGq41N5Y2kl4VtJNX/gu2KS+apqfrABMyKcZUkOQKTx9+UA1TquPi3w8D+klRmjr1Sr+IOUL1Ib+l3swfSKNaTdUYBocoer4wREGSB54wGdqLog2X5QPZvKPKDNU5lINC+VnxDLCYDvPCaVm8B1LI5G5XHVtmLnJTLA063mCT5X3RaNykNijj8uky8THKR6U+w5Z55y5cbg7Vzwz7EhsYxYOzdwpdDWC3DuCNeXe/uu6S8PGWfJjsUNyz2W8ZoHNUfMITIcm8f2fJ5s38jVpwvfRyTykO+cm8q04UzLqn6cOKIFHeCcYMOxcRJYXbXItWW4ds7nr5lOdqqrd0SOGJEtxcbJfuLWaBAbXhge6Kl7Ovtd0t6jd1PdHWwwpropGpUVxcb5TmG29JLqBrFEPEepw6SVqF4u9fcfR5nl6vy2C109w/X5Wc9fYr+bzv+b2Hm6ksxmR8GzPe+rHg22XjMmlqtE4vQQ3hYbyz1EjDhLIN/YRXVGjZ1x/dhUJ3nsBHrzzsHGNH/DVH5ObBEx8kw09BqSIhzFOwXjYOPEZ4agt7AgtSToTT7CZHCgF8XGeKasmQ/FohLh/L5kI7zPVS3IB3UJhqW3xO4z9/7karM8KO3Jbc8hHHKxJHnkIaxLfFs5or9gmjkejTXkmUcdhPS6KLSJWF7m2SLUuwFD0rqqtVW/SjWfIMf4xNX7iovFnOVdsRlCJ5AgEkYnE6EUkeGTgT+p2uO/T44WDGHvqTZVvSztM82+hrF7sqS20F1mi3UcZlx5BjQw5Hk9i039SHbiou6pI8j4+TBrC4XCpLAqy36F/8Nyqn0aigWowoCwg1g08VPFQjNIyq8S6yxDx6ViUzOWe78XezP7S+WIwnRgFrdI9bVq+9BWKEywWGwS0HcLZIX+YEfV6WLD9s2qbarNhYKxv9h7IyLKlWJLDIVCLbxIfSTYrpPqPhH2hpRhacRhxnieq89SHS3VBS3K+U1xYURhZ13eYslLRpbkeQOdNywRcR5L5cIIMx4NYhuGHk7lvaULO8sKg83WUv/OxA81vPwrjDBsbTxB6ve64ijMgNg0xeapwgjDDjj+pSNucsqwKYkd9Kx8FwptHCW2cRpwEiJPodDGbLF3P2xKqttqOVD8C7CHNiNH8EPcAAAAAElFTkSuQmCC>