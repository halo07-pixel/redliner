# Redliner

Dự án Godot 4.7: thế giới phẳng tối giản và nhân vật mannequin góc nhìn thứ 3.
Hướng game chưa chốt; hiện chỉ có nhân vật, nền và các hệ thống dùng chung.

Bản trắng cũ nằm ở commit `b7dfeeb` trong lịch sử git (`git checkout b7dfeeb`).

## Điều khiển

| Phím | Tác dụng |
| --- | --- |
| W A S D | Di chuyển |
| Shift | Chạy nhanh |
| Space | Nhảy |
| Ctrl (giữ) | Ngồi (đi khom) |
| Q | Lăn né theo hướng đang bấm (không bấm thì bước lùi); có khung bất tử ngắn; tốn thể lực |
| Chuột giữa | Khóa / nhả mục tiêu (boss): camera bám theo, nhân vật quay mặt về mục tiêu, đi ngang |
| Chuột trái | Đánh (cần đang mặc món có sát thương ở tay, vd gậy; sát thương nhân theo chỉ số `MELEE_DAMAGE` của trang bị). Máu người chơi 100; hết máu thì ngã rồi hồi sinh tại chỗ xuất phát |
| 1 2 3 4 5 (giữ rồi nhả) | Phép ở ô tương ứng trên thanh phép (cần mặc gậy ở tay, tức món `enables_casting`; ô rỗng hoặc thiếu gậy thì báo lý do): bấm để thi triển (các vòng phép mọc ra), GIỮ để nạp (3 cấp, các vòng co lại và quay nhanh dần), NHẢ để bắn tia xuyên qua các vòng. Tốn mana (`SpellSkill.mana_cost`; hết mana thì báo "Hết mana."); hồi chiêu tính riêng từng phép (`SpellSkill.cooldown`); tháo gậy giữa lượt thì phép hủy; sát thương nhân theo `SPELL_DAMAGE` của trang bị; bị đánh, lăn hay ngã giữa chừng thì mất phép |
| F | Thất Tinh Kết Giới (ô phòng thủ, không thuộc thanh phép 1-5): dựng ngay kết giới cấp 1 chắn đòn từ cung phía trước (mana 25, hồi chiêu 8 s tính từ lúc kết giới hết giờ hoặc vỡ), rồi gõ chuỗi RUNE 2-3 chữ (mặc định C X Z) để gia cố lên cấp 2/3. F cũng hủy phép đang niệm. Không dùng khi ngã, ragdoll, lăn, mở túi hoặc đang hồi chiêu |
| Chuột phải (giữ) | Ngắm: nhân vật quay mặt theo camera, đi ngang và lùi được |
| R | Ragdoll: mềm người ngã theo vật lý, tự đứng dậy (bấm R lần nữa để đứng dậy sớm) |
| T | Mở / đóng túi đồ: ô trang bị (đầu, lưng, tay, hông) + lưới ba lô 6x3. Mặc đồ vào ô trang bị là đang cầm/dùng món đó (không còn ô cầm nhanh 1/2/3). Kéo thả để đổi chỗ / mặc đồ, Shift+click chuyển nhanh, chuột phải ô trang bị để tháo về ba lô. Tab "Phép": danh sách phép đã học, kéo vào 5 ô phím 1-5 (kéo ô sang ô để đổi chỗ, chuột phải ô để bỏ gán) |
| Tab | Menu: bảng phím và độ nhạy chuột (game tạm dừng) |
| Chuột, con lăn | Xoay camera, zoom. Esc để thả chuột |

Ba lô mặc sẵn ở ô "Lưng" và gậy mặc sẵn ở "Tay phải" (đều tháo ra được); đèn pin và mũ nằm trong ba lô (mũ cộng 20 mana tối đa khi mặc). Mỗi món khai báo `equip_slots` trong `data/items/*.tres` để biết mặc được vào ô nào. Màu phe và thân hình (`character_variant.gd`, mũ `hat.tscn`) chưa gắn phím, để dùng cho màn tùy biến nhân vật sau này.

## Cấu trúc

