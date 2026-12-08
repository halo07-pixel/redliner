# Bàn giao: Vạn Pháp Trận (phép 2) và Thất Tinh Kết Giới (phòng thủ phím F)

Người giao: phiên A. Giai đoạn 1b (làm lại hình ảnh và logic thuần) đã xong và **đã gộp vào `main`** (`971ad33`, nhánh `feature/barrage-ward-art`). Còn lại: giai đoạn 2 (mục 4).
Đọc trước: `CLAUDE.md` của người dùng (quy trình 5 bước, bắt buộc), `docs/interfaces.md`, `README.md`.

## 1. Trạng thái hiện tại (giai đoạn 1b XONG, chưa nối vào game)

Đã có trên `main`, chưa nối vào `SpellCaster`/`player.tscn`:
- `tools/make_barrage_art.py` sinh `assets/spell/barrage_0..3.png` (vòng nhỏ 5-8 cánh), `barrage_grand.png` (vòng lớn, chỉ vẽ dải ngoài 0,70..1,0 bán kính để các bản thu nhỏ lồng vào nhau) và `ward_0..6.png`. Dùng `Canvas` của `tools/make_spell_art.py`.
- Shader `shaders/barrage_circle.gdshader` (instance uniform `reveal`, `flash`, `spin`, `seed`, `brightness`, `ripple`, `ripple_pos`). `ward_shell.gdshader` đã xóa (không còn vỏ cầu).
- `scripts/spell/art_textures.gd` (nạp texture kèm mipmap lúc chạy vì file .import không nằm trong repo).
- `scripts/spell/barrage/barrage_plan.gd` (số liệu thuần: vòng lớn, bố trí, lịch tách, `hover_offset`, `steer`, `lead_point`, `aim_direction`, `ray_hits_capsule`) và `barrage_rig.gd`.
- `scripts/spell/ward/ward_model.gd` (layer 1/3/7, `art_indices`, `arc_blocks`), `barrier.gd`, `ward_rig.gd`.
- Cảnh xem thử `scenes/dev/barrage_preview.tscn` (phím C đổi góc nhìn sau/trước), `ward_preview.tscn` (có chế độ `-- auto` chụp ảnh qua biến môi trường `SHOT`), `scripts/dev/spell_stage.gd` (bia có `Area3D` layer 4, capsule 0,7 x 3,0 giống Hurtbox boss).
- Test đạt: `tests/barrage_plan_test.gd`, `ward_model_test.gd`, `barrier_test.gd`. Không có test cho rig (người dùng đã quyết không thêm); rig chỉ kiểm bằng ảnh và cảnh xem thử.

**Giao diện thật của giai đoạn 1b (giai đoạn 2 phải theo đúng):**
- `BarrageRig`: `summon(level, seed)`, `unleash(target_getter: Callable)` (trả điểm đích toàn cục, hỏi mỗi khung), `dismiss()`, `clear()`, `is_busy()`. Signal: `bolt_hit(index, position, damage, hurtbox)`, `bolt_missed(index, position)`, `all_fired`, `dismissed`. Rig chỉ vẽ, hẹn giờ và raycast (`hit_mask` mặc định 4 = layer Hurtbox boss); sát thương do bên nghe `bolt_hit` gọi `Hurtbox.hit`.
- `Barrier` giờ là `Node3D` (không còn `Node`): `raise(level)`, `upgrade(level)`, `set_facing(dir)`, `facing_direction()`, `intercept(damage, from_position := Vector3.INF, facing := Vector3.ZERO, impulse := Vector3.ZERO) -> float` (trả phần dư đi xuyên), `knockback_blocked()` (đòn gần nhất có thật sự bị chặn). Signal: `raised(level)`, `upgraded(level)`, `hit_absorbed(absorbed, overflow, direction)` (direction = từ người chơi tới nguồn đòn), `broken`, `expired`. Hướng đòn: `from_position` thắng `impulse` (impulse đẩy ra xa nguồn nên nguồn nằm ngược chiều); không có cả hai thì coi như chính diện.
- `WardRig.bind(barrier)` nối signal; hướng mặt phẳng lấy từ `barrier.facing_direction()`, nên chủ nhân chỉ cần `set_facing` mỗi khi đổi hướng nhìn.

