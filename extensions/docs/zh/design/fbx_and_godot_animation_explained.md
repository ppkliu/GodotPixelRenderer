# FBX 檔案格式與 Godot 4.x 動畫支援完整解說

---

## 一、FBX 檔案是什麼

### 1.1 基本定義

FBX（Filmbox）是由 Autodesk 擁有的 **專有 3D 資料交換格式**。它最初由加拿大公司 Kaydara 開發，用於儲存動態捕捉（Motion Capture）設備的資料，後來擴展為能儲存完整 3D 場景的通用格式。2006 年 Autodesk 取得所有權後，FBX 成為業界最廣泛使用的 3D 動畫交換格式之一。

FBX 不只是一個「3D 模型檔案」——它是一個 **容器格式**，能打包一個完整 3D 場景所需的幾乎所有資料。

### 1.2 FBX 內部能包含的資料

```
一個 FBX 檔案
├── 幾何資料（Geometry / Mesh）
│   ├── 頂點座標（Vertices）
│   ├── 面（Faces / Polygons）
│   ├── 法線（Normals）
│   ├── UV 座標（Texture Coordinates）
│   └── 頂點色（Vertex Colors）
│
├── 材質與紋理（Materials & Textures）
│   ├── 材質屬性（顏色、透明度、反射率等）
│   └── 紋理貼圖路徑（外部圖片檔案的引用）
│
├── 骨架（Skeleton / Armature）
│   ├── 骨骼層級結構（Bone Hierarchy）
│   ├── 每根骨骼的變換矩陣（Transform Matrix）
│   └── 綁定姿勢（Bind Pose / Rest Pose）
│
├── 蒙皮資料（Skinning / Skin Deformer）
│   ├── 每個頂點受哪些骨骼影響（Bone Indices）
│   └── 每個頂點的權重值（Bone Weights）
│
├── 動畫資料（Animation）
│   ├── 動畫剪輯 / Takes
│   ├── 關鍵幀（Keyframes）
│   ├── 動畫曲線（Animation Curves）
│   └── 時間軸資訊（起始/結束時間、FPS）
│
├── 攝影機（Camera）
├── 燈光（Light）
├── 形態鍵（Morph Targets / Blend Shapes）
└── 場景層級結構（Scene Hierarchy）
```

### 1.3 但是——FBX 本身不能直接「播放動畫」

這是一個常見的誤解。**FBX 檔案本身只是資料的容器，它不是一個可以直接執行的程式或動畫。** 要讓 FBX 中的角色展現 3D 動畫，你需要一系列的配合元件。

---

## 二、讓 FBX 角色展現 3D 動畫需要什麼

一個角色要從靜態的「T-Pose 模型」變成「會動的動畫角色」，需要以下五個層次的東西全部到位：

### 2.1 五個必要元素

```
┌─────────────────────────────────────────────────┐
│  第一層：Mesh（網格模型）                          │
│  角色的「外殼」——由頂點、面、UV 構成的 3D 形狀      │
│  → 沒有這個，角色是不可見的                        │
├─────────────────────────────────────────────────┤
│  第二層：Skeleton（骨架）                          │
│  一組階層式連結的骨骼，像人體的骨頭                  │
│  → 沒有這個，模型無法變形                          │
├─────────────────────────────────────────────────┤
│  第三層：Skinning（蒙皮 / 綁定）                   │
│  定義每個頂點受哪些骨骼影響，以及影響的權重           │
│  → 沒有這個，骨骼動了但模型不跟著動                  │
├─────────────────────────────────────────────────┤
│  第四層：Animation（動畫資料）                      │
│  記錄每根骨骼在每個時間點的旋轉/位移/縮放             │
│  → 沒有這個，骨架和模型都是靜止不動的                │
├─────────────────────────────────────────────────┤
│  第五層：Animation Player / Runtime（播放引擎）     │
│  能讀取動畫資料、按時間軸驅動骨骼變換的軟體           │
│  → 沒有這個，動畫資料只是一堆數字，無法被「播放」     │
│  例如：Godot 的 AnimationPlayer、Unity 的 Animator  │
└─────────────────────────────────────────────────┘
```

### 2.2 每一層的詳細說明

**第一層：Mesh（網格模型）**

網格是角色外觀的基礎。它由成千上萬個三角形面組成，定義了角色的形狀。在 T-Pose 狀態下，這個網格是完全靜態的。

