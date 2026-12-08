# Hợp đồng giao diện: phép nhập nhịp, mana, bay, mở rộng map

Chốt ở M0 (phiên A). Phiên B và C đọc bản này. **Muốn đổi chữ ký sau khi đã chốt phải báo người dùng.**

Quy ước chung:
- Ghi chú bên sở hữu: A = Trang bị và phép, B = Mini game, C = Thế giới.
- Mọi Resource chỉ đọc lúc chạy. `Loadout` và generator trả đối tượng mới, không sửa đối tượng cũ.
- Phím so khớp bằng `physical_keycode`.
- Giao tiếp "call down, signal up": cha gọi hàm xuống con, con báo lên cha bằng signal.

## Mana (Node, `scripts/combat/mana.gd`): A

```gdscript
signal changed(current: float, maximum: float)
func try_use(cost: float) -> bool        # false nếu không đủ (khác Stamina), không trừ gì khi thất bại
func refund(amount: float) -> void       # không vượt max
func apply_stats(max_mana: float, regen_rate: float) -> void  # gọi khi Loadout đổi
func tick(delta: float) -> void          # test được không cần giao diện
```

Giá trị mana luôn nằm trong `[0, max]`.

## StatModifier (Resource, `scripts/loadout/stat_modifier.gd`): A

```gdscript
enum Stat { MELEE_DAMAGE, SPELL_DAMAGE, MAX_MANA, MANA_REGEN }
enum Op { ADD, MULTIPLY }
@export var stat: Stat
@export var op: Op
@export var value: float
```

Enum lưu trong `.tres` là số. Chỉ thêm mục mới ở **cuối** enum.

## Loadout (Node, `scripts/loadout/loadout.gd`): A

```gdscript
signal changed()                          # ảnh chụp mới, không sửa ảnh cũ
func main_weapon() -> ItemData            # tay phải trước, rồi tay trái; damage > 0
func can_cast() -> bool                   # có món enables_casting ở tay
func stat(s: StatModifier.Stat, base: float) -> float   # (base + Σ ADD) × Π MULTIPLY
```

Tổng hợp từ **mọi** món đang mặc (kể cả mũ, hông). Không có modifier thì trả về đúng `base`.

## SpellBook (Node, `scripts/spell/spell_book.gd`): A

```gdscript
signal learned(skill: SpellSkill)
func learn(id: StringName) -> bool        # cửa duy nhất; điều kiện mở phép gắn vào đây sau
func is_known(id: StringName) -> bool
func known_skills() -> Array[SpellSkill]   # theo thứ tự học
func skill_for(id: StringName) -> SpellSkill   # trong catalog, đã học hay chưa; null nếu không có
```

`learn` trả `false` nếu id không có trong catalog hoặc đã học.

## SkillBar (Node, `scripts/spell/skill_bar.gd`): A

```gdscript
const SLOT_COUNT := 5
signal changed()
func assign(slot: int, id: StringName) -> bool   # mỗi phép tối đa một ô; gán vào ô đang có phép thì đổi chỗ
func unassign(slot: int) -> bool
func id_at(slot: int) -> StringName              # &"" nếu rỗng
func skill_at(slot: int) -> SpellSkill           # null nếu rỗng hoặc chưa học
```

Action phím: `skill_1..skill_5`.

`skill_bar_hud.gd` (A) hiện hồi chiêu từ `SpellSkill.cooldown`, đọc phần còn lại qua `SpellCaster.cooldown_left(id)` (xem mục SpellCaster). Hồi chiêu tính **riêng từng phép** (theo id).

## CastChallenge (Node, `scripts/spell/challenge/cast_challenge.gd`): B

```gdscript
enum Grade { PERFECT = 0, GOOD = 1, MISS = 2 }
signal note_judged(index: int, grade: int, error_ms: float)   # error_ms < 0: bấm sớm
signal finished(result: ChallengeResult)                      # phát đúng MỘT lần mỗi lượt
func start(pattern: ChallengePattern) -> void
func abort() -> void                                          # không phát finished
func feed(keycode: int, pressed: bool, t_usec: int) -> void   # để test với thời gian chỉ định

# Bổ sung ở M4 cho phần hiển thị (chữ ký cũ giữ nguyên)
signal started(pattern: ChallengePattern)
signal aborted                                                # lượt đang chạy bị hủy
signal note_progress(index: int, ratio: float)                # HOLD: 0 khi bắt đầu giữ; MASH: tỉ lệ đã bấm
signal strayed(keycode: int)
func projected_level() -> int                                 # cấp theo điểm đã có (0..3)
func elapsed() -> float
```

**Ghi chú cho M5:** vòng phép chỉ xung lên cấp khi `phase_changed(CHARGE, cấp_mới)` được phát lại, và phải phát **trước** `charge_updated` (vì `charge_updated` cũng ghi cấp trong rig). Cảnh thử `scripts/dev/challenge_preview.gd` làm đúng thứ tự này.

Đồng hồ dùng `Time.get_ticks_usec()`, không dùng `delta` (hit-stop đổi `Engine.time_scale`).

## ChallengeNote (Resource, `scripts/spell/challenge/challenge_note.gd`): B

Kiểu (TAP, HOLD, MASH), phím, thời điểm, độ dài (tên trường do phiên B chốt ở M3) và hai trường đặt vị trí trên vòng phép, cố định từ đầu để thêm kiểu hiển thị sau không phải làm lại dữ liệu:

