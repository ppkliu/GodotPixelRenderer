# 自動化 3D Model to 2D Sprite Sheet 轉換專案設計
# Camera 26度 Isometric 自動化管線

> **攝影機角度：** 26.57度（arctan(1/2) = 真正 Isometric 角度）
> **基底：** 基於現有 PixelRenderer 專案擴展
> **目標：** 拖入 GLB/FBX 模型 → 全自動輸出多方向 Sprite Sheet + SpriteFrames .tres

---

## 1. 設計目標與核心理念

### 1.1 為什麼用 26.57 度而非 30 度

| 角度 | 數學來源 | 像素比 | 適合場景 |
|------|---------|--------|---------|
| **26.57 度** | `arctan(1/2)` | 2:1 像素比 | 標準像素遊戲 Isometric（如 StarCraft、Diablo 2） |
| 30 度 | `arctan(1/√3)` | √3:1 | 真正數學等角投影，但像素不對齊 |
| 35.26 度 | `arctan(1/√2)` | √2:1 | 工程圖 Dimetric |

**選用 26.57 度**的原因：
- 像素遊戲中最常見的 Isometric 角度
- 2:1 水平:垂直像素比，格線完美對齊
- 與大多數 2D Isometric 框架（Godot TileMap、Tiled）的預設一致

### 1.2 與現有 PixelRenderer 的關係

```
┌────────────────────────────────────────────────────┐
│           AutoSpriteSheet (本專案新增)               │
│  CLI/UI 啟動 → 模型載入 → 動畫掃描 → 批量排程        │
├────────────────────────────────────────────────────┤
│           PixelRenderer (現有，不修改)               │
│  SubViewport → 像素化 Shader → 色彩量化 → 截圖       │
│  Camera / Light / Dithering / Edge Detection        │
├────────────────────────────────────────────────────┤
│           Extensions (本專案新增)                     │
│  IsometricOrbit → SmartSampler → SheetAssembler     │
│  → SpriteFramesGen → MetadataExporter               │
└────────────────────────────────────────────────────┘
```

**原則：不修改 PixelRenderer 任何原始碼。** 所有擴展以外掛腳本形式附加。

---

## 2. 完整檔案結構

```
g3to2Renderer/
├── PixelRenderer/                    # 原始 PixelRenderer（不動）
│   ├── PixelRenderer.tscn
│   └── data/
│       ├── scripts/
│       │   ├── PixelRenderer.gd
│       │   ├── models_spawner.gd
│       │   ├── models_handler.gd
│       │   └── ...
│       └── Shaders/
│
├── extensions/                       # 自動化擴展腳本
│   ├── auto_pipeline.gd             # 主管線控制器
│   ├── isometric_orbit_camera.gd    # 26度 Isometric 環繞攝影機
│   ├── smart_frame_sampler.gd       # 智慧幀取樣器
│   ├── sheet_assembler.gd           # Sprite Sheet 拼接器
│   ├── spriteframes_generator.gd    # SpriteFrames .tres 生成器
│   └── metadata_exporter.gd         # JSON 中繼資料匯出器
│
├── scenes/
│   └── auto_spritesheet.tscn        # 自動化專用場景
│
├── models/                           # 放入 GLB/FBX 模型
├── animations/                       # 放入 Mixamo 動畫 FBX
├── output/                           # 自動生成的 Sprite Sheets
│   └── {character_name}/
│       ├── idle_S.png
│       ├── idle_SW.png
│       ├── ...
│       ├── {character}_frames.tres
│       └── {character}_meta.json
│
├── project.godot
└── docs/design/
```

---

## 3. 自動化場景架構

### 3.1 場景樹 `auto_spritesheet.tscn`

