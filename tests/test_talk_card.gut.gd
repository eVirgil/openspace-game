extends GutTest
## Issue #951: every seller and NPC opens one small card (TalkCard), and the chat is a
## small card too (DialoguePanel). A few known choices are icon tiles (Chat, Buy,
## Sell, Work...); goods are type tabs and cards (a ship's class, an item's kind, a
## stall's sections); two to four plain lines are choices. Back is Esc, not a row.
## Chat is topics first; Work lists the board's jobs as cards.

const TownDemo := preload("res://scenes/town_demo.gd")
const CoreScript := preload("res://src/systems/dataload/core_content.gd")


func before_each() -> void:
	WorldState.reset()
	WorldState.set_flag("ships_unlocked")
	ShipSalesman.greeted = false


func after_each() -> void:
	WorldState.reset()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _card() -> TalkCard:
	var c := TalkCard.new()
	add_child_autofree(c)
	return c


func _ids(opts: Array) -> Array:
	return opts.map(func(o): return str(o.id))


# ---- the card on its own ---------------------------------------------------------

func test_known_choices_are_tiles_with_a_word_each() -> void:
	var c := _card()
	var got: Array = []
	c.open("T-89  -  you have 50 cr", [{ "id": "chat", "text": "Talk (ask which ship suits you)" },
		{ "id": "group:buy", "text": "Buy a ship" }, { "id": "tutorial", "text": "Run me through the basics again" }],
		func(id): got.append(id), "Hello, pilot.")
	assert_eq(c.mode, "tiles")
	assert_eq(c.title_label.text, "T-89", "the name on top")
	assert_eq(c._sub.text, "you have 50 cr", "and the credits beside it")
	assert_eq(c._cells.size(), 3)
	assert_eq((c._cells[1] as Button).text, "Buy", "one word under the icon")
	assert_not_null((c._cells[1] as Button).icon, "and an icon")
	c.move_button(1)
	assert_eq(c.selected, 1, "D: the next tile")
	assert_eq(c._caption.text, "Buy a ship", "the picked tile's full line under them")
	c.choose(c.picked_id())
	assert_eq(got, ["group:buy"])


func test_esc_walks_away_with_no_back_row() -> void:
	var c := _card()
	var got: Array = []
	c.open("Oda", [{ "id": "chat", "text": "Chat" }, { "id": "work", "text": "Work" }], func(id): got.append(id))
	c.back()
	assert_eq(got, [""])
	assert_false(c.is_open())


func test_plain_lines_are_choices() -> void:
	var c := _card()
	c.open("T-89", [{ "id": "a1", "text": "Down with the Tyrants!" }, { "id": "a2", "text": "The Remnant keep the peace" }],
		func(_id): pass, "What do you make of them?")
	assert_eq(c.mode, "choices")
	assert_eq(c._cells.size(), 2)


func test_goods_are_type_tabs_and_cards_and_back_is_esc() -> void:
	var c := _card()
	var got: Array = []
	var opts := [{ "id": "", "heading": true, "text": "Fighters" },
		{ "id": "buy:a", "text": "Buy an A  (100 cr)" }, { "id": "buy:b", "text": "Buy a B  (200 cr)" },
		{ "id": "", "heading": true, "text": "Freighters" }, { "id": "buy:c", "text": "Buy a C  (300 cr)" },
		{ "id": "back", "text": "Back" }]
	c.open("T-89", opts, func(id): got.append(id))
	assert_eq(c.mode, "cards")
	assert_eq(c.tabs, [0, 3], "a tab per heading")
	assert_eq(c.tab, 0, "the first open")
	assert_eq(c._cells.keys(), [1, 2], "only its cards show")
	assert_true(c.hidden(5), "Back is not a card")
	assert_eq(c.steps(), [1, 2])
	c.switch_tab(1)
	assert_eq(c.tab, 3, "Q/E: the next type")
	assert_eq(c.selected, 4, "its first card picked")
	assert_eq(c._cells.keys(), [4])
	c.choose(c.picked_id())
	assert_eq(got, ["buy:c"])
	c.open("T-89", opts, func(id): got.append(id))
	c.back()
	assert_eq(got[-1], "back", "Esc: one step back")


