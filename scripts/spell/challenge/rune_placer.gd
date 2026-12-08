class_name RunePlacer
extends RefCounted
## Chọn chỗ hiện chữ: ngẫu nhiên (có seed) trong một vành quanh nhân vật trên màn hình,
## tránh mép, các vùng HUD và chỗ của chữ trước. Tỉ lệ tính theo chiều cao màn hình.

const INNER_RATIO := 0.16
const OUTER_RATIO := 0.32
## Chữ sau cách chữ trước ít nhất bấy nhiêu.
const MIN_STEP_RATIO := 0.18
const EDGE_MARGIN := 80.0
## Nửa cỡ chữ (px), dùng để chữ không đè mép vùng HUD.
const GLYPH_HALF := 56.0
const TRIES := 200

var _rng := RandomNumberGenerator.new()


## seed 0 = ngẫu nhiên mỗi lần.
func _init(rng_seed: int = 0) -> void:
	if rng_seed == 0:
		_rng.randomize()
	else:
		_rng.seed = rng_seed


## `previous` = Vector2.INF nếu chưa có chữ trước.
func next_position(screen: Vector2, anchor: Vector2, previous: Vector2, blocked: Array[Rect2]) -> Vector2:
	# Cửa sổ rất nhỏ thì thu lề lại, tránh vùng hợp lệ bị âm.
	var margin := minf(EDGE_MARGIN, minf(screen.x, screen.y) * 0.2)
	var area := Rect2(Vector2.ZERO, screen).grow(-margin)
	var fallback := anchor + Vector2.UP * INNER_RATIO * screen.y
	for i in TRIES:
		var radius := _rng.randf_range(INNER_RATIO, OUTER_RATIO) * screen.y
		var point := anchor + Vector2.from_angle(_rng.randf_range(0.0, TAU)) * radius
		if not area.has_point(point) or _is_blocked(point, blocked):
			continue
		if previous == Vector2.INF or point.distance_to(previous) >= MIN_STEP_RATIO * screen.y:
			return point
		fallback = point
	return fallback


## Vùng HUD trong game (px): thanh boss, ba thanh máu/thể lực/mana, toast, thanh phép, thanh bay.
static func hud_rects(screen: Vector2) -> Array[Rect2]:
	var middle := screen.x * 0.5
	return [
		Rect2(middle - 300.0, 24.0, 600.0, 64.0),
		Rect2(24.0, screen.y - 174.0, 260.0, 150.0),
		Rect2(middle - 320.0, screen.y - 150.0, 640.0, 40.0),
		Rect2(middle - 256.0, screen.y - 84.0, 512.0, 64.0),
		Rect2(middle - 140.0, screen.y - 220.0, 280.0, 60.0),
	]


func _is_blocked(point: Vector2, blocked: Array[Rect2]) -> bool:
	for rect in blocked:
		if rect.grow(GLYPH_HALF).has_point(point):
			return true
	return false
