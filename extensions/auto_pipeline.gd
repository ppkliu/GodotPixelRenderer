## auto_pipeline.gd
## Automated 3D-to-2D Sprite Sheet pipeline main controller
## Attached to the root node of the AutoSpriteSheet scene
##
## Output structure:
##   output/{char_name}/
##   ├── sheets/{char}_{anim}_{dir}.png
##   ├── {char}_frames.tres
##   └── {char}_meta.json
extends Node3D

signal progress_updated(message: String, percent: float)
signal pipeline_complete(output_dir: String)

## ---- Export settings ----
@export_group("Output Settings")
@export var frame_size: Vector2i = Vector2i(128, 128)
@export var directions: int = 8
@export var target_fps: int = 12
@export var default_output_dir: String = "res://output"

## ---- Camera settings ----
@export_group("Camera Settings")
@export var isometric_pitch: float = 26.565

## ---- Scene references ----
var render_viewport: SubViewport
var render_camera: Camera3D
var model_root: Node3D

## ---- UI references ----
var model_path_input: LineEdit
var load_model_btn: Button
var model_file_dialog: FileDialog
var anim_dir_input: LineEdit
var browse_anim_dir_btn: Button
var anim_dir_dialog: FileDialog
var output_dir_input: LineEdit
var browse_output_dir_btn: Button
var output_dir_dialog: FileDialog
var char_name_input: LineEdit
var frame_size_spin: SpinBox
var directions_spin: SpinBox
var pitch_spin: SpinBox
var fps_spin: SpinBox
var sample_mode_option: OptionButton
var generate_btn: Button
var progress_bar: ProgressBar
var status_label: Label
var anim_checklist: ItemList
var preview_3d: TextureRect
var path_summary_label: Label
var select_all_btn: Button
var deselect_all_btn: Button
var log_text: RichTextLabel

## ---- Subsystems ----
var _orbit: IsometricOrbitCamera
var _sampler: SmartFrameSampler
var _assembler: SheetAssembler
var _sfgen: SpriteFramesGenerator
var _meta: MetadataExporter
var _paths: PathManager

## ---- Model state ----
var _model: Node3D = null
var _anim_player: AnimationPlayer = null
var _skeleton: Skeleton3D = null
var _model_aabb: AABB
var _is_running: bool = false
var _current_model_path: String = ""


func _ready() -> void:
	_orbit = IsometricOrbitCamera.new()
	_sampler = SmartFrameSampler.new()
	_assembler = SheetAssembler.new()
	_sfgen = SpriteFramesGenerator.new()
	_meta = MetadataExporter.new()
	_paths = PathManager.new()

	_build_scene()
	_build_ui()
	_setup_viewport()


## ============================================================
## Scene construction
## ============================================================
func _build_scene() -> void:
	var vp_container := SubViewportContainer.new()
	vp_container.name = "RenderViewportContainer"
	vp_container.visible = false
	add_child(vp_container)

	render_viewport = SubViewport.new()
	render_viewport.name = "RenderStage"
	render_viewport.size = Vector2i(512, 512)
	vp_container.add_child(render_viewport)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.35, 0.4)
	env.ambient_light_energy = 0.8

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnv"
	world_env.environment = env
	render_viewport.add_child(world_env)

	var key_light := DirectionalLight3D.new()
	key_light.name = "KeyLight"
	key_light.rotation_degrees = Vector3(-45, 30, 0)
	key_light.light_energy = 1.0
	render_viewport.add_child(key_light)

	var fill_light := DirectionalLight3D.new()
	fill_light.name = "FillLight"
	fill_light.rotation_degrees = Vector3(-30, -60, 0)
	fill_light.light_energy = 0.4
	render_viewport.add_child(fill_light)

	render_camera = Camera3D.new()
	render_camera.name = "OrbitCamera"
	render_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	render_camera.size = 4.0
	render_camera.near = 0.01
	render_camera.far = 100.0
	render_viewport.add_child(render_camera)

	model_root = Node3D.new()
	model_root.name = "ModelRoot"
	render_viewport.add_child(model_root)


