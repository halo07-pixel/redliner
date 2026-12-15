# Tài liệu Bàn giao Tiến độ & Mục tiêu — Redliner

> Cập nhật lần cuối: 2026-12-15 (Đã gộp **Đợt A** vào `main` và hoàn thành **Đợt B: Hình ảnh 3 pha, Cổ ngữ & Tối ưu không chiến** trên nhánh `feature/spell-visuals`, chờ lệnh gộp vào `main`; mục tiêu kế tiếp: **Đợt C (Phòng thủ)** hoặc **Gói 2**).
> Mọi phiên làm việc mới cần đọc file này cùng `GEMINI.md` và `docs/interfaces.md`.

---

## 1. Định hướng & Tầm nhìn Dự án (Đã chốt)

**Redliner** là tựa game hành động 3D góc nhìn thứ 3 (Godot 4.7, Forward+) kết hợp **hai chế độ song song**:
1. **Boss Rush (Đấu trường chuỗi Boss)**: Chiến đấu lần lượt qua các Boss kiểu Souls-like kết hợp cận chiến, né đòn, không chiến (`Phong Thăng`), kết giới phòng thủ (`Thất Tinh Kết Giới`) và hệ thống niệm phép gõ chuỗi RUNE (`CastChallenge`). Thắng Boss để mở khóa phép thuật và trang bị mới.
2. **Sandbox (Phòng tập & Thử nghiệm)**: Tự do triệu hồi Boss/bia tập, tùy chỉnh giai đoạn Boss, chuyển đổi chủ đề đấu trường, mở khóa nhanh phép và trang bị để thử nghiệm combo & cơ chế mới.

### Các quyết định kỹ thuật đã chốt với người dùng
- **Âm thanh**: Tiếp tục tổng hợp bằng code (`AudioStreamWAV` procedural) nối tiếp mẫu của `ChallengeAudio` và `FlightAudio` (không phụ thuộc file âm thanh ngoài).
- **Nhân vật, Boss & Khung xương**: Được phép mở rộng khung xương và sử dụng model `.glb` ngoài phù hợp (khi nâng cấp nhân vật, boss, vũ khí ở các giai đoạn mở rộng). Tài liệu bàn giao kế thừa model `X Bot` & pose đứng thẳng từ phiên thử nghiệm Unity (Phương án A, không Ponytail): [docs/xbot_model_port_handoff.md](xbot_model_port_handoff.md).
- **Đấu trường**: Nâng cấp `ArenaBuilder` với hệ thống `ArenaTheme` (`Resource`), khởi đầu với 3 chủ đề: *Tàn tích Chạng vạng*, *Thành trì Tàn tro*, *Thánh địa Băng giá*.
- **Kiểm chứng từng giai đoạn**: Luôn chạy test headless + chụp screenshot bằng Godot Engine (local `D:\Godot_v4.7.2-stable_win64*.exe` hoặc tải bản cloud/GitHub `godotengine/godot-builds` nếu ở môi trường mới) để người dùng kiểm tra trực quan sau mỗi giai đoạn.

---

## 2. Trạng thái Hiện tại (Đã có trên `main`)

### Hệ thống đã hoàn thiện & chạy ổn định
- **Nhân vật & Di chuyển** (`scripts/player.gd`, `player_animation.gd`, `camera_rig.gd`, `ragdoll_controller.gd`, `character_variant.gd`):
  - Đi, chạy nhanh, nhảy, ngồi, ngắm, lăn né (`Q`, có i-frame + tốn thể lực), khóa mục tiêu (`Chuột giữa`); ragdoll vật lý (`RagdollController`, đã gỡ nút `R` thủ công khỏi input/UI ở Gói 1A).
  - Model `assets/characters/player.glb`: chuyển sang `X Bot` dựng từ `tools/build_player_xbot.py` (`49.112` tam giác, không Decimate, không Ponytail, nâng `MAX_TRIANGLES = 100000` trong `tests/model_anatomy_test.gd`), giữ đủ 52 xương + 6 socket chuẩn (`head`, `back`, `hand_right`, `hand_left`, `hip_right`, `hip_left`), 2 vật liệu `Mannequin`/`Joint` cho `CharacterVariant`, clip `idle` đứng thẳng (không thở trong clip) và `IdleBreathing` (`SkeletonModifier3D`, qua `IdleBreathingRig`, `1.5°` mỗi xương `Spine`/`Chest`, đặt `Animator` trước `Body` trong `player.tscn`). Boss dùng `use_legacy_rig()` giữ nguyên 54/56 xương.
