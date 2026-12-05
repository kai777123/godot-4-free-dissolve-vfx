shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

#include "res://addons/cinelux_fx/shaders/cinelux_front.gdshaderinc"

uniform vec4 base_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform int tex_on = 0;
uniform float base_roughness = 0.7;

uniform vec4 col_body = vec4(0.08, 0.07, 0.07, 0.95);
uniform vec4 col_edge = vec4(1.0, 0.86, 0.45, 1.0);
uniform vec4 col_glow = vec4(1.0, 0.36, 0.06, 1.0);
uniform float emission = 2.4;

uniform int style = 0; // 0: ASH, 1: PETRIFY, 2: ACID, 3: DUST
uniform float dissolve_time = 1.6;
uniform float edge_width = 0.12;
uniform vec3 wind = vec3(0.0);

varying vec3 v_local_pos;
varying vec2 v_uv;

void vertex() {
	v_local_pos = VERTEX;
	v_uv = UV;

	float s = cn_since(VERTEX);
	if (s > 0.0) {
		if (style == 2) {
			// ACID slump: vertices melt and drop downward toward cn_local_bottom
			float m = clamp(s / max(dissolve_time * 0.85, 0.01), 0.0, 1.0);
			float fall = min(m * m * 1.2, max(VERTEX.y - cn_local_bottom, 0.0));
			VERTEX.y -= fall;
			VERTEX.xz += (cn_hash22(VERTEX.xz * 10.0 + cn_time * 2.0) - vec2(0.5)) * 0.03 * m;
		} else if (style == 3) {
			// DUST drift: surface vertices disintegrate downwind
			float d = clamp(s / max(dissolve_time, 0.01), 0.0, 1.0);
			VERTEX += wind * d * d * 0.35;
		}
	}
}

