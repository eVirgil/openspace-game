class_name DialoguePanel
extends CanvasLayer
## The chat card (M12; issue #951 made it small). A narrow card at the left edge,
## like T-89's tutorial card and the talk card (TalkCard): their name and mood, the
## AI notice in one short line (issue #29), only their last line (streamed by real
## deltas, not fake typing), and the topics as tiles, an icon and a word each
## (issue #328's topics, shown whatever the AI is doing). A "Say..." tile opens the
## text field; the history is one key away ([H], or its tile) and hidden at first.
## Enter speaks while typing, Esc stops typing, Esc again leaves.
##
## The job card, a price card (issue #42) and "Work" (the jobs this character has
## for you now, as a list to pick from) sit at the right edge, beside the card,
## never over it. A wrap-up and a new job come one after the other (queue_next):
## the wrap-up first, then [Enter] or Next brings the job's line and its card. The
## line shrinks its font to fit the card.
##
## Keys while not typing: W/S/A/D or the arrows move a highlight over the tiles,
## Enter presses the lit one.

signal submitted(text: String)
signal leave_requested
signal job_answered(job_id: String, accepted: bool)
signal sale_answered(item_id: String, accepted: bool)   ## issue #42: the speeder card
signal topic_picked(topic_id: String)                   ## issue #328: a topic tile
signal advanced(text: String)                           ## Next pressed: the queued line is up

const TalkCardT := preload("res://src/ui/talk_card.gd")
const HISTORY_LINES := 10
const LINE_MAX := 150.0              ## the line's most height before its font shrinks
const LINE_MIN := 24.0
const HISTORY_H := 120.0             ## the history's height while it is shown
const AMBER := Color("#e0a050")
const DIM := Color(0.85, 0.8, 0.72)

var npc_name := "Cantina Owner"
var _root: PanelContainer
var _notice: Label
var _name: Label
var _mood: Label
var _history: RichTextLabel
var _line: RichTextLabel
var _field: LineEdit
var _money: Label
var _hint: Label
var _job: PanelContainer
var _job_title: Label
var _job_text: Label
var _job_list: VBoxContainer         ## "Work": one button a job
var _job_scroll: ScrollContainer     ## the job's text, scrolling past what the screen leaves
var _job_id := ""
var _job_kind := "job"               ## "job" or "sale": which signal the card answers with
var _yes: Button
var _no: Button
var _lines: Array = []
var _topics: GridContainer           ## issue #328: the topic tiles ([] hides them)
var _say_row: HBoxContainer          ## "Say..." and "History": not topics
var _say: Button
var _hist_btn: Button
var _v: VBoxContainer
var _next_row: HBoxContainer
var _next: Button
var _queued := {}                    ## { text, job }: what Next brings up ({} = nothing)
var _lit := -1                       ## the tile under the keys' highlight (-1: none)
var _width := 380.0


