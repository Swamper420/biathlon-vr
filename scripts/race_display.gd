extends Node3D
## Cache each panel in a texture. A stereo view draws one quad per visible panel.
## Painting lives in ui_menu, ui_hud and ui_results. This node decides when to
## repaint and at what resolution.
const Kit = preload("res://scripts/ui_kit.gd")
const Menu = preload("res://scripts/ui_menu.gd")
const Hud = preload("res://scripts/ui_hud.gd")
const Results = preload("res://scripts/ui_results.gd")
const Pointer = preload("res://scripts/ui_pointer.gd")
const HUD_SCALE := .00164
## Texture pixels per panel pixel in a headset. Desktop follows the window.
const VR_DETAIL := 1.25
const SUPERSAMPLE := 1.4
const DESKTOP_HUD := 1.2
const DESKTOP_RESULTS := 1.4
var surface := SubViewport.new()
var canvas := Control.new()
var content := {}
var menu := false
var watch := false
var pages := Menu.new()
var pointer: Pointer
## Live numbers for the HUD. Values passed to update_panel take precedence.
var source: Callable
var repaints := 0
var _hud := Hud.new()
var _results := Results.new()
var _view := {}
var _quad := QuadMesh.new()
var _size := Vector2.ZERO
var _buttons: Array[DiegeticButton] = []


func build(is_menu: bool, depth_tested := false) -> void:
	menu = is_menu
	watch = depth_tested
	var kit := Kit.new(canvas)
	pages.kit = kit
	_hud.kit = kit
	_results.kit = kit
	surface.disable_3d = true
	surface.transparent_bg = true
	surface.msaa_2d = Viewport.MSAA_4X
	surface.size_2d_override_stretch = true
	surface.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(surface)
	surface.add_child(canvas)
	canvas.draw.connect(_paint)
	_fit(Menu.SIZE if menu else (Hud.WATCH if watch else Hud.SIZE))
	var face := MeshInstance3D.new()
	face.mesh = _quad
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# The texture was blended over nothing, so its colors already include alpha.
	material.blend_mode = BaseMaterial3D.BLEND_MODE_PREMULT_ALPHA
	material.albedo_texture = surface.get_texture()
	material.disable_fog = true
	material.no_depth_test = (not menu) and (not depth_tested)
	material.render_priority = 2 if depth_tested else 12
	face.material_override = material
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(face)
	visibility_changed.connect(_shown)


## Match the texture to the size on screen. Text sampled far below its own
## resolution shimmers, and there are no mipmaps for a live texture.
func _fit(size: Vector2) -> void:
	_size = size
	surface.size_2d_override = Vector2i(size)
	var pixel := Menu.SCALE if menu else HUD_SCALE
	var detail := VR_DETAIL
	if watch:
		pixel = Hud.WATCH_METRES/Hud.WATCH.x
		detail = 1.0
	elif not get_viewport().use_xr:
		# A monitor covers less of the view than a headset, so race panels grow.
		if not menu:
			pixel *= DESKTOP_HUD if size == Hud.SIZE else DESKTOP_RESULTS
		var distance := maxf(1.0,absf(position.dot(basis.z))) if menu else 2.0
		detail = clampf(get_window().size.y*pixel/(1.53*distance)*SUPERSAMPLE,.5,1.6)
	_quad.size = size*pixel
	var pixels := Vector2i((size*detail).ceil())
	if surface.size != pixels:
		surface.size = pixels


func update_panel(values: Dictionary) -> void:
	content = values
	if not menu and source.is_valid():
		content.merge(source.call())
	var finished := content.has("results")
	var next := pages.digest(content) if menu else (content if finished else _hud.digest(content))
	if _view == next:
		return
	_view = next
	if menu:
		_sync_buttons()
	_fit(Menu.SIZE if menu else (Hud.WATCH if watch else (Results.SIZE if finished else Hud.SIZE)))
	canvas.queue_redraw()
	surface.render_target_update_mode = SubViewport.UPDATE_ONCE


func _paint() -> void:
	if _view.is_empty():
		return
	repaints += 1
	if menu:
		pages.paint(_view)
	elif _view.has("results"):
		_results.paint(_view)
	else:
		_hud.paint(_view)


# Menu interaction

func add_button(button: DiegeticButton) -> void:
	_buttons.append(button)
	add_child(button)


func add_pointer() -> void:
	pointer = Pointer.new()
	add_child(pointer)
	pointer.build()


func aim(hand: XRController3D) -> void:
	pointer.aim(hand.global_transform,global_transform,_quad.size,hand.get_is_active())


func open(page: String) -> void:
	pages.open(page)
	_sync_buttons()


func navigate(keycode: int) -> void:
	pages.navigate(keycode,content)


func is_locked(id: String) -> bool:
	return id in content.get("locked",[])


func _shown() -> void:
	if menu:
		if not is_visible_in_tree():
			pages.open("main")
		_sync_buttons()


func _sync_buttons() -> void:
	var live := pages.visible_buttons(content) if is_visible_in_tree() else {}
	for button in _buttons:
		button.set_active(button.page == pages.page and live.has(button.action_id))
