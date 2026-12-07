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
```

`learn` trả `false` nếu id không có trong catalog hoặc đã học.

## SkillBar (Node, `scripts/spell/skill_bar.gd`): A

```gdscript
const SLOT_COUNT := 5
signal changed()
func assign(slot: int, id: StringName) -> bool   # mỗi phép tối đa một ô; gán vào ô đang có phép thì đổi chỗ
func skill_at(slot: int) -> SpellSkill           # null nếu rỗng hoặc chưa học
```

Action phím: `skill_1..skill_5`.

## CastChallenge (Node, `scripts/spell/challenge/cast_challenge.gd`): B

```gdscript
enum Grade { PERFECT = 0, GOOD = 1, MISS = 2 }
signal note_judged(index: int, grade: int, error_ms: float)   # error_ms < 0: bấm sớm
signal finished(result: ChallengeResult)                      # phát đúng MỘT lần mỗi lượt
func start(pattern: ChallengePattern) -> void
func abort() -> void                                          # không phát finished
func feed(keycode: int, pressed: bool, t_usec: int) -> void   # để test với thời gian chỉ định
```

Đồng hồ dùng `Time.get_ticks_usec()`, không dùng `delta` (hit-stop đổi `Engine.time_scale`).

## ChallengeResult (RefCounted): B

```gdscript
var accuracy: float        # 0..1
var perfect: int
var good: int
var miss: int
var max_combo: int
var level: int             # 0 = FIZZLE, 1..3 = cấp phép
```

## SpellCaster (`scripts/spell/spell_caster.gd`): A đến hết M2b, rồi B ở M5

- Thêm `Phase.CHALLENGE` ở **cuối** enum, không đổi số các pha cũ.
- Thêm signal `fizzled`.
- Trong CHALLENGE, phát `charge_updated(tiến_độ_nốt, cấp)` mỗi khi một nốt được chấm, để `spell_rig.gd` không phải sửa.
- Khi nhận `finished`, kiểm `phase == CHALLENGE` (bỏ kết quả đến trễ).

## Quyết định âm thanh (M0)

Tiếng tick của mini game **sinh bằng code** (`AudioStreamWAV` dựng từ mảng mẫu): không cần file ngoài, không vướng giấy phép, độ trễ thấp. Repo hiện chưa có tài nguyên âm thanh nào. Phiên B kiểm tra API Godot 4.7 khi làm M4 và ghi lại nếu phải đổi hướng.

## Kiểm kê cần sửa ở M2a/M2b

- `hotbar`, `held_slot`, `held_changed`, `use_hotbar`, `clear_hotbar`, `get_held_item`, `_holster`: `scripts/inventory.gd`, `scripts/ui/inventory_ui.gd`, `scripts/ui/item_slot.gd` (comment), `scripts/combat/player_combat.gd:60`, `scripts/spell/spell_caster.gd:112-120`, `tests/inventory_test.gd`.
- Action `hotbar_1..3`: `project.godot`. Action `spell`: `spell_caster.gd:30`.
- `ItemData.skill`: `data/items/baton.tres:18`, `spell_caster.gd:120`, `tests/spell_test.gd:148`.
- `print` gỡ lỗi: `spell_caster.gd:113`.
- README nhắc phím 1/2/3, ô cầm nhanh và Z: dòng 19, 23, 24, 38, 43.