```
AutoSpriteSheet (Node3D)              ← auto_pipeline.gd
│
├── RenderViewport (SubViewportContainer)
│   └── RenderStage (SubViewport)     ← 即時預覽 + 像素化 Shader
│       ├── WorldEnv (WorldEnvironment)
│       ├── KeyLight (DirectionalLight3D)   ← 45度主燈
│       ├── FillLight (DirectionalLight3D)  ← 補光
│       ├── RimLight (DirectionalLight3D)   ← 邊緣光（可選）
│       ├── OrbitCamera (Camera3D)          ← 26度正交攝影機
│       ├── ModelRoot (Node3D)              ← 模型掛載點
│       └── PixelPostProcess (ColorRect)    ← PixelRenderer Shader 後處理
│
├── CaptureViewport (SubViewport)     ← 截圖專用（精確解析度）
│   ├── CaptureCamera (Camera3D)
│   ├── CaptureEnv (WorldEnvironment)
│   ├── CaptureKeyLight (DirectionalLight3D)
│   └── CaptureModelRoot (Node3D)     ← 模型鏡像引用
│
├── UI (CanvasLayer)
│   └── AutoUI (Control)
│       ├── HSplitContainer
│       │   ├── ControlPanel (VBoxContainer)
│       │   │   ├── ModelPathInput
│       │   │   ├── AnimDirInput
│       │   │   ├── CharNameInput
│       │   │   ├── SettingsGroup
│       │   │   │   ├── FrameSizeSpin (32~512, default 128)
│       │   │   │   ├── DirectionsSpin (4/8/16, default 8)
│       │   │   │   ├── PitchSpin (default 26.57)
│       │   │   │   ├── SampleModeOption
│       │   │   │   └── FPSSpin (default 12)
│       │   │   ├── AnimationChecklist   ← 勾選要匯出的動畫
│       │   │   ├── GenerateButton
│       │   │   └── ProgressSection
│       │   │       ├── ProgressBar
│       │   │       └── StatusLabel
│       │   └── PreviewPanel (VBoxContainer)
│       │       ├── Preview3D (TextureRect)
│       │       └── Preview2D (SpriteSheetPreview)
│       └── LogPanel
│
└── SpritePreviewNode (Node2D)
    └── AnimatedSprite2D
```

### 3.2 兩個 SubViewport 的職責分工

| SubViewport | 用途 | 解析度 | 更新模式 |
|-------------|------|--------|---------|
| RenderStage | 即時預覽，含像素化 Shader | 800×800（畫面大小） | UPDATE_ONCE（由 Timer 控制 FPS） |
| CaptureViewport | 逐幀截圖，精確像素尺寸 | 128×128（或自訂） | UPDATE_ONCE（手動觸發） |

---

## 4. 核心腳本設計

### 4.1 `extensions/isometric_orbit_camera.gd` — 26度環繞攝影機

```gdscript
## isometric_orbit_camera.gd
## 26.57度 Isometric 正交攝影機環繞控制
## 真正 Isometric 角度 = arctan(1/2) ≈ 26.565 度
class_name IsometricOrbitCamera
extends RefCounted

## 攝影機角度與距離
const ISOMETRIC_PITCH: float = 26.565  # arctan(0.5) 度
var pitch: float = ISOMETRIC_PITCH
var distance: float = 5.0
var target: Vector3 = Vector3.ZERO

## 方向名稱對應表
const DIR_NAMES := {
    4: ["S", "W", "N", "E"],
    8: ["S", "SW", "W", "NW", "N", "NE", "E", "SE"],
    16: ["S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW",
         "N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE"],
}

## 初始化：根據模型 AABB 自動計算攝影機距離和正交 size
func setup_from_aabb(camera: Camera3D, aabb: AABB) -> void:
    target = aabb.get_center()
    # 對準略低於中心的位置（角色重心偏下半身）
    target.y = aabb.position.y + aabb.size.y * 0.45

    var max_dim := maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
    distance = max_dim * 2.5
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.size = max_dim * 1.3
    camera.near = 0.01
    camera.far = distance * 3.0

## 將攝影機定位到指定水平角度
## yaw_deg: 0=南（面向鏡頭）, 順時針增加
func apply_angle(camera: Camera3D, yaw_deg: float) -> void:
    var yaw_rad := deg_to_rad(yaw_deg)
    var pitch_rad := deg_to_rad(pitch)

    camera.global_position = target + Vector3(
        sin(yaw_rad) * cos(pitch_rad) * distance,
        sin(pitch_rad) * distance,
        cos(yaw_rad) * cos(pitch_rad) * distance
    )
    camera.look_at(target, Vector3.UP)

## 取得所有方向的角度列表
func get_angles(direction_count: int) -> Array[float]:
    var angles: Array[float] = []
    var step := 360.0 / float(direction_count)
    for i in range(direction_count):
        angles.append(i * step)
    return angles

## 取得方向名稱
func get_direction_names(count: int) -> PackedStringArray:
    if DIR_NAMES.has(count):
        return PackedStringArray(DIR_NAMES[count])
    var names: PackedStringArray = []
    for i in range(count):
        names.append("dir%02d" % i)
    return names
```

