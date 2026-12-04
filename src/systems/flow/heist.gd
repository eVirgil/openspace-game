class_name Heist
extends RefCounted
## Heists (issue #306): rob an outpost's control room. Pure and static, like
## Territory; its state lives in WorldState.heist (saved with the world):
##   { run, state: "out" | "", job, side, outpost, hacked, crew, crew_down, droid_down, by, waved, handover }
##   ({} or state "" = no heist on; run counts every heist taken; once over it
##   keeps `ended` (why) and `outpost` (where it was: story_retry))
##
## Issue #550: the book carries all of a run, so every scene and every LAN game
## reads the same truth: `by` is the player who took it (their peer id in a LAN
## session, 0 alone) and only they end it by being downed or calling it off;
## `waved` is the run that had its outpost's wave (one wave a heist, however many
## times the town is built again).
##
## Issue #309: the console in each outpost's control room (OutpostRoom). Held
## for hack_seconds() while the heist on names that outpost (armed), the hack
## starts; it runs for run_seconds() while you stay within stay_m() of the console
## (the outpost sends a wave at you: wave_cfg()), then releases the stash: stash_entry() is then a pickup lying at the console (RemnantOutposts
## puts it there, and back after a load) until you take it.
##
## Issue #310: heists are board jobs (kind "heist"). The locals' (j_heist: Oda,
## the fence, Skrugs, T-89) hits an outpost the Remnant hold and the fence pays;
## the Remnant's (j_general_heist, free roam only: the general) hits one the
## locals hold and the general pays, pay_mult times the fence's price. One heist
## at a time, either side's, a new one once the last is over, for ever. Each
## offer names its outpost (rolled when first shown, kept until taken or no
## longer the other side's). The crew's cut comes off the top. A heist ends when
## it is paid, when you are downed, when you call it off, or when the flasks are
## gone (sold elsewhere, or taken at the gate).
##
## While a heist is on, its outpost does not change hands (Territory.frozen): the
## wave is the side that held it when you came, whoever you kill there. Clear it
## during the heist and the book keeps it in `handover`, kept past the heist's
## end: once the heist is over and you are well away and cannot see it,
## RemnantOutposts hands it over (hand_over) by Territory's usual rules.
##
## The crew (a crew member and a borrowed assassin droid) are HeistCrew's.
## Numbers and lines: content/core/story/heist.json.

const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const PATH := "res://content/core/story/heist.json"
const LOCALS_JOB := "j_heist"
const REMNANT_JOB := "j_general_heist"
const STORY_FIRST := "remnant_outpost_mid"   ## issue #413: the story's first heist (the first bounty is the nearest)

static var _cfg: Dictionary = {}
static var _offers: Dictionary = {}      ## job id -> the outpost its offer names (not saved: rolled again after a load)


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		var f := FileAccess.open(PATH, FileAccess.READ)
		var d = JSON.parse_string(f.get_as_text()) if f != null else null
		_cfg = d if d is Dictionary else {}
	return _cfg


static func line(key: String) -> String:
	return str(cfg().get("lines", {}).get(key, ""))


static func crew_cfg() -> Dictionary:
	return cfg().get("crew", {})


static func hack_cfg() -> Dictionary:
	return cfg().get("hack", {})


static func hack_seconds() -> float:
	return float(hack_cfg().get("seconds", 5.0))


static func reach() -> float:
	return float(hack_cfg().get("reach", 1.4))


## Once started, how long the hack runs (seconds) while you stay within stay_m()
## metres of the console. 0 = the stash drops the moment it starts.
static func run_seconds() -> float:
	return float(hack_cfg().get("run_s", 60.0))


static func stay_m() -> float:
	return float(hack_cfg().get("stay_m", 25.0))


## The wave the outpost sends when the hack starts: { count, dist, arc_deg, soldier }.
static func wave_cfg() -> Dictionary:
	return hack_cfg().get("wave", {})


## Issue #883: wave 3, the speeder: { at_left_s, dist, count, park_m, skill, paint }.
static func speeder_wave_cfg() -> Dictionary:
	return hack_cfg().get("speeder_wave", {})


## Issue #883: the crew partner's grenade at a speeder wave.
static func grenade_cfg() -> Dictionary:
	return cfg().get("grenade", {})


## Issue #883: the getaway chase.
static func getaway_cfg() -> Dictionary:
	return cfg().get("getaway", {})


## Issue #883: wave 3 was sent on this run. True the first time (send it), false
## after, across reloads (the heist record's "speeder_waved", like "waved").
static func take_speeder_wave() -> bool:
	return _take_once("speeder_waved")