```gdscript
@export var ring: int = 0        # lớp vòng (0 = vòng ngoài cùng)
@export var angle: float = 0.0   # độ, vị trí nốt trên vòng
```

## ChallengeResult (RefCounted): B

```gdscript
var accuracy: float        # 0..1
var perfect: int
var good: int
var miss: int
var max_combo: int
var level: int             # 0 = FIZZLE, 1..3 = cấp phép
```

## SpellSkill (Resource, `scripts/spell/spell_skill.gd`): A thêm `mana_cost` ở M1; B thêm các trường còn lại ở M5

```gdscript
@export var mana_cost: float = 0.0                  # M1
@export_multiline var description: String = ""     # M2b, hiển thị ở tab Phép
@export_range(1, 3) var tier: int = 1               # M2b
@export var challenge: ChallengeProfile             # M5
@export var fizzle_refund_ratio: float = 0.5        # M5
@export var ready_hold: bool = false                # M5; chỉ phép tầng 3 bật
```

`cooldown` (mặc định 0,6 s) và `max_hold_time` có sẵn. `max_hold_time` cũng là thời gian chờ ngắm tối đa ở READY.

## SpellCaster (`scripts/spell/spell_caster.gd`): A đến hết M2b, rồi B ở M5

- Enum pha: thêm `Phase.CHALLENGE` rồi `Phase.READY` ở **cuối**, đúng thứ tự đó, không đổi số các pha cũ.
- Thêm signal `fizzled` và `beat(grade: int)` (`grade` như `CastChallenge.Grade`, phát mỗi khi một nốt được chấm).
- Thêm `func cooldown_left(id: StringName) -> float` (chỉ đọc) cho `skill_bar_hud.gd`; hồi chiêu riêng từng phép. Có từ M2b.
- `func try_cast_slot(slot: int) -> bool`: bấm ô phép 0-4 (phím 1-5, action `skill_1..skill_5`). Ô rỗng thì `denied("Ô phép trống.")`, chưa mặc gậy thì `denied("Cần mặc gậy ở tay (mở túi T) để dùng phép.")`.
- Tháo gậy giữa lượt (nghe `Loadout.changed`) thì hủy phép.
- Khi nhận `finished`, kiểm `phase == CHALLENGE` (bỏ kết quả đến trễ).
- Sau CHALLENGE: FIZZLE thì phát `fizzled` + `mana.refund`. Ngược lại, nếu `ready_hold` thì vào **READY** (tư thế gồng cũ, cấp đã chốt), bấm lại phím kỹ năng để bắn, hết `max_hold_time` thì tự bắn. Không bật thì RELEASE ngay.
- Bị đánh, lăn, ngã, mở túi, tháo gậy hoặc chết khi đang READY thì hủy như thường.
- `spell_rig.gd` chỉ sửa tối thiểu (~20 dòng, không đụng phần dựng lớp), làm ở M5:
  - (a) coi CHALLENGE và READY như CHARGE ở `_on_phase_changed` (hiện chỉ kiểm `Phase.CHARGE` ở dòng 354 và 361);
  - (b) nghe signal mới `beat(grade)` của `SpellCaster` để giật nhịp vòng mỗi nốt đúng;
  - (c) Miss thì chớp tối.
- Trong CHALLENGE, `SpellCaster` vẫn phát `charge_updated(tiến_độ_nốt, cấp)` mỗi khi một nốt được chấm.

## Quy tắc hiển thị mini game (M4, phiên B)

- Chữ nốt nằm trên lớp không quay, vẽ không cộng sáng, có viền tối; chỉ hiện 2-3 nốt sắp tới; hạ độ sáng vòng ~15% khi đang nhập.
- Nốt HOLD: đầu sáng chạy dọc cung vòng ngoài. Nốt MASH: các vòng vệ tinh quay nhanh dần rồi chụm lại. Chạy hoàn hảo thì thêm một nhịp sáng vàng.
- Làm trong `spell_challenge_rig.gd`/HUD/cảnh thử. Phần nào cần chạm `spell_rig.gd` ngoài (a)(b)(c) thì hỏi người dùng trước.

## Quyết định âm thanh (M0)

Tiếng tick của mini game **sinh bằng code** (`AudioStreamWAV` dựng từ mảng mẫu): không cần file ngoài, không vướng giấy phép, độ trễ thấp. Repo hiện chưa có tài nguyên âm thanh nào. Phiên B kiểm tra API Godot 4.7 khi làm M4 và ghi lại nếu phải đổi hướng.

## Kiểm kê cần sửa ở M2a/M2b (ĐÃ XỬ LÝ xong ở M2a và M2b, giữ lại làm lịch sử)

- `hotbar`, `held_slot`, `held_changed`, `use_hotbar`, `clear_hotbar`, `get_held_item`, `_holster`: `scripts/inventory.gd`, `scripts/ui/inventory_ui.gd`, `scripts/ui/item_slot.gd` (comment), `scripts/combat/player_combat.gd:60`, `scripts/spell/spell_caster.gd:112-120`, `tests/inventory_test.gd`.
- Action `hotbar_1..3`: `project.godot`. Action `spell`: `spell_caster.gd:30`.
- `ItemData.skill`: `data/items/baton.tres:18`, `spell_caster.gd:120`, `tests/spell_test.gd:148`.
- `print` gỡ lỗi: `spell_caster.gd:113`.
- README nhắc phím 1/2/3, ô cầm nhanh và Z: dòng 19, 23, 24, 38, 43.