## ============================================================
## UI construction
## ============================================================
func _build_ui() -> void:
	var canvas := CanvasLayer.new()
	canvas.name = "UI"
	add_child(canvas)

	var main_panel := Control.new()
	main_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(main_panel)

	var hsplit := HSplitContainer.new()
	hsplit.set_anchors_preset(Control.PRESET_FULL_RECT)
	hsplit.split_offset = 420
	main_panel.add_child(hsplit)

	# ======== Left panel: Controls ========
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 420
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	hsplit.add_child(scroll)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(left)

	_add_label(left, "=== Auto 3D to 2D Sprite Sheet ===")
	_add_label(left, "Camera: 26.57 deg Isometric")
	left.add_child(HSeparator.new())

	# ---- Input: Model ----
	_add_section_label(left, "INPUT - Model")
	_add_label(left, "Model File (.glb / .gltf / .fbx):")
	var model_row := HBoxContainer.new()
	left.add_child(model_row)
	model_path_input = LineEdit.new()
	model_path_input.placeholder_text = "Click 'Browse' or type path..."
	model_path_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	model_row.add_child(model_path_input)
	load_model_btn = Button.new()
	load_model_btn.text = "Browse..."
	load_model_btn.pressed.connect(_on_browse_model_pressed)
	model_row.add_child(load_model_btn)

	var load_btn := Button.new()
	load_btn.text = "Load Model"
	load_btn.pressed.connect(_on_load_model_pressed)
	left.add_child(load_btn)

	# Model file dialog
	model_file_dialog = FileDialog.new()
	model_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	model_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	model_file_dialog.add_filter("*.glb", "GLB Files")
	model_file_dialog.add_filter("*.gltf", "GLTF Files")
	model_file_dialog.add_filter("*.fbx", "FBX Files")
	model_file_dialog.file_selected.connect(_on_model_file_selected)
	add_child(model_file_dialog)

	left.add_child(HSeparator.new())

	# ---- Input: Animations directory ----
	_add_section_label(left, "INPUT - Animations (optional)")
	_add_label(left, "Animation Directory:")
	var anim_row := HBoxContainer.new()
	left.add_child(anim_row)
	anim_dir_input = LineEdit.new()
	anim_dir_input.placeholder_text = "Auto-detected from model path"
	anim_dir_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	anim_row.add_child(anim_dir_input)
	browse_anim_dir_btn = Button.new()
	browse_anim_dir_btn.text = "Browse..."
	browse_anim_dir_btn.pressed.connect(_on_browse_anim_dir_pressed)
	anim_row.add_child(browse_anim_dir_btn)

	anim_dir_dialog = FileDialog.new()
	anim_dir_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	anim_dir_dialog.access = FileDialog.ACCESS_FILESYSTEM
	anim_dir_dialog.dir_selected.connect(_on_anim_dir_selected)
	add_child(anim_dir_dialog)

	left.add_child(HSeparator.new())

	# ---- Output settings ----
	_add_section_label(left, "OUTPUT")
	_add_label(left, "Output Directory:")
	var out_row := HBoxContainer.new()
	left.add_child(out_row)
	output_dir_input = LineEdit.new()
	output_dir_input.text = default_output_dir
	output_dir_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out_row.add_child(output_dir_input)
	browse_output_dir_btn = Button.new()
	browse_output_dir_btn.text = "Browse..."
	browse_output_dir_btn.pressed.connect(_on_browse_output_dir_pressed)
	out_row.add_child(browse_output_dir_btn)

	output_dir_dialog = FileDialog.new()
	output_dir_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	output_dir_dialog.access = FileDialog.ACCESS_FILESYSTEM
	output_dir_dialog.dir_selected.connect(_on_output_dir_selected)
	add_child(output_dir_dialog)

	_add_label(left, "Character Name (output subfolder):")
	char_name_input = LineEdit.new()
	char_name_input.text = "character"
	char_name_input.placeholder_text = "Auto-filled from model filename"
	char_name_input.text_changed.connect(_on_char_name_changed)
	left.add_child(char_name_input)

	# Path summary
	path_summary_label = Label.new()
	path_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	path_summary_label.add_theme_font_size_override("font_size", 11)
	path_summary_label.modulate = Color(0.7, 0.8, 1.0)
	path_summary_label.text = "Output: (load a model first)"
	left.add_child(path_summary_label)

	left.add_child(HSeparator.new())

	# ---- Render settings ----
	_add_section_label(left, "RENDER SETTINGS")

	var settings_grid := GridContainer.new()
	settings_grid.columns = 2
	left.add_child(settings_grid)

	_add_label(settings_grid, "Frame Size (px):")
	frame_size_spin = SpinBox.new()
	frame_size_spin.min_value = 32
	frame_size_spin.max_value = 512
	frame_size_spin.value = 128
	frame_size_spin.step = 16
	settings_grid.add_child(frame_size_spin)

	_add_label(settings_grid, "Directions:")
	directions_spin = SpinBox.new()
	directions_spin.min_value = 4
	directions_spin.max_value = 16
	directions_spin.value = 8
	directions_spin.step = 4
	settings_grid.add_child(directions_spin)

	_add_label(settings_grid, "Pitch (deg):")
	pitch_spin = SpinBox.new()
	pitch_spin.min_value = 0
	pitch_spin.max_value = 90
	pitch_spin.value = 26.57
	pitch_spin.step = 0.5
	settings_grid.add_child(pitch_spin)

	_add_label(settings_grid, "Target FPS:")
	fps_spin = SpinBox.new()
	fps_spin.min_value = 1
	fps_spin.max_value = 30
	fps_spin.value = 12
	fps_spin.step = 1
	settings_grid.add_child(fps_spin)

	_add_label(settings_grid, "Sample Mode:")
	sample_mode_option = OptionButton.new()
	sample_mode_option.add_item("Uniform", 0)
	sample_mode_option.add_item("Keyframe", 1)
	sample_mode_option.add_item("Adaptive", 2)
	sample_mode_option.select(0)
	settings_grid.add_child(sample_mode_option)

	left.add_child(HSeparator.new())

	# ---- Animation checklist ----
	_add_section_label(left, "ANIMATIONS")
	var anim_btn_row := HBoxContainer.new()
	left.add_child(anim_btn_row)
	select_all_btn = Button.new()
	select_all_btn.text = "Select All"
	select_all_btn.pressed.connect(_on_select_all_pressed)
	anim_btn_row.add_child(select_all_btn)
	deselect_all_btn = Button.new()
	deselect_all_btn.text = "Deselect All"
	deselect_all_btn.pressed.connect(_on_deselect_all_pressed)
	anim_btn_row.add_child(deselect_all_btn)

	anim_checklist = ItemList.new()
	anim_checklist.custom_minimum_size.y = 160
	anim_checklist.select_mode = ItemList.SELECT_MULTI
	left.add_child(anim_checklist)

	left.add_child(HSeparator.new())

	# ---- Generate ----
	generate_btn = Button.new()
	generate_btn.text = "Generate Sprite Sheets"
	generate_btn.custom_minimum_size.y = 40
	generate_btn.pressed.connect(_on_generate_pressed)
	left.add_child(generate_btn)

	progress_bar = ProgressBar.new()
	progress_bar.min_value = 0
	progress_bar.max_value = 100
	left.add_child(progress_bar)

	status_label = Label.new()
	status_label.text = "Ready"
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	left.add_child(status_label)

	# ======== Right panel: Preview + Log ========
	var right := VSplitContainer.new()
	hsplit.add_child(right)

	# 3D Preview
	var preview_section := VBoxContainer.new()
	right.add_child(preview_section)
	_add_label(preview_section, "3D Preview:")
	preview_3d = TextureRect.new()
	preview_3d.custom_minimum_size = Vector2(400, 400)
	preview_3d.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview_3d.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	preview_3d.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_section.add_child(preview_3d)

	# Log panel
	var log_section := VBoxContainer.new()
	log_section.custom_minimum_size.y = 150
	right.add_child(log_section)
	_add_label(log_section, "Log:")
	log_text = RichTextLabel.new()
	log_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_text.scroll_following = true
	log_text.bbcode_enabled = false
	log_section.add_child(log_text)


