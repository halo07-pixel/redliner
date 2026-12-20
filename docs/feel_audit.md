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

### 3.1 Cảm giác phép không đổi theo loại và cấp (xác suất cao, đọc được từ code)
Hit-stop, rung và tia lửa khi phép trúng Boss đều lấy theo `ImpactTier.for_damage(amount)`, không hỏi nguồn là phép nào. `HEAVY_FROM = 30` nên mọi phép từ SLASH cấp 2 (50) đến STRIKE cấp 3 (165) cùng một bộ `hit_stop (0.08, 0.12 s)`, `shake (0.05 m, 0.3 s)`. NOVA cấp 1 (45 sát thương) và STRIKE cấp 3 (165 sát thương) chạm Boss với cảm giác giống hệt. Phần khác biệt duy nhất ở cấp 3 là Impact Frame, và `shake_requested` lúc xuất chiêu (`0.03 + 0.025*level`, cùng công thức cho cả 6 phép).

### 3.2 Phép gây sát thương theo nhịp lặp lại kênh đòn đánh (cần Hoàng xác nhận bằng tay)
Mọi sát thương lên Boss `>= 5` đi qua `_on_boss_hurt` và `on_boss_damaged`, kể cả sát thương theo nhịp:
- `BLACK_HOLE`: nhịp `0.45 s`, `7 / 11 / 16` sát thương. Nghĩa là tia lửa, rung và hit-stop mức MEDIUM lặp lại khoảng 2 lần mỗi giây trong `3.5–5.5 s`.
- `SIPHON`: nhịp `0.5 s`, `4 / 6 / 8` sát thương. Cấp 1 (4) dưới ngưỡng `5` nên im; cấp 2 và 3 (6, 8) kích LIGHT lặp lại 2 lần mỗi giây.
Giả thuyết: Boss bị khựng liên tục như đang bị gậy đánh, thay vì cảm giác "bị hút". Đồng thời cả hai phép đều không có âm theo nhịp.

### 3.3 Vạn Pháp Trận cộng dồn kênh theo từng tia (cần Hoàng xác nhận bằng tay)
Mỗi `bolt_hit` gọi `Hurtbox.hit` (7–8 sát thương, `>= 5`) nên mỗi tia kích rung + hit-stop LIGHT + tia lửa. Với đàn vòng nhiều tia trúng gần nhau, rung cộng dồn `trauma` (có trần 1.0) và `LocalHitStop` bị kích lại liên tục. Chưa biết bằng số kết quả ra sao, vì không có giới hạn "một lần mỗi khung" ở phía kênh.

### 3.4 Không có tiếng lúc phép trúng (chỉ có lúc xuất)
`SoundSynth.make_elemental_sound(kind)` phát ở `elemental_triggered` (lúc bấm). Khi vùng/tia thật sự chạm Boss (NOVA, STRIKE, SLASH, PRISON, nhịp BLACK_HOLE/SIPHON) không có âm va chạm. Chỉ gậy và BEAM (`spell_hitbox.hit_landed`) có `_play_impact`. Giả thuyết: phép "im lặng" lúc chạm, âm thanh tách khỏi hình ảnh trúng đòn. (Cloud không nghe được, nên không đánh giá chất lượng âm.)

### 3.5 Khoảng trống hình ảnh
- Không có `Decal`; vết sàn là `GroundPhysicsFx.spawn_crater` (mesh, có trần `MAX_SCARS = 24`).
- `PRISON`, `SIPHON`, `BLACK_HOLE` (khi xuất) không để lại vết nào trên sàn. NOVA, STRIKE, SLASH có.
- Chỉ `impact_frame` dùng depth/screen texture; các shader FX khác không có depth fade (mép cắt cứng vào sàn) — cần ảnh Forward+ để xác nhận mức độ nhìn thấy.
- `make_particles` dùng chung: chưa có co nhỏ theo tuổi, chưa có dải màu theo tuổi, chưa có đuôi.

## 4. Đề xuất sửa (chờ duyệt, theo mức ưu tiên)

1. **Tách "nguồn" khỏi "tầng sát thương"** (3.1, 3.2). Thêm tham số tùy chọn `source` hoặc nhãn `StringName` vào kênh phản hồi khi phép trúng (bám `Health.damaged(amount, source)` đã có), để `ImpactTier` có thể bỏ qua nhịp lặp và để mỗi phép có bảng riêng (ví dụ: nhịp BLACK_HOLE/SIPHON chỉ rung nhẹ liên tục, không hit-stop). Không đổi chữ ký signal đã chốt; cần xem `Health.damaged` truyền `source = player` cho mọi đòn nên có thể phải thêm nhãn ở `Hurtbox.hit`. **Điểm này có thể đụng `docs/interfaces.md` — cần báo trước khi làm.**
2. **Giới hạn một lần mỗi khung/khoảng cho hit-stop và rung** (3.3): gom các lần kích trong cửa sổ ngắn (ví dụ `0.06 s`) thành một lần ở mức mạnh nhất. Chỉ ở phía FX (`CinematicCamera`, `MotionFx`), không đụng gameplay.
3. **Âm lúc trúng cho phép nguyên tố** (3.4): nghe `Hurtbox.hit_received` hoặc signal của `ElementalArsenal`, tái dùng `make_impact(tier)` + một lớp màu hệ. Cần tai Hoàng để chỉnh.
4. **Phân biệt rung theo phép/cấp**: `shake_requested` hiện cùng công thức cho cả 6 phép; đưa hệ số vào `SpellSkill` hoặc bảng hằng số đặt tên.
5. Hạt, depth fade, `Decal` (3.5): chờ Đợt 0 (ảnh/FPS Forward+).

## 5. Việc cần Hoàng xác nhận bằng tay (không thể suy ra từ code)

- BLACK_HOLE và SIPHON cấp 2–3: Boss có "giật" liên tục không, có thấy khó chịu không?
- Vạn Pháp Trận trúng cả đàn: màn hình rung hoặc khựng quá mức không?
- Phép nguyên tố lúc chạm Boss: thiếu tiếng thật không, hay tiếng lúc xuất đã đủ?
- NOVA cấp 1 so với STRIKE cấp 3: có cảm thấy "đòn nặng như nhau" không?