func _ready() -> void:
	layer = 6
	_root = PanelContainer.new()
	_root.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_root.grow_vertical = Control.GROW_DIRECTION_BOTH
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.04, 0.035, 0.94)
	sb.border_color = Color("#c9a35e")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(12)
	_root.add_theme_stylebox_override("panel", sb)
	add_child(_root)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_root.add_child(v)
	_v = v
	var head := HBoxContainer.new()
	v.add_child(head)
	_name = _label(RetroUI.size("dialogue_name", 18), AMBER)
	_name.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.add_child(_name)
	_mood = _label(RetroUI.size("dialogue_small", 12), DIM)
	_mood.autowrap_mode = TextServer.AUTOWRAP_OFF
	_mood.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mood.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_mood)
	_money = _label(RetroUI.size("dialogue_small", 12), DIM)
	_money.autowrap_mode = TextServer.AUTOWRAP_OFF
	_money.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_money)
	_notice = _label(RetroUI.size("dialogue_hint", 12), Color("#9fc7e8"))
	_notice.visible = false
	v.add_child(_notice)
	_history = RichTextLabel.new()
	_history.bbcode_enabled = true
	_history.scroll_following = true
	_history.custom_minimum_size = Vector2(0, HISTORY_H)
	_history.add_theme_font_size_override("normal_font_size", RetroUI.size("dialogue_history", 14))
	_history.add_theme_color_override("default_color", Color(0.86, 0.82, 0.76))
	_history.visible = false
	v.add_child(_history)
	_line = RichTextLabel.new()
	_line.bbcode_enabled = true
	_line.fit_content = false                # _fit_line sizes it
	_line.scroll_active = false
	_line.custom_minimum_size = Vector2(0, LINE_MIN)
	_line.add_theme_font_size_override("normal_font_size", RetroUI.size("dialogue_line", 17))
	_line.add_theme_font_size_override("italics_font_size", RetroUI.size("dialogue_line", 17))
	_line.add_theme_color_override("default_color", Color(1.0, 0.97, 0.9))
	v.add_child(_line)
	_next_row = HBoxContainer.new()
	_next_row.alignment = BoxContainer.ALIGNMENT_END
	_next_row.visible = false
	v.add_child(_next_row)
	_next = _tile_button(TalkCardT.word("next") + "  [Enter]", "next", 14)
	_next.pressed.connect(advance)
	_next_row.add_child(_next)
	_topics = GridContainer.new()
	_topics.columns = int(TalkCardT.num("tile_cols", 3))
	_topics.add_theme_constant_override("h_separation", 6)
	_topics.add_theme_constant_override("v_separation", 6)
	_topics.visible = false
	v.add_child(_topics)
	_say_row = HBoxContainer.new()
	_say_row.add_theme_constant_override("separation", 6)
	v.add_child(_say_row)
	_say = _tile_button(TalkCardT.word("say"), "say", RetroUI.size("dialogue_topic", 13))
	_say.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_say.pressed.connect(open_say)
	_say_row.add_child(_say)
	_hist_btn = _tile_button(TalkCardT.word("history"), "history", RetroUI.size("dialogue_topic", 13))
	_hist_btn.pressed.connect(toggle_history)
	_say_row.add_child(_hist_btn)
	_field = LineEdit.new()
	_field.placeholder_text = TalkCardT.word("say_placeholder")
	_field.add_theme_font_size_override("font_size", RetroUI.size("dialogue_field", 15))
	_field.max_length = 300
	_field.text_submitted.connect(_on_submit)
	_field.visible = false
	v.add_child(_field)
	_hint = _label(RetroUI.size("dialogue_hint", 12), Color(0.65, 0.62, 0.58))
	_hint.text = TalkCardT.word("chat_hint")
	v.add_child(_hint)
	_build_job_card()
	# Like TutorialCard: whenever what a card holds changes size, it is re-centred
	# at that size (never left at a taller, older one).
	_root.minimum_size_changed.connect(_refit)
	_job.minimum_size_changed.connect(_refit)
	get_viewport().size_changed.connect(fit)
	fit()
	visible = false


func _label(size: int, color: Color) -> Label:
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


## A tile: an icon over one word (or an icon beside it, for the wide ones).
func _tile_button(text: String, icon_name: String, size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = TalkCardT.icon(icon_name, int(TalkCardT.num("chip_icon", 18)))
	b.focus_mode = Control.FOCUS_NONE       # Enter stays the text field's
	b.set_meta("retro_icon_tint", true)     # RetroSkin tints the icon with the text
	b.add_theme_font_size_override("font_size", size)
	return b


## Size the card to the window: chat_w, never past the middle less half_gap (the
## crosshair stays clear); its height is what it holds. The job card sits at the
## right edge, as wide as the other half leaves.
func fit() -> void:
	var vp := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1920, 1080)
	var edge := TalkCardT.num("edge", 24)
	var half := vp.x * 0.5 - edge - TalkCardT.num("half_gap", 16)
	_width = maxf(minf(TalkCardT.num("chat_w", 380), half), 220.0)
	_root.offset_left = edge
	_root.offset_right = edge + _width
	var inner := _width - 28.0
	for l in [_notice, _hint]:
		l.custom_minimum_size.x = inner
	var cols := _topics.columns
	var tw := (inner - 6.0 * (cols - 1) - 2.0) / cols
	for b in _topics.get_children():
		(b as Control).custom_minimum_size = Vector2(tw, 30)
	var jw := maxf(minf(TalkCardT.num("job_w", 360), half), 220.0)
	_job.offset_right = -edge
	_job.offset_left = -edge - jw
	_job_text.custom_minimum_size.x = jw - 32.0
	_fit_line()
	_center()


