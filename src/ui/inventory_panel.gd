class_name InventoryPanel
extends HBoxContainer
## The Ledger (M15): a page of the settings panel, on I (DevSettingsPanel; M is its
## Map page). Two columns, each scrolling on its own.
##
## Left, what you own (issue #1012): credits; WEARABLE, the jetpacks and armour
## you own, on or off, with their Wear / Take off buttons; EQUIPMENT, the pistol
## then the guns, blades and tools; the backpack (Inventory.slots_used), its
## numbered slots, one kind of item in each, then the empty ones; your droids (a laser droid with its Lasers and Music buttons); your ships and what T-89 fitted to them (issue #207); your
## speeders and what the mechanic fitted; the fence's gear upgrades (issue #208).
## Each item says how many, what a vendor would pay, and CONTRABAND on what the
## Remnant would confiscate at the gate. Every backpack, worn, ship and speeder row
## starts with its silhouette (the item's, ship file's or vehicle file's "icon";
## the pistol's is gear.json "fixed_icons"; a missing item icon is a tied
## sack, and tests/test_item_icons.gut.gd keeps every item off it).
##
## Right, the quests by type: a row of buttons, one a type, each with its icon and
## how many are open (content/look/menu.json "quest_types"); the list under them
## is the picked type's, the open ones then the completed. The first type is what
## is on now, the story and your jobs (Objective.log_entries) with the tally; the
## others are the optional quests (Quests.entries, issue #201) by their "type":
## side quests, outposts, races. Every one with somewhere to point has a waypoint
## button: the one picked is what the HUD's pointer and the Map show
## (Objective.pin; a quest's is Quests.toggle_waypoint). The card the pointer is on
## now is lit, picked or not (unpicked, the pointer takes the most urgent).
## A click anywhere on such a card makes it the waypoint too, and its small Map
## button opens the Map page on it (show_on_map): this planet's globe, another
## planet's, or another system's chart (Objective.site says where). A job on
## another planet can be the waypoint as well: the pointer leads to that planet
## first (Objective.away).
##
## No game logic: the settings panel hands it GearController's item data and wear
## toggle; it only reads, and calls the pickers above.
##
## Issue #368: your ships (Fleet.rows), each with its upgrades and where it is; the
## primary marked, with the Call button (greyed out while she is on her way), and a
## Set primary button on each of the others.

const INK := Color(0.95, 0.92, 0.85, 0.95)
const AMBER := Color("#e0a050")
const RED := Color("#ff6a55")
const DIM := 0.55                 ## alpha of the second line under a name, done quests, the tally
const ICON_BOX := Vector2(44, 34)  ## the most an item's silhouette takes, left of its name
const ICON_FALLBACK := "res://assets/ui/item_icons/item.svg"   ## an item with no "icon" of its own (a tied sack)
const SHIP_FALLBACK := "res://assets/ui/vehicle_icons/interceptor.png"   ## a ship file with no "icon"
const SPEEDER_FALLBACK := "res://assets/ui/vehicle_icons/speeder.png"    ## a vehicle file with no "icon"
const MenuIcons := preload("res://src/ui/menu_icons.gd")
const ACTIVE := "active"          ## the quest type that is the story and your jobs
const DICE_ICON := "res://assets/ui/menu_icons/dice.svg"   ## issue #835: roll a new name

static var _icons: Dictionary = {}  ## path -> Texture2D, or null when it does not load
static var _vehicles: Dictionary = {}  ## speeder model -> its vehicle file (name, class, icon)

