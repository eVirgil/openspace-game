shader_type spatial;
// Sun-bleached plaster: dirt rising from the ground, bleached tops, patchy repairs,
// and an optional painted band (the dyed-cloth accent on buildings).

uniform vec4 plaster : source_color = vec4(0.85, 0.76, 0.63, 1.0);
uniform vec4 dirt : source_color = vec4(0.55, 0.42, 0.32, 1.0);
uniform vec4 band_color : source_color = vec4(0.12, 0.48, 0.47, 1.0);
uniform float band_y = -1000.0;          // world height of the painted band; off by default
uniform float band_width = 0.5;
uniform float ground_y = 8.0;
uniform float dirt_height = 1.8;
uniform float tile_size = 0.0;
uniform float metallic_amount = 0.0;    // issue #45: town styles (metal walls)
uniform float surface_roughness = 0.9;          // > 0: stone slabs on upward faces (paving)
uniform float relief = 0.06;            // issue #537: metres of relief the noise stands for (0: flat)
uniform vec4 sand_drift : source_color = vec4(0.79, 0.58, 0.35, 1.0);
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
// The mountain towns (src/systems/world/settlements.gd): a place's own frame, so
// its height, up and tiles are its own on a peak far round the ball (identity: the
// world's, as every other user), and dressed stone instead of plaster (stone 1):
// block courses on the walls (block_size: a block's length and a course's height,
// in metres; mortar: a joint's width) and flagstones on the floors (tile_size).
uniform mat4 local_from_world = mat4(1.0);
uniform float stone = 0.0;
uniform vec2 block_size = vec2(1.1, 0.45);
uniform float mortar = 0.035;
uniform vec4 mortar_color : source_color = vec4(0.42, 0.36, 0.31, 1.0);

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	mat4 to_local = local_from_world * MODEL_MATRIX;
	wpos = (to_local * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((to_local * vec4(NORMAL, 0.0)).xyz);
}

// Distance (m) to the nearest joint of a running-bond grid of `size` cells at `p`,
// and the cell's id. Odd rows shift half a cell.
vec3 bond(vec2 p, vec2 size) {
	float row = floor(p.y / size.y);
	float shift = mod(row, 2.0) * 0.5 + fract(row * 0.37) * 0.3;
	float len = size.x * (0.75 + 0.5 * fract(row * 0.618 + 0.21));     // each course its own block length
	vec2 q = vec2(p.x / len + shift, p.y / size.y);
	size.x = len;
	vec2 f = fract(q);
	vec2 d = min(f, 1.0 - f) * size;
	return vec3(min(d.x, d.y), floor(q.x), row);
}