## Keep both cards centred on the screen's height as their content changes.
func _center() -> void:
	var h := _root.get_combined_minimum_size().y
	_root.offset_top = -h * 0.5
	_root.offset_bottom = h * 0.5
	_root.size.y = h
	var jh := _job.get_combined_minimum_size().y
	_job.offset_top = -jh * 0.5
	_job.offset_bottom = jh * 0.5
	_job.size.y = jh


func box_size() -> Vector2:
	return Vector2(_root.offset_right - _root.offset_left, _root.offset_bottom - _root.offset_top)


## Issue #29: the notice, one short line under their name ("" hides it).
func set_notice(text: String) -> void:
	_notice.text = text
	_notice.visible = text != ""
	_refit()


func notice() -> String:
	return _notice.text if _notice.visible else ""


## Issue #29: the notice again, highlighted, in the history.
func post_notice(text: String) -> void:
	_add_history("[color=#9fc7e8][b]%s[/b][/color]" % text.replace("[", "("))


func history_text() -> String:
	return _history.text


## The history ([H]): hidden at first, shown over their line.
func toggle_history() -> void:
	_history.visible = not _history.visible
	_refit()


func history_shown() -> bool:
	return _history.visible


func _build_job_card() -> void:
	_job = PanelContainer.new()
	_job.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_job.grow_vertical = Control.GROW_DIRECTION_BOTH
	_job.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.09, 0.07, 0.95)
	sb.border_color = AMBER
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(12)
	_job.add_theme_stylebox_override("panel", sb)
	add_child(_job)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_job.add_child(v)
	_job_title = _label(RetroUI.size("job_title", 17), AMBER)
	v.add_child(_job_title)
	_job_text = _label(RetroUI.size("job_text", 14), Color(0.95, 0.92, 0.85))
	_job_scroll = ScrollContainer.new()
	_job_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_job_scroll.add_child(_job_text)
	v.add_child(_job_scroll)
	_job_list = VBoxContainer.new()
	_job_list.add_theme_constant_override("separation", 4)
	v.add_child(_job_list)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_END
	h.add_theme_constant_override("separation", 6)
	v.add_child(h)
	_no = Button.new()
	_no.text = "Not now"
	_no.add_theme_font_size_override("font_size", RetroUI.size("job_button", 14))
	_no.pressed.connect(func(): _answer(false))
	h.add_child(_no)
	_yes = Button.new()
	_yes.text = "Take the job"
	_yes.add_theme_font_size_override("font_size", RetroUI.size("job_button", 14))
	_yes.pressed.connect(func(): _answer(true))
	h.add_child(_yes)
	_job.visible = false


func open(name_text: String, greeting: String) -> void:
	npc_name = name_text
	_name.text = name_text.to_upper()
	_lines.clear()
	_history.text = ""
	_history.visible = false
	_field.visible = false
	_lit = -1
	visible = true
	set_line(greeting)
	_update_say()
	focus()


func close() -> void:
	visible = false
	_job.visible = false
	_field.visible = false
	_set_queued({})


func focus() -> void:
	if _field != null and visible and _field.visible:
		_field.grab_focus()


## "Say...": the text field opens under the tiles, ready to type.
func open_say() -> void:
	if not _field.editable:
		return
	_field.visible = true
	_field.grab_focus()
	_update_say()


func say_open() -> bool:
	return _field.visible


func _close_say() -> void:
	_field.release_focus()
	_field.visible = false
	_field.text = ""
	_update_say()


func _update_say() -> void:
	_say.visible = not _field.visible
	if has_next():
		_hint.text = TalkCardT.word("chat_hint_next")
	elif _field.visible:
		_hint.text = TalkCardT.word("chat_hint_typing")
	else:
		_hint.text = TalkCardT.word("chat_hint")
	_refit()


func set_mood(m: String) -> void:
	_mood.text = "  " + m


