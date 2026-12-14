# Kế hoạch Kỹ thuật Milestone 1 — Redliner (Âm thanh, Môi trường, FX & Khung Boss Rush/Sandbox)

> Tài liệu này là bản đặc tả đã chốt cho **Milestone 1**, triển khai trên nhánh `feature/m1-audio-world`.
> Tuân thủ [GEMINI.md](../GEMINI.md) ("call down, signal up", FX/Audio chỉ nghe signal, hằng số có tên, file `< 800` dòng, không phá vỡ [interfaces.md](interfaces.md)).

## 1. Các quyết định đã chốt
- **Âm thanh**: Sinh bằng code (`AudioStreamWAV` 16-bit mono 44.1 kHz) nối tiếp mẫu `ChallengeAudio` và `FlightAudio`, định tuyến qua Audio Bus `Master` -> `SFX` / `Music`.
- **Môi trường**: Nâng cấp `ArenaBuilder` với `ArenaTheme` (`Resource`), khởi đầu 3 chủ đề: *Tàn tích Chạng vạng*, *Thành trì Tàn tro*, *Thánh địa Băng giá*.
- **Skill áp dụng**: `godot-audio`, `audio-design`, `godot-3d-essentials`, `game-feel`, `godot-ui-control`, `godot-gdscript`, `godot-gdscript-headless-testing`, `ponytail`.

---

## 2. Chi tiết các Hạng mục

### A. Hệ thống Âm thanh & Audio Bus (`default_bus_layout.tres`, `scripts/audio/`, `scripts/ui/pause_menu.gd`)
1. `[NEW] default_bus_layout.tres` (khai báo trong `project.godot` -> `[audio] buses/default_bus_layout="res://default_bus_layout.tres"`):
   - Bus `Master` (index 0), `SFX` (index 1, gửi tới `Master`), `Music` (index 2, gửi tới `Master`).
   - Kiểm chứng bằng `check_audio_buses.gd` -> `unknown bus references: 0`.
2. `[NEW] scripts/audio/sound_synth.gd` (`class_name SoundSynth extends RefCounted`):
   - Hàm tĩnh tạo `AudioStreamWAV`:
     - `make_swing_whoosh()` — vung gậy.
     - `make_impact(tier: int)` — trúng đòn theo `ImpactTier.Level` (`LIGHT / MEDIUM / HEAVY`).
     - `make_roll_whoosh()`, `make_land_thud()` — lăn né, tiếp đất.
     - `make_spell_charge()`, `make_spell_beam()`, `make_barrage_bolt()` — tụ phép, bắn tia, đạn `BarrageRig`.
     - `make_ward_sound(kind: StringName)` — `&"raise"`, `&"upgrade"`, `&"absorb"`, `&"break"`.
     - `make_boss_roar()`, `make_boss_slam()` — gầm Phase 2, đập đất.
     - `make_ambient_loop(mode: StringName)` — loop hòa âm crossfade đầu-đuôi (`&"idle"`, `&"combat"`, `&"enraged"`).
3. `[NEW] scripts/audio/combat_audio.gd` (gắn trong `scenes/player/player.tscn`, bus `&"SFX"`):
   - Chỉ nghe signal: `PlayerCombat.attacked`, `Hitbox.hit_landed`, `SpellHitbox.hit_landed`, `Player.rolled`, `Player.landed`, `SpellCaster.phase_changed`, `SpellCaster.released`, `BarrageRig.bolt_hit`, `Barrier.raised`, `Barrier.upgraded`, `Barrier.hit_absorbed`, `Barrier.broken`.
   - Dùng `pitch_scale` dao động nhẹ (`0.93..1.07`) để tránh lặp đơn điệu.
4. `[NEW] scripts/audio/boss_audio.gd` (gắn trong `scenes/world.tscn`, dùng `AudioStreamPlayer3D`, bus `&"SFX"`):
   - Chỉ nghe signal: `Boss.phase_changed`, `Boss.ground_impact`, `Boss.defeated`, `Boss/Health.damaged`.
5. `[NEW] scripts/audio/ambient_music.gd` (gắn trong `scenes/world.tscn`, bus `&"Music"`):
   - Crossfade mượt bằng `Tween` giữa 3 trạng thái: chờ (`Idle`), giao chiến (`Boss.engaged`), Phase 2 (`Boss.phase_changed(2)`), trở về `Idle` khi `Boss.defeated` hoặc `Boss.disengaged`.
6. `[MODIFY] scripts/ui/pause_menu.gd`:
   - Thêm 2 thanh trượt **Âm lượng SFX** và **Âm lượng Nhạc** điều khiển `AudioServer.set_bus_volume_linear`.
   - Cập nhật bảng phím `KEYS` đầy đủ (`Chuột trái`, `Chuột giữa`, `Q`, `F`, `1-5`, `F1` Sandbox).