在 FBX 中，Mesh 資料通常包含：頂點位置（X,Y,Z 座標）、面的索引（哪三個頂點組成一個三角形）、法線向量（用於光照計算）、UV 座標（紋理貼圖如何映射到表面）。

**第二層：Skeleton（骨架）**

骨架是一組 **階層式連結** 的骨骼節點。就像人體的骨骼系統：

```
Root（根骨骼，通常在腰部 Hips）
├── Spine（脊椎）
│   ├── Spine1
│   │   ├── Spine2
│   │   │   ├── Neck
│   │   │   │   └── Head
│   │   │   ├── LeftShoulder
│   │   │   │   └── LeftArm
│   │   │   │       └── LeftForeArm
│   │   │   │           └── LeftHand
│   │   │   └── RightShoulder
│   │   │       └── RightArm
│   │   │           └── RightForeArm
│   │   │               └── RightHand
├── LeftUpLeg（左大腿）
│   └── LeftLeg
│       └── LeftFoot
│           └── LeftToeBase
└── RightUpLeg（右大腿）
    └── RightLeg
        └── RightFoot
            └── RightToeBase
```

骨架中的每根骨骼有自己的 **局部變換**（位移、旋轉、縮放），當父骨骼旋轉時，所有子骨骼也跟著移動。這就是為什麼轉動肩膀時，整條手臂都會跟著動。

**第三層：Skinning（蒙皮 / 頂點綁定）**

蒙皮是將 Mesh 的頂點「綁定」到骨架上的過程。每個頂點會被分配到一個或多個骨骼上，並帶有權重值：

```
範例：手肘附近的一個頂點
├── 受 LeftArm 骨骼影響，權重 0.6（60%）
└── 受 LeftForeArm 骨骼影響，權重 0.4（40%）

當 LeftForeArm 旋轉時：
→ 這個頂點會移動 40% 的旋轉量
→ 產生自然的彎曲效果（而非硬邊折疊）
```

通常每個頂點最多受 4 根骨骼影響（遊戲引擎的常見限制）。

**第四層：Animation（動畫資料）**

動畫是一系列 **關鍵幀（Keyframes）** 的集合，記錄每根骨骼在特定時間點的變換值：

```
動畫 "Walking"（時長 1.0 秒，30 FPS）：

時間 0.00s：Hips.rotation = (0, 0, 0)
時間 0.10s：Hips.rotation = (0, 5, 0)    ← 身體微轉
時間 0.25s：LeftUpLeg.rotation = (-30, 0, 0)  ← 左腿抬起
時間 0.50s：LeftUpLeg.rotation = (20, 0, 0)   ← 左腿向後
時間 0.75s：RightUpLeg.rotation = (-30, 0, 0) ← 右腿抬起
時間 1.00s：回到起始姿勢（循環）

引擎會在關鍵幀之間進行插值（Interpolation），
生成平滑的中間幀。
```

一個 FBX 可以包含多個「Take」（動畫剪輯），也可以只包含一個。Mixamo 下載的每個 FBX 通常只包含一個動畫。

**第五層：Animation Player / Runtime（播放引擎）**

以上四層都只是「資料」。要讓角色真正動起來，需要一個 **播放系統**：

1. 讀取動畫關鍵幀資料
2. 根據當前時間計算每根骨骼的變換值
3. 將骨骼變換傳遞給蒙皮系統
4. 蒙皮系統移動每個頂點
5. 渲染系統將變形後的網格畫到螢幕上

在 Godot 中，這個播放系統是 **AnimationPlayer** 節點。

### 2.3 Mixamo 的角色——每個 FBX 裡有什麼

| 下載設定 | Mesh | Skeleton | Skinning | Animation |
|---------|:----:|:--------:|:--------:|:---------:|
| With Skin | ✅ | ✅ | ✅ | ✅ |
| Without Skin | ❌ | ✅ | ❌ | ✅ |

「With Skin」的 FBX 是一個完整的角色模型，包含所有五層中的前四層（第五層由遊戲引擎提供）。

「Without Skin」的 FBX 只有骨架和動畫，沒有模型網格。這是因為你只需要下載一次角色模型，然後可以下載多個不同的動畫並「套用」到同一個模型上。

### 2.4 除了 FBX，還需要什麼

