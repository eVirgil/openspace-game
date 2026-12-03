class_name TalkCard
extends DroidMenu
## Issue #951: the talk card. Every seller and NPC opens this small card at the left
## edge, in the spirit of T-89's tutorial card (TutorialCard): their name, one line
## of what they say, and the choices under it. The world stays in view.
##
## It takes the same options as DroidMenu (callers hand it the same arrays, and
## the same choose / rows / selected work for the tests), and shows them one of
## three ways:
##   tiles    a few square tiles, an icon and one word each (Chat, Buy, Sell, Work,
##            Upgrade...): every row has a tile in content/look/talk.json "tiles"
##            (by id, or an id prefix ending in ':') or an "icon" of its own. The
##            picked tile's full text ("Patch up your Kaldor  (120 cr)") is a line
##            under them.
##   choices  two to four short lines (yes / no, go on / skip): rows with no tile
##            that are not goods.
##   cards    goods: a row of type tabs (the "heading" rows: a ship's class, an
##            item's kind, a stall's sections) and under them the picked type's
##            cards, each a silhouette ("art"), a name ("name", else the text less
##            its price) and a price ("price", else the "(400 cr)" in the text).
##            Only the picked card shows more ("detail", "flag", a big "preview"
##            picture: the armour's helmet in its colour) and its button
##            ("verb", else content/core/talk.json "verbs" by the id's start). Rows
##            before the first heading with a tile (Talk) are small buttons over the
##            tabs; others (a job's goods) are cards over the tabs.
## A picture may sit under what they say (set_figure: a rival racer's course map).
## A "back" row is not shown: Esc and Backspace pick it (one step back). With no back
## row Esc walks away. A note row ("nothing to sell") is a dim line.
##
## Keys: W/S (and A/D on tiles) move the highlight, Q/E or Tab switch the type,
## A/D move between a card's buttons (else switch the type), Enter picks, Shift+Enter
## the row's "alt". The mouse is free while it is up: click a tile, a tab, a card,
## its button.

const LOOK_PATH := "res://content/look/talk.json"
const WORDS_PATH := "res://content/core/talk.json"
const MenuIconsT := preload("res://src/ui/menu_icons.gd")
const DIM := Color(0.95, 0.92, 0.85, 0.55)
const POOR := Color("#e07060")        ## coloured, so RetroSkin leaves it be
const GAIN := Color("#6ee07a")

static var _look: Dictionary = {}
static var _words: Dictionary = {}
static var _tex: Dictionary = {}      ## "name@px" or a path -> Texture2D (null when none)

var mode := "tiles"                   ## "tiles", "choices" or "cards"
var tab := -1                         ## the heading row whose cards show (-1: no tabs)
var tabs: Array = []                  ## the heading rows, in order
var _cells: Dictionary = {}           ## option index -> its Control (tile, choice, card)
var _extra: Dictionary = {}           ## card index -> { detail: Label, btns: [Button], price: Label }
var _tab_btns: Dictionary = {}        ## heading index -> Button
var _sub: Label
var _chips: HFlowContainer
var _pinned: VBoxContainer
var _tab_row: HFlowContainer
var _caption: Label
var _width := 352.0
var figure: Control                   ## the picture under the body (set_figure), or null
var _figure_box: CenterContainer


func _init() -> void:
	name = "TalkCard"
	layer = 8


# ------------------------------------------------------------------ data

static func look() -> Dictionary:
	if _look.is_empty():
		_look = _read(LOOK_PATH)
	return _look


static func words() -> Dictionary:
	if _words.is_empty():
		_words = _read(WORDS_PATH)
	return _words


static func _read(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text()) if f != null else null
	return d if d is Dictionary else {}


static func num(key: String, fallback: float) -> float:
	return float(look().get(key, fallback))


## A word from content/core/talk.json: a tile's or a type's ("words"), else one of
## its lines by name; `key` itself when it has none.
static func word(key: String) -> String:
	var w: Dictionary = words().get("words", {})
	if w.has(key):
		return str(w[key])
	var v = words().get(key, key)
	return v if v is String else key


