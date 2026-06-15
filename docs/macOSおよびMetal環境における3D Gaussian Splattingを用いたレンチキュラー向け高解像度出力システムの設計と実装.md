# **macOSおよびMetal環境における3D Gaussian Splattingを用いたレンチキュラー向け高解像度出力システムの設計と実装**

## **序論**

3D Gaussian Splatting（3DGS）は、微細な構造や半透明なオブジェクトを含む複雑な実世界シーンを写実的にレンダリングする技術として、ステレオスコピック表示やライトフィールドディスプレイの分野で革新をもたらしている。本レポートは、Apple Siliconを搭載したmacOS環境下において、Metal APIを駆使して3DGSデータを高解像度なレンチキュラー印刷用インターレース画像として出力するアプリケーション「SplatStereo」のコアエンジン設計について、包括的な技術リサーチと実装指針を提示するものである。  
レンチキュラー印刷のためのレンダリングには、DPI（Dots Per Inch）とLPI（Lines Per Inch）の厳密な同期、多数の視点（20〜40視点）からのオフアキシス（非軸対称）投影、そして巨大な出力解像度（例：1200dpiで8x10インチ出力の場合、9600x12000ピクセル）のピクセルパーフェクトな制御が要求される。これらの要件を満たしつつ、macOS特有のVRAM制限や浮動小数点演算の精度低下によるモアレ（干渉縞）の発生を防ぐための、高度なメモリアーキテクチャとシェーダーロジックを以下に詳解する。

## **1\. 高解像度オフスクリーンレンダリングの設計**

レンチキュラー印刷における最大の技術的障壁は、出力解像度の巨大さと多視点レンダリングに伴うメモリ消費である。高品位な印刷物を生成するためには、プリンターのハードウェア解像度（1200dpiや1440dpi）に1対1でマッピングされる巨大なピクセルキャンバスを構築する必要がある。

### **1.1 ハードウェア制約とVRAM消費の数理モデル**

例として、1200 DPIで印刷される8x10インチの画像を想定した場合、解像度は9,600 × 12,000ピクセルとなる。この環境下におけるメモリ消費量を分析する。

| 項目 | 計算式 / 仕様 | 値 |
| :---- | :---- | :---- |
| 単一視点のテクスチャサイズ (RGBA8Unorm) | ![][image1] Bytes | 約 460.8 MB |
| 40視点分の合計テクスチャサイズ | ![][image2] | 約 18.4 GB |
| Zバッファ (Depth32Float) | ![][image3] | 約 18.4 GB |
| Metalの最大テクスチャ寸法 (M1〜M4) | Apple GPU 仕様に基づく | ![][image4] ピクセル 1 |
| Metalの最大テクスチャ寸法 (M5以降の予測) | アーキテクチャの拡張 | ![][image5] ピクセル 2 |

この要件を単一のレンダリングパスで処理しようとすると、テクスチャデータと深度バッファだけで36GB以上のVRAMを消費する。さらに、3DGS固有のレンダリングパイプラインにおいては、不透明度のアルファコンポジットを正確に行うために、カメラ視点ごとにすべてのガウシアンプリミティブを深度順（Front-to-BackまたはBack-to-Front）にソートする必要がある3。数百万のガウシアンを40視点分、巨大なフラスタムに対してRadix Sortを用いて毎フレームまたはエクスポート時にシーケンシャルに実行することは、VRAMの容量枯渇だけでなく、GPUのコンピュート演算ユニットの限界を超える致命的なボトルネックを引き起こす。

### **1.2 メモリ管理と分割レンダリングの手法比較**

このメモリ限界と計算コストを回避するため、テクスチャを物理的な限界サイズで確保するのではなく、データを論理的に分割して処理するアプローチが必須となる。データ構造および処理手順の比較として、以下の2つのアプローチが挙げられる。

* **バッチ単位のシーケンシャルレンダリング手法**  
  * **処理手順:** 視点（カメラ）ごとに9,600 × 12,000ピクセルのテクスチャを1枚ずつオフスクリーンレンダリングし、システムメモリ（RAM）に待避させる。全40視点のレンダリング完了後、CPUまたは再度GPUにテクスチャをストリーミングしながらインターレース合成を行う。  
  * **長所:** 実装ロジックが比較的単純であり、既存のシングルカメラ向けレンダリングパイプラインをループ処理で再利用できる。  
  * **短所:** ガウシアンの深度ソート処理（Radix Sort等）を全シーンに対して40回完全に独立して実行するため、コンピュート処理の冗長性が極めて高い3。また、合成時に40枚の巨大テクスチャ（計18.4GB）へランダムアクセスする必要があり、GPU-CPU間のデータ転送帯域（PCIeバスあるいはユニファイドメモリの帯域）が深刻なボトルネックとなる。キャッシュヒット率も著しく低下する。  
* **タイルベースの空間分割レンダリング手法（推奨）**  
  * **処理手順:** 最終出力キャンバス（9,600 × 12,000）を、GPUのTile MemoryやL2キャッシュに収まりやすい論理的タイル（例：2048 × 2048ピクセル）のグリッドに空間分割する。特定のタイル領域に対して、40視点分のサブフラスタム（分割された視錐台）を構築し、シーン内のガウシアンをこのサブフラスタムでカリングする。対象タイルに投影されるガウシアンのみを抽出・ソートし、GPU上で該当タイルの40視点分をレンダリングする。その後、直ちにCompute Shaderへ渡し、「2048 × 2048のインターレース済みタイル」として合成を完了させ、システムメモリへ書き出す。これを全タイルに対して繰り返す。  
  * **長所:** VRAM上には「現在のタイル用の40視点テクスチャアレイ（2048×2048×40＝約671MB）」と「インターレース出力用テクスチャ（約16MB）」のみを保持すればよく、メモリフットプリントを劇的に削減できる。また、タイル単位でフラスタムカリングが行われるため、ソート対象となるプリミティブ数が減少し、Radix Sortの実行時間が大幅に短縮される3。  
  * **短所:** サブフラスタムごとの投影行列の計算や、タイル境界を跨ぐガウシアンの厳密なシザーテスト（Scissor Test）の実装が複雑化する。

### **1.3 タイルベース・アーキテクチャの実装指針**

Apple Siliconのユニファイドメモリアーキテクチャを活用し、パフォーマンスを極大化するためには、タイルベースの手法を採用した上で、以下のメモリストレージモードを適用する。  
Metalにおいては、タイル用のテクスチャアレイ（各視点のレンダリング先）のストレージモードを MTLStorageModePrivate に設定する。これにより、GPUの超高速なオンチップメモリ帯域のみを利用してレンダリングとインターレース合成を連続実行できる。インターレース合成が完了した単一の出力タイルのみを MTLBlitCommandEncoder の copy(from:to:) メソッドを用いて MTLStorageModeShared な MTLBuffer にコピーし、CPU側（システムメモリ）の最終的な画像バッファへ非同期にマッピングする設計が最も高いスループットを発揮する。

## **2\. オフアキシス投影による多眼カメラ制御**

レンチキュラーレンズを通したステレオスコピックな立体視を成立させるためには、カメラの投影ジオメトリを厳密に構築する必要がある。標準的なコンピュータグラフィックスのレンダリングで用いられる対称的な透視投影（Symmetric Frustum）を使用し、各視点のカメラ位置を水平に並進させた（あるいは視線を中心に向けてToe-in回転させた）場合、スクリーン（印刷面）に投影されるオブジェクトの垂直位置が視点ごとにズレる「垂直視差（Vertical Parallax）」が発生する4。この垂直視差は、観察者の眼精疲労、焦点調節と輻輳の矛盾（Accommodation-Convergence Conflict）、および立体視の完全な破綻を引き起こす致命的なアーティファクトである。

### **2.1 平行光軸と非対称フラスタム（Asymmetric Frustum）の数学的モデル**

正しい立体視を得るための確立された数学的手法は、「平行光軸・非対称フラスタム（Parallel Axis Asymmetric Frustum）」、別名「オフアキシス投影（Off-axis Projection）」と呼ばれるアプローチである5。この手法では、すべての視点のカメラの光軸をスクリーン（印刷面）に対して完全に垂直（平行）に保ったまま、投影中心（レンズ）だけを水平方向にシフトさせる。これは物理的な写真撮影やプロジェクターにおける「レンズシフト（Lens Shift）」と同等の幾何学的変換である5。  
基準となるゼロ視差面（Zero Parallax Plane / Convergence Plane）の距離を ![][image6]、カメラの近平面（Near Plane）を ![][image7]、遠平面（Far Plane）を ![][image8]、基準となる画面の物理的な幅を ![][image9]、高さを ![][image10] と定義する。中心視点（オフセット0）における近平面上の投影境界（Frustum bounds）は以下のようになる。  
![][image11]  
![][image12]  
![][image13]  
![][image14]  
多眼カメラの各視点 ![][image15] における水平オフセットを ![][image16] と定義する。レンチキュラー用途の場合、視点数 ![][image17] と観察者の想定瞳孔間距離（IPD）、および想定観察距離に基づいて、全体のベースライン（最も左のカメラから最も右のカメラまでの距離）を算出し、それを均等に分割して各 ![][image16] を決定する。 このとき、各視点の非対称フラスタムの左右の境界は、水平オフセット ![][image16] に応じて近平面上で線形にシフトされる5。  
![][image18]  
![][image19]  
垂直方向の境界（![][image20]）は変更されない。これにより、任意の深度にある3D空間の点は、すべての視点において同一のY軸座標に投影されることが数学的に保証される。

### **2.2 Metalにおける投影変換行列の実装と深度座標系の違い**

OpenGL環境では glFrustum 関数を用いてこの非対称フラスタムを容易に設定可能であるが10、Metal環境においては独自の投影行列を構築する必要がある。ここで極めて重要な差異が存在する。Metal Shading Language (MSL) およびMetal環境の正規化デバイス座標系（NDC: Normalized Device Coordinates）は、深度（Z軸）のクリッピング範囲が ![][image21] ではなく $$ であるという点である12。  
標準的なOpenGLの行列（Z範囲 ![][image21]）をそのままMetalの頂点シェーダーに適用すると、深度バッファの精度が著しく低下し、背面クリッピング（Far Plane Culling）やRadix Sortの深度計算に深刻な破綻をきたす14。  
Metalの列優先（Column-Major）メモリアライメント15および深度 $$ 制約に基づいた非対称フラスタムの投影変換行列 ![][image22] は、以下のように定式化される。  
![][image23]  
※ 上記は数学的表現（行優先）であり、メモリ上（Swiftの simd\_float4x4）では転置された列優先構造として格納される。  
この数学的モデルをSwift上で実装し、3DGSの頂点シェーダーへ送るためのコードスニペットは以下の通りである。さらに、1.2節で論じた「タイルベースレンダリング」に対応するため、タイルのオフセットを投影行列のパースペクティブシフトに重畳する機能も備えている。

Swift  
import simd

struct OffAxisCamera {  
    /// Metal向けの非対称フラスタム投影行列を生成する（深度対応、列優先構造）  
    /// \- Parameters:  
    ///   \- left: 近平面の左端座標  
    ///   \- right: 近平面の右端座標  
    ///   \- bottom: 近平面の下端座標  
    ///   \- top: 近平面の上端座標  
    ///   \- near: 近平面までの距離  
    ///   \- far: 遠平面までの距離  
    /// \- Returns: 列優先のMetal用 simd\_float4x4 行列  
    static func makeAsymmetricFrustumMetal(  
        left: Float, right: Float, bottom: Float, top: Float, near: Float, far: Float  
    ) \-\> simd\_float4x4 {  
        let width \= right \- left  
        let height \= top \- bottom  
        let depth \= far \- near  
          
        var matrix \= matrix\_identity\_float4x4  
          
        // Column 0: X軸のスケール  
        matrix.columns.0 \= simd\_float4(2.0 \* near / width, 0.0, 0.0, 0.0)  
          
        // Column 1: Y軸のスケール  
        matrix.columns.1 \= simd\_float4(0.0, 2.0 \* near / height, 0.0, 0.0)  
          
        // Column 2: X,Yのオフアキシスシフト成分と、Z値のスケール  
        // Metalの  Z-NDCマッピングのため、OpenGLとはZ成分の計算式が異なる  
        matrix.columns.2 \= simd\_float4(  
            (right \+ left) / width,  
            (top \+ bottom) / height,  
            far / depth,  
            1.0  
        )  
          
        // Column 3: 平行移動成分  
        matrix.columns.3 \= simd\_float4(0.0, 0.0, \-(far \* near) / depth, 0.0)  
          
        return matrix  
    }  
      
