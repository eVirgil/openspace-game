class_name RanchPlanView
extends CanvasLayer
## T-52's plan of the ranch (issue #920): the yard from above, like the globe and
## station maps. Each piece is its footprint with its icon, the walls a square
## with the gate's gap in the +x side (on the right) and the clear lane in from
## it shaded.
##   - drag a piece from the palette (left) onto the yard to add it (or click it
##     in the palette and click where it goes),
##   - drag a piece to move it, R (or the Turn button) turns the picked piece a
##     quarter turn, Delete (or the button) removes it, T (or the Style button)
##     gives the home its next style (RanchHouse.styles(): a log cabin, a casa,
##     a noir hab; the same footprint, so it always fits),
##   - drag a corner of the walls to make the yard bigger or smaller,
##   - everything snaps to the 1 m grid (the yard's "grid").
## A move that would leave a piece on another, outside the walls or in the gate
## lane goes back where it was; a wall size that would leave something outside
## is refused, the pieces in the way shown red. The home, the garage and the pad
## can be moved and turned, never deleted. The palette greys out at the caps.
## Enter (or Save) closes it and hands the layout back (on_save); Esc (or Cancel)
## closes it with nothing changed (on_cancel).
##
## Issue #993: a live 3D miniature of the yard (RanchMiniature): every change
## shows in it at once. Only with the look layer (mini_mats set by whoever opens
## the plan); built when the plan opens, freed when it closes. Issue #994: you
## lay the yard out in it too (pick, drag, corner posts: the same editing calls
## as the flat map); Tab switches between it and the flat map.
##
## Rules: HomeRanch.check (pure, the same the save keeps). Words: T-52's file.
## Colours: content/look/map.json "ranch_plan".

const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const PANEL := Color(0.06, 0.05, 0.04, 0.94)
const WALLS := "_walls"                ## `picked` when the walls are picked (their style)

var work: Dictionary = {}              ## the layout being edited
var picked := ""                       ## the picked piece's id
var on_save: Callable                  ## (layout) -> bool
var on_cancel: Callable
var message := ""
var _bad: Array = []                   ## piece ids to show red
var _drag := ""                        ## "piece", "corner", "new" or ""
var _drag_from: Array = [0.0, 0.0]     ## the piece's spot (or the size) before the drag
var _drag_off := Vector2.ZERO
var _carry := ""                       ## a palette kind following the mouse
var _mouse_was := Input.MOUSE_MODE_VISIBLE
var _counted := false
var _look: Dictionary = {}
var mini_mats: LookMaterials           ## the yard's materials: set for a 3D miniature (null: the flat plan alone)
var mini_env: LookEnvironment
var mini: RanchMiniature               ## the 3D miniature while the plan is open
var _mini_seen := 0                    ## the work's hash the miniature last showed
var _row: HBoxContainer
var show_3d := false                   ## #994: the 3D miniature shown, the flat map hidden (Tab)

var root: Control
var plan: Control
var palette_box: VBoxContainer
var palette_buttons: Dictionary = {}   ## kind -> Button
var title: Label
var info: Label
var msg_label: Label
var hint: Label
var turn_btn: Button
var style_row: HBoxContainer           ## the picked home's or walls' styles, one button each
var style_label: Label
var style_buttons: Dictionary = {}     ## style -> Button
var del_btn: Button
var save_btn: Button


func _init() -> void:
	name = "RanchPlanView"
	layer = 9


