class_name RetroHud
extends CanvasLayer
## Issue #52: the 80s HUD frame. A banner across the top (planet, town, credits)
## and a footer along the bottom (health, stamina and jetpack fuel as tick bars:
## VitalBars). Click either, or press F1, for the info screen: where you are, the
## time, money, speeders, standing with every faction and the latest news. The
## minimap (Minimap) sits bottom left, over the footer.
## Money in or out also shows as a line under the credits (CreditToast).
##
## It only reads: WorldState, the player and the town's look. Styled by RetroSkin.

const REFRESH := 0.25                 ## seconds between redraws of the numbers

var demo                              ## town_demo.gd
var banner: PanelContainer
var footer: PanelContainer
var info: PanelContainer
var _place: Label
var _money: Label
var vitals: VitalBars                 ## the footer's tick bars
var _hint: Label
var minimap: Minimap                  ## bottom left, over the footer
var _info_text: Label
var credit_toast: CreditToast         ## +/- credits under the banner's credits, top right
var _left := 0.0


func _ready() -> void:
	layer = 4
	process_mode = Node.PROCESS_MODE_ALWAYS
	banner = _strip(Control.PRESET_TOP_WIDE)
	_place = _cell(banner, HORIZONTAL_ALIGNMENT_LEFT)
	_money = _cell(banner, HORIZONTAL_ALIGNMENT_RIGHT)
	footer = _strip(Control.PRESET_BOTTOM_WIDE)
	vitals = VitalBars.new()
	footer.get_child(0).add_child(vitals)
	_hint = _cell(footer, HORIZONTAL_ALIGNMENT_RIGHT)
	_hint.size_flags_horizontal = Control.SIZE_SHRINK_END
	_hint.text = "[M] SETTINGS"       # M opens the same panel (on its Map page); F11 still works
	minimap = Minimap.new()
	minimap.hud = self
	add_child(minimap)
	move_child(minimap, 0)            # under the strips and the info screen
	info = PanelContainer.new()
	info.set_anchors_preset(Control.PRESET_CENTER)
	info.offset_left = -330
	info.offset_right = 330
	info.offset_top = -250
	info.offset_bottom = 250
	info.grow_horizontal = Control.GROW_DIRECTION_BOTH   # longer text grows it both ways: it stays centred
	info.grow_vertical = Control.GROW_DIRECTION_BOTH
	info.visible = false
	info.gui_input.connect(_on_click)
	add_child(info)
	_info_text = Label.new()
	_info_text.add_theme_font_size_override("font_size", 20)
	info.add_child(_info_text)
	credit_toast = CreditToast.new()
	add_child(credit_toast)
	refresh()


## A full-width strip at the top or bottom edge.
func _strip(preset: int) -> PanelContainer:
	var p := PanelContainer.new()
	p.set_anchors_preset(preset)
	if preset == Control.PRESET_TOP_WIDE:
		p.offset_bottom = 40
	else:
		p.offset_top = -40
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.85)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.gui_input.connect(_on_click)
	p.tooltip_text = "Info [F1]"
	add_child(p)
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(h)
	return p


func _cell(strip: PanelContainer, align: int) -> Label:
	var l := Label.new()
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 19)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.get_child(0).add_child(l)
	return l


