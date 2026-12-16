extends SceneTree
## Kiểm thử M1.2a:
## - PhysicsDebris va chạm với PlayerBody (8) & RagdollBones (2), không đổi va chạm Player↔Boss (1).
## - Mảnh đá đập/vỡ có hình đa diện lồi (ConvexPolygonShape3D + ArrayMesh) pháp tuyến hướng ra ngoài,
##   không dính cảnh báo scale 0 trên RigidBody3D.
## - Ragdoll (LAYER_WORLD = 1 | 16 | 64) đỡ/va chạm trên khối PhysicsDebris.
## - GroundPhysicsFx (spawn_crater, spawn_gouge_trail) bám đúng pháp tuyến mặt nghiêng.
## Chạy: D:\Godot_v4.7.2-stable_win64_console.exe --headless --path . --fixed-fps 60 -s tests/map1_m1_2a_test.gd

var _failures: int = 0


func _initialize() -> void:
	await process_frame
	await _run_checks()
	print("map1_m1_2a_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _run_checks() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await physics_frame
	await physics_frame

	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)
	var player := director.player as CharacterBody3D
	var boss := director.boss as CharacterBody3D

	# 1. Hợp đồng collision layer/mask
	_check(player.collision_layer == 8 and player.collision_mask == 1,
		"Player giu nguyen layer=8, mask=1 (got %d/%d)" % [player.collision_layer, player.collision_mask])
	_check(boss.collision_layer == 32 and boss.collision_mask == 1,
		"Boss giu nguyen layer=32, mask=1 (got %d/%d)" % [boss.collision_layer, boss.collision_mask])
	_check(PhysicsDebris.DEBRIS_MASK == (1 | 2 | 8 | 16 | 32 | 64),
		"PhysicsDebris.DEBRIS_MASK = 1|2|8|16|32|64")
	_check(RagdollController.LAYER_WORLD == (1 | 16 | 64),
		"RagdollController.LAYER_WORLD = 1|16|64")

	# 2. Hình học mảnh đá đa diện lồi: mặt chuẩn + pháp tuyến hướng ra ngoài
	for s in [1, 7, 42, 109]:
		var rock := PhysicsDebris.build_faceted_rock(Vector3(0.85, 0.72, 0.95), s)
		var mesh := rock["mesh"] as ArrayMesh
		var pts := rock["points"] as PackedVector3Array
		var arrays := mesh.surface_get_arrays(0)
		var verts := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var norms := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
		_check(verts.size() == 60 and norms.size() == 60, "Da giac 20 mat (60 dinh), seed=%d" % s)
		var normals_outward := true
		for i in verts.size():
			if norms[i].dot(verts[i]) <= 0.0:
				normals_outward = false
				break
		_check(normals_outward, "Moi phap tuyen mat da huong ra ngoai, seed=%d" % s)
		var strictly_convex := true
		for t in range(0, verts.size(), 3):
			var va := verts[t]
			var vb := verts[t + 1]
			var vc := verts[t + 2]
			var fn := (vc - va).cross(vb - va).normalized()
			for p in pts:
				if fn.dot(p - va) > 0.002:
					strictly_convex = false
					break
			if not strictly_convex:
				break
		_check(strictly_convex, "Da giac dam bao loi (convex hull 1:1), seed=%d" % s)

	# 3. PhysicsDebris va chạm & bật lại khỏi PlayerBody nhưng không làm kẹt Player
	player.global_position = Vector3(0.0, 0.0, 4.0)
	player.velocity = Vector3.ZERO
	boss.global_position = Vector3(0.0, 0.0, -18.0)
	await _wait_physics(4)

	var bullet_rock := PhysicsDebris.new()
	bullet_rock.configure_shape(Vector3(0.7, 0.7, 0.7), StandardMaterial3D.new(), 12.0, false, true, 17)
	world.add_child(bullet_rock)
	bullet_rock.gravity_scale = 0.0
	bullet_rock.global_position = Vector3(0.0, 0.9, 1.5)
	bullet_rock.linear_velocity = Vector3(0.0, 0.0, 10.0)
	var hit_player := false
	for _i in 30:
		await physics_frame
		if bullet_rock.linear_velocity.z < 5.0:
			hit_player = true
			break
	_check(hit_player, "PhysicsDebris va cham/bat lai khoi PlayerBody (vz=%.2f)" % bullet_rock.linear_velocity.z)
	bullet_rock.queue_free()

	var floor_rock := PhysicsDebris.new()
	floor_rock.configure_shape(Vector3(0.75, 0.65, 0.75), StandardMaterial3D.new(), 14.0, false, true, 23)
	world.add_child(floor_rock)
	floor_rock.global_position = Vector3(0.0, 0.35, 2.2)
	player._on_camera_yaw_changed(0.0)
	await _wait_physics(3)
	var z_start := player.global_position.z
	Input.action_press(&"move_forward")
	await _wait_physics(32)
	Input.action_release(&"move_forward")
	_check(player.global_position.z < z_start - 1.5,
		"Player di qua manh da khong bi ket (dz=%.2f)" % (z_start - player.global_position.z))
	floor_rock.queue_free()

	# 4. Ragdoll (LAYER_WORLD = 1|16|64) va chạm và tựa trên PhysicsDebris
	var ped := PhysicsDebris.new()
	ped.configure_shape(Vector3(3.2, 0.9, 3.2), StandardMaterial3D.new(), 50.0, true)
	world.add_child(ped)
	ped.freeze = true
	ped.global_position = Vector3(-10.0, 1.85, 0.0)

	player.global_position = Vector3(-10.0, 2.55, 0.0)
	player.velocity = Vector3.ZERO
	await _wait_physics(3)
	var ragdoll := player.get_node("Ragdoll") as RagdollController
	_check(ragdoll.start(Vector3.DOWN * 2.5), "Kich hoat duoc RagdollController")
	var bone_mask := ragdoll._bones[0].collision_mask if not ragdoll._bones.is_empty() else 0
	_check(bone_mask == (1 | 16 | 64), "PhysicalBone3D dung mask 1|16|64 (got %d)" % bone_mask)
	await _wait_physics(40)
	var hips_y := ragdoll.get_hips_position().y
	_check(hips_y >= 2.0, "Ragdoll duoc PhysicsDebris do o do cao >= 2.0 m (hips_y=%.2f)" % hips_y)
	ragdoll.stop(0.0)
	ragdoll._cleanup()
	ped.queue_free()

	# 4b. Ragdoll ngã giữa đống nhiều mảnh đá tự do (không rung bạo, ổn định & tự đứng dậy về State.NORMAL)
	var pile: Array[PhysicsDebris] = []
	for i in 6:
		var shard := PhysicsDebris.new()
		shard.configure_shape(Vector3(0.72, 0.52, 0.68), StandardMaterial3D.new(), 14.0, false, true, 50 + i * 11)
		world.add_child(shard)
		var ring_ang := TAU * float(i) / 6.0
		shard.global_position = Vector3(-14.0 + cos(ring_ang) * 0.45, 0.35 + 0.12 * float(i % 2), 6.0 + sin(ring_ang) * 0.45)
		pile.append(shard)
	await _wait_physics(10)

	player.global_position = Vector3(-14.0, 0.05, 6.0)
	player.velocity = Vector3.ZERO
	await _wait_physics(2)
	player.call(&"ragdoll", Vector3(0.4, -1.5, -0.3), player.global_position, Vector2(0.8, 2.5))
	await _wait_physics(45)  # ~0.75s sau ngã: theo dõi độ ổn định thực giữa đống đá
	var max_ragdoll_speed := 0.0
	var min_settled_speed := 999.0
	var max_hips_y := -99.0
	var min_hips_y := 99.0
	var recovered_normal := false
	for _f in 180:
		await physics_frame
		if ragdoll.is_active():
			var sp := ragdoll.get_speed()
			max_ragdoll_speed = maxf(max_ragdoll_speed, sp)
			min_settled_speed = minf(min_settled_speed, sp)
			var hy := ragdoll.get_hips_position().y
			max_hips_y = maxf(max_hips_y, hy)
			min_hips_y = minf(min_hips_y, hy)
		elif player._state == player.State.NORMAL:
			recovered_normal = true
			break
	_check(min_settled_speed < 0.8 and max_ragdoll_speed < 4.5 and min_hips_y >= -0.2 and max_hips_y <= 2.2,
		"Ragdoll giua dong manh khong rung/vang bat thuong (min_v=%.2f, max_v=%.2f, y=[%.2f..%.2f])" % [min_settled_speed, max_ragdoll_speed, min_hips_y, max_hips_y])
	_check(recovered_normal, "Ragdoll nga giua dong manh tu dung day ve State.NORMAL")
	for shard in pile:
		if is_instance_valid(shard):
			shard.queue_free()

	# 5. Phá DestructibleProp: shatter dùng ConvexPolygonShape3D, cleave dùng BoxShape3D
	var props := get_nodes_in_group(&"destructible_prop")
	_check(props.size() >= 2, "Map 1 co >= 2 DestructibleProp")
	if props.size() >= 2:
		var p0 := props[0] as DestructibleProp
		p0.shatter(p0.global_position + Vector3(0.0, 1.0, 2.0), 10.0)
		await _wait_physics(3)
		var conv_ok := false
		for d in p0._debris:
			if d is PhysicsDebris:
				for ch in d.get_children():
					if ch is CollisionShape3D and (ch as CollisionShape3D).shape is ConvexPolygonShape3D:
						conv_ok = true
						break
		_check(conv_ok, "DestructibleProp.shatter tao PhysicsDebris hinh ConvexPolygonShape3D")
		var p1 := props[1] as DestructibleProp
		var top_chunk := p1.cleave(p1.global_position + Vector3(0.0, 2.5, 0.0), Vector3.UP, Vector3(7.0, 0.0, 0.0))
		_check(top_chunk != null and top_chunk.is_heavy_section, "DestructibleProp.cleave tao heavy top_chunk")

	# 6. GroundPhysicsFx bám pháp tuyến dốc nghiêng 28 độ
	var ramp := StaticBody3D.new()
	ramp.collision_layer = 16
	ramp.collision_mask = 0
	var ramp_col := CollisionShape3D.new()
	var ramp_box := BoxShape3D.new()
	ramp_box.size = Vector3(10.0, 0.5, 10.0)
	ramp_col.shape = ramp_box
	ramp.add_child(ramp_col)
	world.add_child(ramp)
	ramp.global_position = Vector3(14.0, 3.0, 0.0)
	ramp.rotation.x = deg_to_rad(-28.0)
	var expected_normal := ramp.global_basis.y.normalized()
	await _wait_physics(3)

	var gp := world.get_node("GroundPhysicsFx") as GroundPhysicsFx
	gp.spawn_crater(Vector3(14.0, 4.4, 0.0), 2.4, 0.8, Color(1.0, 0.6, 0.2), 31)
	var crater_scar := gp._scars[-1]["node"] as Node3D
	var crater_dot := crater_scar.global_basis.y.normalized().dot(expected_normal)
	_check(crater_dot > 0.99, "Ho no bam phap tuyen mat nghieng (dot=%.4f)" % crater_dot)

	gp.spawn_gouge_trail(Vector3(14.0, 4.9, -2.0), Vector3(14.0, 3.8, 2.0), 2.0, Color(0.3, 0.9, 1.0), 44)
	var gouge_scar := gp._scars[-1]["node"] as Node3D
	var gouge_dot := gouge_scar.global_basis.y.normalized().dot(expected_normal)
	_check(gouge_dot > 0.99, "Vet cao bam phap tuyen mat nghieng (dot=%.4f)" % gouge_dot)

	ramp.queue_free()
	world.queue_free()
	await process_frame
	await process_frame


func _wait_physics(frames: int) -> void:
	for _i in frames:
		await physics_frame


func _check(ok: bool, msg: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", msg)
	else:
		print("PASS: ", msg)
