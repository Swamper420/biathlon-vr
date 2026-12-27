class_name GameSettings
extends RefCounted
## Player preferences shared by every module. Every option is a small integer
## so the menu can cycle it. Nothing touches the disk until load_file() is called.

const PATH := "user://biathlon_settings.cfg"
## key: [menu caption, option names, default index]
const OPTIONS := {
	"difficulty": ["Rivals", ["Easy", "Normal", "Hard"], 1],
	"conditions": ["Conditions", ["Clear", "Golden hour", "Snowfall", "Night"], 0],
	"quality": ["Graphics", ["Performance", "High"], 1],
	# Off is the real thing: no floating text, only what an athlete could see, hear and feel.
	"race_aids": ["Race aids", ["Off", "On"], 0],
	"aim_assist": ["Aim assist", ["Off", "On"], 0],
	"turning": ["Turning", ["Snap", "Smooth"], 0],
	"vignette": ["Comfort vignette", ["Off", "On"], 0],
	"master": ["Volume", ["0%", "25%", "50%", "75%", "100%"], 4],
	"music": ["Music", ["0%", "25%", "50%", "75%", "100%"], 2],
	"crowd": ["Crowd", ["0%", "25%", "50%", "75%", "100%"], 3],
}
## Body height in centimetres. Zero trusts the headset.
const HEIGHTS := Vector2i(120, 215)
const CROWN := .11 # metres from the eyes to the top of the head
static var values := {}
static var _persistent := false


static func is_standalone_platform() -> bool:
	if OS.get_name() == "Android":
		return true
	var arch := Engine.get_architecture_name().to_lower()
	return arch.begins_with("arm") or arch.begins_with("aarch")


static func _default_value(key: String) -> int:
	if key == "quality" and is_standalone_platform():
		return 0
	return OPTIONS[key][2]


static func value(key: String) -> int:
	return values.get(key, _default_value(key))


static func ratio(key: String) -> float:
	return value(key) / float(OPTIONS[key][1].size() - 1)


static func label(key: String) -> String:
	return OPTIONS[key][1][value(key)]


static func height() -> int:
	return values.get("height", 0)


static func set_height(centimetres: int) -> void:
	values.height = clampi(centimetres, HEIGHTS.x, HEIGHTS.y) if centimetres > 0 else 0
	save_file()


static func eye_height() -> float:
	return height() * .01 - CROWN


static func cycle(key: String, step := 1) -> void:
	values[key] = posmod(value(key) + step, OPTIONS[key][1].size())
	save_file()


static func load_file() -> void:
	_persistent = true
	var file := ConfigFile.new()
	if file.load(PATH) != OK:
		return
	for key: String in OPTIONS:
		var stored: Variant = file.get_value("settings", key, _default_value(key))
		if stored is int:
			values[key] = clampi(stored, 0, OPTIONS[key][1].size() - 1)
	var tall: Variant = file.get_value("settings", "height", 0)
	if tall is int and tall > 0:
		values.height = clampi(tall, HEIGHTS.x, HEIGHTS.y)


static func save_file() -> void:
	if not _persistent:
		return
	var file := ConfigFile.new()
	for key: String in OPTIONS:
		file.set_value("settings", key, value(key))
	file.set_value("settings", "height", height())
	file.save(PATH)