## Issue #883: the getaway chase ran on this run ("chased"), once a heist.
static func take_chase() -> bool:
	return _take_once("chased")


static func chased() -> bool:
	return on() and int(WorldState.heist.get("chased", -1)) == int(WorldState.heist.get("run", 0))


static func _take_once(key: String) -> bool:
	var run := int(WorldState.heist.get("run", 0))
	if not on() or int(WorldState.heist.get(key, -1)) == run:
		return false
	WorldState.heist[key] = run
	return true


## Who sends the wave: the side being robbed (the Remnant on the locals' heist,
## the locals on the general's), whoever holds the outpost by then. The outpost
## keeps its holder while a heist is on (Territory.frozen), but the story's retry
## (story_retry) can go back to one that changed hands after: its vault is still
## the robbed side's, so their people come for it, not your own side's.
static func wave_side() -> String:
	return Territory.LOCALS if side() == "remnant" else Territory.REMNANT


## The soldier profile the wave is made of, for the side sending it
## (Territory.REMNANT or Territory.LOCALS).
static func wave_soldier(holder: String) -> String:
	var by: Dictionary = wave_cfg().get("soldier", {})
	return str(by.get(holder, "yard_trooper" if holder == Territory.REMNANT else "local_guard"))


static func stash_item() -> String:
	return str(hack_cfg().get("stash", {}).get("item", "refined_quantonium"))


static func stash_count() -> int:
	return int(hack_cfg().get("stash", {}).get("count", 15))


static func cut() -> float:
	return float(cfg().get("cut", 0.2))


# ------------------------------------------------------------------ the heist on

static func on() -> bool:
	return str(WorldState.heist.get("state", "")) == "out"


## The outpost the heist on is after ("" = none).
static func target() -> String:
	return str(WorldState.heist.get("outpost", "")) if on() else ""


## "locals" or "remnant": whose heist is on ("" = none).
static func side() -> String:
	return str(WorldState.heist.get("side", "")) if on() else ""


## Who takes the flasks: "fence" (the locals' heist) or "general".
static func pays_to() -> String:
	return "general" if side() == "remnant" else "fence"


static func hacked() -> bool:
	return on() and bool(WorldState.heist.get("hacked", false))


## Does outpost `id`'s console have something to release right now?
static func armed(id: String) -> bool:
	return id != "" and target() == id and not hacked()


static func stash_id() -> String:
	return "heist_%d" % int(WorldState.heist.get("run", 0))


static func stash_taken() -> bool:
	return hacked() and WorldState.inventory.is_taken(stash_id())


## The stash lying at the hacked console, as a pickup entry, or {} (no heist,
## not hacked yet, or already picked up).
static func stash_entry() -> Dictionary:
	if not hacked() or WorldState.inventory.is_taken(stash_id()) or bool(WorldState.heist.get("taken", false)):
		return {}                # "taken": in a LAN game, another player picked it up (NetJobs)
	return { "id": stash_id(), "item": stash_item(), "count": stash_count(), "reach": 1.8, "job": true }


## Flasks of the stash you carry now (at most the stash's count), once taken.
static func carrying() -> int:
	return mini(stash_count(), WorldState.inventory.count(stash_item())) if stash_taken() else 0


## You have the flasks and the heist waits on its pay.
static func holding() -> bool:
	return carrying() > 0


## `to` ("fence" or "general") can pay for the flasks now.
static func collectable(to: String) -> bool:
	return holding() and pays_to() == to and (to != "fence" or WorldState.current_town_id() == fence_town())


## The town whose fence pays for the heist on (issue #901: a career's own town;
## the port's otherwise).
static func fence_town() -> String:
	return str(WorldState.heist.get("fence", "port_town"))


## The console at outpost `id` was held long enough: the stash is out. False
## (and nothing changes) when it was not armed. The side robbed thinks a little
## less of you (hack_standing).
static func on_hacked(id: String, label: String = "") -> bool:
	if not armed(id):
		return false
	WorldState.heist["hacked"] = true
	WorldState.bump("consoles_hacked")
	var robbed := "imperial_remnant" if side() == "locals" else "locals"
	if side() != "":
		WorldState.change_standing(robbed, int(cfg().get("hack_standing", -3)))
	WorldState.log_event(line("log_hacked") % (label if label != "" else Story.outpost_label(id)))
	return true


# ------------------------------------------------------------------ the jobs (issue #310)

static func is_job(j: Dictionary) -> bool:
	return str(j.get("kind", "")) == "heist"


static func job_side(j: Dictionary) -> String:
	return str(j.get("side", "locals"))