func _on_click(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		toggle_info()
		get_viewport().set_input_as_handled()


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_F1:
		toggle_info()
		get_viewport().set_input_as_handled()


func toggle_info() -> void:
	info.visible = not info.visible
	refresh()


static var _last_place := ""        ## the banner's last place, across scenes
static var _last_vitals: Array = [] ## the footer's last readings, across scenes


func _process(dt: float) -> void:
	_show_vitals()                    # every frame: a tick goes out the moment it is spent
	_left -= dt
	if _left <= 0.0:
		_left = REFRESH
		refresh()


func refresh() -> void:
	if banner == null:
		return
	var talking: bool = demo != null and demo.bar != null and demo.bar.is_talking()
	footer.visible = not talking          # the chat box sits there
	var planet := str(demo.planet_name) if demo != null else ""
	var town := str(demo.town_name) if demo != null else ""
	if planet == "" and town == "" and _last_place != "":
		_place.text = _last_place     # a handoff's scene names its places a moment later: keep the old ones till then
	else:
		_place.text = "%s // %s" % [(planet if planet != "" else "UNCHARTED").to_upper(),
			(town if town != "" else "OUTPOST").to_upper()]
		_last_place = _place.text
	_money.text = "CR %d" % WorldState.credits
	_show_vitals()
	if info.visible:
		_info_text.text = info_text()


## "18:40", from the look's hour (F11 slider) when it has one.
func clock_text() -> String:
	var h := -1.0
	if demo != null and demo.look != null:
		h = float(demo.look.hour)
	if h < 0.0:
		h = { "dawn": 6.5, "golden": 17.5, "noon": 12.0, "dusk": 19.5, "night": 23.0 }.get(str(WorldState.time_of_day), 12.0)
	return "%02d:%02d" % [int(h) % 24, int(fposmod(h, 1.0) * 60.0)]


func _player():
	return demo._player if demo != null else null


## The footer's readings, left to right: [{ key ("hp" | "sta" | "fuel"), frac, text }].
func readings() -> Array:
	var out: Array = []
	var p = _player()
	if p != null and p.health != null:
		var hp := float(p.health.hp)
		out.append({ "key": "hp", "frac": hp / maxf(1.0, float(p.health.max_hp)), "text": "%03d" % int(hp) })
	var kit = demo.player_kit if demo != null else null
	if kit != null and kit.weapons != null and kit.weapons.combo != null:
		var b = kit.weapons.combo.blade
		out.append({ "key": "sta", "frac": b.stamina / maxf(1.0, b.max_stamina), "text": "" })
	if p != null and p.jetpack != null:
		out.append({ "key": "fuel", "frac": p.jetpack.fuel / maxf(0.01, p.jetpack.fuel_max()), "text": "" })
	return out


func _show_vitals() -> void:
	if vitals == null:
		return
	var v := readings()
	if _last_vitals.size() > v.size() and demo != null and demo.get("staging") == true \
			and demo.get("staged") != null and not demo.staged.done:
		v = _last_vitals              # a handoff's scene builds the body and gear a moment later: keep the old readings till then
	vitals.show_rows(v)
	_last_vitals = v


static func standing_word(v: int) -> String:
	if v <= -40:
		return "HOSTILE"
	if v < -5:
		return "UNFRIENDLY"
	if v <= 10:
		return "NEUTRAL"
	if v < 40:
		return "FRIENDLY"
	return "ALLIED"


func info_text() -> String:
	var t := PackedStringArray()
	t.append("==[ STATUS ]===================")
	t.append("PLANET    %s" % (str(demo.planet_name) if demo != null else "?"))
	t.append("TOWN      %s" % (str(demo.town_name) if demo != null else "?"))
	t.append("TIME      %s  %s" % [clock_text(), str(WorldState.time_of_day).to_upper()])
	t.append("CREDITS   %d" % WorldState.credits)
	var goal := str(Objective.current().get("text", ""))
	if goal != "":
		t.append("GOAL      " + goal.left(52))           # issue #327: what the pointer is on
	t.append("SPEEDERS  %d" % WorldState.count("speeders_owned"))
	for s in ShipUpgrades.owned_lines():                # issue #207: your ships and their upgrades
		t.append("SHIP      " + str(s).left(52))
	if GearUpgrades.owned_line() != "":                 # issue #208: the fence's upgrades
		t.append("GEAR      " + GearUpgrades.owned_line().left(52))
	t.append("")
	t.append("==[ STANDING ]=================")
	for f in WorldState.FACTIONS:
		if not StandingNews.shown(f):
			continue                                    # the smugglers: nothing reads their standing
		var v := int(WorldState.standing.get(f, 0))
		t.append("%-17s %s %+4d %s" % [str(f).capitalize(), RetroUI.bar((v + 100) / 200.0, 10), v, standing_word(v)])
	if Objective.home():
		t.append("")
		t.append("==[ CONTROL ]==================")    # issue #187: who holds each place
		for s in Territory.summary():
			t.append("  " + str(s))
	t.append("")
	t.append("==[ LATEST ]===================")
	var ev: Array = WorldState.events.slice(-4)
	if ev.is_empty():
		t.append("  quiet so far")
	for e in ev:
		t.append("  " + str(e.get("text", "")).left(52))
	t.append("")
	t.append("[F1] or click to close")
	return "\n".join(t)
