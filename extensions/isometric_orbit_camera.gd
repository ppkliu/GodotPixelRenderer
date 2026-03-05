## isometric_orbit_camera.gd
## 26.57-degree Isometric orthogonal camera orbit controller
## True isometric angle = arctan(1/2) ~ 26.565 degrees, producing 2:1 pixel ratio
##
## Usage:
##   var orbit := IsometricOrbitCamera.new()
##   orbit.setup_from_aabb(camera, model_aabb)   # auto-fit distance & ortho size
##   orbit.apply_angle(camera, 0.0)              # face south (toward viewer)
##   orbit.apply_angle(camera, 45.0)             # face south-west
##
##   var angles := orbit.get_angles(8)           # [0, 45, 90, ..., 315]
##   var names := orbit.get_direction_names(8)   # ["S","SW","W","NW","N","NE","E","SE"]
class_name IsometricOrbitCamera
extends RefCounted

const ISOMETRIC_PITCH: float = 26.565

var pitch: float = ISOMETRIC_PITCH
var distance: float = 5.0
var target: Vector3 = Vector3.ZERO

const DIR_NAMES := {
	4: ["S", "W", "N", "E"],
	8: ["S", "SW", "W", "NW", "N", "NE", "E", "SE"],
	16: ["S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW",
		 "N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE"],
}


func setup_from_aabb(camera: Camera3D, aabb: AABB) -> void:
	target = aabb.get_center()
	target.y = aabb.position.y + aabb.size.y * 0.45

	var max_dim := maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
	distance = max_dim * 2.5
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = max_dim * 1.3
	camera.near = 0.01
	camera.far = distance * 3.0


func apply_angle(camera: Camera3D, yaw_deg: float) -> void:
	var yaw_rad := deg_to_rad(yaw_deg)
	var pitch_rad := deg_to_rad(pitch)

	camera.global_position = target + Vector3(
		sin(yaw_rad) * cos(pitch_rad) * distance,
		sin(pitch_rad) * distance,
		cos(yaw_rad) * cos(pitch_rad) * distance
	)
	camera.look_at(target, Vector3.UP)


func get_angles(direction_count: int) -> Array[float]:
	var angles: Array[float] = []
	var step := 360.0 / float(direction_count)
	for i in range(direction_count):
		angles.append(i * step)
	return angles


func get_direction_names(count: int) -> PackedStringArray:
	if DIR_NAMES.has(count):
		return PackedStringArray(DIR_NAMES[count])
	var names: PackedStringArray = []
	for i in range(count):
		names.append("dir%02d" % i)
	return names