## The tile (icon name) for option id `id`: by the id itself, else the longest
## prefix ending in ':' that starts it. "" when it has none.
static func tile_of(id: String) -> String:
	var t: Dictionary = look().get("tiles", {})
	if t.has(id):
		return str(t[id])
	var best := ""
	var got := ""
	for k in t:
		var key := str(k)
		if key.ends_with(":") and id.begins_with(key) and key.length() > best.length():
			best = key
			got = str(t[k])
	return got


## Icon `name` (content/look/talk.json, else the F11 menu's) as a white texture
## `px` wide; a "res://" path loads that picture instead. null when there is none.
static func icon(name: String, px: int) -> Texture2D:
	if name == "":
		return null
	var key := name if name.begins_with("res://") else "%s@%d" % [name, px]
	if _tex.has(key):
		return _tex[key]
	var out: Texture2D = null
	if name.begins_with("res://"):
		out = load(name) if ResourceLoader.exists(name) else null
	else:
		var body = look().get("icons", {}).get(name, MenuIconsT.cfg().get("icons", {}).get(name, null))
		if body is String:
			out = MenuIconsT.svg(body, px, num("stroke", 1.8))
	_tex[key] = out
	return out


## The button word on a card: its "verb", else by the start of its id.
static func verb_of(o: Dictionary) -> String:
	if str(o.get("verb", "")) != "":
		return str(o.verb)
	var v: Dictionary = words().get("verbs", {})
	var id := str(o.get("id", ""))
	if v.has(id):
		return str(v[id])
	for k in v:
		if str(k).ends_with(":") and id.begins_with(str(k)):
			return str(v[k])
	return str(v.get("default", "Choose"))


## A card's price and name: "price"/"name" if the row has them, else split from
## its text: "Buy a rifle  (400 cr, you have 50)" -> 400, "Buy a rifle".
## Returns { name, price (int, or null), gain (true for "+400 cr") }.
static func price_of(o: Dictionary) -> Dictionary:
	var text := str(o.get("text", ""))
	var re := RegEx.new()
	re.compile("\\s*\\(\\s*([+]?)\\s*([0-9][0-9,]*)\\s*cr\\b[^)]*\\)")
	var m := re.search(text)
	var out := { "name": str(o.get("name", text)), "price": null, "gain": false }
	if o.has("price"):
		out.price = int(o.price)
		out.gain = bool(o.get("gain", false))
	elif m != null:
		out.price = int(m.get_string(2).replace(",", ""))
		out.gain = m.get_string(1) == "+"
	out["detail"] = ""
	if not o.has("name") and m != null:
		var tail := text.substr(m.get_end()).strip_edges()
		out.name = text.substr(0, m.get_start()).strip_edges()
		if tail.begins_with(":") or tail.begins_with("-"):
			out.detail = tail.substr(1).strip_edges()     # "Overcharged cells  (150 cr): hits harder"
		elif tail != "":
			out.name = (str(out.name) + " " + tail).strip_edges()
	return out


# ------------------------------------------------------------------ build

## A flat list of goods (a fence's stall: what he buys, what he sells, his offers)
## gets type tabs by its cards' buttons (Sell, Buy...): content/core/talk.json
## "verb_tabs" names them. Rows with a tile (Talk) and a job's goods stay over the
## tabs, notes with them, Back last. A list with headings of its own is left be.
func open(title: String, opts: Array, pick: Callable, body: String = "", keep_cursor: bool = false) -> void:
	if not keep_cursor:
		set_figure(null)                  # a picture belongs to the card it was set on
	super.open(title, auto_tabs(opts), pick, body, keep_cursor)


## A picture under what they say (a rival's course map, RaceCourseView), or null
## for none. Set after open(); a fresh open() clears it.
func set_figure(c: Control) -> void:
	figure = c
	if _figure_box == null:
		return
	for old in _figure_box.get_children():
		_figure_box.remove_child(old)
		old.queue_free()
	_figure_box.visible = c != null
	if c != null:
		_figure_box.add_child(c)
	if panel != null and panel.visible:
		_fit()


## How big a picture may be: the card's inside width, and figure_max_h of the
## screen's height (a short window keeps the choices on screen).
func figure_size() -> Vector2:
	var vp := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1920, 1080)
	return Vector2(maxf(num("card_w", 352) - 28.0, 200.0), maxf(vp.y * num("figure_max_h", 0.28), 90.0))