func set_money(credits: int, tab: int) -> void:
	_money.text = "%d cr" % credits + ("   tab %d" % tab if tab > 0 else "")


## The streamed subtitle (replaced as more words arrive).
func set_line(text: String, thinking: bool = false) -> void:
	_line.text = ("[i]" + text + "[/i]") if thinking else text
	_fit_line()


func line_text() -> String:
	return _line.get_parsed_text()


func line_font_size() -> int:
	return _line.get_theme_font_size("normal_font_size")


## The line's font, largest first, down until the words fit LINE_MAX; the line then
## takes just that height. Past the smallest size it scrolls.
func _fit_line() -> void:
	if _line == null or _v == null:
		return
	var full := RetroUI.size("dialogue_line", 17)
	var smallest := maxi(12, int(full * 0.72))
	var text := _line.get_parsed_text()
	var w := _width - 32.0
	var font := _line.get_theme_font("normal_font")
	# What the screen leaves the line once everything else on the card has its room.
	var vp := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1920, 1080)
	var others := _root.get_combined_minimum_size().y - _line.custom_minimum_size.y
	var room := clampf(vp.y - 16.0 - others, LINE_MIN * 2.0, LINE_MAX)
	var size := full
	var h := 0.0
	while true:
		h = _text_height(font, text, w, size)
		if h <= room or size <= smallest:
			break
		size -= 1
	_line.add_theme_font_size_override("normal_font_size", size)
	_line.add_theme_font_size_override("italics_font_size", size)
	_line.scroll_active = h > room
	_line.custom_minimum_size = Vector2(w, clampf(h, LINE_MIN, room))
	_refit()


static func _text_height(font: Font, text: String, w: float, size: int) -> float:
	if font == null or text == "":
		return 0.0
	# A little over the font's own measure: the label adds line spacing.
	return font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, w, size).y * 1.12 + 4.0


## The job card's text takes what the screen leaves it, and scrolls past that.
func _fit_job() -> void:
	if _job_scroll == null:
		return
	var vp := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1920, 1080)
	var w := _job_text.custom_minimum_size.x
	var h := _text_height(_job_text.get_theme_font("font"), _job_text.text, w, _job_text.get_theme_font_size("font_size"))
	var rest := _job_title.get_combined_minimum_size().y + _job_list.get_combined_minimum_size().y \
		+ _yes.get_combined_minimum_size().y + 60.0
	_job_scroll.custom_minimum_size = Vector2(w, clampf(h, 0.0, maxf(vp.y - 16.0 - rest, 40.0)))
	_job_scroll.visible = _job_text.visible


## The cards' heights follow what they hold: once now, again after the layout.
func _refit() -> void:
	if _root == null:
		return
	_fit_job()
	_center()
	if is_inside_tree():
		_center.call_deferred()


func job_box() -> Rect2:
	return _job.get_global_rect()


func panel_box() -> Rect2:
	return _root.get_global_rect()


# ------------------------------------------------------------------ one line, then the next

## Put `text` (and `job`'s card, if any) behind a Next button: the current line
## stays up until the player has read it. Input waits meanwhile.
func queue_next(text: String, job: Dictionary = {}) -> void:
	_set_queued({ "text": text, "job": job })


func has_next() -> bool:
	return not _queued.is_empty()


## The queued line up (the one before into the history), then its card.
func advance() -> void:
	if _queued.is_empty():
		return
	var q := _queued
	_set_queued({})
	commit_line()
	set_line(str(q.text))
	if not (q.job as Dictionary).is_empty():
		show_job(q.job)
	advanced.emit(str(q.text))


func _set_queued(q: Dictionary) -> void:
	_queued = q
	if _next_row == null:
		return
	_next_row.visible = not q.is_empty()
	set_input_enabled(q.is_empty())
	_update_say()


## Move the current line into the history.
func commit_line() -> void:
	var t := _line.text
	if t != "":
		_add_history("[color=#e0a050]%s:[/color] %s" % [npc_name, t])


func add_player_line(text: String) -> void:
	_add_history("[color=#9ad0c8]You:[/color] " + text.replace("[", "("))


