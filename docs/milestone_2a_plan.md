# Kế hoạch Kỹ thuật Milestone 2A — Boss mới & Bia tập Sandbox

> Tài liệu đặc tả do Architect/Reviewer lập cho **Milestone 2A**, triển khai trên nhánh `feature/m2-bosses` (tạo từ `main`).
> Tuân thủ [GEMINI.md](../GEMINI.md), [interfaces.md](interfaces.md) và dùng phong cách tối giản của `ponytail`.

## 1. Các quyết định đã chốt
- **Tạo hình Boss 2 & Boss 3 (Blender 5.3.0 — đã kiểm tra có sẵn tại `C:\Program Files\Blender Foundation\Blender 5.3\blender.exe`)**:
  - Giữ toàn bộ 54 xương gốc + các clip chuẩn của `boss.glb` để tương thích `boss_pad.tscn` (`UpperArm_L`/`UpperArm_R`) và các clip di chuyển/cận chiến cũ.
  - Tạo script `tools/build_boss_variants.py` (kế thừa `tools/build_boss.py`) sinh trực tiếp `assets/characters/boss_frost.glb` và `assets/characters/boss_sky.glb` với tạo hình, vật liệu PBR, xương cánh mở rộng (`Wing_L`, `Wing_R` cho Thiên Khôi) và clip animation riêng (`cast_frost`, `sky_hover`, `sky_dive`).
  - Phân biệt chỉ số, bộ chiêu `attacks`, màu `glow_color` và `preferred_theme` qua **`BossProfile`** (`Resource`).
- **Skill cần đọc trước khi code**: `godot-physics`, `godot-3d-essentials`, `godot-resources`, `godot-animation`, `godot-ui-control`, `godot-gdscript`, `godot-gdscript-headless-testing`, `ponytail`.

---

## 2. Thiết kế Chi tiết theo Thành phần

### A. `BossProfile` & Mở rộng `Boss` / `BossAttack` (`scripts/enemy/`)
1. **`[NEW]` `scripts/enemy/boss_profile.gd` (`class_name BossProfile extends Resource`)**:
   - Các `@export`:
     - `id: StringName = &"iron_warden"`
     - `display_name: String = "Thiết Khôi"`
     - `max_health: float = 300.0`
     - `model_scale: float = 1.6`
     - `chase_speed: float = 3.2`, `enraged_speed_multiplier: float = 1.4`
     - `enrage_fraction: float = 0.5`
     - `body_color: Color = Color(0.17, 0.16, 0.18)`
     - `joint_color: Color = Color(0.42, 0.07, 0.05)`
     - `eye_color: Color = Color(1.0, 0.25, 0.1)`
     - `glow_color: Color = Color(1.0, 0.18, 0.08)` (dùng cho overlay báo đòn, `BossFX`, `LightingRig`, `BossBar`)
     - `preferred_theme: ArenaTheme`
     - `model_scene: PackedScene` (`null` = giữ `boss.glb`; Boss 2 gán `boss_frost.glb`, Boss 3 gán `boss_sky.glb`)
     - `override_colors: bool = false` (chỉ bật nếu muốn ghi đè màu vật liệu ngoài `.glb`; mặc định giữ vật liệu PBR chuẩn sinh từ Blender của từng `.glb`)
     - `attacks: Array[BossAttack] = []`
2. **`[NEW]` `scripts/enemy/boss_projectile.gd` (`class_name BossProjectile extends Area3D`)**:
   - Đạn tầm xa do Boss bắn (`collision_layer = 0`, `collision_mask = 2` quét `Hurtbox` người chơi).
   - Chuyển động tuyến tính (hoặc hơi dẫn hướng nhẹ nếu `turn_rate > 0` để người chơi vẫn né bằng lăn/bay/kết giới được) trong `_physics_process`, dùng `RayCast3D` hoặc quét đoạn `prev_pos -> next_pos` (`physics-tuning`: chống xuyên qua khiên/người chơi ở tốc độ cao).
   - Khi chạm `Hurtbox` người chơi: gọi `hurtbox.hit(damage, velocity.normalized() * knockback, self)` (truyền `self` làm `source` có `global_position` ở vị trí đạn bay tới, để `Barrier.intercept` tính chuẩn góc ±70° và tạo gợn sóng tại điểm trúng!).
   - Chạm địa hình (`collision_mask` bit 1 / 16) hoặc hết `lifetime` thì `queue_free()`.
   - Tạo hình: lõi phát sáng (`SphereMesh` / tinh thể thoi `PrismMesh` nhỏ) + đuôi hạt/vòng nhỏ dùng `StandardMaterial3D` unshaded/emission theo `color`.