func _ready() -> void:
	_look = CoreContent.read_json("res://content/look/map.json").get("ranch_plan", {})
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	root.add_child(margin)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL
	sb.border_color = Color(_c("wall", "#e6d3ae"), 0.6)
	sb.set_border_width_all(2)
	sb.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", sb)
	margin.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	panel.add_child(col)
	title = Label.new()
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", DroidMenu.AMBER)
	col.add_child(title)
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 12)
	col.add_child(row)
	_row = row
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(210, 0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(scroll)
	palette_box = VBoxContainer.new()
	palette_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	palette_box.add_theme_constant_override("separation", 3)
	scroll.add_child(palette_box)
	plan = Plan.new()
	plan.view = self
	plan.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	plan.size_flags_vertical = Control.SIZE_EXPAND_FILL
	plan.mouse_filter = Control.MOUSE_FILTER_STOP
	plan.clip_contents = true
	row.add_child(plan)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 14)
	col.add_child(foot)
	info = Label.new()
	info.add_theme_color_override("font_color", DroidMenu.INK)
	foot.add_child(info)
	msg_label = Label.new()
	msg_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	msg_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg_label.add_theme_color_override("font_color", _c("bad", "#ff4a3a"))
	foot.add_child(msg_label)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	col.add_child(buttons)
	style_row = HBoxContainer.new()
	style_row.add_theme_constant_override("separation", 4)
	buttons.add_child(style_row)
	style_label = Label.new()
	style_label.add_theme_color_override("font_color", DroidMenu.AMBER)
	style_row.add_child(style_label)
	for st in RanchHouse.styles():
		var stb := _button(style_row, str(st), func(): set_style(picked, str(st)))
		stb.toggle_mode = true
		style_buttons[str(st)] = stb
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(16, 0)
	buttons.add_child(gap)
	turn_btn = _button(buttons, "Turn (R)", turn_picked)
	del_btn = _button(buttons, "Delete (Del)", delete_picked)
	_button(buttons, _l("plan_cancel"), cancel)
	save_btn = _button(buttons, _l("plan_save"), save)
	hint = Label.new()
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", Color(DroidMenu.INK, 0.6))
	hint.text = _l("plan_hint")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(hint)
	_build_palette()
	root.visible = false