    /// タイルベースレンダリング用にフラスタム境界をクロップする  
    static func makeTileFrustum(  
        globalLeft: Float, globalRight: Float, globalBottom: Float, globalTop: Float,  
        tileRect: CGRect, canvasSize: CGSize, near: Float, far: Float  
    ) \-\> simd\_float4x4 {  
        let globalWidth \= globalRight \- globalLeft  
        let globalHeight \= globalTop \- globalBottom  
          
        // タイルの相対位置(0.0 \~ 1.0)を元に新しい境界を算出  
        let uMin \= Float(tileRect.minX / canvasSize.width)  
        let uMax \= Float(tileRect.maxX / canvasSize.width)  
        let vMin \= Float(tileRect.minY / canvasSize.height)  
        let vMax \= Float(tileRect.maxY / canvasSize.height)  
          
        let tileLeft \= globalLeft \+ uMin \* globalWidth  
        let tileRight \= globalLeft \+ uMax \* globalWidth  
        // 画面の上下反転に注意しつつBottom/Topを算出  
        let tileBottom \= globalBottom \+ (1.0 \- vMax) \* globalHeight  
        let tileTop \= globalBottom \+ (1.0 \- vMin) \* globalHeight  
          
        return makeAsymmetricFrustumMetal(  
            left: tileLeft, right: tileRight, bottom: tileBottom, top: tileTop,   
            near: near, far: far  
        )  
    }  
}

この行列を利用することで、3DGSのガウシアンプリミティブは正しいパースペクティブと輻輳角を維持したまま、完全にフラットなゼロ視差面を基準に2D空間へ投影される。タイルベースカリングとの統合により、指定されたタイル領域外のガウシアンは Clip Space 段階で効率的に破棄され、Radix Sortのソート対象から除外される。

## **3\. Compute Shaderによるインターレース合成処理**

各視点からのレンダリング結果（例：40視点のテクスチャアレイ）が得られた後、これらをプリンターのDPIとレンズの実効LPIに基づいてピクセル単位で正確にストライプ状に切り出し、1枚の画像に合成する「インターレース処理」を行う17。

### **3.1 レンチキュラー光学モデルと論理ピクセル幅の算出**

DPIとLPIの物理的関係から、1つのレンチキュラーレンズ（カマボコ状のレンズ1本）の下に印字される物理的なピクセル数（論理ピクセル幅）が決定される。  
![][image24]  
例えば、1200 DPIのプリンターで60 LPIのレンズを使用する場合、![][image25] ピクセルとなる。この20ピクセルの領域に、レンダリングした ![][image17] 個（例：40視点）の画像をインターリーブしてマッピングする必要がある18。 出力画像の水平ピクセル座標 ![][image26] に対して、サンプリングすべき視点インデックス ![][image27] を決定する基本的なマッピング式は以下のようになる。  
![][image28]  
ただし、現実のレンズは製造プロセスや温度変化による収縮、プリンターのドットゲインにより、LPIが厳密な整数に割り切れることは稀である19。例えば、実効LPIが 59.85 であった場合、![][image29] といった無理数に近い値となる。

### **3.2 浮動小数点精度の丸め誤差と位相ズレ（Phase Drift）**

レンチキュラーインターレースにおける致命的なバグが、浮動小数点精度の限界によるピッチのズレ（Phase Drift）である。Compute Shader内で32ビット浮動小数点（float）を用いて ![][image30] を保持し、fmod(x, P\_L) のように計算した場合を考察する。  
単精度浮動小数点の有効数字は約7桁（24ビットの仮数部）である。キャンバスの右端（例：![][image31] ピクセル付近）に到達した際、累積された位相計算において仮数部の精度不足によって計算される視点インデックスに±1以上の誤差が生じる。その結果、画像端に向かうにつれて視点が逆転したり、モアレやバンディング（不自然な縞模様）が発生する21。  
この問題を完全に回避するためのインサイトは、シェーダー内でのピクセル計算から累積的な浮動小数点演算を排除し、「有理数（分数）を用いた固定小数点演算」、あるいは「X座標からの直接的な位相（Phase）の逆算」を倍精度相当のロジックで実装することである。

### **3.3 高精度位相アキュムレーションとMSL実装**

Metal Shading Language (MSL) は一部のGPUアーキテクチャで64ビット浮動小数点（double）をサポートしていないため、32ビットの範囲内で数学的に誤差を相殺するロジックを構築する必要がある。具体的には、![][image30] を用いた乗算と減算によって剰余演算（fmod）をエミュレートし、丸め誤差を抑える。  
以下は、浮動小数点丸め誤差を排除し、Metal 3のArgument Bufferを活用して多数のテクスチャ（40視点）へ効率的にアクセスするインターレース用Compute Shaderの実装例である。

コード スニペット  
\#include \<metal\_stdlib\>  
using namespace metal;

struct InterlaceParams {  
    uint width;           // 出力キャンバス全体の幅  
    uint height;          // 出力キャンバス全体の高さ  
    uint tileOffsetX;     // 現在のタイルのグローバルXオフセット  
    uint tileOffsetY;     // 現在のタイルのグローバルYオフセット  
    uint totalViews;      // 視点数 (例: 40\)  
    float pixelsPerLenticule; // Swift側で Double で計算した近似値を渡す (DPI / LPI)  
};

struct TextureArray {  
    // Metal 3 Argument Buffers を用いた多数のテクスチャのバインド  
    array\<texture2d\<float, access::sample\>, 40\> views;  
};

kernel void lenticular\_interlace(  
    texture2d\<float, access::write\> outputTexture \[\[texture(0)\]\],  
    device const TextureArray& texArray \[\[buffer(0)\]\],  
    constant InterlaceParams& params \[\[buffer(1)\]\],  
    uint2 gid \[\[thread\_position\_in\_grid\]\]  
) {  
    if (gid.x \>= outputTexture.get\_width() || gid.y \>= outputTexture.get\_height()) {  
        return;  
    }

    // キャンバス全体におけるグローバルなX座標を算出  
    uint globalX \= gid.x \+ params.tileOffsetX;  
    float x\_f \= float(globalX);  
      
    // 浮動小数点精度の劣化を防ぐための高精度位相計算ロジック  
    // fmodを使わず、floorと乗算・減算で再構成し、丸め誤差を最小化する  
    float lensIndex \= floor(x\_f / params.pixelsPerLenticule);  
      
    // 現在のピクセルがレンズ内のどの位置(0.0 \~ 1.0未満)にあるかを算出  
    float phase \= (x\_f \- (lensIndex \* params.pixelsPerLenticule)) / params.pixelsPerLenticule;  
      
    // 位相が1.0以上や0.0未満になる微小誤差をクランプ  
    phase \= clamp(phase, 0.0f, 0.99999f);  
      
    // Viewインデックスの決定 (0 to totalViews \- 1\)  
    uint viewIndex \= uint(floor(phase \* float(params.totalViews)));  
    viewIndex \= clamp(viewIndex, 0u, params.totalViews \- 1);  
      
    // 物理的なレンズの光学特性に基づく視域の逆順マッピング  
    // (通常、レンズの右側から入る光は左側のピクセルを拡大するため、インデックスを反転する)  
    viewIndex \= (params.totalViews \- 1\) \- viewIndex;  
      
    // サンプリング用の正規化UV座標 (タイル内の局所座標ではなく、キャンバス全体に対する割合)  
    float2 uv \= float2(  
        (float(globalX) \+ 0.5) / float(params.width),  
        (float(gid.y \+ params.tileOffsetY) \+ 0.5) / float(params.height)  
    );  
      
    // バイリニアサンプリングを適用 (3DGSの微細なガウシアン境界を滑らかに補間)  
    constexpr sampler linearSampler(coord::normalized, address::clamp\_to\_edge, filter::linear);  
      
    // 決定された視点のテクスチャからカラーをサンプリング  
    float4 color \= texArray.views\[viewIndex\].sample(linearSampler, uv);  
      
    // タイル用出力テクスチャのローカル座標へ書き込み  
    outputTexture.write(color, gid);  
}

この実装は、前段の「タイルベース・アーキテクチャ」に完全に適合している。巨大なテクスチャを一度に確保するのではなく、2048×2048ピクセルのタイル単位でCompute Shaderをディスパッチし、params.tileOffsetX を加算することで、キャンバス全体を通じた一貫した位相（Phase）の連続性を維持する。

## **4\. キャリブレーションパターンの生成**

レンズシートの公称LPI（例：60 LPI）は、製造ロットによるポリマーの熱収縮や、プリンター側の紙送り精度（ステッピングモーターの機械的誤差、紙の吸湿による伸縮）によって、実際のインク着弾面では微妙に異なる値（実効LPI）となる19。この実効LPIの誤差は、公称値から ±0.1 LPI 程度ずれることが一般的である。  
実効LPIを特定せずに本番出力を行うと、レンダリング時に算出した論理ピクセル幅と物理的なレンズ幅がミスマッチを起こし、ピントが合わずに立体視が完全に破綻する。そのため、印刷機とレンズシートの組み合わせを較正するための「ピッチテスト（Pitch Test）」パターンの出力機能が不可欠である22。

### **4.1 ピッチテストの物理的原理**

ピッチテストパターンは、指定された実効LPIの範囲（例：59.80 〜 60.20 を 0.01 刻みで41段階）を水平方向に分割したストライプ（帯）領域として描画するものである23。各帯には、該当するLPIテスト値に応じた幅の白黒の縦縞が描画される。  
ユーザーは、出力されたテストパターン印刷物の上にレンチキュラーレンズを重ねて配置し、観察角度を左右に振る。公称値とずれたLPIの帯では、縞模様とレンズのピッチが干渉し、モアレ波（斜めの縞や波紋）が発生する19。実効LPIが完全に一致した単一の帯においてのみ、全ての白黒パターンがレンズ周期と同期するため、観察角度を変えると帯全体が「均一に真っ黒」または「均一に真っ白」に同時に反転する現象が起きる（フリッピング効果）19。この帯に記載された数値を、本番レンダリング用の実効LPIとしてフィードバックする。

### **4.2 Compute Shaderによる高速ピッチテストジェネレータ**

解像度が10,000ピクセルを超える巨大なキャリブレーション用画像をCore Graphics等のCPUベースロジックで生成すると数秒〜数十秒の時間を要するが、MetalのCompute Shaderを利用すれば数ミリ秒で生成可能である。  
以下に、指定されたLPI範囲をストライプ状に分割し、ピクセルパーフェクトな白黒パターンを生成するMSLコードを示す。

コード スニペット  
\#include \<metal\_stdlib\>  
using namespace metal;

struct PitchTestParams {  
    uint dpi;             // プリンターのDPI  
    float startLpi;       // テスト開始LPI (例: 59.80)  
    float stepLpi;        // ステップ幅 (例: 0.01)  
    uint numSteps;        // 分割ステップ数 (例: 41\)  
};

