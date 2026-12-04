extends SceneTree
## Writes docs/planets/red_heights/variants.json: every mountain of the heights
## set as the layout tool needs it (its foot, height, and how far its flat top
## reaches from the middle at the least), from the real plans.
##   godot --headless --path . -s res://tools/planets/heights_variants.gd

const Landforms := preload("res://src/systems/look/desert_landforms.gd")
const OUT := "res://docs/planets/red_heights/variants.json"


func _init() -> void:
	var data := Landforms.load_data()
	var out := {}
	for v in data.mountain_sets.heights.variants:
		out[str(v.id)] = stats(v, data.mountain)
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	var lines: Array = []
	for id in out:
		lines.append("  %s: %s" % [JSON.stringify(id), JSON.stringify(out[id])])
	f.store_string("{\n" + ",\n".join(lines) + "\n}\n")
	f.close()
	print("wrote %d variants" % out.size())
	quit()


static func stats(v: Dictionary, cfg: Dictionary) -> Dictionary:
	var p := RockMountain.plan(v, cfg)
	var top: Dictionary = p.tiers[-1]
	var least := INF
	for i in 72:
		var a := TAU * float(i) / 72.0
		var q: Vector2 = top.centre + Vector2.from_angle(a) * RockMountain.wall(top, a, float(top.top))
		least = minf(least, q.length())
	return { "size": str(v.size), "foot": snappedf(float(p.radius), 0.1), "height": snappedf(float(p.height), 0.1),
		"top": snappedf(least, 0.1) }