var inventory: Inventory          ## null = WorldState.inventory, read fresh (a load replaces it)
var content                       ## CoreContent (item labels, values, contraband)
var name_of: Callable             ## id -> shown name (GearController._shown); optional
var toggle_item: Callable         ## issue #209: id -> put a worn item on or off (GearController.toggle_item); optional
var wear_buttons: Dictionary = {}  ## item id -> its Wear / Take off button (tests)
var on_waypoint: Callable         ## called after a waypoint button changes the pointer (the HUD refreshes); optional
var show_on_map: Callable         ## job log key, "quest:<id>" or "map" -> open the Map page on it (DevSettingsPanel.show_on_map); optional
var set_primary: Callable         ## issue #368: Fleet key -> make it the primary (ShipPilot.set_primary); optional
var call_ship: Callable           ## issue #368: -> "" (on her way) or a label key why not (ShipPilot.call_ship); optional
var call_state: Callable          ## issue #368: -> { ok, text } for the Call button (ShipPilot.call_state); optional
var on_called: Callable           ## issue #368: after a call went out (the settings panel closes); optional
var primary_buttons: Dictionary = {}  ## issue #368: Fleet key -> its Set primary button (tests)
var call_button: Button           ## issue #368: the primary's Call button (tests), or null
var call_speeder: Callable        ## slot -> "" (on its way) or a label key why not (SpeederPost.call_speeder); optional
var speeder_call_state: Callable  ## slot -> { ok, text } for a speeder's Call button (SpeederPost.call_state); optional
var speeder_call_buttons: Dictionary = {}  ## slot -> its speeder's Call button (tests)
var on_renamed: Callable          ## issue #835: after a ship or speeder is renamed (the ship's HUD reads it again); optional
var name_fields: Dictionary = {}  ## issue #835: name book key -> its name field (tests)
var dice_buttons: Dictionary = {}  ## issue #835: name book key -> its dice button (tests)
var name_notes: Dictionary = {}   ## issue #835: name book key -> the line saying why a name was refused (tests)
var toggle_lasers: Callable       ## droid uid -> its lasers on or off (DroidController.toggle_lasers); optional
var cycle_station: Callable       ## droid uid -> its next music station (DroidController.cycle_station); optional
var laser_buttons: Dictionary = {}  ## droid uid -> [its Lasers button, its Music button] (tests)
var title: Label
var credits_label: Label
var seed_label: Label             ## issue #834: this game's name seed, to tell a friend
var backpack_label: Label
var list: VBoxContainer           ## the left column under the credits
var jobs: VBoxContainer           ## the right column under the type buttons
var types: HFlowContainer         ## the quest types' buttons
var quest_type := ACTIVE          ## the type whose quests the right column lists
var type_buttons: Dictionary = {}  ## quest type id -> its button (tests)
var rows: Array = []              ## the text of each backpack, worn and droid row, for tests
var row_icons: Array = []         ## the icon path of each backpack and worn row ("" on an empty slot), for tests
var owned_rows: Array = []        ## the ships and gear upgrades, for tests
var job_rows: Array = []          ## the job log's text, title then line, for tests
var quest_buttons: Dictionary = {}  ## quest id -> its waypoint toggle (tests)
var point_buttons: Dictionary = {}  ## job log key -> its waypoint toggle (tests)
var map_buttons: Dictionary = {}  ## job log key or "quest:<id>" -> its Map button (tests)
var cards: Dictionary = {}        ## job log key or "quest:<id>" -> its card's panel (tests: click_card)


func _init() -> void:
	name = Objective.line("ledger_tab")    # the tab's title
	add_theme_constant_override("separation", 18)


func _ready() -> void:
	var v := _column(0.85)
	var head := HBoxContainer.new()
	v.add_child(head)
	title = _text(head, Objective.line("ledger_owned"), 20, AMBER)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	credits_label = _text(head, "", 18, INK)
	list = VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	v.add_child(list)
	var jv := _column(1.0)
	_text(jv, Objective.line("log_title"), 20, AMBER)
	types = HFlowContainer.new()
	types.add_theme_constant_override("h_separation", 6)
	types.add_theme_constant_override("v_separation", 6)
	jv.add_child(types)
	jobs = VBoxContainer.new()
	jobs.add_theme_constant_override("separation", 10)
	jv.add_child(jobs)
	seed_label = _text(jv, "", 13, Color(INK, DIM))


## One of the two columns: its own scroll, a column to fill inside.
func _column(stretch: float) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = stretch
	add_child(scroll)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	return v