## The outposts job `j` could hit now: the other side's. The locals' heist
## leaves out the outpost a bounty is out on while it has another to pick.
static func targets(j: Dictionary) -> Array:
	var want := Territory.REMNANT if job_side(j) == "locals" else Territory.LOCALS
	# Issue #901: a career's heist names its own places ("targets": outposts on any
	# front, or a station's Remnant deck, "station_<id>"); the port's, its desert's.
	var pool: Array = j.get("targets", Story.OUTPOSTS)
	var out: Array = pool.filter(func(o): return Territory.owner(str(o)) == want)
	if want == Territory.REMNANT:
		# Issue #941: the locals' crew is not sent at a place the Remnant's barracks
		# still hold (clearing it would hand nothing over), while there is another.
		var open := out.filter(func(o): return not Territory.locked(str(o)))
		if not open.is_empty():
			out = open
	var hunted := str(WorldState.bounty_target().get("outpost", ""))
	if out.size() > 1 and out.has(hunted):
		out.erase(hunted)
	if story_retry(j) and not out.has(STORY_FIRST):
		out.append(STORY_FIRST)
	if story_first(j) and not out.has(STORY_FIRST):
		# Issue #883: the broken ridge is no longer theirs: the nearest outpost they
		# do hold, never the dry wash (the first bounty and the general's end).
		out.erase(Story.OUTPOSTS[0])
		var near := nearest(out)
		out = [near] if near != "" else []
	return out


## Issue #883: of outposts `ids`, the one nearest the port ("" for none), by the
## home world's landmarks.
static func nearest(ids: Array) -> String:
	var best := ""
	var best_d := INF
	for lm in CoreContent.shared().world_for_town("port_town").get("landmarks", []):
		var id := str(lm.get("location", ""))
		var at: Array = lm.get("at", [])
		if not ids.has(id) or at.size() < 3:
			continue
		var d := Vector2(float(at[0]), float(at[2])).length()
		if d < best_d:
			best_d = d
			best = id
	return best


## The story's first heist was taken at STORY_FIRST and ended unpaid (downed,
## called off, flasks lost): taken again, it goes back there, even if clearing
## its troopers handed the outpost to the locals. Its vault is still sealed.
static func story_retry(j: Dictionary) -> bool:
	return story_first(j) and not on() and str(WorldState.heist.get("outpost", "")) == STORY_FIRST


## Can job `j` be on the board now (its "requires" aside, WorldState checks
## those): no heist on, the home planet, somewhere to hit and, for the general's,
## a free roam save with the general alive.
static func can_offer(j: Dictionary) -> bool:
	if on():
		return false
	if j.has("offer_at"):
		if str(j.offer_at) != WorldState.current_town_id():
			return false                   # issue #901: a career's heist, in its giver's town only
	elif GameFlow.current_planet_id() != PlanetGen.home_id():
		return false
	if job_side(j) == "remnant" and (WorldState.story_mode() or WorldState.has_flag("general_dead")):
		return false
	return not targets(j).is_empty()


## The outpost job `j`'s offer names: the heist's own once it is on, else the
## one rolled for it (kept while it is still the other side's).
static func offer_outpost(j: Dictionary) -> String:
	var id := str(j.get("id", ""))
	if on() and str(WorldState.heist.get("job", "")) == id:
		return target()
	var t := targets(j)
	if t.is_empty():
		return ""
	if story_first(j) and t.has(STORY_FIRST):
		return STORY_FIRST
	if not t.has(str(_offers.get(id, ""))):
		_offers[id] = str(t[randi() % t.size()]) if t.size() > 1 else str(t[0])
	return str(_offers[id])


## Issue #413: job `j` is the story's first heist (the heist chapter, none paid yet).
static func story_first(j: Dictionary) -> bool:
	return job_side(j) == "locals" and WorldState.story_mode() and Story.chapter() == "heist" \
		and WorldState.count("heists_paid") == 0


## What the stash pays `to` ("fence" or "general"), before and after the crew's
## cut: { gross, cut, net } for `n` flasks (the whole stash by default).
static func pay(to: String, n: int = -1, town: String = "") -> Dictionary:
	if n < 0:
		n = stash_count()
	if town == "":
		town = fence_town()
	var each := maxi(0, Inventory.sell_price(WorldState._item(stash_item()), WorldState._fence(town)))
	var mult := 1.0
	if to == "general":
		for b in WorldState.board():
			if str(b.get("id", "")) == REMNANT_JOB:
				mult = float(b.get("pay_mult", 1.5))
	var gross := roundi(mult * n * each)
	var share := roundi(gross * cut())
	return { "gross": gross, "cut": share, "net": gross - share }