static func auto_tabs(opts: Array) -> Array:
	if opts.any(func(o): return bool(o.get("heading", false))):
		return opts
	var top: Array = []
	var tail: Array = []
	var groups := {}
	var order: Array = []
	for o in opts:
		var id := str(o.get("id", ""))
		if bool(o.get("note", false)) or bool(o.get("job", false)) or tile_of(id) != "" or id == "":
			top.append(o)
		elif id == "back":
			tail.append(o)
		else:
			var v := verb_of(o)
			if not groups.has(v):
				groups[v] = []
				order.append(v)
			groups[v].append(o)
	if order.size() < 2:
		return opts
	var names: Dictionary = words().get("verb_tabs", {})
	var out: Array = top.duplicate()
	for v in order:
		out.append({ "id": "", "heading": true, "text": str(names.get(v, v)) })
		out += groups[v]
	return out + tail


func _ready() -> void:
	panel = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	title_label = _label(18, AMBER)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	title_label.clip_text = true
	head.add_child(title_label)
	_sub = _label(13, DIM)
	_sub.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.add_child(_sub)
	body_label = _label(15, INK)
	box.add_child(body_label)
	_figure_box = CenterContainer.new()
	_figure_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_figure_box.visible = false
	box.add_child(_figure_box)
	_chips = HFlowContainer.new()
	_chips.add_theme_constant_override("h_separation", 6)
	box.add_child(_chips)
	_pinned = VBoxContainer.new()
	_pinned.add_theme_constant_override("separation", 3)
	box.add_child(_pinned)
	_tab_row = HFlowContainer.new()
	_tab_row.add_theme_constant_override("h_separation", 4)
	_tab_row.add_theme_constant_override("v_separation", 4)
	box.add_child(_tab_row)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 3)
	scroll.add_child(list)
	_caption = _label(13, DIM)
	box.add_child(_caption)
	hint = _label(12, Color(INK, 0.5))
	box.add_child(hint)
	_cursor_box = StyleBoxFlat.new()
	_row_box = StyleBoxEmpty.new()
	panel.visible = false


func _label(size: int, color: Color) -> Label:
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _wants_mouse() -> bool:
	return true


## Row `i` is a "back" row kept off the card (Esc picks it): any back row while
## there is something else to pick.
func hidden(i: int) -> bool:
	if i < 0 or i >= options.size() or str(options[i].id) != "back":
		return false
	for j in options.size():
		if j != i and pickable(j) and str(options[j].id) != "back":
			return true
	return false


## The tile row `i` shows as ("" for none): its own "icon" (a name), else by id.
func tile_icon(i: int) -> String:
	var o: Dictionary = options[i]
	var own := str(o.get("icon", ""))
	if own != "" and not own.begins_with("res://"):
		return own
	return tile_of(str(o.id))


## Goods: a row with a price, a picture, or an id a card button names (buy:, sell:...).
func _goods(i: int) -> bool:
	var o: Dictionary = options[i]
	if o.has("price") or o.has("art") or o.has("detail"):
		return true
	if price_of(o).price != null:
		return true
	return verb_of(o) != str(words().get("verbs", {}).get("default", "Choose"))


func _pick_mode() -> String:
	var picks: Array = []
	var head := false
	for i in options.size():
		if bool(options[i].get("heading", false)):
			head = true
		elif pickable(i) and not hidden(i):
			picks.append(i)
	if head or picks.is_empty():
		return "cards"
	if picks.size() <= 9 and picks.all(func(i): return tile_icon(i) != ""):
		return "tiles"
	if picks.size() <= 4 and not picks.any(func(i): return _goods(i)):
		return "choices"
	return "cards"


## The heading row over row `i` (-1 for a row before the first heading).
func tab_of(i: int) -> int:
	for j in range(mini(i, options.size() - 1), -1, -1):
		if bool(options[j].get("heading", false)):
			return j
	return -1


## Row `i` shows on the card now (in cards mode: over the tabs, or in the picked tab).
func visible_row(i: int) -> bool:
	if i < 0 or i >= options.size() or hidden(i) or bool(options[i].get("heading", false)):
		return false
	if mode != "cards":
		return true
	var t := tab_of(i)
	return t == -1 or t == tab


