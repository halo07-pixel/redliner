class_name BossSquad
extends RefCounted
## Phối hợp nhiều Boss đánh cùng lúc (chế độ Hỗn Chiến): giới hạn số con ra đòn và giữ chúng giãn nhau.
## Không đổi va chạm: các Boss vẫn đi xuyên nhau được, đây chỉ là lực đẩy lúc di chuyển.

const MAX_ATTACKERS := 2
const SEPARATION_DIST := 7.0
const SEPARATION_SPEED := 4.0
const FLANK_DIST := 6.0
const FLANK_ARRIVE := 0.6
## Hai con đánh đứng đối nhau (tâm nằm sát người chơi) thì không còn "phía sau": chặn ngang.
const FLANK_PINCER_DIST := 2.0

var members: Array[Boss] = []


func join(boss: Boss) -> void:
	members.append(boss)
	boss.squad = self


## Còn lượt ra đòn cho `boss` không (không tính chính nó, để đòn nối giữ được lượt).
func has_turn(boss: Boss) -> bool:
	var busy := 0
	for other in members:
		if is_instance_valid(other) and other != boss and other._state == Boss.State.ATTACK:
			busy += 1
	return busy < MAX_ATTACKERS


## Xác Boss tự giải phóng sau khi ngã nên không lọc bằng lambda có kiểu.
func present() -> Array[Boss]:
	var out: Array[Boss] = []
	for i in members.size():
		if is_instance_valid(members[i]):
			out.append(members[i])
	return out


func living() -> Array[Boss]:
	var out: Array[Boss] = []
	for b in present():
		if not b.health.is_dead:
			out.append(b)
	return out


## Vận tốc ngang đưa con đang chờ lượt vòng ra phía đối diện các con đang đánh (chặn đường lùi).
## Đi theo cung tròn quanh người chơi để không xuyên qua họ.
func flank_velocity(boss: Boss, target: Node3D, speed: float) -> Vector3:
	var rel := boss.global_position - target.global_position
	rel.y = 0.0
	var centre := Vector3.ZERO
	var first := Vector3.ZERO
	var busy := 0
	for other in living():
		if other != boss and other._state == Boss.State.ATTACK:
			var at := other.global_position - target.global_position
			at.y = 0.0
			centre += at
			first = at
			busy += 1
	if busy == 0 or rel.length() < 0.1:
		return Vector3.ZERO
	var behind := -centre / busy
	if behind.length() < FLANK_PINCER_DIST:
		behind = Vector3.UP.cross(first)
		if behind.dot(rel) < 0.0:
			behind = -behind
	var out := rel.normalized()
	var arc := out.signed_angle_to(behind.normalized(), Vector3.UP) * FLANK_DIST
	var move := Vector3.UP.cross(out) * arc + out * (FLANK_DIST - rel.length())
	return Vector3.ZERO if move.length() < FLANK_ARRIVE else move.limit_length(speed)


## Vận tốc ngang đẩy `boss` ra khỏi đồng đội đứng quá gần.
func separation(boss: Boss) -> Vector3:
	var push := Vector3.ZERO
	for other in living():
		if other == boss:
			continue
		var away := boss.global_position - other.global_position
		away.y = 0.0
		var d := away.length()
		if d >= SEPARATION_DIST:
			continue
		# Trùng tâm: mỗi con lệch một hướng cố định theo thứ tự trong đội.
		var dir := away / d if d > 0.01 else Vector3.RIGHT.rotated(Vector3.UP, TAU * members.find(boss) / members.size())
		push += dir * (1.0 - d / SEPARATION_DIST)
	return push.limit_length(1.0) * SEPARATION_SPEED
