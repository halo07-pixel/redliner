class_name ChallengeResult
extends RefCounted
## Kết quả một lượt nhập.

## 0..1.
var accuracy: float = 0.0
var perfect: int = 0
var good: int = 0
var miss: int = 0
var max_combo: int = 0
## 0 = FIZZLE, 1..3 = cấp phép.
var level: int = 0
