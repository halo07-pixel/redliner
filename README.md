# Redliner

Game hành động 3D góc nhìn thứ 3 (Godot 4.7, Forward+): đấu Boss kiểu Souls bằng cận chiến, né, bay và phép.
Tiến độ và lộ trình: `docs/handover.md`.

Bản trắng cũ nằm ở commit `b7dfeeb` trong lịch sử git (`git checkout b7dfeeb`).

## Chế độ chơi

- **Boss Rush** (mặc định): đấu lần lượt Thiết Khôi, Băng Vệ, Thiên Khôi.
- **Sandbox** (`F1` mở bảng): gọi Boss/bia tập, đổi giai đoạn, đổi đấu trường.
- **Hỗn Chiến** (`F1` → "Hỗn Chiến (3 Boss)"): cả 3 Boss cùng lúc trên map riêng bán kính 75 m (`data/world/raid_field.tres`). Hạ cả 3 thì xác hợp thể ở tâm, sân ngả tím (`Enter` bỏ qua) và **Hư Không Khôi** ra sân; gục lúc này thì đấu lại từ nó. Hư Không Khôi để lại khe nứt nổ sau 2 s; dưới 50% máu có tàn ảnh lặp lại đòn và tung Sụp Đổ một lần (chạy ngược lực hút, rồi nhảy qua 3 sóng).
- Log trận: mỗi trận thắng/thua ghi một dòng vào `user://match_log.csv`.
- Hết trận: bảng kết quả hiện sau 1,5 s (thắng) / 1 s (thua); bảng thua ghi % máu Boss còn lại.
- Bị đánh: viền màn hình đỏ theo sát thương kèm cung chỉ hướng đòn; "Giảm nháy màn hình" trong menu `Tab` làm dịu.

## Điều khiển

| Phím | Tác dụng |
| --- | --- |
| W A S D | Di chuyển |
| Shift | Chạy nhanh |
| Space | Nhảy; bấm đôi (0.25 s) khi đang trên không để bật Phong Thăng (tốn 10 mana) |
| Ctrl (giữ / bấm đôi) | Ngồi (trên đất); hạ độ cao & chạm sàn để đáp, hoặc bấm đôi giữa trời để tắt Phong Thăng |
| Q | Lăn né (trên đất) / Lướt đệm vòng phép, giữ Q tăng tốc khi bay Phong Thăng. Lăn sát lúc đòn Boss tới = né hoàn hảo (Boss chậm lại, +20 Nộ) |
| Chuột giữa | Khóa / nhả mục tiêu (boss): camera bám theo, nhân vật quay mặt về mục tiêu, đi ngang |
| Chuột trái | Khi chưa chọn phép: nhấn nhả đánh combo 3 đòn, giữ (`>= 0.28 s`) đập nặng đẩy đá/phản đạn, bấm trên không hoặc khi bay `Phong Thăng` để Đâm đáp (`Air Plunge`), bấm ngay sau Đỡ chuẩn (`F -> LMB`) để Phản kích tức thì (`Parry Riposte`). Khi đã chọn ô phép 1–5: giữ nạp 3 cấp và nhả để bắn (`Vạn Pháp Trận` / `Lôi Đình`: nhả vào chờ ngắm, bấm lại để xả) |
| 1 2 3 4 5 | Chọn / bỏ chọn ô phép trên thanh phép (cần mặc gậy `enables_casting`; bấm lại cùng số để về đánh gậy). Ô 1: Pháp Trận Xung Kích, ô 2: Vạn Pháp Trận, ô 3–5: các phép nguyên tố |
| E | Từ Lực (`KineticGrasp`) khi cầm gậy: lần 1 nhấc tối đa 3 mảnh đá rơi gần (hoặc rút mảnh từ trụ đá; nếu không có đá sẽ phát Xung Đẩy đánh văng đạn Boss), lần 2 hoặc Chuột trái phóng thẳng về mục tiêu. Khi cầm **Đại kiếm** và `Nộ >= 40`: bật/tắt trạng thái **Black Asta** |
| R / Cuộn chuột | Xoay góc chém Nguyệt Ảnh Kiếm Khí (`0° -> 35° -> 90° -> -35°`) và đổi chế độ Tụ/Tán (`Focus / Spread`) cho `Lôi Đình` / `Vạn Pháp Trận` khi đang chọn phép |
| F | Thất Tinh Kết Giới (ô phòng thủ, không thuộc thanh phép 1-5): dựng ngay kết giới cấp 1 với cửa sổ Perfect Parry `0.28 s` phản đạn/parry cận chiến và mở cửa sổ Phản kích `0.85 s` (`F -> Chuột trái`), gia cố RUNE lên cấp 2/3. F cũng hủy phép đang niệm |
| Chuột phải (giữ) | Ngắm: camera zoom gần, hiện tâm ngắm, nhân vật quay mặt theo camera và tự hút nhẹ phép về mục tiêu trong nón 12.5° (cả dưới đất lẫn khi bay; khóa mục tiêu chuột giữa vẫn ưu tiên) |
| T | Mở / đóng túi đồ: ô trang bị (đầu, lưng, tay, hông) + lưới ba lô 6x3. Mặc đồ vào ô trang bị là đang cầm/dùng món đó (không còn ô cầm nhanh 1/2/3). Kéo thả để đổi chỗ / mặc đồ, Shift+click chuyển nhanh, chuột phải ô trang bị để tháo về ba lô. Tab "Phép": danh sách phép đã học, kéo vào 5 ô phím 1-5 (kéo ô sang ô để đổi chỗ, chuột phải ô để bỏ gán) |
| F1 | Mở / đóng bảng Sandbox |
| F8 | Bật / tắt lớp mô phỏng trọng lượng mũi đại kiếm dẫn-người theo (`SwordWeightModifier`) để so sánh trực tiếp |
| Tab | Menu: bật/tắt Mini game RUNE & RUNE toàn Z, âm lượng, bảng phím và độ nhạy chuột (game tạm dừng) |
| Chuột, con lăn | Xoay camera, zoom. Esc để thả chuột |

