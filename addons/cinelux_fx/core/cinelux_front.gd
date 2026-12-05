class_name CineluxFront
extends RefCounted
## Spreading dissolution and petrification front calculations in GDScript.
## Mirrors addons/cinelux_fx/shaders/cinelux_front.gdshaderinc.

const MAX_POINTS: int = 8


static func arrival(p: Vector3, points: Array[Vector4], speed: float, irregularity: float, front_scale: float) -> float:
	if points.is_empty():
		return 1.0e9
	var k: float = maxf(1.0 + irregularity * front_noise(p, front_scale) * 0.6, 0.2)
	var sp: float = maxf(speed, 0.0001)
	var best: float = 1.0e9
	for q: Vector4 in points:
		var d: float = Vector3(q.x, q.y, q.z).distance_to(p)
		best = minf(best, q.w + d * k / sp)
	return best


static func front_noise(p: Vector3, front_scale: float) -> float:
	return fbm(p * front_scale, 3) * 2.0 - 1.0


static func restore_order(p: Vector3, bottom: float, height: float, span: float, front_scale: float) -> float:
	var height_factor: float = clampf((p.y - bottom) / maxf(height, 0.0001), 0.0, 1.0)
	var span_factor: float = Vector2(p.x, p.z).length() / maxf(span, 0.0001)
	var o: float = lerpf(height_factor, span_factor, 0.2)
	return clampf(o + front_noise(p, front_scale) * 0.1, 0.0, 1.0)


static func restore_amount(order: float, elapsed: float, restore_span: float) -> float:
	var u: float = elapsed / maxf(restore_span, 0.0001)
	return clampf((u - order * 0.72) / 0.28, 0.0, 1.0)


static func hash13(p: Vector3) -> float:
	var p3: Vector3 = _fract3(p * 0.1031)
	p3 += Vector3.ONE * (p3.dot(Vector3(p3.z, p3.y, p3.x) + Vector3.ONE * 31.32))
	return _fract((p3.x + p3.y) * p3.z)


static func vnoise(p: Vector3) -> float:
	var i: Vector3 = p.floor()
	var f: Vector3 = p - i
	f = f * f * (Vector3.ONE * 3.0 - f * 2.0)
	var a: float = lerpf(hash13(i), hash13(i + Vector3(1.0, 0.0, 0.0)), f.x)
	var b: float = lerpf(hash13(i + Vector3(0.0, 1.0, 0.0)), hash13(i + Vector3(1.0, 1.0, 0.0)), f.x)
	var c: float = lerpf(hash13(i + Vector3(0.0, 0.0, 1.0)), hash13(i + Vector3(1.0, 0.0, 1.0)), f.x)
	var d: float = lerpf(hash13(i + Vector3(0.0, 1.0, 1.0)), hash13(i + Vector3(1.0, 1.0, 1.0)), f.x)
	return lerpf(lerpf(a, b, f.y), lerpf(c, d, f.y), f.z)


static func fbm(p: Vector3, octaves: int) -> float:
	var sum: float = 0.0
	var amp: float = 0.5
	var norm: float = 0.0
	var q: Vector3 = p
	for _o: int in mini(octaves, 6):
		sum += vnoise(q) * amp
		norm += amp
		q *= 2.02
		amp *= 0.5
	return sum / maxf(norm, 0.0001)


static func _fract(x: float) -> float:
	return x - floor(x)


static func _fract3(v: Vector3) -> Vector3:
	return Vector3(_fract(v.x), _fract(v.y), _fract(v.z))