### B. Nâng cấp Môi trường & Đấu trường (`scripts/world/`, `data/world/`, `scenes/world.tscn`)
1. `[NEW] scripts/world/arena_theme.gd` (`class_name ArenaTheme extends Resource`):
   - Các `@export`: `display_name`, `floor_color`, `stone_color`, `rune_glow_color`, `torch_color`, `sky_top_color`, `sky_horizon_color`, `sun_color`, `sun_energy`, `fog_color`, `fog_density`, `ambient_particle_color`.
2. `[NEW] data/world/twilight_ruins.tres`, `ember_citadel.tres`, `frost_sanctum.tres`:
   - 3 bộ màu & ánh sáng tương ứng 3 chủ đề đấu trường.
3. `[MODIFY] scripts/world/arena_builder.gd`:
   - Thêm `@export var theme: ArenaTheme` và `apply_theme(new_theme: ArenaTheme) -> void` (gom toàn bộ node sinh ra vào một node gốc `_built_root` để dựng lại sạch sẽ không rò rỉ node).
   - Bổ sung: vòng cổ ngữ phát sáng nhẹ quanh rìa sàn, bậc thềm/cột gãy nghiêng, và hệ thống hạt khí quyển (`GPUParticles3D`) toàn sân.
4. `[MODIFY] scripts/fx/lighting_rig.gd`:
   - Thêm `apply_theme(theme: ArenaTheme) -> void` đồng bộ `WorldEnvironment` (sky, fog) và `DirectionalLight3D` (`Sun`).

### C. Nâng cấp FX & Phản hồi Chiến đấu (`scripts/fx/`, `scripts/ui/`)
1. `[MODIFY] scripts/fx/melee_fx.gd`:
   - Phân tầng số tia lửa, cỡ vệt chém và màu sắc dựa theo `ImpactTier` (cần kiểm tra cách đọc sát thương sạch mà không phá `Hitbox.hit_landed(hurtbox)` — ví dụ đọc `source` hoặc `hitbox.damage`).
2. `[MODIFY] scripts/fx/boss_fx.gd`:
   - Bổ sung tia lửa/chớp khi chuyển Phase 2 (lúc rớt giáp vai), tăng mức tàn lửa Phase 2, và vòng sáng thu hẹp + bùng hạt khi `defeated`.
3. `[NEW] scripts/ui/damage_numbers.gd`:
   - Nghe `Boss/Health.damaged(amount, source)` (và có thể đọc thêm trạng thái punish/phép), dùng `Camera3D.unproject_position()` vẽ số sát thương nổi ngắn rồi mờ dần.
4. `[MODIFY] scripts/character_variant.gd`:
   - Cho phép xem & xoay nhanh màu phe (`cycle_team`) và dáng người (`cycle_build`) phục vụ Sandbox.

### D. Khung Nền Boss Rush & Sandbox (`scripts/game/`, `scripts/ui/`)
1. `[NEW] scripts/game/arena_director.gd`:
   - Quản lý chế độ `Mode { SANDBOX, BOSS_RUSH }` và trạng thái `MatchState { READY, FIGHTING, VICTORY, DEFEAT }`.
   - Đếm thời gian trận từ `Boss.engaged` đến `Boss.defeated` / `Player/Health.died`, thống kê sát thương gây ra.
   - `reset_encounter()`: đưa Player về vị trí gốc (hồi đầy máu/mana/stamina, reset cooldown), khôi phục hoặc spawn lại Boss sạch về vị trí gốc.
   - `set_boss_ai_enabled(enabled: bool)`: đóng băng/mở AI Boss trong Sandbox.
2. `[NEW] scripts/ui/match_overlay.gd`:
   - Màn hình kết thúc (`ĐÃ HẠ GỤC` / `GỤC NGÃ`), hiển thị thời gian + sát thương, nút `Đấu lại` và `Chuyển Sandbox`.
3. `[NEW] scripts/ui/sandbox_panel.gd`:
   - Phím `F1` (khai báo action `sandbox` trong `project.godot` hoặc xử lý sạch trong `SandboxPanel`): Reset Boss, Ép Phase 2, Bật/Tắt AI Boss, Hồi đầy Player + Reset Cooldown, Mở hết phép `SpellBook`, Đổi 3 `ArenaTheme`, Đổi `CharacterVariant`.

### E. Kiểm thử & Chụp Screenshot Giai đoạn
1. `[NEW] tests/sound_synth_test.gd`, `tests/arena_theme_test.gd`, `tests/arena_director_test.gd` (đều thoát mã `0`).
2. `[NEW] scripts/dev/world_shots.gd` (chạy `scenes/world.tscn -- auto_shots` với biến môi trường `SHOT=<dir>`): tự động chụp các góc nhìn 3 `ArenaTheme`, trạng thái Boss Phase 2, bảng Sandbox `F1`, và màn hình Chiến thắng để người dùng check trực quan.