func test_a_cards_price_and_name_come_out_of_its_line() -> void:
	var p := TalkCard.price_of({ "text": "Buy a rifle  (400 cr, you have 50)" })
	assert_eq(p.name, "Buy a rifle")
	assert_eq(p.price, 400)
	p = TalkCard.price_of({ "text": "Sell back your Kaldor  (+1,200 cr)" })
	assert_eq(p.price, 1200)
	assert_true(p.gain)
	p = TalkCard.price_of({ "text": "Overcharged cells  (150 cr): hits harder" })
	assert_eq(p.name, "Overcharged cells")
	assert_eq(p.detail, "hits harder")
	assert_null(TalkCard.price_of({ "text": "Talk" }).price)


func test_a_flat_stall_gets_tabs_by_its_buttons() -> void:
	var flat := [{ "id": "talk", "text": "Talk" }, { "id": "sell:a", "text": "Sell an A  (10 cr)" },
		{ "id": "sell:b", "text": "Sell a B  (12 cr)" }, { "id": "buy:c", "text": "Buy a C  (20 cr)" }, { "id": "back", "text": "Back" }]
	var out := TalkCard.auto_tabs(flat)
	assert_eq(str(out[0].id), "talk", "Talk stays on top")
	var heads: Array = out.filter(func(o): return bool(o.get("heading", false))).map(func(o): return str(o.text))
	assert_eq(heads, ["Sell", "Buy"])
	assert_eq(str(out[-1].id), "back", "Back last")
	var only_buys := [{ "id": "talk", "text": "Talk" }, { "id": "buy:c", "text": "Buy a C  (20 cr)" }]
	assert_eq(TalkCard.auto_tabs(only_buys), only_buys, "one kind: no tabs")
	var c := _card()
	c.open("Fence", flat, func(_id): pass)
	assert_eq(c._chips.get_child_count(), 1, "Talk is a small button over the tabs")
	assert_eq(c.tabs.size(), 2)


# ---- T-89 ----------------------------------------------------------------------------

func _town() -> Node:
	var t = TownDemo.new()
	t.use_look = false
	t.npc_brains = false
	add_child_autofree(t)
	return t


func test_t89_tiles_then_ships_by_class() -> void:
	var t = _town()
	var s: ShipSalesman = t.salesman
	WorldState.credits = 20000
	WorldState.set_flag(s.met_flag())
	ShipSalesman.greeted = true
	s.talk()
	assert_true(s.menu is TalkCard)
	assert_eq(s.menu.mode, "tiles", "his first pick is tiles")
	s.menu.choose("group:buy")
	assert_eq(s.menu.mode, "cards")
	var want: Array = []
	for id in s.stock():
		var w := TalkCard.word("class_" + str(s.content.get_ship(id).get("class", "ship")))
		if not want.has(w):
			want.append(w)
	var heads: Array = s.menu.options.filter(func(o): return bool(o.get("heading", false)))
	assert_eq(heads.map(func(o): return str(o.text)), want, "a tab per ship class, in price order")
	assert_true(heads.all(func(o): return str(o.icon) != ""), "each with a silhouette")
	var row: Dictionary = s.menu.options.filter(func(o): return str(o.id) == "buy:interceptor")[0]
	assert_eq(int(row.price), s.price("interceptor"))
	assert_ne(str(row.detail), "", "his numbers for it on the picked card")
	s.menu.choose("buy:interceptor")
	assert_eq(WorldState.hangar, "interceptor", "Buy runs ShipSalesman.buy()")
	assert_true(s.menu.is_open(), "still in the shop")
	assert_eq(str(s.menu.options[s.menu.selected].id), "buy:interceptor", "on the same card")
	s.menu.back()
	assert_eq(_ids(s.menu.options), ["group:buy", "group:sell", "group:upgrades", "tutorial"],
		"Buy, Sell (a ship on the pad), Upgrade, Tutorial")
	assert_eq(s.menu.mode, "tiles")
	s.menu.choose("group:sell")
	assert_eq(s.menu.mode, "cards")
	var sale: Dictionary = s.menu.options.filter(func(o): return str(o.id) == "sell")[0]
	assert_true(bool(sale.gain), "the price is what you get")
	s.menu.back()
	assert_true(s.menu.is_open(), "Esc once: his tiles")
	s.menu.back()
	assert_false(s.menu.is_open(), "Esc again: walk away")


