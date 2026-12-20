# Audit kênh cảm giác đòn (feel audit)

> Nhánh `feature/feel-audit`, chỉ đọc code, không sửa gameplay. Ngày 2026-12-20.
> Mục đích: tìm chỗ nào sự kiện thiếu kênh phản hồi hoặc dùng kênh sai, trước khi thêm VFX/âm mới.
> Phạm vi: chỉ những gì đọc được trong code. **Chưa chơi thử, chưa nghe âm, chưa đo Forward+.** Mục "Giả thuyết" cần Hoàng xác nhận bằng tay.

## 1. Cách phản hồi đang được nối (thực tế trong code)

| Kênh | Nguồn kích hoạt | Phân biệt theo |
| :--- | :--- | :--- |
| Rung camera (`CameraRig.shake`) | `MotionFx.on_boss_damaged` (mọi sát thương lên Boss `>= 5`), `SpellCaster.shake_requested` (lúc xuất chiêu), `ArenaDirector` (đập đá, đập nặng, riposte), `MotionFx` (lăn, lướt, đáp, đâm tường, bị đánh) | `ImpactTier.for_damage(amount)` cho Boss bị đánh; `0.03 + 0.025*level` cho phép |
| Hit-stop cục bộ (`LocalHitStop`) | `CinematicCamera._on_boss_hurt` (mọi sát thương lên Boss `>= 5`), `_on_player_hit_landed` (gậy), `_on_damage_taken` (người chơi mất `>= 15`), `Boss._on_hitbox_landed` (parry), `Player` (đâm tường) | `ImpactTier` (LIGHT/MEDIUM/HEAVY) |
| Impact Frame | `ArenaDirector._trigger_impact_frame`: parry, riposte, đập nặng, cleave/vỡ cột, stagger, hạ Boss, NOVA/STRIKE **chỉ cấp 3**, BLACK_HOLE nổ, Force Pulse | cooldown `0.42 s` |
| Tia lửa tại thân Boss | `MotionFx.on_boss_damaged` (`>= 5`) | không (cùng số hạt) |
| Âm tại thời điểm trúng | `CombatAudio._play_impact` cho `melee_hitbox` và `spell_hitbox` (chỉ BEAM), `barrage_rig.bolt_hit` | `ImpactTier.level_for(damage)` |
| Âm tại thời điểm xuất chiêu | `elemental.elemental_triggered` -> `SoundSynth.make_elemental_sound(kind)` | theo `kind`, không theo cấp |
| Hố/vết trên sàn | `GroundPhysicsFx` qua `ArenaDirector` (NOVA, STRIKE, secondary, đập, riposte) | có theo cấp |
| Đèn động | `ElementalFxMaterials` (1 `OmniLight3D`), `SpellRig`, `BossFX`, `LightingRig` | — |
| Decal | **không có** | — |

`ImpactTier`: `MEDIUM_FROM = 15`, `HEAVY_FROM = 30`.

## 2. Ma trận sự kiện × kênh

Ký hiệu: `+` có, `-` không, `~` có nhưng không phân biệt theo cấp/độ mạnh. "Trúng" = lúc sát thương chạm Boss, "Xuất" = lúc bấm bắn.