- `scenes/world.tscn`: thế giới (một mặt sàn, trời, sương chân trời).
- `scenes/player/player.tscn`: nhân vật, camera, animation, điểm gắn đồ, biến thể.
- `scenes/items/`: các món đồ mẫu (mũ, ba lô, gậy).
- `scripts/player.gd`: vật lý và trạng thái (đi, nhảy, ngồi, ngắm, nằm, ragdoll). Giao tiếp qua signal.
- `scripts/player_animation.gd`: AnimationTree dựng bằng code, chọn clip theo trạng thái.
- `scripts/ragdoll_controller.gd`: ragdoll bằng PhysicalBone3D trên chính khung xương (dựng khi bắt đầu, dọn khi xong).
- `scripts/inventory.gd`, `scripts/item_data.gd`: túi đồ (ô ba lô, ô trang bị) và mô tả món đồ (`data/items/*.tres`: `damage`, `enables_casting`, `modifiers`).
- `scripts/spell/spell_book.gd`, `skill_bar.gd`: sách phép (catalog + phép đã học, `learn(id)` là cửa duy nhất để mở phép, điều kiện học gắn vào đó sau) và thanh phép 5 ô phím 1-5 (mỗi phép tối đa một ô, gán vào ô có phép thì đổi chỗ, phép mới học tự điền ô trống). Chưa có lưu game: phép đã học và ô phím chỉ sống trong phiên chơi.
- `scripts/ui/spellbook_ui.gd`, `skill_bar_hud.gd`: tab Phép trong túi đồ (kéo thả) và thanh 5 ô ở đáy màn hình (số phím, tên phép, mờ khi chưa dùng được, hồi chiêu riêng từng phép).
- `scripts/loadout/`: `Loadout` tổng hợp từ MỌI món đang mặc (vũ khí chính, có niệm phép được không, chỉ số cuối = (gốc + Σ cộng) × Π nhân), mỗi lần đổi dựng ảnh chụp mới rồi phát `changed`. `StatModifier` (Resource) là một hệ số (`MELEE_DAMAGE`, `SPELL_DAMAGE`, `MAX_MANA`, `MANA_REGEN`; cộng hoặc nhân). Thêm chỉ số mới = thêm một mục enum Ở CUỐI + một chỗ đọc. Hợp đồng giao diện giữa các phiên: `docs/interfaces.md`.
- `scripts/ui/`: giao diện túi đồ (T), menu (Tab), ô kéo thả.
- `scripts/combat/stamina.gd`, `lock_on.gd`: thể lực (đánh/lăn/chạy tốn, tự hồi) và khóa mục tiêu (nhóm `lock_target`).
- `scripts/combat/mana.gd`: mana cho phép (`try_use` thiếu thì từ chối và không trừ, `refund`, `apply_stats`; tối đa/hồi lấy từ `Loadout`). Thanh mana dùng lại `health_bar.gd`.
- `scripts/combat/`: máu và sát thương dùng chung. `Health` (số liệu + signal), `Hurtbox` (vùng nhận đòn), `Hitbox` (vùng gây đòn, bật/tắt), `PlayerCombat` (người chơi đánh), `Respawner` (hồi sinh). Layer: người chơi nhận đòn = 2, boss nhận đòn = 4, mặt đất cho vật rơi = 16.
- `scripts/enemy/boss.gd`, `scenes/enemy/boss.tscn`: boss kiểu Souls (đuổi, chọn chiêu, giai đoạn 2 dưới 50% máu: gầm, rớt giáp vai `boss_pad.tscn`, nhanh và mạnh hơn). Mỗi chiêu là một file `data/boss/*.tres` (`scripts/enemy/boss_attack.gd`): đập đất, quét ngang, lao tới; giai đoạn 2 thêm combo 3 đòn và nhảy đập. Có vùng báo hiệu đỏ dưới đất (`telegraph.gd`), thân boss sáng đỏ khi đang tung chiêu, và đánh trúng lúc boss hồi chiêu gây thêm 50% sát thương. Muốn thêm chiêu: tạo clip animation trong `tools/build_boss.py` + một `.tres` mới rồi thêm vào mảng `attacks`. Không tiến vào người chơi để tránh "ôm boss".
- `scripts/spell/`, `data/skills/`, `shaders/spell_*.gdshader`, `assets/spell/`: kỹ năng phép ba pha (thi triển, chờ, bắn). `SpellSkill` (`data/skills/*.tres`, nằm trong catalog của `SpellBook`) là dữ liệu: tên, mô tả, tầng, thời gian, cấp nạp, sát thương/tầm/độ rộng theo cấp, màu. `SpellCaster` là máy trạng thái (phím 1-5 theo thanh phép, mana, hồi chiêu riêng từng phép, hitbox của tia; chỉ niệm được khi `Loadout.can_cast`). `SpellRig` là phần hình ảnh: ba lớp vòng phép ở các độ sâu khác nhau cùng vòng dưới chân (cùng nhóm: lúc nạp nghiêng dần lên, lúc bắn dựng đứng thành vòng to nhất cuối đường hầm) và 6 vòng vệ tinh, tia sáng, hạt, ánh sáng; chỉ nghe signal của `SpellCaster`. `SpellCurves` là các hàm easing. Hoa văn vẽ bằng `tools/make_spell_art.py` (`python tools/make_spell_art.py assets/spell`), xem trước bố cục chồng lớp bằng `tools/preview_spell.py`. Tư thế nhân vật là ba clip `spell_cast`, `spell_hold`, `spell_release` trong `tools/build_player.py`, chỉ ghi đè thân trên. Camera rung khi bắn (`CameraRig.shake`), `world.tscn` bật glow để vòng phép phát sáng. Thêm kỹ năng khác = thêm một `.tres`, đưa vào `catalog` của SpellBook rồi `learn`. Phép có `effect_kind` BARRAGE (Vạn Pháp Trận, `arcane_barrage_grand.tres`: tầng 3, mana 60, hồi chiêu 12 s, chuỗi 8 phím, `ready_hold`) không dùng `SpellRig`: `SpellCaster` dựng `BarrageRig` (con của `Body`) lúc gõ, dựng lại khi lên cấp, xả khi bấm lại phím, và mỗi `bolt_hit` gọi `Hurtbox.hit` (sát thương 7/8/8 nhân `SPELL_DAMAGE`, không đẩy lùi); bay về mục tiêu đang khóa, không khóa thì ngắm thẳng phía trước 12 m. Bộ phím mini game là Z X V B G C; F dành cho phòng thủ nên nằm trong `KeyPool.FORBIDDEN_KEYS`. `scripts/spell/ward/`: Thất Tinh Kết Giới. `WardModel` là số liệu thuần (1/3/7 layer, hấp thụ 40/90/160, 5/7/9 s, cung chắn ±70°), `Barrier` (con của người chơi) hút đòn qua `intercept`, `WardRig` là hình ảnh (nối bằng `bind`), `WardCaster` xử lý phím F, mana, hồi chiêu, lượt gõ gia cố (node `WardChallenge` riêng cùng `WardHud`, `WardAudio`) và hủy phép đang niệm; `scripts/ui/ward_slot_hud.gd` là ô F. `Hurtbox.barrier` (chỉ người chơi gán) gọi `Barrier.intercept` trước khi trừ máu; `Player.apply_hit` bỏ đẩy lùi khi đòn bị chặn và `Player` đặt hướng chắn theo hướng thân mỗi khung vật lý.
- `scripts/attachment_points.gd`: gắn/gỡ đồ vào các socket của nhân vật.
- `scripts/character_variant.gd`: màu phe và kiểu thân hình (khung va chạm và camera theo kịp).
- `assets/characters/player.glb`: model, xương, animation (sinh ra từ script, đừng sửa tay).
- `assets/characters/boss.glb`, `tools/build_boss.py`: model boss, dùng lại xương và animation của mannequin (`python tools/build_boss.py assets/characters/boss.glb`).
- `tests/stamina_test.gd`, `tests/boss_attack_test.gd`: test thể lực, khung bất tử và chọn chiêu boss (`godot --headless -s tests/boss_attack_test.gd`).
- `scripts/ui/toast.gd`: dòng chữ nhắc ngắn cuối màn hình (vd báo lý do không dùng được phép).
- `tests/mana_test.gd`, `tests/loadout_test.gd`, `tests/inventory_test.gd`, `tests/spell_book_test.gd`, `tests/skill_bar_test.gd`, `tests/skill_bar_hud_test.gd`: test mana, chỉ số trang bị, túi đồ, sách phép, thanh phép và trạng thái ô HUD (`godot --headless -s tests/loadout_test.gd`). Test cần `godot --headless --path . --import` trước lần chạy đầu.
- `tests/ward_caster_test.gd`: test ô F (mana, hồi chiêu, gia cố bằng RUNE, hủy phép), `Hurtbox` gọi `Barrier`, không đẩy lùi khi bị chặn và nối dây `player.tscn` (`godot --headless -s tests/ward_caster_test.gd`).
- `tests/spell_test.gd`: test dữ liệu kỹ năng, đường cong và máy trạng thái phép (`godot --headless -s tests/spell_test.gd`).
- `tests/health_test.gd`: test logic máu không cần giao diện (`godot --headless -s tests/health_test.gd`, thoát mã 0 là đạt).
- `tests/inventory_test.gd`: test logic túi đồ không cần giao diện (`godot --headless -s tests/inventory_test.gd`, thoát mã 0 là đạt).
- `tools/build_player.py`: dựng lại model bằng Blender 5.3 (`python tools/build_player.py assets/characters/player.glb`).

