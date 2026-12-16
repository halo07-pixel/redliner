---
name: redliner-vfx
description: >
  Quy chuẩn thiết kế và kiến trúc VFX 3D (Godot 4.7 Forward+) dành riêng cho Redliner,
  đúc kết từ mô hình procedural FX: tách Stateless vs Stateful, tách kênh cấu trúc/ánh sáng,
  palette ramp theo hệ, nhịp 4 pha đồng bộ LocalHitStop/Telegraph và seed tái lập.
  Dùng khi thiết kế, thêm mới hoặc nâng cấp phép thuật, va chạm, parry, đòn Boss, phản ứng
  nguyên tố, phá hủy môi trường, shader hoặc GPUParticles3D trong Redliner.
  Đọc kèm `godot-shaders`, `game-feel` khi cần.
---

# Redliner VFX Architecture

Skill này quy chuẩn hóa cách xây dựng hiệu ứng 3D trong **Redliner** (`Forward+`, không dùng sprite pixel art 2D) để giữ phong cách nhất quán, tách biệt hoàn toàn khỏi logic gameplay ("call down, signal up") và test/chụp kiểm chứng tái lập được.

## Khi nào áp dụng

- Tạo hoặc sửa hiệu ứng phép (`SpellRig`, `BarrageRig`, `WardRig`, `ElementalSpellFx`, `ElementalCastRig`).
- Làm VFX va chạm, parry/chém đạn (`F`), hit-stop, đòn Boss (`BossFX`, `Telegraph`), bay không chiến (`FlightFx`, `FlightRubbleFx`), phản ứng nguyên tố hoặc phá hủy đấu trường (**Gói 2**).
- Viết shader mới trong `shaders/` hoặc script sinh texture trong `tools/`.

## 5 Nguyên tắc Kiến trúc Bắt buộc

### 1. Tách mô hình: Stateless (Pure) vs Stateful (Simulated)
- **Stateless (theo thời gian `t` / shader):** Mọi hiệu ứng lặp hoặc biến đổi thuần hình học (vòng cổ ngữ, hào quang tụ lực, trận pháp, ánh sáng viền, vòng định vị) ưu tiên chạy bằng shader (`TIME`) hoặc tiến độ `_age` tuyến tính, không nuôi state vật lý thừa.
- **Stateful (chạy `_physics_process` cố định):** Hiệu ứng có quỹ đạo, va chạm, bật nảy hoặc tích tụ theo khung (mảnh vỡ đấu trường, đạn phản đòn, lực hút Hố Đen, tia thứ cấp) phải cập nhật theo bước cố định để đồng nhất giữa màn `60 Hz` và `144 Hz` (không lệch theo FPS render).

### 2. Tách kênh Cấu trúc & Ánh sáng (Dual-Channel Color + Glow)
- Không trộn bừa màu trắng/alpha khiến `Forward+` bloom bị cháy lóa (đặc biệt khi xếp nhiều lớp vòng).
- Kế thừa chuẩn kênh texture từ `tools/make_spell_art.py`:
  - `R` = nét vẽ / lõi sắc nét (giữ hình khối đọc rõ).
  - `G` = quầng sáng gần (glow vừa).
  - `B` = quầng sáng rộng (lan tỏa mềm).
- Khi viết shader mới (`shaders/*.gdshader`), điều chỉnh cường độ lõi và quầng độc lập qua uniform thay vì nhân thẳng toàn bộ albedo lên HDR cao.

### 3. Palette Ramp theo hệ (Tách màu khỏi logic)
- **Không hardcode màu rải rác** bằng hằng số lẻ bên trong hàm dựng mesh/hạt khi hiệu ứng có thể dùng cho nhiều hệ hoặc nhiều Boss.
- Tổ chức màu theo dải **tối → giữa → lõi sáng** (hoặc đọc từ `SpellSkill.color`, `BossProfile.glow_color`, `ArenaTheme`) để cùng một khung FX có thể đổi sang Hỏa / Băng / Lôi / Nguyệt / Hư không mà không viết lại logic.

### 4. Nhịp 4 pha hành động (Frame-Data Pacing)
Mọi đòn đánh/phép/parry có tác động mạnh đều thiết kế theo 4 pha rõ rệt:
1. **Wind-up / Telegraph:** Tụ lực hoặc báo vùng nguy hiểm (`Telegraph`, `CAST`/`CHARGE`) — màu tối/thu gọn, tốc độ tăng dần.
2. **Active / Impact:** Bùng nổ, phóng tia, va chạm (`RELEASE`, hitbox bật) — mở rộng nhanh bằng easing `ease_out` / `back`.
3. **Hit-stop / Freeze:** Ngừng cục bộ bằng `LocalHitStop` (tuyệt đối không sửa `Engine.time_scale` làm trễ input/camera 144 Hz).
4. **Recovery / Settle:** Tắt dần, hạ năng lượng đèn, để tàn dư (vệt cháy, vết lõm, khói) tan theo thời gian thực.

### 5. Deterministic Seed & Node Cleanup
- Mọi bố trí ngẫu nhiên trong FX (đàn vòng, hướng văng mảnh vỡ, vị trí tia sét phụ) phải nhận `seed` tường minh (`RandomNumberGenerator.seed`) giống `BarragePlan` và `ArenaBuilder` để kiểm thử headless tái lập 100%.
- Mọi node FX sinh động tại runtime phải gắn vào gốc quản lý sạch sẽ (như `_built_root` hoặc được dọn khi `ArenaDirector.reset_encounter()`).

## Quy trình Kiểm chứng VFX

1. **Chỉ nghe signal:** Node FX (`scripts/fx/`, `ElementalSpellFx`, `WardRig`) chỉ lắng nghe signal từ logic (`SpellCaster`, `ElementalArsenal`, `Boss`, `Player`), không trừ máu hay đẩy vật lý trực tiếp.
2. **Compile & Headless Test:** Chạy `check_scripts_compile.gd` và test liên quan (kiểm tra cả dọn dẹp khi `reset_encounter()`).
3. **Kiểm tra trực quan (`Forward+`):** Chụp screenshot qua `world_shots.gd` (`-- auto_shots`) hoặc preview scene để kiểm tra độ gắt của bloom, độ tách lớp và tỷ lệ không che tâm ngắm.
