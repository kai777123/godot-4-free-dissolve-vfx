shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, shadows_disabled, unshaded;

#include "res://addons/cinelux_fx/shaders/cinelux_front.gdshaderinc"

uniform vec4 col_body = vec4(0.08, 0.07, 0.07, 0.95);
uniform vec4 col_edge = vec4(1.0, 0.86, 0.45, 1.0);
uniform vec4 col_glow = vec4(1.0, 0.36, 0.06, 1.0);
uniform vec4 col_smoke = vec4(0.18, 0.16, 0.15, 0.65);
uniform float emission = 2.4;

uniform int style = 0; // 0: ASH, 1: PETRIFY, 2: ACID, 3: DUST
uniform float flake_size = 0.045;
uniform float flake_lifetime = 1.2;
uniform float flake_speed = 0.8;
// Seconds after the front passes before a flake peels off (the crust chars first).
uniform float flake_delay = 0.0;
uniform vec3 wind = vec3(0.0);
uniform float level = 1.0;
uniform int seed = 1;
uniform vec3 em_origin = vec3(0.0);
uniform vec3 em_x = vec3(1.0, 0.0, 0.0);
uniform vec3 em_y = vec3(0.0, 1.0, 0.0);
uniform vec3 em_z = vec3(0.0, 0.0, 1.0);

varying vec4 v_color;
varying vec2 v_corner;
varying float v_seed_offset;
varying float v_is_spark;
varying float v_young;

void vertex() {
	v_corner = UV;
	float element_idx = UV2.y;
	v_seed_offset = float(seed % 37) + element_idx * 0.31;
	vec3 sample_pos = VERTEX;
	vec3 sample_nrm = NORMAL;

	float arr = cn_arrival(sample_pos);
	float s = cn_time - arr - flake_delay;

	if (s < 0.0 || s > flake_lifetime || level < 0.001) {
		VERTEX = vec3(0.0);
		v_color = vec4(0.0);
		v_is_spark = 0.0;
		v_young = 0.0;
	} else {
		vec3 world_pos = em_origin + em_x * sample_pos.x + em_y * sample_pos.y + em_z * sample_pos.z;
		vec3 world_nrm = normalize(em_x * sample_nrm.x + em_y * sample_nrm.y + em_z * sample_nrm.z);

		vec3 salt = cn_hash33(vec3(element_idx, float(seed), element_idx * 0.17));
		float is_spark = (salt.y > 0.82 && style == 0) ? 1.0 : 0.0;
		v_is_spark = is_spark;
		float u = s / max(flake_lifetime, 0.001);
		if (is_spark > 0.5) {
			u = min(u * 1.8, 1.0); // sparks burn out early and never leave the frame
		}
		v_young = (1.0 - smoothstep(0.15, 0.45, u)) * step(0.65, salt.z);
		vec3 dir = normalize(world_nrm + (salt - vec2(0.5).xxy) * 1.2);

		// Flakes drift up and downwind with a lazy flutter; sparks shoot straighter.
		vec3 vel = dir * (flake_speed * (is_spark > 0.5 ? 1.3 : 0.3)) + vec3(0.0, mix(0.15, 0.35, is_spark) * flake_speed, 0.0) + wind;
		vec3 flutter = vec3(sin(s * 5.0 + salt.x * 6.28), 0.0, cos(s * 4.0 + salt.z * 6.28)) * 0.07 * (1.0 - is_spark);
		vec3 pos = world_pos + vel * s + vec3(0.0, 0.5 * 0.08 * s * s, 0.0) + flutter * s;

		vec3 cam_right = normalize(vec3(VIEW_MATRIX[0][0], VIEW_MATRIX[1][0], VIEW_MATRIX[2][0]));
		vec3 cam_up = normalize(vec3(VIEW_MATRIX[0][1], VIEW_MATRIX[1][1], VIEW_MATRIX[2][1]));

		if (is_spark > 0.5) {
			// Velocity-stretched bright spark
			vec3 v_norm = length(vel) > 0.001 ? normalize(vel) : cam_up;
			vec3 v_cross = normalize(cross(v_norm, normalize(pos - CAMERA_POSITION_WORLD)));
			vec2 c = (UV - vec2(0.5));
			float len_s = flake_size * 2.2 * (1.0 - u * 0.3);
			float wid_s = flake_size * 0.35 * (1.0 - u * 0.5);
			VERTEX = pos + v_norm * (c.y * len_s) + v_cross * (c.x * wid_s);
			vec3 spark_c = mix(col_edge.rgb, col_glow.rgb, salt.x);
			if (salt.x > 0.6) {
				spark_c = mix(spark_c, vec3(1.0, 0.98, 0.9), 0.7);
			}
			v_color = vec4(spark_c, (1.0 - u) * level);
		} else {
			// Rotating charred ash flake with ember edge
			vec2 corner_offset = (UV - vec2(0.5)) * flake_size * mix(0.8, 1.3, salt.z) * (1.0 - u * 0.35);
			float angle = s * (3.0 + salt.x * 6.0);
			float cos_a = cos(angle);
			float sin_a = sin(angle);
			vec2 rotated_offset = vec2(
				corner_offset.x * cos_a - corner_offset.y * sin_a,
				corner_offset.x * sin_a + corner_offset.y * cos_a
			);
			VERTEX = pos + cam_right * rotated_offset.x + cam_up * rotated_offset.y;

			vec4 base_c;
			if (style == 0) {
				base_c = col_smoke;
			} else if (style == 1) {
				base_c = col_smoke;
			} else if (style == 2) {
				base_c = mix(col_smoke, col_glow, salt.y * 0.7);
			} else {
				base_c = mix(col_body, col_edge, salt.y * 0.5);
			}
			float alpha = (1.0 - smoothstep(0.6, 1.0, u)) * level;
			// Grey ash flakes: light grey body with per-flake variation; the ember edge below
			// only glows while the flake is young.
			if (style == 0) {
				base_c.rgb = col_smoke.rgb * mix(0.4, 0.85, salt.x);
			}
			v_color = vec4(base_c.rgb, alpha * base_c.a);
		}
	}
}

