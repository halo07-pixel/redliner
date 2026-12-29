class_name FootstepEvents
extends RefCounted
## Gắn Call Method track cho nhịp bước chân & quẹt kiếm trên AnimationPlayer, tách khỏi player_animation.gd.

const LOCO_STEP_SPECS: Array = [
	[&"walk", 0.55],
	[&"run", 0.95],
	[&"walk_back", 0.55],
	[&"strafe_left", 0.55],
	[&"strafe_right", 0.55],
	[&"gs/walk", 0.60],
	[&"gs/run", 0.95],
	[&"gs/walk_back", 0.58],
	[&"gs/strafe_left", 0.58],
	[&"gs/strafe_right", 0.58],
	[&"gs/rush", 1.00],
]
const STOP_CLIPS: Array[StringName] = [&"hard_stop", &"gs/hard_stop"]
const BLADE_TIP_OFFSET := 1.35


## Gắn keyframe TYPE_METHOD gọi về node Animator trên các clip di chuyển và dừng.
static func attach_tracks(anim_player: AnimationPlayer, target_path: NodePath) -> void:
	if anim_player == null:
		return
	for spec: Array in LOCO_STEP_SPECS:
		var clip_name: StringName = spec[0]
		if not anim_player.has_animation(clip_name):
			continue
		var anim := anim_player.get_animation(clip_name)
		var len_s := maxf(anim.length, 0.1)
		_ensure_method_keys(anim, target_path, [
			[len_s * 0.02, &"_on_anim_foot_planted", [&"left", float(spec[1])]],
			[len_s * 0.52, &"_on_anim_foot_planted", [&"right", float(spec[1])]],
		])
	for stop_clip in STOP_CLIPS:
		if not anim_player.has_animation(stop_clip):
			continue
		var anim := anim_player.get_animation(stop_clip)
		var len_s := maxf(anim.length, 0.1)
		_ensure_method_keys(anim, target_path, [
			[minf(0.08, len_s * 0.22), &"_on_anim_foot_planted", [&"right", 1.0]],
			[minf(0.22, len_s * 0.58), &"_on_anim_foot_planted", [&"left", 0.85]],
		])
	if anim_player.has_animation(&"gs/slide_brake"):
		var brake_anim := anim_player.get_animation(&"gs/slide_brake")
		_ensure_method_keys(brake_anim, target_path, [
			[0.06, &"_on_anim_weapon_scraped", []],
			[0.16, &"_on_anim_weapon_scraped", []],
		])


## Tính tọa độ mũi đại kiếm chạm đất theo Socket_HandRight.
static func compute_scrape_position(character: CharacterBody3D, skeleton: Skeleton3D) -> Vector3:
	if character == null:
		return Vector3.ZERO
	var pos := character.global_position + Vector3.UP * 0.06
	if skeleton:
		var idx := skeleton.find_bone(&"Socket_HandRight")
		if idx >= 0:
			var xf := skeleton.global_transform * skeleton.get_bone_global_pose(idx)
			pos = xf.origin + xf.basis.y.normalized() * BLADE_TIP_OFFSET
			pos.y = maxf(pos.y, character.global_position.y + 0.05)
	return pos


static func _ensure_method_keys(anim: Animation, target_path: NodePath, keys: Array) -> void:
	for i in anim.get_track_count():
		if anim.track_get_type(i) == Animation.TYPE_METHOD and anim.track_get_path(i) == target_path:
			return
	var track := anim.add_track(Animation.TYPE_METHOD)
	anim.track_set_path(track, target_path)
	for entry: Array in keys:
		anim.track_insert_key(track, float(entry[0]), {"method": entry[1], "args": entry[2]})
