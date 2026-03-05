## spriteframes_generator.gd
## Auto-generates a Godot SpriteFrames .tres resource from Sprite Sheet PNGs
##
## Usage:
##   var gen := SpriteFramesGenerator.new()
##   var sf: SpriteFrames = gen.generate("/abs/path/to/sheets/", Vector2i(128, 128), 12)
##   ResourceSaver.save(sf, "res://output/character/character_frames.tres")
##
## The generator:
##   - Scans the directory for .png files
##   - Creates one animation per PNG (named from filename, e.g. "warrior_idle_S")
##   - Slices each sheet into frame_size tiles and adds them as AtlasTexture frames
##   - Auto-detects loop animations by keyword (idle, walk, run, etc.)
##   - Skips blank (fully transparent) frames
class_name SpriteFramesGenerator
extends RefCounted

const LOOP_KEYWORDS := ["idle", "walk", "run", "jog", "float", "fly", "swim", "breathe"]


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
			var anim_id := fname.get_basename()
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
