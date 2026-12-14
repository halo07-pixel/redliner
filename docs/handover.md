# Tài liệu Bàn giao Tiến độ & Mục tiêu — Redliner

> Cập nhật lần cuối: 2026-12-14 (Baseline trên `main` tại commit `c2e4759`).
> Mọi phiên làm việc mới cần đọc file này cùng `GEMINI.md` và `docs/interfaces.md`.

---

## 1. Định hướng & Tầm nhìn Dự án (Đã chốt)

**Redliner** là tựa game hành động 3D góc nhìn thứ 3 (Godot 4.7, Forward+) kết hợp **hai chế độ song song**:
1. **Boss Rush (Đấu trường chuỗi Boss)**: Chiến đấu lần lượt qua các Boss kiểu Souls-like kết hợp cận chiến, né đòn, không chiến (`Phong Thăng`), kết giới phòng thủ (`Thất Tinh Kết Giới`) và hệ thống niệm phép gõ chuỗi RUNE (`CastChallenge`). Thắng Boss để mở khóa phép thuật và trang bị mới.
2. **Sandbox (Phòng tập & Thử nghiệm)**: Tự do triệu hồi Boss/bia tập, tùy chỉnh giai đoạn Boss, chuyển đổi chủ đề đấu trường, mở khóa nhanh phép và trang bị để thử nghiệm combo & cơ chế mới.

### Các quyết định kỹ thuật đã chốt với người dùng
- **Âm thanh**: Tiếp tục tổng hợp bằng code (`AudioStreamWAV` procedural) nối tiếp mẫu của `ChallengeAudio` và `FlightAudio` (không phụ thuộc file âm thanh ngoài).
- **Nhân vật, Boss & Khung xương**: Được phép mở rộng khung xương và sử dụng model `.glb` ngoài phù hợp (khi nâng cấp nhân vật, boss, vũ khí ở các giai đoạn mở rộng).
- **Đấu trường**: Nâng cấp `ArenaBuilder` với hệ thống `ArenaTheme` (`Resource`), khởi đầu với 3 chủ đề: *Tàn tích Chạng vạng*, *Thành trì Tàn tro*, *Thánh địa Băng giá*.
- **Kiểm chứng từng giai đoạn**: Luôn chạy test headless + chụp screenshot bằng Godot Engine (local `D:\Godot_v4.7.2-stable_win64*.exe` hoặc tải bản cloud/GitHub `godotengine/godot-builds` nếu ở môi trường mới) để người dùng kiểm tra trực quan sau mỗi giai đoạn.

---

## 2. Trạng thái Hiện tại (Đã có trên `main`)

### Hệ thống đã hoàn thiện & chạy ổn định
- **Nhân vật & Di chuyển** (`scripts/player.gd`, `player_animation.gd`, `camera_rig.gd`, `ragdoll_controller.gd`, `character_variant.gd`):
  - Đi, chạy nhanh, nhảy, ngồi, ngắm, lăn né (`Q`, có i-frame + tốn thể lực), khóa mục tiêu (`Chuột giữa`), ragdoll vật lý (`R`).
  - Model `assets/characters/player.glb` dựng từ `tools/build_player.py` (54 xương, có socket `head`, `back`, `hand_right`, `hand_left`, `hip_right`, `hip_left`).
- **Túi đồ & Chỉ số** (`scripts/inventory.gd`, `item_data.gd`, `scripts/loadout/loadout.gd`, `stat_modifier.gd`):
  - Lưới ba lô 6x3 + ô trang bị (đầu, lưng, tay phải/trái, hông); cộng/nhân chỉ số (`MELEE_DAMAGE`, `SPELL_DAMAGE`, `MAX_MANA`, `MANA_REGEN`).
  - Món mẫu (`data/items/`): `baton`, `hat`, `backpack`, `flashlight`.
- **Chiến đấu & Sức khỏe** (`scripts/combat/`):
  - `Health`, `Stamina`, `Mana`, `Hurtbox`, `Hitbox`, `PlayerCombat`, `LockOn`, `Respawner`.
  - Cận chiến bằng gậy có `ImpactTier` (hit-stop, rung camera, giật lùi, tia lửa `MeleeFX`, vệt chém `swing_arc.gdshader`).
- **Hệ thống Phép & Mini-game RUNE** (`scripts/spell/`, `scripts/flight/`):
  - `SpellBook` (`learn(id)` là cửa mở khóa), `SkillBar` (5 ô `1-5`), `SpellCaster` + `CastChallenge` (gõ RUNE `Z X V B G C`, có chế độ **RUNE toàn Z** bật mặc định và tắt được trong menu `Tab`, `ChallengeAudio`, `ChallengeHud`).
  - 3 phép đã hoàn chỉnh:
    1. `arcane_barrage.tres` (*Pháp Trận Xung Kích*): tia xuyên vòng phép 3 cấp nạp (`SpellRig`).
    2. `arcane_barrage_grand.tres` (*Vạn Pháp Trận*): vòng lớn sau lưng + 8/16/28 vòng vệ tinh truy đuổi bắn tia (`BarrageRig`, `ready_hold`).
    3. `wind_ascend.tres` (*Phong Thăng*): bay trên không, lướt `Q`, giữ `Q` tăng tốc, cảm giác tốc độ (`FlightFeel`, `FlightFx`, `FlightGroundFx`, `FlightAudio`), tư thế bay procedural (`FlightPose` / `SkeletonModifier3D`), gia hạn RUNE `VBG`, và bắn phép trên không (`FlightAim`, `AirCastRig`).
  - Phòng thủ phím `F` (*Thất Tinh Kết Giới*): `WardCaster`, `Barrier` (chắn cung ±70° phía trước, 1/3/7 layer hấp thụ 40/90/160), `WardRig`, gia cố RUNE 2-3 chữ.