func _text(parent: Control, t: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


## A heading inside a column: gold, small, a rule under it.
func _heading(parent: Control, t: String) -> Label:
	var gap := Control.new()
	gap.custom_minimum_size.y = 4
	parent.add_child(gap)
	var l := _text(parent, t, 15, AMBER)
	var rule := ColorRect.new()
	rule.color = Color(AMBER, 0.35)
	rule.custom_minimum_size.y = 1
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rule)
	return l


## Rebuild both columns from the game as it is now.
func refresh() -> void:
	_job_log()
	rows.clear()
	row_icons.clear()
	owned_rows.clear()
	wear_buttons.clear()
	laser_buttons.clear()
	name_fields.clear()
	dice_buttons.clear()
	name_notes.clear()
	for c in list.get_children():
		c.queue_free()
	credits_label.text = "%d cr" % WorldState.credits
	seed_label.text = Objective.line("ledger_seed") % WorldState.names.game_seed
	var inv: Inventory = inventory if inventory != null else WorldState.inventory
	# Issue #1012: WEARABLE (on or off), EQUIPMENT (the pistol first), then the
	# backpack's numbered slots.
	var wearable: Array = inv.wearable_ids()
	if not wearable.is_empty():
		_heading(list, Objective.line("ledger_worn"))
		rows.append(Objective.line("ledger_worn"))
		row_icons.append("")
		for id in wearable:
			_item_row(inv, str(id), 0)
	_heading(list, Objective.line("ledger_equipment"))
	rows.append(Objective.line("ledger_equipment"))
	row_icons.append("")
	for label in Inventory.fixed_slots():
		rows.append(str(label))
		var path := Inventory.fixed_icon(str(label))
		row_icons.append(path)
		_icon(_line(list, str(label), "", INK), path, INK)
	for id in inv.equipment_ids():
		_item_row(inv, str(id), 0)
	var backpack_head := "%s   %d / %d" % [Objective.line("ledger_backpack"), inv.slots_used(), Inventory.backpack_slots()]
	_heading(list, backpack_head)
	rows.append(backpack_head)
	row_icons.append("")
	var n := 0
	for id in inv.packed_ids():
		n += 1
		_item_row(inv, str(id), n)
	for i in range(n, Inventory.backpack_slots()):
		rows.append("[%d]  - empty -" % (i + 1))
		row_icons.append("")
		_icon(_line(list, "%d  -" % (i + 1), "", Color(INK, 0.4)), "", INK)
	_droid_rows()
	_owned_rows()


## One kind of item: its name over how many, its value and CONTRABAND, with the
## Wear / Take off button for gear on the right. `slot` 0 = worn, no number.
func _item_row(inv: Inventory, id: String, slot: int) -> void:
	var it: Dictionary = content.get_item(id) if content != null else {}
	var shown: String = name_of.call(it, id) if name_of.is_valid() else str(it.get("label", id))
	var prefix := "[%d]  " % slot if slot > 0 else ""
	var row := "%s%s  x%d" % [prefix, shown, inv.count(id)]
	if inv.is_attached(id):
		row += "   (activated)"
	row += "   %d cr" % int(it.get("value", 0))
	var illegal := bool(it.get("contraband", false))
	if illegal:
		row += "   CONTRABAND"
	rows.append(row)
	var detail := "x%d    %d cr" % [inv.count(id), int(it.get("value", 0))]
	if illegal:
		detail += "    CONTRABAND"
	var h := _line(list, ("%d  " % slot if slot > 0 else "") + shown, ("   " if slot > 0 else "") + detail, RED if illegal else INK)
	var path := str(it.get("icon", ICON_FALLBACK))
	row_icons.append(path)
	_icon(h, path, Color(str(it.get("icon_tint"))) if it.has("icon_tint") else (RED if illegal else INK))
	if toggle_item.is_valid() and str(it.get("slot", "")) != "":
		_wear_button(h, id, inv.is_attached(id), it.get("toggle_labels", ["Wear", "Take off"]))


