class_name GearHud
extends CanvasLayer
## Gear HUD (M13): an interaction prompt ("[E] Pick up Jetpack") and a short
## toast. No game logic: GearController sets what it shows. Jetpack fuel lives in
## the RetroHud footer.

const INK := Color(0.95, 0.92, 0.85, 0.95)

var prompt: Label
var toast_label: Label
var bar: ProgressBar             ## issue #309: a hold-to-act progress (the console hack); hidden when unused
var boss_label: Label            ## issue #902: a boss's name over its health bar, top of the screen
var boss_bar: ProgressBar
var _toast_left := 0.0
var _queued: Array = []          ## [{ text, secs }] tips waiting for the toast on screen to finish


func _init() -> void:
	name = "GearHud"
	layer = 4


func _ready() -> void:
	prompt = _label(-210.0)
	RetroUI.prompt(prompt)
	toast_label = _label(-250.0)
	toast_label.visible = false
	bar = ProgressBar.new()
	bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bar.position = Vector2(-160, -176)
	bar.size = Vector2(320, 14)
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.step = 0.0
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.visible = false
	RetroUI.skin(bar)
	add_child(bar)
	boss_label = Label.new()
	boss_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	boss_label.position = Vector2(-300, 64)
	boss_label.size = Vector2(600, 24)
	boss_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_label.add_theme_color_override("font_color", INK)
	boss_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	boss_label.add_theme_constant_override("outline_size", 4)
	boss_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_label.visible = false
	add_child(boss_label)
	boss_bar = ProgressBar.new()
	boss_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	boss_bar.position = Vector2(-200, 90)
	boss_bar.size = Vector2(400, 8)
	boss_bar.min_value = 0.0
	boss_bar.max_value = 1.0
	boss_bar.step = 0.0
	boss_bar.show_percentage = false
	boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar.visible = false
	RetroUI.skin(boss_bar)
	boss_bar.add_theme_font_size_override("font_size", 4)   # no text in it: a thin bar
	add_child(boss_bar)


func _label(from_bottom: float) -> Label:
	var l := Label.new()
	l.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	l.position = Vector2(-300, from_bottom)
	l.size = Vector2(600, 28)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", INK)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func set_prompt(text: String) -> void:
	if prompt != null:
		prompt.text = text
		prompt.visible = text != ""


## Issue #309: how far a held action has got, 0..1; below 0 hides the bar.
func set_progress(frac: float) -> void:
	if bar == null:
		return
	bar.visible = frac >= 0.0
	bar.value = clampf(frac, 0.0, 1.0)


## Issue #902: a boss's health bar at the top of the screen, `title` over it; a
## `frac` below 0 hides both.
func set_boss(title: String, frac: float) -> void:
	if boss_bar == null:
		return
	boss_bar.visible = frac >= 0.0
	boss_label.visible = frac >= 0.0
	boss_bar.value = clampf(frac, 0.0, 1.0)
	boss_label.text = title


func toast(text: String, secs: float = 3.0) -> void:
	if toast_label == null or text == "":
		return
	_queued.clear()
	_show(text, secs)


## A tip that follows the toast on screen (a pickup, then what to press); with none
## up it shows at once. A fresh toast() drops whatever was waiting.
func toast_after(text: String, secs: float = 4.0) -> void:
	if toast_label == null or text == "":
		return
	if _toast_left > 0.0:
		_queued.append({ "text": text, "secs": secs })
	else:
		_show(text, secs)


func _show(text: String, secs: float) -> void:
	toast_label.text = text
	toast_label.visible = true
	_toast_left = secs


func _process(dt: float) -> void:
	if _toast_left > 0.0:
		_toast_left -= dt
		if _toast_left <= 0.0:
			if _queued.is_empty():
				toast_label.visible = false
			else:
				var next: Dictionary = _queued.pop_front()
				_show(str(next.text), float(next.secs))
