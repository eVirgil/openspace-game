extends GutTest
## The player and the guards wear kit pieces: one model with several pieces of every
## part on one skeleton (assets/characters/kit/parts.glb, tools/look/fit_parts.gd,
## dress). Each part shows one chosen piece (CharacterKit._wear_outfit, "pieces").

const PARTS := ["head", "torso", "legs"]
const CoreContent := preload("res://src/systems/dataload/core_content.gd")

var kit: CharacterKit


func before_each() -> void:
	kit = CharacterKit.new(LookMaterials.new())


func _meshes(c: Node3D) -> Array:
	var skin: SkinnedBody = c.get_meta("skin")
	var names := []
	for mi in skin.model.find_children("*", "MeshInstance3D", true, false):
		names.append(String(mi.name))
	names.sort()
	return names


func test_player_and_guards_wear_their_own_pieces() -> void:
	for pair in [["player_smuggler", "player"], ["remnant_trooper", "guard"], ["remnant_commander", "guard"]]:
		var c := kit.build(pair[0])
		assert_true(c.has_meta("skin"), pair[0] + " has a kit model")
		if c.has_meta("skin"):
			assert_eq(_meshes(c), [pair[1] + "_head", pair[1] + "_legs", pair[1] + "_torso"], pair[0] + " keeps only its pieces")
		c.free()


func test_pieces_mix_across_outfits() -> void:
	var c := kit.build("player_smuggler", "", { "head": "guard", "torso": "player", "legs": "guard" })
	assert_eq(c.get_meta("outfit"), { "head": "guard", "torso": "player", "legs": "guard" })
	assert_eq(_meshes(c), ["guard_head", "guard_legs", "player_torso"])
	var skin: SkinnedBody = c.get_meta("skin")
	for mi: MeshInstance3D in skin.model.find_children("*", "MeshInstance3D", true, false):
		assert_eq(mi.get_node(mi.skeleton), skin.skeleton, String(mi.name) + " shares the one skeleton")
	c.free()


func test_every_listed_piece_exists() -> void:
	for arch in ["player_smuggler", "remnant_trooper", "remnant_commander"]:
		var model: Dictionary = kit.palettes[arch].model
		assert_true(ResourceLoader.exists(str(model.scene)), "kit model for " + arch)
		for part in PARTS:
			for choice in model.parts[part]:
				var pc := str(choice).split(":", true, 1)
				if pc.size() == 2:
					assert_true(ResourceLoader.exists(str(model.colors) % (pc[0] + "_" + pc[1])), "texture for " + str(choice))


## Issue #907: the VIP room dancers each wear their own whole body under one of
## the three crest heads (any head goes on any body). Nothing else is worn.
func test_rave_dancers_wear_their_bodies() -> void:
	var cc = CoreContent.new()
	cc.load_from()
	var heads := {}
	for pair in [["rave_dancer_leather", "rave_leather"], ["rave_dancer_whites", "rave_whites"], ["rave_dancer_harness", "rave_harness"]]:
		var s: Dictionary = cc.get_soldier(pair[0])
		assert_eq(str(s.get("archetype", "")), "rave_dancer", pair[0] + " is a Rave Dancer")
		for i in 4:
			var c := kit.build("rave_dancer", "", s.get("outfit", {}))
			assert_true(c.has_meta("skin"), pair[0] + " has a kit model")
			if not c.has_meta("skin"):
				c.free()
				continue
			var m := _meshes(c)
			assert_eq(m.size(), 2, "%s wears a head and a body only: %s" % [pair[0], m])
			assert_has(m, pair[1] + "_body", pair[0] + " wears her own body")
			var head: String = m[0] if m[0].ends_with("_head") else m[1]
			assert_has(["rave_fin_head", "rave_frond_head", "rave_horn_head"], head, pair[0] + " wears a crest")
			heads[head] = true
			c.free()
	assert_eq(heads.size(), 3, "all three heads turn up across the three bodies")


## The dancers' bodies are reshaped onto the kit skeleton (fit_parts.gd, retarget),
## so they bend where the skeleton bends them. Before, their own shorter arms put
## the elbow's fold 4 cm from the skeleton's elbow, and a hand that hung where the
## base body's thigh is was cut with the legs and stayed at the hip when the arm
## went up (a string of skin from hip to hand).
func test_rave_bodies_bend_at_the_skeletons_joints() -> void:
	var scene := (load("res://assets/characters/kit/parts.glb") as PackedScene).instantiate()
	var skel: Skeleton3D = scene.find_children("*", "Skeleton3D", true, false)[0]
	for body in ["rave_leather_body", "rave_whites_body", "rave_harness_body"]:
		var mi := scene.find_child(body, true, false) as MeshInstance3D
		assert_not_null(mi, body + " is in the kit")
		if mi == null:
			continue
		var arr := mi.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / v.size()
		var names := []
		for i in mi.skin.get_bind_count():
			var b := mi.skin.get_bind_bone(i)
			names.append(String(mi.skin.get_bind_name(i)) if b < 0 else skel.get_bone_name(b))
		for side in ["Left", "Right"]:
			var elbow := Vector3.ZERO      # the middle of the ring where upper arm hands over to forearm
			var en := 0.0
			var strays := 0                # points that are both a hand's and a leg's
			var far := 0                   # hand-weighted points far from the hand
			var wrist := skel.get_bone_global_rest(skel.find_bone(side + "Hand")).origin
			for i in v.size():
				var up := 0.0
				var fore := 0.0
				var hand := 0.0
				var leg := 0.0
				for k in per:
					var w := weights[i * per + k]
					if w <= 0.0:
						continue
					var nm: String = names[bones[i * per + k]]
					if nm == side + "Arm":
						up += w
					elif nm == side + "ForeArm":
						fore += w
					elif nm.begins_with(side + "Hand"):
						hand += w
					elif nm.contains("UpLeg") or nm.contains("Leg") or nm == "Hips":
						leg += w
				var q := minf(up, fore) - 0.3
				if q > 0.0:
					elbow += v[i] * q
					en += q
				if hand > 0.2 and leg > 0.2:
					strays += 1
				if hand > 0.5 and v[i].distance_to(wrist) > 0.3:
					far += 1
			assert_gt(en, 0.0, "%s has a %s elbow" % [body, side])
			if en > 0.0:
				var at := skel.get_bone_global_rest(skel.find_bone(side + "ForeArm")).origin
				assert_lt((elbow / en).distance_to(at), 0.05, "%s: its %s elbow folds at the skeleton's elbow" % [body, side])
			assert_eq(strays, 0, "%s: no point is shared between the %s hand and a leg" % [body, side])
			assert_eq(far, 0, "%s: nothing far from the %s hand follows it" % [body, side])
	scene.free()