## An item's white silhouette at the left of its row, tinted like its name (the
## item's "icon"; the weapons share the weapon wheel's). An empty path keeps the
## gap so the names stay in a column.
func _icon(h: HBoxContainer, path: String, tint: Color) -> void:
	var r := TextureRect.new()
	r.custom_minimum_size = ICON_BOX
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.modulate = tint
	if path != "":
		if not _icons.has(path):
			_icons[path] = load(path if ResourceLoader.exists(path) else ICON_FALLBACK)
		r.texture = _icons[path]
	h.add_child(r)
	h.move_child(r, 0)


## A row in the left column: a name, a dim line under it, room on the right for a
## button. Returns the row.
func _line(parent: Control, name_text: String, detail: String, color: Color) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	parent.add_child(h)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	_wrap(_text(v, name_text, 16, color))
	if detail != "":
		_wrap(_text(v, detail, 13, Color(color, DIM)))
	return h


## The right column: the quest types' buttons, then the picked type's list.
func _job_log() -> void:
	job_rows.clear()
	point_buttons.clear()
	quest_buttons.clear()
	map_buttons.clear()
	cards.clear()
	type_buttons.clear()
	for c in jobs.get_children():
		c.queue_free()
	for c in types.get_children():
		c.queue_free()
	var now := Objective.current_key()
	var log := Objective.log_entries()
	var qs := Quests.entries()
	var shown := ACTIVE
	for t in MenuIcons.cfg().get("quest_types", []):
		var id := str(t.get("id", ""))
		var open_n := 0
		var all_n := 0
		if id == ACTIVE:
			all_n = 1
			for e in log:
				if str(e.get("title", "")) != "":
					open_n += 1
		else:
			for q in qs:
				if str(q.get("type", "")) == id:
					all_n += 1
					if not (q.done or q.get("failed", false)):
						open_n += 1
		if id == quest_type and all_n > 0:
			shown = id
		var b := Button.new()
		var name_text := Objective.line("quest_type_" + id)
		b.text = " %s  %d" % [name_text, open_n] if open_n > 0 else " " + name_text
		b.icon = MenuIcons.tex(str(t.get("icon", "")))
		b.toggle_mode = true
		b.disabled = all_n == 0
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 13)
		b.set_meta("retro_icon_tint", true)
		b.pressed.connect(pick_quest_type.bind(id))
		types.add_child(b)
		type_buttons[id] = b
	quest_type = shown
	for id in type_buttons:
		(type_buttons[id] as Button).set_pressed_no_signal(id == shown)
	if shown == ACTIVE:
		_active_log(now, log)
	else:
		_quest_log(now, qs.filter(func(q): return str(q.get("type", "")) == shown))


## List quest type `id` (menu.json "quest_types") in the right column.
func pick_quest_type(id: String) -> void:
	quest_type = id
	_job_log()


## What is on now, from Objective: a card per entry, its title and waypoint button
## over its line; then the tally.
func _active_log(now: String, log: Array) -> void:
	if now == "map":
		var mark := GlobeMap.waypoint()
		var card := _card(jobs, true)
		var h := _card_head(card, Objective.line("ledger_map"))
		_map_button(h, "map")
		_point_button(h, true, true, func():
			GlobeMap.clear_waypoint()
			_changed())
		_wrap(_text(card, str(mark.get("text", "")), 15, INK))
	for e in log:
		var key := str(e.get("key", ""))
		var lit := key != "" and key == now
		var card := _card(jobs, lit)
		if str(e.title) != "":
			job_rows.append(str(e.title))
		var h := _card_head(card, str(e.title))
		if key != "" and Objective.can_pin(key):
			_clickable(card, key, pick_job.bind(key))
			_map_button(h, key)
			var b := _point_button(h, lit, lit and WorldState.objective_pin != key, func():
				Objective.pin(key)
				_changed())
			point_buttons[key] = b
		job_rows.append(str(e.text))
		_wrap(_text(card, str(e.text), 15, INK))
	job_rows.append(Objective.tally())
	_text(jobs, job_rows[-1], 13, Color(INK, DIM))


