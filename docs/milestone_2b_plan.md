# Kế hoạch Kỹ thuật Milestone 2B — Mở rộng 5 Phép Thuật Mới

> Tài liệu đặc tả do Architect/Reviewer lập cho **Milestone 2B**, triển khai trên nhánh `feature/m2-arsenal` (tạo từ `main`).
> Tuân thủ [GEMINI.md](../GEMINI.md), [interfaces.md](interfaces.md) và dùng phong cách tối giản của `ponytail`.

## 1. Phạm vi & Quyết định Đã chốt
- **Tập trung 100% vào phép thuật** (không thêm vũ khí mới ở đợt này).
- Bổ sung **5 phép mới** thuộc 5 vai trò chiến thuật khác nhau, nâng tổng số phép trong `SpellBook.catalog` lên **8 phép**:
  1. `fire_nova.tres` — **Hỏa Ngục Bùng Nổ** (Tầng 2, `"BVXC"`, Lửa AOE + đốt sàn)
  2. `thunder_strike.tres` — **Lôi Đình Giáng Thế** (Tầng 3, `"GCBVZX"`, `ready_hold`, Sét giáng điểm từ trời + tia phụ)
  3. `crescent_slash.tres` — **Nguyệt Ảnh Kiếm Khí** (Tầng 1, `"ZXC"`, kiếm khí bay cơ động)
  4. `frost_prison.tres` — **Băng Ngục Trói Chân** (Tầng 2, `"CXBVZ"`, trụ băng nổ + làm chậm Boss)
  5. `spirit_siphon.tres` — **Trận Pháp Hồi Nguyên** (Tầng 2, `"VBCZ"`, vòng trận pháp hồi HP/Thể lực + rút máu địch)
- **Mở khóa ở M2B**: Đưa cả 5 phép mới vào `SpellBook.catalog` và `starting_known` để test ngay (5 ô `1-5` mặc định: `arcane_barrage`, `arcane_barrage_grand`, `wind_ascend`, `fire_nova`, `thunder_strike`; 3 phép còn lại kéo-thả từ Tab **Phép** trong túi đồ `T`). Sang Milestone 3 sẽ thu gọn `starting_known` để mở dần qua Boss Rush.
- **Skill cần đọc trước khi code**: `godot-resources`, `godot-physics`, `godot-3d-essentials`, `game-feel`, `godot-audio`, `godot-shaders`, `godot-gdscript`, `godot-gdscript-headless-testing`, `ponytail`.

---

## 2. Thiết kế Kỹ thuật Chi tiết

### A. Mở rộng Dữ liệu Phép (`scripts/spell/spell_skill.gd`)
- Giữ nguyên `BEAM = 0`, `SELF_BUFF = 1`, `BARRAGE = 2`; thêm ở cuối `enum EffectKind`:
  ```gdscript
  enum EffectKind { BEAM, SELF_BUFF, BARRAGE, NOVA, STRIKE, SLASH, PRISON, SIPHON }
  ```
- Thêm `@export var effect_duration_levels: PackedFloat32Array = PackedFloat32Array()` (và helper `duration_for(level: int) -> float`) để cấu hình thời gian đốt/làm chậm/tồn tại trận pháp theo cấp; mặc định rỗng để tương thích ngược 100% các `.tres` cũ.
- Tái sử dụng các mảng sẵn có:
  - `damage_levels`: sát thương chính theo cấp 1/2/3.
  - `beam_length_levels`: bán kính AOE (với `NOVA`, `PRISON`, `SIPHON`) hoặc tầm bay (với `SLASH`, `STRIKE`).
  - `beam_width_levels`: độ rộng lưỡi kiếm (`SLASH`) hoặc bán kính cột sét (`STRIKE`).
  - `knockback_levels`: lực đẩy lùi.
- Cập nhật mục ghi chú `EffectKind` mới vào `docs/interfaces.md`.

### B. Tách Logic & Hiệu ứng Khỏi `SpellRig` (`scripts/spell/`)
> **Quan trọng**: `scripts/spell/spell_rig.gd` hiện đã 675 dòng — tuyệt đối không nhồi logic phép mới vào `SpellRig`. Chỉ thêm điều kiện coi `NOVA, STRIKE, SLASH, PRISON, SIPHON` là dạng không dựng đường hầm tia trong `SpellRig._on_phase_changed` (hoặc bỏ qua lúc `RELEASE` như `BARRAGE`).

