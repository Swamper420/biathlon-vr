extends RefCounted
## Personal bests, their lap splits and which tips the player no longer needs.
## Every format has its own keys. Bests from the shorter 0.1 course stay in the
## file under [best], where version 0.1 can still find them.
const BESTS := "best 400"
const SPLITS := "splits 400"
var path := ""
var _file := ConfigFile.new()
var _dirty := false


func load_file(from: String) -> void:
	path = from
	_file = ConfigFile.new()
	if path.is_empty() or not FileAccess.file_exists(path):
		return
	if _file.load(path) != OK:
		# Set an unreadable file aside instead of overwriting it with one result.
		DirAccess.rename_absolute(ProjectSettings.globalize_path(path),ProjectSettings.globalize_path(path+".damaged"))
		_file = ConfigFile.new()


func best(mode: String) -> float:
	return _time(_file.get_value(BESTS,mode,0.0))


func splits(mode: String) -> Array[float]:
	var result: Array[float] = []
	var stored: Variant = _file.get_value(SPLITS,mode,[])
	if stored is Array:
		for value: Variant in stored:
			result.append(_time(value))
	return result


## Returns true for a new personal best.
func submit(mode: String, seconds: float, checkpoints: Array) -> bool:
	if _time(seconds) <= 0 or (best(mode) > 0 and seconds >= best(mode)):
		return false
	_file.set_value(BESTS,mode,seconds)
	_file.set_value(SPLITS,mode,checkpoints)
	_save()
	return true


func knows(tip: String) -> bool:
	return _file.get_value("learned",tip,false) == true


## Tips are learned mid-race. flush() writes them when a pause goes unnoticed.
func learn(tip: String) -> void:
	if not knows(tip):
		_file.set_value("learned",tip,true)
		_dirty = true


func flush() -> void:
	if _dirty:
		_save()


func _time(value: Variant) -> float:
	if (value is float or value is int) and is_finite(value) and value > 0:
		return float(value)
	return 0.0


## Write a complete copy first, so a crash or full disk cannot truncate the bests.
func _save() -> void:
	_dirty = false
	if path.is_empty():
		return
	var draft := path+".new"
	if _file.save(draft) == OK:
		DirAccess.rename_absolute(ProjectSettings.globalize_path(draft),ProjectSettings.globalize_path(path))