## Issue #201: one type's optional quests: the open ones under their heading, each
## with its text and a waypoint toggle when it has somewhere to point, then the
## completed (done or failed) under theirs, dimmed. Each half keeps the data's order.
func _quest_log(now: String, qs: Array) -> void:
	var open_qs: Array = []
	var closed_qs: Array = []
	for q in qs:
		(closed_qs if (q.done or q.get("failed", false)) else open_qs).append(q)
	job_rows.append(Objective.line("quest_list_open"))
	_heading(jobs, job_rows[-1])
	if open_qs.is_empty():
		_text(jobs, Objective.line("quest_list_none"), 13, Color(INK, DIM))
	for q in open_qs:
		_quest_card(now, q)
	if closed_qs.is_empty():
		return
	job_rows.append(Objective.line("quest_list_done"))
	_heading(jobs, job_rows[-1])
	for q in closed_qs:
		_quest_card(now, q)


func _quest_card(now: String, q: Dictionary) -> void:
	var closed: bool = q.done or q.get("failed", false)
	var id := str(q.id)
	var head := str(q.title).to_upper()
	if closed:
		head += "   (%s)" % Objective.line("quest_failed" if q.get("failed", false) else "quest_done")
	job_rows.append(head)
	var card := _card(jobs, now == "quest:" + id)
	card.get_parent().modulate.a = DIM if closed else 1.0
	var h := _card_head(card, head)
	if q.can_point:
		_clickable(card, "quest:" + id, pick_job.bind("quest:" + id))
		_map_button(h, "quest:" + id)
		quest_buttons[id] = _point_button(h, q.waypoint, false, func():
			Quests.toggle_waypoint(id)
			_changed())
	job_rows.append(str(q.text))
	_wrap(_text(card, str(q.text), 15, INK))


## A job's card: a thin rim, lit (thicker, the HUD colour) while the pointer is on
## it. Not re-skinned (RetroSkin would give every card the same rim); built fresh
## on each refresh, so it follows a new HUD colour anyway. Returns its column.
func _card(parent: Control, lit: bool) -> VBoxContainer:
	var p := PanelContainer.new()
	p.set_meta("retro_off", true)
	var sb := StyleBoxFlat.new()
	var a := RetroUI.accent
	sb.bg_color = Color(a.darkened(0.85), 0.9) if lit else Color(0, 0, 0, 0.25)
	sb.border_color = a if lit else Color(a, 0.22)
	sb.set_border_width_all(1)
	sb.border_width_left = 4 if lit else 1
	sb.set_content_margin_all(8)
	sb.content_margin_left = 12
	p.add_theme_stylebox_override("panel", sb)
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	return v


func _card_head(card: VBoxContainer, t: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	card.add_child(h)
	var l := _text(h, t, 14, AMBER)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 80
	return h


## The waypoint toggle on a card: "Set waypoint", or lit "Waypoint" when the pointer
## is on it ("Waypoint (auto)" when it is there only for being the most urgent).
func _point_button(h: HBoxContainer, on: bool, auto: bool, act: Callable) -> Button:
	var b := Button.new()
	b.text = Objective.line("point_auto" if auto else ("point_on" if on else "point_off"))
	b.toggle_mode = true
	b.set_pressed_no_signal(on)
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	b.add_theme_font_size_override("font_size", 13)
	b.pressed.connect(act)
	h.add_child(b)
	return b


## Make job `key` (a job log key, or "quest:<id>") the waypoint, from a click on
## its card: it stays the waypoint when it already is (the button turns it off).
func pick_job(key: String) -> void:
	if key.begins_with("quest:"):
		var id := key.substr(6)
		if not bool(WorldState.quests.get(id, {}).get("waypoint", false)):
			Quests.toggle_waypoint(id)
	elif key != "map" and not (WorldState.objective_pin == key and Objective.current_key() == key):
		Objective.pin(key)
	_changed()


## A click on a card's own space (not its buttons: they take the click) picks it;
## its rim brightens under the mouse.
func _clickable(card: VBoxContainer, key: String, pick: Callable) -> void:
	var p := card.get_parent() as PanelContainer
	cards[key] = p
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	p.tooltip_text = Objective.line("point_card_tip")
	var sb := p.get_theme_stylebox("panel") as StyleBoxFlat
	var rim := sb.border_color
	p.mouse_entered.connect(func(): sb.border_color = Color(RetroUI.accent, maxf(rim.a, 0.75)))
	p.mouse_exited.connect(func(): sb.border_color = rim)
	p.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			if p.is_inside_tree():
				p.accept_event()
			pick.call())          # rebuilds the list: the old cards go at the end of the frame