## Gắn đồ lên nhân vật

Model có các socket: `head`, `back`, `hand_right`, `hand_left`, `hip_right`, `hip_left`.
Món đồ là một `PackedScene`, gốc tại điểm bám:

- `head`, `back`, `hip_*`: dựng thẳng đứng (+Y là hướng lên, -Z là phía trước).
- `hand_*`: +Y là hướng **ra trước** (thân vật cầm nằm ngang xuyên qua nắm tay), +Z là hướng lên.
  Khi gắn món vào tay, ngón tay tự nắm lại quanh nó; gỡ ra thì tay thả lỏng.

```gdscript
@onready var attachments: AttachmentPoints = $Attachments
attachments.equip(&"head", preload("res://scenes/items/hat.tscn"))
attachments.unequip(&"head")
```

Lưu ý: hậu tố `_L`/`_R` của các xương là bên +X/-X. Nhân vật quay mặt -Z nên bên phải của nó là +X, tức xương `_L`.
Tên socket dùng bên thực của nhân vật (`hand_right` ở +X).

## Thêm món đồ vào túi

Tạo `scenes/items/ten.tscn` (gốc theo quy ước socket ở trên) và `data/items/ten.tres` (resource `ItemData`: tên, scene, socket),
rồi thêm vào `starting_items` của node `Inventory` trong `player.tscn`.