## The rows the highlight steps through, in order: what shows and can be picked.
func steps() -> Array:
	var out: Array = []
	if mode == "cards":
		for i in options.size():      # the small buttons and pinned cards first
			if pickable(i) and visible_row(i) and tab_of(i) == -1:
				out.append(i)
		for i in options.size():
			if pickable(i) and visible_row(i) and tab_of(i) != -1:
				out.append(i)
		return out
	for i in options.size():
		if pickable(i) and visible_row(i):
			out.append(i)
	return out


func _build(title: String, body: String) -> void:
	var parts := title.split("  -  ", false, 1)
	title_label.text = parts[0] if parts.size() > 0 else title
	_sub.text = parts[1] if parts.size() > 1 else ""
	body_label.text = body
	body_label.visible = body != ""
	for holder in [list, _chips, _pinned, _tab_row]:
		for c in holder.get_children():
			holder.remove_child(c)
			c.queue_free()                   # not free(): RetroSkin may still have it queued
	_cells.clear()
	_extra.clear()
	_tab_btns.clear()
	_rows.clear()
	mode = _pick_mode()
	tabs.clear()
	for i in options.size():
		if bool(options[i].get("heading", false)):
			tabs.append(i)
	tab = -1
	if mode == "cards" and not tabs.is_empty():
		tab = tab_of(selected) if tab_of(selected) != -1 else tabs[0]
	if hidden(selected) or not pickable(selected):
		var s := steps()
		selected = s[0] if not s.is_empty() else selected
	_width = num("cards_w", 420) if mode == "cards" else num("card_w", 352)
	match mode:
		"tiles":
			_build_tiles()
		"choices":
			_build_choices()
		_:
			_build_cards()
	_fit()
	_show_cursor()


func _build_tiles() -> void:
	var grid := GridContainer.new()
	grid.columns = int(num("tile_cols", 3))
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	list.add_child(grid)
	var ts: Array = look().get("tile", [100, 74])
	for i in options.size():
		if not visible_row(i):
			continue
		if not pickable(i):
			continue
		var b := _button(_tile_word(i), icon(tile_icon(i), int(num("tile_icon", 30))))
		b.custom_minimum_size = Vector2(float(ts[0]), float(ts[1]))
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.pressed.connect(choose.bind(str(options[i].id)))
		b.mouse_entered.connect(_point.bind(i, 0))
		if bool(options[i].get("job", false)):
			b.set_meta("talk_job", true)
		grid.add_child(b)
		_cells[i] = b
	for i in options.size():
		if bool(options[i].get("note", false)):
			list.add_child(_note(str(options[i].text)))


func _tile_word(i: int) -> String:
	var o: Dictionary = options[i]
	if str(o.get("tile", "")) != "":
		return str(o.tile)
	return word(tile_icon(i))


func _build_choices() -> void:
	for i in options.size():
		if not visible_row(i):
			continue
		if not pickable(i):
			list.add_child(_note(str(options[i].text)))
			continue
		var b := _button(str(options[i].text), null)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(choose.bind(str(options[i].id)))
		b.mouse_entered.connect(_point.bind(i, 0))
		list.add_child(b)
		_cells[i] = b


func _build_cards() -> void:
	for i in options.size():
		if bool(options[i].get("heading", false)):
			_tab_button(i)
			continue
		if hidden(i):
			continue
		var top := tab_of(i) == -1
		if not pickable(i):
			if top:
				_pinned.add_child(_note(str(options[i].text)))
			elif tab_of(i) == tab:
				list.add_child(_note(str(options[i].text)))
			continue
		if top and tile_icon(i) != "":
			var chip := _button(_tile_word(i), icon(tile_icon(i), int(num("chip_icon", 18))))
			chip.pressed.connect(choose.bind(str(options[i].id)))
			_chips.add_child(chip)
			_cells[i] = chip
			continue
		if not top and tab_of(i) != tab:
			continue
		var card := _card(i)
		(_pinned if top else list).add_child(card)
		_cells[i] = card
	_tab_row.visible = tabs.size() > 1
	_chips.visible = _chips.get_child_count() > 0
	_pinned.visible = _pinned.get_child_count() > 0


