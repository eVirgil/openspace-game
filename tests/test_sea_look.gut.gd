extends GutTest
## Issue #937: the water planet looks like sea at every distance. Seen from far off
## (the cheap ball), within real_ball_within (its real ball) and on its own surface
## far from the town, its ground is drawn with the sea's material, never the sand
## or a flat rock one, and its far ball is smooth, not a lumpy rock.

const SEA := preload("res://src/systems/look/shaders/sea.gdshader")
const SEA_SPACE := preload("res://src/systems/look/shaders/sea_space.gdshader")   # the same sea, no fog
const TIDE := "port_tide"


## The tide world as the red port's sky has it (a neighbour, `at` in red's frame).
func _tide_from_red() -> Dictionary:
	for n in PlanetGen.build("port_red").get("neighbours", []):
		if str(n.id) == TIDE:
			return n
	return {}


func _travel() -> SpaceTravel:
	var st := SpaceTravel.new()
	add_child_autofree(st)
	return st


func _shader_of(node: Node) -> Shader:
	var mi := node as MeshInstance3D
	if mi != null and mi.material_override is ShaderMaterial:
		return (mi.material_override as ShaderMaterial).shader
	var pt := node.get_node_or_null("Terrain") as PlanetTerrain
	if pt != null and pt.material is ShaderMaterial:
		return (pt.material as ShaderMaterial).shader
	return null


func test_from_space_it_is_a_smooth_sea_ball() -> void:
	var n := _tide_from_red()
	assert_false(n.is_empty(), "the tide world is in the red port's sky")
	var far := _travel()._body(n, false)            # 20 km out: the cheap ball
	autofree(far)
	assert_eq(_shader_of(far), SEA_SPACE, "from 20 km the tide world is drawn as sea (seen from space: no fog)")
	assert_true((far as MeshInstance3D).mesh is SphereMesh, "and it is a smooth ball, not a lumpy rock")
	var m := (far as MeshInstance3D).material_override as ShaderMaterial
	assert_eq(m.get_shader_parameter("color"), Color("#1d4f6e"), "in the sea's own colour")


func test_on_approach_its_real_ball_is_the_same_sea() -> void:
	var n := _tide_from_red()
	var near := _travel()._body(n, true)            # 5 km out: its real coarse ball
	autofree(near)
	assert_not_null(near.get_node_or_null("Terrain"), "within real_ball_within it is the real ball")
	assert_eq(_shader_of(near), SEA_SPACE, "from 5 km the real ball is drawn as the sea its own scene draws (no fog from space)")
	var pt := near.get_node("Terrain") as PlanetTerrain
	assert_true(pt.sphere is OceanSphere, "and its shape is the round sea, not a cratered rock")


func test_far_out_at_sea_it_is_the_sea_too() -> void:
	var pt := PlanetTerrain.for_planet(PlanetGen.build(TIDE))
	assert_true(pt.sphere is OceanSphere)
	assert_eq(pt._ground_material(Vector3.ZERO).shader, SEA, "on the surface far from town, the ground is sea")
	pt.free()