| 需要的東西 | 為什麼需要 | 來源 |
|-----------|----------|------|
| 紋理貼圖（PNG/JPG） | FBX 只儲存紋理的「路徑引用」，不嵌入圖片本身 | 隨模型一起下載或從 DCC 工具匯出 |
| 遊戲引擎 | 提供第五層的播放系統 | Godot / Unity / Unreal 等 |
| 骨骼重定向設定（BoneMap） | 如果動畫和模型來自不同來源，骨骼名稱可能不同 | 在引擎中手動或自動配置 |

---

## 三、Godot 4.x 對 FBX 與動畫的支援

### 3.1 FBX 匯入的歷史演進

| Godot 版本 | FBX 支援方式 | 說明 |
|-----------|-------------|------|
| 4.0 ~ 4.2 | 外部工具 FBX2glTF | 需要額外下載 Autodesk 的轉換工具，Godot 在背景呼叫它將 FBX 轉為 glTF 後再匯入。容易出錯，跨平台支援差 |
| **4.3** | **原生 ufbx 匯入器** | 使用開源的 ufbx 函式庫，直接在 Godot 內部解析 FBX。不再需要外部工具 |
| 4.4 ~ 4.6.1 | ufbx（持續改良） | 修復了大量骨骼縮放、動畫裁剪、材質順序等問題 |
| **4.7 dev2**（目前） | ufbx（最新） | 繼續相容，4.7 的改進集中在編輯器 UX 和 HDR 支援 |

### 3.2 ufbx 匯入器的技術細節

Godot 4.3 引入的 ufbx 匯入器帶來了以下改進：

**不再需要外部工具：** FBX2glTF 是 Autodesk 的閉源工具，有平台限制且時常出問題。ufbx 是由 Samuli Raivio 開發的開源單檔案 C 函式庫，直接嵌入 Godot 中，在所有平台上都能運作。

**場景結構更乾淨：** 匯入的場景不再有多餘的 "RootNode" 頂層節點。

**單位轉換改進：** 公分到公尺的轉換現在直接應用在 Mesh 上，而不是放在頂層節點的 Scale 上。這解決了很多縮放相關的問題。

**骨骼 Rest Pose 更準確：** ufbx 使用 FBX 中的 bind-pose 資訊計算準確的骨骼初始姿勢，大幅改善了骨骼重定向的效果。

**動畫自動裁剪：** 根據 FBX 檔案頭中的起始/結束時間戳自動裁剪動畫，不再有多餘的空白幀。

**向後相容：** 已存在的使用 FBX2glTF 匯入的檔案不會被強制改變。只有新加入的 FBX 預設使用 ufbx。

### 3.3 Godot 的動畫系統架構

```
┌──────────────────────────────────────────────┐
│  FBX / GLB / GLTF 匯入                        │
│  ↓                                            │
│  Godot Import Pipeline                        │
│  ├── 解析 Mesh → MeshInstance3D               │
│  ├── 解析 Skeleton → Skeleton3D               │
│  ├── 解析 Skinning → 自動綁定到 Skeleton3D     │
│  ├── 解析 Animation → AnimationLibrary        │
│  └── 建立 AnimationPlayer（含所有動畫）         │
│                                                │
│  在場景中的節點結構：                            │
│  CharacterRoot (Node3D)                        │
│  ├── Skeleton3D                                │
│  │   └── MeshInstance3D（蒙皮在骨架下）          │
│  └── AnimationPlayer                           │
│      └── AnimationLibrary                      │
│          ├── "idle" → Animation Resource       │
│          ├── "walk" → Animation Resource       │
│          └── "attack" → Animation Resource     │
└──────────────────────────────────────────────┘
```

### 3.4 Skeleton3D — Godot 的骨架節點

Skeleton3D 是 Godot 中管理 3D 骨架的核心節點。

**主要功能：**
- 管理骨骼的層級結構（父子關係）
- 儲存每根骨骼的 Rest Pose（初始姿勢）
- 接受 AnimationPlayer 的驅動，更新骨骼姿勢
- 將骨骼變換傳遞給蒙皮系統，驅動 Mesh 變形