- **Túi đồ & Chỉ số** (`scripts/inventory.gd`, `item_data.gd`, `scripts/loadout/loadout.gd`, `stat_modifier.gd`):
  - Lưới ba lô 6x3 + ô trang bị (đầu, lưng, tay phải/trái, hông); cộng/nhân chỉ số (`MELEE_DAMAGE`, `SPELL_DAMAGE`, `MAX_MANA`, `MANA_REGEN`).
  - Món mẫu (`data/items/`): `baton`, `hat`, `backpack`, `flashlight`.
- **Chiến đấu & Sức khỏe** (`scripts/combat/`):
  - `Health`, `Stamina`, `Mana`, `Hurtbox`, `Hitbox`, `PlayerCombat`, `LockOn`, `Respawner`.
  - Cận chiến bằng gậy có `ImpactTier` (hit-stop, rung camera, giật lùi, tia lửa `MeleeFX`, vệt chém `swing_arc.gdshader`).
- **Hệ thống Phép & Mini-game RUNE** (`scripts/spell/`, `scripts/flight/`):
  - `SpellBook` (`learn(id)` là cửa mở khóa, 7 phép chiến đấu), `SkillBar` (5 ô `1-5`: 1 Pháp Trận Xung Kích, 2 Vạn Pháp Trận, 3–5 Hỏa Ngục / Lôi Đình / Nguyệt Ảnh; Băng Ngục & Hồi Nguyên kéo-thả trong Tab Phép `T`).
  - `SpellCaster` + `CastChallenge` + `PlayerCombat` + `SkillBarHud`: phím `1-5` chọn/bỏ chọn ô phép (tô sáng ô trên HUD, khóa đánh gậy khi đang chọn phép), chuột trái giữ nạp 3 cấp (`CAST -> CHARGE`) và nhả để bắn (`Vạn Pháp Trận` & `Lôi Đình` có `ready_hold`: nhả vào `READY` chờ ngắm, bấm chuột trái lần nữa để xả). Bị đánh khi đang niệm hủy phép và tính đủ hồi chiêu `skill.cooldown`. Mini game RUNE tạm tắt mặc định bằng công tắc trong menu `Tab` (`PauseMenu`, cạnh "RUNE toàn Z"); phím `F` vẫn gõ RUNE gia cố.
  - **Ngắm chuột phải & `AimAssist`** (`scripts/combat/aim_assist.gd`, `camera_rig.gd`, `flight_aim.gd`, `flight_crosshair.gd`, `elemental_arsenal.gd`): giữ chuột phải zoom gần mượt, hiện tâm ngắm cả dưới đất và khi bay, tự hút nhẹ phép về mục tiêu nhóm `lock_target` gần tâm nhất trong nón `12.5°` (tầm `35 m`, `LockOn` chuột giữa luôn ưu tiên).
  - **Phong Thăng mới** (`player.gd`, `flight_controller.gd`, `flight_bar.gd`, `flight_fx.gd`): rời thanh phép `1-5`; bấm đôi `Space` trong `0.25 s` khi đang trên không và đủ `10` mana để bật lò xo lên không (`takeoff_speed = 9.0 m/s`, pha bật `0.25 s`), trừ mana liên tục (`4/s`, `Q` lướt `8+`, giữ `Q` tăng tốc `14->8/s`), không còn đếm giờ/gia hạn `VBG`. Đáp bằng giữ `Ctrl` chạm sàn hoặc bấm đôi `Ctrl` giữa trời. `FlightFx` sinh 4 vòng cổ ngữ xếp tầng giãn dọc trục Y như lò xo khi cất cánh và 3 vòng cổ ngữ vuông góc hướng lướt như đệm bật khi nhấn `Q` (đổi màu theo vạch nhiệt).
  - Kiến trúc tách biệt: `ElementalArsenal` (logic vùng/đạn, dọn sạch khi `ArenaDirector.reset_encounter()`, tự chiếu mục tiêu xuống sàn đấu trường khi bay), `ElementalSpellFx` (mesh/particle/shader theo signal), `ElementalCastRig` (3 pha cổ ngữ/lõi/mảnh theo từng hệ phép & cấp độ), `SoundSynth.make_elemental_sound` + `CombatAudio` qua bus `SFX`, `SpellRig` tách lớp qua `SpellRigLayers` (5 vòng chính + 1 vòng đất + 8 vệ tinh, giữ vòng rõ nét ở `0.56x` khi bay).
  - Phòng thủ phím `F` (*Thất Tinh Kết Giới*): `WardCaster`, `Barrier` (chắn cung ±70° phía trước, 1/3/7 layer hấp thụ 40/90/160), `WardRig`, gia cố RUNE 2-3 chữ.