**Số đo và điểm còn mở (người dùng chỉnh trên Forward+ / RTX 3050):**
- Tỉ lệ trúng đo bằng test (capsule boss đứng yên, 6-8 m): cấp 1 43%, cấp 2 73%, cấp 3 95%, so với mục tiêu 55 / 70 / 85%. Sai số ±8° / ±5° / ±3° được dùng làm độ lệch chuẩn Gauss. Muốn sát mục tiêu hơn thì chỉnh `AIM_ERROR_DEG` (khoảng 9 / 7 / 5°). Test cho phép lệch tối đa 20 điểm phần trăm.
- `GRAND_DISTANCE` (3 m, `barrage_rig.gd`): nhìn từ sau lưng với camera game (zoom 2-10 m) vòng lớn che gần kín màn hình; nhìn từ phía trước thì đẹp. Cần chỉnh khoảng cách/cỡ sau khi chơi thử.
- Ward cấp 3 (7 layer cộng sáng) dễ chói: độ sáng mỗi layer giảm theo `LAYER_BRIGHTNESS / count^LAYER_BRIGHTNESS_EXP` (`ward_rig.gd`); màu, `GLOW_NEAR/FAR`, độ dày còn cần chỉnh.
- Trạng thái `main` khi bàn giao: M5 đã gộp (`SpellCaster.Phase` có CHALLENGE, READY; người chơi đã chơi mini game RUNE trong game). Người dùng đã quyết BỎ QUA M6 (`SpellSkill.effect_kind`, `arcane_pulse`, xóa `arcane_barrage_lite`), nên `main` không có và giai đoạn 2 không chờ M6: giai đoạn 2 tự thêm loại hiệu ứng BARRAGE cho `SpellSkill` (nhớ `arcane_barrage_lite.tres` vẫn còn và đang được test/cảnh thử tham chiếu).

## 2. Vạn Pháp Trận: đặc tả đã duyệt

Phép tầng 3, mana 60, hồi chiêu 12 s, RUNE 6-8 chữ, `ready_hold` bật (nhập xong chờ ngắm, bấm lại phím để xả). Màu xanh trắng băng.

**Vòng lớn sau lưng (mới):** một vòng phép khổng lồ đứng thẳng sau lưng, mặt quay ra phía trước, cao ngang người, đường kính ~5 / 7 / 9 m theo cấp. Hoa văn gốc mới `barrage_grand.png` (thêm vào `make_barrage_art.py`): nhiều lớp vòng đồng tâm xoay ngược chiều, cách nhau vài chục cm theo trục sâu để có độ dày 3D, cấp cao thêm lớp và sáng hơn, vài hạt sáng trôi quanh. Mọc đầu tiên, theo hướng nhân vật, **đứng yên ở sau lưng khi vòng nhỏ bay đi**, tan sau khi đợt bắn kết thúc.

**Vòng nhỏ:** số vòng 8 / 16 / 28 theo cấp, mọc theo cấp như bản đầu (đúng ý người dùng, giữ). Bố trí tránh vùng sau lưng (để lộ vòng lớn), chia ba lớp độ sâu gần / giữa / xa (khác cỡ, độ sáng). Khi chờ, mỗi vòng **xoay đều tại chỗ trong mặt phẳng của nó**, không trôi nhấp nhô, gắn theo nhân vật.

**Xả (sau mini game và bấm lại phím):**
1. Từng vòng nhỏ lần lượt tách khỏi nhân vật (cách nhau 0,04-0,09 s), **xoay mặt phẳng hướng vào kẻ địch** (~0,15 s).
2. Bay truy đuổi theo quỹ đạo cong, tốc độ quay hướng có giới hạn (không dính tuyệt đối).
3. Vào tầm ~6-8 m quanh mục tiêu thì dừng lơ lửng, vẫn hướng mặt vào địch, bắn một mũi tia từ tâm vòng.

**Độ chính xác (KHÔNG chắc 100%):** mũi tia là đạn thật, kiểm va chạm với `Hurtbox`; trượt thì bay qua. Sai số hướng ngắm ±8° / ±5° / ±3° theo cấp, kèm chút dự đoán đường đi của địch. Kỳ vọng trúng ~55% / 70% / 85% (khởi điểm, chỉnh sau khi chơi thử). Sát thương mỗi mũi 7 / 8 / 8 (nhân `SPELL_DAMAGE` của Loadout như phép 1). Không dùng hit-stop từng mũi (28 phát sẽ giật).

## 3. Thất Tinh Kết Giới: đặc tả đã duyệt