func test_t89_chat_is_a_tile_with_his_brain() -> void:
	var t = _town()
	t._build_bar([ScriptedProvider.new("scripted_test")], "")
	var s: ShipSalesman = t.salesman
	s.attach_host(t.bar)
	WorldState.set_flag(s.met_flag())
	ShipSalesman.greeted = true
	s._on_shortcut("go_menu")
	assert_eq(str(s.menu.options[0].id), "chat")
	assert_eq(s.menu.mode, "tiles")


# ---- the chat card ---------------------------------------------------------------------

func test_oda_work_lists_her_jobs_as_cards() -> void:
	WorldState.new_game(WorldState.FREEPLAY)
	var t = _town()
	t._build_bar([], "")
	var bar: ConversationHost = t.bar
	bar.start_talk()
	assert_true(bar.panel.topic_ids().has("job"), "Work is a tile")
	assert_false(bar.panel.say_open(), "typing waits for Say...")
	var jobs: Array = bar.brain.my_jobs(bar.brain.rel.tier())
	assert_false(jobs.is_empty(), "the board has work for a stranger")
	assert_true(bar.player_picks("job"))
	assert_true(bar.panel.job_open(), "the jobs, beside the chat card")
	assert_eq(bar.panel.listed_jobs(), jobs.map(func(j): return str(j.id)))
	var taken: Array = []
	bar.panel.job_answered.connect(func(id, yes): taken.append([id, yes]))
	var first := str(jobs[0].id)
	assert_true(bar.panel.pick_listed_job(first))
	assert_true(bar.panel.job_open(), "its card")
	bar.panel.answer_card(true)
	assert_eq(taken, [[first, true]], "Take the job sends job_answered")
	assert_true(WorldState.jobs_taken.has(first), "and she gives it")
	bar.end_talk()


func test_say_opens_the_field_and_esc_closes_it() -> void:
	var p := DialoguePanel.new()
	add_child_autofree(p)
	await wait_frames(1)
	p.open("Oda Vell", "Hm?")
	p.set_topics([{ "id": "rumor", "label": "Rumours" }])
	assert_false(p.say_open())
	p.open_say()
	assert_true(p.say_open())
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	var left: Array = []
	p.leave_requested.connect(func(): left.append(true))
	p._input(esc)
	assert_false(p.say_open(), "Esc: the tiles again")
	assert_eq(left, [], "not gone yet")
	p._input(esc)
	assert_eq(left, [true], "Esc again: leave")
	p.set_topics([])
	assert_true(p.say_open(), "nothing to pick: the field opens by itself")
	p.toggle_history()
	assert_true(p.history_shown(), "[H]: the history")


# ---- a stall ---------------------------------------------------------------------------

func test_gear_trader_buy_has_tabs_by_section_and_the_fence_hides_an_empty_sell() -> void:
	WorldState.new_game(WorldState.STORY)
	var content = CoreScript.new()
	content.load_from()
	var gear := GearController.new()
	gear.content = content
	gear.labels = CoreScript.read_json(GearController.LABELS_PATH).get("labels", {})
	gear.menu = TalkCard.new()
	add_child_autofree(gear.menu)
	autofree(gear)
	var v: Dictionary = content.get_vendor("gear_trader")
	gear.open_trade(v)
	assert_eq(gear.menu.mode, "tiles", "Buy or Sell first")
	gear._on_trade("page:buy", v)
	assert_eq(gear.menu.mode, "cards")
	var want: Array = v.sections.map(func(s): return str(s.heading))
	var heads: Array = gear.menu.options.filter(func(o): return bool(o.get("heading", false))).map(func(o): return str(o.text))
	for h in heads:
		assert_true(want.has(h) or h == gear._l("second_hand"), "a tab per section: " + h)
	var fence: Dictionary = content.get_vendor("fence")
	var tabs_of := func() -> Array:
		return TalkCard.auto_tabs(gear.trade_options(fence)).filter(func(o): return bool(o.get("heading", false))).map(func(o): return str(o.text))
	assert_false((tabs_of.call() as Array).has("Sell"), "nothing he buys on you: no Sell tab")
	WorldState.inventory.add("holocrystals", 1)
	assert_true((tabs_of.call() as Array).has("Sell"), "something he buys: Sell")