- **Boss, Biến thể & Bia tập** (`scripts/enemy/`, `scenes/enemy/`, `data/boss/`):
  - 3 Boss cấu hình qua `BossProfile` (`data/boss/profiles/`): *Thiết Khôi* (`boss.glb`), *Băng Vệ* (`boss_frost.glb` — vương miện/gai tinh thể, clip `cast_frost`, bắn đạn băng đơn/quạt), *Thiên Khôi* (`boss_sky.glb` — mở rộng 2 xương cánh `Wing_L`/`Wing_R` trên `Chest`, clip `sky_hover`/`sky_dive`, bay lơ lửng bắn chùm đạn vàng).
  - `BossProjectile` quét đoạn `prev_pos -> next_pos` chống xuyên khiên ở tốc độ cao, truyền `self` làm `source` để `Barrier` (`F`) chặn chuẩn cung ±70°.
  - `TrainingDummy` (`scenes/enemy/training_dummy.tscn`, nhóm `lock_target`, `Hurtbox` layer 4) hiện `Label3D` DPS/Tổng sát thương, số nổi `DamageNumbers` và tự hồi máu/reset sau 3.5 s.
  - Đấu trường đá tròn dựng bằng code (`ArenaBuilder`), ánh sáng `LightingRig` (DoF, vignette, đèn báo đòn đồng bộ `glow_color`), `BossFX`, `CinematicCamera`, `SurfacePolish`.

