shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://addons/cinelux_fx/shaders/cinelux_front.gdshaderinc"

uniform int seed = 1;
uniform float level = 1.0;
uniform vec3 em_origin = vec3(0.0);
uniform vec3 em_x = vec3(1.0, 0.0, 0.0);
uniform vec3 em_y = vec3(0.0, 1.0, 0.0);
uniform vec3 em_z = vec3(0.0, 0.0, 1.0);
uniform vec3 wind = vec3(0.0);

uniform float burst_start = -1.0;
uniform vec3 burst_point = vec3(0.0);
uniform int static_rubble = 0;
uniform float force = 4.0;
uniform float gravity = 9.8;
uniform float ground_y = 0.0;
uniform float restitution = 0.35;
uniform float friction = 0.75;
uniform float lifetime = 2.8;
uniform float size = 0.09;
uniform float spin = 8.0;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform int tex_on = 0;
uniform vec4 base_color = vec4(0.7, 0.7, 0.7, 1.0);
uniform vec4 col_body = vec4(0.38, 0.36, 0.34, 1.0);
uniform vec4 col_edge = vec4(0.72, 0.68, 0.62, 1.0);
uniform vec4 col_glow = vec4(1.0, 0.65, 0.22, 1.0);
uniform float emission = 1.5;
// 1 = the pieces are petrified stone (col_body), 0 = pieces of the object itself.
uniform float stone_mix = 1.0;

varying vec2 v_muv;
varying float v_coat;
varying float v_fade;
varying vec3 v_lp;

void vertex() {
	vec3 lp = vec3(UV.x, UV.y, UV2.x);
	float idx = UV2.y;
	vec3 sp = VERTEX;
	vec3 wp = em_origin + em_x * sp.x + em_y * sp.y + em_z * sp.z;
	vec3 wn = normalize(em_x * NORMAL.x + em_y * NORMAL.y + em_z * NORMAL.z);
	float fs = float(seed % 181);
	float h1 = cn_hash11(idx * 1.17 + fs);
	float h2 = cn_hash11(idx * 2.53 + fs + 3.0);
	vec3 fnrm = normalize(TANGENT.xyz);
	v_muv = COLOR.rg;
	v_lp = lp;
	float age = cn_time - burst_start;
	float life = max(lifetime * mix(0.8, 1.2, h1), 0.05);
	vec3 out_v = wp;
	vec3 out_n = wn;
	float fade = 0.0;
	float coat = 0.0;

	if (static_rubble == 1 && level >= 0.004) {
		mat3 ori = cn_basis_from_normal(wn);
		ori[2] = -ori[2]; // right-handed: a mirrored chunk would show its inside faces
		float sz = size * mix(0.7, 1.3, h2);
		out_v = wp + ori * (lp * sz * level);
		out_n = normalize(ori * fnrm);
		coat = smoothstep(0.1, 0.75, fnrm.y);
		fade = level;
	} else if (burst_start >= 0.0 && age >= 0.0 && age <= life && level >= 0.004) {
		vec3 bw = em_origin + em_x * burst_point.x + em_y * burst_point.y + em_z * burst_point.z;
		vec3 away = wp - bw;
		away = length(away) > 0.0001 ? normalize(away) : wn;
		vec3 dir = normalize(mix(away, wn, 0.4) + cn_unit_from_index(idx, fs) * 0.4);
		dir.z = min(dir.z, 0.0);
		dir = normalize(dir);
		vec3 v = dir * (force * mix(0.6, 1.4, h2)) + wind * 0.2;

		// Ballistic path with up to 3 bounces on ground_y; after the last bounce the piece
		// skids to a stop (the slide decays) and lies there until its life runs out.
		vec3 p = wp;
		float t = age;
		float resting = 0.0;
		for (int b = 0; b < 3; b++) {
			float disc = v.y * v.y + 2.0 * gravity * (p.y - ground_y);
			if (disc <= 0.0) {
				break;
			}
			float th = (v.y + sqrt(disc)) / max(gravity, 0.0001);
			if (th >= t) {
				break;
			}
			if (th <= 0.0005) {
				resting = 1.0;
				break;
			}
			p += v * th;
			p.y = ground_y;
			v.y = -(v.y - gravity * th) * restitution;
			v.x *= friction;
			v.z *= friction;
			t -= th;
			if (b == 2 || abs(v.y) < 0.35) {
				resting = 1.0;
			}
		}
		float rest_t = resting > 0.5 ? t : 0.0;
		float skid = resting > 0.5 ? (1.0 - exp(-rest_t * 4.0)) / 4.0 : t;
		p.xz += v.xz * skid;
		p.y += v.y * (t - rest_t) - 0.5 * gravity * (t - rest_t) * (t - rest_t);
		p.y = max(p.y, ground_y);

		float u = age / life;
		float settle = 1.0 - smoothstep(0.35, 0.85, u);
		float spin_t = resting > 0.5 ? (age - rest_t) + skid : age;
		mat3 rot = cn_rot_axis(cn_unit_from_index(idx, fs + 9.0),
			spin * mix(0.6, 1.4, h1) * spin_t * (0.3 + 0.7 * settle));
		mat3 ori = cn_basis_from_normal(wn);
		ori[2] = -ori[2]; // right-handed, see above
		float shrink = 1.0 - smoothstep(0.86, 1.0, u);
		float sz = size * mix(0.7, 1.3, h2) * shrink;
		out_v = p + rot * (ori * (lp * sz));
		out_n = normalize(rot * (ori * fnrm));
		coat = smoothstep(0.1, 0.75, fnrm.y);
		fade = smoothstep(0.0, 0.05, u) * (1.0 - smoothstep(0.86, 1.0, u)) * level;
	}

	VERTEX = out_v;
	NORMAL = out_n;
	v_coat = coat;
	v_fade = fade;
}

void fragment() {
	if (v_fade < 0.004) {
		discard;
	}
	float d = cn_hash13(floor(v_lp * 32.0) + float(seed % 37));
	if (d > v_fade * 1.3 + 0.04) {
		discard;
	}

	vec3 body = base_color.rgb;
	if (tex_on == 1) {
		body *= texture(albedo_tex, v_muv).rgb;
	}
	body = body * 0.75 + vec3(0.08, 0.08, 0.08);

	// Same stone as the petrified skin: palette body with the same mottle. The freshly
	// broken inner faces (coat 0) are a touch lighter than the weathered outer face.
	float mottle = mix(0.82, 1.14, cn_fbm(v_lp * 14.0 + float(seed % 13), 3));
	vec3 stone = mix(col_body.rgb, col_edge.rgb, 0.2 * (1.0 - v_coat)) * mottle * mix(1.04, 0.96, v_coat);

	ALBEDO = mix(body, stone, stone_mix);
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
	// A trace of the petrifying vein glow on the freshly broken faces, fading with the piece
	EMISSION = col_glow.rgb * (emission * 0.03) * (1.0 - v_coat) * v_fade;
}
