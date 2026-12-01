extends RefCounted
## The F11 menu's icons and sizes (content/look/menu.json): one white line drawing
## a name, made once a session into a texture that stays sharp at any UI scale
## (as RetroUI.check_icon's boxes do). A Button tints it with its icon colours
## (RetroUI.skin, for a button with the "retro_icon_tint" meta), anything else
## with modulate.
##
##   const MenuIcons := preload("res://src/ui/menu_icons.gd")
##   button.icon = MenuIcons.tex("map")
##
## Preloaded, not a class_name (headless runs only learn new class names after an
## import).

const PATH := "res://content/look/menu.json"

static var _cfg: Dictionary = {}
static var _tex: Dictionary = {}        ## name -> Texture2D, or null when there is no such icon


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		var f := FileAccess.open(PATH, FileAccess.READ)
		var d = JSON.parse_string(f.get_as_text()) if f != null else null
		_cfg = d if d is Dictionary else { "icons": {} }
	return _cfg


## A number from menu.json.
static func n(key: String, fallback: float) -> float:
	return float(cfg().get(key, fallback))


static func has(name: String) -> bool:
	return cfg().get("icons", {}).has(name)


## Icon `name` as a texture, icon_px wide; null when menu.json has none by that name.
static func tex(name: String) -> Texture2D:
	if _tex.has(name):
		return _tex[name]
	var body = cfg().get("icons", {}).get(name, null)
	var out: Texture2D = null
	if body is String:
		out = svg(body, int(n("icon_px", 20)), n("stroke", 1.9))
	_tex[name] = out
	return out


## A line drawing (the inside of an SVG on a 24 by 24 grid) as a white texture `px`
## wide, `stroke` thick. The talk card's icons (issue #951) are made the same way.
static func svg(body: String, px: int, stroke: float) -> Texture2D:
	var text := ("<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d' viewBox='0 0 24 24' fill='none' "
			+ "stroke='#fff' stroke-width='%s' stroke-linecap='round' stroke-linejoin='round'>%s</svg>") % [
			px, px, str(stroke), body]
	return DPITexture.create_from_string(text)