- **Âm thanh (Milestone 1)**: `default_bus_layout.tres` (`Master` ← `SFX`, `Music`), `SoundSynth` (`AudioStreamWAV` procedural 44.1 kHz), `CombatAudio`, `BossAudio` (`AudioStreamPlayer3D`), `AmbientMusic` (crossfade 3 trạng thái `idle`/`combat`/`enraged`), `ChallengeAudio` & `FlightAudio` định tuyến qua `SFX`, thanh trượt SFX/Nhạc và bảng phím đầy đủ trong `PauseMenu`.
- **Môi trường & FX (Milestone 1)**: `ArenaTheme` (`twilight_ruins.tres`, `ember_citadel.tres`, `frost_sanctum.tres`), `ArenaBuilder` nâng cấp (`_built_root`, vòng cổ ngữ phát sáng, bậc thềm, cột gãy nghiêng, hạt khí quyển `GPUParticles3D`), `LightingRig.apply_theme`, `MeleeFX` phân tầng theo `ImpactTier`, `BossFX` (bùng tia lửa Phase 2, vòng thu hẹp + tỏa khi `defeated`), `DamageNumbers` (`Camera3D.unproject_position`).
- **Khung Boss Rush / Sandbox (Milestone 1)**: `ArenaDirector` (`Mode { SANDBOX, BOSS_RUSH }`, `MatchState { READY, FIGHTING, VICTORY, DEFEAT }`, thống kê thời gian + sát thương, `reset_encounter`, `set_boss_ai_enabled`), `MatchOverlay` (`ĐÃ HẠ GỤC` / `GỤC NGÃ`), `SandboxPanel` (`F1` Reset Boss, Ép Phase 2, AI Boss, Hồi đầy & Reset Cooldown, Mở hết phép, Đổi 3 `ArenaTheme`, Đổi `CharacterVariant`), và `scripts/dev/world_shots.gd` (`-- auto_shots`).