3. **`[MODIFY]` `scripts/enemy/boss_attack.gd`**:
   - Bổ sung (giá trị mặc định `0` / `Color` mặc định để **tương thích ngược 100%** với 5 `.tres` cũ):
     - `@export_group("Tầm xa & Không chiến")`
     - `@export var projectile_count: int = 0` (`> 0`: bắn đạn tại mỗi mốc `hit_times` thay vì hoặc cùng với hitbox cận chiến)
     - `@export var projectile_speed: float = 16.0`
     - `@export var projectile_spread_deg: float = 0.0` (tỏa quạt đều theo góc ngang quanh hướng tới mục tiêu)
     - `@export var projectile_radius: float = 0.35`
     - `@export var projectile_color: Color = Color(0.4, 0.85, 1.0)`
     - `@export var melee_enabled: bool = true` (`false` cho chiêu thuần bắn tầm xa để không bật `Hitbox` cận chiến dư thừa)
     - `@export var hover_height: float = 0.0` (`> 0`: Boss nhấc người lên độ cao này trong lúc tung chiêu rồi hạ xuống khi kết thúc — phục vụ Boss 3 không chiến!)
4. **`[MODIFY]` `scripts/enemy/boss.gd`**:
   - Thêm `@export var profile: BossProfile` và `func apply_profile(p: BossProfile) -> void`:
     - Gán `display_name`, `health.max_health` & `health.reset()`, `chase_speed`, `enraged_speed_multiplier`, `enrage_fraction`, `attacks`, `glow_color`.
     - Nếu `p.model_scene != null` và khác model hiện tại: thay thế node `Body/Model` bằng `p.model_scene.instantiate()`, đặt `model.scale = Vector3.ONE * p.model_scale`, dựng lại cache `_anim`, `_meshes` và gắn lại `boss_pad.tscn` lên `UpperArm_L`/`UpperArm_R` (`_bind_model()`), sau đó gọi lại `SurfacePolish` nếu có.
     - Chỉ áp dụng override màu `body_color`/`joint_color`/`eye_color` khi `p.override_colors` bật (để giữ nguyên vật liệu PBR riêng của `boss_frost.glb` / `boss_sky.glb`).
   - Hỗ trợ `BossAttack` bắn `BossProjectile`: tại `_update_hits`, nếu `a.melee_enabled` thì bật `hitbox`; nếu `a.projectile_count > 0` thì sinh đạn từ ngực/tay Boss hướng về mục tiêu (tính cả độ cao `y` nếu người chơi đang bay `Phong Thăng`!).
   - Hỗ trợ `hover_height > 0`: nội suy nâng `body.position.y` (hoặc tạm tắt trọng lực bay lên rồi hạ mượt về `0`) trong thời gian chiêu, và đảm bảo `hurtbox` theo kịp hoặc `body` + `hurtbox` đồng bộ vị trí để người chơi bay lên đánh/bắn trúng được! *(Lưu ý `godot-physics`: nếu nâng cả Boss `CharacterBody3D` lên theo `velocity.y` bằng cách tạm bỏ trọng lực khi đang `hover`, thì `CollisionShape3D`, `Hurtbox` và `get_lock_point()` tự động nâng theo đồng bộ!)*
   - Cập nhật màu `_overlay`, `BossFX`, `LightingRig`, `BossBar` theo `glow_color` của Boss.

---