### 4.2 `extensions/smart_frame_sampler.gd` — 智慧幀取樣器

```gdscript
## smart_frame_sampler.gd
## 動畫幀智慧取樣 — 支援等間距、關鍵幀、自適應三種模式
class_name SmartFrameSampler
extends RefCounted

enum Mode {
    UNIFORM,         # 等間距（最簡單）
    KEYFRAME,        # 基於動畫關鍵幀
    ADAPTIVE,        # 基於骨骼動態量（最佳品質）
}

var mode: Mode = Mode.UNIFORM
var target_fps: int = 12
var min_frames: int = 4
var max_frames: int = 48

## 主入口
func get_sample_times(
    anim: Animation,
    skeleton: Skeleton3D = null,
    anim_player: AnimationPlayer = null
) -> PackedFloat64Array:
    match mode:
        Mode.UNIFORM:
            return _sample_uniform(anim.length)
        Mode.KEYFRAME:
            return _sample_keyframe(anim)
        Mode.ADAPTIVE:
            if skeleton and anim_player:
                return _sample_adaptive(anim, skeleton, anim_player)
            return _sample_keyframe(anim)
    return _sample_uniform(anim.length)

## 等間距取樣
func _sample_uniform(length: float) -> PackedFloat64Array:
    var count := clampi(int(length * target_fps), min_frames, max_frames)
    var times := PackedFloat64Array()
    var step := length / float(count)
    for i in range(count):
        times.append(i * step)
    return times

## 關鍵幀取樣：擷取動畫中實際的關鍵幀時間點
func _sample_keyframe(anim: Animation) -> PackedFloat64Array:
    var key_set: Dictionary = {}
    for track_idx in range(anim.get_track_count()):
        for key_idx in range(anim.track_get_key_count(track_idx)):
            var t := anim.track_get_key_time(track_idx, key_idx)
            var q := snappedf(t, 1.0 / target_fps)
            key_set[q] = true

    var sorted_keys := key_set.keys()
    sorted_keys.sort()

    var times := PackedFloat64Array()
    for t in sorted_keys:
        if t >= 0.0 and t < anim.length:
            times.append(t)

    if times.size() < min_frames:
        return _sample_uniform(anim.length)
    if times.size() > max_frames:
        var step := times.size() / max_frames
        var filtered := PackedFloat64Array()
        for i in range(max_frames):
            filtered.append(times[int(i * step)])
        return filtered
    return times

## 自適應取樣：在動態量大的時刻多取樣
func _sample_adaptive(
    anim: Animation,
    skeleton: Skeleton3D,
    anim_player: AnimationPlayer
) -> PackedFloat64Array:
    var length := anim.length
    var scan_fps := target_fps * 3
    var scan_count := int(length * scan_fps)
    var scan_step := length / float(scan_count)

    var motion_values: Array[float] = []
    var prev_positions: Dictionary = {}

    for i in range(scan_count):
        var time := i * scan_step
        anim_player.seek(time, true)

        var total_motion := 0.0
        for bone_idx in range(skeleton.get_bone_count()):
            var pos := skeleton.get_bone_global_pose(bone_idx).origin
            var name := skeleton.get_bone_name(bone_idx)
            if prev_positions.has(name):
                total_motion += pos.distance_to(prev_positions[name])
            prev_positions[name] = pos
        motion_values.append(total_motion)

    var total_sum := 0.0
    for m in motion_values:
        total_sum += m

    if total_sum < 0.001:
        return _sample_uniform(length)

    var count := clampi(int(length * target_fps), min_frames, max_frames)
    var per_frame := total_sum / float(count)

    var times := PackedFloat64Array()
    times.append(0.0)
    var accumulated := 0.0
    for i in range(motion_values.size()):
        accumulated += motion_values[i]
        if accumulated >= per_frame:
            times.append(i * scan_step)
            accumulated = 0.0

    if times.size() > 0 and times[times.size() - 1] < length - scan_step:
        times.append(length - 0.001)
    return times
```

### 4.3 `extensions/sheet_assembler.gd` — Sprite Sheet 拼接器

