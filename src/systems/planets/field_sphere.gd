class_name FieldSphere
extends GasSphere
## Issue #880: an asteroid field's ball (the field type in content/core/planets/
## types.json, the red system's field: content/core/planets/scatter_field.json).
## The gas ball's shape (GasSphere) with nothing drawn and nothing deadly: its
## radius is the town deck's level and its "surface" is far below, out of play.
## What you stand on and fly round out here are the field's rocks (FieldRocks),
## the wrecks among them and the outposts on the biggest. Issue #947: one down
## for the whole field, a straight-up gravity zone over all of it (FieldRocks.
## add_gravity; the field sits straight above Mathinilyra, so down is toward it),
## so a drifter falls slowly (the field's own gravity, FieldWorld) until FieldWorld
## pulls them back to their ship.
##
## Settings: the field type's "surface".


func _init(r: float = 6000.0, surface: Dictionary = {}) -> void:
	super._init(r, surface)