### Điểm còn thiếu & Lưu ý kỹ thuật
- **Vật lý 3D & Rig (Đã xong Gói 1A, 1B và 1C trên `main`)**:
  - **Gói 1A**: Bật `Jolt Physics` + `physics/common/physics_interpolation=true`, `CameraRig` đọc `get_global_transform_interpolated()` cho màn 144 Hz, tách layer `PlayerBody` (`8`) và `EnemyBody` (`32`), gỡ phím `R` ragdoll.
  - **Gói 1B**: `RagdollController` dùng khớp 6DOF chuẩn giải phẫu cho Jolt (gối/khuỷu tay không gập ngược), `linear_damp`/`angular_damp`/`friction`/`bounce`, kiểm tra vận tốc toàn bộ 16 xương, đồng bộ `CharacterVariant`, truyền xung lực theo vị trí trúng đòn, đứng dậy dùng `test_move`/shape-check né kẹt cột, đòn Boss nặng (`>= 28 dmg` / xung lực mạnh) đẩy lùi 3D có quán tính + đánh ngã ragdoll ngắn (`0.75–1.0 s`) rồi tự đứng dậy; viết lại lăn `Q` bằng clip `roll` sát đất (tinh chỉnh `build_player.py` bằng Blender 5.3) + thu gọn capsule + kiểm tra khoảng hở trên đầu; di chuyển vector phẳng 2D (`deceleration = 30.0`), nhảy (`fall_gravity_multiplier`, jump-cut, `coyote_time`, `jump_buffer`), leo bậc `0.16 m` mượt; hit-stop cục bộ qua `LocalHitStop` trên Boss/TrainingDummy/PlayerAnimation (không chạm `Engine.time_scale`, không lag input ở 144 Hz). Đạt 40/40 bài test (`EXIT=0`, gồm `mannequin_physics_test.gd`) và đã kiểm tra 5 ảnh `Forward+` (`p1b_roll`, `p1b_ragdoll`, `p1b_getup`, `p1b_steps`, `p1b_hitstop`).
  - **Gói 1C**: Bổ sung `Clavicle_L/R`, `UpperArmTwist_L/R`, `ForearmTwist_L/R` trong `tools/build_player.py` (xuất bằng Blender 5.3.0: 52 xương gồm 20 xương ngón 2 đốt, 32.008 tam giác), nâng cấp pha trọng số không gian đa vòng cho vai/áo choàng/tay/hông & khớp cầu gradient thay `0.5/0.5`, đồng bộ `anatomy.py`, `player_animation.gd`, `flight_pose_math.gd`, `ragdoll_controller.gd`, `model_anatomy_test.gd`, tách biệt `use_legacy_rig()` cho `build_boss.py`/`build_boss_variants.py` (giữ nguyên 54/56 xương). Đạt `138` script 0 lỗi, `40/40` test `EXIT=0`, và đã kiểm tra 4 ảnh cận cảnh `Forward+` (`p1c_spell_cast`, `p1c_flight_up`, `p1c_attack`, `p1c_ragdoll`).
  - **Port `X Bot` & `IdleBreathing` (Đã xong trên `feature/xbot-player-model` & gộp vào `main`)**: Tạo `tools/build_player_xbot.py` gập tay từ T-pose về rest pose xuôi tay (`4°` vai + `79°` tay), gộp `Beta_Surface`/`Beta_Joints` thành `PlayerMesh` (`49.112` tam giác, `Mannequin`/`Joint`), cập nhật clip `idle` đứng thẳng (không thở trong clip), thêm `IdleBreathing` + `IdleBreathingRig` (`1.5°` sin trên `Spine`/`Chest`, chu kỳ `4.0 s`), đặt `Animator` trước `Body` trong `player.tscn` để `AnimationTree` không ghi đè `SkeletonModifier3D`, thêm `tests/idle_breathing_test.gd` và cập nhật `docs/xbot_model_port_handoff.md`. Đạt `141` script 0 lỗi, `41/41` test `EXIT=0`, và đã duyệt ảnh `Forward+` 3 góc (`m2_idle_front`, `m2_idle_back`, `m2_idle_left`).
  - **Đợt A — Điều khiển phép giữ-ngắm & Phong Thăng mới (Đã xong & gộp vào `main`, `710f738`)**: Phím `1–5` chọn/bỏ chọn phép + chuột trái giữ nạp 3 cấp (`ready_hold` cho Vạn Pháp Trận & Lôi Đình), công tắc tắt RUNE mặc định trong menu `Tab`, ngắm chuột phải zoom gần + tâm ngắm + `AimAssist` nón `12.5°`, Phong Thăng rời thanh phép (bấm đôi `Space` bật lò xo 4 vòng cổ ngữ, `Q` lướt đệm bật 3 vòng cổ ngữ, bấm đôi `Ctrl` hủy bay giữa trời, bay trừ mana liên tục). Đạt `144` script 0 lỗi, `43/43` test headless `EXIT=0`, đã duyệt 4 ảnh `Forward+`.
  - **Đợt B — Hình ảnh 3 pha, Cổ ngữ & Tối ưu không chiến (Đã xong trên `feature/spell-visuals`, chờ lệnh gộp vào `main`)**: Sắc nét lại texture cổ ngữ trong `tools/make_spell_art.py` (thêm `ring_seal.png`, hỗ trợ fallback thuần NumPy ngoài PIL) và tinh chỉnh `spell_circle.gdshader` / `barrage_circle.gdshader` / `spell_beam.gdshader` giảm lóa trắng khi xếp chồng; mở rộng `SpellRig` + `SpellRigLayers` lên 5 vòng chính đồng trục (mở tầng 4, 5 theo cấp 2, 3) + 1 vòng mặt đất + 8 vệ tinh, giữ vòng rõ nét (`0.56x`) không che tâm ngắm khi bay kết hợp `AirCastRig` và tăng `AIR_CAST_MIN_SPEED = 4.8`; làm lại `BarrageRig` (bỏ vòng lớn sau lưng, giữ 2 vòng ngực nhỏ `[0.42, 0.72]` + đàn 8/16/28 mặt phẳng xếp theo xoắn góc vàng Fibonacci 360° phủ đủ 4 phía trước/sau/2 bên và hòa trộn 50% hướng nhẹ về Boss qua `SpellCaster._barrage_target`, bổ sung vòng mượt khi lên cấp không reset `_age`/không khựng, tia `CylinderMesh` + `spell_beam.gdshader`); thêm `ElementalCastRig` (3 pha & tạo hình riêng cho 5 hệ phép) và chiếu mục tiêu nguyên tố `NOVA`/`SIPHON`/`STRIKE`/`PRISON` xuống sàn khi đang bay. Đạt `147` script 0 lỗi, audio bus `0` lỗi, `44/44` test headless `EXIT=0` (thêm `tests/spell_visuals_test.gd`), đã duyệt ảnh `Forward+` (`dot_b_beam_lv3`, `dot_b_barrage_hold`, `dot_b_barrage_fire`, `dot_b_elemental_cast`, `dot_b_air_cast`, `dot_b_fib_rear_boss`, `dot_b_fib_side_360`, `dot_b_fib_air_hold`). Kế tiếp: **Đợt C (Phòng thủ)** hoặc **Gói 2**.
