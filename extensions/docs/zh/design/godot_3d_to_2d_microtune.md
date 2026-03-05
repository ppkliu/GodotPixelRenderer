# 參考影片微調：Godot 3D to 2D Sprite Sheet 最佳實踐

> **參考影片：** https://www.youtube.com/watch?v=_J5okZLZzFY
> **核心參考專案：** [Godot Pixel Renderer (Pixel Studio)](https://github.com/bukkbeek/GodotPixelRenderer) by BUKKBEEK — MIT 授權，Godot 4.4+
> **補充參考：** Merxon22 的 SubViewport + Toon Shading 方案、Kenney 的 Isometric 渲染教學

---

## 1. 已驗證的成熟方案：Godot Pixel Renderer

搜尋發現，Godot 社群中目前最成熟的 3D→2D 工具是 **Godot Pixel Renderer**（615 星，MIT 授權），它提供了完整的功能鏈：

| 功能 | 說明 |
|------|------|
| 即時像素化 | 8~800 像素，即時預覽 |
| 色彩量化 | 2~32 色，支援 8 色固定色板 |
| Shader 效果 | Sobel 邊緣偵測、Bayer Dithering、銳化、描邊 |
| 後處理 | HSV 調整、對比度、Gamma、亮度 |
| 動畫匯出 | 逐幀 PNG 序列匯出，含進度追蹤 |
| FPS 控制 | 1~120 FPS 可調 |
| 模型支援 | GLB/GLTF，含動畫播放控制與自動重新偵測 |
| 攝影機 | 正交投影、位置/旋轉/燈光控制 |
| 解析度縮放 | 自訂輸出解析度 |

**這代表我們不需要從零開始。** 以下是基於此專案和影片教學的微調方案，專注於補足它缺少的功能。

---

## 2. 需要微調與補足的功能

Godot Pixel Renderer 很強大，但缺少以下我們需要的功能：

| 缺少的功能 | 我們的補足方案 |
|-----------|-------------|
| FBX 支援 | 加入 FBX 載入路徑（Godot 4.x 原生 ufbx） |
| Mixamo 動畫整合 | 加入 Animation Library 自動載入 |
| 多角度 Isometric 環繞拍攝 | 加入自動化攝影機環繞系統 |
| 自動 Sprite Sheet 拼接 | 加入 Sheet 組裝器（目前僅輸出 PNG 序列） |
| 動畫 12 原則智慧取樣 | 加入自適應幀取樣器 |
| SpriteFrames 資源生成 | 加入 .tres 自動生成 |
| 動作自動分類 | 加入關鍵字分類系統 |

---

## 3. 微調架構：在 Pixel Renderer 基礎上擴展

### 3.1 整合方式

不直接修改 Pixel Renderer 的原始碼，而是在其外層包裝一個「管線控制器」：

```
┌──────────────────────────────────────────────┐
│          Pipeline Controller (新增)            │
│    FBX 載入 → Mixamo 動畫 → 動作分類           │
├──────────────────────────────────────────────┤
│          Godot Pixel Renderer (原始)           │
│    SubViewport → 像素化 Shader → 即時預覽       │
│    攝影機控制 → 逐幀截圖 → PNG 序列             │
├──────────────────────────────────────────────┤
│          Sheet Assembler (新增)                │
│    多角度環繞 → Sheet 拼接 → SpriteFrames 生成  │
│    動畫 12 原則取樣 → 2D 預覽播放               │
└──────────────────────────────────────────────┘
```

### 3.2 修改後的檔案結構

```
project/
├── PixelRenderer/          # BUKKBEEK 原始專案（不修改）
│   ├── Shaders/
│   ├── Scripts/
│   └── Scenes/
├── extensions/             # 我們的擴展
│   ├── fbx_loader.gd           # FBX + Mixamo 載入
│   ├── action_classifier.gd    # 動畫分類
│   ├── isometric_orbiter.gd    # 多角度環繞拍攝
│   ├── smart_sampler.gd        # 動畫 12 原則取樣
│   ├── sheet_assembler.gd      # Sprite Sheet 拼接
│   ├── spriteframes_gen.gd     # SpriteFrames 生成
│   └── preview_2d.gd           # 2D 預覽播放器
├── models/                 # FBX / GLB 模型
├── animations/             # Mixamo 動畫
└── output/                 # Sprite Sheet 輸出
```

---

## 4. 關鍵微調一：FBX + Mixamo 動畫載入

### `extensions/fbx_loader.gd`

Godot Pixel Renderer 只支援 GLB/GLTF。我們擴展它以支援 FBX 和自動載入 Mixamo Animation Library。

```gdscript
## fbx_loader.gd
## 擴展 Pixel Renderer 的模型載入，支援 FBX + Mixamo
class_name FBXMixamoLoader
extends RefCounted

signal model_ready(model: Node3D, anim_player: AnimationPlayer)
signal animations_loaded(count: int)

## 載入 FBX 或 GLB 模型
func load_model(path: String, parent: Node3D) -> Dictionary:
    var result := {"model": null, "anim_player": null, "skeleton": null}

    var scene: PackedScene = load(path)
    if scene == null:
        push_error("無法載入: %s" % path)
        return result

    var model := scene.instantiate() as Node3D
    parent.add_child(model)

    result["model"] = model
    result["anim_player"] = _find_type(model, "AnimationPlayer")
    result["skeleton"] = _find_type(model, "Skeleton3D")

    # 置中模型
    _center_model(model)

    model_ready.emit(model, result["anim_player"])
    return result

## 從多個 FBX 檔案載入 Mixamo 動畫
## 方式：每個 FBX 匯入為 Animation Library，合併到主 AnimationPlayer
func load_mixamo_animations(
    anim_player: AnimationPlayer,
    animation_paths: PackedStringArray
) -> int:
    if anim_player == null:
        return 0

    var count := 0
    var main_lib := anim_player.get_animation_library("")
    if main_lib == null:
        main_lib = AnimationLibrary.new()
        anim_player.add_animation_library("", main_lib)

    for path in animation_paths:
        var anim_scene: PackedScene = load(path)
        if anim_scene == null:
            continue

        var instance := anim_scene.instantiate()
        var ext_player := _find_type(instance, "AnimationPlayer") as AnimationPlayer

        if ext_player:
            var ext_lib := ext_player.get_animation_library("")
            if ext_lib:
                for anim_name in ext_lib.get_animation_list():
                    if not main_lib.has_animation(anim_name):
                        var anim := ext_lib.get_animation(anim_name)
                        main_lib.add_animation(anim_name, anim.duplicate())
                        count += 1

        instance.queue_free()

    animations_loaded.emit(count)
    return count

## 從目錄自動掃描所有 FBX/GLB 動畫檔案
func scan_animation_directory(dir_path: String) -> PackedStringArray:
    var paths := PackedStringArray()
    var dir := DirAccess.open(dir_path)
    if dir == null:
        return paths

    dir.list_dir_begin()
    var fname := dir.get_next()
    while fname != "":
        if not dir.current_is_dir():
            var lower := fname.to_lower()
            if lower.ends_with(".fbx") or lower.ends_with(".glb") or lower.ends_with(".gltf"):
                paths.append("%s/%s" % [dir_path, fname])
        fname = dir.get_next()
    dir.list_dir_end()
    return paths

func _find_type(root: Node, type_name: String) -> Node:
    if root.get_class() == type_name:
        return root
    for child in root.get_children():
        var found := _find_type(child, type_name)
        if found:
            return found
    return null

func _center_model(model: Node3D) -> void:
    var aabb := _get_aabb(model)
    model.position.y = -aabb.position.y

func _get_aabb(node: Node3D) -> AABB:
    var combined := AABB()
    var first := true
    if node is MeshInstance3D:
        var m := node.global_transform * (node as MeshInstance3D).get_aabb()
        combined = m; first = false
    for child in node.get_children():
        if child is Node3D:
            var c := _get_aabb(child)
            if c.size != Vector3.ZERO:
                if first: combined = c; first = false
                else: combined = combined.merge(c)
    return combined
```

---

## 5. 關鍵微調二：多角度 Isometric 自動環繞

Pixel Renderer 的攝影機是手動控制的。我們加入自動環繞系統，對每個方向自動定位攝影機並截圖。

### `extensions/isometric_orbiter.gd`

```gdscript
## isometric_orbiter.gd
## 在 Pixel Renderer 的攝影機系統上疊加自動環繞功能
class_name IsometricOrbiter
extends RefCounted

var camera: Camera3D
var target: Vector3 = Vector3.ZERO
var distance: float = 5.0
var pitch: float = 30.0   # Isometric 標準俯角

const DIR_NAMES_8 := ["S", "SW", "W", "NW", "N", "NE", "E", "SE"]

func setup(cam: Camera3D, model_aabb: AABB) -> void:
    camera = cam
    target = model_aabb.get_center()
    target.y = model_aabb.position.y + model_aabb.size.y * 0.45
    var max_dim := maxf(model_aabb.size.x, maxf(model_aabb.size.y, model_aabb.size.z))
    distance = max_dim * 2.5
    camera.size = max_dim * 1.3

func set_direction(yaw_deg: float) -> void:
    var yaw := deg_to_rad(yaw_deg)
    var p := deg_to_rad(pitch)
    camera.global_position = target + Vector3(
        sin(yaw) * cos(p) * distance,
        sin(p) * distance,
        cos(yaw) * cos(p) * distance
    )
    camera.look_at(target, Vector3.UP)

func get_all_angles(direction_count: int = 8) -> Array[float]:
    var angles: Array[float] = []
    var step := 360.0 / float(direction_count)
    for i in range(direction_count):
        angles.append(i * step)
    return angles

func get_direction_names(count: int = 8) -> PackedStringArray:
    if count == 8:
        return PackedStringArray(DIR_NAMES_8)
    elif count == 4:
        return PackedStringArray(["S", "W", "N", "E"])
    else:
        var names: PackedStringArray = []
        for i in range(count):
            names.append("dir%02d" % i)
        return names
```

---

## 6. 關鍵微調三：PNG 序列 → Sprite Sheet 拼接

Pixel Renderer 輸出 PNG 序列（frame_0001.png, frame_0002.png...）。我們需要將這些拼接為 Sprite Sheet。

### `extensions/sheet_assembler.gd`

```gdscript
## sheet_assembler.gd
## 將 Pixel Renderer 輸出的 PNG 序列拼接為 Sprite Sheet
class_name SheetAssembler
extends RefCounted

## 從 PNG 序列資料夾組裝 Sprite Sheet
## frame_dir: 包含 frame_XXXX.png 的目錄
## max_cols: 每行最多幀數
## 回傳: 拼接後的 Image
func assemble_from_directory(
    frame_dir: String,
    max_cols: int = 8
) -> Image:
    # 掃描所有 PNG 幀
    var frame_paths := _scan_frames(frame_dir)
    if frame_paths.is_empty():
        return null

    # 載入所有幀
    var frames: Array[Image] = []
    for path in frame_paths:
        var img := Image.load_from_file(path)
        if img:
            frames.append(img)

    if frames.is_empty():
        return null

    return assemble_from_images(frames, max_cols)

## 從 Image 陣列組裝 Sprite Sheet
func assemble_from_images(
    frames: Array[Image],
    max_cols: int = 8
) -> Image:
    var fw := frames[0].get_width()
    var fh := frames[0].get_height()
    var cols := mini(frames.size(), max_cols)
    var rows := ceili(float(frames.size()) / float(cols))

    var sheet := Image.create(cols * fw, rows * fh, false, Image.FORMAT_RGBA8)
    sheet.fill(Color(0, 0, 0, 0))

    for i in range(frames.size()):
        var x := (i % cols) * fw
        var y := (i / cols) * fh
        sheet.blit_rect(frames[i],
            Rect2i(Vector2i.ZERO, Vector2i(fw, fh)),
            Vector2i(x, y))

    return sheet

## 生成 SpriteFrames 資源
func generate_sprite_frames(
    sheets_dir: String,
    frame_size: Vector2i,
    fps: int = 12,
    direction_names: PackedStringArray = PackedStringArray()
) -> SpriteFrames:
    var sf := SpriteFrames.new()
    if sf.has_animation("default"):
        sf.remove_animation("default")

    var dir := DirAccess.open(sheets_dir)
    if dir == null:
        return sf

    dir.list_dir_begin()
    var fname := dir.get_next()
    while fname != "":
        if fname.ends_with(".png"):
            var base := fname.get_basename()
            sf.add_animation(base)
            sf.set_animation_speed(base, fps)

            # 判斷是否循環（idle, walk, run = 循環）
            var lower := base.to_lower()
            var should_loop := lower.contains("idle") or \
                lower.contains("walk") or lower.contains("run")
            sf.set_animation_loop(base, should_loop)

            # 載入 Sheet 並切幀
            var sheet_path := "%s/%s" % [sheets_dir, fname]
            var img := Image.load_from_file(sheet_path)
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
                    sf.add_frame(base, atlas)

        fname = dir.get_next()
    dir.list_dir_end()

    return sf

## 掃描幀檔案並排序
func _scan_frames(dir_path: String) -> PackedStringArray:
    var paths := PackedStringArray()
    var dir := DirAccess.open(dir_path)
    if dir == null:
        return paths

    var files: Array[String] = []
    dir.list_dir_begin()
    var fname := dir.get_next()
    while fname != "":
        if fname.ends_with(".png") and fname.begins_with("frame"):
            files.append(fname)
        fname = dir.get_next()
    dir.list_dir_end()

    files.sort()
    for f in files:
        paths.append("%s/%s" % [dir_path, f])
    return paths
```

---

## 7. 關鍵微調四：整合批量處理流程

### `extensions/batch_pipeline.gd`

```gdscript
## batch_pipeline.gd
## 整合 Pixel Renderer + 擴展功能的批量處理管線
class_name BatchPipeline
extends Node

signal progress(message: String, percent: float)
signal complete(output_dir: String)

var _loader: FBXMixamoLoader
var _orbiter: IsometricOrbiter
var _assembler: SheetAssembler

## Pixel Renderer 的引用（需要在場景中取得）
var _pixel_viewport: SubViewport   # Pixel Renderer 的渲染 SubViewport
var _anim_player: AnimationPlayer

## 設定
var frame_size: Vector2i = Vector2i(128, 128)
var directions: int = 8
var target_fps: int = 12
var output_base: String = "res://output/sprite_sheets"

func _ready() -> void:
    _loader = FBXMixamoLoader.new()
    _orbiter = IsometricOrbiter.new()
    _assembler = SheetAssembler.new()

## 執行完整批量處理
func run(
    model_path: String,
    anim_dir: String,
    char_name: String,
    pixel_viewport: SubViewport,
    camera: Camera3D
) -> void:
    _pixel_viewport = pixel_viewport

    # Step 1: 載入模型
    progress.emit("載入模型...", 0.05)
    var result := _loader.load_model(model_path, pixel_viewport)
    var model: Node3D = result["model"]
    _anim_player = result["anim_player"] as AnimationPlayer

    if _anim_player == null:
        progress.emit("錯誤: 模型缺少 AnimationPlayer", 0.0)
        return

    # Step 2: 載入 Mixamo 動畫
    progress.emit("載入 Mixamo 動畫...", 0.1)
    var anim_paths := _loader.scan_animation_directory(anim_dir)
    if anim_paths.size() > 0:
        var count := _loader.load_mixamo_animations(_anim_player, anim_paths)
        progress.emit("已載入 %d 個動畫" % count, 0.15)

    # Step 3: 設定環繞攝影機
    progress.emit("設定攝影機...", 0.2)
    var aabb := _loader._get_aabb(model)
    _orbiter.setup(camera, aabb)

    # Step 4: 對每個動畫 × 每個方向進行截圖
    var char_dir := "%s/%s" % [output_base, char_name]
    DirAccess.make_dir_recursive_absolute(char_dir)

    var anims := _anim_player.get_animation_list()
    var total_tasks := anims.size() * directions
    var task_idx := 0

    var angles := _orbiter.get_all_angles(directions)
    var dir_names := _orbiter.get_direction_names(directions)

    for anim_name in anims:
        if anim_name == "RESET":
            task_idx += directions
            continue

        var anim := _anim_player.get_animation(anim_name)
        var anim_length := anim.length
        var frame_count := maxi(1, int(anim_length * target_fps))
        var time_step := anim_length / float(frame_count)

        for d in range(directions):
            var pct := 0.2 + 0.75 * (float(task_idx) / float(total_tasks))
            progress.emit(
                "拍攝: %s [%s]" % [anim_name, dir_names[d]], pct
            )

            _orbiter.set_direction(angles[d])

            # 逐幀截圖
            var frames: Array[Image] = []
            for f in range(frame_count):
                _anim_player.play(anim_name)
                _anim_player.seek(f * time_step, true)
                await get_tree().process_frame
                await get_tree().process_frame

                var img := _pixel_viewport.get_texture().get_image()
                if img:
                    if Vector2i(img.get_width(), img.get_height()) != frame_size:
                        img.resize(frame_size.x, frame_size.y,
                            Image.INTERPOLATE_NEAREST)  # Nearest = 保持像素銳利
                    frames.append(img)

            # 組裝 Sprite Sheet
            if frames.size() > 0:
                var sheet := _assembler.assemble_from_images(frames)
                if sheet:
                    var path := "%s/%s_%s.png" % [char_dir, anim_name, dir_names[d]]
                    sheet.save_png(path)

            task_idx += 1

    # Step 5: 生成 SpriteFrames 資源
    progress.emit("生成 SpriteFrames 資源...", 0.97)
    var sprite_frames := _assembler.generate_sprite_frames(
        char_dir, frame_size, target_fps, dir_names
    )
    ResourceSaver.save(sprite_frames,
        "%s/%s_frames.tres" % [char_dir, char_name])

    progress.emit("完成！", 1.0)
    complete.emit(char_dir)
```

---

## 8. 與 Pixel Renderer 的 Shader 對接

Pixel Renderer 的核心是一組 Canvas Item Shader（像素化、色彩量化、Dithering 等）。它們透過 SubViewport 上的 ColorRect 後處理生效。

**我們的截圖系統需要在這些 Shader 生效之後截圖**，確保輸出的 PNG 已經是像素風格的。

關鍵是截圖時機：

```gdscript
# 錯誤：直接從 SubViewport 截圖（未經後處理）
var img = sub_viewport.get_texture().get_image()  # ❌ 可能是原始 3D 畫面

# 正確：從 Pixel Renderer 的最終輸出 Viewport 截圖
# Pixel Renderer 的架構是：
#   SubViewport (3D 場景) → ColorRect (後處理 Shader) → 最終 Viewport
# 所以要從最外層的 Viewport 截取
var img = final_viewport.get_texture().get_image()  # ✅ 已像素化的畫面
```

如果 Pixel Renderer 使用嵌套 SubViewport 架構（常見做法），截圖點應該在 **最外層的 SubViewport**。具體作法是檢查 Pixel Renderer 的場景樹，找到輸出 Shader 效果的最終節點。

---

## 9. 影片中的關鍵技巧整合

根據搜尋到的相關教學（Merxon22 Medium 文章、Kenney 教學），以下是影片中可能展示的關鍵技巧及對應微調：

### 9.1 SubViewport 的 Update Once 模式

```gdscript
## 限制渲染幀率，模擬手繪動畫的低幀率感
## 來自 Merxon22 的教學
var frame_timer: float = 0.0
var target_frame_interval: float = 1.0 / 12.0  # 12 FPS

func _process(delta: float) -> void:
    frame_timer += delta
    if frame_timer >= target_frame_interval:
        frame_timer -= target_frame_interval
        render_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
```

這讓 3D 模型以 60fps 動畫運行，但 SubViewport 只在 12fps 時截取一幀，產生手繪動畫的「跳幀」效果。

### 9.2 Nearest Neighbor 縮放（像素銳利）

```gdscript
## 所有紋理過濾必須設為 Nearest
## 避免像素邊緣模糊
render_viewport.canvas_item_default_texture_filter = \
    SubViewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST

## TextureRect 顯示時也要 Nearest
preview_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
```

### 9.3 關閉抗鋸齒

```gdscript
## 像素畫禁止抗鋸齒
render_viewport.msaa_3d = SubViewport.MSAA_DISABLED
render_viewport.screen_space_aa = SubViewport.SCREEN_SPACE_AA_DISABLED
## 在 Project Settings 中也要關閉
# rendering/anti_aliasing/quality/msaa_3d = 0
# rendering/anti_aliasing/quality/screen_space_aa = 0
```

### 9.4 Toon Shading + 像素化的組合

Godot 內建 Toon Shading（`StandardMaterial3D` 中的 `diffuse_mode = DIFFUSE_TOON`），在像素化之前先做 Toon Shading 可以讓色階更分明：

```gdscript
## 在像素化之前設定 Toon Shading
func apply_toon_material(mesh: MeshInstance3D) -> void:
    var mat := StandardMaterial3D.new()
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
    mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON  # Toon 漫射
    mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED  # 關閉高光
    mat.roughness = 1.0
    mat.metallic = 0.0
    # 保留原始 Albedo 顏色
    var orig := mesh.get_active_material(0)
    if orig is StandardMaterial3D:
        mat.albedo_color = orig.albedo_color
        mat.albedo_texture = orig.albedo_texture
    mesh.material_override = mat
```

### 9.5 透明背景截圖

```gdscript
## 確保輸出 PNG 有透明背景
render_viewport.transparent_bg = true

## Environment 也要透明
var env := Environment.new()
env.background_mode = Environment.BG_COLOR
env.background_color = Color(0, 0, 0, 0)
```

---

## 10. 完整微調流程總結

```
Step 1: 準備模型
├── 從 Mixamo 下載角色 FBX (With Skin)
├── 從 Mixamo 下載動畫 FBX (Without Skin, In Place)
└── 放入 models/ 和 animations/ 資料夾

Step 2: 載入與設定（FBXMixamoLoader）
├── 載入角色 FBX → 自動找到 AnimationPlayer, Skeleton3D
├── 掃描 animations/ 目錄 → 自動載入所有 Mixamo 動畫
└── 自動置中模型

Step 3: 像素化渲染（Pixel Renderer 原始功能）
├── SubViewport 渲染 3D 場景
├── 像素化 Shader 降採樣
├── 色彩量化（可選色板）
├── Bayer Dithering
├── 邊緣偵測 + 描邊
└── 即時預覽調參

Step 4: 多角度截圖（IsometricOrbiter + BatchPipeline）
├── 對每個動畫：
│   ├── 對每個方向（8 方向 Isometric）：
│   │   ├── 設定攝影機角度
│   │   ├── 逐幀 seek 動畫
│   │   ├── 等待 Pixel Renderer Shader 生效
│   │   └── 截取已像素化的畫面
│   │
│   └── 組裝為 Sprite Sheet PNG
│
└── 生成 SpriteFrames .tres 資源

Step 5: 預覽與使用
├── 內建 2D 預覽播放器
├── 可選動作 + 方向即時播放
└── 輸出的 .tres 可直接用於遊戲中的 AnimatedSprite2D
```

---

## 11. 相關資源連結

| 資源 | 連結 | 說明 |
|------|------|------|
| Godot Pixel Renderer | github.com/bukkbeek/GodotPixelRenderer | MIT 授權，完整 3D→像素畫工具 |
| Pixel Renderer (itch.io) | bukkbeek.itch.io/pixel-renderer | 預編譯版本下載 |
| Merxon22 教學 | medium.com/@merxon22/godot-shader-render-3d-models-as-pixel-art | SubViewport + Toon Shading 詳解 |
| Kenney Isometric 教學 | kenney.nl/knowledge-base/learning/rendering-isometric-sprites-using-godot | 基礎多角度截圖 |
| Mixamo Retargeter Plugin | github.com/RaidTheory/Godot-Mixamo-Animation-Retargeter | FBX 動畫自動重定向 |
| Animation Combiner | nilooy.github.io/character-animation-combiner | 線上合併 Mixamo 動畫 |
| Godot Color Dither | github.com/Donitzo/godot-color-dither | 多色抖動 Shader 套件 |
| godotshaders.com 色彩量化 | godotshaders.com/shader/arbitrary-color-reduction-ordered-dithering | 任意色板量化+抖動 |

---

> **核心建議：** 不要從零開始。以 Godot Pixel Renderer 為基底，加入 FBX/Mixamo 載入、多角度環繞、Sprite Sheet 拼接三個擴展模組即可。Pixel Renderer 的 Shader 品質已經過社群驗證（615+ 星），直接復用比自寫更可靠。
