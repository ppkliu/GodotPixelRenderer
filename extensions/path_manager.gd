## path_manager.gd
## Centralized input/output path management with consistent naming and safety
##
## Output directory structure:
##   {output_root}/
##   └── {char_name}/
##       ├── sheets/                     <- Sprite Sheet PNGs
##       │   ├── {char}_{anim}_{dir}.png
##       │   └── ...
##       ├── frames/                     <- Per-frame PNGs (optional)
##       │   └── {char}_{anim}_{dir}_{0001}.png
##       ├── {char}_frames.tres          <- SpriteFrames resource
##       └── {char}_meta.json            <- Metadata JSON
##
## Input directory structure:
##   {model_dir}/
##   ├── character.glb / .fbx            <- Main model
##   └── animations/                     <- Mixamo animations (optional)
##       ├── idle.fbx
##       ├── walk.fbx
##       └── ...
class_name PathManager
extends RefCounted

## ---- Root directory settings ----
var model_dir: String = ""          # Directory containing the model
var animation_dir: String = ""      # Animation directory (optional, defaults to model_dir/animations)
var output_root: String = ""        # Output root directory

## ---- Character/project name ----
var char_name: String = "character"

## ---- Derived paths (read-only, computed by apply()) ----
var char_output_dir: String = ""    # {output_root}/{char_name}
var sheets_dir: String = ""         # {char_output_dir}/sheets
var frames_dir: String = ""         # {char_output_dir}/frames
var tres_path: String = ""          # {char_output_dir}/{char}_frames.tres
var meta_json_path: String = ""     # {char_output_dir}/{char}_meta.json

## Whether to use OS absolute paths (true = convert via globalize_path)
var use_absolute_paths: bool = true


## Auto-derive all directories from a model path
func init_from_model_path(model_path: String, out_root: String = "") -> void:
	model_dir = model_path.get_base_dir()
	char_name = _sanitize_name(model_path.get_file().get_basename())

	# Animation dir: prefer model_dir/animations, fall back to model_dir
	var candidate_anim_dir := model_dir.path_join("animations")
	if DirAccess.dir_exists_absolute(_to_abs(candidate_anim_dir)):
		animation_dir = candidate_anim_dir
	else:
		animation_dir = model_dir

	# Output directory
	if out_root.is_empty():
		output_root = "res://output"
	else:
		output_root = out_root

	apply()


## Recalculate all derived paths (call after modifying char_name or output_root)
func apply() -> void:
	char_output_dir = output_root.path_join(char_name)
	sheets_dir = char_output_dir.path_join("sheets")
	frames_dir = char_output_dir.path_join("frames")
	tres_path = char_output_dir.path_join("%s_frames.tres" % char_name)
	meta_json_path = char_output_dir.path_join("%s_meta.json" % char_name)


## Ensure all output directories exist
func ensure_output_dirs() -> Error:
	var dirs := [char_output_dir, sheets_dir]
	for d in dirs:
		var abs_d := _to_abs(d)
		var err := DirAccess.make_dir_recursive_absolute(abs_d)
		if err != OK and err != ERR_ALREADY_EXISTS:
			push_error("PathManager: Cannot create directory: %s (error %d)" % [abs_d, err])
			return err
	return OK


## ============================================================
## Filename generation
## ============================================================

## Sprite Sheet PNG path: {sheets_dir}/{char}_{anim}_{dir}.png
func sheet_png_path(anim_name: String, direction_name: String) -> String:
	var safe_anim := _sanitize_name(anim_name)
	var fname := "%s_%s_%s.png" % [char_name, safe_anim, direction_name]
	return sheets_dir.path_join(fname)


## Per-frame PNG path: {frames_dir}/{char}_{anim}_{dir}_{0001}.png
func frame_png_path(anim_name: String, direction_name: String, frame_idx: int) -> String:
	var safe_anim := _sanitize_name(anim_name)
	var fname := "%s_%s_%s_%04d.png" % [char_name, safe_anim, direction_name, frame_idx]
	return frames_dir.path_join(fname)


## Get SpriteFrames .tres res:// path (for ResourceSaver)
func get_tres_res_path() -> String:
	return tres_path


## Get metadata JSON absolute path (for FileAccess)
func get_meta_abs_path() -> String:
	return _to_abs(meta_json_path)


## ============================================================
## Input scanning
## ============================================================

## Scan model directory for all loadable models
func scan_models() -> PackedStringArray:
	return _scan_dir_by_ext(model_dir, ["glb", "gltf", "fbx"])


## Scan animation directory for all animation files
func scan_animations() -> PackedStringArray:
	return _scan_dir_by_ext(animation_dir, ["glb", "gltf", "fbx"])


## ============================================================
## Path utilities
## ============================================================

## Convert to OS absolute path
func _to_abs(path: String) -> String:
	if use_absolute_paths and path.begins_with("res://"):
		return ProjectSettings.globalize_path(path)
	return path


## Sanitize filename (remove unsafe characters, replace spaces with underscores)
func _sanitize_name(raw: String) -> String:
	var cleaned := raw.strip_edges()
	# Keep only letters, digits, underscores, hyphens, dots
	var result := ""
	for i in range(cleaned.length()):
		var c := cleaned[i]
		if c == " " or c == "\t":
			result += "_"
		elif c.is_valid_identifier() or c == "-" or c == ".":
			result += c
		# Skip other special characters
	if result.is_empty():
		result = "unnamed"
	return result


## Scan directory for files matching given extensions
func _scan_dir_by_ext(dir_path: String, extensions: Array) -> PackedStringArray:
	var results := PackedStringArray()
	var abs_path := _to_abs(dir_path)
	var dir := DirAccess.open(abs_path)
	if dir == null:
		return results

	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if not dir.current_is_dir():
			var ext := fname.get_extension().to_lower()
			if ext in extensions:
				results.append(abs_path.path_join(fname))
		fname = dir.get_next()
	dir.list_dir_end()

	results.sort()
	return results


## Generate output summary (for log / UI display)
func get_summary() -> String:
	return """[PathManager]
  Model dir:     %s
  Animation dir: %s
  Output root:   %s
  Character:     %s
  Sheets dir:    %s
  .tres path:    %s
  .json path:    %s""" % [
		model_dir, animation_dir, output_root,
		char_name, sheets_dir, tres_path, meta_json_path
	]
