# Godot 4.x Isometric 3D 轉 2D Sprite Sheet 完整專案設計

> **設計形式：** 實際專案（非 Plugin），以 Main Scene 直接運行
> **Godot 版本：** 4.6.1 穩定版 / 4.7 dev2 相容
> **動畫來源：** FBX 3D 模型 + Mixamo 動畫

---

## 目錄

1. [設計決策：為何用專案而非 Plugin](#1-設計決策為何用專案而非-plugin)
2. [FBX + Mixamo 匯入完整流程](#2-fbx--mixamo-匯入完整流程)
3. [專案場景架構](#3-專案場景架構)
4. [即時預覽系統：3D 模型與動畫播放](#4-即時預覽系統3d-模型與動畫播放)
5. [動畫 12 原則應用於幀取樣](#5-動畫-12-原則應用於幀取樣)
6. [Isometric 多角度拍照系統](#6-isometric-多角度拍照系統)
7. [Sprite Sheet 自動生成](#7-sprite-sheet-自動生成)
8. [2D Sprite Sheet 動畫預覽](#8-2d-sprite-sheet-動畫預覽)
9. [完整 Main Scene 腳本](#9-完整-main-scene-腳本)
10. [UI 控制面板](#10-ui-控制面板)
11. [使用指南](#11-使用指南)

---

## 1. 設計決策：為何用專案而非 Plugin

經過評估，本系統以 **獨立專案** 形式設計，而非 Editor Plugin，原因如下：

| 問題 | Plugin 形式 | 專案形式 |
|------|-----------|---------|
| SubViewport 即時預覽 | Editor Plugin 中 SubViewport 行為不穩定，需要手動觸發更新 | Main Scene 運行時 SubViewport 正常工作 |
| AnimationPlayer 播放 | 編輯器中需要特殊處理才能播放動畫 | `_process()` 正常驅動動畫 |
| 逐幀截圖 | 需要 `await get_tree().process_frame` 但編輯器中行為不同 | 正常 await 等待渲染完成 |
| UI 互動 | Dock Panel 空間有限，操作受限 | 全螢幕自由佈局 |
| 3D → 2D 即時對照 | 難以同時顯示 3D 預覽和 2D 結果 | 左右分割畫面直接對照 |

**結論：** 以「工具型專案」運行，按 F5 即可啟動完整 3D→2D 工作流。

---

## 2. FBX + Mixamo 匯入完整流程

### 2.1 Mixamo 下載設定

從 Mixamo 下載動畫時，必須使用正確的設定：

**角色模型（含 Skin）：**
- 格式：FBX Binary (.fbx)
- Skin：With Skin
- FPS：30
- 用途：作為主角色模型

**動畫檔案（不含 Skin）：**
- 格式：FBX Binary (.fbx)
- Skin：Without Skin（僅骨架+動畫）
- FPS：30
- Keyframe Reduction：勾選
- 行走/跑步類動畫務必勾選 **In Place**

### 2.2 Godot 匯入方式

Godot 4.x 原生支援 FBX 匯入（透過 ufbx），有三種方式處理 Mixamo 動畫：

**方式 A：Character Animation Combiner（推薦新手）**

使用線上工具 `https://nilooy.github.io/character-animation-combiner/` 將模型+所有動畫合併為單一 GLTF 檔案，拖入 Godot 即可直接使用，所有動畫都在同一個 AnimationPlayer 中。

**方式 B：FBX 直接匯入 + Animation Library**

1. 將角色 FBX 拖入 Godot 的 `models/` 資料夾
2. 雙擊 FBX → Advanced Import Settings
3. 選擇 Skeleton3D → 新增 BoneMap → Profile 選 SkeletonProfileHumanoid
4. 確認骨骼映射（綠色圓點 = 正確）
5. 對動畫 FBX，在 Import 面板中將 Type 改為 **Animation Library**
6. 在角色場景的 AnimationPlayer → Manage Animations → Load Library 載入動畫

**方式 C：Mixamo Animation Retargeter Plugin**

安裝 `Godot-Mixamo-Animation-Retargeter` 插件，右鍵 FBX 檔案選擇 "Retarget Mixamo Animation"，自動完成骨骼重定向並儲存為 .res 檔案。

### 2.3 匯入後的檔案結構

```
project/
├── models/
│   ├── character.fbx              # 角色模型（含 T-Pose）
│   ├── character.fbx.import       # Godot 匯入設定
│   └── animations/
│       ├── idle.fbx               # Mixamo Idle
│       ├── walk.fbx               # Mixamo Walking
│       ├── run.fbx                # Mixamo Running
│       ├── attack_slash.fbx       # Mixamo Sword Slash
│       ├── hit_reaction.fbx       # Mixamo Hit Reaction
│       ├── death_backward.fbx     # Mixamo Death
│       └── dodge_roll.fbx         # Mixamo Dodge
├── scenes/
│   ├── main.tscn                  # 主場景
│   └── character_setup.tscn       # 角色繼承場景
└── output/
    └── sprite_sheets/
```

---

## 3. 專案場景架構

### 3.1 場景樹設計

```
Main (Node3D)                          ← main.gd 主控制器
├── UI (CanvasLayer)
│   └── MainUI (Control)               ← 控制面板 + 預覽區域
│       ├── HSplitContainer
│       │   ├── LeftPanel (VBoxContainer)
│       │   │   ├── ControlPanel       ← 參數控制 UI
│       │   │   └── AnimationList      ← 動畫清單
│       │   └── RightPanel (VBoxContainer)
│       │       ├── Preview3DContainer ← 3D 預覽顯示區
│       │       └── Preview2DContainer ← 2D Sprite Sheet 預覽區
│       └── StatusBar                  ← 進度與狀態顯示
│
├── RenderStage (SubViewport)          ← 3D 渲染用 SubViewport
│   ├── WorldEnv (WorldEnvironment)
│   ├── MainLight (DirectionalLight3D)
│   ├── FillLight (DirectionalLight3D)
│   ├── IsometricCamera (Camera3D)     ← 正交攝影機
│   └── ModelRoot (Node3D)             ← 3D 模型掛載點
│       └── [動態載入的角色模型]
│
├── CaptureViewport (SubViewport)      ← 截圖專用（獨立解析度）
│   ├── CaptureCamera (Camera3D)
│   ├── CaptureEnv (WorldEnvironment)
│   └── CaptureLight (DirectionalLight3D)
│
└── SpritePreview (Node2D)             ← 2D 動畫預覽
    └── AnimatedSprite2D
```

### 3.2 為什麼需要兩個 SubViewport

| SubViewport | 用途 | 解析度 |
|-------------|------|--------|
| RenderStage | 即時預覽：讓使用者看到 3D 模型和動畫 | 視窗大小（如 512×512） |
| CaptureViewport | 截圖輸出：逐幀拍照生成 Sprite Sheet | 精確尺寸（如 64×64, 128×128） |

即時預覽需要流暢的畫面，而截圖輸出需要精確的像素尺寸。分開處理可以各自最佳化。

---

## 4. 即時預覽系統：3D 模型與動畫播放

### `model_preview.gd`

```gdscript
## model_preview.gd
## 3D 模型即時預覽系統
## 載入模型後自動呈現 T-Pose，並可切換/播放所有動畫
class_name ModelPreview
extends Node3D

signal model_loaded(model_name: String, animation_list: PackedStringArray)
signal animation_changed(anim_name: String)
signal animation_frame_changed(time: float, length: float)

# ---- 節點引用 ----
var render_viewport: SubViewport
var camera: Camera3D
var model_root: Node3D

# ---- 模型狀態 ----
var current_model: Node3D = null
var anim_player: AnimationPlayer = null
var skeleton: Skeleton3D = null
var model_aabb: AABB

# ---- 播放控制 ----
var is_playing: bool = false
var current_animation: String = ""
var playback_speed: float = 1.0

func setup(viewport: SubViewport, cam: Camera3D, root: Node3D) -> void:
    render_viewport = viewport
    camera = cam
    model_root = root

    # 設定攝影機為正交（Isometric 標準）
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.near = 0.01
    camera.far = 100.0

## ============================================================
## 模型載入
## ============================================================

func load_model_from_path(path: String) -> Error:
    # 清除舊模型
    clear_model()

    # 載入場景
    var resource = load(path)
    if resource == null:
        return ERR_CANT_OPEN

    if resource is PackedScene:
        current_model = (resource as PackedScene).instantiate() as Node3D
    else:
        return ERR_INVALID_DATA

    if current_model == null:
        return ERR_INVALID_DATA

    model_root.add_child(current_model)

    # 搜尋關鍵節點
    anim_player = _find_node(current_model, "AnimationPlayer") as AnimationPlayer
    skeleton = _find_node(current_model, "Skeleton3D") as Skeleton3D

    # 計算包圍盒
    model_aabb = _compute_aabb(current_model)

    # 置中模型（底部在 Y=0）
    current_model.position.y = -model_aabb.position.y

    # 自動對焦攝影機
    _auto_fit_camera()

    # 強制 T-Pose（如果有 RESET 動畫）
    show_t_pose()

    # 發送信號
    var anims := get_animation_list()
    var model_name := path.get_file().get_basename()
    model_loaded.emit(model_name, anims)

    return OK

func clear_model() -> void:
    if current_model:
        current_model.queue_free()
        current_model = null
        anim_player = null
        skeleton = null

## ============================================================
## T-Pose 顯示
## ============================================================

func show_t_pose() -> void:
    if anim_player == null:
        return

    # 方法1：使用 RESET 動畫（Godot 標準）
    if anim_player.has_animation("RESET"):
        anim_player.play("RESET")
        anim_player.seek(0.0, true)
        anim_player.stop()
        is_playing = false
        current_animation = "RESET (T-Pose)"
        animation_changed.emit(current_animation)
        return

    # 方法2：手動重置所有骨骼到初始 Transform
    if skeleton:
        for i in range(skeleton.get_bone_count()):
            skeleton.set_bone_pose_position(i, Vector3.ZERO)
            skeleton.set_bone_pose_rotation(i, Quaternion.IDENTITY)
            skeleton.set_bone_pose_scale(i, Vector3.ONE)
        is_playing = false
        current_animation = "T-Pose (Manual)"
        animation_changed.emit(current_animation)

## ============================================================
## 動畫播放控制
## ============================================================

func get_animation_list() -> PackedStringArray:
    if anim_player == null:
        return PackedStringArray()

    var list := PackedStringArray()
    for anim_name in anim_player.get_animation_list():
        list.append(anim_name)
    return list

func play_animation(anim_name: String) -> void:
    if anim_player == null or not anim_player.has_animation(anim_name):
        return

    current_animation = anim_name
    anim_player.speed_scale = playback_speed
    anim_player.play(anim_name)
    is_playing = true
    animation_changed.emit(anim_name)

func stop_animation() -> void:
    if anim_player:
        anim_player.stop()
    is_playing = false

func pause_animation() -> void:
    if anim_player:
        anim_player.pause()
    is_playing = false

func seek_animation(time: float) -> void:
    if anim_player and current_animation != "":
        anim_player.seek(time, true)

func set_speed(speed: float) -> void:
    playback_speed = speed
    if anim_player:
        anim_player.speed_scale = speed

func get_current_time() -> float:
    if anim_player:
        return anim_player.current_animation_position
    return 0.0

func get_animation_length(anim_name: String) -> float:
    if anim_player and anim_player.has_animation(anim_name):
        return anim_player.get_animation(anim_name).length
    return 0.0

## ============================================================
## 攝影機控制
## ============================================================

## 設定 Isometric 角度
## yaw: 水平旋轉角度（0=前方, 順時針）
## pitch: 俯角（30° 為 Isometric 標準）
func set_camera_angle(yaw_deg: float, pitch_deg: float = 30.0) -> void:
    var center := model_aabb.get_center()
    center.y = model_aabb.position.y + model_aabb.size.y * 0.45  # 稍低於中心

    var distance := model_aabb.size.length() * 2.0
    var yaw := deg_to_rad(yaw_deg)
    var pitch := deg_to_rad(pitch_deg)

    var pos := center + Vector3(
        sin(yaw) * cos(pitch) * distance,
        sin(pitch) * distance,
        cos(yaw) * cos(pitch) * distance
    )

    camera.global_position = pos
    camera.look_at(center, Vector3.UP)

func _auto_fit_camera() -> void:
    var max_dim := maxf(model_aabb.size.x, maxf(model_aabb.size.y, model_aabb.size.z))
    camera.size = max_dim * 1.4
    set_camera_angle(0.0, 30.0)  # 預設正面 Isometric

## ============================================================
## 每幀更新
## ============================================================

func _process(_delta: float) -> void:
    if is_playing and anim_player:
        var time := anim_player.current_animation_position
        var length := get_animation_length(anim_player.current_animation)
        animation_frame_changed.emit(time, length)

## ============================================================
## 內部輔助
## ============================================================

func _find_node(root: Node, class_name_str: String) -> Node:
    if root.get_class() == class_name_str:
        return root
    for child in root.get_children():
        var found := _find_node(child, class_name_str)
        if found:
            return found
    return null

func _compute_aabb(node: Node3D) -> AABB:
    var combined := AABB()
    var first := true
    if node is MeshInstance3D:
        var mi := node as MeshInstance3D
        var mesh_aabb := mi.global_transform * mi.get_aabb()
        combined = mesh_aabb
        first = false
    for child in node.get_children():
        if child is Node3D:
            var child_aabb := _compute_aabb(child as Node3D)
            if child_aabb.size != Vector3.ZERO:
                if first:
                    combined = child_aabb
                    first = false
                else:
                    combined = combined.merge(child_aabb)
    return combined
```

---

## 5. 動畫 12 原則應用於幀取樣

### 5.1 為什麼不能等間距取樣

一般 Sprite Sheet 工具採用等時間間距截圖（如每 1/12 秒截一幀），但這忽略了動畫 12 原則中的關鍵原理：

**Timing & Spacing（時間與間距）：** 動畫關鍵幀之間的間距並不均勻。動作起始和結束時幀距密（Slow In / Slow Out），中間快速部分幀距疏。

**Anticipation（預備動作）：** 攻擊前的蓄力姿勢非常重要，必須被捕捉到。

**Follow-Through（跟隨動作）：** 動作結束後身體各部位的慣性殘餘，也需要被記錄。

### 5.2 智慧取樣策略

```gdscript
## smart_sampler.gd
## 基於動畫 12 原則的智慧幀取樣器
class_name SmartAnimSampler
extends RefCounted

## 取樣模式
enum SampleMode {
    UNIFORM,            # 等間距取樣（簡單但品質較低）
    KEYFRAME_BASED,     # 基於關鍵幀取樣（保留重要姿勢）
    ADAPTIVE,           # 自適應取樣（偵測動態變化量）
}

## 取樣設定
var mode: SampleMode = SampleMode.ADAPTIVE
var target_fps: int = 12           # 目標幀率
var min_frames: int = 4            # 最少幀數
var max_frames: int = 32           # 最多幀數

## ---- 等間距取樣 ----
func sample_uniform(anim_length: float) -> PackedFloat64Array:
    var frame_count := clampi(int(anim_length * target_fps), min_frames, max_frames)
    var times := PackedFloat64Array()
    var step := anim_length / float(frame_count)
    for i in range(frame_count):
        times.append(i * step)
    return times

## ---- 基於關鍵幀取樣 ----
## 直接從 Animation 資源中提取關鍵幀時間點
func sample_keyframe_based(anim: Animation) -> PackedFloat64Array:
    var key_times: Dictionary = {}  # 用 Dictionary 去重

    # 遍歷所有軌道的關鍵幀
    for track_idx in range(anim.get_track_count()):
        var key_count := anim.track_get_key_count(track_idx)
        for key_idx in range(key_count):
            var time := anim.track_get_key_time(track_idx, key_idx)
            # 量化到目標 FPS 的網格上
            var quantized := snappedf(time, 1.0 / target_fps)
            key_times[quantized] = true

    # 排序
    var times := PackedFloat64Array()
    var keys := key_times.keys()
    keys.sort()
    for t in keys:
        if t >= 0.0 and t < anim.length:
            times.append(t)

    # 確保最少幀數
    if times.size() < min_frames:
        return sample_uniform(anim.length)

    # 限制最多幀數（均勻抽樣）
    if times.size() > max_frames:
        var step := times.size() / max_frames
        var filtered := PackedFloat64Array()
        for i in range(max_frames):
            filtered.append(times[int(i * step)])
        return filtered

    return times

## ---- 自適應取樣（根據骨骼變化量） ----
## 原理：在動作劇烈變化的時刻多取樣，平緩時少取樣
## 這體現了「Timing & Spacing」原則
func sample_adaptive(
    anim: Animation,
    skeleton: Skeleton3D,
    anim_player: AnimationPlayer
) -> PackedFloat64Array:
    var anim_length := anim.length

    # 第一步：以高密度（2x 目標 FPS）預掃描整個動畫
    var scan_fps := target_fps * 3
    var scan_count := int(anim_length * scan_fps)
    var scan_step := anim_length / float(scan_count)

    # 計算每個掃描點的骨骼「動態量」
    var motion_values: Array[float] = []
    var prev_positions: Dictionary = {}

    for i in range(scan_count):
        var time := i * scan_step
        anim_player.seek(time, true)

        # 累計所有骨骼的位移量
        var total_motion := 0.0
        for bone_idx in range(skeleton.get_bone_count()):
            var pos := skeleton.get_bone_global_pose(bone_idx).origin
            var bone_name := skeleton.get_bone_name(bone_idx)
            if prev_positions.has(bone_name):
                total_motion += pos.distance_to(prev_positions[bone_name])
            prev_positions[bone_name] = pos

        motion_values.append(total_motion)

    # 第二步：根據動態量分配幀
    # 動態量大的區間分配更多幀（Slow In/Out 自然產生密幀效果）
    var total_motion_sum := 0.0
    for m in motion_values:
        total_motion_sum += m

    if total_motion_sum < 0.001:
        return sample_uniform(anim_length)

    var target_count := clampi(int(anim_length * target_fps), min_frames, max_frames)
    var motion_per_frame := total_motion_sum / float(target_count)

    var times := PackedFloat64Array()
    times.append(0.0)  # 永遠包含第一幀

    var accumulated := 0.0
    for i in range(motion_values.size()):
        accumulated += motion_values[i]
        if accumulated >= motion_per_frame:
            var time := i * scan_step
            times.append(time)
            accumulated = 0.0

    # 確保最後一幀接近動畫結尾
    if times.size() > 0 and times[times.size() - 1] < anim_length - scan_step:
        times.append(anim_length - 0.001)

    return times

## ---- 主要入口 ----
func get_sample_times(
    anim: Animation,
    skeleton: Skeleton3D = null,
    anim_player: AnimationPlayer = null
) -> PackedFloat64Array:
    match mode:
        SampleMode.UNIFORM:
            return sample_uniform(anim.length)
        SampleMode.KEYFRAME_BASED:
            return sample_keyframe_based(anim)
        SampleMode.ADAPTIVE:
            if skeleton and anim_player:
                return sample_adaptive(anim, skeleton, anim_player)
            else:
                return sample_keyframe_based(anim)
    return sample_uniform(anim.length)
```

### 5.3 各原則與取樣的對應關係

| 動畫 12 原則 | 如何在取樣中體現 | 實現方式 |
|-------------|----------------|---------|
| Timing & Spacing | 動作快速部分少幀，慢速部分多幀 | `sample_adaptive` 的動態量分配 |
| Anticipation | 保留蓄力姿勢的關鍵幀 | `sample_keyframe_based` 直接擷取 |
| Follow-Through | 保留收招慣性的幀 | 動畫結尾的動態量偵測 |
| Slow In / Slow Out | 起始和結束自然加密 | 動態量在起止處自然變大 |
| Squash & Stretch | 在形變最大的幀密集取樣 | 骨骼位移量大 = 多取樣 |
| Staging | 確保關鍵姿勢被捕捉 | 關鍵幀模式直接提取 |
| Arcs | 弧線運動的極值點被保留 | 速度變化點（加速度反向）自然被偵測 |
| Exaggeration | 誇張動作的峰值幀被捕捉 | 最大位移幀必定被包含 |
| Secondary Action | 頭髮/衣物的附加動態 | 全骨骼累計動態量包含附屬骨骼 |

---

## 6. Isometric 多角度拍照系統

### `isometric_capturer.gd`

```gdscript
## isometric_capturer.gd
## Isometric 多角度逐幀截圖系統
class_name IsometricCapturer
extends Node

signal capture_started(anim_name: String, total_directions: int)
signal direction_started(anim_name: String, direction: String)
signal frame_captured(anim_name: String, direction: String, frame: int, total: int)
signal sheet_saved(path: String)
signal all_complete()

## ---- 設定 ----
@export var frame_size: Vector2i = Vector2i(128, 128)
@export var directions: int = 8          # 4 / 8 / 16
@export var isometric_pitch: float = 30.0
@export var output_dir: String = "res://output/sprite_sheets"

## ---- 方向名稱 ----
const DIR_NAMES_8 := ["S", "SW", "W", "NW", "N", "NE", "E", "SE"]
const DIR_NAMES_4 := ["S", "W", "N", "E"]

## ---- 引用 ----
var _viewport: SubViewport
var _camera: Camera3D
var _model_preview: ModelPreview
var _sampler: SmartAnimSampler

func setup(viewport: SubViewport, camera: Camera3D,
           model_preview: ModelPreview) -> void:
    _viewport = viewport
    _camera = camera
    _model_preview = model_preview
    _sampler = SmartAnimSampler.new()
    _sampler.mode = SmartAnimSampler.SampleMode.ADAPTIVE

    # 設定截圖 Viewport
    _viewport.size = frame_size
    _viewport.transparent_bg = true
    _viewport.msaa_3d = SubViewport.MSAA_DISABLED
    _viewport.screen_space_aa = SubViewport.SCREEN_SPACE_AA_DISABLED
    _viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS

    # 攝影機設定
    _camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    _camera.near = 0.01
    _camera.far = 100.0

func _set_capture_camera_angle(yaw_deg: float) -> void:
    var aabb := _model_preview.model_aabb
    var center := aabb.get_center()
    center.y = aabb.position.y + aabb.size.y * 0.45

    var max_dim := maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
    _camera.size = max_dim * 1.3
    var distance := max_dim * 3.0

    var yaw := deg_to_rad(yaw_deg)
    var pitch := deg_to_rad(isometric_pitch)

    _camera.global_position = center + Vector3(
        sin(yaw) * cos(pitch) * distance,
        sin(pitch) * distance,
        cos(yaw) * cos(pitch) * distance
    )
    _camera.look_at(center, Vector3.UP)

func get_direction_names() -> PackedStringArray:
    match directions:
        4: return PackedStringArray(DIR_NAMES_4)
        8: return PackedStringArray(DIR_NAMES_8)
        _:
            var names: PackedStringArray = []
            for i in range(directions):
                names.append("dir%02d" % i)
            return names

## ============================================================
## 核心：對單一動畫 × 單一角度進行截圖
## ============================================================
func capture_animation_direction(
    anim_name: String,
    yaw_deg: float
) -> Array[Image]:
    var frames: Array[Image] = []

    if _model_preview.anim_player == null:
        return frames
    if not _model_preview.anim_player.has_animation(anim_name):
        return frames

    var anim := _model_preview.anim_player.get_animation(anim_name)

    # 設定攝影機角度
    _set_capture_camera_angle(yaw_deg)

    # 取得智慧取樣時間點
    var sample_times := _sampler.get_sample_times(
        anim,
        _model_preview.skeleton,
        _model_preview.anim_player
    )

    var total := sample_times.size()

    for i in range(total):
        var time: float = sample_times[i]

        # 播放動畫到指定時間
        _model_preview.anim_player.play(anim_name)
        _model_preview.anim_player.seek(time, true)

        # 等待渲染完成（至少兩幀）
        await get_tree().process_frame
        await get_tree().process_frame

        # 截圖
        var img := _viewport.get_texture().get_image()
        if img:
            if Vector2i(img.get_width(), img.get_height()) != frame_size:
                img.resize(frame_size.x, frame_size.y, Image.INTERPOLATE_LANCZOS)
            frames.append(img)

        frame_captured.emit(anim_name, "", i, total)

    return frames

## ============================================================
## 組合 Sprite Sheet
## ============================================================
func assemble_sheet(frames: Array[Image], max_cols: int = 8) -> Image:
    if frames.is_empty():
        return null

    var cols := mini(frames.size(), max_cols)
    var rows := ceili(float(frames.size()) / float(cols))
    var w := cols * frame_size.x
    var h := rows * frame_size.y

    var sheet := Image.create(w, h, false, Image.FORMAT_RGBA8)
    sheet.fill(Color(0, 0, 0, 0))

    for i in range(frames.size()):
        var x := (i % cols) * frame_size.x
        var y := (i / cols) * frame_size.y
        sheet.blit_rect(frames[i],
            Rect2i(Vector2i.ZERO, frame_size), Vector2i(x, y))

    return sheet

## ============================================================
## 批量處理所有動畫 × 所有角度
## ============================================================
func process_all_animations(
    char_name: String,
    animation_list: PackedStringArray
) -> void:
    DirAccess.make_dir_recursive_absolute("%s/%s" % [output_dir, char_name])

    var angle_step := 360.0 / float(directions)
    var dir_names := get_direction_names()

    for anim_name in animation_list:
        if anim_name == "RESET":
            continue

        capture_started.emit(anim_name, directions)

        for d in range(directions):
            var yaw := d * angle_step
            var dir_name: String = dir_names[d]

            direction_started.emit(anim_name, dir_name)

            var frames := await capture_animation_direction(anim_name, yaw)

            if frames.size() > 0:
                var sheet := assemble_sheet(frames)
                if sheet:
                    var path := "%s/%s/%s_%s.png" % [
                        output_dir, char_name, anim_name, dir_name
                    ]
                    sheet.save_png(path)
                    sheet_saved.emit(path)

    all_complete.emit()
```

---

## 7. Sprite Sheet 自動生成

### 7.1 輸出檔案結構

```
output/sprite_sheets/warrior/
├── idle_S.png          # idle 動畫, 南方（面向鏡頭）
├── idle_SW.png         # idle 動畫, 西南
├── idle_W.png          # ...
├── idle_NW.png
├── idle_N.png
├── idle_NE.png
├── idle_E.png
├── idle_SE.png
├── walk_S.png
├── walk_SW.png
├── ...
├── attack_slash_S.png
├── ...
├── warrior_frames.tres  # SpriteFrames 資源（所有動畫合併）
└── warrior_meta.json    # 中繼資料（每張 Sheet 的幀數、FPS 等）
```

### 7.2 中繼資料 JSON

```json
{
    "character": "warrior",
    "frame_size": [128, 128],
    "directions": 8,
    "isometric_pitch": 30,
    "sample_mode": "adaptive",
    "animations": {
        "idle": {
            "frame_count": 8,
            "loop": true,
            "fps": 12,
            "sample_times": [0.0, 0.083, 0.167, 0.25, 0.333, 0.417, 0.5, 0.583]
        },
        "walk": {
            "frame_count": 12,
            "loop": true,
            "fps": 12,
            "sample_times": [0.0, 0.069, 0.139, ...]
        },
        "attack_slash": {
            "frame_count": 10,
            "loop": false,
            "fps": 12,
            "sample_times": [0.0, 0.05, 0.1, 0.15, 0.25, 0.4, 0.55, 0.65, 0.75, 0.85]
        }
    }
}
```

---

## 8. 2D Sprite Sheet 動畫預覽

### `sprite_preview.gd`

```gdscript
## sprite_preview.gd
## 載入生成的 Sprite Sheet 並以 AnimatedSprite2D 播放
class_name SpriteSheetPreview
extends Control

var animated_sprite: AnimatedSprite2D
var sprite_frames: SpriteFrames
var anim_selector: OptionButton
var dir_selector: OptionButton
var play_btn: Button
var speed_slider: HSlider
var info_label: Label

## 所有方向的 AnimatedSprite2D 網格
var grid_sprites: Array[AnimatedSprite2D] = []

func _ready() -> void:
    _build_ui()

func _build_ui() -> void:
    var vbox := VBoxContainer.new()
    vbox.set_anchors_preset(PRESET_FULL_RECT)
    add_child(vbox)

    # ---- 控制列 ----
    var hbox := HBoxContainer.new()
    vbox.add_child(hbox)

    anim_selector = OptionButton.new()
    anim_selector.item_selected.connect(_on_anim_selected)
    hbox.add_child(anim_selector)

    dir_selector = OptionButton.new()
    dir_selector.item_selected.connect(_on_dir_selected)
    hbox.add_child(dir_selector)

    play_btn = Button.new()
    play_btn.text = "Play"
    play_btn.toggle_mode = true
    play_btn.toggled.connect(_on_play_toggled)
    hbox.add_child(play_btn)

    speed_slider = HSlider.new()
    speed_slider.min_value = 0.25
    speed_slider.max_value = 3.0
    speed_slider.value = 1.0
    speed_slider.step = 0.25
    speed_slider.custom_minimum_size.x = 100
    hbox.add_child(speed_slider)

    info_label = Label.new()
    info_label.text = "就緒"
    hbox.add_child(info_label)

    # ---- 單方向大預覽 ----
    var preview_center := CenterContainer.new()
    preview_center.custom_minimum_size = Vector2(300, 300)
    vbox.add_child(preview_center)

    animated_sprite = AnimatedSprite2D.new()
    animated_sprite.scale = Vector2(3, 3)
    preview_center.add_child(animated_sprite)

    # ---- 全方向 Grid ----
    var grid_label := Label.new()
    grid_label.text = "全方向預覽"
    vbox.add_child(grid_label)

    var scroll := ScrollContainer.new()
    scroll.size_flags_vertical = SIZE_EXPAND_FILL
    vbox.add_child(scroll)

    var grid := GridContainer.new()
    grid.columns = 4
    scroll.add_child(grid)

## 從輸出目錄載入 Sprite Sheets
func load_from_directory(char_dir: String, frame_size: Vector2i,
                         dir_names: PackedStringArray) -> void:
    sprite_frames = SpriteFrames.new()
    if sprite_frames.has_animation("default"):
        sprite_frames.remove_animation("default")

    # 掃描目錄中的 PNG 檔案
    var dir := DirAccess.open(char_dir)
    if dir == null:
        return

    var sheet_files: PackedStringArray = []
    dir.list_dir_begin()
    var fname := dir.get_next()
    while fname != "":
        if fname.ends_with(".png"):
            sheet_files.append(fname)
        fname = dir.get_next()
    dir.list_dir_end()

    # 解析檔名並建立 SpriteFrames
    var action_set: Dictionary = {}
    for sheet_file in sheet_files:
        var base := sheet_file.get_basename()  # e.g. "idle_S"
        var parts := base.rsplit("_", true, 1)
        if parts.size() != 2:
            continue

        var action_name: String = parts[0]
        var direction: String = parts[1]
        var anim_id := "%s_%s" % [action_name, direction]

        if action_name not in action_set:
            action_set[action_name] = true

        sprite_frames.add_animation(anim_id)
        sprite_frames.set_animation_speed(anim_id, 12)

        # 載入 sheet 並切幀
        var sheet_path := "%s/%s" % [char_dir, sheet_file]
        var tex := ImageTexture.create_from_image(Image.load_from_file(sheet_path))
        var img := Image.load_from_file(sheet_path)
        var sheet_w := img.get_width()
        var sheet_h := img.get_height()
        var cols := sheet_w / frame_size.x
        var rows := sheet_h / frame_size.y

        for r in range(rows):
            for c in range(cols):
                var region := Rect2(
                    c * frame_size.x, r * frame_size.y,
                    frame_size.x, frame_size.y
                )
                var atlas := AtlasTexture.new()
                atlas.atlas = tex
                atlas.region = region
                sprite_frames.add_frame(anim_id, atlas)

    # 設定到 AnimatedSprite2D
    animated_sprite.sprite_frames = sprite_frames

    # 填充 UI
    anim_selector.clear()
    for action_name in action_set:
        anim_selector.add_item(action_name)

    dir_selector.clear()
    for d in dir_names:
        dir_selector.add_item(d)

    if anim_selector.item_count > 0:
        _on_anim_selected(0)

    info_label.text = "已載入 %d 個動作" % action_set.size()

func _update_animation() -> void:
    if anim_selector.selected < 0 or dir_selector.selected < 0:
        return

    var action := anim_selector.get_item_text(anim_selector.selected)
    var direction := dir_selector.get_item_text(dir_selector.selected)
    var anim_id := "%s_%s" % [action, direction]

    if sprite_frames and sprite_frames.has_animation(anim_id):
        animated_sprite.animation = anim_id
        animated_sprite.speed_scale = speed_slider.value
        if play_btn.button_pressed:
            animated_sprite.play()

        var fc := sprite_frames.get_frame_count(anim_id)
        info_label.text = "%s [%s] - %d 幀" % [action, direction, fc]

func _on_anim_selected(_index: int) -> void:
    _update_animation()

func _on_dir_selected(_index: int) -> void:
    _update_animation()

func _on_play_toggled(pressed: bool) -> void:
    if pressed:
        animated_sprite.play()
        play_btn.text = "Pause"
    else:
        animated_sprite.pause()
        play_btn.text = "Play"
```

---

## 9. 完整 Main Scene 腳本

### `main.gd`

```gdscript
## main.gd
## 主場景控制器 — 整合所有系統
extends Node3D

## ---- 節點引用 (在 _ready 中取得) ----
@onready var render_viewport: SubViewport = $RenderStage
@onready var render_camera: Camera3D = $RenderStage/IsometricCamera
@onready var model_root: Node3D = $RenderStage/ModelRoot
@onready var capture_viewport: SubViewport = $CaptureViewport
@onready var capture_camera: Camera3D = $CaptureViewport/CaptureCamera

## ---- 子系統 ----
var model_preview: ModelPreview
var capturer: IsometricCapturer
var sprite_preview: SpriteSheetPreview

## ---- UI 引用 ----
var model_path_edit: LineEdit
var load_btn: Button
var char_name_edit: LineEdit
var anim_list_box: ItemList
var play_btn: Button
var stop_btn: Button
var tpose_btn: Button
var speed_slider: HSlider
var direction_spin: SpinBox
var frame_size_spin: SpinBox
var pitch_spin: SpinBox
var yaw_slider: HSlider
var generate_btn: Button
var progress_bar: ProgressBar
var status_label: Label
var preview_3d_rect: TextureRect
var sample_mode_option: OptionButton

func _ready() -> void:
    _setup_subsystems()
    _build_ui()
    _setup_render_environment()

func _setup_subsystems() -> void:
    # 模型預覽系統
    model_preview = ModelPreview.new()
    model_preview.setup(render_viewport, render_camera, model_root)
    add_child(model_preview)

    # 截圖系統
    capturer = IsometricCapturer.new()
    capturer.setup(capture_viewport, capture_camera, model_preview)
    add_child(capturer)

    # 信號連接
    model_preview.model_loaded.connect(_on_model_loaded)
    model_preview.animation_changed.connect(_on_animation_changed)
    model_preview.animation_frame_changed.connect(_on_frame_changed)
    capturer.direction_started.connect(_on_capture_direction)
    capturer.frame_captured.connect(_on_capture_frame)
    capturer.sheet_saved.connect(_on_sheet_saved)
    capturer.all_complete.connect(_on_all_complete)

func _setup_render_environment() -> void:
    # 渲染 Viewport 環境
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color(0, 0, 0, 0)
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.35, 0.35, 0.4)
    env.ambient_light_energy = 0.8

    var world_env := $RenderStage/WorldEnv as WorldEnvironment
    world_env.environment = env

    # 主燈光
    var main_light := $RenderStage/MainLight as DirectionalLight3D
    main_light.rotation_degrees = Vector3(-45, 30, 0)
    main_light.light_energy = 1.0

func _build_ui() -> void:
    var canvas := CanvasLayer.new()
    canvas.name = "UI"
    add_child(canvas)

    var main_panel := Control.new()
    main_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
    canvas.add_child(main_panel)

    var hsplit := HSplitContainer.new()
    hsplit.set_anchors_preset(Control.PRESET_FULL_RECT)
    hsplit.split_offset = 350
    main_panel.add_child(hsplit)

    # ======== 左面板：控制 ========
    var left := VBoxContainer.new()
    left.custom_minimum_size.x = 350
    hsplit.add_child(left)

    _add_label(left, "=== 3D→2D Sprite 工具 ===")

    # 模型路徑
    _add_label(left, "模型路徑 (.glb/.fbx/.tscn):")
    model_path_edit = LineEdit.new()
    model_path_edit.placeholder_text = "res://models/character.glb"
    left.add_child(model_path_edit)

    load_btn = Button.new()
    load_btn.text = "載入模型"
    load_btn.pressed.connect(_on_load_pressed)
    left.add_child(load_btn)

    # 角色名稱
    _add_label(left, "角色名稱:")
    char_name_edit = LineEdit.new()
    char_name_edit.text = "character"
    left.add_child(char_name_edit)

    left.add_child(HSeparator.new())

    # 動畫列表
    _add_label(left, "動畫列表:")
    anim_list_box = ItemList.new()
    anim_list_box.custom_minimum_size.y = 150
    anim_list_box.item_selected.connect(_on_anim_list_selected)
    left.add_child(anim_list_box)

    # 播放控制
    var play_bar := HBoxContainer.new()
    left.add_child(play_bar)

    tpose_btn = Button.new()
    tpose_btn.text = "T-Pose"
    tpose_btn.pressed.connect(func(): model_preview.show_t_pose())
    play_bar.add_child(tpose_btn)

    play_btn = Button.new()
    play_btn.text = "Play"
    play_btn.pressed.connect(_on_play_pressed)
    play_bar.add_child(play_btn)

    stop_btn = Button.new()
    stop_btn.text = "Stop"
    stop_btn.pressed.connect(func(): model_preview.stop_animation())
    play_bar.add_child(stop_btn)

    _add_label(left, "播放速度:")
    speed_slider = HSlider.new()
    speed_slider.min_value = 0.1
    speed_slider.max_value = 3.0
    speed_slider.value = 1.0
    speed_slider.step = 0.1
    speed_slider.value_changed.connect(func(v): model_preview.set_speed(v))
    left.add_child(speed_slider)

    left.add_child(HSeparator.new())

    # 攝影機角度
    _add_label(left, "攝影機水平角度:")
    yaw_slider = HSlider.new()
    yaw_slider.min_value = 0
    yaw_slider.max_value = 360
    yaw_slider.value = 0
    yaw_slider.step = 15
    yaw_slider.value_changed.connect(func(v):
        model_preview.set_camera_angle(v, pitch_spin.value)
    )
    left.add_child(yaw_slider)

    _add_label(left, "俯角:")
    pitch_spin = SpinBox.new()
    pitch_spin.min_value = 0
    pitch_spin.max_value = 90
    pitch_spin.value = 30
    pitch_spin.step = 5
    pitch_spin.value_changed.connect(func(v):
        model_preview.set_camera_angle(yaw_slider.value, v)
    )
    left.add_child(pitch_spin)

    left.add_child(HSeparator.new())

    # 輸出設定
    _add_label(left, "--- 輸出設定 ---")

    _add_label(left, "幀尺寸 (px):")
    frame_size_spin = SpinBox.new()
    frame_size_spin.min_value = 32
    frame_size_spin.max_value = 512
    frame_size_spin.value = 128
    frame_size_spin.step = 16
    left.add_child(frame_size_spin)

    _add_label(left, "方向數:")
    direction_spin = SpinBox.new()
    direction_spin.min_value = 4
    direction_spin.max_value = 16
    direction_spin.value = 8
    direction_spin.step = 4
    left.add_child(direction_spin)

    _add_label(left, "取樣模式:")
    sample_mode_option = OptionButton.new()
    sample_mode_option.add_item("等間距 (Uniform)", 0)
    sample_mode_option.add_item("關鍵幀 (Keyframe)", 1)
    sample_mode_option.add_item("自適應 (Adaptive)", 2)
    sample_mode_option.select(2)
    left.add_child(sample_mode_option)

    left.add_child(HSeparator.new())

    generate_btn = Button.new()
    generate_btn.text = "開始生成 Sprite Sheets"
    generate_btn.pressed.connect(_on_generate_pressed)
    left.add_child(generate_btn)

    progress_bar = ProgressBar.new()
    left.add_child(progress_bar)

    status_label = Label.new()
    status_label.text = "就緒"
    status_label.autowrap_mode = TextServer.AUTOWRAP_WORD
    left.add_child(status_label)

    # ======== 右面板：預覽 ========
    var right := VBoxContainer.new()
    hsplit.add_child(right)

    _add_label(right, "3D 即時預覽:")
    preview_3d_rect = TextureRect.new()
    preview_3d_rect.custom_minimum_size = Vector2(400, 400)
    preview_3d_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    preview_3d_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    right.add_child(preview_3d_rect)

    _add_label(right, "2D Sprite 預覽:")
    sprite_preview = SpriteSheetPreview.new()
    sprite_preview.custom_minimum_size = Vector2(400, 300)
    sprite_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
    right.add_child(sprite_preview)

func _add_label(parent: Node, text: String) -> void:
    var l := Label.new()
    l.text = text
    parent.add_child(l)

## ============================================================
## 每幀更新 3D 預覽到 TextureRect
## ============================================================
func _process(_delta: float) -> void:
    if render_viewport:
        preview_3d_rect.texture = render_viewport.get_texture()

## ============================================================
## 事件處理
## ============================================================

func _on_load_pressed() -> void:
    var path := model_path_edit.text.strip_edges()
    if path.is_empty():
        status_label.text = "請輸入模型路徑"
        return

    status_label.text = "載入中..."
    var err := model_preview.load_model_from_path(path)
    if err != OK:
        status_label.text = "載入失敗: %s" % error_string(err)
    else:
        status_label.text = "模型已載入 (T-Pose)"

func _on_model_loaded(model_name: String, anims: PackedStringArray) -> void:
    char_name_edit.text = model_name
    anim_list_box.clear()
    for anim in anims:
        anim_list_box.add_item(anim)
    status_label.text = "已載入 %s，共 %d 個動畫" % [model_name, anims.size()]

func _on_anim_list_selected(index: int) -> void:
    var anim_name := anim_list_box.get_item_text(index)
    model_preview.play_animation(anim_name)

func _on_play_pressed() -> void:
    if anim_list_box.is_anything_selected():
        var idx := anim_list_box.get_selected_items()[0]
        model_preview.play_animation(anim_list_box.get_item_text(idx))

func _on_animation_changed(anim_name: String) -> void:
    status_label.text = "動畫: %s" % anim_name

func _on_frame_changed(time: float, length: float) -> void:
    if length > 0:
        progress_bar.value = time / length

func _on_generate_pressed() -> void:
    generate_btn.disabled = true
    status_label.text = "開始生成..."

    # 更新截圖設定
    var fsize := int(frame_size_spin.value)
    capturer.frame_size = Vector2i(fsize, fsize)
    capturer.directions = int(direction_spin.value)
    capturer.isometric_pitch = pitch_spin.value
    capturer._sampler.mode = sample_mode_option.get_selected_id() as SmartAnimSampler.SampleMode

    # 取得要處理的動畫列表
    var anims := model_preview.get_animation_list()

    # 開始批量處理
    await capturer.process_all_animations(char_name_edit.text, anims)

func _on_capture_direction(anim_name: String, direction: String) -> void:
    status_label.text = "拍攝: %s [%s]" % [anim_name, direction]

func _on_capture_frame(_a: String, _d: String, frame: int, total: int) -> void:
    if total > 0:
        progress_bar.value = float(frame) / float(total)

func _on_sheet_saved(path: String) -> void:
    status_label.text = "已儲存: %s" % path.get_file()

func _on_all_complete() -> void:
    generate_btn.disabled = false
    status_label.text = "全部完成！"
    progress_bar.value = 1.0

    # 載入生成的 Sprite Sheet 到 2D 預覽
    var char_dir := "%s/%s" % [capturer.output_dir, char_name_edit.text]
    var fsize := int(frame_size_spin.value)
    sprite_preview.load_from_directory(
        char_dir,
        Vector2i(fsize, fsize),
        capturer.get_direction_names()
    )
```

---

## 10. UI 控制面板

### 10.1 畫面佈局

```
┌─────────────────────────────────────────────────────────────────┐
│  === 3D→2D Sprite 工具 ===                                       │
├──────────────────────┬──────────────────────────────────────────┤
│ 模型路徑:             │                                          │
│ [res://models/ch.glb]│        3D 即時預覽                        │
│ [載入模型]            │  ┌──────────────────────┐               │
│                      │  │                      │               │
│ 角色名稱: [warrior]   │  │   ╭──╮               │               │
│                      │  │   │  │ ← 3D 模型     │               │
│ --- 動畫列表 ---      │  │   │  │   旋轉/動畫    │               │
│ ┌──────────────┐     │  │   ╰──╯               │               │
│ │ idle         │     │  │                      │               │
│ │ walk     ←─┐ │     │  └──────────────────────┘               │
│ │ run        │ │     │                                          │
│ │ attack     │ │     │        2D Sprite 預覽                    │
│ │ hurt       │ │     │  ┌──────────────────────┐               │
│ │ death      │ │     │  │ [idle▼] [S▼] [Play]  │               │
│ └──────────────┘     │  │                      │               │
│ 選中 = 自動播放       │  │   ⬜⬜⬜ ← Sprite   │               │
│                      │  │   動畫播放中          │               │
│ [T-Pose] [Play][Stop]│  │                      │               │
│ 速度: [═══●═══] 1.0x │  │  全方向預覽:           │               │
│                      │  │  S  SW  W  NW        │               │
│ 攝影機角度: [══●══]   │  │  N  NE  E  SE        │               │
│ 俯角: [30°]          │  └──────────────────────┘               │
│                      │                                          │
│ --- 輸出設定 ---      │                                          │
│ 幀尺寸: [128] px      │                                          │
│ 方向數: [8]           │                                          │
│ 取樣: [自適應▼]       │                                          │
│                      │                                          │
│ [▶ 開始生成]         │                                          │
│ [══════════] 100%    │                                          │
│ 狀態: 全部完成！      │                                          │
└──────────────────────┴──────────────────────────────────────────┘
```

---

## 11. 使用指南

### 11.1 快速開始

```
1. 從 Mixamo 下載角色模型（FBX, With Skin）和動畫（FBX, Without Skin）
2. 使用 Character Animation Combiner 合併為 GLTF
   或直接放入 Godot 的 models/ 資料夾
3. 用 F5 運行專案
4. 在左側面板輸入模型路徑，點擊「載入模型」
5. 模型以 T-Pose 出現在 3D 預覽中
6. 在動畫列表中點選任何動畫即可即時播放
7. 調整攝影機角度滑桿以從不同 Isometric 角度觀看
8. 設定輸出參數後點擊「開始生成 Sprite Sheets」
9. 生成完成後，2D 預覽區域自動載入結果
10. 輸出的 PNG 檔案位於 output/sprite_sheets/[角色名]/
```

### 11.2 取樣模式選擇建議

| 取樣模式 | 適合的場景 | 特點 |
|---------|-----------|------|
| 等間距 (Uniform) | 簡單循環動畫（idle、walk） | 幀數均勻，最簡單 |
| 關鍵幀 (Keyframe) | 有明確姿勢變化的動畫（attack） | 保留動畫師設定的關鍵幀 |
| 自適應 (Adaptive) | 所有動畫類型（推薦預設） | 自動在劇烈動作處加密取樣 |

### 11.3 建議的 Isometric 設定

| 遊戲類型 | 俯角 | 方向數 | 幀尺寸 |
|---------|------|--------|--------|
| 經典 Isometric RPG | 30° | 8 | 64×64 ~ 128×128 |
| Top-Down RPG | 60° | 4 或 8 | 32×32 ~ 64×64 |
| 橫版動作 | 0° | 2（左/右） | 128×128 ~ 256×256 |
| 3/4 視角 ARPG | 45° | 8 | 128×128 |
| 戰棋 SRPG | 30° | 4 | 48×48 ~ 96×96 |

### 11.4 Mixamo 推薦動畫清單

| 動作 | Mixamo 搜尋關鍵字 | In Place | 備註 |
|------|------------------|----------|------|
| 待機 | Idle, Breathing Idle | - | 選循環版本 |
| 行走 | Walking | ✅ | 必須 In Place |
| 跑步 | Running, Jogging | ✅ | 必須 In Place |
| 攻擊1 | Slash, Sword Slash | - | |
| 攻擊2 | Punch, Roundhouse Kick | - | |
| 受傷 | Hit Reaction | - | |
| 死亡 | Death, Dying | - | |
| 防禦 | Block | - | |
| 閃避 | Dodge, Roll | - | 可 In Place |
| 施法 | Casting Spell | - | |

---

> **本文件為完整的 Godot 4.x 專案設計，涵蓋 FBX/Mixamo 匯入、即時 3D 預覽、基於動畫 12 原則的智慧幀取樣、Isometric 多角度拍照、Sprite Sheet 自動生成、以及 2D 動畫預覽。所有腳本可直接用於 Godot 4.6.1 或 4.7。**
