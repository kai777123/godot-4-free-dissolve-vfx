// CINELUX spreading front calculation for shaders.
// All arguments and local variables are prefixed with _ to avoid SHADOW findings in any shader.

#include "res://addons/cinelux_fx/shaders/cinelux_noise.gdshaderinc"

const int CN_MAX_POINTS = 8;

uniform vec4 cn_points[CN_MAX_POINTS];
uniform int cn_point_count = 0;
uniform float cn_spread_speed = 1.2;
uniform float cn_irregularity = 0.5;
uniform float cn_front_scale = 2.4;
uniform float cn_time = 0.0;

// Restore uniforms (reversing the dissolution/petrification)
uniform float cn_restore_start = -1.0;
uniform float cn_restore_span = 1.5;
uniform float cn_local_bottom = 0.0;
uniform float cn_local_height = 1.0;
uniform float cn_local_span = 1.0;

float cn_front_noise(vec3 _p) {
	return cn_fbm(_p * cn_front_scale, 3) * 2.0 - 1.0;
}

float cn_arrival(vec3 _p) {
	if (cn_point_count <= 0) {
		return 1.0e9;
	}
	float _k = max(1.0 + cn_irregularity * cn_front_noise(_p) * 0.6, 0.2);
	float _speed = max(cn_spread_speed, 0.0001);
	float _best = 1.0e9;
	for (int _i = 0; _i < CN_MAX_POINTS; _i++) {
		if (_i >= cn_point_count) {
			break;
		}
		vec4 _q = cn_points[_i];
		_best = min(_best, _q.w + distance(_q.xyz, _p) * _k / _speed);
	}
	return _best;
}

float cn_since(vec3 _p) {
	return cn_time - cn_arrival(_p);
}

float cn_progress(vec3 _p, float _seconds, float _lead_time) {
	return clamp((cn_since(_p) + _lead_time) / max(_seconds, 0.0001), 0.0, 1.0);
}

float cn_restore_order(vec3 _p) {
	float _height_factor = clamp((_p.y - cn_local_bottom) / max(cn_local_height, 0.0001), 0.0, 1.0);
	float _span_factor = length(_p.xz) / max(cn_local_span, 0.0001);
	float _o = mix(_height_factor, _span_factor, 0.2);
	return clamp(_o + cn_front_noise(_p) * 0.1, 0.0, 1.0);
}

float cn_restore(vec3 _p) {
	float _res = 0.0;
	if (cn_restore_start >= 0.0) {
		float _u = (cn_time - cn_restore_start) / max(cn_restore_span, 0.0001);
		_res = clamp((_u - cn_restore_order(_p) * 0.72) / 0.28, 0.0, 1.0);
	}
	return _res;
}