1. **`[NEW]` `scripts/spell/elemental_arsenal.gd` (`class_name ElementalArsenal extends Node`)**:
   - Đóng vai trò bộ thực thi cho 5 `EffectKind` mới (tương tự `BarrageRig` nhưng tách gọn phần gameplay + đạn/vùng nổ).
   - Export: `player: Node3D`, `body: Node3D`, `lock_on: LockOn`, `loadout: Loadout`, `health: Health`, `stamina: Stamina`.
   - Signal:
     - `signal elemental_triggered(kind: int, level: int, origin: Vector3, target_pos: Vector3, skill: SpellSkill)` (dùng để `ElementalSpellFx` và `CombatAudio` lắng nghe — tuân thủ 100% "call down, signal up").
   - Hàm công khai `execute(skill: SpellSkill, level: int, aim_yaw: float, aim_pitch: float) -> void` và `clear_active() -> void` (gọi khi `ArenaDirector.reset_encounter()` xóa các vùng cháy/trận pháp còn sót!).
   - Chi tiết xử lý từng phép (mọi sát thương đều qua `Loadout.stat(StatModifier.Stat.SPELL_DAMAGE, base)`):
     - **`NOVA` (*Hỏa Ngục Bùng Nổ*)**:
       - Quét `Hurtbox` layer `4` trong hình cầu bán kính `5.5 / 7.5 / 9.5 m` tại tâm nhân vật (`PhysicsShapeQueryParameters3D`), gây `45 / 85 / 140` sát thương và đẩy lùi `10 / 14 / 18` hướng ra ngoài tâm.
       - Tạo vùng cháy mặt đất bán kính tương ứng tồn tại `3.0 s`, mỗi `0.5 s` gây `6 / 9 / 12` sát thương đốt (nhân `SPELL_DAMAGE`).
     - **`STRIKE` (*Lôi Đình Giáng Thế*)**:
       - Tâm giáng sét: vị trí `LockOn.target` (chiếu xuống điểm mục tiêu; giữ nguyên cao độ `y` nếu Boss đang bay!) hoặc `12 m` phía trước theo hướng ngắm (`aim_yaw`, `aim_pitch`).
       - Đánh cột chính bán kính `2.4 / 3.0 / 3.6 m`, sát thương `65 / 105 / 165`.
       - Cấp 2 sinh thêm `2` tia phụ sau `0.15 s` quanh tâm (bán kính lệch `3.5 m`, sát thương `35`, bán kính đánh `2.0 m`); cấp 3 sinh thêm `4` tia phụ.
     - **`SLASH` (*Nguyệt Ảnh Kiếm Khí*)**:
       - Phóng `SlashWave` (`Area3D` hoặc node quét ray/hộp `prev -> next` theo hướng `aim_yaw`/`aim_pitch`, tốc độ `18 m/s`, tầm `18 m`, rộng `2.8 / 3.8 / 4.8 m`, sát thương `28 / 50 / 80`, đánh mỗi `Hurtbox` tối đa 1 lần/lưỡi).
       - Cấp 3 phóng 2 lưỡi kiếm khí chéo góc (`-18°` và `+18°` roll) cách nhau `0.08 s`.
     - **`PRISON` (*Băng Ngục Trói Chân*)**:
       - Tâm tại `LockOn.target` hoặc `8 m` phía trước, bán kính `3.5 / 4.5 / 5.5 m`: gây `35 / 65 / 100` sát thương lên `Hurtbox` layer 4.
       - Nếu collider thuộc `Boss` (có `apply_chill(multiplier, duration)`): làm chậm Boss còn `0.65x` tốc độ chạy và `_time_scale` trong `3.0 / 4.5 / 6.0 s`.
     - **`SIPHON` (*Trận Pháp Hồi Nguyên*)**:
       - Đặt trận pháp bán kính `4.5 m` tại vị trí người chơi lúc xả, tồn tại `4.0 / 5.0 / 6.0 s`.
       - Mỗi `0.5 s`: nếu người chơi ở trong khoảng cách ngang `<= 4.5 m` so với tâm vòng, gọi `health.heal(2.5 / 4.0 / 6.0)` (+5/+8/+12 HP/s) và phục hồi thêm thể lực (`stamina.restore(...)`); đồng thời mọi `Hurtbox` layer 4 nằm trong vòng chịu `4 / 6 / 8` sát thương mỗi `0.5 s`.