"Đại kiếm" (**mặc sẵn ở tay phải khi vào trận**): dáng vác vai 1 tay kiểu Asta (`HeavyIdle`), chạy kéo kiếm & cạn thể lực lê đất, **không bay được**, `Q` thành lướt bứt (~6 m; bấm `Q` lần nữa trong `0,25 s` cuối để lướt kép `Double-Dash`), giữ `Shift` ngay sau đó để chạy bứt (11,5 m/s) hoặc buông hướng để phanh trượt (`Slide-Brake`); độ rung camera chỉnh trong menu `Tab`; chuột trái đánh combo 3 đòn (chém chéo, chém chéo, bổ kết; stamina 16/16/22), bấm chuột trái trong `0,15 s` cuối lăn/lướt/lùi để tung đòn nối (`Roll-Attack` / `Backstep-Lunge`), giữ **Chuột phải** tụ lực 3 bậc tức thì (hoặc giữ **Chuột trái** `>= 0,22 s`; 28 stamina, có thanh tụ lực 3 khúc trên HUD, bậc 3 tung sóng kiếm khí 14 m), hoặc bấm chuột trái khi đang chạy bứt để chém đà trượt tới (20 stamina, clip `dash_slash`). Khi đang trên không và khóa mục tiêu trên cao (`<= 14 m` ngang, `<= 9 m` cao), `Q` phóng tới nhảy chém (**Black Meteorite**, tự bám mục tiêu, phá đạn phép quanh `2,8 m`, tốn 25 thể lực, 1 lần/lần rời đất, clip `jump_slash`; trúng 2 nhát hạ Thiên Khôi 3 s). Giữ `F` để đỡ kiếm (0,20 s đầu parry **360°** mở riposte `Chuột trái`, giữ tiếp đỡ thường ±70° phía trước tốn 13 thể lực mỗi đòn chặn); đánh/đỡ tích **Nộ** (`0..100`) để dùng phím `1` (**Black Hurricane**, `40` Nộ), phím `2` (Lao Đâm, `50` Nộ) và **`E`** (**Black Asta Mode**, cần `Nộ >= 40`, đốt `8 Nộ/s`, `+25%` sát thương, `+15%` tốc độ, tự bật Black Divider & cánh lửa lỏng / mạch tay phải / sét 3D / rạch đất đỏ-đen). Model `assets/items/greatsword.glb` dựng bằng `tools/build_greatsword.py`.