- **Title Screen & Lưu tiến trình**: Chưa có Title Screen 3D và `SaveManager` (thuộc Milestone 3-4).
- **Nội dung mở rộng**: Đã có 3 Boss + `TrainingDummy` (Đợt 2A) và 8 phép thuật (Đợt 2B); mới có 1 vũ khí (`baton`), sẽ mở rộng thêm vũ khí & cơ chế mở khóa qua Boss Rush ở Milestone 3.
- **Bộ Skill đã cài (`.agents/skills/`)**: 20 skill từ `DietrichGebert/ponytail` (`ponytail`, `ponytail-review`) và `gamedev-skills/awesome-gamedev-agent-skills` (nhóm Godot 4.7 3D/Physics/Audio/Shaders/Animation/Testing và các discipline Game Feel, Camera, Physics Tuning, Audio Design, Asset 3D), kèm `.agents/.gdignore`.

---

## 3. Lộ trình Mục tiêu (4 Milestones)

Thứ tự ưu tiên: **Hình ảnh/Môi trường/Âm thanh (M1) → Mở rộng Chiến đấu (M2) → Tiến trình & Phần thưởng (M3) → Vòng lặp hoàn chỉnh (M4)**.

| Milestone | Mục tiêu chính | Trạng thái |
| :--- | :--- | :--- |
| **Milestone 1** | **Âm thanh toàn diện** (`default_bus_layout.tres`, `SoundSynth`, `CombatAudio`, `BossAudio`, `AmbientMusic`, chỉnh volume `PauseMenu`) + **Nâng cấp Môi trường** (`ArenaTheme` x3, vòng cổ ngữ, hạt khí quyển) + **FX & Damage Numbers** + **Khung Boss Rush / Sandbox** (`ArenaDirector`, `SandboxPanel`, `MatchOverlay`) + **Script chụp screenshot tự động** (chi tiết: [milestone_1_plan.md](milestone_1_plan.md)) | **Đã xong & gộp vào `main`** — Đã kiểm thử headless (`sound_synth_test`, `arena_theme_test`, `arena_director_test`, `visual_materials_test`, `check_scripts_compile`, `check_audio_buses`) & duyệt 7 ảnh Forward+ qua `world_shots.gd` |
| **Milestone 2** | **Đợt 2A** (`feature/m2-bosses`): `BossProfile` + 2 Boss mới sinh `.glb` & clip riêng bằng Blender 5.3 (*Băng Vệ* bắn đạn băng, *Thiên Khôi* mở rộng xương cánh không chiến) + `BossProjectile` + `TrainingDummy` DPS Sandbox (chi tiết: [milestone_2a_plan.md](milestone_2a_plan.md))<br>**Đợt 2B** (`feature/m2-arsenal`): 5 phép thuật mới (*Hỏa Ngục Bùng Nổ*, *Lôi Đình Giáng Thế*, *Nguyệt Ảnh Kiếm Khí*, *Băng Ngục Trói Chân*, *Trận Pháp Hồi Nguyên*) + `ElementalArsenal` + `ElementalSpellFx` + âm thanh `SoundSynth` (chi tiết: [milestone_2b_plan.md](milestone_2b_plan.md)) | **Đã xong trọn bộ & gộp vào `main`** (`a5bddc8` Đợt 2A, `feature/flight-camera-depth` `9f5c094`, và Đợt 2B) — pass toàn bộ test & duyệt ảnh Forward+ |
| **Nâng cấp Lõi Vật lý, Rig & Đấu Phép Tương tác** | **Gói 1A** (`feature/p1a-physics-core`): `Jolt Physics`, `physics_interpolation`, `CameraRig` nội suy 144 Hz, tách layer `Player`/`Boss`, gỡ phím `R`, sửa toàn bộ `39/39` test<br>**Gói 1B** (`feature/p1b-mannequin-movement`): Ragdoll giới hạn khớp 6DOF/damping + đánh ngã khi ăn đòn Boss nặng, viết lại Roll `Q` dùng clip + co capsule, tách `deceleration`/Vector2 move + nhảy/coyote/jump buffer + leo bậc `0.16 m`, hit-stop cục bộ `LocalHitStop` không lag input, `mannequin_physics_test.gd`<br>**Gói 1C** (`feature/p1c-player-rig`): `Clavicle_L/R`, `UpperArmTwist_L/R`, `ForearmTwist_L/R`, 20 xương ngón (52 xương, 32.008 tam giác), skinning đa vòng mượt + tách `use_legacy_rig()` cho Boss, đồng bộ `FlightPoseMath`/`PlayerAnimation`/`RagdollController`/`model_anatomy_test.gd`<br>**Gói 2** (*Small Magic x Grimoire Showdown*): Đấu trường phá hủy, `F` Parry/Chém đạn, Hố Đen, `BossPoise` & 3 Phản ứng Nguyên tố | **Gói 1A, 1B & 1C đã xong & gộp vào `main`** (`40/40` test `EXIT=0`, đã duyệt ảnh Forward+) — Kế tiếp: **Gói 2** |
| **Milestone 3** | **Tiến trình & Phần thưởng**: Mở khóa phép qua `SpellBook.learn()`, rơi trang bị `StatModifier` khi hạ Boss, `SaveManager` (lưu JSON phép, đồ, kỷ lục, cài đặt) | *Sau khi hoàn tất nâng cấp Vật lý & Đấu Phép* |
| **Milestone 4** | **Hoàn thiện Vòng lặp Game**: Title Screen 3D, màn Tùy biến nhân vật (`CharacterVariant`), Chiến dịch Boss Rush nối tiếp các đấu trường | Chưa bắt đầu |