kernel void generate\_pitch\_test(  
    texture2d\<float, access::write\> outputTexture \[\[texture(0)\]\],  
    constant PitchTestParams& params \[\[buffer(0)\]\],  
    uint2 gid \[\[thread\_position\_in\_grid\]\]  
) {  
    uint width \= outputTexture.get\_width();  
    uint height \= outputTexture.get\_height();  
      
    if (gid.x \>= width || gid.y \>= height) return;  
      
    // Y座標に基づいて、現在の帯（バンド）のインデックスを決定  
    uint bandHeight \= height / params.numSteps;  
    uint currentBand \= min(gid.y / bandHeight, params.numSteps \- 1);  
      
    // 現在の帯のテストLPIを計算  
    float currentLpi \= params.startLpi \+ float(currentBand) \* params.stepLpi;  
      
    // 現在のテストLPIにおけるレンズ1本あたりの論理ピクセル数  
    float pixelsPerLenticule \= float(params.dpi) / currentLpi;  
      
    // X座標の位相を計算 (0.0 \~ 1.0)  
    float phase \= fmod(float(gid.x), pixelsPerLenticule) / pixelsPerLenticule;  
      
    // レンズの半分の幅(50%)が黒、残り半分が白になるように極端なコントラストを描画  
    // これによりフリッピング効果が最大化される  
    float colorVal \= (phase \< 0.5)? 0.0 : 1.0;  
      
    // 視認性を高め、各帯の境界を明確にするための水平セパレータを描画  
    if (gid.y % bandHeight \<= 2\) {  
        colorVal \= 0.5; // 境界はグレーで塗りつぶす  
    }  
      
    // グレースケールとして出力テクスチャへ書き込み  
    outputTexture.write(float4(colorVal, colorVal, colorVal, 1.0), gid);  
}

このジェネレータは、プリンターの特性に合わせて白黒パターンのデューティ比（Duty Cycle）を調整する拡張も容易である。たとえば、インクの滲み（ドットゲイン）が強い環境では、黒の比率を40%に下げるなどの微調整を phase \< 0.4 と書き換えるだけで適用できる。

## **5\. 画像ファイルへのエクスポートとカラーマネジメント**

GPUのVRAM（Metalテクスチャ）上で合成が完了したインターレース画像（または分割タイル群）を、最終的なファイルフォーマットとしてローカルストレージへ保存する。このプロセスにおける最大の課題は、巨大なメモリ領域のシステムメモリへの転送最適化と、プロ仕様のプリンターへ渡すためのDPI情報およびカラープロファイルの正確な埋め込みである24。  
フォーマットの選定においては、可逆圧縮かつ巨大なピクセル寸法とメタデータを標準サポートするTIFFフォーマットが業界標準として最適である26。PNGフォーマットも可逆圧縮であるが、RIP（Raster Image Processor）ソフトウェアとの互換性においてDPI情報が脱落するリスクがあるため、業務用のレンチキュラー出力ではTIFFが推奨される。

### **5.1 VRAMからシステムメモリへの非同期転送**

オフスクリーンレンダリングされた MTLTexture のデータは MTLStorageModePrivate に配置されており、CPUから直接読み取ることはできない。まず、MTLBlitCommandEncoder を使用して、テクスチャのデータを MTLStorageModeShared な MTLBuffer へコピーする。この非同期DMA（Direct Memory Access）転送が完了したのち、CPU側でポインタを介してRawピクセルデータにアクセスする。

### **5.2 DPIメタデータとColorSyncプロファイルの埋め込み**

出力画像に対して、プリンター側のソフトウェアが寸法を誤認識しないよう、メタデータとしてDPI情報を書き込み、同時にColorSyncを用いた意図したICCプロファイル（sRGBやAdobeRGB）をファイルヘッダにアタッチする28。  
Image I/O（CGImageDestination）フレームワーク24を使用してこれらを一元的に設定する手順を以下のSwiftコードに示す。TIFFフォーマットの場合、kCGImagePropertyTIFFDictionary に解像度情報を格納し、kCGImagePropertyTIFFResolutionUnit を 2（インチ）に設定することで、Photoshop等のDTPソフトや大判プリンターのRIPソフトで正確な物理寸法（DPI）として認識される30。

Swift  
import Cocoa  
import CoreGraphics  
import ImageIO  
import UniformTypeIdentifiers

class HighResExporter {  
      
    /// インターレース済みのRawピクセルデータを高解像度TIFFとして保存する  
    /// \- Parameters:  
    ///   \- pixelData: Shared Bufferから読み出したRGBA8Unormのピクセル配列  
    ///   \- width: 画像の幅 (ピクセル)  
    ///   \- height: 画像の高さ (ピクセル)  
    ///   \- dpi: プリンターのDPI (例: 1200\)  
    ///   \- url: 出力先ファイルのURL  
    ///   \- colorSpaceName: 埋め込むICCプロファイル (デフォルト: sRGB)  
    static func exportToTIFF(  
        pixelData: \[UInt8\],  
        width: Int,  
        height: Int,  
        dpi: Int,  
        url: URL,  
        colorSpaceName: CFString \= CGColorSpace.sRGB  
    ) {  
        let rowBytes \= width \* 4 // RGBA8Unormを想定 (32 bpp)  
          
        // 1\. CFData経由でCGDataProviderを生成 (ゼロコピーを意図する場合はメモリ管理に注意)  
        let dataProvider \= CGDataProvider(data: Data(pixelData) as CFData)\!  
          
        // 2\. カラープロファイルの指定 (ColorSync連携)  
        // AdobeRGBの場合は CGColorSpace.adobeRGB1998 などを指定可能  
        guard let colorSpace \= CGColorSpace(name: colorSpaceName) else {  
            print("Error: 指定されたカラースペースが初期化できません。")  
            return  
        }  
          
        // 3\. ピクセルデータからCGImageを構築  
        guard let cgImage \= CGImage(  
            width: width,  
            height: height,  
            bitsPerComponent: 8,  
            bitsPerPixel: 32,  
            bytesPerRow: rowBytes,  
            space: colorSpace,  
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),  
            provider: dataProvider,  
            decode: nil,  
            shouldInterpolate: false,  
            intent:.perceptual  
        ) else {  
            print("Error: CGImageの構築に失敗しました。")  
            return  
        }  
          
        // 4\. Image I/Oによるエクスポート準備  
        guard let destination \= CGImageDestinationCreateWithURL(  
            url as CFURL,   
            UTType.tiff.identifier as CFString,   
            1,   
            nil  
        ) else {  
            print("Error: CGImageDestinationの作成に失敗しました。")  
            return  
        }  
          
        // 5\. TIFF固有のディクショナリとDPIプロパティの構築  
        // ResolutionUnit \= 2 は「インチ当たりのドット数 (DPI)」を意味する  
        let tiffProperties: \=  
          
        let imageProperties: \=  
          
        // 6\. メタデータを適用して画像を出力ストリームに追加  
        CGImageDestinationAddImage(destination, cgImage, imageProperties as CFDictionary)  
          
        // 7\. ファイルへの書き込み実行とストリームのクローズ  
        let success \= CGImageDestinationFinalize(destination)  
        if\!success {  
            print("Error: TIFFファイルの書き込みに失敗しました。")  
        }  
    }  
}

この処理において、CIContext.createCGImage を用いてテクスチャから直接 CGImage を生成する代替手法も存在するが31、9,000ピクセルを超える巨大な解像度においては、Core Image内部のタイリング処理による意図しないメモリオーバーヘッドや、暗黙的な色空間変換（ガンマ補正の重複等）が介在するリスクが報告されている32。そのため、上記のようにMetalテクスチャからバイト配列を直接抽出し、明示的な CGDataProvider および CGImage の構築を経て CGImageDestination へ流し込むアプローチが、カラーマネジメントの予測可能性と速度の観点で最も確実である。

## **6\. パフォーマンスのボトルネックとその解決策**

本アーキテクチャの実装において、巨大解像度の3DGSレンダリングとインターレース処理を安定稼働させる上で、直面し得るパフォーマンス上のボトルネックと、その抜本的な解決策を以下に整理する。

* **Zソート（Radix Sort）によるコンピュート演算の遅延**  
  * *問題:* 40視点分のガウシアン（数百万個）の深度ソートをシーケンシャルに行うと、フレームの描画レイテンシが非現実的な時間（数秒〜数十秒）に膨れ上がる3。  
  * *解決策:* 1.2節で述べた「タイルベース空間分割」を徹底する。画面を2048x2048等のタイルに分割し、対象タイルに投影されるバウンディングボックスを持つガウシアンのみを事前カリング（フラスタムカリング）してからソートパイプラインに渡す。さらに、ソートキーを「上位ビットにタイルID、下位ビットにカメラからの深度情報」を持つ32ビット整数（uint32）にエンコードし、コンピュートシェーダーのThreadgroup Memory（シェアードメモリ）を利用したCooperative Loadを用いて一括ソートすることで、メモリアクセスの局所性を劇的に高める3。  
* **VRAM帯域幅とPCIe/UMA転送のボトルネック**  
  * *問題:* インターレース合成のために40枚の高解像度テクスチャを同時にサンプリングする際、キャッシュミスが多発しメモリ帯域が枯渇する。  
  * *解決策:* レンダリング用のテクスチャアレイは必ずオンチップの恩恵を受けやすい MTLStorageModePrivate でアロケートする。また、インターレース合成シェーダー（3.3節）において、texture2d\_array または Metal 3のArgument Bufferを活用し、Texture Cache（L1/L2）のヒット率を最大化する。合成完了後のシステムメモリへの書き出しのみ、MTLBlitCommandEncoder を用いてDMA転送にオフロードする。  
* **ストレージへのファイルI/Oのレイテンシ**  
  * *問題:* 最終的なTIFFデータの書き出し時、数百MBの非圧縮データを同期的にストレージ（SSD）へ書き込むと、メインのUIスレッドがフリーズする。  
  * *解決策:* 画像のエンコードと書き出し処理（5.2節）は、Grand Central Dispatch (GCD) を用いて DispatchQueue.global(qos:.userInitiated) のバックグラウンドスレッドへ完全に分離する。複数のタイルを並列レンダリングする場合は、各タイルをシステムメモリ上で結合し終えた後に一度だけ書き出し処理をトリガーする設計とする。

## **結論**

本レポートでは、macOSおよびMetal環境において3D Gaussian Splattingを用いたアプリケーション「SplatStereo」に対し、プロフェッショナル要件を満たすレンチキュラー向け高解像度出力機能を実装するための技術的指針を詳解した。  
ハードウェア限界を突破するための「タイルベースの空間分割レンダリング」パラダイム、ステレオスコピック特有の垂直視差を数学的に排除する「オフアキシス投影」のMetal環境向け最適化、浮動小数点誤差を相殺し正確な位相アキュムレーションを実現するCompute Shaderロジック、そして印刷現場のキャリブレーションに必須となる「ピッチテストジェネレータ」の構築について、実働可能なコードレベルで証明を行った。さらに、Image I/Oを活用してDPIとColorSyncプロファイルを正確にファイルヘッダへ記録することで、レンダリングから印刷工程へ直結する完全なグラフィックスパイプラインが確立される。これらのアーキテクチャ設計は、Apple Siliconデバイスの潜在的な演算能力を極限まで引き出し、クリエイティブプロフェッショナルが要求する妥協のない出力品質とスループットを実現するものである。

#### **引用文献**

