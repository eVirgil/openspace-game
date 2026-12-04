shader_type spatial;
// Island ground: the whole of a volcanic island in a round sea (VolcanicIsland, the
// tide world's far isle) in one material, so its bands melt into each other
// instead of meeting at a cut: basalt up top and in the crater (the lava moon's
// blocky basalt, lava_rock.gdshader, molten under the crater's lava), jungle grass
// down the lower cone, a beach of sand round the foot, wet and dark at the water.
//
// The mesh carries, per vertex (VolcanicIsland):
//   UV.x   metres outward past the grass's edge (the look's green_at, wobbling
//          round the island): < 0 on the basalt, > 0 below it
//   UV.y   metres outward past the sand's edge (sand_at): > 0 on the beach
//   UV2.x  1 inside the crater's rim (the only place there is lava), else 0
//
// Each edge strays by noise at three sizes (lobes, patches, tufts), so it is a
// ragged, natural line, never a ring. Where grass thins out it breaks into tufts
// over what lies under it: dark volcanic soil and then bare basalt going up (moss
// in the rock's hollows above it), dry grass and then sand going down, sparse
// tufts on the sand. Steep faces (the ridges down the cone) shed their grass.
//
// Close up the sand has two scales of wind ripples (sand.gdshader's), grains of
// mixed colour (pale with dark volcanic flecks) and a glitter; the grass has
// blades in clumps, darker in the gaps, by a bump from screen derivatives (no
// tangents needed). Everything fine fades out with distance, leaving the broad
// colour. Planar on the island's own frame (the mesh's local x and z): an island
// is a few hundred metres across, so the ball's curve does not matter.

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 sun_dir = vec3(0.0, 0.15, -1.0);
uniform vec3 planet_center = vec3(0.0);
uniform float planet_radius = 0.0;
uniform float sea_level = 0.0;          // metres over the bare ball
uniform float lava_level = -1.0e5;      // metres over the bare ball (crater only)

// Basalt.
uniform vec4 rock_light : source_color = vec4(0.35, 0.34, 0.31, 1.0);
uniform vec4 rock_mid : source_color = vec4(0.21, 0.2, 0.18, 1.0);
uniform vec4 rock_dark : source_color = vec4(0.1, 0.09, 0.09, 1.0);
uniform float block_size = 2.6;
uniform vec4 soil : source_color = vec4(0.2, 0.15, 0.1, 1.0);
uniform vec4 moss : source_color = vec4(0.27, 0.33, 0.14, 1.0);
// Grass.
uniform vec4 grass_light : source_color = vec4(0.45, 0.58, 0.2, 1.0);
uniform vec4 grass_mid : source_color = vec4(0.27, 0.42, 0.13, 1.0);
uniform vec4 grass_dark : source_color = vec4(0.12, 0.22, 0.07, 1.0);
uniform vec4 grass_dry : source_color = vec4(0.6, 0.55, 0.27, 1.0);
// Sand.
uniform vec4 sand_light : source_color = vec4(0.93, 0.83, 0.62, 1.0);
uniform vec4 sand_mid : source_color = vec4(0.82, 0.69, 0.48, 1.0);
uniform vec4 sand_shadow : source_color = vec4(0.6, 0.5, 0.38, 1.0);
uniform vec4 sand_wet : source_color = vec4(0.5, 0.41, 0.3, 1.0);
uniform vec4 grain_dark : source_color = vec4(0.32, 0.29, 0.26, 1.0);
uniform vec2 wind_dir = vec2(0.8, 0.6);
uniform float ripple_strength = 0.2;
uniform float glitter = 0.12;
// The edges.
uniform float green_soft = 5.0;         // metres: half the width of the grass's edge
uniform float green_stray = 16.0;       // metres the grass's edge strays by noise
uniform float soil_m = 14.0;            // metres of dark soil between the grass and the bare rock
uniform float slope_shed = 22.0;        // metres a steep face pulls the grass's edge back
uniform float moss_amount = 0.35;       // moss on the rock above the grass (0 none)
uniform float sand_soft = 3.0;
uniform float sand_stray = 9.0;
uniform float dry_m = 24.0;             // metres above the sand the grass dries out over
uniform float wet_m = 0.55;             // metres over the sea the sand is wet to
// Lava (the crater only): lava_rock.gdshader's.
uniform vec4 glow : source_color = vec4(1.0, 0.35, 0.08, 1.0);
uniform vec4 hot : source_color = vec4(1.0, 0.8, 0.4, 1.0);
uniform vec4 crust_color : source_color = vec4(0.06, 0.02, 0.01, 1.0);
uniform float glow_energy = 2.5;
uniform float flow_speed = 0.35;
uniform vec4 dusk_color : source_color = vec4(0.22, 0.12, 0.1, 1.0);
uniform float dusk_strength = 0.25;

