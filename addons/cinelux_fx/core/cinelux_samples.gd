class_name CineluxSamples
extends RefCounted
## Surface sample points, normals, and UVs for placing dissolution flakes, embers, and chunks.
## Created and cached by CineluxMeshes.sample_surface().

var points: PackedVector3Array = PackedVector3Array()
var normals: PackedVector3Array = PackedVector3Array()
var uvs: PackedVector2Array = PackedVector2Array()
## Bone indices and weights, 4 per sample, when the source mesh is skinned (empty otherwise).
## sample_surface() copies them from the sampled triangle, so quads built on these samples can
## be bound to the same skeleton and follow the pose.
var bones: PackedInt32Array = PackedInt32Array()
var weights: PackedFloat32Array = PackedFloat32Array()


func add(point: Vector3, normal: Vector3, uv: Vector2 = Vector2.ZERO) -> void:
	points.append(point)
	normals.append(normal.normalized() if normal.length_squared() > 0.000001 else Vector3.UP)
	uvs.append(uv)


static func in_cone(count: int, axis: Vector3, degrees: float, radius: float, seed_val: int) -> CineluxSamples:
	var out: CineluxSamples = CineluxSamples.new()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val
	var up: Vector3 = axis.normalized() if axis.length_squared() > 0.000001 else Vector3.UP
	var side: Vector3 = Vector3.UP.cross(up)
	if side.length_squared() < 0.000001:
		side = Vector3.RIGHT.cross(up)
	side = side.normalized()
	var other: Vector3 = up.cross(side)
	var cos_min: float = cos(deg_to_rad(clampf(degrees, 1.0, 360.0) * 0.5))
	for _i: int in maxi(count, 0):
		var cz: float = lerpf(1.0, cos_min, rng.randf())
		var sz: float = sqrt(maxf(1.0 - cz * cz, 0.0))
		var a: float = rng.randf() * TAU
		var dir: Vector3 = up * cz + side * (cos(a) * sz) + other * (sin(a) * sz)
		out.add(dir * (radius * pow(rng.randf(), 0.34)), dir, Vector2(rng.randf(), 1.0))
	return out


func size() -> int:
	return points.size()


func has_skin() -> bool:
	return bones.size() == points.size() * 4 and weights.size() == bones.size()


func is_empty() -> bool:
	return points.is_empty()


func slice(from_idx: int, to_idx: int) -> CineluxSamples:
	var out: CineluxSamples = CineluxSamples.new()
	var n: int = points.size()
	var a: int = clampi(from_idx, 0, n)
	var b: int = clampi(to_idx, a, n)
	out.points = points.slice(a, b)
	out.normals = normals.slice(a, b)
	out.uvs = uvs.slice(a, b)
	if has_skin():
		out.bones = bones.slice(a * 4, b * 4)
		out.weights = weights.slice(a * 4, b * 4)
	return out
