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


func skiing(_vr: bool, game: Dictionary) -> String:
	if not records.knows("poling"):
		return "Sweep both hands back together to double pole"
	if game.penalty:
		return "" if records.knows("penalty") else "One penalty loop for every missed target"
	if game.to_range < 60 and not records.knows("ease"):
		return "Ease off or flare hands wide to snowplow brake before the range"
	if game.grade > 3.5 and not records.knows("diagonal"):
		return "Alternate left and right poles for climbing power"
	if game.grade < -3.5 and not records.knows("tuck"):
		return "Crouch with hands at chest   •   Aero-tuck the descent"
	if game.follow < 11 and game.follow > 1.5 and not records.knows("draft"):
		return "Follow close behind to ride the slipstream"
	if not records.knows("rhythm"):
		return "Keep a steady cadence or sway side-to-side to build Flow"
	return ""


func aiming(settled: bool) -> String:
	if records.knows("settle"):
		return ""
	return "Settled   •   Squeeze now" if settled else "Wait for Settled between breaths"