func _add_history(bb: String) -> void:
	_lines.append(bb)
	while _lines.size() > HISTORY_LINES:
		_lines.pop_front()
	_history.text = "\n".join(_lines)


func set_input_enabled(on: bool) -> void:
	_field.editable = on
	_say.disabled = not on
	for b in _topics.get_children():
		(b as Button).disabled = not on
	if on:
		focus()


## Issue #328: the topic tiles, [{ id, label }] ([] hides them; the text field
## then opens by itself, there being nothing else to pick).
func set_topics(list: Array) -> void:
	for b in _topics.get_children():
		_topics.remove_child(b)
		b.queue_free()
	for t in list:
		var key := TalkCardT.tile_of(str(t.id))
		var b := _tile_button(str(t.label), key if key != "" else "dot", RetroUI.size("dialogue_topic", 13))
		b.name = str(t.id)
		b.clip_text = true
		b.add_theme_constant_override("icon_max_width", 14)
		b.add_theme_constant_override("h_separation", 3)
		b.add_theme_font_size_override("font_size", RetroUI.size("dialogue_topic", 13) - 1)
		b.disabled = not _field.editable        # a menu put up mid-answer waits for it
		b.pressed.connect(func(): topic_picked.emit(str(t.id)))
		b.mouse_entered.connect(func(): _light(_tiles().find(b)))
		_topics.add_child(b)
	_topics.visible = not list.is_empty()
	_lit = -1
	if list.is_empty() and visible and not _field.visible:
		open_say()
	fit()


func topic_ids() -> Array:
	return _topics.get_children().map(func(b): return str(b.name))


## Tests and bots press a topic tile through here.
func press_topic(id: String) -> bool:
	for b in _topics.get_children():
		if str(b.name) == id and not (b as Button).disabled:
			topic_picked.emit(id)
			return true
	return false


## The tiles the keys move over: the topics, then Say and History.
func _tiles() -> Array:
	var out: Array = _topics.get_children().filter(func(b): return not b.is_queued_for_deletion())
	if _say.visible:
		out.append(_say)
	out.append(_hist_btn)
	return out


func _light(i: int) -> void:
	var t := _tiles()
	_lit = i
	for j in t.size():
		var b: Button = t[j]
		if j == i:
			b.add_theme_stylebox_override("normal", RetroUI._fill(RetroUI.accent, 6.0))
			b.add_theme_color_override("font_color", Color.BLACK)
			b.add_theme_color_override("icon_normal_color", Color.BLACK)
		else:
			b.add_theme_stylebox_override("normal", RetroUI.box(0.85, 1, 6.0))
			b.add_theme_color_override("font_color", RetroUI.accent)
			b.add_theme_color_override("icon_normal_color", RetroUI.accent)


func _move_light(step: int) -> void:
	var t := _tiles()
	if t.is_empty():
		return
	var from := _lit
	if from < 0:
		from = -1 if step > 0 else 0
	_light(posmod(from + step, t.size()))


# ------------------------------------------------------------------ the job card

func show_job(job: Dictionary) -> void:
	_clear_jobs()
	_job_id = str(job.get("id", ""))
	_job_kind = "job"
	_job_title.text = str(job.get("title", "A job"))
	var pay := int(job.get("pays", 0))
	_job_text.text = str(job.get("text", "")) + ("\n\nPays %d credits." % pay if pay > 0 else "")   # 0: the text says the pay
	_job_text.visible = true
	_yes.text = "Take the job"
	_yes.visible = true
	_yes.disabled = false
	_job.visible = true
	_refit()


## Issue #951: "Work": the jobs this character has for you now, one button each
## (its title and pay). Picking one shows its card (show_job); Not now closes.
func show_jobs(jobs: Array) -> void:
	_clear_jobs()
	_job_id = ""
	_job_kind = "list"
	_job_title.text = TalkCardT.word("jobs_title")
	_job_text.text = TalkCardT.word("no_jobs") if jobs.is_empty() else ""
	_job_text.visible = jobs.is_empty()
	for j in jobs:
		var pay := int(j.get("pays", 0))
		var b := Button.new()
		b.name = str(j.get("id", ""))
		b.text = str(j.get("title", "A job")) + ("   %d cr" % pay if pay > 0 else "")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.icon = TalkCardT.icon("work", int(TalkCardT.num("chip_icon", 18)))
		b.set_meta("retro_icon_tint", true)
		b.clip_text = true
		b.add_theme_font_size_override("font_size", RetroUI.size("job_button", 14))
		b.pressed.connect(show_job.bind(j))
		_job_list.add_child(b)
	_yes.visible = false
	_job.visible = true
	_refit()


