class_name ControlPrefs
extends RefCounted
## How the controls behave, kept per machine (user://settings/controls.cfg).
##
##   sneak_toggle() / set_sneak_toggle(on)
##       Sneak (the crouch key) as a toggle: press to crouch, press again to
##       stand, and a sprint slide ends crouched. Off (the default) it is held:
##       hold to crouch, and a slide ends standing.

const SETTINGS_PATH := "user://settings/controls.cfg"

static var _loaded := false
static var _sneak_toggle := false


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		_sneak_toggle = bool(cfg.get_value("sneak", "toggle", false))


static func sneak_toggle() -> bool:
	_load()
	return _sneak_toggle


static func set_sneak_toggle(on: bool) -> void:
	_load()
	_sneak_toggle = on
	DirAccess.make_dir_recursive_absolute(SETTINGS_PATH.get_base_dir())
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("sneak", "toggle", on)
	cfg.save(SETTINGS_PATH)
