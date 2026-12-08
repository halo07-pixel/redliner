class_name ChallengeGenerator
extends RefCounted
## Sinh pattern từ profile + seed. Cùng đầu vào cho cùng pattern; luôn trả đối tượng mới.

## Khoảng nghỉ tối thiểu giữa hai nốt; lớn hơn hai lần khung Miss để các khung không chồng nhau.
const MIN_INTERVAL := 0.45
## Cần đủ phím để MASH (2 phím) không trùng với 2 phím của nốt trước.
const MIN_POOL_SIZE := 4
const ANGLE_STEP_MIN := 90.0
const ANGLE_STEP_MAX := 270.0


static func build(profile: ChallengeProfile, rng_seed: int, pool: KeyPool = null) -> ChallengePattern:
	var key_pool := pool if pool else KeyPool.new()
	if profile == null or key_pool.size() < MIN_POOL_SIZE:
		push_error("ChallengeGenerator: thiếu profile hoặc bộ phím dưới %d phím." % MIN_POOL_SIZE)
		return null
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var pattern := _empty_pattern(profile, key_pool)
	var count := maxi(rng.randi_range(profile.note_count_min, profile.note_count_max), 1)
	var types := _pick_types(profile, count, rng)
	var time := profile.approach_time
	var previous: ChallengeNote = null
	for i in count:
		if previous:
			time = previous.end_time() + _interval(profile, i, count)
		var note := _build_note(profile, types[i], time, previous, key_pool, rng)
		pattern.notes.append(note)
		previous = note
	return pattern


static func _empty_pattern(profile: ChallengeProfile, pool: KeyPool) -> ChallengePattern:
	var pattern := ChallengePattern.new()
	pattern.keys = pool.keys()
	for field: StringName in [&"approach_time", &"perfect_window", &"good_window", &"miss_window",
			&"stray_penalty", &"mash_good_ratio", &"fizzle_below", &"level2_at", &"level3_at"]:
		pattern.set(field, profile.get(field))
	return pattern


## Rải HOLD và MASH vào các vị trí ngẫu nhiên; nốt đầu là TAP nếu còn chỗ.
static func _pick_types(profile: ChallengeProfile, count: int, rng: RandomNumberGenerator) -> Array[int]:
	var types: Array[int] = []
	types.resize(count)
	types.fill(ChallengeNote.Type.TAP)
	var holds := clampi(profile.hold_count, 0, count)
	var mashes := clampi(profile.mash_count, 0, count - holds)
	var first := 1 if holds + mashes < count else 0
	var free_slots: Array = range(first, count)
	for i in holds + mashes:
		var slot: int = free_slots.pop_at(rng.randi_range(0, free_slots.size() - 1))
		types[slot] = ChallengeNote.Type.HOLD if i < holds else ChallengeNote.Type.MASH
	return types


## Khoảng nghỉ trước nốt thứ `index` (từ 1), nội suy từ interval_start tới interval_end.
static func _interval(profile: ChallengeProfile, index: int, count: int) -> float:
	var t := float(index - 1) / float(maxi(count - 2, 1))
	return maxf(lerpf(profile.interval_start, profile.interval_end, t), MIN_INTERVAL)


static func _build_note(profile: ChallengeProfile, type: int, time: float,
		previous: ChallengeNote, pool: KeyPool, rng: RandomNumberGenerator) -> ChallengeNote:
	var used: Array[int] = []
	if previous:
		used = [previous.key, previous.alt_key]
	var note := ChallengeNote.new()
	note.type = type as ChallengeNote.Type
	note.time = time
	note.key = _pick_key(pool, used, rng)
	note.ring = rng.randi_range(0, maxi(profile.ring_count, 1) - 1)
	if previous:
		note.angle = fposmod(previous.angle + rng.randf_range(ANGLE_STEP_MIN, ANGLE_STEP_MAX), 360.0)
	else:
		note.angle = fposmod(rng.randf_range(0.0, 360.0), 360.0)
	if type == ChallengeNote.Type.HOLD:
		note.duration = rng.randf_range(profile.hold_duration_min, profile.hold_duration_max)
	elif type == ChallengeNote.Type.MASH:
		used.append(note.key)
		note.alt_key = _pick_key(pool, used, rng)
		note.duration = profile.mash_duration
		note.press_count = profile.mash_presses
	return note


static func _pick_key(pool: KeyPool, excluded: Array[int], rng: RandomNumberGenerator) -> int:
	var choices: Array = Array(pool.keys()).filter(func(k: int) -> bool: return not k in excluded)
	return choices[rng.randi_range(0, choices.size() - 1)]