Ba lô mặc sẵn ở ô "Lưng" và **Đại kiếm** mặc sẵn ở "Tay phải" (đều tháo/đổi chỗ được); **Gậy phép** (`baton`), đèn pin và mũ nằm trong ba lô (mũ cộng 20 mana tối đa khi mặc). Mỗi món khai báo `equip_slots` trong `data/items/*.tres` để biết mặc được vào ô nào. Màu phe và thân hình (`character_variant.gd`, mũ `hat.tscn`) chưa gắn phím, để dùng cho màn tùy biến nhân vật sau này.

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
- `scripts/combat/`: máu và sát thương dùng chung. `Health` (số liệu + signal), `Hurtbox` (vùng nhận đòn), `Hitbox` (vùng gây đòn, bật/tắt), `PlayerCombat` (combo 3 đòn, giữ đập nặng, Đâm đáp, Phản kích `Parry Riposte`), `KineticGrasp` (Từ Lực `E`), `Respawner` (hồi sinh). Layer: người chơi nhận đòn = 2, boss nhận đòn = 4, mặt đất = 16, mảnh đá vật lý tương tác `PhysicsDebris` = 64.
- `scripts/fx/`: `FeedbackGate` (gom hit-stop/rung/tia lửa khi trúng Boss dồn dập trong `0.12 s`, nối ở `CinematicCamera`/`MotionFx`), `WallImpactTier` + `WallChipSpawner` (bay đâm tường theo 4 bậc tốc độ), `ImpactFrameOverlay` (`shaders/impact_frame.gdshader`), `ImpactBurstFx`, `GroundPhysicsFx` (vệt cày đá, miệng hố nổ bám pháp tuyến mặt dốc, pool `MAX_CHUNKS = 48` / `MAX_SCARS = 24`), `MeleeFX`, `BossFX`, `FlightFx`, `MotionFx`, `LightingRig` (`AgX`, `volumetric_fog_length` đồng bộ bán kính map).
- `scripts/world/`: `ArenaBuilder` (Map 1 `TWILIGHT_RUINS` bán kính `60 m` (`data/world/twilight_ruins.tres`, đã nới từ `50 m` ở `feature/map1-scale-impact`), vòm cổng/trụ đuốc/lan can/ranh giới vực có collision, cầu đá vỡ, sương đáy vực `shaders/chasm_mist.gdshader`, dãy núi xa `ArrayMesh` 2 tầng, `ReflectionProbe`), `TwilightRuinsLayout` (bố cục riêng của Map 1, gồm 8 brazier ở `r = 44 m`), `CollapsibleArch` (vòm thấp ở `r = 42 m`, đánh gãy trụ thì xà rơi đè Boss), `ArenaTheme`, `DestructibleProp` (3 tầng nứt/chẻ đôi/vỡ vụn, trần `MAX_ACTIVE_DEBRIS = 48`), `RunePillarMesh` (mesh đại trụ cổ ngữ dựng bằng code, cắt lát cho gốc/khối đổ khi chẻ), `PhysicsDebris` (đá đa diện lồi `ConvexPolygonShape3D` + va chạm `PlayerBody`/`RagdollBones`). Note: `Player.collision_mask = 1` nên chạy bộ không đẩy mảnh đá yên dưới sàn, tránh kẹt chân/lăn né.
- `scripts/enemy/boss.gd`, `scenes/enemy/boss.tscn`: boss kiểu Souls (đuổi, chọn chiêu, giai đoạn 2 dưới 50% máu: gầm, rớt giáp vai `boss_pad.tscn`, nhanh và mạnh hơn). Mỗi chiêu là một file `data/boss/*.tres` (`scripts/enemy/boss_attack.gd`): đập đất, quét ngang, lao tới; giai đoạn 2 thêm combo 3 đòn và nhảy đập. Có vùng báo hiệu dưới đất (`telegraph.gd` + `shaders/telegraph.gdshader`: viền sáng, phần đầy dâng theo tiến độ, màu theo `glow_color` của Boss; đạn tầm xa dùng `shaders/boss_projectile.gdshader`), thân boss sáng đỏ khi đang tung chiêu, và đánh trúng lúc boss hồi chiêu gây thêm 50% sát thương. Muốn thêm chiêu: tạo clip animation trong `tools/build_boss.py` + một `.tres` mới rồi thêm vào mảng `attacks`. Không tiến vào người chơi để tránh "ôm boss".
- `scripts/spell/`, `data/skills/`, `shaders/spell_*.gdshader`, `assets/spell/`: kỹ năng phép ba pha (thi triển, chờ, bắn). `SpellSkill` (`data/skills/*.tres`, nằm trong catalog của `SpellBook`) là dữ liệu: tên, mô tả, tầng, thời gian, cấp nạp, sát thương/tầm/độ rộng theo cấp, màu. `SpellCaster` là máy trạng thái (phím 1-5 theo thanh phép, mana, hồi chiêu riêng từng phép, hitbox của tia; chỉ niệm được khi `Loadout.can_cast`). `SpellRig` là phần hình ảnh: ba lớp vòng phép ở các độ sâu khác nhau cùng vòng dưới chân (cùng nhóm: lúc nạp nghiêng dần lên, lúc bắn dựng đứng thành vòng to nhất cuối đường hầm) và 6 vòng vệ tinh, tia sáng, hạt, ánh sáng; chỉ nghe signal của `SpellCaster`. `SpellCurves` là các hàm easing. Hoa văn vẽ bằng `tools/make_spell_art.py` (`python tools/make_spell_art.py assets/spell`), xem trước bố cục chồng lớp bằng `tools/preview_spell.py`. Tư thế nhân vật là ba clip `spell_cast`, `spell_hold`, `spell_release` trong `tools/build_player.py`, chỉ ghi đè thân trên. Camera rung khi bắn (`CameraRig.shake`), `world.tscn` bật glow để vòng phép phát sáng. Thêm kỹ năng khác = thêm một `.tres`, đưa vào `catalog` của SpellBook rồi `learn`. Phép có `effect_kind` BARRAGE (Vạn Pháp Trận, `arcane_barrage_grand.tres`: tầng 3, mana 60, hồi chiêu 12 s, chuỗi 8 phím, `ready_hold`) không dùng `SpellRig`: `SpellCaster` dựng `BarrageRig` (con của `Body`) lúc gõ, dựng lại khi lên cấp, xả khi bấm lại phím, và mỗi `bolt_hit` gọi `Hurtbox.hit` (sát thương 7/8/8 nhân `SPELL_DAMAGE`, không đẩy lùi); bay về mục tiêu đang khóa, không khóa thì ngắm thẳng phía trước 12 m. Bộ phím mini game là Z X V B G C; F dành cho phòng thủ nên nằm trong `KeyPool.FORBIDDEN_KEYS`. `scripts/spell/ward/`: Thất Tinh Kết Giới. `WardModel` là số liệu thuần (1/3/7 layer, hấp thụ 40/90/160, 5/7/9 s, cung chắn ±70°), `Barrier` (con của người chơi) hút đòn qua `intercept`, `WardRig` là hình ảnh (nối bằng `bind`), `WardCaster` xử lý phím F, mana, hồi chiêu, lượt gõ gia cố (node `WardChallenge` riêng cùng `WardHud`, `WardAudio`) và hủy phép đang niệm; `scripts/ui/ward_slot_hud.gd` là ô F. `Hurtbox.barrier` (chỉ người chơi gán) gọi `Barrier.intercept` trước khi trừ máu; `Player.apply_hit` bỏ đẩy lùi khi đòn bị chặn và `Player` đặt hướng chắn theo hướng thân mỗi khung vật lý.
- `scripts/spell/elemental_spell_fx.gd`, `elemental_fx_materials.gd`, `shaders/fx_common.gdshaderinc` + `nova_blast`/`slash_blade`/`black_hole`/`strike_bolt`/`ice_pillar`/`siphon_field.gdshader`: hình ảnh 6 phép nguyên tố (NOVA, SLASH, BLACK_HOLE, STRIKE, PRISON, SIPHON). `ElementalSpellFx` chỉ nghe signal của `ElementalArsenal`/`SpellCaster`; `ElementalFxMaterials` dựng vật liệu shader (dải màu suy ra từ `color_main`/`color_accent` của `SpellSkill`). Thêm/chỉnh hiệu ứng: sửa hằng số `*_` đặt tên ở đầu `elemental_spell_fx.gd`; test: `tests/<phép>_fx_test.gd` và `tests/elemental_fx_materials_test.gd`. Ảnh chụp bằng `gl_compatibility` không có bloom thật — độ sáng lõi chỉ đánh giá ở Forward+.
- `scripts/attachment_points.gd`: gắn/gỡ đồ vào các socket của nhân vật.
- `scripts/character_variant.gd`: màu phe và kiểu thân hình (khung va chạm và camera theo kịp).
- `assets/characters/player.glb`: model, xương, animation (sinh ra từ script, đừng sửa tay).
- `assets/characters/boss.glb`, `tools/build_boss.py`: model boss, dùng lại xương và animation của mannequin (`python tools/build_boss.py assets/characters/boss.glb`).
- `tests/stamina_test.gd`, `tests/boss_attack_test.gd`: test thể lực, khung bất tử và chọn chiêu boss (`godot --headless -s tests/boss_attack_test.gd`).
- `scripts/ui/toast.gd`: dòng chữ nhắc ngắn cuối màn hình (vd báo lý do không dùng được phép).
- `tests/mana_test.gd`, `tests/loadout_test.gd`, `tests/inventory_test.gd`, `tests/spell_book_test.gd`, `tests/skill_bar_test.gd`, `tests/skill_bar_hud_test.gd`: test mana, chỉ số trang bị, túi đồ, sách phép, thanh phép và trạng thái ô HUD (`godot --headless -s tests/loadout_test.gd`). Test cần `godot --headless --path . --import` trước lần chạy đầu.
- `tests/ward_caster_test.gd`: test ô F (mana, hồi chiêu, gia cố bằng RUNE, hủy phép), `Hurtbox` gọi `Barrier`, không đẩy lùi khi bị chặn và nối dây `player.tscn` (`godot --headless -s tests/ward_caster_test.gd`).
- `tests/spell_test.gd`: test dữ liệu kỹ năng, đường cong và máy trạng thái phép (`godot --headless -s tests/spell_test.gd`).
- `tests/impact_frame_test.gd`, `tests/ground_pillar_physics_test.gd`, `tests/complex_combat_test.gd`: test Impact Frame + chùm lục giác WardRig, phá hủy cột 3 tầng + vật lý mặt đất, combo 3 đòn, giữ đập nặng, Air Plunge, KineticGrasp (`E`), xoay góc (`R`), Spell Clash và Parry Riposte.
- `tests/map1_m1_0_test.gd`, `tests/map1_m1_1a_test.gd`, `tests/map1_m1_1b_test.gd`, `tests/map1_m1_2a_test.gd`, `tests/map1_m1_2b_test.gd`, `tests/map1_m1_3a_test.gd`: test Map 1 từ M1.0 đến M1.3a (collision vòm/đuốc/lan can, sương, ranh giới vực & benchmark 3 Boss 50 m, cầu vỡ/núi xa `ArrayMesh`/shader `chasm_mist`/ReflectionProbe/`AgX`, mảnh đá đa diện lồi, ragdoll giữa đống đá, hố nổ bám pháp tuyến, bay đâm tường trượt/nảy & camera `SpringArm3D` khóa Boss/vòm cổng, tường đá vỡ `RUIN_WALL` & trần `MAX_ACTIVE_DEBRIS = 48`).
- `tests/debris_fade_test.gd`: mảnh vỡ đã hẹn giờ tan vẫn gây sát thương và nhấc/ném được; hạn tan khi cầm/thả.
- `tests/collapsible_arch_test.gd`: vòm sập (gãy trụ, nhịp báo trước, xà gây sát thương Boss, trần mảnh vỡ, dựng lại khi reset).
- `tests/map1_brazier_test.gd`: 8 brazier trên vành thềm (vị trí, va chạm, đèn/lửa, dựng lại khi đổi theme).
- `tests/rune_pillar_visual_test.gd`: mesh đại trụ `RUNE_PILLAR` nằm trong hộp va chạm, số tam giác, tái lập theo seed, lát gốc/khối đổ khi `cleave()`, vết nứt bám thân, phá 6 trụ <= 48 mảnh.
- `tests/boss_vfx_test.gd`: shader báo đòn/đạn Boss biên dịch được và đủ uniform, `Telegraph` đẩy màu + tiến độ vào shader, dải màu đạn Boss (tối -> giữa -> lõi) và đổi màu khi bị phản, vùng sương lạnh dùng shader vùng nguy hiểm.
- `tests/test_base.gd`: nền chung của test headless (`extends "res://tests/test_base.gd"` thay cho `extends SceneTree`): `_check(ok, msg)` đếm lỗi vào `_failures` và in `FAIL: <msg>`; muốn in thêm `PASS:` thì ghi đè `_prints_pass()`. Mã thoát vẫn do từng test tự `quit(1 if _failures > 0 else 0)`. Test mới nên dùng nền này.
- `tests/feedback_gate_test.gd`: logic `FeedbackGate` (cửa sổ, cú mạnh hơn được qua, tắt bằng `0.0`) và nối dây thật trong `world.tscn` (đàn tia dồn dập bị gom, cú cách `0.5 s` không bị gom, dưới ngưỡng `5` không tính).
- `tests/wall_impact_tier_test.gd`: bảng bậc đâm tường (`WallImpactTier`), khựng cục bộ `Player`, mảnh đá văng `WallChipSpawner` và trần `prop_debris <= 48`.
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