## Tests: a left click on job `key`'s card, as the mouse would.
func click_card(key: String) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	(cards[key] as Control).gui_input.emit(ev)


## The small Map button on a card: makes it the waypoint, then opens the Map page
## on it. None without a Map page to open (show_on_map unset).
func _map_button(h: HBoxContainer, key: String) -> void:
	if not show_on_map.is_valid():
		return
	var b := Button.new()
	b.text = Objective.line("point_map")
	b.icon = MenuIcons.tex("map")
	b.set_meta("retro_icon_tint", true)
	b.tooltip_text = Objective.line("point_map_tip")
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	b.add_theme_font_size_override("font_size", 12)
	b.pressed.connect(func():
		if key != "map":
			pick_job(key)
		show_on_map.call(key))
	h.add_child(b)
	map_buttons[key] = b


func _changed() -> void:
	refresh()
	if on_waypoint.is_valid():
		on_waypoint.call()


## Issue #209: a worn item's toggle (the jetpack, the armour; the red saber's
## Activate / Put away, its item's "toggle_labels": [on, off]), on its row's right.
func _wear_button(h: HBoxContainer, id: String, on: bool, labels: Array = ["Wear", "Take off"]) -> void:
	var b := Button.new()
	b.text = str(labels[1]) if on else str(labels[0])
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 13)
	b.pressed.connect(func():
		toggle_item.call(id)
		refresh())
	h.add_child(b)
	wear_buttons[id] = b


func _wrap(l: Label) -> void:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 120


## Issue #51: your droids, one row each, with their health and hold size. What
## a cargo droid carries is not listed (and not in the inventory): the gate never
## sees it either.
func _droid_rows() -> void:
	if WorldState.droids.owned.is_empty():
		return
	_heading(list, Objective.line("ledger_droids"))
	for d in WorldState.droids.owned:
		var detail := "%d hp" % int(DroidRoster.health(d))
		if DroidRoster.cargo_slots(d) > 0:
			detail += "    hold %d of %d" % [(d.get("cargo", {}) as Dictionary).size(), DroidRoster.cargo_slots(d)]
		detail += "    %d cr" % DroidRoster.resale(str(d.kind))
		rows.append("%s   (droid)   %s" % [DroidRoster.label(str(d.kind)), detail])
		var h := _line(list, DroidRoster.label(str(d.kind)), detail, INK)
		if DroidRoster.has_lasers(d) and toggle_lasers.is_valid() and cycle_station.is_valid():
			_laser_buttons(h, int(d.uid), d)


## A laser droid's two settings on its row: its lasers on or off, and the music
## station it plays (cantina, rave, off; droids.json upgrades.lasers.modes).
func _laser_buttons(h: HBoxContainer, uid: int, d: Dictionary) -> void:
	var labels: Dictionary = DroidRoster.config().get("labels", {})
	var lasers := _row_button(h, str(labels.get("ledger_lasers_on" if DroidRoster.lasers_on(d) else "ledger_lasers_off", "Lasers")), func():
		toggle_lasers.call(uid)
		refresh())
	var music := _row_button(h, str(labels.get("ledger_music", "Music: %s")) % DroidRoster.station_label(DroidRoster.laser_station(d)), func():
		cycle_station.call(uid)
		refresh())
	laser_buttons[uid] = [lasers, music]