---

## 4. Lệnh Kiểm tra & Chụp Screenshot (Tham chiếu nhanh)

- **Godot trên máy hiện tại**: `D:\Godot_v4.7.2-stable_win64_console.exe` (hoặc `D:\Godot_v4.7.2-stable_win64.exe`).
- **Blender trên máy hiện tại**: `C:\Program Files\Blender Foundation\Blender 5.3\blender.exe` (đã xác nhận bản `5.3.0`, chạy được lệnh nền `-b --python <script> -- <output.glb>`).
  ```powershell
  & 'C:\Program Files\Blender Foundation\Blender 5.3\blender.exe' -b --python tools/build_boss.py -- assets/characters/boss.glb
  ```
- **Import & chạy test**:
  ```powershell
  D:\Godot_v4.7.2-stable_win64_console.exe --headless --path . --import
  D:\Godot_v4.7.2-stable_win64_console.exe --headless --path . --fixed-fps 60 -s tests/boss_attack_test.gd
  ```
- **Tải Godot trên môi trường cloud (khi không có sẵn binary)**:
  Tải bản Godot 4.7 stable từ `https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable/` vào thư mục tạm ngoài git (không commit binary).
- **Chụp screenshot kiểm tra cảnh**:
  ```powershell
  $env:SHOT="C:\Users\PC\.gemini\antigravity\brain\<conversation-id>\scratch"
  D:\Godot_v4.7.2-stable_win64_console.exe --path . scenes/world.tscn -- auto_shots
  ```