**GDScript 存取範例：**
```gdscript
var skeleton: Skeleton3D = $Skeleton3D

# 取得骨骼數量
var bone_count := skeleton.get_bone_count()

# 取得骨骼名稱
var name := skeleton.get_bone_name(0)  # 例如 "Hips"

# 取得骨骼的全域姿勢
var global_pose := skeleton.get_bone_global_pose(0)

# 手動設定骨骼的局部旋轉（例如程式控制頭部轉向）
skeleton.set_bone_pose_rotation(head_idx, Quaternion.from_euler(Vector3(0, 0.5, 0)))
```

### 3.5 AnimationPlayer — Godot 的動畫播放器

AnimationPlayer 是 Godot 的通用動畫播放節點，不僅限於骨骼動畫。

**主要功能：**
- 管理一個或多個 AnimationLibrary（動畫庫）
- 每個 AnimationLibrary 可包含多個 Animation 資源
- 根據時間軸驅動場景中任何節點的任何屬性

**GDScript 控制範例：**
```gdscript
var anim_player: AnimationPlayer = $AnimationPlayer

# 取得所有動畫名稱
var anim_list := anim_player.get_animation_list()

# 播放動畫
anim_player.play("walk")

# 暫停
anim_player.pause()

# 跳到特定時間點
anim_player.seek(0.5, true)  # 跳到 0.5 秒，立即更新

# 設定播放速度
anim_player.speed_scale = 2.0  # 兩倍速

# 取得動畫長度
var length := anim_player.get_animation("walk").length
```

### 3.6 BoneMap 與骨骼重定向

這是 Godot 4.x 中處理 Mixamo 動畫的關鍵功能。

**問題：** 不同的 3D 軟體和動畫來源使用不同的骨骼命名慣例。例如：

| 部位 | Mixamo 命名 | Blender Rigify | Godot 標準 |
|------|------------|---------------|-----------|
| 臀部 | mixamorig:Hips | DEF-spine | Hips |
| 左上臂 | mixamorig:LeftArm | DEF-upper_arm.L | LeftUpperArm |
| 頭 | mixamorig:Head | DEF-spine.006 | Head |

**解決方案：** Godot 的 BoneMap + SkeletonProfileHumanoid 系統。

```
BoneMap 的工作原理：

原始骨骼名稱               Godot 統一名稱
"mixamorig:Hips"     ──→   "Hips"
"mixamorig:Spine"    ──→   "Spine"
"mixamorig:LeftArm"  ──→   "LeftUpperArm"
"mixamorig:Head"     ──→   "Head"
...

所有骨骼名稱被映射到 SkeletonProfileHumanoid 定義的
標準名稱後，任何使用相同 BoneMap 的動畫都可以互相共用。
```

**在匯入時設定：**
1. 雙擊 FBX 檔案 → Advanced Import Settings
2. 選擇 Skeleton3D 節點
3. 在 Retarget 區域 → Bone Map → 新增 BoneMap
4. Profile 選擇 SkeletonProfileHumanoid
5. Godot 會自動猜測大部分骨骼映射（顯示綠色圓點）
6. 手動確認/修正映射
7. 儲存 BoneMap（.tres），後續所有動畫都可復用

### 3.7 Animation Library — 動畫庫管理

Godot 4.x 引入了 AnimationLibrary 的概念，允許一個 AnimationPlayer 載入多個動畫庫。

**載入額外動畫的流程：**
```gdscript
# 方法 1：在編輯器中手動操作
# AnimationPlayer → Manage Animations → Load Library → 選擇 .tres 檔案

# 方法 2：用 GDScript 動態載入
var library: AnimationLibrary = load("res://animations/combat_anims.tres")
anim_player.add_animation_library("combat", library)

# 現在可以播放：
anim_player.play("combat/slash")  # 格式：library_name/animation_name
# 或者如果在全域庫中：
anim_player.play("slash")
```

### 3.8 匯入為 Animation Library（僅動畫）

Godot 4.3+ 允許將 FBX 直接匯入為 Animation Library（不含模型），適合從 Mixamo 下載的「Without Skin」動畫：

1. 將動畫 FBX 放入專案
2. 在 Import Dock 中將 Import As 改為 **Animation Library**
3. 設定 BoneMap（復用之前建立的）
4. Reimport
5. 在角色的 AnimationPlayer → Manage Animations → Load Library 載入

### 3.9 AnimationTree — 進階動畫混合

對於需要混合多個動畫的遊戲邏輯（如邊走邊攻擊），Godot 提供 AnimationTree：