```gdscript
## sheet_assembler.gd
## 將截圖幀列表拼接為 Sprite Sheet PNG
class_name SheetAssembler
extends RefCounted

## 從 Image 陣列組裝 Sprite Sheet
## max_cols: 每行最多幀數
func assemble(frames: Array[Image], max_cols: int = 8) -> Image:
    if frames.is_empty():
        return null

    var fw := frames[0].get_width()
    var fh := frames[0].get_height()
    var cols := mini(frames.size(), max_cols)
    var rows := ceili(float(frames.size()) / float(cols))

    var sheet := Image.create(cols * fw, rows * fh, false, Image.FORMAT_RGBA8)
    sheet.fill(Color(0, 0, 0, 0))

    for i in range(frames.size()):
        var x := (i % cols) * fw
        var y := (i / cols) * fh
        sheet.blit_rect(
            frames[i],
            Rect2i(Vector2i.ZERO, Vector2i(fw, fh)),
            Vector2i(x, y)
        )
    return sheet

## 將 Sheet 儲存為 PNG
func save_sheet(sheet: Image, path: String) -> Error:
    return sheet.save_png(path)
```

### 4.4 `extensions/spriteframes_generator.gd` — SpriteFrames 資源生成器

```gdscript
## spriteframes_generator.gd
## 從 Sprite Sheet PNG 自動生成 SpriteFrames .tres 資源
class_name SpriteFramesGenerator
extends RefCounted

## 循環動畫關鍵字
const LOOP_KEYWORDS := ["idle", "walk", "run", "jog", "float", "fly", "swim", "breathe"]

## 從輸出目錄生成 SpriteFrames
func generate(
    output_dir: String,
    frame_size: Vector2i,
    fps: int = 12
) -> SpriteFrames:
    var sf := SpriteFrames.new()
    if sf.has_animation("default"):
        sf.remove_animation("default")

    var dir := DirAccess.open(output_dir)
    if dir == null:
        return sf

    dir.list_dir_begin()
    var fname := dir.get_next()
    while fname != "":
        if fname.ends_with(".png"):
            var anim_id := fname.get_basename()  # e.g. "idle_S"
            sf.add_animation(anim_id)
            sf.set_animation_speed(anim_id, fps)
            sf.set_animation_loop(anim_id, _should_loop(anim_id))

            var img := Image.load_from_file("%s/%s" % [output_dir, fname])
            var tex := ImageTexture.create_from_image(img)
            var cols := img.get_width() / frame_size.x
            var rows := img.get_height() / frame_size.y

            for r in range(rows):
                for c in range(cols):
                    var region := Rect2(
                        c * frame_size.x, r * frame_size.y,
                        frame_size.x, frame_size.y
                    )
                    var atlas := AtlasTexture.new()
                    atlas.atlas = tex
                    atlas.region = region
                    # 跳過全透明幀（空白填充）
                    if not _is_blank_frame(img, region):
                        sf.add_frame(anim_id, atlas)

        fname = dir.get_next()
    dir.list_dir_end()
    return sf

func _should_loop(anim_id: String) -> bool:
    var lower := anim_id.to_lower()
    for keyword in LOOP_KEYWORDS:
        if lower.contains(keyword):
            return true
    return false

func _is_blank_frame(img: Image, region: Rect2) -> bool:
    # 快速檢查：取樣中心像素和四角的 alpha
    var check_points := [
        Vector2i(int(region.position.x + region.size.x / 2),
                 int(region.position.y + region.size.y / 2)),
        Vector2i(int(region.position.x + 2), int(region.position.y + 2)),
        Vector2i(int(region.end.x - 2), int(region.end.y - 2)),
    ]
    for pt in check_points:
        if pt.x < img.get_width() and pt.y < img.get_height():
            if img.get_pixel(pt.x, pt.y).a > 0.01:
                return false
    return true
```

### 4.5 `extensions/metadata_exporter.gd` — JSON 中繼資料匯出

```gdscript
## metadata_exporter.gd
## 匯出 Sprite Sheet 中繼資料 JSON（供外部工具讀取）
class_name MetadataExporter
extends RefCounted

## 匯出完整中繼資料
func export_json(
    output_path: String,
    char_name: String,
    frame_size: Vector2i,
    directions: int,
    pitch: float,
    sample_mode: String,
    animations_data: Dictionary  # { "idle": { "frame_count": 8, "loop": true, "fps": 12, "sample_times": [...] } }
) -> Error:
    var data := {
        "generator": "g3to2Renderer AutoSpriteSheet",
        "version": "1.0",
        "character": char_name,
        "frame_size": [frame_size.x, frame_size.y],
        "directions": directions,
        "isometric_pitch": pitch,
        "sample_mode": sample_mode,
        "animations": animations_data,
    }

    var json_str := JSON.stringify(data, "    ")
    var file := FileAccess.open(output_path, FileAccess.WRITE)
    if file == null:
        return FileAccess.get_open_error()
    file.store_string(json_str)
    file.close()
    return OK
```