func _setup_viewport() -> void:
	render_viewport.transparent_bg = true
	render_viewport.msaa_3d = SubViewport.MSAA_DISABLED
	render_viewport.screen_space_aa = SubViewport.SCREEN_SPACE_AA_DISABLED
	render_viewport.canvas_item_default_texture_filter = \
		SubViewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST

	var timer := Timer.new()
	timer.wait_time = 1.0 / 12.0
	timer.timeout.connect(_on_preview_timer)
	add_child(timer)
	timer.start()


func _on_preview_timer() -> void:
	render_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


## ============================================================
## Input: Browse buttons
## ============================================================
func _on_browse_model_pressed() -> void:
	model_file_dialog.popup_centered(Vector2i(900, 600))


func _on_browse_anim_dir_pressed() -> void:
	anim_dir_dialog.popup_centered(Vector2i(900, 600))


func _on_browse_output_dir_pressed() -> void:
	output_dir_dialog.popup_centered(Vector2i(900, 600))


func _on_model_file_selected(path: String) -> void:
	model_path_input.text = path
	_load_model(path)


func _on_anim_dir_selected(dir: String) -> void:
	anim_dir_input.text = dir
	_paths.animation_dir = dir
	_paths.apply()
	_refresh_path_summary()
	_log("Animation dir set: %s" % dir)
	# TODO: scan and load extra animations from this dir


