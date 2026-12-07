extends Node
## Issue #1105: the stolen speeder in a street event (StreetEvents' "stolen_speeder"
## kind). A local's speeder is taken from outside their door (their parked slot
## stands empty) and the thief drives it on the skyway: one of the traffic's cars
## (TrafficSim) wears its model and paint and cruises `pace` times quicker,
## passing the rest. It is an enemy speeder on the minimap and the objective
## pointer is on it. Hop onto it (Hijack: [E] alongside, from your own speeder
## too) and the thief is thrown on the deck; ride it back to the owner's door.
##
##   run      on the road. Shot to bits: wrecked (the owner gets nothing). After
##            `laps` of its route or got_away_s it leaves the skyway: gone.
##   taken    you are on it. Within door_m of the door: back (the reward, the
##            standing). Not back in keep_s, or wrecked now: kept (stolen, with a
##            witness: hot, CityHeat) or wrecked.

const Heat := preload("res://src/systems/world/city_heat.gd")

enum State { RUN, TAKEN, BACK, WRECKED, GONE, KEPT }

var events                      ## the StreetEvents
var life                        ## the owner's QuarterLife
var traffic                     ## Heights.traffic (SkywayTraffic)
var ev: Dictionary = {}
var state := State.RUN
var car_id := -1                ## the traffic car it is
var model := ""
var paint := ""
var slot: Dictionary = {}       ## the owner's parked slot (QuarterStreets.plan parked)
var door := Vector3.INF         ## where it is parked, in the world
var ridden: SpeederNode         ## the rideable one you took it back as
var thief: NpcBody              ## who was thrown off it
var _was: Dictionary = {}       ## the car's own model, paint, cruise, to give back
var _laps0 := 0
var _t := 0.0


func setup(street_events, quarter_life, event: Dictionary, owner_slot: Dictionary) -> bool:
	events = street_events
	life = quarter_life
	ev = event
	slot = owner_slot
	name = "StreetStolen"
	traffic = events.heights.traffic if events.heights != null else null
	if traffic == null or not is_instance_valid(traffic) or traffic.sim == null:
		return false
	model = str(slot.get("model", ev.get("model", "speeder")))
	paint = str(slot.get("paint", ev.get("paint", "steel")))
	door = life.world(slot.at, 0.0) if slot.has("at") else events._player().global_position
	# The car: one on the road not drawn now (so nothing changes before your eyes), nearest you.
	var you: Vector3 = events._player().global_position
	var best := INF
	for c in traffic.sim.cars:
		if c.out_s > 0.0 or traffic.nodes.has(c.id):
			continue
		var d := (c.pos as Vector3).distance_to(you)
		if d < best:
			best = d
			car_id = c.id
	if car_id < 0:
		return false
	var car = traffic.sim.cars[car_id]
	_was = { "model": car.model, "paint": car.paint, "cruise": car.cruise }
	car.model = model
	car.paint = paint
	car.cruise *= float(ev.get("pace", 1.3))
	_laps0 = car.laps
	# Gone from outside their door this visit.
	if slot.has("id"):
		var s = life.parked.get(slot.id)
		if s != null and is_instance_valid(s):
			s.queue_free()
		life.parked.erase(slot.id)
		life.gone[slot.id] = true
	return true


## The car's speeder while it is drawn (null far off).
func node() -> SpeederNode:
	var s = traffic.nodes.get(car_id) if traffic != null and is_instance_valid(traffic) else null
	return s if s != null and is_instance_valid(s) else null


## Where the pointer points: the car on the road, then the owner's door.
func mark_pos() -> Vector3:
	if state == State.RUN:
		var s := node()
		return s.global_position if s != null else (traffic.sim.cars[car_id].pos as Vector3)
	if state == State.TAKEN:
		return door
	return Vector3.INF


func _physics_process(dt: float) -> void:
	_t += dt
	match state:
		State.RUN:
			var s := node()
			if s != null and not s.has_meta("street_stolen"):
				s.set_meta("street_stolen", true)     # the hop takes it from a speeder too (Hijack.find)
			var car = traffic.sim.cars[car_id]
			if car.out_s > 0.0:
				_give_car_back()
				state = State.WRECKED
			elif car.laps - _laps0 >= int(ev.get("laps", 2)) or _t > float(ev.get("got_away_s", 240.0)):
				_give_car_back()
				traffic.take(car_id)          # off the skyway
				state = State.GONE
		State.TAKEN:
			if ridden == null or not is_instance_valid(ridden) or ridden.is_queued_for_deletion():
				state = State.WRECKED
			elif ridden.global_position.distance_to(door) <= float(ev.get("door_m", 10.0)):
				_park()
				state = State.BACK
			elif _t > float(ev.get("keep_s", 300.0)):
				_keep()
				state = State.KEPT


## Hijack took it back: `r` is under you, `g` the thief on the deck.
func on_retaken(r: SpeederNode, g: NpcBody) -> void:
	_give_car_back()
	ridden = r
	thief = g
	r.set_meta("street_stolen", true)
	r.destroyed.connect(_on_ridden_wrecked)
	state = State.TAKEN
	_t = 0.0


func _on_ridden_wrecked(_at: Vector3) -> void:
	if state == State.TAKEN:
		state = State.WRECKED


func _give_car_back() -> void:
	if car_id < 0 or _was.is_empty():
		return
	var car = traffic.sim.cars[car_id]
	car.model = _was.model
	car.paint = _was.paint
	car.cruise = _was.cruise
	_was = {}


## Back at the door: off it, and it stands in its slot again (as the street parks them).
func _park() -> void:
	var p = events._player()
	if ridden.riding:
		ridden.dismount()
	if p != null:
		p.global_position = ridden.global_position + ridden.global_basis.x * 1.6
	var at := door
	ridden.queue_free()
	if slot.has("id"):
		life.gone.erase(slot.id)
		var s = life._speeder(model, paint, at, life._dir(slot.dir), "Parked_" + str(slot.id))
		if s != null:
			s.set_meta("slot", slot)
			life.parked[slot.id] = s


## Not brought back: a stolen speeder (yours if there is room), and the owner saw
## you: hot.
func _keep() -> void:
	var hj = events.demo.get("hijack")
	if hj != null and hj.has_method("_mark_stolen"):
		hj._mark_stolen(ridden)
	Heat.set_hot(ridden, true)