func _tab_button(i: int) -> void:
	var o: Dictionary = options[i]
	var name := str(o.get("icon", ""))
	if name == "":
		name = str(look().get("tabs", {}).get(str(o.text), ""))
	var b := _button(str(o.text), icon(name, int(num("tab_icon", 22))))
	b.add_theme_constant_override("icon_max_width", int(num("tab_icon", 22)) + 8)   # a ship's picture, not its full size
	b.pressed.connect(_show_tab.bind(i))
	_tab_row.add_child(b)
	_tab_btns[i] = b


## One card: its picture, name and price on a line; under them, only while it is
## picked, its detail, flag and button(s).
func _card(i: int) -> Control:
	var o: Dictionary = options[i]
	var box := PanelContainer.new()
	box.set_meta("retro_off", true)
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.gui_input.connect(_card_input.bind(i))
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 3)
	box.add_child(v)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 8)
	v.add_child(line)
	var art_px := num("card_art", 40)
	var art := str(o.get("art", ""))
	if art != "":
		var r := TextureRect.new()
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.custom_minimum_size = Vector2(art_px, art_px)
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		r.texture = icon(art, int(art_px))
		line.add_child(r)
	var p := price_of(o)
	var name := _label(16, JOB_GREEN if bool(o.get("job", false)) else INK)
	name.text = str(p.name)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(name)
	var price := _label(15, INK)
	price.autowrap_mode = TextServer.AUTOWRAP_OFF
	price.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if p.price != null:
		price.text = ("+%s cr" if bool(p.gain) else "%s cr") % _thousands(int(p.price))
		if bool(p.gain):
			price.add_theme_color_override("font_color", GAIN)
		elif verb_of(o) == str(words().get("verbs", {}).get("buy:", "Buy")) and int(p.price) > WorldState.credits:
			price.add_theme_color_override("font_color", POOR)
	line.add_child(price)
	var more := []
	if str(o.get("flag", "")) != "":
		more.append(str(o.flag))
	if str(o.get("detail", p.detail)) != "":
		more.append(str(o.get("detail", p.detail)))
	var detail := _label(13, DIM)
	detail.text = "\n".join(PackedStringArray(more))
	detail.visible = false
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 4)
	row.visible = false
	var big: Control = null
	if str(o.get("preview", "")) != "":
		# A big picture on the picked card, its detail and buttons beside it (the
		# fences' armour: its helmet in its colour, so you see it before you buy).
		big = HBoxContainer.new()
		big.mouse_filter = Control.MOUSE_FILTER_IGNORE
		big.add_theme_constant_override("separation", 8)
		big.visible = false
		var pic := TextureRect.new()
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic.custom_minimum_size = Vector2.ONE * num("card_preview", 112)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.texture = icon(str(o.preview), int(num("card_preview", 112)))
		big.add_child(pic)
		var side := VBoxContainer.new()
		side.mouse_filter = Control.MOUSE_FILTER_IGNORE
		side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		side.alignment = BoxContainer.ALIGNMENT_END
		big.add_child(side)
		side.add_child(detail)
		side.add_child(row)
		v.add_child(big)
	else:
		v.add_child(detail)
		v.add_child(row)
	var btns: Array = []
	var defs: Array = o.get("buttons", [])
	if defs.is_empty():
		defs = [{ "id": str(o.id), "text": verb_of(o) }]
	for d in defs:
		var b := _button(str(d.text), null)
		b.custom_minimum_size.x = 96
		b.pressed.connect(choose.bind(str(d.id)))
		row.add_child(b)
		btns.append(b)
	_extra[i] = { "detail": detail, "row": row, "btns": btns, "name": name, "price": price, "art": art != "", "big": big }
	return box


static func _thousands(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if n < 0 else "") + s + out


func _note(text: String) -> Label:
	var l := _label(14, DIM)
	l.text = text
	return l


func _button(text: String, tex: Texture2D) -> Button:
	var b := Button.new()
	b.set_meta("retro_off", true)        # lit by _show_cursor, not RetroSkin
	b.text = text
	b.icon = tex
	b.focus_mode = Control.FOCUS_NONE    # the keys stay the card's
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_font_override("font", RetroUI.font("Bold"))
	_style(b, false)
	return b