### 4.6 `extensions/auto_pipeline.gd` — 主管線控制器

```gdscript
## auto_pipeline.gd
## 自動化 3D→2D Sprite Sheet 管線主控制器
## 掛載在 AutoSpriteSheet 場景的根節點
extends Node3D

signal progress_updated(message: String, percent: float)
signal pipeline_complete(output_dir: String)

## ---- 匯出設定 ----
@export_group("Output Settings")
@export var frame_size: Vector2i = Vector2i(128, 128)
@export var directions: int = 8
@export var target_fps: int = 12
@export_enum("Uniform", "Keyframe", "Adaptive") var sample_mode: int = 0
@export var output_base_dir: String = "res://output"

## ---- 攝影機設定 ----
@export_group("Camera Settings")
@export var isometric_pitch: float = 26.565  # 真正 Isometric

## ---- 場景引用 ----
@onready var render_viewport: SubViewport = $RenderViewport/RenderStage
@onready var render_camera: Camera3D = $RenderViewport/RenderStage/OrbitCamera
@onready var model_root: Node3D = $RenderViewport/RenderStage/ModelRoot
@onready var capture_viewport: SubViewport = $CaptureViewport
@onready var capture_camera: Camera3D = $CaptureViewport/CaptureCamera
@onready var capture_model_root: Node3D = $CaptureViewport/CaptureModelRoot

## ---- UI 引用 ----
@onready var model_path_input: LineEdit = %ModelPathInput
@onready var char_name_input: LineEdit = %CharNameInput
@onready var frame_size_spin: SpinBox = %FrameSizeSpin
@onready var directions_spin: SpinBox = %DirectionsSpin
@onready var pitch_spin: SpinBox = %PitchSpin
@onready var fps_spin: SpinBox = %FPSSpin
@onready var sample_mode_option: OptionButton = %SampleModeOption
@onready var generate_btn: Button = %GenerateButton
@onready var progress_bar: ProgressBar = %ProgressBar
@onready var status_label: Label = %StatusLabel
@onready var anim_checklist: ItemList = %AnimChecklist
@onready var preview_3d: TextureRect = %Preview3D

## ---- 子系統 ----
var _orbit: IsometricOrbitCamera
var _sampler: SmartFrameSampler
var _assembler: SheetAssembler
var _sfgen: SpriteFramesGenerator
var _meta: MetadataExporter

## ---- 模型狀態 ----
var _model: Node3D = null
var _anim_player: AnimationPlayer = null
var _skeleton: Skeleton3D = null
var _model_aabb: AABB
var _is_running: bool = false

func _ready() -> void:
    _orbit = IsometricOrbitCamera.new()
    _sampler = SmartFrameSampler.new()
    _assembler = SheetAssembler.new()
    _sfgen = SpriteFramesGenerator.new()
    _meta = MetadataExporter.new()

    _setup_viewport()
    _setup_ui()

func _setup_viewport() -> void:
    # 渲染 Viewport
    render_viewport.transparent_bg = true
    render_viewport.msaa_3d = SubViewport.MSAA_DISABLED
    render_viewport.screen_space_aa = SubViewport.SCREEN_SPACE_AA_DISABLED
    render_viewport.canvas_item_default_texture_filter = \
        SubViewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST

    # 截圖 Viewport
    capture_viewport.transparent_bg = true
    capture_viewport.msaa_3d = SubViewport.MSAA_DISABLED
    capture_viewport.screen_space_aa = SubViewport.SCREEN_SPACE_AA_DISABLED
    capture_viewport.canvas_item_default_texture_filter = \
        SubViewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
    capture_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED

func _setup_ui() -> void:
    generate_btn.pressed.connect(_on_generate_pressed)
    pitch_spin.value = isometric_pitch

    sample_mode_option.add_item("Uniform", 0)
    sample_mode_option.add_item("Keyframe", 1)
    sample_mode_option.add_item("Adaptive", 2)
    sample_mode_option.select(0)

## ============================================================
## 模型載入
## ============================================================
func load_model(path: String) -> Error:
    _clear_model()

    var gltf := GLTFDocument.new()
    var state := GLTFState.new()
    var err := gltf.append_from_file(path, state)
    if err != OK:
        return err

    _model = gltf.generate_scene(state) as Node3D
    if _model == null:
        return ERR_INVALID_DATA

    model_root.add_child(_model)
    _anim_player = _find_typed(_model, "AnimationPlayer") as AnimationPlayer
    _skeleton = _find_typed(_model, "Skeleton3D") as Skeleton3D
    _model_aabb = _compute_aabb(_model)

    # 置中（底部 Y=0）
    _model.position.y = -_model_aabb.position.y

    # 設定攝影機
    _orbit.pitch = isometric_pitch
    _orbit.setup_from_aabb(render_camera, _model_aabb)
    _orbit.apply_angle(render_camera, 0.0)

    # 填充動畫清單
    _populate_anim_checklist()

    # 連接 3D 預覽
    preview_3d.texture = render_viewport.get_texture()
    preview_3d.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

    return OK

func _clear_model() -> void:
    if _model:
        _model.queue_free()
        _model = null
        _anim_player = null
        _skeleton = null

func _populate_anim_checklist() -> void:
    anim_checklist.clear()
    if _anim_player == null:
        return
    for anim_name in _anim_player.get_animation_list():
        if anim_name == "RESET":
            continue
        var idx := anim_checklist.add_item(anim_name)
        anim_checklist.set_item_selectable(idx, true)
        # 預設全選
        anim_checklist.select(idx, false)

## ============================================================
## 批量生成主流程
## ============================================================
func _on_generate_pressed() -> void:
    if _is_running or _anim_player == null:
        return
    _is_running = true
    generate_btn.disabled = true

    # 讀取 UI 設定
    var char_name := char_name_input.text.strip_edges()
    if char_name.is_empty():
        char_name = "character"
    frame_size = Vector2i(int(frame_size_spin.value), int(frame_size_spin.value))
    directions = int(directions_spin.value)
    isometric_pitch = pitch_spin.value
    target_fps = int(fps_spin.value)
    _sampler.target_fps = target_fps
    _sampler.mode = sample_mode_option.selected as SmartFrameSampler.Mode
    _orbit.pitch = isometric_pitch

    # 設定截圖 Viewport
    capture_viewport.size = frame_size

    # 準備輸出目錄
    var char_dir := "%s/%s" % [output_base_dir, char_name]
    DirAccess.make_dir_recursive_absolute(char_dir)

    # 取得要匯出的動畫
    var selected_anims := _get_selected_animations()
    if selected_anims.is_empty():
        _update_status("沒有選取任何動畫", 0.0)
        _is_running = false
        generate_btn.disabled = false
        return

    var angles := _orbit.get_angles(directions)
    var dir_names := _orbit.get_direction_names(directions)
    var total_tasks := selected_anims.size() * directions
    var task_idx := 0
    var animations_meta: Dictionary = {}

    # 將模型也掛到截圖 Viewport（同步 Transform）
    _setup_capture_scene()

    for anim_name in selected_anims:
        var anim := _anim_player.get_animation(anim_name)
        var sample_times := _sampler.get_sample_times(anim, _skeleton, _anim_player)

        animations_meta[anim_name] = {
            "frame_count": sample_times.size(),
            "loop": _is_loop_anim(anim_name),
            "fps": target_fps,
            "sample_times": Array(sample_times),
        }

        for d in range(directions):
            var pct := float(task_idx) / float(total_tasks)
            _update_status("拍攝: %s [%s]" % [anim_name, dir_names[d]], pct)

            # 設定攝影機角度
            _orbit.setup_from_aabb(capture_camera, _model_aabb)
            _orbit.apply_angle(capture_camera, angles[d])

            # 逐幀截圖
            var frames: Array[Image] = []
            for i in range(sample_times.size()):
                _anim_player.play(anim_name)
                _anim_player.seek(sample_times[i], true)

                # 等待兩幀確保渲染完成
                capture_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
                await get_tree().process_frame
                await get_tree().process_frame

                var img := capture_viewport.get_texture().get_image()
                if img:
                    if img.get_format() != Image.FORMAT_RGBA8:
                        img.convert(Image.FORMAT_RGBA8)
                    frames.append(img)

            # 拼接 Sprite Sheet
            if frames.size() > 0:
                var sheet := _assembler.assemble(frames)
                if sheet:
                    var path := "%s/%s_%s.png" % [char_dir, anim_name, dir_names[d]]
                    _assembler.save_sheet(sheet, path)

            task_idx += 1

    # 生成 SpriteFrames .tres
    _update_status("生成 SpriteFrames 資源...", 0.95)
    var sprite_frames := _sfgen.generate(char_dir, frame_size, target_fps)
    ResourceSaver.save(sprite_frames, "%s/%s_frames.tres" % [char_dir, char_name])

    # 生成 JSON 中繼資料
    _update_status("匯出中繼資料...", 0.98)
    _meta.export_json(
        "%s/%s_meta.json" % [char_dir, char_name],
        char_name, frame_size, directions, isometric_pitch,
        ["Uniform", "Keyframe", "Adaptive"][_sampler.mode],
        animations_meta
    )

    _update_status("完成!", 1.0)
    _is_running = false
    generate_btn.disabled = false
    pipeline_complete.emit(char_dir)

func _setup_capture_scene() -> void:
    # 同步環境到截圖 Viewport
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color(0, 0, 0, 0)
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.35, 0.35, 0.4)
    env.ambient_light_energy = 0.8

    var capture_env := $CaptureViewport/CaptureEnv as WorldEnvironment
    capture_env.environment = env

    var capture_light := $CaptureViewport/CaptureKeyLight as DirectionalLight3D
    capture_light.rotation_degrees = Vector3(-45, 30, 0)

## ============================================================
## 輔助函式
## ============================================================
func _get_selected_animations() -> PackedStringArray:
    var selected := PackedStringArray()
    for i in range(anim_checklist.item_count):
        if anim_checklist.is_selected(i):
            selected.append(anim_checklist.get_item_text(i))
    # 如果沒有選取，預設全部
    if selected.is_empty():
        for i in range(anim_checklist.item_count):
            selected.append(anim_checklist.get_item_text(i))
    return selected

func _is_loop_anim(name: String) -> bool:
    var lower := name.to_lower()
    for kw in ["idle", "walk", "run", "jog", "float", "fly", "swim"]:
        if lower.contains(kw):
            return true
    return false

func _update_status(msg: String, pct: float) -> void:
    status_label.text = msg
    progress_bar.value = pct * 100.0
    progress_updated.emit(msg, pct)

func _find_typed(root: Node, type_name: String) -> Node:
    if root.get_class() == type_name:
        return root
    for child in root.get_children():
        var found := _find_typed(child, type_name)
        if found:
            return found
    return null

func _compute_aabb(node: Node3D) -> AABB:
    var combined := AABB()
    var first := true
    if node is MeshInstance3D:
        var m := node.global_transform * (node as MeshInstance3D).get_aabb()
        combined = m
        first = false
    for child in node.get_children():
        if child is Node3D:
            var c := _compute_aabb(child as Node3D)
            if c.size != Vector3.ZERO:
                if first:
                    combined = c
                    first = false
                else:
                    combined = combined.merge(c)
    return combined
```