```
AnimationTree
├── AnimationNodeStateMachine（狀態機）
│   ├── Idle → Walk（條件：速度 > 0）
│   ├── Walk → Run（條件：速度 > 5）
│   ├── Any → Attack（條件：攻擊鍵按下）
│   └── Any → Death（條件：HP <= 0）
│
├── AnimationNodeBlendSpace2D（混合空間）
│   └── 根據方向向量混合 8 方向行走動畫
│
└── AnimationNodeBlendTree（混合樹）
    └── 上半身攻擊 + 下半身行走 的層疊混合
```

### 3.10 Godot 4.7 的最新改進

根據最新的 4.7 dev2 快照，與動畫相關的改進包括：

- **動畫軌道編輯器改良：** 可以摺疊關鍵幀群組和軌道，更容易瀏覽複雜動畫
- **編輯器屬性複製/貼上：** 可以一鍵複製整個屬性區段，便於在節點之間複製動畫設定
- **程式碼名稱使用等寬字體：** 信號、方法、屬性名稱更易讀
- **ufbx 持續維護：** 4.7 繼承了 4.6 的 ufbx 匯入器，相容性持續改善

### 3.11 已知限制與注意事項

| 問題 | 說明 | 解決方案 |
|------|------|---------|
| Blender 匯出的 FBX 預設 100 倍縮放 | Blender 預設使用公分為單位，FBX 使用公尺 | 匯出時在 Blender 中將 Apply Scalings 設為 "FBX Units Scale" |
| 骨骼名稱在 4.3+ 被自動重新命名 | ufbx 的骨骼名稱處理與舊版不同 | 確保 BoneMap 設定正確，使用 SkeletonProfileHumanoid |
| 某些 Mixamo 動畫匯入後姿勢扭曲 | Rest Pose 不匹配 | 使用同一個角色的 T-Pose FBX 作為基礎，所有動畫復用同一 BoneMap |
| FBX 不嵌入紋理 | 紋理只是路徑引用 | 確保紋理圖片和 FBX 在同一資料夾，或使用 GLB（可嵌入紋理） |
| 動畫曲線插值差異 | FBX 的 Euler 旋轉插值可能與 Godot 的四元數插值不同 | 大部分情況下不明顯，嚴重時可在 Blender 中烘焙動畫後再匯出 |

---

## 四、FBX vs glTF：選哪個

| 特性 | FBX | glTF / GLB |
|------|-----|-----------|
| 格式 | 專有（Autodesk） | 開放標準（Khronos） |
| Godot 支援 | 4.3+ 原生（ufbx） | 一直原生支援 |
| 紋理嵌入 | 不支援（只引用路徑） | GLB 格式可嵌入 |
| Mixamo 直接下載 | ✅ 支援 | ❌ 需要轉換 |
| 業界通用性 | 極高（Maya/3ds Max/MotionBuilder） | 快速成長中 |
| 檔案大小 | 較大 | 較小（二進位壓縮） |
| 動畫支援 | 完整 | 完整 |
| 建議使用場景 | 接收 Mixamo/Maya/3ds Max 的資產 | 自己從 Blender 匯出、最終資產格式 |

**建議工作流：** 從 Mixamo 下載 FBX → 直接匯入 Godot。如果遇到問題，可用 Blender 開啟 FBX 後匯出為 GLB 作為備用方案。

---

## 五、總結

### FBX 檔案是什麼

FBX 是一個 3D 場景容器格式，可包含模型網格、骨架、蒙皮、動畫、材質等完整資料。它本身只是資料，不能「播放」。

### 讓 FBX 動畫動起來需要什麼

1. **Mesh**（外觀）
2. **Skeleton**（骨架）
3. **Skinning**（頂點綁定到骨骼）
4. **Animation**（關鍵幀資料）
5. **播放引擎**（Godot 的 AnimationPlayer）

缺少其中任何一層，動畫都無法正確播放。Mixamo 的「With Skin」FBX 提供了前四層，Godot 提供第五層。

### Godot 4.7 的 FBX 支援

自 4.3 起透過 ufbx 原生支援 FBX，不再需要外部工具。搭配 BoneMap + SkeletonProfileHumanoid 實現骨骼重定向，AnimationLibrary 管理多個動畫來源。4.7 繼續在此基礎上改良編輯器體驗。
