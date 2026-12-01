shader_type spatial;
// Issue #937: the same sea (sea.gdshaderinc) seen from another scene: the tide
// world's far ball and its real ball in open space or a neighbour's sky. No fog,
// as from space the planet's own scene has next to none (AltitudeSky thins it to
// ball_fog_density_scale over a ball) and as the gas giant's ball is drawn, so the
// sea reads blue from 20 km and the hand-off to its own scene shows no seam.
render_mode fog_disabled;
#include "res://src/systems/look/shaders/sea.gdshaderinc"