---

## 5. 完整自動化流程

```
Step 1: 使用者操作
├── 啟動場景 (F5 或按鈕)
├── 載入 GLB/FBX 模型 (拖入或選檔)
├── 自動偵測所有動畫 → 顯示勾選清單
├── 調整參數（或使用預設值）
│   ├── 幀尺寸: 128×128
│   ├── 方向數: 8
│   ├── 俯角: 26.57 度
│   ├── FPS: 12
│   └── 取樣模式: Uniform / Keyframe / Adaptive
└── 按「開始生成」

Step 2: 自動化管線（全程無需手動）
├── 對每個動畫:
│   ├── 計算智慧取樣時間點
│   ├── 對每個方向 (8 方向):
│   │   ├── 旋轉 26度 Isometric 攝影機到該方向
│   │   ├── 逐幀 seek 動畫 → 等待渲染 → 截圖
│   │   └── 收集所有幀 Image
│   └── 拼接為 Sprite Sheet PNG 並儲存
├── 生成 SpriteFrames .tres 資源
└── 匯出 JSON 中繼資料

Step 3: 輸出
├── output/{character}/
│   ├── idle_S.png, idle_SW.png, ... idle_SE.png
│   ├── walk_S.png, walk_SW.png, ... walk_SE.png
│   ├── attack_S.png, ...
│   ├── {character}_frames.tres    ← 直接用於 AnimatedSprite2D
│   └── {character}_meta.json      ← 供外部工具讀取
└── 2D 預覽播放（即時檢視結果）
```