void fragment() {
	float s = cn_since(v_local_pos);
	float restored = cn_restore(v_local_pos);

	vec4 tex_sample = (tex_on == 1) ? texture(albedo_tex, v_uv) : vec4(1.0);
	vec3 orig_color = base_color.rgb * tex_sample.rgb;

	if (s < 0.0) {
		// Front has not reached this part yet: identical to original mesh
		ALBEDO = orig_color;
		ROUGHNESS = base_roughness;
		EMISSION = vec3(0.0);
	} else {
		float prog = clamp(s / max(dissolve_time, 0.001), 0.0, 1.0);
		float rim = clamp(1.0 - s / max(edge_width, 0.001), 0.0, 1.0);

		if (style == 0) {
			// Style.ASH, three layers: glowing crack rims -> black charcoal crust -> flakes peel off.
			// The erosion map is plain fBm (no cellular grain), so the crust reads as burnt wood,
			// not as bubbles.
			float noise_val = cn_fbm(v_local_pos * 4.0, 3);
			float erode = prog - (0.40 + noise_val * 0.42);
			if (restored < 0.99 && erode > 0.0) {
				discard;
			}
			// Crack network: thin voronoi edges. They glow when the front has just passed and
			// cool to dull red while the crust blackens.
			vec2 vor = cn_voronoi(v_local_pos * 7.0);
			float crack = 1.0 - smoothstep(0.0, 0.03, vor.y);
			float crack_halo = 1.0 - smoothstep(0.0, 0.11, vor.y);
			float heat_age = clamp(s / max(dissolve_time * 0.7, 0.01), 0.0, 1.0);
			float crack_heat = crack * (1.0 - heat_age * 0.8) + crack_halo * 0.3 * (1.0 - heat_age) * (1.0 - heat_age);
			// Thin incandescent line along the edge that is being eaten away.
			float edge_heat = smoothstep(-0.07, -0.004, erode) * step(-0.07, erode);
			float edge_white = smoothstep(-0.014, -0.002, erode) * step(-0.014, erode);
			vec3 heat_rim = col_glow.rgb * (crack_heat * 1.1 + edge_heat * 0.9)
				+ col_edge.rgb * (crack * (1.0 - heat_age) * 1.1 + edge_heat * edge_heat * 1.2)
				+ vec3(1.0, 0.96, 0.88) * edge_white * 1.3;
			float char_mix = smoothstep(0.0, max(edge_width * 1.6, 0.01), s);
			float grain = cn_fbm(v_local_pos * 22.0, 2);
			vec3 char_color = col_body.rgb * mix(0.25, 0.85, grain);

			if (!FRONT_FACING) {
				// Interior backfaces: soot with embers along the cut edge
				ALBEDO = col_body.rgb * 0.4;
				EMISSION = heat_rim * 0.7 * emission;
				ROUGHNESS = 0.95;
			} else {
				ALBEDO = mix(orig_color, char_color, char_mix);
				EMISSION = heat_rim * emission;
				ROUGHNESS = mix(base_roughness, 0.95, char_mix);
			}
		} else if (style == 1) {
			// Style.PETRIFY: grey-brown stone skin (palette body) with dark voronoi fissures
			// and an amber vein glow only where the front is passing.
			float stone_mix = clamp(s / max(edge_width * 1.2, 0.02), 0.0, 1.0);
			float mottle = mix(0.82, 1.14, cn_fbm(v_local_pos * 14.0, 3));
			vec3 stone_color = col_body.rgb * mottle;
			vec2 vor = cn_voronoi(v_local_pos * 5.5);
			float crack_line = 1.0 - smoothstep(0.012, 0.05, vor.y);
			stone_color = mix(stone_color, col_body.rgb * 0.28, crack_line);
			float fine_vein = (1.0 - smoothstep(0.0, 0.03, vor.y)) * rim;
			NORMAL = normalize(NORMAL + vec3(crack_line * 0.25));
			ALBEDO = mix(orig_color, stone_color, stone_mix);
			EMISSION = (col_edge.rgb * rim * 0.6 + col_glow.rgb * fine_vein * 1.2) * emission;
			ROUGHNESS = mix(base_roughness, 0.9, stone_mix);
		} else if (style == 2) {
			// Style.ACID: dark olive corroded skin, slow boiling bubbles, a brighter melting cut rim
			float noise_val = cn_fbm(v_local_pos * 3.8, 3);
			float erode = prog - (0.38 + noise_val * 0.40);
			if (restored < 0.99 && erode > 0.0) {
				discard;
			}
			vec2 bubble = cn_voronoi(v_local_pos * 9.0 + vec3(0.0, cn_time * 1.2, 0.0));
			float boil = pow(clamp(1.0 - bubble.x * 1.3, 0.0, 1.0), 3.0);
			float cut_rim = smoothstep(-0.12, -0.01, erode) * step(-0.12, erode);
			float acid_mix = clamp(s / max(edge_width, 0.001), 0.0, 1.0);
			vec3 acid_body = col_body.rgb * mix(0.7, 1.2, cn_fbm(v_local_pos * 9.0, 2));
			ALBEDO = mix(orig_color, acid_body, acid_mix);
			EMISSION = (col_edge.rgb * cut_rim * 1.1 + col_glow.rgb * boil * 0.5) * emission * acid_mix;
			ROUGHNESS = mix(base_roughness, 0.15, acid_mix);
		} else {
			// Style.DUST: weathering into dry sand grains, drift discard
			float noise_val = cn_fbm(v_local_pos * 4.6, 3);
			float erode = prog - (0.32 + noise_val * 0.36);
			if (restored < 0.99 && erode > 0.0) {
				discard;
			}
			float cut_rim = smoothstep(-0.14, -0.01, erode) * step(-0.14, erode);
			float dust_mix = clamp(s / max(edge_width, 0.001), 0.0, 1.0);
			ALBEDO = mix(orig_color, col_body.rgb, dust_mix);
			// The crumbling edge is sand-coloured and only faintly lit: dry grain, not a flash.
			vec3 sand_rim = mix(col_edge.rgb, col_body.rgb, 0.45);
			EMISSION = sand_rim * (rim * 0.3 + cut_rim * 0.45) * emission;
			ROUGHNESS = 0.95;
		}

		if (restored > 0.0) {
			ALBEDO = mix(ALBEDO, orig_color, restored);
			EMISSION = mix(EMISSION, vec3(0.0), restored);
			ROUGHNESS = mix(ROUGHNESS, base_roughness, restored);
		}
	}
}
