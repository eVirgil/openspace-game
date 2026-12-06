shader_type spatial;
// Issue #1075: a ringed planet's ring as a thick band of fog you fly into
// (RingFog), in place of the flat painted band (gas_ring.gdshader) in the
// planet's own scene. The mesh is a box round the band's slab (ring-local: y
// along the ring's normal, metres); only its far faces draw, so the fog shows
// from outside and from inside. Each pixel marches the view ray through the slab
// (|y| <= half_thick, between inner and outer radii), up to whatever opaque thing
// is in front (the depth buffer: the rocks), and fogs by how much band it passed
// through: thin from above, thick along the plane, the rocks fading into it.
render_mode unshaded, fog_disabled, cull_disabled, blend_mix, depth_draw_never, depth_test_disabled, shadows_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 sun_dir = vec3(0.0, 0.15, -1.0);
uniform vec4 ring_color : source_color = vec4(0.9, 0.82, 0.72, 1.0);
uniform vec4 shade_color : source_color = vec4(0.42, 0.36, 0.40, 1.0);
uniform vec3 center_local = vec3(0.0);  // the planet's centre in the box's frame (its origin: 0)
uniform float radius = 1000.0;           // the planet's radius
uniform float inner = 1.35;              // the band, in planet radii
uniform float outer = 2.5;
uniform float half_thick = 300.0;        // metres either side of the ring's plane
uniform float density = 0.0022;          // fog per metre at the band's thickest
uniform float puff_m = 420.0;            // how big the fog's lumps are
uniform float visibility = 1.0;
uniform int steps = 20;

varying vec3 local;

void vertex() {
	local = VERTEX;
}

// Interleaved gradient noise: an even dither for where each pixel's samples
// start, so few samples read as smooth fog rather than bands or sparkle.
float dither(vec2 p) {
	return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

// The band at ring-local p: the painted ring's stripes and gap, thickest in the
// plane, thinning to nothing at half_thick, broken into soft lumps.
float band(vec3 p) {
	float d = length(p.xz) / radius;
	float k = (d - inner) / (outer - inner);
	if (k < 0.0 || k > 1.0) {
		return 0.0;
	}
	float stripes = 0.55 + 0.45 * sin(k * 60.0) * sin(k * 17.0 + 1.3);
	float gap = smoothstep(0.02, 0.05, abs(k - 0.62));
	float edge = smoothstep(0.0, 0.06, k) * smoothstep(1.0, 0.85, k);
	vec3 q = p / puff_m;
	float n1 = sin(q.x * 1.7 + sin(q.z * 1.3 + q.y * 2.1)) * sin(q.z * 1.9 + sin(q.x * 1.1 - q.y * 1.7));
	float n2 = sin(q.x * 4.3 - q.z * 3.1 + sin(q.y * 5.0)) * sin(q.z * 3.7 + q.x * 2.3);
	float lumps = clamp(0.55 + 0.5 * n1 + 0.2 * n2, 0.05, 1.2);
	// Thickest in the plane; its faces billow (the lumps push them in and out).
	float v = abs(p.y) / half_thick + (0.6 - lumps) * 0.35;
	float layer = smoothstep(1.0, 0.15, v);
	return stripes * gap * edge * layer * lumps;
}

void fragment() {
	if (FRONT_FACING) {
		discard;                          // the far faces only: one layer of fog, outside or in
	}
	vec3 cam = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	vec3 to = local - cam;
	float far_t = length(to);
	vec3 dir = to / max(far_t, 0.001);
	// Up to the first opaque thing in front (a rock, the ball, a ship).
	float depth = texture(depth_tex, SCREEN_UV).r;
	float scene_t = 1e9;                  // nothing there (reverse z: the far plane is 0)
	if (depth > 0.0) {
		vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
		scene_t = length(view.xyz / view.w);
	}
	float t1 = min(far_t, scene_t);
	// Clipped to the slab.
	float t0 = 0.0;
	if (abs(dir.y) > 0.00001) {
		float ta = (-half_thick - cam.y) / dir.y;
		float tb = (half_thick - cam.y) / dir.y;
		t0 = max(t0, min(ta, tb));
		t1 = min(t1, max(ta, tb));
	} else if (abs(cam.y) > half_thick) {
		discard;
	}
	if (t1 <= t0) {
		discard;
	}
	float n = float(steps);
	float dt = (t1 - t0) / n;
	float jitter = dither(FRAGCOORD.xy);
	float tau = 0.0;
	float lit = 0.0;
	vec3 s = normalize(sun_dir);
	for (int i = 0; i < steps; i++) {
		vec3 p = cam + dir * (t0 + (float(i) + jitter) * dt);
		float b = band(p);
		tau += b;
		// The planet's shadow on the band, as the painted ring has it.
		vec3 rel = center_local - p;
		float bs = dot(s, rel);
		float shadow = 1.0;
		if (bs > 0.0) {
			shadow = smoothstep(radius * 0.9, radius * 1.05, length(rel - s * bs));
		}
		lit += b * shadow;
	}
	float shade = tau > 0.0 ? lit / tau : 1.0;
	tau *= density * dt;
	ALBEDO = mix(shade_color.rgb, ring_color.rgb, 0.25 + 0.75 * shade);
	ALPHA = (1.0 - exp(-tau)) * clamp(visibility, 0.0, 1.0);
}