| Sự kiện | Âm | Hạt/Burst | Rung | Hit-stop | Impact Frame | Đèn | Vết sàn |
| :--- | :-: | :-: | :-: | :-: | :-: | :-: | :-: |
| Gậy trúng Boss | + (theo tầng) | + | + (theo tầng) | + (theo tầng) | - | - | - |
| Đập nặng `LMB` giữ | + | + | + | - | `power >= 0.9` | - | + |
| Parry `F` | + | + | - | + (Boss) | + | - | - |
| Riposte | + | + | + | - | + | - | - |
| NOVA (Xuất) | + (theo kind) | + | ~ | - | cấp 3 | + (FX) | + |
| NOVA (Trúng) | - | + (tia lửa chung) | + (tier theo sát thương) | + (tier) | - | - | - |
| STRIKE (Xuất/Trúng) | + (lúc xuất) | + | ~ | + (tier) | cấp 3 | - | + |
| SLASH | + (lúc xuất) | + | ~ | + (tier) | - | - | + (rãnh) |
| BLACK_HOLE (nhịp) | - | + (xung shader) | + (mỗi nhịp, xem 3.2) | + (mỗi nhịp, xem 3.2) | khi nổ | - | - |
| PRISON | + (lúc xuất) | + | ~ | + (tier) | - | - | - |
| SIPHON (nhịp) | - | + (xung shader) | cấp 2-3 (xem 3.2) | cấp 2-3 (xem 3.2) | - | - | - |
| Vạn Pháp Trận (mỗi tia) | + (-5 dB mỗi tia) | + | + (mỗi tia, xem 3.3) | + (mỗi tia, xem 3.3) | - | - | - |
| Đâm tường khi bay | + | + | + (theo bậc) | + (theo bậc) | - | - | - |
| Boss đập đất | + | + | + (`MotionFx.on_ground_impact`, `IMPACT_SHAKE x strength`) | - | `strength >= 0.95` | - (đèn `BossFX` chỉ dành cho gầm) | + |

## 3. Phát hiện

### 3.1 Từng cú trúng cùng một cảm giác theo tầng, khác biệt giữa phép chỉ do số lần trúng
Hit-stop, rung và tia lửa khi phép trúng Boss đều lấy theo `ImpactTier.for_damage(amount)`, không hỏi nguồn là phép nào. `HEAVY_FROM = 30` nên mọi cú từ SLASH cấp 2 (50) đến STRIKE cấp 3 (165) cùng một bộ `hit_stop (0.08, 0.12 s)`, `shake (0.05 m, 0.3 s)`. Số đo (mục 3b) cho thấy tổng thể NOVA cấp 1 và STRIKE cấp 3 vẫn khác nhau (trauma đỉnh `0.61` so với `0.94`, Boss khựng `15%` so với `23%` số khung), nhưng nguyên nhân là STRIKE cấp 3 có nhiều cú trúng hơn (tia phụ), không phải vì từng cú nặng hơn. Từng cú đơn lẻ vẫn như nhau.

### 3.2 Phép sát thương theo nhịp lặp lại kênh đòn đánh (đã đo, mức độ nhẹ hơn dự đoán)
Mọi sát thương lên Boss `>= 5` đi qua `_on_boss_hurt` và `on_boss_damaged`, kể cả sát thương theo nhịp:
- `BLACK_HOLE`: nhịp `0.45 s`, `7 / 11 / 16`. Đo 6 s: 8 / 11 / 13 sự kiện, Boss khựng `5.8% / 6.9% / 15.3%` số khung, trauma trung bình `0.04–0.10`.
- `SIPHON`: nhịp `0.5 s`, `4 / 6 / 8`. Cấp 1 (4) im hoàn toàn (`0` sự kiện), cấp 2 và 3 có `10–11` sự kiện, Boss khựng khoảng `6%`, trauma trung bình `0.04`.
- `NOVA` (phát hiện mới khi đo): lửa đất `6` sát thương mỗi `0.5 s` cũng vượt ngưỡng, nên mỗi nhịp cháy kích thêm hit-stop LIGHT và rung. Trong 1 s đã thấy `2` sự kiện (cú nổ + một nhịp cháy).
Kết luận: Boss không bị "đóng băng" liên tục (khựng 6–15% thời gian), nhưng cảm giác "bị hút" hay "bị cháy" vẫn bị trộn với cảm giác "bị gậy đánh". Có thật nhưng không nghiêm trọng như em dự đoán lúc đầu. Số đo chỉ nói cường độ, không nói người chơi có thấy khó chịu hay không.

