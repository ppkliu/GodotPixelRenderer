## sheet_assembler.gd
## Assembles a list of captured frame images into a Sprite Sheet PNG
##
## Usage:
##   var assembler := SheetAssembler.new()
##   var sheet: Image = assembler.assemble(frames, 8)  # max 8 columns
##   assembler.save_sheet(sheet, "/path/to/output.png") # auto-creates parent dirs
class_name SheetAssembler
extends RefCounted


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


## Save sheet to PNG, auto-creating parent directories
func save_sheet(sheet: Image, path: String) -> Error:
	var parent_dir := path.get_base_dir()
	if not parent_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(parent_dir)
	return sheet.save_png(path)