func _on_output_dir_selected(dir: String) -> void:
	output_dir_input.text = dir
	_paths.output_root = dir
	_paths.apply()
	_refresh_path_summary()
	_log("Output dir set: %s" % dir)


func _on_char_name_changed(new_name: String) -> void:
	_paths.char_name = _paths._sanitize_name(new_name)
	_paths.apply()
	_refresh_path_summary()


func _on_load_model_pressed() -> void:
	var path := model_path_input.text.strip_edges()
	if path.is_empty():
		_on_browse_model_pressed()
	else:
		_load_model(path)


func _on_select_all_pressed() -> void:
	for i in range(anim_checklist.item_count):
		anim_checklist.select(i, false)


func _on_deselect_all_pressed() -> void:
	anim_checklist.deselect_all()


## ============================================================
## Model loading
## ============================================================
func _load_model(path: String) -> void:
	_clear_model()

	_log("Loading model: %s" % path)

	var gltf := GLTFDocument.new()
	var state := GLTFState.new()
	var err := gltf.append_from_file(path, state)
	if err != OK:
		_update_status("Failed to load: %s" % path, 0.0)
		_log("[ERROR] GLTFDocument.append_from_file failed: %d" % err)
		return

	_model = gltf.generate_scene(state) as Node3D
	if _model == null:
		_update_status("Failed to generate scene", 0.0)
		_log("[ERROR] generate_scene returned null")
		return

	_current_model_path = path
	model_root.add_child(_model)
	_anim_player = _find_typed(_model, "AnimationPlayer") as AnimationPlayer
	_skeleton = _find_typed(_model, "Skeleton3D") as Skeleton3D
	_model_aabb = _compute_aabb(_model)

	# Center model (feet at Y=0)
	_model.position.y = -_model_aabb.position.y

	# Setup camera
	_orbit.pitch = isometric_pitch
	_orbit.setup_from_aabb(render_camera, _model_aabb)
	_orbit.apply_angle(render_camera, 0.0)

	# Connect preview
	preview_3d.texture = render_viewport.get_texture()

	# Initialize paths from model
	var out_root := output_dir_input.text.strip_edges()
	if out_root.is_empty():
		out_root = default_output_dir
	_paths.init_from_model_path(path, out_root)

	# Override char name if user already typed one
	var user_name := char_name_input.text.strip_edges()
	if not user_name.is_empty() and user_name != "character":
		_paths.char_name = _paths._sanitize_name(user_name)
		_paths.apply()
	else:
		char_name_input.text = _paths.char_name

	# Update anim dir UI if auto-detected
	if anim_dir_input.text.strip_edges().is_empty():
		anim_dir_input.text = _paths.animation_dir

	_refresh_path_summary()
	_populate_anim_checklist()

	var anim_count := 0
	if _anim_player:
		anim_count = _anim_player.get_animation_list().size()
	_log("Model loaded: %s | Animations: %d | Skeleton: %s" % [
		path.get_file(), anim_count, "Yes" if _skeleton else "No"
	])
	_update_status("Model loaded: %s (%d anims)" % [path.get_file(), anim_count], 0.0)


