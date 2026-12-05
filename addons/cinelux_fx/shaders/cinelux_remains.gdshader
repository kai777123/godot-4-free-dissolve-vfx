shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

#include "res://addons/cinelux_fx/shaders/cinelux_front.gdshaderinc"

uniform int seed = 1;
uniform float level = 1.0;
uniform int style = 0;
uniform float grow_progress = 0.0;
uniform float mound_radius = 0.6;
uniform vec3 mound_center = vec3(0.0);

uniform vec4 col_body = vec4(0.08, 0.07, 0.07, 0.95);
uniform vec4 col_edge = vec4(1.0, 0.86, 0.45, 1.0);
uniform vec4 col_glow = vec4(1.0, 0.36, 0.06, 1.0);
uniform vec4 col_smoke = vec4(0.18, 0.16, 0.15, 0.65);
uniform float emission = 2.4;

varying vec2 v_local_uv;

void vertex() {
	v_local_uv = UV;
	float rad = mound_radius * clamp(grow_progress, 0.0, 1.0);
	vec2 offset = (UV - vec2(0.5)) * 2.0 * rad;

	// Mound height profile
	float d = length(offset) / max(rad, 0.001);
	float h = 0.0;
	if (style == 0 || style == 1 || style == 3) {
		float fbm_mound = cn_fbm(vec3(offset * 4.0, float(seed % 17)), 3);
		h = max(0.0, (1.0 - d * d) * (0.24 * rad) * (0.75 + 0.5 * fbm_mound) * clamp(grow_progress, 0.0, 1.0));
	} else if (style == 2) {
		// Puddle is flat with tiny bubble bump
		h = 0.01;
	}

	VERTEX = mound_center + vec3(offset.x, h, offset.y);
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	if (grow_progress <= 0.001 || level <= 0.001) {
		discard;
	}
	vec2 centered = (v_local_uv - vec2(0.5)) * 2.0;
	float dist = length(centered);
	float noise_edge = cn_vnoise2(centered * 4.0 + float(seed % 31)) * 0.25;

	float max_r = 0.72 + (noise_edge - 0.12);
	if (dist > max_r) {
		discard;
	}

	float fade = clamp((max_r - dist) * 12.0, 0.0, 1.0) * level;

	if (style == 0) {
		// Dark grey ash heap; only a few smouldering points glow, and they flicker.
		float grain = cn_fbm(vec3(centered * 7.0, float(seed % 23)), 3);
		vec3 ash_grey = mix(col_body.rgb, col_smoke.rgb * 0.25, 0.15 + 0.3 * grain);
		float spots = smoothstep(0.84, 0.93, cn_vnoise(vec3(centered * 11.0, float(seed % 29))));
		float flick = 0.55 + 0.45 * sin(cn_time * 5.0 + grain * 30.0);
		ALBEDO = mix(ash_grey, col_body.rgb, dist * 0.5);
		EMISSION = (col_glow.rgb * 1.2 + col_edge.rgb * 0.4) * spots * flick * emission * 0.4;
		ROUGHNESS = 0.95;
	} else if (style == 1) {
		// Stone rubble: the same stone as the petrified skin, broken into small lumps
		vec2 vor = cn_voronoi2(centered * 7.0);
		float lump = 1.0 - smoothstep(0.0, 0.06, vor.y);
		float mottle = mix(0.82, 1.14, cn_fbm(vec3(centered * 9.0, float(seed % 19)), 3));
		ALBEDO = mix(col_body.rgb * mottle, col_body.rgb * 0.35, lump);
		EMISSION = vec3(0.0);
		ROUGHNESS = 0.9;
	} else if (style == 2) {
		// Dark green acid puddle, slow bubbles
		vec2 bubble = cn_voronoi2(centered * 8.0 + vec2(cn_time * 1.2));
		float boil = pow(clamp(1.0 - bubble.x * 1.2, 0.0, 1.0), 3.0);
		ALBEDO = col_body.rgb * 0.6;
		EMISSION = col_glow.rgb * boil * (emission * 0.3);
		ROUGHNESS = 0.08;
	} else {
		// Sand drift
		ALBEDO = col_body.rgb;
		EMISSION = col_edge.rgb * 0.1 * emission;
		ROUGHNESS = 0.95;
	}

	ALPHA = fade;
}
