## smart_frame_sampler.gd
## Smart animation frame sampling -- supports Uniform, Keyframe, and Adaptive modes
##
## Usage:
##   var sampler := SmartFrameSampler.new()
##   sampler.target_fps = 12
##   sampler.mode = SmartFrameSampler.Mode.UNIFORM    # or KEYFRAME, ADAPTIVE
##
##   var times := sampler.get_sample_times(anim, skeleton, anim_player)
##   # Returns PackedFloat64Array of time points to capture
##
## Modes:
##   UNIFORM   -- Equal time intervals. Simple and predictable.
##   KEYFRAME  -- Samples at actual animation keyframe times. Preserves posed frames.
##   ADAPTIVE  -- Measures bone motion; more frames where movement is greatest.
##                Requires skeleton + anim_player. Falls back to KEYFRAME if missing.
class_name SmartFrameSampler
extends RefCounted

enum Mode {
	UNIFORM,
	KEYFRAME,
	ADAPTIVE,
}

var mode: Mode = Mode.UNIFORM
var target_fps: int = 12
var min_frames: int = 4
var max_frames: int = 48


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


func _sample_uniform(length: float) -> PackedFloat64Array:
	var count := clampi(int(length * target_fps), min_frames, max_frames)
	var times := PackedFloat64Array()
	var step := length / float(count)
	for i in range(count):
		times.append(i * step)
	return times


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


func _sample_adaptive(
	anim: Animation,
	skeleton: Skeleton3D,
	anim_player: AnimationPlayer
) -> PackedFloat64Array:
	var length := anim.length
	var scan_fps := target_fps * 3
	var scan_count := int(length * scan_fps)
	if scan_count < 1:
		return _sample_uniform(length)
	var scan_step := length / float(scan_count)

	var motion_values: Array[float] = []
	var prev_positions: Dictionary = {}

	for i in range(scan_count):
		var time := i * scan_step
		anim_player.seek(time, true)

		var total_motion := 0.0
		for bone_idx in range(skeleton.get_bone_count()):
			var pos := skeleton.get_bone_global_pose(bone_idx).origin
			var bone_name := skeleton.get_bone_name(bone_idx)
			if prev_positions.has(bone_name):
				total_motion += pos.distance_to(prev_positions[bone_name])
			prev_positions[bone_name] = pos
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