## The jobs "Work" listed (their ids), for tests.
func listed_jobs() -> Array:
	return _job_list.get_children().filter(func(b): return not b.is_queued_for_deletion()).map(func(b): return str(b.name))


## Tests and bots pick a listed job through here.
func pick_listed_job(id: String) -> bool:
	for b in _job_list.get_children():
		if str(b.name) == id and not b.is_queued_for_deletion():
			(b as Button).pressed.emit()
			return true
	return false


func _clear_jobs() -> void:
	for b in _job_list.get_children():
		_job_list.remove_child(b)
		b.queue_free()


## Issue #42: something for sale. `item`: { id, name, price, text }. The Buy
## button is off when the player cannot afford it; only a click buys. Issue #295:
## with "selling", the other way round: they pay the player, and Sell is the button.
func show_sale(item: Dictionary, credits: int) -> void:
	_clear_jobs()
	_job_id = str(item.get("id", ""))
	_job_kind = "sale"
	_job_text.visible = true
	_yes.visible = true
	var price := int(item.get("price", 0))
	if bool(item.get("selling", false)):
		_job_title.text = "%s  ·  +%d cr" % [str(item.get("name", "Your ship")), price]
		_job_text.text = "%s\n\nYou have %d credits." % [str(item.get("text", "")), credits]
		_yes.text = "Sell"
		_yes.disabled = false
		_job.visible = true
		_refit()
		return
	_job_title.text = "%s  ·  %d cr" % [str(item.get("name", "For sale")).capitalize(), price]
	var afford := credits >= price
	_job_text.text = "%s\n\nYou have %d credits.%s" % [str(item.get("text", "")), credits,
		"" if afford else "  Not enough."]
	_yes.text = "Buy" if afford else "Can't afford"
	_yes.disabled = not afford
	_job.visible = true
	_refit()


func job_open() -> bool:
	return _job.visible


func _answer(yes: bool) -> void:
	_job.visible = false
	if _job_kind == "list":
		return                               # Not now on the list: nothing taken
	if _job_kind == "sale":
		sale_answered.emit(_job_id, yes)
	else:
		job_answered.emit(_job_id, yes)
	focus()


## Tests and bots press the card's buttons through here.
func answer_card(yes: bool) -> void:
	if _job.visible and not (yes and (_yes.disabled or not _yes.visible)):
		_answer(yes)


func _on_submit(text: String) -> void:
	if text.strip_edges() == "":
		return
	_field.text = ""
	submitted.emit(text)


func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var k := (event as InputEventKey).keycode
	var typing := _field.visible and _field.has_focus()
	if k == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if _field.visible and _topics.visible:
			_close_say()                     # one step back: the tiles again
		else:
			leave_requested.emit()
	elif has_next() and k in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		get_viewport().set_input_as_handled()
		advance()
	elif typing:
		return                               # the field's keys
	elif k == KEY_H:
		get_viewport().set_input_as_handled()
		toggle_history()
	elif k in [KEY_W, KEY_UP, KEY_A, KEY_LEFT]:
		get_viewport().set_input_as_handled()
		_move_light(-_topics.columns if k in [KEY_W, KEY_UP] else -1)
	elif k in [KEY_S, KEY_DOWN, KEY_D, KEY_RIGHT]:
		get_viewport().set_input_as_handled()
		_move_light(_topics.columns if k in [KEY_S, KEY_DOWN] else 1)
	elif k in [KEY_ENTER, KEY_KP_ENTER] and _lit >= 0:
		var t := _tiles()
		if _lit < t.size() and not (t[_lit] as Button).disabled:
			get_viewport().set_input_as_handled()
			(t[_lit] as Button).pressed.emit()