## Job `j` as its giver shows it: its text with the outpost, the crew and the pay.
static func job_view(j: Dictionary) -> Dictionary:
	var out := j.duplicate()
	var where := offer_outpost(j)
	var to := "general" if job_side(j) == "remnant" else "fence"
	var net := int(pay(to, -1, WorldState.sold_at(j) if j.has("sell_at") else "port_town").net) + int(j.get("bonus", 0))
	var crew := str(WorldState.heist.get("crew", "")) if on() and str(WorldState.heist.get("job", "")) == str(j.get("id", "")) else ""
	out["text"] = str(j.get("text", "%s %s %d")) % [Story.outpost_label(where) if where != "" else "an outpost",
		crew if crew != "" else ("one of ours" if job_side(j) == "remnant" else "one of my people"), net]
	out["pays"] = net
	out["target"] = "outpost:" + where if where != "" else ""
	return out


## Take job `j`: the heist is on. The crew meet you (HeistCrew).
static func start(j: Dictionary) -> bool:
	if j.is_empty() or not is_job(j) or not can_offer(j):
		return false
	var where := offer_outpost(j)
	if where == "":
		return false
	var was := handovers()
	WorldState.heist = {
		"run": int(WorldState.heist.get("run", 0)) + 1, "state": "out", "job": str(j.get("id", "")),
		"side": job_side(j), "outpost": where, "hacked": false, "crew": "", "crew_down": false, "droid_down": false,
		"by": _me(),
	}
	if j.has("sell_at"):
		WorldState.heist["fence"] = WorldState.sold_at(j)    # issue #901: whose fence pays (a career's town)
	if not was.is_empty():
		WorldState.heist["handover"] = was      # the last heist's cleared outposts still wait to change hands
	_offers.erase(str(j.get("id", "")))
	WorldState.bump("heists_taken")
	WorldState.log_event(line("log_taken") % Story.outpost_label(where))
	Story.event("heist_taken")
	return true


## `to` takes the flasks you carry (at most the stash): it pays what pay() says
## for them, less the crew's cut, and the heist is over. Returns
## { net, cut, gross } (net 0 when there was nothing to pay for).
static func collect(to: String) -> Dictionary:
	if not collectable(to):
		return { "net": 0, "cut": 0, "gross": 0 }
	var n := carrying()
	for i in n:
		WorldState.inventory.remove(stash_item())
	var p := pay(to, n)
	var job_id := str(WorldState.heist.get("job", ""))
	var bonus := int(WorldState.job(job_id).get("bonus", 0)) if WorldState.heist.has("fence") else 0
	p["net"] = int(p.net) + bonus          # issue #901: a career's heist may pay a purse on top
	WorldState.credits += int(p.net)
	var friend := "imperial_remnant" if to == "general" else "locals"
	# A job with its own standing (a career's heist: bar_board.json, through
	# job_standing below) moves it that way only, not paid_standing on top.
	if (WorldState.job(job_id).get("standing", {}) as Dictionary).is_empty():
		WorldState.change_standing(friend, int(cfg().get("paid_standing", 3)))
	WorldState.bump("heists_paid")
	WorldState.job_standing(job_id)        # issue #901: its career's rung and its flag (the boarding codes)
	WorldState.log_event(line("log_paid") % [Story.outpost_label(target()), int(p.net)])
	QuestNews.push("job_done", str(WorldState.job(str(WorldState.heist.get("job", ""))).get("title", "Heist")))
	end("paid")
	Story.event("heist_paid")
	return p


## The heist is over (`why`: "paid", "downed", "given_up", "lost"). The crew
## walk off (HeistCrew sees it); the next one can be offered.
static func end(why: String) -> void:
	if not on():
		return
	var run := int(WorldState.heist.get("run", 0))
	var was := handovers()
	var where := str(WorldState.heist.get("outpost", ""))
	WorldState.heist = { "run": run, "state": "", "ended": why, "outpost": where }   # where it was: story_retry
	if not was.is_empty():
		WorldState.heist["handover"] = was      # cleared during it: changes hands once you are well away
	_offers.clear()


# ------------------------------------------------------------------ who holds it

## The outposts cleared during a heist that have yet to change hands.
static func handovers() -> Array:
	var h = WorldState.heist.get("handover", [])
	return (h as Array).duplicate() if h is Array else []


## Outpost `id` keeps its holder for now: it is the heist's, or it was cleared
## during one and waits to change hands.
static func holds(id: String) -> bool:
	return id != "" and (target() == id or handovers().has(id))