## Issues #207, #208: your ships with what T-89 fitted, your speeders, and the
## fence's upgrades on your guns.
func _owned_rows() -> void:
	primary_buttons.clear()
	call_button = null
	var ships := Fleet.rows()
	if not ships.is_empty():
		_heading(list, Objective.line("log_ships"))
		for r in ships:
			_ship_row(r)
	_speeder_rows()
	var gear := GearUpgrades.owned_line()
	if gear != "":
		_heading(list, Objective.line("log_gear"))
		for g in gear.split(", "):
			owned_rows.append(g)
			_line(list, g, "", INK)


## Your speeders (WorldState "speeders_owned", one fit each in speeder_fits; a fit
## names its model, none = the Sand-boxer): the model's name and class, its paint
## and parts, what Dorrin pays for it as scrap. They wait in the row outside the
## back gate, so there is no planet to show. Call by each brings it to you (home
## planet only).
func _speeder_rows() -> void:
	speeder_call_buttons.clear()
	var n := WorldState.count("speeders_owned")
	if n <= 0:
		return
	_heading(list, Objective.line("log_speeders"))
	for i in n:
		var fit: Dictionary = WorldState.speeder_fits[i] if i < WorldState.speeder_fits.size() else SpeederUpgrades.new_fit()
		var model := SpeederUpgrades.model_of(fit)
		if not _vehicles.has(model):
			_vehicles[model] = HoverModel.load_config(model)
		var cfg: Dictionary = _vehicles[model]
		var shown := str(cfg.get("label", model))
		if str(cfg.get("class_label", "")) != "":
			shown += "  (%s)" % str(cfg.class_label)
		var bits: Array = []
		var paint := SpeederUpgrades.part("paint_" + str(fit.get("paint", "")))
		if not paint.is_empty():
			bits.append(str(paint.get("label", "")).to_lower())
		for id in fit.get("parts", []):
			bits.append(str(SpeederUpgrades.part(str(id)).get("label", id)).get_slice(" (", 0).to_lower())
		var detail := (", ".join(PackedStringArray(bits)) if not bits.is_empty() else Objective.line("ledger_stock"))
		detail += "    %d cr" % SpeederUpgrades.scrap_value(fit)
		owned_rows.append("%s: %s" % [shown, detail])
		var h := _line(list, shown, detail, INK)
		_icon(h, str(cfg.get("icon", SPEEDER_FALLBACK)), INK)
		if NameHooks.speeder(cfg, i) != "":
			_name_editor(h, NameHooks.speeder_key(i))
		if call_speeder.is_valid():
			var slot := i
			var st: Dictionary = speeder_call_state.call(slot) if speeder_call_state.is_valid() else { "ok": true, "text": "Call" }
			var b := _row_button(h, str(st.get("text", "Call")), func():
				var why: String = call_speeder.call(slot)
				if why == "" and on_called.is_valid():
					on_called.call()
				elif why != "":
					owned_rows.append(SpeederPost.call_label(why))
				refresh())
			b.disabled = not bool(st.get("ok", true))
			speeder_call_buttons[slot] = b