2. **`[NEW]` `scripts/spell/elemental_spell_fx.gd` (`class_name ElementalSpellFx extends Node3D`)**:
   - Chỉ nghe `ElementalArsenal.elemental_triggered` (và `SpellCaster.phase_changed` để hiện dấu ấn định vị sét lúc `READY` cho `STRIKE` hoặc vòng tụ lửa nhẹ cho `NOVA`).
   - Dựng hình bằng Mesh + `StandardMaterial3D` additive + `GPUParticles3D` theo màu `skill.color_main / color_accent`:
     - `NOVA`: Quả cầu lửa nở nhanh + vòng sóng nhiệt mặt đất + vòng lửa đốt nhấp nháy + hạt tàn lửa.
     - `STRIKE`: Cột sét zíc-zắc dựng từ `y + 22 m` xuống điểm nổ + vòng điện mặt đất + chớp sáng `OmniLight3D` ngắn.
     - `SLASH`: Lưỡi liềm phát sáng (cong/thoi dẹt xoay nghiêng, cấp 3 tạo 2 lưỡi chéo chữ X) bay theo `velocity`.
     - `PRISON`: `4 / 6 / 8` trụ tinh thể băng (`CylinderMesh` 6 cạnh nhọn) trồi lên quanh tâm rồi vỡ tan + lớp phủ lam lạnh nhẹ trên Boss khi bị `chill`.
     - `SIPHON`: Vòng cổ ngữ vàng-ngọc nằm sát đất xoay chậm + cột hạt ánh sáng bay lên trong `4 / 5 / 6 s`.

3. **`[MODIFY]` `scripts/spell/spell_caster.gd`**:
   - Thêm `@export var elemental: ElementalArsenal` (nối với `ElementalArsenal` trong `player.tscn`).
   - Trong `_fire(skill)`: nếu `skill.effect_kind >= SpellSkill.EffectKind.NOVA`, cập nhật `_update_aim()`, xoay `body.rotation.y = yaw`, gọi `elemental.execute(skill, level, yaw, aim_pitch)`, phát `shake_requested` phù hợp và return (không bật `beam_hitbox` của `BEAM`).
   - Lưu ý **khung cảnh `SpellCaster.released` / `SpellRig`**: Khi đang `CHALLENGE` / `READY` của 5 phép mới, `SpellCaster` vẫn chạy `CastChallenge` như thường (lưu ý `ChallengeHud` tự lấy `active_skill.color_main` nên chữ RUNE tự đổi màu Lửa/Sét/Băng/Vàng ngọc!).

4. **`[MODIFY]` `scripts/enemy/boss.gd`, `scripts/combat/stamina.gd`, `scripts/game/arena_director.gd`**:
   - `boss.gd`: Thêm `apply_chill(multiplier: float, duration: float) -> void` (giảm tốc chạy & `_time_scale`, tự hết sau `duration` hoặc khi `apply_profile` / `DEAD`), kèm `chill_changed(active: bool)` nếu FX muốn phủ sương băng.
   - `stamina.gd`: Thêm `restore(amount: float) -> void` (cộng tối đa `max_stamina`, phát `changed`, không đụng `try_use`/`drain`).
   - `arena_director.gd`: Khi `reset_encounter()`, gọi `elemental.clear_active()` và `heal_player_and_reset_cooldowns()` để dọn sạch vòng cháy/trận pháp còn sót.

---