### B. Model Blender 5.3, Chiêu mới & 3 Boss Profile (`tools/`, `assets/characters/`, `data/boss/`)
1. **Sinh 2 model Boss mới bằng Blender 5.3 (`[NEW] tools/build_boss_variants.py`)**:
   - Kế thừa `tools/build_boss.py` (dùng chung 54 xương gốc + các clip chuẩn, giữ `UpperArm_L`/`UpperArm_R` tương thích `boss_pad.tscn`):
   - **`assets/characters/boss_frost.glb`** (*Băng Vệ*):
     - Thân giáp xanh băng đậm + khớp lam sáng + mắt băng phát sáng; vương miện tinh thể 5 đỉnh trên `Head`, gai băng nhọn trên `Chest` & cẳng tay `LowerArm_*`.
     - Thêm clip `cast_frost` (frame 1..55, giơ hai tay tụ tinh thể băng rồi đẩy tia ra trước tại ~0.65 s).
   - **`assets/characters/boss_sky.glb`** (*Thiên Khôi*):
     - Thân giáp trắng bạc + khớp vàng kim + mắt vàng rực; mào mũ giáp vàng trên `Head`; **mở rộng thêm 2 xương cánh (`Wing_L`, `Wing_R`) con của `Chest`** dựng đôi cánh cơ khí/năng lượng phát sáng.
     - Thêm clip `sky_hover` (dang & vỗ nhẹ `Wing_L`/`Wing_R` khi lơ lửng bắn đạn) và `sky_dive` (khép cánh lao xuống đập đất).
   - Lệnh sinh:
     ```powershell
     & 'C:\Program Files\Blender Foundation\Blender 5.3\blender.exe' -b --python tools/build_boss_variants.py -- assets/characters/
     ```
     *(Chạy `D:\Godot_v4.7.2-stable_win64_console.exe --headless --path . --import` ngay sau khi xuất `.glb` để Godot import trước khi test/chụp ảnh.)*
2. **Chiêu mới (`data/boss/`)**:
   - `[NEW]` `frost_bolt.tres`: `clip = &"cast_frost"`, tầm 5–22 m, `melee_enabled = false`, `projectile_count = 1`, `projectile_speed = 20.0`, `telegraph = LINE`, damage 22.
   - `[NEW]` `frost_fan.tres`: `clip = &"cast_frost"`, tầm 3.5–18 m, `min_phase = 2`, `projectile_count = 5`, `projectile_spread_deg = 42.0`, `projectile_speed = 15.0`, damage 16 mỗi tia.
   - `[NEW]` `sky_dive.tres`: `clip = &"sky_dive"`, nhảy cao (`launch_velocity = 7.5`, `max_jump_distance = 13.0`) + sóng xung kích rộng `radius = 5.5`, damage 34.
   - `[NEW]` `sky_barrage.tres`: `clip = &"sky_hover"`, bay lơ lửng (`hover_height = 3.8`, `melee_enabled = false`, `projectile_count = 6`, `projectile_spread_deg = 50.0`, `hit_times = [0.7, 1.3]`, `projectile_color = Color(1.0, 0.7, 0.25)`).
3. **3 Hồ sơ Boss (`data/boss/profiles/`)**:
   - `[NEW]` `iron_warden.tres` — **Thiết Khôi** (`300 HP`, `twilight_ruins.tres`, `model_scene = null`, 5 chiêu cũ).
   - `[NEW]` `frost_warden.tres` — **Băng Vệ** (`380 HP`, `frost_sanctum.tres`, `model_scene = boss_frost.glb`, chiêu `sweep`, `lunge`, `frost_bolt`, `frost_fan`).
   - `[NEW]` `sky_sovereign.tres` — **Thiên Khôi** (`450 HP`, `ember_citadel.tres`, `model_scene = boss_sky.glb`, chiêu `slam`, `combo`, `jump_slam`, `sky_dive`, `sky_barrage`).

---

### C. Bia tập Sandbox (`TrainingDummy`)
1. **`[NEW]` `scripts/enemy/training_dummy.gd` (`class_name TrainingDummy extends StaticBody3D`)** + **`[NEW]` `scenes/enemy/training_dummy.tscn`**:
   - Nhóm: `&"lock_target"` (để `LockOn` khóa được bằng `Chuột giữa` và `BarrageRig` truy đuổi được).
   - Có `Health` (`max_health = 99999.0`), `Hurtbox` (`collision_layer = 4`, y hệt Boss để mọi đòn cận chiến + `SpellHitbox` + `BarrageRig` đều đánh trúng).
   - Khi nhận đòn (`health.damaged`): chớp trắng vật liệu ngắn, cộng dồn sát thương trong cửa sổ tính **DPS** (ví dụ tính từ phát đánh đầu tới hiện tại, tự reset bộ đếm DPS + hồi đầy máu sau `3.5 s` không bị đánh).
   - Hiển thị nhãn `Label3D` (`billboard = BILLBOARD_ENABLED`) trên đầu: `DPS: <số> | Tổng: <số>` + có `get_lock_point()` ở độ cao `1.4 m`.
   - Nghe từ `DamageNumbers` hoặc `ArenaDirector` gắn thêm `DamageNumbers` cho Dummy (hoặc phát số nổi từ `TrainingDummy.health.damaged` khi bật Dummy).

---

