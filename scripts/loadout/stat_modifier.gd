class_name StatModifier
extends Resource
## Một hệ số chỉ số của trang bị: cộng (ADD) hoặc nhân (MULTIPLY) vào chỉ số gốc.
## Enum lưu trong .tres là số: chỉ thêm mục mới Ở CUỐI.

enum Stat { MELEE_DAMAGE, SPELL_DAMAGE, MAX_MANA, MANA_REGEN }
enum Op { ADD, MULTIPLY }

@export var stat: Stat = Stat.MELEE_DAMAGE
@export var op: Op = Op.ADD
@export var value: float = 0.0