func _clear_model() -> void:
	if _model:
		_model.queue_free()
		_model = null
		_anim_player = null
		_skeleton = null
		_current_model_path = ""


func _populate_anim_checklist() -> void:
	anim_checklist.clear()
	if _anim_player == null:
		return
	for anim_name in _anim_player.get_animation_list():
		if anim_name == "RESET":
			continue
		anim_checklist.add_item(anim_name)
	# Select all by default
	for i in range(anim_checklist.item_count):
		anim_checklist.select(i, false)


## ============================================================
## Path summary UI
## ============================================================
func _refresh_path_summary() -> void:
	if _paths.char_output_dir.is_empty():
		path_summary_label.text = "Output: (load a model first)"
		return
	path_summary_label.text = """Output folder: %s
  Sheets:  .../sheets/{char}_{anim}_{dir}.png
  Resource: %s
  Metadata: %s""" % [
		_paths.char_output_dir,
		_paths.tres_path.get_file(),
		_paths.meta_json_path.get_file(),
	]


## ============================================================
## Batch generation pipeline
## ============================================================
func _on_generate_pressed() -> void:
	if _is_running:
		_log("[WARN] Pipeline already running")
		return
	if _anim_player == null:
		_update_status("No model/animations loaded", 0.0)
		_log("[ERROR] Cannot generate: no model loaded")
		return

	_is_running = true
	generate_btn.disabled = true

	# ---- Sync UI → settings ----
	var fs := int(frame_size_spin.value)
	frame_size = Vector2i(fs, fs)
	directions = int(directions_spin.value)
	isometric_pitch = pitch_spin.value
	target_fps = int(fps_spin.value)
	_sampler.target_fps = target_fps
	_sampler.mode = sample_mode_option.selected as SmartFrameSampler.Mode
	_orbit.pitch = isometric_pitch

	# ---- Sync paths ----
	var user_name := char_name_input.text.strip_edges()
	if not user_name.is_empty():
		_paths.char_name = _paths._sanitize_name(user_name)
	var out_root := output_dir_input.text.strip_edges()
	if not out_root.is_empty():
		_paths.output_root = out_root
	_paths.apply()

	_log("=== Starting Sprite Sheet Generation ===")
	_log(_paths.get_summary())

	# ---- Create output directories ----
	var dir_err := _paths.ensure_output_dirs()
	if dir_err != OK:
		_update_status("Failed to create output dirs", 0.0)
		_log("[ERROR] Cannot create output dirs: %d" % dir_err)
		_is_running = false
		generate_btn.disabled = false
		return

	# ---- Set viewport to exact frame size ----
	var orig_vp_size := render_viewport.size
	render_viewport.size = frame_size

	# ---- Get selected animations ----
	var selected_anims := _get_selected_animations()
	if selected_anims.is_empty():
		_update_status("No animations selected", 0.0)
		_log("[WARN] No animations selected, aborting")
		render_viewport.size = orig_vp_size
		_is_running = false
		generate_btn.disabled = false
		return

	var angles := _orbit.get_angles(directions)
	var dir_names := _orbit.get_direction_names(directions)
	var total_tasks := selected_anims.size() * directions
	var task_idx := 0
	var animations_meta: Dictionary = {}
	var total_sheets := 0

	_log("Animations: %s" % str(Array(selected_anims)))
	_log("Directions: %d | Frame: %dx%d | FPS: %d" % [
		directions, frame_size.x, frame_size.y, target_fps
	])

	for anim_name in selected_anims:
		var anim := _anim_player.get_animation(anim_name)
		var sample_times := _sampler.get_sample_times(anim, _skeleton, _anim_player)

		animations_meta[anim_name] = {
			"frame_count": sample_times.size(),
			"loop": _is_loop_anim(anim_name),
			"fps": target_fps,
			"length": anim.length,
			"sample_times": Array(sample_times),
		}

		_log("  [%s] %d frames (%.2fs)" % [anim_name, sample_times.size(), anim.length])

		for d in range(directions):
			var pct := float(task_idx) / float(total_tasks)
			_update_status("Capturing: %s [%s] (%d/%d)" % [
				anim_name, dir_names[d], task_idx + 1, total_tasks
			], pct)

			# Set camera angle
			_orbit.setup_from_aabb(render_camera, _model_aabb)
			_orbit.apply_angle(render_camera, angles[d])

			# Capture each frame
			var frames: Array[Image] = []
			for i in range(sample_times.size()):
				_anim_player.play(anim_name)
				_anim_player.seek(sample_times[i], true)

				render_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
				await get_tree().process_frame
				await get_tree().process_frame

				var img := render_viewport.get_texture().get_image()
				if img:
					if img.get_format() != Image.FORMAT_RGBA8:
						img.convert(Image.FORMAT_RGBA8)
					if Vector2i(img.get_width(), img.get_height()) != frame_size:
						img.resize(frame_size.x, frame_size.y, Image.INTERPOLATE_NEAREST)
					frames.append(img)

			# Assemble and save sprite sheet
			if frames.size() > 0:
				var sheet := _assembler.assemble(frames)
				if sheet:
					var sheet_path := _paths.sheet_png_path(anim_name, dir_names[d])
					var abs_sheet := _paths._to_abs(sheet_path)
					# Ensure parent dir exists
					DirAccess.make_dir_recursive_absolute(abs_sheet.get_base_dir())
					var save_err := _assembler.save_sheet(sheet, abs_sheet)
					if save_err == OK:
						total_sheets += 1
					else:
						_log("[ERROR] Failed to save: %s (err %d)" % [
							abs_sheet.get_file(), save_err
						])

			task_idx += 1

	# ---- Restore viewport size ----
	render_viewport.size = orig_vp_size

	# ---- Generate SpriteFrames .tres ----
	_update_status("Generating SpriteFrames resource...", 0.95)
	var abs_sheets := _paths._to_abs(_paths.sheets_dir)
	var sprite_frames := _sfgen.generate(abs_sheets, frame_size, target_fps)
	var tres_save_err := ResourceSaver.save(sprite_frames, _paths.get_tres_res_path())
	if tres_save_err == OK:
		_log("SpriteFrames saved: %s" % _paths.tres_path)
	else:
		_log("[ERROR] Failed to save .tres: %d" % tres_save_err)

	# ---- Export JSON metadata ----
	_update_status("Exporting metadata...", 0.98)
	var meta_err := _meta.export_json(
		_paths.get_meta_abs_path(),
		_paths.char_name, frame_size, directions, isometric_pitch,
		["Uniform", "Keyframe", "Adaptive"][_sampler.mode],
		animations_meta
	)
	if meta_err == OK:
		_log("Metadata saved: %s" % _paths.meta_json_path)
	else:
		_log("[ERROR] Failed to save metadata: %d" % meta_err)

	# ---- Done ----
	_log("=== Generation Complete ===")
	_log("  Total sheets: %d" % total_sheets)
	_log("  Output: %s" % _paths.char_output_dir)
	_update_status("Complete! %d sheets → %s" % [total_sheets, _paths.char_output_dir], 1.0)
	_is_running = false
	generate_btn.disabled = false
	pipeline_complete.emit(_paths.char_output_dir)


## ============================================================
## Helpers
## ============================================================
func _get_selected_animations() -> PackedStringArray:
	var selected := PackedStringArray()
	for i in range(anim_checklist.item_count):
		if anim_checklist.is_selected(i):
			selected.append(anim_checklist.get_item_text(i))
	# If none selected, export all
	if selected.is_empty():
		for i in range(anim_checklist.item_count):
			selected.append(anim_checklist.get_item_text(i))
	return selected


func _is_loop_anim(anim_name: String) -> bool:
	var lower := anim_name.to_lower()
	for kw in ["idle", "walk", "run", "jog", "float", "fly", "swim"]:
		if lower.contains(kw):
			return true
	return false


func _update_status(msg: String, pct: float) -> void:
	status_label.text = msg
	progress_bar.value = pct * 100.0
	progress_updated.emit(msg, pct)


func _log(msg: String) -> void:
	if log_text:
		log_text.append_text(msg + "\n")
	print("[AutoPipeline] %s" % msg)


func _add_label(parent: Control, text: String) -> Label:
	var label := Label.new()
	label.text = text
	parent.add_child(label)
	return label


func _add_section_label(parent: Control, text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 14)
	label.modulate = Color(1.0, 0.9, 0.6)
	parent.add_child(label)
	return label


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
