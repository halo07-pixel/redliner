class_name BossSquad
extends RefCounted
## Phối hợp nhiều Boss đánh cùng lúc (chế độ Hỗn Chiến): giới hạn số con ra đòn và giữ chúng giãn nhau.
## Không đổi va chạm: các Boss vẫn đi xuyên nhau được, đây chỉ là lực đẩy lúc di chuyển.

const MAX_ATTACKERS := 2
const SEPARATION_DIST := 7.0
const SEPARATION_SPEED := 4.0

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


func living() -> Array[Boss]:
	return members.filter(func(b: Boss) -> bool:
		return is_instance_valid(b) and not b.health.is_dead)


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