void fragment() {
	if (v_color.a < 0.01) {
		discard;
	}
	vec2 centered = v_corner - vec2(0.5);
	float d = length(centered);

	if (v_is_spark > 0.5) {
		float spark_d = abs(centered.x) * 4.0 + abs(centered.y) * 1.2;
		if (spark_d > 0.6) {
			discard;
		}
		float glow_core = 1.0 - smoothstep(0.0, 0.5, spark_d);
		vec3 spark_out = v_color.rgb * (1.0 + emission * 0.6);
		if (OUTPUT_IS_SRGB) {
			spark_out = pow(spark_out, vec3(0.4545));
		}
		ALBEDO = spark_out;
		ALPHA = v_color.a * glow_core;
	} else {
		// Jagged, flat flake outline (not a round dot): two noise octaves on the radius
		float flake_shape = cn_vnoise2(centered * 6.0 + vec2(v_seed_offset, v_seed_offset * 1.37));
		float flake_fine = cn_vnoise2(centered * 14.0 + vec2(v_seed_offset * 2.1, v_seed_offset));
		float radius = 0.18 + flake_shape * 0.26 + flake_fine * 0.1;
		if (d > radius) {
			discard;
		}
		float edge_fade = clamp((radius - d) * 10.0, 0.0, 1.0);

		// Grey flake with a thin ember edge that cools quickly (style 0 only)
		float ember_edge = smoothstep(0.18, 0.34, centered.x + centered.y * 0.6) * (style == 0 ? 1.0 : 0.0) * v_young;
		// Simple fixed shading (unshaded material): a little darker toward one corner.
		float shade = 0.72 + 0.28 * smoothstep(-0.4, 0.4, centered.y - centered.x * 0.5);
		vec3 flake_c = mix(v_color.rgb * shade, col_edge.rgb * 0.9, ember_edge * 0.85);
		if (OUTPUT_IS_SRGB) {
			flake_c = pow(flake_c, vec3(0.4545));
		}
		ALBEDO = flake_c;
		ALPHA = v_color.a * edge_fade;
	}
}
