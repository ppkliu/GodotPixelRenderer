## metadata_exporter.gd
## Exports Sprite Sheet metadata as JSON
## Includes full path info, timestamps, settings, for external tools or rebuild
##
## Usage:
##   var meta := MetadataExporter.new()
##   meta.export_json(
##       "/abs/path/to/warrior_meta.json",
##       "warrior",                        # character name
##       Vector2i(128, 128),               # frame size
##       8,                                # directions
##       26.565,                           # isometric pitch
##       "Uniform",                        # sample mode name
##       { "idle": { "frame_count": 8, "loop": true, "fps": 12, ... } }
##   )
##
## Output JSON includes: generator, version, timestamp, settings, output paths, animations
class_name MetadataExporter
extends RefCounted


func export_json(
	output_path: String,
	char_name: String,
	frame_size: Vector2i,
	directions: int,
	pitch: float,
	sample_mode: String,
	animations_data: Dictionary
) -> Error:
	var data := {
		"generator": "g3to2Renderer AutoSpriteSheet",
		"version": "1.0",
		"timestamp": Time.get_datetime_string_from_system(false, true),
		"character": char_name,
		"settings": {
			"frame_size": [frame_size.x, frame_size.y],
			"directions": directions,
			"isometric_pitch": pitch,
			"sample_mode": sample_mode,
		},
		"output": {
			"sheets_dir": "sheets/",
			"sheet_naming": "{char}_{anim}_{dir}.png",
			"tres_file": "%s_frames.tres" % char_name,
			"meta_file": "%s_meta.json" % char_name,
		},
		"animations": animations_data,
	}

	# Ensure parent directory exists
	var parent_dir := output_path.get_base_dir()
	if not parent_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(parent_dir)

	var json_str := JSON.stringify(data, "    ")
	var file := FileAccess.open(output_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(json_str)
	file.close()
	return OK