### 3.3 Vạn Pháp Trận cộng dồn kênh theo từng tia (đã đo bằng mô phỏng, đây là điểm mạnh nhất)
Mỗi `bolt_hit` gọi `Hurtbox.hit` (7–8 sát thương, `>= 5`) nên mỗi tia kích rung + hit-stop LIGHT + tia lửa. Mô phỏng 8 tia 8 sát thương cách nhau `0.05 s` (không dựng `BarrageRig` thật, chỉ gọi `take_damage`): `8` sự kiện, Boss khựng `26.7%` số khung trong 1 s, trauma đỉnh `0.81`, trung bình `0.25`. Đây là mức cao nhất trong mọi kịch bản đo. Số thật phụ thuộc cách đàn vòng bay tới nên cần chơi thử để xác nhận.

### 3.4 Không có tiếng lúc phép trúng (chỉ có lúc xuất)
`SoundSynth.make_elemental_sound(kind)` phát ở `elemental_triggered` (lúc bấm). Khi vùng/tia thật sự chạm Boss (NOVA, STRIKE, SLASH, PRISON, nhịp BLACK_HOLE/SIPHON) không có âm va chạm. Chỉ gậy và BEAM (`spell_hitbox.hit_landed`) có `_play_impact`. Giả thuyết: phép "im lặng" lúc chạm, âm thanh tách khỏi hình ảnh trúng đòn. (Cloud không nghe được, nên không đánh giá chất lượng âm.)

### 3.5 Khoảng trống hình ảnh
- Không có `Decal`; vết sàn là `GroundPhysicsFx.spawn_crater` (mesh, có trần `MAX_SCARS = 24`).
- `PRISON`, `SIPHON`, `BLACK_HOLE` (khi xuất) không để lại vết nào trên sàn. NOVA, STRIKE, SLASH có.
- Chỉ `impact_frame` dùng depth/screen texture; các shader FX khác không có depth fade (mép cắt cứng vào sàn) — cần ảnh Forward+ để xác nhận mức độ nhìn thấy.
- `make_particles` dùng chung: chưa có co nhỏ theo tuổi, chưa có dải màu theo tuổi, chưa có đuôi.

## 3b. Số đo probe

`tools/perf/feel_feedback_probe.gd`, chạy `godot --headless --fixed-fps 60 --path . -s tools/perf/feel_feedback_probe.gd`. Môi trường: Linux headless (không có renderer thật), Boss tắt AI, đứng cách người chơi `4.5 m`. Khựng = `Boss._hit_stop.left > 0` ở khung vật lý; trauma đọc từ `CameraRig.get_trauma()`.

| Kịch bản | Cửa sổ | Cú trúng `>= 5` | Boss khựng | Trauma đỉnh | Trauma TB | Tổng sát thương |
| :--- | :-: | :-: | :-: | :-: | :-: | :-: |
| black_hole cấp 1 | 6 s | 8 | 5.8% | 0.61 | 0.04 | 104 |
| black_hole cấp 2 | 6 s | 11 | 6.9% | 0.91 | 0.05 | 200 |
| black_hole cấp 3 | 6 s | 13 | 15.3% | 0.83 | 0.10 | 332 |
| siphon cấp 1 | 6 s | 0 | 0.0% | 0.00 | 0.00 | 32 |
| siphon cấp 2 | 6 s | 10 | 5.6% | 0.28 | 0.04 | 60 |
| siphon cấp 3 | 6 s | 11 | 6.1% | 0.28 | 0.04 | 88 |
| nova cấp 1 | 1 s | 2 | 15.0% | 0.61 | 0.11 | 51 |
| strike cấp 3 | 1 s | 5 | 23.3% | 0.94 | 0.21 | 305 |
| barrage mô phỏng (8 tia) | 1 s | 8 | 26.7% | 0.81 | 0.25 | 64 |