varying vec3 wpos;
varying vec3 wnorm;
varying vec3 wup;
varying vec3 lpos;
varying float h_raw;
varying float crater;

void vertex() {
	lpos = VERTEX;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	wup = planet_radius > 0.0 ? normalize(wpos - planet_center) : vec3(0.0, 1.0, 0.0);
	h_raw = planet_radius > 0.0 ? length(wpos - planet_center) - planet_radius : wpos.y;
	crater = UV2.x;
	if (crater > 0.5 && h_raw < lava_level) {
		// The pool is liquid: flat at the lava's level (the look only).
		wpos += wup * (lava_level - h_raw);
		wnorm = wup;
		NORMAL = normalize((inverse(MODEL_MATRIX) * vec4(wnorm, 0.0)).xyz);
		VERTEX = (inverse(MODEL_MATRIX) * vec4(wpos, 1.0)).xyz;
	}
}

float nz(vec2 q, float s) {
	return texture(noise_tex, q * s).r;
}

// The basalt's blocky cells (lava_rock.gdshader's, on the island's plane).
float blocks(vec2 q, float size) {
	vec2 bend = vec2(nz(q, 0.05), nz(q + vec2(37.0), 0.05)) - 0.5;
	vec2 c = floor((q + bend * size * 1.6) / size) * size;
	return nz(c, 0.013);
}

// sand.gdshader's ripples: lopsided crests, bent and broken by noise, in patches.
float ripple_h(float ph) {
	float t = fract(ph / 6.28318);
	return smoothstep(0.0, 0.8, t) * (1.0 - smoothstep(0.8, 1.0, t));
}