- **Chỉ chắn một hướng:** một vòng phép thẳng đứng trước mặt nhân vật (cách ~1,2 m, đường kính ~2,4 m), hướng theo hướng nhìn của camera/nhân vật.
- **Bỏ hẳn** vỏ cầu và mọi vòng nằm ngang, **không có vòng phép dưới chân**.
- **Cấp cao thêm layer:** cấp 1 = 1 vòng, cấp 2 = 3 layer, cấp 3 = 7 layer (đủ bảy hình `ward_0..6`). Layer xếp song song theo chiều sâu (~0,2 m), xoay ngược chiều nhau.
- **Vỡ từng layer:** lượng hấp thụ tổng 40 / 90 / 160 chia đều các layer; layer ngoài cùng vỡ trước (bung mảnh). Phần sát thương dư khi vỡ hết đi xuyên qua.
- **Cung chắn:** chỉ chặn đòn từ cung ~±70° phía trước. Đòn từ sườn / sau lưng đi xuyên, nhân vật bị đẩy lùi như thường. Chỉ chặn đẩy lùi với đòn thật sự bị chặn. Hướng đòn lấy từ vị trí `source` (nếu có), không thì từ `impulse`.
- Phản hồi trúng đòn: gợn sóng trên mặt vòng tại điểm trúng, layer gần nhất chớp sáng.
- Giữ nguyên: mana 25, hồi chiêu 8 s tính từ lúc hết/vỡ, thời gian 5 / 7 / 9 s, dựng cấp 1 ngay khi bấm F rồi gõ RUNE 2-3 chữ để gia cố lên cấp 2/3, F hủy phép đang niệm (không hoàn mana), không dùng khi ngã / ragdoll / lăn. Khung bất tử khi lăn vẫn ưu tiên (không tốn kết giới).

## 4. Việc cần làm, theo thứ tự

**Giai đoạn 1b: XONG** (gộp vào `main` ở `971ad33`). Chi tiết ở mục 1.

**Giai đoạn 2 (M5 đã gộp, M6 bị bỏ qua; hỏi người dùng trước và trình bày phương án, vì đụng file của B):**
- `SpellSkill`: thêm loại hiệu ứng BARRAGE (hoặc trường tương đương) và `data/skills/` cho Vạn Pháp Trận, thay `arcane_barrage_lite.tres` (nhớ cập nhật `tests/spell_test.gd`, `scripts/dev/challenge_preview.gd` đang tham chiếu file này).
- `SpellCaster`: nhánh bắn BARRAGE dùng `BarrageRig`, `ready_hold`; ô phòng thủ F riêng (action `defense` trong `project.godot`, không thuộc `skill_1..5`).
- `Hurtbox`: gọi `Barrier.intercept(damage, source_position hoặc Vector3.INF, ZERO, impulse)` trước `health.take_damage` (thêm thuộc tính tùy chọn, boss không gán); `Player.apply_hit` bỏ đẩy lùi khi `Barrier.knockback_blocked()`.
- `player.tscn`: thêm `Barrier`, `WardRig` (gọi `bind`), `BarrageRig`; HUD ô F. Người chơi gọi `Barrier.set_facing` khi đổi hướng nhìn.
- `KeyPool` (phiên B): thêm `KEY_C` vào `DEFAULT_KEYS`, thêm `KEY_F` vào `FORBIDDEN_KEYS`, sửa thông báo trong `rune_sequence.gd`, comment `spell_skill.gd`, `tests/rune_sequence_test.gd`.
- Cập nhật `README.md` (phím F, mô tả phép) và `docs/interfaces.md`.

## 5. Quy tắc bắt buộc

- Quy trình 5 bước trong `CLAUDE.md`: đề xuất (không code) -> chờ duyệt -> làm trên nhánh `feature/...` -> chờ lệnh gộp -> gộp. **Trước khi tạo bất kỳ thứ gì phải hỏi người dùng.** Không push `main`.
- Trả lời tiếng Việt, báo cáo ngắn. Hằng số có tên, file < 800 dòng, không thêm code vào `spell_rig.gd` (648 dòng).
- File `.import` và `.uid` do Godot sinh, repo không theo dõi: không commit.
- Chạy test: Godot có tại `/tmp/gdbin/godot` trên máy chủ cũ (nếu mất thì tải Godot 4.7 stable; trong phiên mới phải xin người dùng cho `add_repo` chỉ đọc `godotengine/godot-builds`, rồi `curl` file zip từ `github.com/godotengine/godot-builds/releases/download/4.7-stable/`). `godot --headless --path . --import` trước, rồi `godot --headless --path . --fixed-fps 60 -s tests/<tên>_test.gd` (mã thoát 0 là đạt). Nhớ 3 lỗi số/đường cong cũ của `spell_test` không phải của phiên này.
- Gotcha Godot test: node thêm vào root trong `_initialize` chỉ chạy `_ready` sau `await process_frame`; gán export trước `add_child`.
- Máy chủ chỉ dựng được Compatibility; màu và glow thật phải do người dùng xem trên Forward+.