### C. Dữ liệu 5 Phép (`data/skills/`) & Âm thanh (`scripts/audio/`)
1. **5 file `.tres` mới trong `data/skills/`**:
   - `fire_nova.tres`: `id = &"fire_nova"`, `tier = 2`, `effect_kind = 3`, `sequence = "BVXC"`, `mana_cost = 35`, `cooldown = 7.0`, `damage_levels = [45, 85, 140]`, `beam_length_levels = [5.5, 7.5, 9.5]`, `knockback_levels = [10, 14, 18]`, `effect_duration_levels = [3.0, 3.0, 3.0]`, màu cam lửa.
   - `thunder_strike.tres`: `id = &"thunder_strike"`, `tier = 3`, `effect_kind = 4`, `sequence = "GCBVZX"`, `ready_hold = true`, `mana_cost = 50`, `cooldown = 10.0`, `damage_levels = [65, 105, 165]`, `beam_width_levels = [2.4, 3.0, 3.6]`, màu tím-xanh sét.
   - `crescent_slash.tres`: `id = &"crescent_slash"`, `tier = 1`, `effect_kind = 5`, `sequence = "ZXC"`, `mana_cost = 12`, `cooldown = 1.8`, `charge_move_speed = 3.5`, `damage_levels = [28, 50, 80]`, `beam_length_levels = [18, 18, 18]`, `beam_width_levels = [2.8, 3.8, 4.8]`, màu trắng-lam nguyệt ảnh.
   - `frost_prison.tres`: `id = &"frost_prison"`, `tier = 2`, `effect_kind = 6`, `sequence = "CXBVZ"`, `mana_cost = 30`, `cooldown = 10.0`, `damage_levels = [35, 65, 100]`, `beam_length_levels = [3.5, 4.5, 5.5]`, `effect_duration_levels = [3.0, 4.5, 6.0]`, màu xanh băng.
   - `spirit_siphon.tres`: `id = &"spirit_siphon"`, `tier = 2`, `effect_kind = 7`, `sequence = "VBCZ"`, `mana_cost = 40`, `cooldown = 16.0`, `damage_levels = [4, 6, 8]` (tick DPS), `beam_length_levels = [4.5, 4.5, 4.5]`, `effect_duration_levels = [4.0, 5.0, 6.0]`, màu vàng ngọc.
2. **Âm thanh (`sound_synth.gd`, `combat_audio.gd`)**:
   - Sinh tiếng nổ lửa (`NOVA`), sét đánh (`STRIKE`), vệt kiếm khí (`SLASH`), băng trồi vỡ (`PRISON`), chuông hồi nguyên (`SIPHON`) qua bus `SFX` bằng `SoundSynth` + `CombatAudio`.
3. **Nối vào `scenes/player/player.tscn`**:
   - Thêm node `ElementalArsenal` và `ElementalSpellFx`, gán cả 8 phép vào `SpellBook.catalog` và `starting_known`.

---

## 3. Kế hoạch Kiểm thử & Chụp Screenshot
1. **`[NEW]` `tests/elemental_spells_test.gd`** (exit `0`, sạch `ObjectDB`):
   - Kiểm tra `RuneSequence.catalog_errors(catalog)` trả về rỗng cho toàn bộ **8 phép** (không trùng chuỗi, hợp lệ ký tự/độ dài).
   - Kiểm tra `NOVA` (gây sát thương AOE + burn tick), `STRIKE` (chọn mục tiêu `LockOn` + giáng sét cấp 1/2/3), `SLASH` (bay trúng `Hurtbox`, cấp 3 bắn 2 lưỡi), `PRISON` (gây sát thương + làm chậm `Boss.apply_chill`), `SIPHON` (hồi HP/thể lực cho người chơi trong vùng + rút máu địch), và đảm bảo `ArenaDirector.reset_encounter()` dọn sạch hiệu ứng đang chạy.
   - Chạy lại: `check_scripts_compile.gd`, `check_audio_buses.gd`, `spell_book_test.gd`, `skill_bar_test.gd`, `skill_bar_hud_test.gd`, `rune_sequence_test.gd`, `spell_caster_challenge_test.gd`, `arena_director_test.gd`.
2. **Cập nhật `scripts/dev/world_shots.gd` (`-- auto_shots`, Forward+)**:
   - Chụp đủ ảnh các phép mới để Reviewer kiểm tra trực quan:
     - `m2b_fire_nova.png`: *Hỏa Ngục Bùng Nổ* đang nổ cầu lửa + vòng cháy dưới chân.
     - `m2b_thunder_strike.png`: *Lôi Đình Giáng Thế* cột sét giáng thẳng xuống Boss kèm tia phụ & số sát thương.
     - `m2b_crescent_slash.png`: *Nguyệt Ảnh Kiếm Khí* cấp 3 phóng 2 lưỡi kiếm khí chéo chữ X.
     - `m2b_frost_prison.png`: *Băng Ngục Trói Chân* dựng vòng trụ băng quanh Boss.
     - `m2b_spirit_siphon.png`: *Trận Pháp Hồi Nguyên* vòng cổ ngữ vàng-ngọc dưới chân.
     - `m2b_spellbook_ui.png`: Mở túi đồ (`T`) -> Tab **Phép** hiển thị đủ 8 phép và thanh 5 ô `1-5`.