### D. Tích hợp `ArenaDirector`, `SandboxPanel` & `MatchOverlay`
1. **`[MODIFY]` `scripts/game/arena_director.gd`**:
   - Thêm `@export var boss_profiles: Array[BossProfile] = []` và `current_boss_index: int = 0`.
   - `select_boss(index: int, apply_preferred_theme: bool = true) -> void`: đổi Boss, áp dụng `BossProfile`, tùy chọn đổi luôn `ArenaTheme` tương ứng, reset trận sạch.
   - `has_next_boss() -> bool` và `advance_next_boss() -> bool`: dùng cho nút **"Boss tiếp theo"** trong `BOSS_RUSH`.
   - `set_dummy_enabled(enabled: bool) -> void`: bật/tắt `TrainingDummy` (đặt lệch sang bên cạnh cách Player ~7 m, hoặc thay/ẩn Boss khi bật AI Boss tắt để test DPS thoải mái).
2. **`[MODIFY]` `scripts/ui/sandbox_panel.gd`**:
   - Thêm mục **Chọn Boss** (`Thiết Khôi`, `Băng Vệ`, `Thiên Khôi`) và công tắc **`Bia tập DPS`**.
3. **`[MODIFY]` `scripts/ui/match_overlay.gd`**:
   - Ở chế độ `BOSS_RUSH`, khi `VICTORY`:
     - Nếu `director.has_next_boss()` -> hiện nút **`Boss tiếp theo`** (bên cạnh `Đấu lại` và `Chuyển Sandbox`).
     - Nếu là Boss cuối -> tiêu đề **`HOÀN THÀNH BOSS RUSH`**!
4. **`[MODIFY]` `scenes/world.tscn`**:
   - Gán `boss_profiles` (`iron_warden`, `frost_warden`, `sky_sovereign`) cho `ArenaDirector` và `SandboxPanel`, gán `training_dummy_scene` (`training_dummy.tscn`).

---

## 3. Kế hoạch Kiểm thử & Chụp Screenshot

1. **Test headless mới (`tests/`)** (thoát mã `0`, không rò rỉ node):
   - `[NEW]` `tests/boss_profile_test.gd`: kiểm tra nạp 3 `.tres` profile, số liệu máu/chiêu hợp lệ, kiểm tra `boss_frost.glb` có clip `cast_frost` và `boss_sky.glb` có clip `sky_hover` / `sky_dive` + xương `Wing_L` / `Wing_R`, và `Boss.apply_profile()` cập nhật đúng `display_name`, `max_health`, `attacks`, `glow_color`.
   - `[NEW]` `tests/boss_projectile_test.gd`: kiểm tra `BossProjectile` di chuyển, trúng `Hurtbox` gây sát thương, và **bị `Barrier` (`Thất Tinh Kết Giới`) chặn khi bay từ phía trước (±70°)** nhưng xuyên qua khi bay từ sau lưng!
   - `[NEW]` `tests/training_dummy_test.gd`: kiểm tra `TrainingDummy` nhận sát thương qua `Hurtbox`, tính DPS đúng, tự hồi máu + reset sau thời gian chờ.
   - Chạy lại các test cốt lõi: `boss_attack_test.gd`, `boss_jump_test.gd`, `arena_director_test.gd`, `ward_caster_test.gd`, `check_scripts_compile.gd`, `check_audio_buses.gd`.
2. **Cập nhật `scripts/dev/world_shots.gd` (`-- auto_shots`)**:
   - Chụp đủ các trạng thái mới ở `Forward+` để Reviewer kiểm tra trực quan:
     - `m2_boss2_frost.png`: **Băng Vệ** trên sân *Thánh địa Băng giá* đang tung chùm đạn băng (`frost_fan`) + người chơi giơ `Thất Tinh Kết Giới` (`F`).
     - `m2_boss3_sky.png`: **Thiên Khôi** trên sân *Thành trì Tàn tro* với đôi cánh/vương miện đang bay lơ lửng (`sky_barrage`).
     - `m2_training_dummy.png`: **Bia tập DPS** đang hiển thị `Label3D` DPS/Tổng sát thương + khóa mục tiêu/số nổi.
     - `m2_sandbox_boss_select.png`: Bảng `Sandbox (F1)` mới có nút chọn 3 Boss + công tắc Bia tập DPS.
     - `m2_boss_rush_next.png`: Màn hình `ĐÃ HẠ GỤC` có nút **`Boss tiếp theo`**.