## Issue #368: one of your ships: its name (PRIMARY on the one that wakes with you),
## its upgrades and the planet it was left on; Call on the primary, Set primary on
## the others.
func _ship_row(r: Dictionary) -> void:
	var detail := str(r.fits) if str(r.fits) != "" else Objective.line("ledger_stock")
	var planet := str(r.planet)
	if planet != "" and planet != GameFlow.current_planet_id():
		detail += "    " + PlanetGen.display_name(PlanetGen.build(planet))
	if bool(r.wrecked):
		detail += "    " + Objective.line("ledger_wrecked")
	var shown := str(r.label) + ("   " + Objective.line("ledger_primary") if bool(r.primary) else "")
	owned_rows.append("%s: %s" % [shown, detail])
	var h := _line(list, shown, detail, AMBER if bool(r.primary) else INK)
	var ship: Dictionary = content.get_ship(str(r.ship)) if content != null else {}
	_icon(h, str(ship.get("icon", SHIP_FALLBACK)), AMBER if bool(r.primary) else INK)
	var key := NameHooks.player_ship_key(str(r.ship))
	if NameHooks.vessel(ship, key) != "":
		_name_editor(h, key)
	if bool(r.primary):
		if call_ship.is_valid():
			var st: Dictionary = call_state.call() if call_state.is_valid() else { "ok": true, "text": "Call" }
			call_button = _row_button(h, str(st.get("text", "Call")), func():
				var why: String = call_ship.call()
				if why == "" and on_called.is_valid():
					on_called.call()
				elif why != "":
					owned_rows.append(GameFlow.label(why))
				refresh())
			call_button.disabled = not bool(st.get("ok", true))
	elif set_primary.is_valid():
		var fleet_key := str(r.key)
		primary_buttons[fleet_key] = _row_button(h, Objective.line("ledger_set_primary"), func():
			set_primary.call(fleet_key)
			refresh())


## Issue #835: under a ship's or speeder's name, its own name in a field you can
## type over (Enter, or clicking away, keeps it) and a dice button that rolls a new
## one. A refused name puts the old one back and says why on the line below.
func _name_editor(h: HBoxContainer, key: String) -> void:
	var v: VBoxContainer
	for c in h.get_children():
		if c is VBoxContainer:
			v = c
			break
	if v == null:
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	v.add_child(row)
	var field := LineEdit.new()
	field.text = str(WorldState.names.by_key.get(key, ""))
	field.custom_minimum_size.x = 190
	field.add_theme_font_size_override("font_size", 13)
	field.tooltip_text = Objective.line("ledger_name_tip")
	row.add_child(field)
	var dice := Button.new()
	dice.icon = load(DICE_ICON)
	dice.expand_icon = true
	dice.custom_minimum_size = Vector2(26, 26)
	dice.focus_mode = Control.FOCUS_NONE
	dice.tooltip_text = Objective.line("ledger_name_roll")
	row.add_child(dice)
	var note := _text(v, "", 12, Color(RED, 0.9))
	note.visible = false
	name_fields[key] = field
	dice_buttons[key] = dice
	name_notes[key] = note
	field.text_submitted.connect(func(t: String): rename(key, t))
	field.focus_exited.connect(func(): rename(key, field.text))
	dice.pressed.connect(func(): roll_name(key))


## Issue #835: name the thing at `key` `text`. "" when it took, else the label key
## of why not (the field goes back to the old name and the note says so).
func rename(key: String, text: String) -> String:
	var field: LineEdit = name_fields.get(key)
	var note: Label = name_notes.get(key)
	if text.strip_edges() == str(WorldState.names.by_key.get(key, "")):
		if note != null:
			note.visible = false
		return ""
	var why := WorldState.names.rename(key, text)
	if field != null:
		field.text = str(WorldState.names.by_key.get(key, ""))
	if note != null:
		note.text = Objective.line(why) if why != "" else ""
		note.visible = why != ""
	if why == "" and on_renamed.is_valid():
		on_renamed.call()
	return why


## Issue #835: the dice: a new generated name for the thing at `key`.
func roll_name(key: String) -> String:
	var n := WorldState.names.reroll(key)
	var field: LineEdit = name_fields.get(key)
	if field != null:
		field.text = n
	var note: Label = name_notes.get(key)
	if note != null:
		note.visible = false
	if on_renamed.is_valid():
		on_renamed.call()
	return n


func _row_button(h: HBoxContainer, text: String, pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 13)
	b.pressed.connect(pressed)
	h.add_child(b)
	return b


## Credits change under the open page (the Game page's spin box, a sale).
func _process(_dt: float) -> void:
	if is_visible_in_tree():
		credits_label.text = "%d cr" % WorldState.credits
