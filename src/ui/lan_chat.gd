extends CanvasLayer
## LAN world chat, bottom left, over the minimap. [Enter] opens a line, type, [Enter] sends it to
## everyone in the game ([Esc] drops it). Each new line, yours or anyone's, shows
## the last chat_lines lines for chat_show_s seconds, then they fade over
## chat_fade_s; while you type they stay up. Each player's name has its own
## colour, the same on every screen (the host gives it: NetLink.chat_color).
##
## Lives under NetLink, so it is only there in a LAN game and outlives the town
## reloading. While the line is open your keys type, not walk or shoot: every
## action is let go after each key (the body, guns and ship read Input directly),
## and the town's _unhandled_input keys never see them (the line takes them).
## Only opens when nothing else has the mouse (no menu, panel or talk is up).
##
## Numbers and words: content/core/flow/lan.json (chat_*, labels.chat_prompt).

signal sent(text: String)

const LEFT := 24.0
const WIDTH := 560.0
const FONT_SIZE := 18

var lines: Array = []             ## [{ name, color, text }], newest last, at most chat_lines
var typing := false
var show_left := 0.0              ## seconds until the lines are gone (the fade is the tail)
var _box: VBoxContainer
var _lines_box: VBoxContainer
var _rows: Array = []             ## RichTextLabel per line
var _field: LineEdit


func _ready() -> void:
	layer = 6                      # over the HUD (4-5), under menus and panels
	process_mode = Node.PROCESS_MODE_ALWAYS
	_box = VBoxContainer.new()
	_box.anchor_left = 0.0
	_box.anchor_right = 0.0
	_box.anchor_top = 1.0
	_box.anchor_bottom = 1.0
	_box.offset_left = LEFT
	_box.offset_right = LEFT + WIDTH
	_box.offset_bottom = -from_bottom()
	_box.offset_top = -from_bottom()
	_box.grow_vertical = Control.GROW_DIRECTION_BEGIN       # new lines push up
	_box.alignment = BoxContainer.ALIGNMENT_END
	_box.add_theme_constant_override("separation", 4)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	_lines_box = VBoxContainer.new()
	_lines_box.add_theme_constant_override("separation", 2)
	_lines_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(_lines_box)
	for i in max_lines():
		var r := RichTextLabel.new()
		r.bbcode_enabled = true
		r.fit_content = true
		r.scroll_active = false
		r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		r.custom_minimum_size = Vector2(WIDTH, 0)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.add_theme_font_size_override("normal_font_size", FONT_SIZE)
		r.add_theme_font_size_override("bold_font_size", FONT_SIZE)
		RetroUI.skin(r)
		r.visible = false
		_lines_box.add_child(r)
		_rows.append(r)
	_field = LineEdit.new()
	_field.max_length = int(NetSession.n("chat_max", 120))
	_field.placeholder_text = NetSession.label("chat_prompt")
	_field.custom_minimum_size = Vector2(WIDTH, 0)
	_field.add_theme_font_size_override("font_size", FONT_SIZE)
	_field.context_menu_enabled = false
	RetroUI.skin(_field)
	_field.visible = false
	_box.add_child(_field)
	_lines_box.modulate.a = 0.0


## Clear of the footer, the flight HUD's meters and the minimap at its biggest.
static func from_bottom() -> float:
	return maxf(120.0, Minimap.top_px())


static func max_lines() -> int:
	return maxi(int(NetSession.n("chat_lines", 3)), 1)


## A line said by `who` (in `color`): it goes on the bottom, the oldest past
## chat_lines goes, and the last few show again for chat_show_s.
func hear(who: String, color: Color, text: String) -> void:
	lines.append({ "name": who, "color": color, "text": text })
	while lines.size() > max_lines():
		lines.pop_front()
	_refresh()
	show_left = NetSession.n("chat_show_s", 5.0) + NetSession.n("chat_fade_s", 1.0)
	_fade()


## How much of the lines shows now, 0..1 (1 while typing).
func alpha() -> float:
	return _lines_box.modulate.a if _lines_box != null else 0.0


func _refresh() -> void:
	for i in _rows.size():
		var r: RichTextLabel = _rows[i]
		if i < lines.size():
			var l: Dictionary = lines[i]
			r.text = "[color=#%s]%s[/color]: %s" % [(l.color as Color).to_html(false), _safe(str(l.name)), _safe(str(l.text))]
			r.visible = true
		else:
			r.visible = false


## Typed text shown as typed: a "[" opens no tag.
static func _safe(s: String) -> String:
	return s.replace("[", "[lb]")


func _process(dt: float) -> void:
	if show_left > 0.0:
		show_left = maxf(show_left - dt, 0.0)
	_fade()


func _fade() -> void:
	if _lines_box == null:
		return
	var fade := maxf(NetSession.n("chat_fade_s", 1.0), 0.01)
	_lines_box.modulate.a = 1.0 if typing else clampf(show_left / fade, 0.0, 1.0)


# ------------------------------------------------------------------ typing

## Nothing else has the keys: in the town or a ship, no menu, panel or talk up
## (they all free the mouse), the game not paused.
func can_open() -> bool:
	if typing or not is_inside_tree() or get_tree().paused or DroidMenu.any_open():
		return false
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func open() -> void:
	if typing:
		return
	typing = true
	_field.text = ""
	_field.visible = true
	_field.grab_focus()
	_let_go()
	_fade()


func close() -> void:
	if not typing:
		return
	typing = false
	_field.release_focus()
	_field.visible = false
	_field.text = ""
	_let_go()
	_fade()


## Send what is typed (nothing typed: just close).
func submit() -> void:
	var text := NetSession.clean_chat(_field.text)
	close()
	if text != "":
		sent.emit(text)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and InputMap.has_action("chat") and event.is_action_pressed("chat") and can_open():
		open()
		get_viewport().set_input_as_handled()


## Runs before the town's own _input and before the line itself, so Enter and Esc
## are ours, and every key lets go of every action the moment it lands.
func _input(event: InputEvent) -> void:
	if not typing:
		return
	if event is InputEventKey:
		var k := (event as InputEventKey).keycode
		if event.pressed and not event.echo and k in [KEY_ENTER, KEY_KP_ENTER]:
			submit()
			get_viewport().set_input_as_handled()
		elif event.pressed and k == KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()
		_let_go()
	elif event is InputEventMouseButton:
		_let_go()                  # no shooting, no aiming while typing
		get_viewport().set_input_as_handled()


## Every action up: whatever the keys just did, the player, the guns and the ship
## see nothing pressed (they read Input themselves, not events).
func _let_go() -> void:
	for a in InputMap.get_actions():
		if Input.is_action_pressed(a):
			Input.action_release(a)


func _exit_tree() -> void:
	if typing:
		typing = false
		_let_go()