## Every defender at the heist's outpost `id` is dead: it changes hands after the
## heist (hand_over), not now. False when `id` is not the heist's.
static func note_cleared(id: String) -> bool:
	if id == "" or target() != id:
		return false
	var h := handovers()
	if not h.has(id):
		h.append(id)
	WorldState.heist["handover"] = h
	return true


## Outpost `id` was cleared during a heist that is now over: it can change hands
## (RemnantOutposts waits until you are well away and cannot see it).
static func handover_due(id: String) -> bool:
	return id != "" and target() != id and handovers().has(id)


## Hand cleared outpost `id` over by Territory's rules: the Remnant's goes to the
## locals (take), the locals' back to the Remnant (guards_lost). False when it
## was not due.
static func hand_over(id: String) -> bool:
	if not handover_due(id):
		return false
	var h := handovers()
	h.erase(id)
	if h.is_empty():
		WorldState.heist.erase("handover")
	else:
		WorldState.heist["handover"] = h
	if Territory.owner(id) == Territory.REMNANT:
		Territory.take(id)
	else:
		Territory.guards_lost(id)
	return true


## Issue #550: this game's player in a LAN session (their peer id), 0 alone.
static func _me() -> int:
	if not NetSession.active():
		return 0
	var l = NetSession.link
	return int(l.my_id())


## Issue #550: is the heist on this player's to end? Theirs, or one taken alone
## (by 0), or any once the session is over (you play it on alone).
static func mine() -> bool:
	var by := int(WorldState.heist.get("by", 0))
	return by == 0 or not NetSession.active() or by == _me()


## The heist was waved at: run `run` has had its outpost's wave. True the first
## time (send it), false after (issue #550: once a heist, across reloads).
static func take_wave() -> bool:
	var run := int(WorldState.heist.get("run", 0))
	if not on() or int(WorldState.heist.get("waved", -1)) == run:
		return false
	WorldState.heist["waved"] = run
	return true


## You were downed: the heist is off (issue #550: when it is yours; another
## player's heist goes on without you).
static func on_downed() -> bool:
	if not on() or not mine():
		return false
	end("downed")
	return true


## Call it off (the giver's menu): only the player who took it.
static func give_up() -> bool:
	if not on() or not mine():
		return false
	end("given_up")
	return true


## The flasks are gone (sold elsewhere, taken at the gate): the heist is off. True
## when that ended it just now.
static func check_lost() -> bool:
	if stash_taken() and carrying() == 0:
		end("lost")
		return true
	return false


## The heist's entry in the job log, or {}.
static func log_entry() -> Dictionary:
	if not on():
		return {}
	var where := Story.outpost_label(target())
	var to := "the general" if pays_to() == "general" else "the fence"
	var text := line("log_carry") % to if holding() else \
		line("log_rob") % [where, crew_name(), int(pay(pays_to()).net)]
	return { "title": line("log_title"), "text": text, "key": "heist" }


## The pointer's { text, target } while a heist is on, or {}.
static func objective() -> Dictionary:
	if not on():
		return {}
	if WorldState.heist.has("fence"):
		return _career_objective()
	if GameFlow.current_planet_id() != PlanetGen.home_id():
		return {}
	var where := Story.outpost_label(target())
	if holding():
		if pays_to() == "general" and GeneralPost.station() != "":
			return { "text": line("objective_general"), "target": "npc:general" }
		var fence := Objective.fence_marker(true)
		return { "text": line("objective_fence"), "target": "marker:" + fence if fence != "" else "" }
	if hacked():
		return { "text": line("objective_take") % where, "target": "outpost:" + target() }
	return { "text": line("objective_rob") % where, "target": "outpost:" + target() }


## Issue #901: the pointer on a career's heist, anywhere in its system: the fence
## in its town, the place you rob when it is on this planet's ground (a station
## deck gets no arrow: its control room is aboard), else where to fly.
static func _career_objective() -> Dictionary:
	var where := Story.outpost_label(target())
	if holding():
		if WorldState.current_town_id() == fence_town():
			var fence := Objective.fence_marker(true)
			return { "text": line("objective_fence"), "target": "marker:" + fence if fence != "" else "" }
		return { "text": line("objective_fence_fly") % WorldState.town_label(fence_town()), "target": "" }
	var key := "objective_take" if hacked() else "objective_rob"
	var on_ground := not Territory.is_station(target()) \
		and str(Territory.front(Territory.front_of(target())).get("planet", "")) == GameFlow.current_planet_id()
	return { "text": line(key) % where, "target": "outpost:" + target() if on_ground else "" }


static func crew_name() -> String:
	var n := str(WorldState.heist.get("crew", ""))
	return n if n != "" else "your crew"