Hạn chế: một lần chạy mỗi kịch bản, không lặp. Trauma đỉnh của black_hole gồm cả cú nổ cuối. Không đo hit-stop của người chơi, âm thanh hay hình ảnh. `siphon cấp 1` có sát thương `32` mà không kênh nào phản hồi (`0` sự kiện).

## 4. Đề xuất sửa (chờ duyệt, theo mức ưu tiên)

1. **Tách "nguồn" khỏi "tầng sát thương"** (3.1, 3.2). Thêm tham số tùy chọn `source` hoặc nhãn `StringName` vào kênh phản hồi khi phép trúng (bám `Health.damaged(amount, source)` đã có), để `ImpactTier` có thể bỏ qua nhịp lặp và để mỗi phép có bảng riêng (ví dụ: nhịp BLACK_HOLE/SIPHON chỉ rung nhẹ liên tục, không hit-stop). Không đổi chữ ký signal đã chốt; cần xem `Health.damaged` truyền `source = player` cho mọi đòn nên có thể phải thêm nhãn ở `Hurtbox.hit`. **Điểm này có thể đụng `docs/interfaces.md` — cần báo trước khi làm.**
2. **Giới hạn một lần mỗi khung/khoảng cho hit-stop và rung** (3.3): gom các lần kích trong cửa sổ ngắn (ví dụ `0.06 s`) thành một lần ở mức mạnh nhất. Chỉ ở phía FX (`CinematicCamera`, `MotionFx`), không đụng gameplay.
3. **Âm lúc trúng cho phép nguyên tố** (3.4): nghe `Hurtbox.hit_received` hoặc signal của `ElementalArsenal`, tái dùng `make_impact(tier)` + một lớp màu hệ. Cần tai Hoàng để chỉnh.
4. **Phân biệt rung theo phép/cấp**: `shake_requested` hiện cùng công thức cho cả 6 phép; đưa hệ số vào `SpellSkill` hoặc bảng hằng số đặt tên.
5. Hạt, depth fade, `Decal` (3.5): chờ Đợt 0 (ảnh/FPS Forward+).

## 5. Việc cần Hoàng xác nhận bằng tay (không thể suy ra từ code)

- BLACK_HOLE, SIPHON cấp 2–3 và lửa đất NOVA: Boss giật theo nhịp có làm mất cảm giác "bị hút/bị cháy" không? (số đo cho thấy chỉ khựng 6–15% thời gian)
- Vạn Pháp Trận trúng cả đàn: màn hình rung hoặc khựng quá mức không?
- Phép nguyên tố lúc chạm Boss: thiếu tiếng thật không, hay tiếng lúc xuất đã đủ?
- NOVA cấp 1 so với STRIKE cấp 3: có cảm thấy "đòn nặng như nhau" không?

## 6. Cập nhật sau khi sửa (2026-12-20)

- Mục 3.3 (đàn tia dồn dập): đã xử lý bằng `FeedbackGate` (`feature/feel-coalesce`, đã gộp `main`): mô phỏng 8 tia khựng `26.7% -> 10.0%`, trauma đỉnh `0.81 -> 0.28`.
- Mục 3.2 (nhịp sát thương lặp): đã xử lý bằng `Hurtbox.hit_tick` + `Health.last_damage_is_tick` (`feature/hit-source`). Đo lại bằng probe: BLACK_HOLE khựng `1.9%` (chỉ cú nổ cuối) và trauma TB `0.02` (trước `5.8–15.3%`, `0.04–0.10`), SIPHON `0` sự kiện phản hồi (trước `5.6–6.1%`), NOVA cấp 1 khựng `11.7%` (trước `15.0%`, còn lại là cú nổ đầu).
- Mục 3.4 (âm lúc trúng phép), phân biệt rung theo phép/cấp và mục 3.5 (decal, depth fade): CHƯA làm. Âm cần tai Hoàng để chỉnh; depth fade/decal cần ảnh và FPS Forward+ (cloud không có Vulkan).