## A button: filled in the HUD colour with dark text under the highlight, dark
## glass with a thin rim otherwise (its icon follows the text).
func _style(b: Button, on: bool) -> void:
	var a := RetroUI.accent
	var sb: StyleBoxFlat
	if on:
		sb = StyleBoxFlat.new()
		sb.bg_color = a
		sb.set_content_margin_all(6.0)
		sb.set_corner_radius_all(3)
	else:
		sb = RetroUI.box(0.85, 1, 6.0)
		sb.shadow_size = 0
	for k in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(k, sb)
	var ink := Color.BLACK if on else (JOB_GREEN if b.has_meta("talk_job") else a)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, ink)
	for k in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
		b.add_theme_color_override(k, ink)


func _fit() -> void:
	if panel == null:
		return
	var vp := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1920, 1080)
	var edge := num("edge", 24)
	var w := maxf(minf(_width, vp.x * 0.5 - edge - num("half_gap", 16)), 220.0)   # clear of the crosshair
	panel.offset_left = edge
	panel.offset_right = edge + w
	var inner := w - 28.0
	for l in [body_label, _caption, hint]:
		l.custom_minimum_size.x = inner
		l.size.x = inner
	for i in _extra:
		var e: Dictionary = _extra[i]
		var pw: float = (e.price as Control).get_combined_minimum_size().x
		var tw: float = inner - 16.0 - 20.0 - (num("card_art", 40) + 8.0 if bool(e.art) else 0.0) - pw - 8.0
		e.name.custom_minimum_size.x = maxf(tw, 60.0)
		e.detail.custom_minimum_size.x = inner - 36.0 - (num("card_preview", 112) + 8.0 if e.big != null else 0.0)
	var ts: Array = look().get("tile", [96, 66])
	var cols := int(num("tile_cols", 3))
	var tile_w := minf(float(ts[0]), (inner - 6.0 * (cols - 1) - 2.0) / cols)
	for i in _cells:
		var c: Control = _cells[i]
		if c is Button and mode == "choices":
			c.custom_minimum_size.x = inner - 16.0
		elif c is Button and mode == "tiles":
			c.custom_minimum_size.x = tile_w
	var h := list.get_combined_minimum_size().y
	var rest := 0.0
	for c in panel.get_child(0).get_children():
		if c != scroll and (c as Control).visible:
			rest += (c as Control).get_combined_minimum_size().y + 6.0
	var room := clampf(vp.y * 0.9 - rest - 40.0, 80.0, num("list_max_h", 300) if mode == "cards" else 1000.0)
	scroll.custom_minimum_size = Vector2(inner, minf(maxf(h, _keep_h), room))
	var ph := panel.get_combined_minimum_size().y
	panel.offset_top = -ph * 0.5
	panel.offset_bottom = ph * 0.5


# ------------------------------------------------------------------ the highlight

func _show_cursor() -> void:
	var lit := button_at()
	for i in _cells:
		var c: Control = _cells[i]
		var on: bool = i == selected
		if c is Button:
			_style(c, on)
		else:
			var sb := StyleBoxFlat.new()
			sb.set_content_margin_all(6.0)
			sb.set_corner_radius_all(3)
			if on:
				sb.bg_color = Color(RetroUI.accent, 0.22)
				sb.border_color = RetroUI.accent
				sb.set_border_width_all(1)
				sb.border_width_left = 3
			else:
				sb.bg_color = Color(0, 0, 0, 0.35)
			c.add_theme_stylebox_override("panel", sb)
		if _extra.has(i):
			var e: Dictionary = _extra[i]
			e.detail.visible = on and e.detail.text != ""
			e.row.visible = on
			if e.big != null:
				e.big.visible = on
			var btns: Array = e.btns
			for j in btns.size():
				_style(btns[j], on and (j == lit or (lit < 0 and j == 0)))
	for t in _tab_btns:
		_style(_tab_btns[t], t == tab)
	_caption.text = ""
	if mode == "tiles" and selected < options.size():
		var full := str(options[selected].text)
		if full.to_lower() != _tile_word(selected).to_lower():
			_caption.text = full
	_caption.visible = _caption.text != ""
	hint.text = _hint_text()
	if is_inside_tree():
		_fit.call_deferred()
		_scroll_to_cursor()


func _scroll_to_cursor() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if scroll != null and _cells.has(selected) and is_instance_valid(_cells[selected]) \
			and scroll.is_ancestor_of(_cells[selected]):
		scroll.ensure_control_visible(_cells[selected])