---

## 6. 與 PixelRenderer Shader 的整合

### 6.1 截圖時機（關鍵）

PixelRenderer 使用 SubViewport → ColorRect（PixelArt.gdshader）的架構。截圖必須在 Shader 後處理**之後**進行。

```
3D 場景 → SubViewport 渲染 → PixelArt Shader 降採樣 → 最終像素畫面
                                                         ↑
                                               截圖點在這裡
```

目前 PixelRenderer 的截圖方式（`_capture_control_node()`）是複製 Renderer PanelContainer 到一個臨時 SubViewport。我們的 CaptureViewport 需要同樣包含 PixelArt Shader 後處理步驟。

### 6.2 兩種整合策略

**策略 A：共享 SubViewport（簡單但受限）**
直接使用 PixelRenderer 現有的 SubViewport 和 Shader，只在截圖時切換解析度和攝影機角度。

```gdscript
# 暫存原始設定
var orig_size := render_viewport.size
var orig_cam_pos := render_camera.global_position

# 切換為截圖設定
render_viewport.size = frame_size
_orbit.apply_angle(render_camera, yaw)
render_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
await get_tree().process_frame
await get_tree().process_frame

# 截圖
var img := render_viewport.get_texture().get_image()

# 還原
render_viewport.size = orig_size
render_camera.global_position = orig_cam_pos
```