- **Boss & Đấu trường** (`scripts/enemy/boss.gd`, `scripts/world/arena_builder.gd`, `scripts/fx/`):
  - 1 Boss kiểu Souls (`scenes/enemy/boss.tscn`, 5 chiêu `data/boss/*.tres`, cảnh báo sàn `Telegraph`, giai đoạn 2 <50% HP rớt giáp vai `boss_pad.tscn`, đánh lúc hồi chiêu +50% sát thương).
  - Đấu trường đá tròn dựng bằng code (`ArenaBuilder`), ánh sáng `LightingRig` (DoF, vignette, đèn đỏ boss), `BossFX`, `CinematicCamera`, `SurfacePolish`.

### Điểm còn thiếu & Lưu ý kỹ thuật
- **Âm thanh**: Thiếu tiếng cận chiến, trúng đòn, tia phép, kết giới, bước chân/lăn, tiếng gầm/đập đất Boss, và nhạc nền thích ứng. Audio Bus mới chỉ có `Master` (chưa có `default_bus_layout.tres` tách `Music` / `SFX`).
- **Vật lý 3D**: `project.godot` hiện chưa khai báo `[physics]` (chạy `GodotPhysics3D` mặc định, chưa bật `Jolt Physics`). Nếu đổi sang Jolt sau này cần kiểm tra lại `ragdoll_controller.gd` (`PhysicalBone3D`) và `Hitbox`/`Hurtbox`.
- **Môi trường & FX**: Đấu trường mới có 1 chủ đề phẳng đơn giản; chưa có `ArenaTheme`, hạt khí quyển, số sát thương nổi, hiệu ứng vỡ giáp vai/hạ gục Boss hoàn chỉnh.
- **Vòng lặp Game**: Chưa có `ArenaDirector` quản lý thắng/thua/reset trận nhanh, chưa có bảng `Sandbox`, chưa có Title Screen, chưa có lưu tiến trình (`SaveManager`).
- **Nội dung mở rộng**: Mới có 1 Boss, chưa có quái thường/bia tập, mới có 3 phép và 1 vũ khí (`baton`).
- **Bộ Skill đã cài (`.agents/skills/`)**: 20 skill từ `DietrichGebert/ponytail` (`ponytail`, `ponytail-review`) và `gamedev-skills/awesome-gamedev-agent-skills` (nhóm Godot 4.7 3D/Physics/Audio/Shaders/Animation/Testing và các discipline Game Feel, Camera, Physics Tuning, Audio Design, Asset 3D), kèm `.agents/.gdignore`.

---

## 3. Lộ trình Mục tiêu (4 Milestones)

Thứ tự ưu tiên: **Hình ảnh/Môi trường/Âm thanh (M1) → Mở rộng Chiến đấu (M2) → Tiến trình & Phần thưởng (M3) → Vòng lặp hoàn chỉnh (M4)**.

| Milestone | Mục tiêu chính | Trạng thái |
| :--- | :--- | :--- |
| **Milestone 1** | **Âm thanh toàn diện** (`default_bus_layout.tres`, `SoundSynth`, `CombatAudio`, `BossAudio`, `AmbientMusic`, chỉnh volume `PauseMenu`) + **Nâng cấp Môi trường** (`ArenaTheme` x3, vòng cổ ngữ, hạt khí quyển) + **FX & Damage Numbers** + **Khung Boss Rush / Sandbox** (`ArenaDirector`, `SandboxPanel`, `MatchOverlay`) + **Script chụp screenshot tự động** (chi tiết: [milestone_1_plan.md](milestone_1_plan.md)) | *Đã chốt đặc tả — Sẵn sàng triển khai trên nhánh `feature/m1-audio-world`* |
| **Milestone 2** | **Mở rộng Chiến đấu**: Thêm 2 Boss mới (Băng Vệ tầm xa & Thiên Khôi không chiến), Bia tập Sandbox, 2-3 phép mới (Lửa/Sét), vũ khí mới (Trọng Kiếm, Pháp Trượng) + mở rộng xương/model `.glb` phù hợp | Chưa bắt đầu |
| **Milestone 3** | **Tiến trình & Phần thưởng**: Mở khóa phép qua `SpellBook.learn()`, rơi trang bị `StatModifier` khi hạ Boss, `SaveManager` (lưu JSON phép, đồ, kỷ lục, cài đặt) | Chưa bắt đầu |
| **Milestone 4** | **Hoàn thiện Vòng lặp Game**: Title Screen 3D, màn Tùy biến nhân vật (`CharacterVariant`), Chiến dịch Boss Rush nối tiếp các đấu trường | Chưa bắt đầu |

---

## 4. Lệnh Kiểm tra & Chụp Screenshot (Tham chiếu nhanh)

- **Godot trên máy hiện tại**: `D:\Godot_v4.7.2-stable_win64_console.exe` (hoặc `D:\Godot_v4.7.2-stable_win64.exe`).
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
  D:\Godot_v4.7.2-stable_win64.exe --path . scenes/dev/ward_preview.tscn -- auto
  ```
  *(Ở Milestone 1 sẽ bổ sung thêm script/cảnh chụp nhanh `world.tscn` ở nhiều góc nhìn & `ArenaTheme` để kiểm tra mỗi giai đoạn.)*