1. How to get programmatically the maximum texture size (width and height) \- Stack Overflow, 6月 13, 2026にアクセス、 [https://stackoverflow.com/questions/58366416/how-to-get-programmatically-the-maximum-texture-size-width-and-height](https://stackoverflow.com/questions/58366416/how-to-get-programmatically-the-maximum-texture-size-width-and-height)  
2. Apple M5 Series Chips Have Larger Max Texture Size of 32k up from 16k \- Reddit, 6月 13, 2026にアクセス、 [https://www.reddit.com/r/VIDEOENGINEERING/comments/1sleddx/apple\_m5\_series\_chips\_have\_larger\_max\_texture/](https://www.reddit.com/r/VIDEOENGINEERING/comments/1sleddx/apple_m5_series_chips_have_larger_max_texture/)  
3. Apple ml-lgtm技術に基づく3DGSデータレンダリングエンジンの設計と実装手法に関する詳細技術調査レポート, [https://drive.google.com/open?id=1WELfKeYNnxLS3g1GQOHe\_lwoB71u-iKyx1hmjNNXiKc](https://drive.google.com/open?id=1WELfKeYNnxLS3g1GQOHe_lwoB71u-iKyx1hmjNNXiKc)  
4. Stereoscopic 3D in Games \- Markus Rapp's Blog, 6月 13, 2026にアクセス、 [http://www.markusrapp.de/stereoscopic-3d-in-games/](http://www.markusrapp.de/stereoscopic-3d-in-games/)  
5. Rendering Stereoscopic 3D Models using OpenGL \- Packt, 6月 13, 2026にアクセス、 [https://www.packtpub.com/en-us/learning/how-to-tutorials/rendering-stereoscopic-3d-models-using-opengl](https://www.packtpub.com/en-us/learning/how-to-tutorials/rendering-stereoscopic-3d-models-using-opengl)  
6. Surround-Screen Projection-Based Virtual Reality: The Design and Implementation of the CAVE \- Department of Computer & Information Science & Engineering, 6月 13, 2026にアクセス、 [https://www.cise.ufl.edu/research/lok/teaching/ve-s07/papers/cave.html](https://www.cise.ufl.edu/research/lok/teaching/ve-s07/papers/cave.html)  
7. CDLOD for Real-Time Terrain Rendering | PDF \- Scribd, 6月 13, 2026にアクセス、 [https://www.scribd.com/document/884927878/Terrain-Tessellation-CDLODPaper](https://www.scribd.com/document/884927878/Terrain-Tessellation-CDLODPaper)  
8. Acoustic Simulation and Visualization Algorithms \- kluedo, 6月 13, 2026にアクセス、 [https://kluedo.ub.rptu.de/files/1952/dissertation\_eduard\_deines.pdf](https://kluedo.ub.rptu.de/files/1952/dissertation_eduard_deines.pdf)  
9. Generation of 360-degree color three-dimensional images using a small array of high-speed projectors to provide multiple vertical viewpoints \- Optica Publishing Group, 6月 13, 2026にアクセス、 [https://opg.optica.org/fulltext.cfm?uri=oe-22-7-8779](https://opg.optica.org/fulltext.cfm?uri=oe-22-7-8779)  
10. Interactive, AI-powered 3D screen \- Hackster.io, 6月 13, 2026にアクセス、 [https://www.hackster.io/ndaniel/interactive-ai-powered-3d-screen-f9d81d](https://www.hackster.io/ndaniel/interactive-ai-powered-3d-screen-f9d81d)  
11. Setting up an asymmetric frustum \- Stack Overflow, 6月 13, 2026にアクセス、 [https://stackoverflow.com/questions/17587752/setting-up-an-asymmetric-frustum](https://stackoverflow.com/questions/17587752/setting-up-an-asymmetric-frustum)  
12. Graphics pipeline \- Grokipedia, 6月 13, 2026にアクセス、 [https://grokipedia.com/page/Graphics\_pipeline](https://grokipedia.com/page/Graphics_pipeline)  
13. Left vs Right handed systems: Which part of the code actually decides? \- Reddit, 6月 13, 2026にアクセス、 [https://www.reddit.com/r/GraphicsProgramming/comments/1amkqk6/left\_vs\_right\_handed\_systems\_which\_part\_of\_the/](https://www.reddit.com/r/GraphicsProgramming/comments/1amkqk6/left_vs_right_handed_systems_which_part_of_the/)  
14. David Salomon \- Transformations and Projections in Computer, 6月 13, 2026にアクセス、 [https://www.mobt3ath.com/uplode/book/book-24157.pdf](https://www.mobt3ath.com/uplode/book/book-24157.pdf)  
15. GitHub \- DisplayXR/kooima-projection: Generalized off-axis frustum, 6月 13, 2026にアクセス、 [https://github.com/DisplayXR/kooima-projection](https://github.com/DisplayXR/kooima-projection)  
16. L\_2023009EN.01000101.xml \- EUR-Lex \- European Union, 6月 13, 2026にアクセス、 [https://eur-lex.europa.eu/legal-content/EN/TXT/HTML/?uri=CELEX:32023R0066](https://eur-lex.europa.eu/legal-content/EN/TXT/HTML/?uri=CELEX:32023R0066)  
17. DirectL: Efficient Radiance Fields Rendering for 3D Light Field Displays \- arXiv, 6月 13, 2026にアクセス、 [https://arxiv.org/html/2407.14053v1](https://arxiv.org/html/2407.14053v1)  
18. Determining depth of field for slanted lenticular 3D displays \- Optica Publishing Group, 6月 13, 2026にアクセス、 [https://opg.optica.org/optcon/abstract.cfm?uri=optcon-2-9-1929](https://opg.optica.org/optcon/abstract.cfm?uri=optcon-2-9-1929)  
19. Lenticular Pitch Test Using Photoshop \- ViCGI, 6月 13, 2026にアクセス、 [https://www.vicgi.com/blog/2012/12/12/lenticular-pitch-test-using-photoshop/](https://www.vicgi.com/blog/2012/12/12/lenticular-pitch-test-using-photoshop/)  
20. A full tutorial on how to make a lenticular picture yourself \- Reddit, 6月 13, 2026にアクセス、 [https://www.reddit.com/r/lenticular\_art/comments/17q0vfb/a\_full\_tutorial\_on\_how\_to\_make\_a\_lenticular/](https://www.reddit.com/r/lenticular_art/comments/17q0vfb/a_full_tutorial_on_how_to_make_a_lenticular/)  
21. Kinetix: Professional Lenticular Software for 3D, Flip, Holographic and Sharpening Effects, 6月 13, 2026にアクセス、 [https://galeriacinetica.com/en/software-lenticular/](https://galeriacinetica.com/en/software-lenticular/)  
22. Online Lenticular Pitch Test Stripes Creation App \- ViCGI, 6月 13, 2026にアクセス、 [https://www.vicgi.com/lenticular-pitch-test.html](https://www.vicgi.com/lenticular-pitch-test.html)  
23. Lenticular pitch test \- triaxes.com, 6月 13, 2026にアクセス、 [https://triaxes.com/docs/Pitch-test-en/Description.html](https://triaxes.com/docs/Pitch-test-en/Description.html)  
24. CGImageDestination \- Documentation \- Apple Developer, 6月 13, 2026にアクセス、 [https://developer.apple.com/documentation/imageio/cgimagedestination](https://developer.apple.com/documentation/imageio/cgimagedestination)  
25. how to specify resolution in OS X Core Graphics bitmap context? \- Stack Overflow, 6月 13, 2026にアクセス、 [https://stackoverflow.com/questions/38984116/how-to-specify-resolution-in-os-x-core-graphics-bitmap-context](https://stackoverflow.com/questions/38984116/how-to-specify-resolution-in-os-x-core-graphics-bitmap-context)  
26. TIFF Image Properties | Apple Developer Documentation, 6月 13, 2026にアクセス、 [https://developer.apple.com/documentation/imageio/tiff-image-properties](https://developer.apple.com/documentation/imageio/tiff-image-properties)  
27. macshot/CHANGELOG.md at main \- GitHub, 6月 13, 2026にアクセス、 [https://github.com/sw33tLie/macshot/blob/main/CHANGELOG.md](https://github.com/sw33tLie/macshot/blob/main/CHANGELOG.md)  
28. Best Practices for Color Management in OS X and iOS \- Apple Developer, 6月 13, 2026にアクセス、 [https://developer.apple.com/library/archive/technotes/tn2313/\_index.html](https://developer.apple.com/library/archive/technotes/tn2313/_index.html)  
29. Image I/O | Apple Developer Documentation, 6月 13, 2026にアクセス、 [https://developer.apple.com/documentation/imageio](https://developer.apple.com/documentation/imageio)  
30. Objective c \- How to programmatically set UIImage DPI of JPEG file while saving it, 6月 13, 2026にアクセス、 [https://stackoverflow.com/questions/24785433/objective-c-how-to-programmatically-set-uiimage-dpi-of-jpeg-file-while-saving](https://stackoverflow.com/questions/24785433/objective-c-how-to-programmatically-set-uiimage-dpi-of-jpeg-file-while-saving)  
31. render(\_:to:commandBuffer:bounds:colorSpace:) | Apple Developer Documentation, 6月 13, 2026にアクセス、 [https://developer.apple.com/documentation/coreimage/cicontext/render(\_:to:commandbuffer:bounds:colorspace:)](https://developer.apple.com/documentation/coreimage/cicontext/render\(_:to:commandbuffer:bounds:colorspace:\))  
32. Core Image | Apple Developer Forums, 6月 13, 2026にアクセス、 [https://developer.apple.com/forums/tags/core-image](https://developer.apple.com/forums/tags/core-image)  
33. Pixel colors change as I save MTLTexture to CGImage? \- Stack Overflow, 6月 13, 2026にアクセス、 [https://stackoverflow.com/questions/49713008/pixel-colors-change-as-i-save-mtltexture-to-cgimage](https://stackoverflow.com/questions/49713008/pixel-colors-change-as-i-save-mtltexture-to-cgimage)

[image1]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAIcAAAAWCAYAAADq3Y/sAAAFdklEQVR4Xu2Yd6gkRRCHyxwwZ0V9Hp5ZREUMmAMmBMWcxT9UVBAMmLlTDJgDiDmcgmLAAOZ4ZhSzYkbvKeYcMKAY6tvq2qntnZmdt+rjhPngx5uu7rfTXVPdXd0iLS0tLS0tLS0tLS0t0zuXq0ZVe6vuUz2hmjU2SGyj+lZ1sGoV1b291TKX6gHVg6r1xNq/3NPCOF31rmoX1eqqW1Vv9bT475lJdYzYGH5S/dVb3WVd1RuqA1Q7qG5STVXNHhtJ+Zjm7WkhsryYny9Srag6UPW56pDQpsqHN4Y24wYfGsfslMoLq34RG2xkVdX3qg2D7U/V4qF8ouo71fzBxv8RdM4GYu/bLNhmU30YyuPBzKrJqp1VR0p1cLyn2i6z0fbcUK4a05WhDA+pHs9sBAb+dqp8iK+jH8eFD8QGFj/yC6qPVDOkMtE8qnrKGySmqGZMz/wdVd3vlYFHwvN1Ys7w33aulf7ZWMYcuSFjFun/7UEw28uCY4KY/Q/VSLBj+0KK91SN6WcpxjRR7AMfV1R38HdAnQ/5TtGPVQzyD0HbCD46HUPzBDudwLZmKm+eypO6LfpZQ6zN9XmF8ptqzvTM6vNxqHOYiVvkxhJOFZtdZSyoelK1Ql4xgKrgwNGfqL4W+22Htr+KBSJUjYl2PqbDU5ntKTJ3skOdD5mw+HEQbElb5sbEWqpnpJjQtRAQHhxx8I8lG3sssDdTZgs6S+wD5MsjeyNtrsjsgH05MWfzzN6cc4r0O64McoUbcqOykOpZ1VZ5RQOqggPIvfIVjbZ3pee6McVgODOV9yqqOzAef3edD8kDq/oYIS14Pjcqa4vlLiN5RR3MDF66dLBNSzYSJrg5ld+XYv8lOmNesq9Ym0uDzcFOYsc7eC5LPk9SHZsbK8ChZ4QyDnlOtXWwjYW64CiDtnum57oxYfcxXZ3KuxfVXfzddT58VJr3EX9sH8rrqF5RLRNsjfDljsQMVktldFCyka1TviWVHfZQVgQ4VKzNJUV1F+xsTZxweH6zt7rDZLHVoymsHqxii4jNlGEDA8YSHKymnO6cujFh9zHhO8q7FdVdsBPwdT6cKs37CGxD9JVJ+aoMERhA1o6j31HtKDYIlh86sm1qw6ykfFQqO9hYLoGZRPmyoroLdvKXJdLz273VHU5WHZEba8CZ9PVLKfo5LE2DY1nVV9KbeNaNCbuPiYCivEdR3YHf8nfX+dC3+qawerwm9l1Jev8RBMaFYqeWl8Q6snKquzuV86jHdkd6ZpuhzPKZg53ll/2bZ7anHLYoltWmLCk2I+5UXZDVjZUmwUFOQwAcn9nrxoTdx8T4Ytnx/4c6Hz4tg/sY2VQsOEhAGd/QMAsjn6leD+XTxDqWJ1PYPLMeSeXbiuouZPOe2U9TfRPqnIvF9samEBicBJh5zLTze6vHxKDg4KTFMT4mzA9L4beqMfGbPqb9UvmworoD26K/u86HbO34sSkExlKq+cQCy9OGMcHFCmd0T7DWF+sg+5/DEQhb2bZCtDsvSn+mzMeLR7PzxP6PI1yE7D+/J6iCVYMcxuH/2Kf57WGoCw62XT5WnH2sInwsp2pM8a5oAdXvqnOK6g7uW6fKhz9K+RG3DC7jCAyHm1pOmH7R2RiOaawSzNxJqtul/KLEj0jobNWnYh8phzsILoi4j+CamOvhHD4st4DXqE4Qc2IeeFUcLXatXAUJ4Eq5sQK2AnKIH8T6g1gBFkv1XIPz4cqEDyJlY8oh0O4RCyxuZdmSOeXEC0go8+HGPS2q4aSzaG5MELxXScN7DofGLH/5fljGJmJL40aZPUIg7SqWLTNjymCpZtXZR/6FhGk6oemYJqr2F/NlfofiNPFhS0tLS0vL/4G/AXVIY23RnCIoAAAAAElFTkSuQmCC>

[image2]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAHQAAAAWCAYAAAARprh2AAAEg0lEQVR4Xu2YV6glRRCGf+OaXSOoKOasGFgwIK4BI6iIOaE+iagP+qAoghnEFxXM7ooJDGveNT+oqIgJzKKia1YUEysGTPXd6j7TU3fmnMPRe90L88HPTFf1DDNd3dU1I3V0dHR0dHR0dEx5FjOtmrSKabpp0VqP8SxjWlnVdcupfp98L/pwv+yf0vxgeicaE/uZvjedZNrC9FDdPTYAT5geN+0g7/9arUc7i5seMO0sv5Z73Fnr0cyypm/kz8Vxibq7x/mmF0x/my4MPiCA+JYM9r1NX8jvv23wTQn+UHNAtzL9JB/wzJ+m1Yr2ufIXX6mwbW06omi3cZbppqJNgL82HVbYmqDffNPV8oAcXPM6i5ieNl0s78NzRli9+Jo4R+77SoOzwELF8Wpeoay8+aZng322fLCAF/3Y9Gjl7sFqG8RjpruD7XbTjcEWIaAfmmbIB31u3T3GHvIVysocJaC7yX1oreBrYuloCEyLholgTdOrag7onmofiMx28j63RYfxq2mpaAxcb/qraJM639dwK5SAwhvyDLNG5R7jVtP6Gj2gTAZ8H6iawG2sbnrZtE50JNiuyCYTDvvX7moO6JnyF+JhLjM9J09hJfvK+xCYCPb1ojGwj7zfI6YNTbeY7tDgFFcG9HT5PXjekofTcZSA7mX6Vj7Ztwm+NqgBXtf4dz7F9KDG79P/OUeZrk3nTQElFfKyDNz+yUaxcEGvh3ScvM81hS2DfftobOAEeV/0ooarMMuAsjp+N71bucfg2WCYgM6TTwC2DrYYVjz9B63MyE6mt0wbpPap8iJywoPJIDD7lk/tpoDS5mVj1UmKJJUBs48+TekE+67R2MCRpjdVBZW9d9AAENCPivZ98msZ0AzBgmECyjigFeSV70Gmz0xPqn7PYchBPU2+t0/K3nmXfLVlmgLKnsDLktJKsFE5wtGp3bZCqXb7cbLpPfneyYD/Jr+uKYWX5Co3c4D8uhtSe9PCN0xAm9hE7vvctGLwDWJH+WSYlGCybzGDjpGnXVbIz/IH55w9FUhBvNChqZ3BNiedMyloz6rcPbBTdLXBZ84CVekcmABfyguqfquUgFJdl20+L/jEIkiXFr5RAwqME/7Lo2MAZ8uLtY2jYyKYabouiIfmW5LzvCIvSXaCXILt5nS+bmrf0/NWcL9+++Eh8vQdA3eG/J79BoMAfhJsFG5cd6LpqcL+bwL6jNx/b3T0ge9Xik1+SFAkbVR3Tw48dEy5+RuPAS7BllcxsBe/VLSBKjUHHSgu+NFQ7kekRe61dmGDmfIV2vb3Bwjop8G2ufx+VKf8sMiMGlB+nlAcMel2Cb42COb9qiYpFTJ/zSYtqBQArKQfk9hLKbEzvNQr8oCxAkhrTWmUweIPz0Wmq9J5Cd+Ib2v8Sub/6fPyapu0Rp8r5QFrgk8b0jSplWflSDtDxZyLOPZT3q3s+53pCtNm8usIFgHlyP6N7Zd0ZBzKidsPikzeuy0jbWk6Lxr/T/hrQtXWb6YS/MNNB8oDNSys3mPlqZ2AdXR0dHR0LIz8A1nIHpHyhwt/AAAAAElFTkSuQmCC>

[image3]: <data:image/png;base64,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>

[image4]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAHEAAAAWCAYAAAD3j3MyAAADRklEQVR4Xu2YWahOURTHl5kMmR4kyoPMpSRE6Zq9yFAyR+TBGMmQSOZZypQ8SMgUGR8oXJI5UvIgdEVJmT1IhP//rr3ddfY93+377gudu3/163577f2d+7XX2Xuvc0QikUgkEolEIpH/jdZwDbwNf8IBye4EQ+FHOBPugBeT3dIe3oNLYFc4CX6HDe0g0f7LcBRsJ3qtZ4kR5dkAf8OJYUdEJ3GxaIIOSe4kdoGfYV/XfgV/wZZ/R4gcg+9gkYmdgstMuxd8DmuYGDkatC094DeJScyLnZKexAawBN40saXwAKxuYudEJ3q5iR2G202bN8xrWM/EyJSg7akD78Jtkn8Sa8GaYTCA180kuZLIGCdwRdgRwFU5XjTpHm6TfUx7nOi19sK6Jr7PfLash3PgLMk/iYNEbyh7fQ9vOv6vqWFHVsiVxEWiEzgDboQ34OzEiHTGiH6vmok1hV9d/Kno9jwdPjZjPN3hFdHvF5JEwt96KYgxgdw9VgXxTJEricdFJ/AFHOZi70WLjTTmwfOi32ERE9INvhHtp19gGzsA1IZ3YFvXLjSJhAVYffeZZ/BByXgCCZM4MAyCJ6ITeMLE9rgYK9IQxvqJTlhJsqsUVq5cecVSlkgWSpaVcL5pVyaJ5CpsJFq0rQ76MgmTyPMkhI8NnMCFJsaKk7HNJpbGbtFHGE9P+Bb2d+2RUrYqfbHDJBdLsmiqbBK57XPX2BR2ZBUmcXAYBBdEJ3CsiS1wMRYQFTFa9PmzsWvzPN1a1l1KE9Gzz99At+BaOEG0EKL7Rf/fLtjCjcuH0/AkvC7ln1czCZM4JAyKTignkJPq4VnH2BHXbgYfiiaDJb6H2zPHdXRj+DntRuHqYxVKtohWr9ZHot/l9XmtfOC56p9R+duvSRVIZK4kskoMt1OW/ozxJQEZ7tq0gx8kmhhun6wwKbfOyabfwwlPK6o83LYL2U55vTNBjI8/mUxkJ/hB9NzgGxlWimw/sINAc3jfyfOFE9QqMUJXyEvR1ckVwDF8TWfhOceb5Qc8K1psFIuusDTWwU+iv8v/ZdFUEdyWWZnmYoToK8EqSxGcGwYNXG2dRR+me0v512sevhjgZE4TLXYikUgkEvlX/AFcb7Zkj0jj6AAAAABJRU5ErkJggg==>

[image5]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAHEAAAAWCAYAAAD3j3MyAAADbElEQVR4Xu2YWaiNURTH/+aZkswehDKnhAd0U7yYCWUsSuZZEpIpmTI+eDDPPJChkAwhUwhPMt8HUURJhDKsv/Xtc9ZdnXPuveWBY//qX2evtb59zln723uvvYFIJBKJRCKRSORvo4roomidqLvoheiVqL0NEg6Jdov6iaaKvogG2QBhr+hnFp0zcWSF6DG0j3aiK0XdaCC6K1opaisaIHoomm6DIsok0TfR7KTNJDHp51MRwGjRdVFFY2PMZ2iyA7egL8QB6IDvEu0UfRS1SIdhjOitqHbSbgbtz3JGNNbZWkG/M+KYA03ghaQ9PmnfT0UAexLbDmN7k9jszHgqKmvagVHmc0fRV+gMC1QQHTRt9vFJNM3YAoXekAH2V94bHZW84V+mqmi4qEnS3g4dnIWpCGCm6IdoqbGdhMYtSdrsZ37Km4ZLr2U59LkCZ/c8gr4oXYyNv5EvQHH0Ep0SVfYO6AuyTTTOO/KJ19AENnL2Wq7NWcfB6OzsltbQfcxyGvpcV9Fh0W1owpl4C2cq476LNoqaiu6IZtmgHHCb8PswB5CryjJnzxt6QwuTo6JqzpcJJviJqIx3GLiPznC2sAzfFDWHLn1cNv0MKyfaCo0N2lwkongmI/1f2N8+5PEAkoaibtCZOA+a3GzwjX4PrSqz0QNawdYwtrpID8gUYyecsUx0gN+xSnQPWgSF5+xeWhIuiWqK9kOX8v+CYdBkXUbmIoWsR+4BJKwuHzgbZ0UYjE7Ox2q4j2nzSBP2tTrQQQjPlgbuye9Ea7wjn7Gzpa/zES59PN/lgvspn7cVZ4BVJ331nZ0DxkqZ9ITG1Uu7fzMYukeWhuPQLYLnULsq5BU803Epa5m0eRZkJcpEsziwDIEWIhxowoN/SLwlzObV3iFcg/p84XRWNCH5vAW6n2bimDfkgP9lUfJ5JHR1ybuBZMUZZt3ExMZlMtjaJDZSAK32uL8ENkCT49kEfX6xdwhzkXk5vYH0y8Hf8tz4LAu8IQscwBPONgJ5OpDVRVehNy2s3Hi7cgR6HRfgkhQG1itTQrif0ZftLMbjxUtoklmBfhCtLRIBdIAWWYXQAoc3P8+Qnq254HGFlWk2BkJvofKOxtBDf0mOF8XBqzj2lavC5UwZCi087JWchTGcsbxF6o/0TI1EIpFI5E/yC88HwMCEBfsBAAAAAElFTkSuQmCC>

[image6]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAABIAAAAaCAYAAAC6nQw6AAABDUlEQVR4Xu2TMWoCQRSG/5iAhghpcgGLgCBok1rEJilzgTTBxlOEHMIT2Ii5gJU2waS1sZIECSRF0CJElIDo/3gzZPdtXG2CzX7wwTL/zJuZfbtAwt44pS/0nX445fmNvtIuvaEpvyCOI3pLV/SBZp0V2nHjTexYrA9dkLMBuYJmjzawHNMfOraBIwMtNLGBpYrf4/+FnFJy2ezAZCHuoRNrNnD4q0lTYulBJ57bwOE3atsgSJrOoS3fxBBa6NIGQcrQSS0bOErQfIAt7b+DTqzbgBzSJ/pN8yaL4N9PwYzLR9qgM3ptsghndEGnCLf1hD7TES0GxiNc0E+6hJ5GlJ2/nHIV+b+kYELCv7IG85k7qh1TZTAAAAAASUVORK5CYII=>

[image7]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAwAAAAbCAYAAABIpm7EAAAAwUlEQVR4Xu3QsQpBYRjG8Y8FEwMxKSbJLTAwuApJJoMSZXEXRrMLkMEmmZgtYnMBSCk2/t93XvV2XIDBeerX6X3ec75zOsYE+a/UccAOReSxxBYtdZ9LFGukccEeC9mNcEdCZpcG+ojgiRNSsmvjhZrMLiXjnVCRZU/tJtLZt39lhSvCMn8OGMock6uL/ZwHZqobG++BLAqYq50py7KrOvsjjghhiqramQ5uyKmuiTM2GKjexf7apL8kcWT8ZZDf5w2oXCETzGQQYgAAAABJRU5ErkJggg==>

[image8]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAwAAAAaCAYAAACD+r1hAAAAs0lEQVR4Xt3RPw4BQRSA8RcKEhqVoFER2UvQ0qvcQq/CKZQqnUZ0m1C4gDiB+BO1mk9GsfOMyU7Jl/yyyXuzxeyK/H85dFDQC1c9HDHHCXl7/dkNY8R4oG5tHb0O1fTQ11UPXBWxwQ7393OLcvJQsgyaYi48QwsN68SX+hjooa8pIj30tUJWD32d9cBXRcw/SF1XAl8YSeALSxz0UNfGAlVcMLG2jobYYy3mDqkqSeC3/9Wemq8bJeYPD5gAAAAASUVORK5CYII=>

[image9]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAABYAAAAaCAYAAACzdqxAAAABWElEQVR4Xu2TTStEYRTHj6E0UcRiSiwkNmIn5QPM+ACyUMpeYmGJshYpVrJSbKVGbKcmyicg71svCwsL5e3/d87V0zHpmR11f/Xrzv2fec5zZu5zRVL+PWV4A8/gOby2PA9v4YXVeL2C/VZvEf3upV1nLf+mHo7DD9HFHUGtGZ5ajQsbghppgwewD9a62hedoosfXM5Nnq0242pkxQeeJtHFb7AmyLfhidUWg5z0wH2X/YDNXkUb8OeTIbgD5yxftzxhF/a6rCJ3og26RDcqwXY4aTk3SSjAteD+V5KHNAAn4LzlY5Yf2n2d6EniqYjiSLQBpzmGWcuHLed/TabhlH2OoijagBOOBvmg5TyKraLTcupotkQbLLu82/JHuCH64lTFqmiDF5dzSubvcM/VolgQbbDp8ozo+eaGnL5q+ECeYM4XwD1c8mEsPL98KSoxAht9mJLyB/gE28hLrb+ADlAAAAAASUVORK5CYII=>

[image10]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAABMAAAAaCAYAAABVX2cEAAABEElEQVR4Xu2Sv0tCURiGX2tolGgJ26KpoX8gWl0aahDanVrENZrcA9vcBcFBCPrh5L9QTS1WqBDikLRENqW9H99J5IWTDg0N94EH7j3P/Y7IOUDCvyJD+7RHO0F7btEs7dJn2qaPoZfwCyu0SCf0kq7S5Zl2EdopTdNUaFEe4AObsr4e1nuyHmWNjumLBnIE36yqIcYBfKCmgVTgLa8hRhk+8ERv6DW9Cr6GtjX9eg538IEc3ZvR3m3dTnsh7HS+6EADOYRvVtcQYx8+0NBAzuHtWEOMM/hAQQO5h7dtDTFu4QM7GuB/3w5g7iU1NuAD73RJmmE/0tRFZZcO6Qcd0U/4hj8X84S+SVv4niUk/DXfcztEe2FoTzQAAAAASUVORK5CYII=>

[image11]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAmwAAABDCAYAAAAh8FnvAAADsklEQVR4Xu3dS6hvUxwH8OX9zAB5leRODSTJo0QRUgxkwkC3rpQSt0yoK5E8Rt43AwNdN8oEAyKvm9dEyUARUpTrEQNcQnn8fu29z13/dfYh+f/tP+fzqW/t9Vv7dM6Z/dp77bVKAQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAgHVpa+SjyO+RXZHNkesjH/S1XyO3rtwNAMBksjk7aaR2flMDAGACmyJPNLWLIzuaGgAAE9kWubqp3R25uakBADCBDaV79flu5J3I231+i+xX3QcAwES2l65hq90zUgMAYCKfldXNWT5pa2sAAEwkG7PHR2ovNzUAACawZ+mas2ubetbuaGoAAAAA8PdYwwUAsOR+bgsAACyHnZEvIj9Fnm7mXoq8Hnm2qu2IfBi5pnR7mT1Qzc3D5ZG3IhdETog8GXlo5g4AgHXm4MhNpWuQ6o1jb4uc21/ngvxDIidGDird69MrI3uUrtkbk43cn2WtA9ZfKd3f8Xnkub6Wv+/UlTsAANaZvSLfNrXv+wzOi9xXuoZtc5ld7/ZVZN9q/E9lQ3h6ZEtVy993WjUenBX5sXQ/MyY3xJ1XAAAmc0pZ/cFBjh+txndGruivn4r80l8fXVb/7DzcGDmzGn8d2bsaD46NvFa6J31jbp9jAAAm80zZ/cHB8FQrm7BL++uU52wOcu6u/jrXuH1czdXO/oucXMZlY7arGt9Quidp+Up2rcYMAOB/7aLId2X2w4JzSneE0yOla8jqRimfrm2LvBA5vqrPy6ay+nXsq5GtVQ0AYN0ZWwO2T2RD6U4HGOR6tzf765xbhPzg4IimdlwznqdDI8f0yVe8R0YOnLkDAOA/Ip+y5VquC9uJJXdGZGPp/u58nTvWnGZ9ZzXOp465ncl1VQ0AYOnl16C5V9sPkceauWVWr7HL17gPVuNBNmzbm1qupcv/FwCABdo/8mnksH6c25LkGrwDVu7oZMM29op3EV/AAgDQqLcDuSzyfDVOR0U+aWoDDRsAwL9srAHLY682tsXSPZ0bux8AgAU4PPJ+W+yt1ZTlGaZXtUUAABbjjbK7+XqxzB6lNdawXVLG6wAALMDDkS9Ld5h8HnE1HCifhoPsB3mG6f2lO5i+3n8OAIAFya9CsyGrc28/903pjtzKWh4gn9uVvBe5pZ8HAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAGCJ/AH9cqxDFP+t1AAAAABJRU5ErkJggg==>

[image12]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAmwAAAA2CAYAAAB6H8WdAAADmElEQVR4Xu3cW8ilUxgH8Mf5nEEOV7iguGGMcsgNIZFyqVwhxR1RoxnFUJRcuEAkJSVKTpEkZyWHHCIUFygJdwghp+eZ9b72+l6fmcZsvj35/erfXmu973fY++ppPWu/EQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAbJH9M0dm9pteAABgcbyc2Xm6uBlXTubHZfadrG3LHpguAACslF0yP0wXN+OozPWTtYczu0/WtlXbRytiAQAWwjWZ36MVbstZldlpsvZoLC3OVkf7HcvZMzZdyPXXqlBaBJdlTp0uDvaZzMedye1CWxkA+Jc8n/kl80zmuljaGr0x82zm48wOmROH8c+ZTzO7Ze7PfBWtYPtk40/NXJx5YVjfO7NrtJ24h6IViPU3X4/WTr012t96PFau8Kn/74PMN5nPo73X0aGZezMvxayYOyfz9DB/IvNq5uDhGgDA3FShNbY338m8Ga0QezdakTV6f3i9Iv66m/Z15sXJWt1zcjf/NfNetIKwrl3VXauCcVT3PdjNeydlTp/ktGgF0ymZw2a3bpXp+zsiWuE5+ilzW+baaLuC9bmN6mcVbQDAXNX5tXFXrYqN2iWq4qwvWqqtOe6e1e7TcsVZFUyjKmYu6uZl/H3VXn2uWz8hs6Gb131ruvm8HB+tuPu7HDK7NX7sxgdFKyJ79T/ePYwvzZwxuXZANwcA2GrV4htVsXHD8Pptt3525s5hXNeqddqrHafalRvPo9WB/WNnlzeeg/toGFdb9eru2rqY7cTVObDxvh2H117tBN68iZz/553/XLV+x8+kzqvVLt50x63m5w3jOs9XBW2pnbVq8QIAzFWd1aq23tqY7ZJdkPltGK/PfDmMSxUrB0Y7b1b2yNw+jO8bXg+PWUFTu1ffDePyZMy+xFCv/bULoxVvteu2Us7MnJu5KXPJsHZPtGKyPBKtOC3HRPs89socnfl+WAcAmKsqvJ7KvNat1e5WFV93ZR6L9mDd0RfRzpj1bcDPohU1/TdNq3VazzJ7O3NWt173jqqw69uN9RDf+tJB3zL9r9V7r7ZwFbCj2jn7MHNH5pZu/fJoBdsbmbdiaVsYAIAFUG3jV6aLAAAshno8SbVzt/ShwwAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAADw//AHcTGRSePAyHgAAAAASUVORK5CYII=>

[image13]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAmwAAABDCAYAAAAh8FnvAAAFeUlEQVR4Xu3dW4iuVRkH8FXZyQ6YRWXaAQ3NMEsoCC3TKK/qojArAwsilYKoyDSpTLGjIKFGeGEWURdlF6XRgQ54CARJsYg8YGwDO1mJ5aHEDs+/d33OmnfPuLc63wyb/fvBn+9dzzvOzB5vHt613rVaAwAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAB6mmyv/rPy3cluvndzH91Z+1WsH91ryjl4DAGCTnFn58qz2t8rLZ7UbK6fPagAAbIK3V344q+VJ2htmtRfOxgAAbJJjKtcM4ydUrq6cMNTePFwDALDJ9q/c0a/3qfy8cn7lrF77SOU9/RoAgC3wqDZNgT6jckmvfbDyjX59dP8EAGALpWE7sE1P2+KdlR9UDnvgKwAA2FJp2H4/jI+o/Lvy+aEGAMAWSsM2rlN7UeVPlacONQCANWXLiZ1xXJuajn/Mb7BT5lt2ZF1bAgCwQ1lLtbPSsJ02L3bfqfxrXgQAYHOlYXvlvNjdWblyXgQAYMeyw/7vKu+uXFH5QK+/pHJL5Ut9vHBs5RdtOuMyZ1pmK4rIZq8/rXyqclVbady+3abF9Gnm/l45tdd3RS+r/LFyRuXrlV9WfrTqKwAANthTKo9p0xmVF1V+W7mh8vjKTW3asPU/D3z15K+V11ee36Ypzuf0evYKu6/ytj7+bv98Ypt+Tg44f3plj17fKq+rXLCD5Pdcy2WVCyv3t2m7jb3b9n8fAIANlT2/Xt2mp1+xWOT+vMpebdpWYjyU/DdtpZl5Vlv57+LyymP79Z6VS4d7OcT8k8P4kVhvjdyyPa2yb+Wuyo977TVt9d9g9LO2/r28+fmFDQoAsBv4WFu/sUj9yH49b9DeOowzHZonaAtvrLx3GJ9SOWoYPxKZktxK+Td/vF9nj7T1/naZGk5zt5Y0bJ/eoAAAu4E0FdlRf+7wyif6dZ4s5anb2Jxs64l83Xjvnv55ZpumXLN2beFV/fOoyvvbypO4TMlmC5E3tWnaNE+o0hBlvNjyIi8t3Fx5RR9/sd/PVGWmYvPzMmW5eAK2lme36Wc/WPI7r+fuyuP6df7NZ1R+0lZOKAAA2HDZN+3F82KbXib4XpteJFg4pE0NU+ppVk7o9dvb1HAtZCH+tZVD+/gzla9WLu7j77fVU61peNL4fK6P0zDlSVrWmz25TVOqkY1kX9uvM5Wb9WZnt2k9XaZj39fvLcsBbfU2J7e26aD29da8AQBsiGfOC4OD2vpPm9Kw7devnzve6PKywShrwBbSJB4/jG8brhfyAkPWwr2lTWvr9mrTSw75vk9qq08FWPjmvLBk+b3SxC3LPm16qSNPOPOZ/1eaQwBgXWnQPtumJuWcyjGrbz8kWReXKc/z2rSNyEsrH2rTFGiasfhw/8wauxP79bbKR/t15Mldvke+X6Zs/zLc2xVka5S8cZsp5T9XDl59+/++UjlpGKdxyxTzgzXaAMBuKg1FTivI+rBLZvcejke31U/v8lJDamtZvL2aZi5bjizkCdwo24fsSs4drtMQ/3oYL2R7lfmxVVnrd/6sBgDAEoxHdd3Rtn/jdHwTdy71TJUCALBEeaFiIQ3Y+DZt5JSJtRq2bNib+jLXzwEAMMi6tOva9lO6acq2zWpxeuXqeREAgOX4Vls5xmsuDdu75sU21efr9wAAWJKL28r5qtlTbpTG7AWzWvabu3dWAwBgSXJw/B/atElwTodYnBAR2e7ka8M4GxnnLdIbhhoAAEuWJ2hjru/1nAqRcRq6PE3LcVh5ISGbCM83JAYAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA4CH6H8aY8WJlStvKAAAAAElFTkSuQmCC>

[image14]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAmwAAAA2CAYAAAB6H8WdAAAE8UlEQVR4Xu3cWaiuUxgA4GU+ZjJFYodkiBIRIWNyQQodynBIQpSSKcPJVIaEC5JyI2SeZYiOISIXMuUGHZmVqWRKWG/rW+dfe7XPYNM5Z5//eert+753/UN7/Rf77V3r+1ICAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFjB7JxjvT65GBvlOL1PMi0b59gxlTkFAJjSh31iMVbOcUeOe3Mc2I090F2Ps79ybNsnF+L1HKv3ycaFfQIAGC9RWPwb+6fSXduty0ch91qXG2eH9YmFWCPHr32ysWuOa/okADBe/u4Tgw36xOCJHLP6ZHZujoP75JhYu7teWLds1Ryrdbm5afQbrNkODB7LsVafBADGy5fd9aY53svxQo5jmnwUG7F8+keO+Tk+GvJRvH2S46ccX+TYd8ivyOJvfiTHPTm2TmWu1h/GHk5lnvqidoccL+V4J8eVTX5ejp9zvJrjxRwnDfm9U5nXOt9TFXMAwBg4NsdpzfV3OT5url9uzqupOnK7p6nzy8qhXRySSvfvoFT23W03eum0vJ9KFy3+5pjDKNy2zLFVjpVS2XMWS8fV9zmeaq7buYrz6KK119V53TUAMIY+6K6jOLg4lWJjYvLQAlMVEFGM/NYnpyk6Sv0S49K0VyoF3lQR3bQqljafb66reH8/R/E31WXNzXLc1YxFd60uk26Y48FmLLqWUxXN0xE3NgAAM0wUDn1h8UsqHaJFmd8nUiksXhnO2/dH4dUWX9GJq0uH2w/HWCoM8b7Nc7ydY4shF+p4iM5YPAZjmybXi5sfblpMzKkv/g/2SaW47d2eyo0ccTNBPC4lIpaYq+NynDqcx2uebcbiZo6j0+gRH/H7tMunVczPKs31Hql0/GIOY17jWOctviPm9bZUfvMQ4/FbVJsMR48WAYDlzPGpFARnN7m4jrsSQ3R9Hm/GQuyruqjLhXjf7Bw3NLkbh+MbqRQXb6ZSTN2Z4+ZUnj0Wn3dAmryPrt64EOO1MIsi56hU9o1FAfTukF+WnkllX18v5uKcHE+nUfH6aSp70K4bxqtLc+zZXH+TyhzVYiteG0VW7G0L8ZscMZxH4RluSeUGkUdzXJLjzDQqvOLRKyE+r+6BOyWVIi6+ZyLHtakshZ+Qyj46AGA5Ev/AYy/WvCYXRdaPqXR9osDqRXG3X59MZdkuCrMLhusoQiYWjKa0To4nc1yfyk0JUXicMYxdlUpxE6JIq4VFbOSfm0pBEaKD9O1wvjz4rE8MnsvxVprcwbovlRsIzk+TC7ZY/mw7ZZenMo/VVzkeSqNHhNT5rWIub03lsR8TqXxWfFcV3xeiiKt+yHFZKr9FiOLt9+ROVACY8WL5byIt+UN2YyN+FR25KLZqt+zw4fj1cPwzjR4hcncqnZ8oQtp9XkcOx/9rP9fSVDti4f5U9rNNV8xLdVYazWl08qKYjk5aFF9hThp12j5PZdnz6jR5SXun4XhFkwMAZqjo1ETX7cR+YBFiA33sN6uiEGutOxyjmKvnod0DF8uB/ftmmui2xf6x6DCe3I1NR+xfa/cFtp2x6Ja1z4Drn/lW1b1sAMAKZlafYIntkkoxBQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAADADPIPM/6sY28noVgAAAAASUVORK5CYII=>

[image15]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAcAAAAcCAYAAACtQ6WLAAAAmklEQVR4XmNgGOSABYhDgFgIXQIEkoD4PxDHoUuAgA4QNwMxN7oEecAEiPcB8RkgNkCWAJl/DogFgfgkEM9FlkwG4lIg5gTiL0A8AVkS5EIeIA5lgHjDClkSBtYB8QMgZkQTZ+AH4h9A3InEh4MEBoiRIJeCXN6FLNkNxE+g7HlALIkkx2AKxO+AeCMQ5yFLwAAvEEujC44EAAAPQBVYNvBnJgAAAABJRU5ErkJggg==>

[image16]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAABAAAAAaCAYAAAC+aNwHAAAA8klEQVR4XmNgGAWjgAZAF4gXAfF5ID4OxLNQpfGDXCD+DcQFQMwEFVuHkMYP/ID4HxDPQxJjBeJ9SHy84AIQ/wfiBCAOB+JGID4ExLVIakBAmQHhOjiQYoBovgvEJUAcDcQOQCyEpAYEQOr+ALEimjiDPgPEgIXoEliAOLoACAgzQAyYhC4BBIJIbEkkNgbYCcSXgJgRScwQiC9C2RVAvBKIKxHSqEAGiI8B8VUgng3ER4F4KVTcCoiDgbgbiKfCNOAC0kCsDsTMSGJcQMwCxE+B2AZJnCTgxgCJJZBBPGhyRIFqIJ7PAEmlZANedIFRAAEAh6gijciTJhoAAAAASUVORK5CYII=>

[image17]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAABMAAAAaCAYAAABVX2cEAAABF0lEQVR4Xu3TvUoDQRTF8ZPCj0LQRgKiYmXhI1goNjbBRgvxATT4CoqVWFgI2toLChb2NikELTSQUtBCVERLQQkS0P9w1zB7w4bttNgDP9iZA5fN7EQq8q8ygme8JB4wGvWzeMQdbnGPzajvSB/W0MQ3ttO1xnCFE0yilK4708AALmQDl6OuX/ZGuTKMy+R5RTas1m6lGRxF665ZxG7y3ItX2cDfbGE1WnfNASrRekfpYeeys8qVGwxG63G0ZGfYI/uSuTKEa79JzlDFNI5dl5kF7PtNMi/7whtYd11m9rDkN2V3KZzbE6Zcl5k6yn4zSRj2phyXNBxsuJifmEhX7Xzg1G/6zOFdNij4kv1cn0PZ36xIkT/ND7yzMjrB/r6wAAAAAElFTkSuQmCC>

[image18]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAmwAAAA/CAYAAABdEJRVAAAFj0lEQVR4Xu3dW4huZRkA4NdjeayLClPcHrC8CAvLLBFlb0RRVExJSwraaZZK5i7MCxFECw+oF6KgeNobvbNIPOCxtETKoosSozKRwgvLRErdlgfU7+Vby3/NN//smdGZf2bczwMvs9a71n9Y/9y8vOv7vhUBAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAwOZp6xKruu2tSuw2OAYAwDJwXImvlvj7IPfzwTYAAEtoi6hdtfNLrBvk/zXYBgBgiW1TYuNg/5gS3xvsAwCwxM4r8Va3ncXbS932Rd1fAACW2H0xKtL2iVq8fazEH945AwCYiA+VOL5NzsF+JS5pkxOye4k1JY5sD8xi+xLfiPp6Zpe/U45lG9qu2QcAJiBnAfa3vebjhRLnlDi4PTABl5V4usTN7YFZ/LnE+hIPtgcAAJa7+RZsR5T4Zom9mny+zwVNbrFcX2LvNjmLf0Sd+TjsEv0w5n/9AAATN9+C5ccl9m+TUd9ndZtcJH9tE7PIIu2ONhl1nNb/2yQAwHLy8RK3NLnsnP2pxB9LnDLI58r3z5V4M+pyD//p8odGHZyeBdvLsfjjnE6O6UXmt6MOhr+rxKPNsRejFmWvxWgQfZ/P93mjxP2D/EqSY8zy2n8Z9dp3mnIUAHhfuC6m3trMgibHeqWvx/hCpi2W0rlRC7ehbUuc2OR6e5T4fBMHdPHZEp8cnTrNX6Le3uxdU+K0bvvDJX43ONb7dUwfQJ/+V+IDbXIFyf/F8NqHYwo/PdgeyiL9g20SAFi+svgZygLgJ1FngN4e42dUjivY7onphc/qmPpYo4WSn79hsP9qiTOijkf7bdSO09CWMbWz1suO4UNt8l06uk28CzdsIr48OK+3S4lXol77hqjXPnRWs9/7VYkftclOdlbnEwDAIutniGZB09sY4ztRQzlDszWuiMtu2UzvdWaJazcRl49OnSY/a88YdYnGffbQV2L8OdkVXN1t5/pivS9G7fL1cnLDQd12XlM6sMQnuu19o94q3rXbT7nQbHay0uei/g6HjA4viNOjXsM4w+8PAKxgWRhlIZMP+e5l4TF0VLO/Q4mfNrnUF0T9zM0cx5ZjqtpuVy9veWYBM1N8ZnTqNP3t0P67tcXYR5r9S2P6OSm7gn3Rl6v6p8NLfCdGExRyckXOiP1at39jiZ9F/c1ywkLaEHWM3And/gUlror6O+Vt5XzvfF3/GQsl16HLwneoLyyzu5YzYgGAFS47P/kw7xwD1ruixH+jjl3Lwf2t78b4TtGzJR6IuuRHymIhb1V+9J0zFs6/S9w72M9u0u+jFk63xtROV3q+xC+aXDo26lpuWbj1bhpsZ+GV683lrNjvd7nbYnQ7McfFpbyFfGG3nYP+74z62uzC5e8w063JhfBk1GvPcXt57b35rlEHALwPfKHEqhhNSJiL7Dj9oE1OUBZL66J21/K7z0UWcSknUKyN0Qzanbu/2UnL7mF23bJQOrvE613upKi3PvsuYz4sPWVRPGmPx3t/5ufDUW9/5/X9JuoYufwtHxmeBAAsHzk4/7Cog9znKp9IsLZNTlAWXeu7mKssUq6OWohlkZadquyoXdkdv7v7u6bEY1HH//0tRh22lJMEsiN3atRCMTt8k5Ydt4Xobn4rpi77kl3XJ6LeOgYAlqEd28QKsKnlQZjdU1GXYGmNGxMIAMCE5VjAmQqzmfIAAExQPq91XGGWYwPH5QEAmLAcmzeuMMtZwrleHwAASyyLtXZ5kJwN+88Sn2ryAAAsgSzY2gkHb5a4uMkBALAEcjHiZwb7+WSHXKz4S4McAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAMBm6W2gluKzL2ngqAAAAABJRU5ErkJggg==>

[image19]: <data:image/png;base64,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>

[image20]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAGMAAAAaCAYAAACjFuKcAAAE00lEQVR4Xu2YacitUxTH/+Yx7kUIt3uRZJZ5rBcZE+UiPt1EEoqIzEPmDwglc1eG1K3rCtc8ZsrMxRdk+ELIkCmz9btrL88623nOe054e/H86l/PXvsZ9tp7r7X2OVJHR0dHR8e/m6VMq9XGjonlENM3pt9M31Z9/zuOlU/ELnXHBLKjfAxn1B0jMsiXT01P1MbJxl2mH0zL1B0TCIvAJLIof4VBvvD+82rjZGIR0+emxyv7RPOIPFUtUXeMwHi+sBhjtXEycLjpadML8kF+Ynqm5w7nINM9pudN75iONi1e+q4zvWq6zLS06RTTU6Y3TLuWe4aBwv2d6SXTpfJ37tBzh0Nxv1w+Zr5BFECbL1fI3/1oadP3crnedOGTDVuabpGPAT+npj78WmC6zzTFtLPpbtOzpufKPYeZHjO9brrNNK3Yh2JV0wZy5xjkoaUdsEMZ3HumTYptRflA+RiwMDPlz2Pfvdj3LLatS3s8cI77vyjXvPMX9Y5nzPSx6RLTYsV2jGlDtfuyujxauMYHNgrXKN4Bx5m+NB1c2my2D02LmjYz3WjaWP5uFpz2yuXeOaabTUfJn2Pe8INNNTKsMLuSHZS5Uv0L4VWmr+WRsLzpBPl9TGCwSrENm5/PlN+/V2lPL+2TS3sduYN18WVCcsFv8wXY+WfVRjWb6dzKjm0n02zT9mo2zEPqXUjm46TUhnflizYSvJQdQb7ObCv/cIRgho/Tx+AgCuayf9zRPH9nsg3iYfXWi93kz99a2qSHvFgBixFjb/MlOFHNmAM2FIvMt2OnB3yPTcJmJLpOL7bt8k3ylEd/QJT+arop2YZiKzUfzcSEkwdryNWkEHIqYYwzT/bcIR0pf/78yt4PQpvfFg8mGxPH86fKnfvZ9EHqDw6UpyZo8yWg7i1Z2SIqSDM12PdPbSKCjBD1EpYz/ZjaMEv+bKS8oSG88i6PFY5it3lpB2sUO8UctijtOsTJo9gJ8/GYIb/37GSj4GKjiO9Rruel/uBa0z7lup8vEa1EzVflGkivcKH8meNTX/CTaYVyzSKyYe5vuhcStTHzgDzS+DaRN/TpcL7pezU5NiKBAs1HYjDBBfIPbVPasYNJK8FK8rx9Q7LhPLuoH5xOCOsjko1IiEPC+vJI5MSW4WTFMZbohH6+UM+A8cakMTmcvPgdwjex71f6Ag4iHE6C+EEaNSy4qNgDfGfsd5T2NRrhKP2i6bVyva6aoy2nDSYgF+W95buDnRoQ+gyGUw2wG6kTb8snOaCQ16ks85a8UAK7cIE8PQW3y4+MAae6e+W7MOjnSyzMvmomjYPJrHLNt96Xp+VgPfkJMnOa/HkOARlqKie8IIo8R+1p8kUfmgPk4Xu9/CSyZupjF1AQmQh2HaeDHAHAs6/IHadg8fvgYvUWc6DwUlvqnB1sJD8aU7BZyEgjwdry3wdvmq6W30uk5Ggb5AvRwLF2rv6ckkg1H8lrwmz5u2NzBcwBGyYXaq75Xo5Y6gm/U6h//AZh3COBQ2vVxgKTwo+jvEsz7IJz5KmCdMKRtg12CTm0DRwhItsWDOena/A9g3yBtvyNnffOUJP2MvjV7++VNn9ZhLYx/mOwGGO1sYV8Wur4GyF3fib/F5QiGoW/DfJnR0dHR0dHR8d/h98BT/kjPNDMyRkAAAAASUVORK5CYII=>

[image21]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAADkAAAAZCAYAAACLtIazAAABdElEQVR4Xu2XPS8FQRiFXySIRBRURPgBdFpxJaIkOm6h14jCZyMRBYUGv0CvVqgV/oJGR0JEkPiKgvNmZlx7stgZN3Yv8yRP857Z2TnF3bsrEonUJP1w3NpOWVFpkMqZBylLZQfuwTXYQ1lRaRRz3k14RFkqWnKIh1WgFS7zMIBRWOKhRe/x6yWn4AachOfwPhlnpgnOwS34CheS8Tu5lPzIqYSXdExLLBlLJoglf4CWfOChJ67kIgeW4JIDcD2j8/aaNLTkIw89cSWXOLAEl+yEYxktmUtS0ZJPPPTElfzs/za4ZLX4NyWfeQjq4QTs5iAFV3KFA0uuJZvhGXyBvclIRsQcXJ+8LZQxs2LW7orZk8ml5Ay8gNfw1noHL+GqXdMFT+z8qy8I3UfX3IjZR/e8EvPK58ilpA/6XjrMQ08KXbIMt3kYQKFL7sv3v8cseJU8hgewj7Kiog8hPe+hZCzZJuYFQNUv7lqgTipn7qAs8ud4AxeCbKHbetFxAAAAAElFTkSuQmCC>

[image22]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAABAAAAAaCAYAAAC+aNwHAAAA60lEQVR4XmNgGAVUB7xAfB+InwLxMyB+DsRPgPgREN8F4mVAbAlXjQOwAnEkEP8H4u1AzAnEPEBsAMRboOKhcNU4wD4GiEKQJmSgBRUHYX40OTgAueArEL8DYiY0uTQGiOYzaOIowIoBomgjmjgzEJ8H4l9AbIMmhwIqGSAGFED5II3hQHyBARK4LlBxnGAHA8SAB0B8DYivA/EuIM4GYiGEMuyABYi/APFPBkjokwwsGCC2H0KXIBbA/N+ELkEsAPkVZIATugQxQBCIvwHxPyDmRpPDC4yB+BUDJPGADPgBZe9EVjQKRgE+AAB6qDEPbtATHgAAAABJRU5ErkJggg==>

[image23]: <data:image/png;base64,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>

[image24]: <data:image/png;base64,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>

[image25]: <data:image/png;base64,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>

[image26]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAwAAAAZCAYAAAAFbs/PAAAAsklEQVR4XmNgGAVDHhgA8TYgvgLEO4G4GogPA/EWIFZDUgcG6kB8iAGiCQTWMUA06wPxEyCeCBWHg+VA7IDEXwbEokCcBMS/gDgcSQ4MHND495HYPEhsrCAZiP8j8bmAmAmJD+asBOJFUP4qBlQNm4BYGYnPYMIAUdANxJJA/AWIf0Ll4oC4EsqGA5AbLwPxXCBeC8R6DJDg3ArEU4GYBaEUAZiBWBOIOZHEOJDYo4C2AAA3VRumyUas0gAAAABJRU5ErkJggg==>

[image27]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAsAAAAZCAYAAADnstS2AAAAoklEQVR4XmNgGAWDFigA8QogvgDEJVAxNyB+AsQeUD4YsADxESDWBOImIP4JxPxAXA7E/4F4CkIpA0M4EHdC2XuB+D0QszJADLkMxI1QOTDQAGJRIJYC4r9APA9JDsT2RuLDAcjU7wwQU0HACIjnI6RRwW0gPofEnw7ENkh8FNANxA+AmBnK70FIYQIlID4ExLsZIG6FOQcvEGOABN0ooB4AAFyWGC9vuQGSAAAAAElFTkSuQmCC>

[image28]: <data:image/png;base64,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>

[image29]: <data:image/png;base64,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>

[image30]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAABgAAAAaCAYAAACtv5zzAAABQElEQVR4Xu2Uuy8EURSHj1fh0Ug0EoUgotRIVDQKPQpBpVDrtSLiD1AQDVEoFAqVlv/AI5GQiEfiUXoECd/JmU3unpmb7Azd7pd82Znzu/ee3bt3RqRG1dGAF3iHD3ifXN/gFR7hFDaWJhRBJ4+INWrHZmzFblzDH9wsDS7KDk74YsKTWJNpH+RBt6TDF2FAbPEv7HRZxfSILZLFuli25IM8zEu6wSge4jsuYl15nI9tsQZnied4Ivat+4JxhbmV9C/Iol7sVK3iCk6Wx9n0iy1+7YMIehBO8QBbXJbJgliDLR9E0OdDT9ScD2LsiTWY9UGEMbHxXT7Iog2fxSb0uizGMl76omcQH/EV3/Aj+ayEY9zwxf9C9/8TZ4KavsOGgvs/MS7p/d/FpuC+EPr/6EIvYq9zvd7HbxwOxtWoFn4Bfbg+0PI9XOUAAAAASUVORK5CYII=>

[image31]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAFsAAAAZCAYAAABeplL+AAADj0lEQVR4Xu2XacgNURjHHzvZylL2kmyRpcSbLK/lg5B9D4UspSwlIWQt8QXJVvaSkO3TmwhljYTsSyJZIltZssT/33Nm5sx5752ZW3rfbuZXvzrzPGfuuffcZ845I5KSkpKSkvJvqQcnuUGLFnA6XAr7OTmPunAsXAHHw8rhtE9XOB/Ogx2cnEeS8fKKLnAJPAd/wAvhtM9E+Fr0h4+BV+FJWMnq0xG+gNvhIHgQPobNrT5l4WZ4D06Bc+EzuMrqQ5KMl3eshKvhVPhHMk92W9HcKCtWA76Fa811BfhSdCJtOEGXRSeZzITfYRO/h1Y5P7+/FYsbL6+pLdknexP8Ccs78b3ws+hEjxC9v2eoh8hkEy8w17fhmSDt8xwWWddx4+U1UZPNiuIj7bJO9J5e8JBptwr1EBlg4svNNdsHgrQPl4lvsIq5jhsvEW3gcXgHtobT4HnRx6271a+kyTbZFU38iRMny0RzM+BF025sdwCFJu5NMNs7/GzAWQn+LI4ZN14szUR/TGdz/V70H2X8roQfIxeuedxMFuRgLjt4tsluaOIPnDjhxsrcIvjItOuHemgBMc5iImxvC9I+p0VzXL85Ztx4seyT8ATwxnawN/wNF1q5THCHHx3hSCPXz+Gwvd6WCG+yWaE2fBIZv+/EyWLR3BrRpYbteqEeIt1MnJskYXtrkPY5JZrj/HDMuPFicdeaV1a7mtUuDbJNtlfZD5048SqNT5FX2Q1CPYLKLjLXbPNo6OJVdoHomHHj5cQw0eOWB9cpmg0uI/xneUxLKqs9Kd5kexVow3MwlzyXjaL39IB7TJtPqg1/J+M8LxO2jwRpn1vwiwQvQXHjRVIG7hfdtQn/3ZZBWrZI8cp36SN6Fk2qezKIwpvsK24CrBfNVXfix+AbWA4OEe0zMNRDZI6J86xObsBrQdrnAzxsXceNFwnfrvgBPLPWgu8kWN8KJfOjVZJwk+b34ymJr9w2/NM+wVlWrJFoJXIyCSuS1WlXLZ/G6/CoFRsHf0n4FX0o/Cq6OXrEjRdJVXgT7hIdnINdEv1y3DhrBl1LlN2iZ9qPoj+Q8sWBMXsZ4lPF6tspupFzaXE3dK61T0VPHrNFn5ITUnx55HLICuXb6wbT5ufbJBkvEpY/q4QTT/jKWtobYy7whaMvnACbOjkPVnMn0TdHFpT3mu5SR/TkNFh0CctEkvFSUlJSUlJSUlL+X/4C4+z2ERLrK/8AAAAASUVORK5CYII=>