func _esc_word() -> String:
	for i in options.size():
		if hidden(i):
			return word("esc_back")
	return word("esc_leave")


func _hint_text() -> String:
	if mode == "cards":
		var v := verb_of(options[selected]) if selected < options.size() and pickable(selected) else word("esc_back")
		var two := pickable(selected) and _buttons_of(selected).size() >= 2
		if button_at() >= 0 and pickable(selected):
			v = str(_buttons_of(selected)[button_at()].text)     # "Sell one" / "Sell all"
		var key := ("hint_cards" if tabs.size() > 1 else "hint_cards_one") + ("_buttons" if two else "")
		return word(key) % [v, _esc_word()]
	return word("hint_tiles") % _esc_word()


func move(step: int) -> void:
	var s := steps()
	if s.is_empty():
		return
	if mode == "tiles":
		step *= int(num("tile_cols", 3))
		var at := s.find(selected)
		var to := at + step
		if to < 0 or to >= s.size():
			to = posmod(at + (1 if step > 0 else -1), s.size())   # past the end: the next tile on
		selected = s[to]
	else:
		var at := s.find(selected)
		selected = s[posmod(at + step, s.size()) if at >= 0 else 0]
	button = 0
	_show_cursor()


## A/D: on tiles the next tile; on a card with buttons the next button, else the
## next type.
func move_button(step: int) -> void:
	if mode == "tiles":
		var s := steps()
		if s.is_empty():
			return
		selected = s[posmod(s.find(selected) + step, s.size())]
		_show_cursor()
		return
	var n := _buttons_of(selected).size()
	if n >= 2:
		button = clampi(button_at() + step, 0, n - 1)
		_show_cursor()
		return
	switch_tab(step)


## Q/E: the next type tab (wraps), its first card picked.
func switch_tab(step: int) -> void:
	if mode != "cards" or tabs.size() < 2:
		return
	_show_tab(tabs[posmod(tabs.find(tab) + step, tabs.size())])


func _show_tab(t: int) -> void:
	if not tabs.has(t):
		return
	tab = t
	selected = t
	for i in range(t + 1, options.size()):
		if bool(options[i].get("heading", false)):
			break
		if pickable(i) and not hidden(i):
			selected = i
			break
	button = 0
	_build_keep_tab()


## Rebuild the cards for the picked tab (the title and line stay).
func _build_keep_tab() -> void:
	_build(title_label.text + ("  -  " + _sub.text if _sub.text != "" else ""), body_label.text)


## Esc / Backspace: one step back (the hidden back row), else walk away.
func back() -> void:
	for i in options.size():
		if hidden(i):
			choose(str(options[i].id))
			return
	choose("")


func _card_input(event: InputEvent, i: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if i == selected and event.double_click:
			choose(picked_id())
		elif i != selected:
			selected = i
			button = 0
			_show_cursor()


func picked_id() -> String:
	if mode == "cards":
		return super.picked_id()
	return str(options[selected].id) if selected < options.size() else ""


func _input(event: InputEvent) -> void:
	if not is_open() or not (event is InputEventKey) or not event.pressed:
		return
	var k := (event as InputEventKey).keycode
	if k in [KEY_UP, KEY_W, KEY_DOWN, KEY_S]:
		move(-1 if k in [KEY_UP, KEY_W] else 1)
		get_viewport().set_input_as_handled()
		return
	if k in [KEY_LEFT, KEY_A, KEY_RIGHT, KEY_D]:
		move_button(-1 if k in [KEY_LEFT, KEY_A] else 1)
		get_viewport().set_input_as_handled()
		return
	if event.echo:
		return
	if k in [KEY_Q, KEY_E, KEY_TAB]:
		switch_tab(-1 if k == KEY_Q or (k == KEY_TAB and event.shift_pressed) else 1)
		get_viewport().set_input_as_handled()
	elif k in [KEY_ESCAPE, KEY_BACKSPACE]:
		back()
		get_viewport().set_input_as_handled()
	elif k in [KEY_ENTER, KEY_KP_ENTER] and pickable(selected) and not hidden(selected):
		var alt := str(options[selected].get("alt", ""))
		choose(alt if event.shift_pressed and alt != "" else picked_id())
		get_viewport().set_input_as_handled()
