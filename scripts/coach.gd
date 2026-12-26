extends RefCounted
## One short tip at a time for whatever a new player meets next. A tip goes away
## for good once the player has done what it says.
const Records = preload("res://scripts/race_records.gd")
var records: Records
var _held := {}


func _init(store: Records) -> void:
	records = store


## Count time spent doing the right thing, so an accident does not teach it.
func practise(tip: String, doing: bool, delta: float, seconds: float) -> void:
	if not doing or records.knows(tip):
		return
	_held[tip] = _held.get(tip,0.0)+delta
	if _held[tip] >= seconds:
		records.learn(tip)


func skiing(vr: bool, game: Dictionary) -> String:
	if not records.knows("poling"):
		return "Sweep both hands back together" if vr else "Hold W to ski   •   Mouse to steer"
	if game.penalty:
		return "" if records.knows("penalty") else "One orange loop for every missed target"
	if game.to_range < 60 and not records.knows("ease"):
		return "Ease off now   •   A calm pulse steadies the rifle"
	if game.grade < -3.5 and not records.knows("tuck"):
		return "Lower your head, hands to chest   •   Tuck the descent" if vr else "Hold S to tuck on the descent"
	if game.follow < 11 and game.follow > 1.5 and not records.knows("draft"):
		return "Follow close behind to save energy"
	if vr and not records.knows("rhythm"):
		return "One push per second   •   Let the skis glide"
	return ""


func aiming(settled: bool) -> String:
	if records.knows("settle"):
		return ""
	return "Settled   •   Squeeze now" if settled else "Wait for Settled between breaths"