void fragment() {
	vec2 side_uv = vec2(wpos.x + wpos.z, wpos.y);
	float n = texture(noise_tex, side_uv * 0.09).r;
	float blot = texture(noise_tex, side_uv * 0.021 + vec2(0.3, 0.1)).r;
	float streak = texture(noise_tex, vec2(side_uv.x * 0.35, side_uv.y * 0.03)).r;

	vec3 alb = plaster.rgb * (0.9 + 0.16 * n);
	alb = mix(alb, alb * vec3(0.93, 0.88, 0.82), smoothstep(0.55, 0.75, blot));  // old patches
	alb *= 1.0 - 0.07 * smoothstep(0.5, 0.8, streak) * (1.0 - wnorm.y);         // wind streaks
	float h = wpos.y - ground_y;
	float dirt_k = 1.0 - smoothstep(0.0, dirt_height * (0.7 + 0.6 * n), h);
	alb = mix(alb, dirt.rgb, dirt_k * 0.75);
	alb = mix(alb, alb * 1.08, smoothstep(0.6, 0.95, wnorm.y));                   // bleached tops
	float in_band = step(abs(wpos.y - band_y), band_width) * (1.0 - smoothstep(0.62, 0.8, blot));
	alb = mix(alb, band_color.rgb * (0.85 + 0.2 * n), in_band);

	// Dressed stone (the mountain towns): block courses on the walls, along the
	// wall's own run (x or z, whichever it faces off).
	float stone_h = 0.0;                         // the joints' depth, for the relief below
	float wall_k = stone * (1.0 - smoothstep(0.35, 0.6, abs(wnorm.y)));
	if (wall_k > 0.0) {
		float run = abs(wnorm.x) > abs(wnorm.z) ? wpos.z : wpos.x;
		vec3 b = bond(vec2(run, wpos.y), block_size);
		float aa = fwidth(b.x);
		float joint = (1.0 - smoothstep(mortar * 0.4, mortar * 0.4 + max(aa, mortar * 0.4), b.x))
			* (1.0 - 0.7 * smoothstep(0.02, 0.1, aa));                     // joints soften with distance, never flicker
		float edge = 1.0 - smoothstep(mortar, mortar * 5.0, b.x);
		float bv = texture(noise_tex, b.yz * 0.173 + vec2(0.11, 0.57)).r;
		float chip = texture(noise_tex, vec2(run, wpos.y) * 0.55 + b.yz * 0.31).r;   // the face's own pits and grain
		vec3 blk = alb * (0.68 + 0.52 * bv) * (0.86 + 0.24 * chip) * (1.0 - 0.22 * edge);
		blk = mix(blk, blk * vec3(1.05, 0.97, 0.9), smoothstep(0.6, 0.9, bv) * 0.6);   // warm stones among the cool
		blk = mix(blk, mortar_color.rgb * (0.8 + 0.25 * n), joint);
		alb = mix(alb, blk, wall_k);
		stone_h = wall_k * (-joint * 1.6 - edge * 0.7 + bv * 0.4 + chip * 0.5);
	}
	if (stone > 0.0 && tile_size > 0.0 && wnorm.y > 0.9) {
		// Flagstones: a running bond of slabs a little longer than wide, each its
		// own shade, dark joints with sand in them, worn hollows.
		vec3 b = bond(wpos.xz, vec2(tile_size * 1.3, tile_size));
		float aa = fwidth(b.x);
		float joint = (1.0 - smoothstep(mortar * 0.4, mortar * 0.4 + max(aa, mortar * 0.5), b.x))
			* (1.0 - 0.7 * smoothstep(0.02, 0.1, aa));
		float edge = 1.0 - smoothstep(mortar, mortar * 6.0, b.x);
		float tv = texture(noise_tex, b.yz * 0.173).r;
		float wear = texture(noise_tex, wpos.xz * 0.21).r;
		float chip = texture(noise_tex, wpos.xz * 0.7 + b.yz * 0.29).r;
		float grime = texture(noise_tex, wpos.xz * 0.045 + vec2(0.4, 0.2)).r;
		alb *= (0.66 + 0.54 * tv) * (0.86 + 0.24 * chip) * (1.0 - 0.24 * edge);
		alb = mix(alb, alb * vec3(0.78, 0.74, 0.7), smoothstep(0.5, 0.8, grime) * 0.6);   // trodden grime
		alb = mix(alb, alb * vec3(1.06, 1.0, 0.94), smoothstep(0.6, 0.9, wear) * 0.4);
		vec3 grit = mix(mortar_color.rgb * 0.85, sand_drift.rgb * 0.6, 0.12);
		alb = mix(alb, grit * (0.8 + 0.25 * n), joint);
		float drift = smoothstep(0.62, 0.82, texture(noise_tex, wpos.xz * 0.012).r * 0.7 + n * 0.3);
		alb = mix(alb, sand_drift.rgb * (0.9 + 0.2 * chip), drift * 0.6);
		stone_h = -joint * 1.6 - edge * 0.6 + tv * 0.3 + chip * 0.4;
	} else if (tile_size > 0.0 && wnorm.y > 0.9) {
		vec2 cell = floor(wpos.xz / tile_size + vec2(0.0, floor(wpos.x / tile_size) * 0.5));
		vec2 g = abs(fract(wpos.xz / tile_size + vec2(0.0, floor(wpos.x / tile_size) * 0.5)) - 0.5);
		float seam = smoothstep(0.465, 0.495, max(g.x, g.y));
		float tile_var = texture(noise_tex, cell * 0.173).r;
		alb *= (0.9 + 0.16 * tile_var) * (1.0 - seam * 0.22);
		float drift = smoothstep(0.55, 0.8, texture(noise_tex, wpos.xz * 0.012).r * 0.7 + n * 0.3);
		alb = mix(alb, sand_drift.rgb, drift * 0.85);
	}
	ALBEDO = alb;
	// Issue #537: relief, so a raking sun catches the walls instead of lighting a
	// flat card. The normal tilts by the slope of the noise already sampled
	// (screen-space derivatives, no new reads), on walls only (the noise runs
	// along the wall, so on floors and roofs it would streak), fading out with
	// distance; the roughness follows the same noise and the dirt.
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	vec3 r1 = cross(dpdy, NORMAL);
	vec3 r2 = cross(NORMAL, dpdx);
	float det = dot(dpdx, r1);
	// Dressed stone adds its joints and bevels to the relief, on floors too (its
	// height runs along the slabs, so it does not streak).
	float wall_near = 1.0 - smoothstep(0.3, 0.6, abs(wnorm.y));
	float hgt = n * wall_near * (1.0 - stone * 0.5) + stone_h;
	vec3 grad = sign(det) * (dFdx(hgt) * r1 + dFdy(hgt) * r2);
	float near_k = (1.0 - smoothstep(25.0, 70.0, -VERTEX.z)) * max(wall_near, stone * step(0.9, wnorm.y));
	NORMAL = normalize(abs(det) * NORMAL - relief * (1.0 + stone) * near_k * grad);
	ROUGHNESS = clamp(surface_roughness - 0.1 + 0.2 * n + 0.08 * dirt_k, 0.0, 1.0);
	METALLIC = metallic_amount;
	SPECULAR = 0.3;
}