func _button(parent: Control, text: String, fn: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(fn)
	parent.add_child(b)
	return b


func _l(key: String) -> String:
	return str(RanchDroid.config().get("labels", {}).get(key, key))


func _c(key: String, fallback: String) -> Color:
	return Color(str(_look.get(key, fallback)))


func group_color(kind: String) -> Color:
	var g := str(HomeRanch.kind_cfg(kind).get("group", "buildings"))
	return Color(str(_look.get("groups", {}).get(g, "#c9a46a")))


func _build_palette() -> void:
	var pal: Dictionary = HomeRanch.palette()
	for g in HomeRanch.cfg().get("groups", []):
		var kinds: Array = pal.keys().filter(func(k): return str(pal[k].get("group", "")) == str(g.id) and HomeRanch.addable(str(k)))
		if kinds.is_empty():
			continue                 # the kept pieces you can't add more of
		var head := Label.new()
		head.text = str(g.get("label", g.id))
		head.add_theme_color_override("font_color", DroidMenu.AMBER)
		palette_box.add_child(head)
		for kind in kinds:
			var b := Button.new()
			b.text = str(pal[kind].get("label", kind))
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.focus_mode = Control.FOCUS_NONE
			b.add_theme_color_override("font_color", group_color(str(kind)))
			b.button_down.connect(start_carry.bind(str(kind)))
			palette_box.add_child(b)
			palette_buttons[str(kind)] = b


# ------------------------------------------------------------------ open / close

func is_open() -> bool:
	return root != null and root.visible


func open(layout: Dictionary, save_fn: Callable, cancel_fn: Callable) -> void:
	work = layout.duplicate(true)
	on_save = save_fn
	on_cancel = cancel_fn
	picked = ""
	_carry = ""
	_drag = ""
	message = ""
	root.visible = true
	_mouse_was = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not _counted:
		DroidMenu.open_count += 1
		_counted = true
	_open_mini()
	refresh()


func _close() -> void:
	root.visible = false
	_close_mini()
	if _counted:
		DroidMenu.open_count = maxi(0, DroidMenu.open_count - 1)
		_counted = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = _mouse_was


func _exit_tree() -> void:
	if _counted:
		DroidMenu.open_count = maxi(0, DroidMenu.open_count - 1)
		_counted = false


## Save and close. False (it stays open, saying why) when the plan breaks a rule.
func save() -> bool:
	var c := HomeRanch.check(work)
	if not bool(c.ok):
		_bad = c.bad
		_say(_l("why_" + str(c.why)))
		return false
	_close()
	if on_save.is_valid():
		return bool(on_save.call(work.duplicate(true)))
	return true


func cancel() -> void:
	_close()
	if on_cancel.is_valid():
		on_cancel.call()


# ------------------------------------------------------------------ the 3D miniature (#993)

func _open_mini() -> void:
	_close_mini()
	if mini_mats == null or _row == null:
		hint.text = _l("plan_hint")
		return
	mini = RanchMiniature.new()
	mini.view = self
	mini.setup(mini_mats, mini_env, HomeRanch.owned())
	_row.add_child(mini)
	show_3d = true
	hint.text = "%s  ·  %s" % [_l("plan_hint"), _l("plan_hint_3d")]
	_mini_seen = 0
	sync_mini()
	_apply_view()


func _close_mini() -> void:
	if mini != null and is_instance_valid(mini):
		mini.get_parent().remove_child(mini)
		mini.queue_free()
	mini = null
	show_3d = false
	_apply_view()


## #994: Tab: the 3D view or the flat map (both edit the same layout).
func toggle_view() -> void:
	if mini == null:
		return
	show_3d = not show_3d
	_apply_view()


func _apply_view() -> void:
	if plan == null:
		return
	plan.visible = mini == null or not show_3d
	if mini != null:
		mini.visible = show_3d


## The miniature shows the work as it is now (a drag included), and the pick and
## the pieces in the way.
func sync_mini() -> void:
	if mini == null:
		return
	var h := work.hash()
	if h != _mini_seen:
		_mini_seen = h
		mini.show_layout(work)
	mini.set_marks(picked, _bad)


func _process(_dt: float) -> void:
	if is_open():
		sync_mini()


# ------------------------------------------------------------------ editing (the tests call these)

## Add a piece of `kind` at (x, z), snapped. Its id, or "" when it cannot go there
## (a cap, a rule, or no such kind).
func add_piece(kind: String, x: float, z: float, turn := 0) -> String:
	if not can_add(kind):
		_say(_l("plan_max") if HomeRanch.kind_cfg(kind).has("max") and _count_kind(kind) >= int(HomeRanch.kind_cfg(kind).max) else _l("plan_full"))
		return ""
	var p := { "id": HomeRanch.new_id(work, kind), "kind": kind, "at": [snap(x), snap(z)], "turn": turn }
	(work.pieces as Array).append(p)
	if not _fits(p):
		(work.pieces as Array).erase(p)
		_say(_l("why_" + _why_not(p)))
		refresh()
		return ""
	picked = str(p.id)
	refresh()
	return str(p.id)


func can_add(kind: String) -> bool:
	var kc := HomeRanch.kind_cfg(kind)
	if not HomeRanch.addable(kind):
		return false
	if kc.has("max") and _count_kind(kind) >= int(kc.max):
		return false
	var caps: Dictionary = HomeRanch.cfg().get("caps", {})
	if bool(kc.get("npc", false)):
		return _count(true) < int(caps.get("npcs", 16))
	return _count(false) < int(caps.get("pieces", 40))


func _count(npcs: bool) -> int:
	return (work.get("pieces", []) as Array).filter(func(p): return HomeRanch.is_npc(str(p.get("kind", ""))) == npcs).size()


func _count_kind(kind: String) -> int:
	return HomeRanch.pieces_of(work, kind).size()


## Move piece `id` to (x, z), snapped. False (it stays) when it would break a rule.
func move_piece(id: String, x: float, z: float) -> bool:
	var p := HomeRanch.piece(work, id)
	if p.is_empty():
		return false
	var was: Array = (p.at as Array).duplicate()
	p.at = [snap(x), snap(z)]
	if not _fits(p):
		var why := _why_not(p)
		p.at = was
		_say(_l("why_" + why))
		refresh()
		return false
	refresh()
	return true


## A quarter turn for piece `id` (the picked one). False when it would not fit turned.
func turn_piece(id: String) -> bool:
	var p := HomeRanch.piece(work, id)
	if p.is_empty():
		return false
	var was := int(p.get("turn", 0))
	p.turn = posmod(was + 1, 4)
	if not _fits(p):
		var why := _why_not(p)
		p.turn = was
		_say(_l("why_" + why))
		refresh()
		return false
	refresh()
	return true


func turn_picked() -> void:
	if picked != "":
		turn_piece(picked)


## `id` has a style to pick: the walls (WALLS) or a home.
func has_style(id: String) -> bool:
	if id == WALLS:
		return true
	var p := HomeRanch.piece(work, id)
	return not p.is_empty() and str(HomeRanch.kind_cfg(str(p.get("kind", ""))).get("look", "")) == "home"


## The style of `id` (the walls or a home), "" for anything else.
func style_of(id: String) -> String:
	if id == WALLS:
		return HomeRanch.wall_style(work)
	return RanchHouse.style_of(HomeRanch.piece(work, id)) if has_style(id) else ""


## Give `id` (the walls, or a home) `style`, one of the home's styles. False for
## anything else.
func set_style(id: String, style: String) -> bool:
	if not has_style(id) or not RanchHouse.styles().has(style):
		refresh()
		return false
	if id == WALLS:
		work["walls"] = style
	else:
		HomeRanch.piece(work, id)["style"] = style
	_say("")
	refresh()
	return true


## The next style for `id` (the walls, or a home). False for any other piece.
func style_piece(id: String) -> bool:
	if not has_style(id):
		return false
	return set_style(id, RanchHouse.next_style(style_of(id)))


## T: the picked walls' or home's next style, else the home's.
func style_picked() -> void:
	if has_style(picked):
		style_piece(picked)
		return
	var homes := HomeRanch.pieces_of(work, "home")
	if not homes.is_empty():
		picked = str(homes[0].id)
		style_piece(picked)


## Remove piece `id`. False for the pieces every ranch keeps.
func delete_piece(id: String) -> bool:
	var p := HomeRanch.piece(work, id)
	if p.is_empty():
		return false
	if not HomeRanch.deletable(work, id):
		var k := str(p.kind)
		_say(_l("plan_keep_one" if HomeRanch.many(k) else "plan_keep") % str(HomeRanch.kind_cfg(k).get("label", k)).to_lower())
		return false
	(work.pieces as Array).erase(p)
	if picked == id:
		picked = ""
	refresh()
	return true


func delete_picked() -> void:
	if picked != "":
		delete_piece(picked)


## Make the walls `size` a side (snapped to the yard's step, within min and max).
## False (the walls stay) when a piece would end up outside or in the gate lane:
## those pieces are shown red.
func set_size(size: float) -> bool:
	var y := HomeRanch.yard()
	var step := float(y.get("step", 2))
	var s := clampf(snappedf(size, step), HomeRanch.size_min(), HomeRanch.size_max())
	var was := float(work.size)
	work.size = s
	var bad := HomeRanch.outside(work) + HomeRanch.in_lane(work)
	if not bad.is_empty():
		work.size = was
		refresh()
		_bad = bad
		_say(_l("why_outside"))
		return false
	refresh()
	return true


## A piece being dragged (on the flat map or in the 3D miniature) to (x, z),
## snapped: true where it would fit. Nothing is kept until drop_piece.
func drag_piece(id: String, x: float, z: float) -> bool:
	var p := HomeRanch.piece(work, id)
	if p.is_empty():
		return false
	p.at = [snap(x), snap(z)]
	var ok := _fits(p)
	_bad = [] if ok else [id]
	return ok


## The dragged piece let go: kept where it fits (move_piece's rules), else back at
## `from`, where it was picked up.
func drop_piece(id: String, from: Array) -> bool:
	var p := HomeRanch.piece(work, id)
	if p.is_empty():
		return false
	var now: Array = (p.at as Array).duplicate()
	p.at = from.duplicate()
	return move_piece(id, float(now[0]), float(now[1]))


## A wall corner being dragged: the walls `want` a side (snapped, within the
## limits), the pieces it would leave outside or in the gate lane red. Nothing is
## kept until drop_size.
func drag_size(want: float) -> void:
	var step := float(HomeRanch.yard().get("step", 2))
	work.size = clampf(snappedf(want, step), HomeRanch.size_min(), HomeRanch.size_max())
	_bad = HomeRanch.outside(work) + HomeRanch.in_lane(work)
	if title != null:
		title.text = "%s  -  %s" % [_l("plan_title"), _l("plan_size") % int(work.size)]


## The corner let go: the new size kept (set_size's rules), else back to `from`.
func drop_size(from: float) -> bool:
	var now := float(work.size)
	work.size = from
	return set_size(now)


func snap(v: float) -> float:
	return snappedf(v, float(HomeRanch.yard().get("grid", 1.0)))


## Piece `p` keeps every rule where it is: inside the walls, out of the gate lane,
## off every other piece.
func _fits(p: Dictionary) -> bool:
	return _why_not(p) == ""


func _why_not(p: Dictionary) -> String:
	var f := HomeRanch.foot_of(p)
	var size := float(work.get("size", 64))
	if not HomeRanch.inner_rect(size).encloses(f):
		return "outside"
	if HomeRanch.gate_lane(size).intersects(f):
		return "lane"
	for o in work.get("pieces", []):
		if o != p and str(o.get("id", "")) != str(p.get("id", "")) and HomeRanch.foot_of(o).intersects(f):
			return "overlap"
	return ""


func _say(text: String) -> void:
	message = text
	if msg_label != null:
		msg_label.text = text


func refresh() -> void:
	_bad = HomeRanch.check(work).get("bad", [])
	if title == null:
		return
	title.text = "%s  -  %s" % [_l("plan_title"), _l("plan_size") % int(work.get("size", 64))]
	var caps: Dictionary = HomeRanch.cfg().get("caps", {})
	info.text = _l("plan_count") % [_count(false), int(caps.get("pieces", 40)), _count(true), int(caps.get("npcs", 16))]
	for kind in palette_buttons:
		(palette_buttons[kind] as Button).disabled = not can_add(str(kind))
	var p := HomeRanch.piece(work, picked)
	turn_btn.disabled = p.is_empty()
	style_row.visible = has_style(picked)
	if style_row.visible:
		var walls := picked == WALLS
		style_label.text = _l("plan_style_walls" if walls else "plan_style_home")
		var now := style_of(picked)
		for st in style_buttons:
			var b: Button = style_buttons[st]
			b.text = HomeRanch.wall_label(str(st)) if walls else RanchHouse.label_of(str(st))
			b.set_pressed_no_signal(str(st) == now)
	del_btn.disabled = p.is_empty() or not HomeRanch.deletable(work, str(p.get("id", "")))
	save_btn.disabled = not bool(HomeRanch.check(work).ok)
	plan.queue_redraw()


# ------------------------------------------------------------------ mouse and keys

func start_carry(kind: String) -> void:
	if not can_add(kind):
		_say(_l("plan_full"))
		return
	_carry = kind
	_drag = "new"
	plan.queue_redraw()


func _input(event: InputEvent) -> void:
	if not is_open():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		match k:
			KEY_ESCAPE:
				if _carry != "":
					_carry = ""
					_drag = ""
					plan.queue_redraw()
				else:
					cancel()
			KEY_ENTER, KEY_KP_ENTER:
				save()
			KEY_TAB:
				toggle_view()
			KEY_R:
				turn_picked()
			KEY_T:
				style_picked()
			KEY_DELETE, KEY_BACKSPACE:
				delete_picked()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		get_viewport().set_input_as_handled()
		return
	# A palette piece being carried: it follows the mouse over the plan, wherever
	# the press started (the palette's button keeps the mouse otherwise).
	if _carry != "":
		if event is InputEventMouseMotion:
			plan.queue_redraw()
		elif event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
				_carry = ""
				_drag = ""
				plan.queue_redraw()
				get_viewport().set_input_as_handled()
			elif mb.button_index == MOUSE_BUTTON_LEFT and plan.get_global_rect().has_point(mb.global_position):
				if mb.pressed or _drag == "new":
					var at: Vector2 = plan.to_yard(plan.get_local_mouse_position())
					var kind := _carry
					_carry = ""
					_drag = ""
					add_piece(kind, at.x, at.y)
					get_viewport().set_input_as_handled()
			elif mb.button_index == MOUSE_BUTTON_LEFT and mini != null and mini.visible \
					and mini.get_global_rect().has_point(mb.global_position) and (mb.pressed or _drag == "new"):
				var f: Vector3 = mini.ray_floor(mb.global_position - mini.get_global_rect().position)
				var kind := _carry
				_carry = ""
				_drag = ""
				if f != Vector3.INF:
					add_piece(kind, f.x, f.z)       # #994: dropped straight into the 3D yard
				get_viewport().set_input_as_handled()
			elif mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and _drag == "new":
				_drag = ""                     # let go over the palette: it stays in hand; click the yard to drop it


## The plan itself: the yard drawn to fit, and its mouse.
class Plan extends Control:
	const Icons := preload("res://src/ui/map_icons.gd")
	const HANDLE := 9.0                ## px: a wall corner you drag
	var view: RanchPlanView

	## Pixels a metre, and the yard's middle on screen.
	func px() -> float:
		var room := HomeRanch.size_max() + 6.0
		return minf(size.x, size.y) / room

	func mid() -> Vector2:
		return size * 0.5

	## Ranch (x, z) to the plan's pixels: +x (the gate) right, +z down.
	func to_px(p: Vector2) -> Vector2:
		return mid() + p * px()

	func to_yard(at: Vector2) -> Vector2:
		return (at - mid()) / px()

	func _gui_input(event: InputEvent) -> void:
		if not view.is_open():
			return
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index != MOUSE_BUTTON_LEFT:
				return
			if mb.pressed:
				_press(mb.position)
			else:
				_release(mb.position)
			accept_event()
		elif event is InputEventMouseMotion:
			_motion((event as InputEventMouseMotion).position)
			accept_event()

	func _press(at: Vector2) -> void:
		if view._carry != "":
			return                        # the view's _input drops it
		var s := float(view.work.get("size", 64))
		var h := HomeRanch.half(s)
		for c: Vector2 in [Vector2(h, h), Vector2(-h, h), Vector2(h, -h), Vector2(-h, -h)]:
			if at.distance_to(to_px(c)) <= HANDLE * 1.6:
				view._drag = "corner"
				view._drag_from = [s, 0.0]
				return
		var y := to_yard(at)
		var hit := ""
		for p in view.work.get("pieces", []):
			if HomeRanch.foot_of(p).has_point(y):
				hit = str(p.id)                # the last drawn (on top) wins
		if hit == "" and on_wall(y, s):
			view.picked = WALLS                # the walls: their style, nothing to drag
			view.refresh()
			return
		view.picked = hit
		if hit != "":
			var p := HomeRanch.piece(view.work, hit)
			view._drag = "piece"
			view._drag_from = (p.at as Array).duplicate()
			view._drag_off = Vector2(float(p.at[0]), float(p.at[1])) - y
		view.refresh()

	## Yard point `y` is on the walls (within a metre, or a few pixels), not the gate.
	func on_wall(y: Vector2, s: float) -> bool:
		var h := HomeRanch.half(s)
		var tol := clampf(6.0 / px(), 1.0, 2.0) if px() > 0.0 else 1.0
		var ax := absf(y.x)
		var az := absf(y.y)
		if absf(az - h) <= tol and ax <= h + tol:
			return true
		return absf(ax - h) <= tol and az <= h + tol and not (y.x > 0.0 and az < HomeRanch.gate_w() * 0.5)

	func _motion(at: Vector2) -> void:
		match view._drag:
			"piece":
				var y := to_yard(at) + view._drag_off
				view.drag_piece(view.picked, y.x, y.y)
				queue_redraw()
			"corner":
				var y := to_yard(at)
				view.drag_size(maxf(absf(y.x), absf(y.y)) * 2.0)
				queue_redraw()

	func _release(_at: Vector2) -> void:
		match view._drag:
			"piece":
				view.drop_piece(view.picked, view._drag_from)
			"corner":
				view.drop_size(float(view._drag_from[0]))
		view._drag = ""
		view.refresh()

	func _draw() -> void:
		var k := px()
		draw_rect(Rect2(Vector2.ZERO, size), view._c("sand", "#3a2f22"))
		var s := float(view.work.get("size", 64))
		var h := HomeRanch.half(s)
		var yard := Rect2(to_px(Vector2(-h, -h)), Vector2(s, s) * k)
		draw_rect(yard, view._c("yard", "#8a7656"))
		# The 1 m grid, every 4 m drawn.
		var gc := view._c("grid", "#00000022")
		var g := -h + 4.0
		while g < h:
			draw_line(to_px(Vector2(g, -h)), to_px(Vector2(g, h)), gc, 1.0)
			draw_line(to_px(Vector2(-h, g)), to_px(Vector2(h, g)), gc, 1.0)
			g += 4.0
		var lane := HomeRanch.gate_lane(s)
		draw_rect(Rect2(to_px(lane.position), lane.size * k), view._c("lane", "#c9b07a55"))
		# The walls, the gate's gap on the right.
		var wc := view._c("pick", "#fff2c0") if view.picked == WALLS else view._c("wall", "#e6d3ae")
		var wt := maxf(2.0, HomeRanch.wall_t() * k) * (2.0 if view.picked == WALLS else 1.0)
		var gw := HomeRanch.gate_w() * 0.5
		draw_line(to_px(Vector2(-h, -h)), to_px(Vector2(h, -h)), wc, wt)
		draw_line(to_px(Vector2(-h, h)), to_px(Vector2(h, h)), wc, wt)
		draw_line(to_px(Vector2(-h, -h)), to_px(Vector2(-h, h)), wc, wt)
		draw_line(to_px(Vector2(h, -h)), to_px(Vector2(h, -gw)), wc, wt)
		draw_line(to_px(Vector2(h, gw)), to_px(Vector2(h, h)), wc, wt)
		var gate := view._c("gate", "#58e6d4")
		draw_circle(to_px(Vector2(h, -gw)), maxf(3.0, 0.9 * k), gate)
		draw_circle(to_px(Vector2(h, gw)), maxf(3.0, 0.9 * k), gate)
		# T-52 and the way out.
		var t := HomeRanch.t52_local(s)
		Icons.draw(self, "droid", to_px(Vector2(t.x, t.z)), maxf(6.0, 1.4 * k), gate)
		# The pieces: their foot, a tick on the side they face, their icon.
		var batch := Icons.Batch.new()
		var font := ThemeDB.fallback_font
		var bad := view._c("bad", "#ff4a3a")
		var pick := view._c("pick", "#fff2c0")
		for p in view.work.get("pieces", []):
			var kind := str(p.get("kind", ""))
			var kc := HomeRanch.kind_cfg(kind)
			var f := HomeRanch.foot_of(p)
			var col: Color = view.group_color(kind)
			var r := Rect2(to_px(f.position), f.size * k)
			var is_bad: bool = view._bad.has(str(p.id))
			var is_pick := str(p.id) == view.picked
			var c := Vector2(float(p.at[0]), float(p.at[1]))
			if bool(kc.get("npc", false)):
				draw_circle(to_px(c), maxf(4.0, 0.7 * k), bad if is_bad else col)
				if is_pick:
					draw_arc(to_px(c), maxf(6.0, 1.0 * k), 0.0, TAU, 20, pick, 2.0)
			else:
				var box := HomeRanch.size_of(kind)
				var bs := Vector2(box.x, box.z)
				if posmod(int(p.get("turn", 0)), 2) == 1:
					bs = Vector2(bs.y, bs.x)
				draw_rect(r, Color(bad if is_bad else col, 0.28))
				draw_rect(Rect2(to_px(c - bs * 0.5), bs * k), Color(bad if is_bad else col, 0.85))
				draw_rect(r, pick if is_pick else Color(0, 0, 0, 0.5), false, 2.0 if is_pick else 1.0)
				var fd := HomeRanch.turned(Vector3(1, 0, 0), int(p.get("turn", 0)))
				var edge := c + Vector2(fd.x, fd.z) * (bs.x * 0.5 if absf(fd.x) > 0.5 else bs.y * 0.5)
				draw_line(to_px(c), to_px(edge), Color(0, 0, 0, 0.55), 2.0)
			var icon := str(kc.get("icon", ""))
			if icon != "" and Icons.has(icon):
				Icons.add(batch, icon, to_px(c), clampf(minf(f.size.x, f.size.y) * k * 0.32, 5.0, 16.0), Color(1, 1, 1, 0.92))
			if not bool(kc.get("npc", false)) and f.size.x * k > 44.0:
				var lbl := str(kc.get("label", kind))
				if str(kc.get("look", "")) == "home":
					lbl = "%s  -  %s" % [lbl, RanchHouse.label_of(RanchHouse.style_of(p))]
				draw_string(font, to_px(c) + Vector2(-f.size.x * k * 0.5 + 3.0, f.size.y * k * 0.5 - 4.0), lbl,
					HORIZONTAL_ALIGNMENT_LEFT, f.size.x * k - 6.0, 11, Color(0, 0, 0, 0.8))
		batch.flush(self)
		# The corners you drag.
		var hc := view._c("handle", "#ffcf6a")
		for cc: Vector2 in [Vector2(h, h), Vector2(-h, h), Vector2(h, -h), Vector2(-h, -h)]:
			draw_rect(Rect2(to_px(cc) - Vector2.ONE * HANDLE * 0.5, Vector2.ONE * HANDLE), hc)
		# A palette piece in hand, under the mouse.
		if view._carry != "":
			var m := get_local_mouse_position()
			var y := to_yard(m)
			var probe := { "id": "_carry", "kind": view._carry, "at": [view.snap(y.x), view.snap(y.y)], "turn": 0 }
			var f := HomeRanch.foot_of(probe)
			var ok: bool = view._fits(probe)
			draw_rect(Rect2(to_px(f.position), f.size * k), Color(view.group_color(view._carry) if ok else bad, 0.5))
			draw_rect(Rect2(to_px(f.position), f.size * k), pick, false, 1.5)