**策略 B：獨立 CaptureViewport + 複製 Shader（完整控制）**
建立獨立的 CaptureViewport，複製 PixelRenderer 的 Shader 材質。這樣截圖不影響預覽。

→ **建議使用策略 A 開始，策略 B 作為進階優化。**

---

## 7. 26度攝影機的數學驗證

```
真正 Isometric 角度:
  arctan(1/2) = 26.565°

攝影機位置計算（以南方 yaw=0 為例）:
  x = sin(0) × cos(26.565°) × distance = 0
  y = sin(26.565°) × distance = 0.4472 × distance
  z = cos(0) × cos(26.565°) × distance = 0.8944 × distance

驗證 y/z 比:
  0.4472 / 0.8944 = 0.5 = 1/2 ✓

像素比:
  水平移動 1 格 → 螢幕移動 2 px
  垂直移動 1 格 → 螢幕移動 1 px
  → 2:1 像素比 ✓（標準 Isometric Tilemap）
```

---

## 8. UI 控制面板配置

| 控制項 | 類型 | 預設值 | 說明 |
|--------|------|--------|------|
| 模型路徑 | LineEdit + FileDialog | - | 支援 .glb / .gltf / .fbx |
| 角色名稱 | LineEdit | "character" | 輸出資料夾名稱 |
| 幀尺寸 | SpinBox | 128 | 32~512, step 16 |
| 方向數 | SpinBox | 8 | 4 / 8 / 16 |
| 俯角 | SpinBox | 26.57 | 0~90, 26.57 為真 Isometric |
| 目標 FPS | SpinBox | 12 | 1~30 |
| 取樣模式 | OptionButton | Uniform | Uniform / Keyframe / Adaptive |
| 動畫清單 | ItemList (multi-select) | 全選 | 勾選要匯出的動畫 |
| 開始生成 | Button | - | 觸發自動化管線 |
| 進度條 | ProgressBar | 0% | 即時顯示進度 |
| 狀態 | Label | "就緒" | 當前處理步驟 |

---

## 9. 下一步實作順序

1. **建立 `extensions/` 目錄和所有腳本檔案**
2. **建立 `scenes/auto_spritesheet.tscn` 場景**
   - 場景樹結構如 Section 3.1
   - 掛載 `auto_pipeline.gd` 到根節點
3. **先實作策略 A（共享 SubViewport）做 MVP**
4. **測試 26度攝影機角度的輸出**
5. **加入 PixelRenderer Shader 整合**
6. **加入 2D 預覽播放**
7. **進階：策略 B（獨立 CaptureViewport）**

---

## 10. 相關資源

| 資源 | 說明 |
|------|------|
| PixelRenderer 原始碼 | `PixelRenderer/data/scripts/PixelRenderer.gd` — 截圖邏輯 |
| models_spawner.gd | 現有模型載入 + 動畫控制 |
| models_handler.gd | 現有攝影機 + 360度匯出（可參考） |
| PixelArt.gdshader | 像素化核心 Shader |
| Diethering.gdshader | Bayer Dithering Shader |