vec3 ripples(vec2 q, vec2 wd, float fade_near, float fade_mid) {
	float n1 = nz(q, 0.019);
	float n2 = nz(q + vec2(0.31, 0.77) / 0.083, 0.083);
	float warp = n1 * 9.0 + n2 * 2.2;
	vec2 wd2 = normalize(vec2(wd.x + 0.3, wd.y - 0.25));
	float k1 = 7.0;
	float k2 = 25.0;
	float p1 = dot(q, wd) * k1 + warp * 3.0;
	float p2 = dot(q, wd2) * k2 + warp * 6.0 + n2 * 4.0;
	float field = nz(q + vec2(0.57, 0.11) / 0.011, 0.011);
	float patchy = smoothstep(0.46, 0.58, field * 0.75 + n1 * 0.25);
	float e = 0.15;
	float h1 = ripple_h(p1);
	float h2 = ripple_h(p2);
	float d1 = (ripple_h(p1 + e) - h1) / e * k1;
	float d2 = (ripple_h(p2 + e) - h2) / e * k2;
	float a1 = 0.012 * fade_mid * patchy;
	float a2 = 0.006 * fade_near * patchy;
	vec2 grad = wd * d1 * a1 + wd2 * d2 * a2;
	float h = (h1 - 0.5) * fade_mid * patchy + (h2 - 0.5) * 0.3 * fade_near * patchy;
	return vec3(grad, h);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

// Streaky blades seen from above: noise stretched along a direction that turns
// from clump to clump.
float blades(vec2 q, float turn) {
	float a = turn * 6.2832;
	mat2 r = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
	vec2 b = r * q;
	float s1 = nz(b * vec2(1.0, 6.0), 1.1);
	float s2 = nz((r * r) * q * vec2(5.0, 1.0) + vec2(19.0), 1.4);
	return max(s1, s2);
}

void fragment() {
	float dist = length(wpos - CAMERA_POSITION_WORLD);
	vec3 up = normalize(wup);
	vec2 q = lpos.xz;
	float h = h_raw - sea_level;                   // over the still sea
	float slope = 1.0 - clamp(dot(normalize(wnorm), up), 0.0, 1.0);
	float near_k = 1.0 - smoothstep(60.0, 420.0, dist);
	float fine_k = 1.0 - smoothstep(20.0, 110.0, dist);

	// The noise's features are about a fifth of its tile: these are ~120 m, ~33 m,
	// ~8 m, ~2 m and ~0.4 m across.
	float n_big = nz(q, 0.0016);
	float n_mid = nz(q + vec2(41.0), 0.006);
	float n_sm = nz(q + vec2(7.0), 0.025);
	float n_f = nz(q + vec2(3.0), 0.1);
	float n_tuft = nz(q + vec2(11.0), 0.5);

	// --- The edges: where each surface lies, ragged by noise.
	float stray = (n_mid - 0.5) * 1.6 + (n_sm - 0.5) * 1.0 + (n_f - 0.5) * 0.45;
	float shed = smoothstep(0.1, 0.4, slope) * slope_shed;
	float gk = UV.x + stray * green_stray - shed;                  // > 0: grass country
	float grass_d = smoothstep(-green_soft, green_soft, gk);
	float rock_k = 1.0 - smoothstep(-soil_m - green_soft, -green_soft * 0.5, gk);   // bare basalt above the soil
	float stray_s = (n_mid - 0.5) * 0.9 + (n_sm - 0.5) * 1.2 + (n_f - 0.5) * 0.6;
	float sk = UV.y + stray_s * sand_stray;                        // > 0: the beach
	float sand_k = smoothstep(-sand_soft, sand_soft, sk);
	sand_k = max(sand_k, 1.0 - smoothstep(0.6, 1.0, h + (n_sm - 0.5) * 0.5));   // the waterline is always sand
	// The grass's density: full in its country, thinning toward both edges; moss
	// in the basalt's hollows a little way above it.
	float dens = grass_d * (1.0 - smoothstep(-sand_soft * 2.5, sand_soft * 0.5, sk));
	float moss_k = moss_amount * smoothstep(0.6, 0.75, n_sm * 0.55 + n_f * 0.45)
		* smoothstep(-soil_m * 3.0, -soil_m, gk) * (1.0 - smoothstep(0.08, 0.3, slope));
	dens = max(dens, moss_k * (1.0 - sand_k));
	// Near, the thinning is tufts (dithered by the tuft noise); far, a smooth share.
	float tuft = clamp((n_tuft - 0.5) * 2.6 + 0.5 + (n_f - 0.5) * 0.8, 0.0, 1.0);
	float cov_near = smoothstep(1.0 - dens - 0.2, 1.0 - dens + 0.2, tuft);
	float cov = mix(dens, cov_near, near_k * 0.85);
	cov *= step(0.001, dens);

	// --- Basalt (and the soil over it).
	float blk = blocks(q, block_size);
	float blk2 = blocks(q + vec2(1.7), block_size * 4.0);
	vec3 rock = mix(rock_mid.rgb, rock_light.rgb, smoothstep(0.3, 0.8, n_big * 0.5 + blk2 * 0.5));
	rock *= mix(1.0, 0.85 + 0.3 * blk, near_k);
	rock = mix(rock, rock_dark.rgb, smoothstep(0.12, 0.5, slope) * 0.75);
	rock *= 0.9 + 0.2 * n_f;
	vec3 dirt = soil.rgb * (0.8 + 0.4 * n_sm) * (0.9 + 0.2 * n_tuft);
	dirt = mix(dirt, rock, smoothstep(0.55, 0.7, blk) * 0.5);     // stones showing through
	vec3 ground = mix(dirt, rock, rock_k);
	float sandy = smoothstep(-dry_m, 0.0, sk);                     // under the grass toward the beach: sandy soil

	// --- Sand.
	vec3 sand = mix(sand_mid.rgb, sand_light.rgb, smoothstep(0.32, 0.7, n_big * 0.35 + n_mid * 0.35 + n_sm * 0.3));
	sand *= 0.92 + 0.16 * n_f;
	sand = mix(sand, sand_shadow.rgb, smoothstep(0.12, 0.45, slope) * 0.5);
	// Grains: a speckle of colours, dark volcanic flecks more toward the cone.
	float g1 = nz(q + vec2(5.3), 2.9);
	float g2 = hash(floor(q * 22.0));
	sand *= mix(1.0, 0.9 + 0.2 * g1, near_k);
	float flecks = step(0.93 - 0.06 * (1.0 - smoothstep(-12.0, 10.0, sk)), g2) * fine_k;
	sand = mix(sand, grain_dark.rgb, flecks * 0.55);
	// Wet near the water: darker, glossier, its line wandering.
	float wet = 1.0 - smoothstep(wet_m * 0.4, wet_m, h + (n_sm - 0.5) * 0.35 + (n_f - 0.5) * 0.1);
	sand = mix(sand, sand_wet.rgb * (0.9 + 0.2 * n_f), wet);
	ground = mix(ground, mix(sand * 0.82, ground, 0.35), sandy * (1.0 - rock_k));
	ground = mix(ground, sand, sand_k);

	// --- Grass.
	float dry = smoothstep(-dry_m, sand_soft, sk) * 0.85 + smoothstep(0.62, 0.75, n_big * 0.6 + n_mid * 0.4) * 0.3;
	vec3 grass = mix(grass_dark.rgb, grass_mid.rgb, smoothstep(0.32, 0.68, n_sm * 0.6 + n_mid * 0.4));
	grass = mix(grass, grass_light.rgb, smoothstep(0.55, 0.8, n_mid * 0.5 + n_f * 0.5) * 0.7);
	grass = mix(grass, grass_dry.rgb, clamp(dry, 0.0, 1.0));
	grass = mix(grass, moss.rgb, moss_k * (1.0 - grass_d));
	float bl = blades(q, n_sm * 2.0 + n_f);
	float gap = smoothstep(0.25, 0.75, tuft * 0.5 + bl * 0.5);     // the gaps between clumps hold shade
	grass *= mix(1.0, 0.72 + 0.4 * gap, near_k);
	grass *= mix(1.0, 0.7 + 0.55 * bl, fine_k);
	grass *= mix(1.0, 0.85, smoothstep(0.15, 0.4, slope));

	vec3 alb = mix(ground, grass, cov);

	// --- The normal: sand ripples (analytic) and a bump from the grass and grains.
	vec3 n = normalize(wnorm);
	float rough = mix(0.95, 0.88, sand_k);
	float spec = mix(0.25, 0.35, sand_k);
	float fade_near = 1.0 - smoothstep(6.0, 40.0, dist);
	float fade_mid = 1.0 - smoothstep(20.0, 160.0, dist);
	float flat_k = smoothstep(0.18, 0.03, slope) * sand_k * (1.0 - wet * 0.8) * (1.0 - cov);
	vec3 bx = normalize(MODEL_MATRIX[0].xyz);
	vec3 bz = normalize(MODEL_MATRIX[2].xyz);
	if (dist < 160.0 && flat_k > 0.0) {
		vec3 r = ripples(q, normalize(wind_dir), fade_near, fade_mid);
		vec3 g3 = (bx * r.x + bz * r.y) * flat_k * ripple_strength / 0.16;
		g3 -= up * dot(g3, up);
		n = normalize(n - g3);
		alb *= 1.0 + r.z * 0.22 * flat_k;              // troughs darker, crests lighter: reads under a dull sky too
	}
	if (dist < 70.0) {
		float bump = (mix(n_tuft * 0.6 + g1 * 0.4, bl * 0.7 + tuft * 0.3, cov) - 0.5) * mix(0.03, 0.12, cov) * fine_k;
		vec3 dpx = dFdx(wpos);
		vec3 dpy = dFdy(wpos);
		vec3 r1 = cross(dpy, n);
		vec3 r2 = cross(n, dpx);
		float det = dot(dpx, r1);
		vec3 grad = sign(det) * (dFdx(bump) * r1 + dFdy(bump) * r2);
		n = normalize(abs(det) * n - grad);
	}
	rough = mix(rough, 0.45, wet * sand_k * (1.0 - cov));
	spec = mix(spec, 0.5, wet * sand_k * (1.0 - cov));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	// --- The crater: the lava's light on the rock just over it, and the lava.
	vec3 emit = vec3(0.0);
	if (crater > 0.001) {
		float fine = n_f;
		float bounce = (1.0 - smoothstep(lava_level, lava_level + 1.8, h_raw)) * crater;
		emit = glow.rgb * alb * 6.0 * bounce * (0.8 + 0.4 * sin(TIME * 1.3 + fine * 6.0));
		float edge_soft = 0.25 + dist * 0.002;
		float molten = (1.0 - smoothstep(lava_level - edge_soft, lava_level + edge_soft, h_raw)) * crater;
		if (molten > 0.0) {
			vec2 fl = vec2(TIME * flow_speed, TIME * flow_speed * 0.6);
			float n1 = nz(q + fl * 4.0, 0.045);
			float n2 = nz(q - fl.yx * 2.5 + vec2(13.0), 0.11);
			float n3 = nz(q + vec2(fl.x * 1.5, -fl.y) + vec2(5.0), 0.012);
			float swirl = n1 * 0.55 + n2 * 0.3 + n3 * 0.15;
			float depth = clamp((lava_level - h_raw) / 2.0, 0.0, 1.0);
			vec3 lava_e = mix(glow.rgb, hot.rgb, smoothstep(0.6, 0.9, swirl) * (0.3 + 0.7 * depth));
			float heat = 0.25 + 0.8 * smoothstep(0.3, 0.8, swirl) + 0.35 * depth;
			heat *= 0.35 + 0.65 * smoothstep(0.0, 0.6, (lava_level - h_raw) / edge_soft);
			alb = mix(alb, crust_color.rgb, molten);
			emit = mix(emit, lava_e * glow_energy * heat, molten);
			rough = mix(rough, 0.55, molten);
		}
	}

	// Glitter on dry sand near the camera.
	if (dist < 40.0 && glitter > 0.0) {
		vec2 cell = floor(q * 14.0);
		float hsh = hash(cell);
		vec3 v = normalize(CAMERA_POSITION_WORLD - wpos);
		float flick = fract(hsh * 37.0 + dot(v, vec3(3.1, 1.7, 2.3)) * 3.0);
		float sunlit = clamp(dot(n, normalize(sun_dir)) * 3.0, 0.0, 1.0);
		emit += vec3(1.0, 0.88, 0.7) * step(0.9985, flick) * fade_near * sunlit * glitter * 2.0
			* sand_k * (1.0 - wet) * (1.0 - cov);
	}

	ALBEDO = alb;
	ROUGHNESS = rough;
	SPECULAR = spec;
	if (planet_radius > 0.0) {
		float sun_up = dot(up, normalize(sun_dir));
		emit += alb * dusk_color.rgb * dusk_strength * smoothstep(0.25, -0.35, sun_up);
	}
	EMISSION = emit;
}
