class_name CineluxMeshes
extends RefCounted
## Shared mesh generators and mesh processing for CINELUX effects.
##
## Attributes for free elements (quads, strips, boxes):
##   VERTEX.x = element index, UV = corner / (side, along), TANGENT.xyz = face normal
## Attributes for elements on surface samples (surface_quads, surface_prisms, surface_chunks):
##   VERTEX   = sample position in mesh space
##   NORMAL   = surface normal at sample
##   TANGENT  = element local outward normal
##   UV       = local (x, y) for chunks/prisms, corner for quads
##   UV2      = (local.z, element index)
##   COLOR    = (mesh uv.x, mesh uv.y, variation, 1.0)

static var _cache: Dictionary = {}


# ---------------------------------------------------------------- free elements

static func quads(count: int) -> ArrayMesh:
	return _strip_mesh("q3_%d" % count, count, 1, false)


static func strips(count: int, segments: int) -> ArrayMesh:
	return _strip_mesh("s3_%d_%d" % [count, segments], count, segments, false)


static func quads_2d(count: int) -> ArrayMesh:
	return _strip_mesh("q2_%d" % count, count, 1, true)


static func strips_2d(count: int, segments: int) -> ArrayMesh:
	return _strip_mesh("s2_%d_%d" % [count, segments], count, segments, true)


static func points_2d(points: PackedVector2Array, dirs: PackedVector2Array, seed_val: int) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	var count: int = points.size()
	if count == 0:
		return mesh
	var n: int = count * 4
	var v2: PackedVector2Array = PackedVector2Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var cols: PackedColorArray = PackedColorArray()
	var idx: PackedInt32Array = PackedInt32Array()
	v2.resize(n)
	uvs.resize(n)
	cols.resize(n)
	idx.resize(count * 6)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val
	for i: int in count:
		var p: Vector2 = points[i]
		var d: Vector2 = dirs[i] if i < dirs.size() else Vector2.UP
		if d.length_squared() < 0.000001:
			d = Vector2.UP
		d = d.normalized()
		var order: float = float(i) / float(maxi(count - 1, 1))
		var col: Color = Color(d.x * 0.5 + 0.5, d.y * 0.5 + 0.5, order, rng.randf())
		var b: int = i * 4
		for c: int in 4:
			v2[b + c] = p
			cols[b + c] = col
		uvs[b] = Vector2(0.0, 0.0)
		uvs[b + 1] = Vector2(1.0, 0.0)
		uvs[b + 2] = Vector2(0.0, 1.0)
		uvs[b + 3] = Vector2(1.0, 1.0)
		var k: int = i * 6
		idx[k] = b
		idx[k + 1] = b + 1
		idx[k + 2] = b + 3
		idx[k + 3] = b
		idx[k + 4] = b + 3
		idx[k + 5] = b + 2
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v2
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func boxes(count: int) -> ArrayMesh:
	var key: String = "box_%d" % count
	var hit: ArrayMesh = _cached_mesh(key, null)
	if hit:
		return hit
	var b: _Builder = _Builder.new()
	for i: int in maxi(count, 1):
		_emit_box(b, Vector3(float(i), 0.0, 0.0), _unit_box_corners(), float(i), 0.0, Vector2.ZERO)
	var mesh: ArrayMesh = b.build()
	_cache[key] = [null, mesh]
	return mesh


# ---------------------------------------------------------------- sample elements

static func surface_quads(s: CineluxSamples) -> ArrayMesh:
	var count: int = s.size()
	var mesh: ArrayMesh = ArrayMesh.new()
	if count == 0:
		return mesh
	var b: _Builder = _Builder.new()
	var corners: PackedVector2Array = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	for i: int in count:
		var base: int = b.v.size()
		for c: int in corners.size():
			b.v.append(s.points[i])
			b.n.append(s.normals[i])
			b.t.append_array([0.0, 0.0, 1.0, 1.0])
			b.uv.append(corners[c])
			b.uv2.append(Vector2(0.0, float(i)))
			b.col.append(Color(s.uvs[i].x, s.uvs[i].y, 0.5, 1.0))
		b.idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	return b.build()


## surface_quads() with the samples' bone weights (if any): bound to the body's skeleton, these
## quads sit on the posed surface, not on the rest pose.
static func surface_quads_skinned(s: CineluxSamples) -> ArrayMesh:
	var count: int = s.size()
	var mesh: ArrayMesh = ArrayMesh.new()
	if count == 0:
		return mesh
	var b: _Builder = _Builder.new()
	var corners: PackedVector2Array = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	var skinned: bool = s.has_skin()
	for i: int in count:
		var base: int = b.v.size()
		for c: int in corners.size():
			b.v.append(s.points[i])
			b.n.append(s.normals[i])
			b.t.append_array([0.0, 0.0, 1.0, 1.0])
			b.uv.append(corners[c])
			b.uv2.append(Vector2(0.0, float(i)))
			b.col.append(Color(s.uvs[i].x, s.uvs[i].y, 0.5, 1.0))
			if skinned:
				for k: int in 4:
					b.bones.append(s.bones[i * 4 + k])
					b.weights.append(s.weights[i * 4 + k])
		b.idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	return b.build()


static func surface_prisms(s: CineluxSamples, sides: int, seed_val: int) -> ArrayMesh:
	var count: int = s.size()
	if count == 0:
		return ArrayMesh.new()
	sides = clampi(sides, 3, 12)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val
	var b: _Builder = _Builder.new()
	for i: int in count:
		var spin: float = rng.randf() * TAU
		var var_: float = rng.randf()
		var lean: float = 0.12 + var_ * 0.14
		var base_ring: PackedVector3Array = PackedVector3Array()
		var mid_ring: PackedVector3Array = PackedVector3Array()
		for k: int in sides:
			var a: float = spin + TAU * float(k) / float(sides)
			base_ring.append(Vector3(cos(a), 0.0, sin(a)))
			mid_ring.append(Vector3(cos(a) * 0.74, 0.58, sin(a) * 0.74))
		var tip: Vector3 = Vector3(cos(spin) * lean, 1.0, sin(spin) * lean)
		for k: int in sides:
			var k2: int = (k + 1) % sides
			_emit_face(b, s, i, var_, PackedVector3Array([base_ring[k], base_ring[k2], mid_ring[k2], mid_ring[k]]))
			_emit_face(b, s, i, var_, PackedVector3Array([mid_ring[k], mid_ring[k2], tip]))
	return b.build()


static func surface_boxes(s: CineluxSamples, seed_val: int) -> ArrayMesh:
	var count: int = s.size()
	if count == 0:
		return ArrayMesh.new()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val
	var b: _Builder = _Builder.new()
	var c: PackedVector3Array = _unit_box_corners()
	for i: int in count:
		_emit_box(b, s.points[i], c, float(i), rng.randf(), s.uvs[i], s.normals[i])
	return b.build()


static func surface_chunks(s: CineluxSamples, seed_val: int) -> ArrayMesh:
	var count: int = s.size()
	if count == 0:
		return ArrayMesh.new()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val
	var b: _Builder = _Builder.new()
	for i: int in count:
		var var_: float = rng.randf()
		_emit_polyhedron(b, s, i, var_, rng)
	return b.build()


# ---------------------------------------------------------------- mesh maths

static func sample_surface(mesh: Mesh, count: int, seed_val: int) -> CineluxSamples:
	var out: CineluxSamples = CineluxSamples.new()
	if mesh == null or count <= 0:
		return out
	var key: String = "smp_%d_%d_%d" % [mesh.get_instance_id(), count, seed_val]
	var hit: CineluxSamples = _cached_samples(key, mesh)
	if hit:
		return hit
	var tv: PackedVector3Array = PackedVector3Array()
	var tn: PackedVector3Array = PackedVector3Array()
	var tu: PackedVector2Array = PackedVector2Array()
	# Bone indices / weights per triangle vertex (4 each), kept only if every surface has them.
	var tb: PackedInt32Array = PackedInt32Array()
	var tw: PackedFloat32Array = PackedFloat32Array()
	var skinned: bool = true
	for si: int in mesh.get_surface_count():
		if _primitive_of(mesh, si) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var arr: Array = mesh.surface_get_arrays(si)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		if verts.is_empty():
			continue
		var nrm: PackedVector3Array = PackedVector3Array()
		if arr[Mesh.ARRAY_NORMAL] != null:
			nrm = arr[Mesh.ARRAY_NORMAL]
		var uvs: PackedVector2Array = PackedVector2Array()
		if arr[Mesh.ARRAY_TEX_UV] != null:
			uvs = arr[Mesh.ARRAY_TEX_UV]
		var ind: PackedInt32Array = PackedInt32Array()
		if arr[Mesh.ARRAY_INDEX] != null:
			ind = arr[Mesh.ARRAY_INDEX]
		if ind.is_empty():
			for i: int in verts.size():
				ind.append(i)
		var bones: PackedInt32Array = PackedInt32Array()
		var weights: PackedFloat32Array = PackedFloat32Array()
		if arr[Mesh.ARRAY_BONES] != null and arr[Mesh.ARRAY_WEIGHTS] != null:
			bones = arr[Mesh.ARRAY_BONES]
			weights = arr[Mesh.ARRAY_WEIGHTS]
		var stride: int = int(bones.size() / maxi(verts.size(), 1))
		if stride < 4 or weights.size() != bones.size():
			skinned = false
		for i: int in ind:
			tv.append(verts[i])
			tn.append(nrm[i] if i < nrm.size() else Vector3.UP)
			tu.append(uvs[i] if i < uvs.size() else Vector2.ZERO)
			if skinned:
				var wsum: float = 0.0
				for k: int in 4:
					wsum += weights[i * stride + k]
				for k: int in 4:
					tb.append(bones[i * stride + k])
					tw.append(weights[i * stride + k] / maxf(wsum, 0.0001))
	var tri_count: int = int(tv.size() / 3.0)
	if tri_count == 0:
		return out
	var cdf: PackedFloat32Array = PackedFloat32Array()
	cdf.resize(tri_count)
	var total: float = 0.0
	for t: int in tri_count:
		var a: Vector3 = tv[t * 3]
		total += (tv[t * 3 + 1] - a).cross(tv[t * 3 + 2] - a).length() * 0.5
		cdf[t] = total
	if total <= 0.0:
		return out
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val
	for _i: int in count:
		var r: float = rng.randf() * total
		var lo: int = 0
		var hi: int = tri_count - 1
		while lo < hi:
			var mid: int = (lo + hi) >> 1
			if cdf[mid] < r:
				lo = mid + 1
			else:
				hi = mid
		var u: float = rng.randf()
		var w: float = rng.randf()
		if u + w > 1.0:
			u = 1.0 - u
			w = 1.0 - w
		var i0: int = lo * 3
		var a2: Vector3 = tv[i0]
		var ab: Vector3 = tv[i0 + 1] - a2
		var ac: Vector3 = tv[i0 + 2] - a2
		out.points.append(a2 + ab * u + ac * w)
		var n: Vector3 = tn[i0] * (1.0 - u - w) + tn[i0 + 1] * u + tn[i0 + 2] * w
		if n.length_squared() < 0.000001:
			n = ab.cross(ac)
		out.normals.append(n.normalized() if n.length_squared() > 0.0 else Vector3.UP)
		out.uvs.append(tu[i0] * (1.0 - u - w) + tu[i0 + 1] * u + tu[i0 + 2] * w)
		if skinned:
			# The bones of the triangle corner nearest the sample: motes on a skinned body follow
			# its pose closely enough (the three corners share most of their bones anyway).
			var corner: int = 0
			if u > 1.0 - u - w and u >= w:
				corner = 1
			elif w > 1.0 - u - w:
				corner = 2
			var bi: int = (i0 + corner) * 4
			for k: int in 4:
				out.bones.append(tb[bi + k])
				out.weights.append(tw[bi + k])
	_cache[key] = [weakref(mesh), out]
	return out


static func weld_normals(mesh: Mesh) -> ArrayMesh:
	if mesh == null:
		return ArrayMesh.new()
	var key: String = "weld_%d" % mesh.get_instance_id()
	var hit: ArrayMesh = _cached_mesh(key, mesh)
	if hit:
		return hit
	var sums: Dictionary = {}
	for si: int in mesh.get_surface_count():
		var arr: Array = mesh.surface_get_arrays(si)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		if arr[Mesh.ARRAY_NORMAL] == null:
			continue
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		if n.size() != v.size():
			continue
		for i: int in v.size():
			var k: Vector3i = Vector3i((v[i] * 10000.0).round())
			var acc: Vector3 = sums.get(k, Vector3.ZERO)
			sums[k] = acc + n[i]
	var out: ArrayMesh = ArrayMesh.new()
	for si: int in mesh.get_surface_count():
		var arr: Array = mesh.surface_get_arrays(si)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		if arr[Mesh.ARRAY_NORMAL] != null:
			var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			if n.size() == v.size():
				var nn: PackedVector3Array = PackedVector3Array()
				nn.resize(v.size())
				for i: int in v.size():
					var k: Vector3i = Vector3i((v[i] * 10000.0).round())
					var acc: Vector3 = sums.get(k, n[i])
					nn[i] = acc.normalized() if acc.length_squared() > 0.000001 else n[i]
				arr[Mesh.ARRAY_NORMAL] = nn
		out.add_surface_from_arrays(_primitive_of(mesh, si), arr)
	_cache[key] = [weakref(mesh), out]
	return out


static func clear_cache() -> void:
	_cache.clear()


# ---------------------------------------------------------------- internals

static func _primitive_of(mesh: Mesh, si: int) -> int:
	var am: ArrayMesh = mesh as ArrayMesh
	return am.surface_get_primitive_type(si) if am else Mesh.PRIMITIVE_TRIANGLES


static func _cached_mesh(key: String, src: Mesh) -> ArrayMesh:
	if not _cache.has(key):
		return null
	var entry: Array = _cache[key]
	var wr: WeakRef = entry[0]
	if wr == null or wr.get_ref() == src:
		return entry[1]
	_cache.erase(key)
	return null


static func _cached_samples(key: String, src: Mesh) -> CineluxSamples:
	if not _cache.has(key):
		return null
	var entry: Array = _cache[key]
	var wr: WeakRef = entry[0]
	if wr != null and wr.get_ref() == src:
		return entry[1]
	_cache.erase(key)
	return null


static func _strip_mesh(key: String, count: int, segments: int, flat: bool) -> ArrayMesh:
	var hit: ArrayMesh = _cached_mesh(key, null)
	if hit:
		return hit
	count = maxi(count, 1)
	var per: int = (segments + 1) * 2
	var n: int = count * per
	var uvs: PackedVector2Array = PackedVector2Array()
	uvs.resize(n)
	var idx: PackedInt32Array = PackedInt32Array()
	idx.resize(count * segments * 6)
	var v3: PackedVector3Array = PackedVector3Array()
	var v2: PackedVector2Array = PackedVector2Array()
	if flat:
		v2.resize(n)
	else:
		v3.resize(n)
	var k: int = 0
	for i: int in count:
		var b: int = i * per
		var fi: float = float(i)
		for s: int in segments + 1:
			var along: float = float(s) / float(segments)
			var j: int = b + s * 2
			uvs[j] = Vector2(0.0, along)
			uvs[j + 1] = Vector2(1.0, along)
			if flat:
				v2[j] = Vector2(fi, 0.0)
				v2[j + 1] = Vector2(fi, 1.0)
			else:
				v3[j] = Vector3(fi, 0.0, 0.0)
				v3[j + 1] = Vector3(fi, 1.0, 0.0)
		for s: int in segments:
			var j: int = b + s * 2
			idx[k] = j
			idx[k + 1] = j + 1
			idx[k + 2] = j + 3
			idx[k + 3] = j
			idx[k + 4] = j + 3
			idx[k + 5] = j + 2
			k += 6
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	if flat:
		arrays[Mesh.ARRAY_VERTEX] = v2
	else:
		arrays[Mesh.ARRAY_VERTEX] = v3
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_cache[key] = [null, mesh]
	return mesh


static func _unit_box_corners() -> PackedVector3Array:
	return PackedVector3Array([
		Vector3(-0.5, -0.5, -0.5), Vector3(0.5, -0.5, -0.5), Vector3(0.5, 0.5, -0.5), Vector3(-0.5, 0.5, -0.5),
		Vector3(-0.5, -0.5, 0.5), Vector3(0.5, -0.5, 0.5), Vector3(0.5, 0.5, 0.5), Vector3(-0.5, 0.5, 0.5),
	])


const _BOX_FACES: Array[int] = [
	1, 2, 3, 0, 7, 6, 5, 4, 4, 5, 1, 0, 2, 6, 7, 3, 3, 7, 4, 0, 5, 6, 2, 1,
]


static func _emit_box(b: _Builder, at: Vector3, c: PackedVector3Array, index: float, var_: float, uv: Vector2, nrm: Vector3 = Vector3.UP) -> void:
	for f: int in 6:
		var p0: Vector3 = c[_BOX_FACES[f * 4]]
		var p1: Vector3 = c[_BOX_FACES[f * 4 + 1]]
		var p2: Vector3 = c[_BOX_FACES[f * 4 + 2]]
		var p3: Vector3 = c[_BOX_FACES[f * 4 + 3]]
		var fn: Vector3 = (p2 - p0).cross(p1 - p0)
		fn = fn.normalized() if fn.length_squared() > 0.000001 else Vector3.UP
		var base: int = b.v.size()
		var pts: Array[Vector3] = [p0, p1, p2, p3]
		for j: int in 4:
			b.v.append(at)
			b.n.append(nrm)
			b.t.append_array([fn.x, fn.y, fn.z, 1.0])
			b.uv.append(Vector2(pts[j].x, pts[j].y))
			b.uv2.append(Vector2(pts[j].z, index))
			b.col.append(Color(uv.x, uv.y, var_, 1.0))
		b.idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])


static func _emit_wedge(b: _Builder, s: CineluxSamples, i: int, var_: float, rng: RandomNumberGenerator) -> void:
	var top: PackedVector3Array = PackedVector3Array()
	var bot: PackedVector3Array = PackedVector3Array()
	for k: int in 3:
		var a: float = TAU * float(k) / 3.0 + rng.randf() * 0.4
		var r: float = 0.4 + rng.randf() * 0.3
		top.append(Vector3(cos(a) * r, 0.5 + rng.randf() * 0.2, sin(a) * r))
		bot.append(Vector3(cos(a) * r * 1.1, -0.5 - rng.randf() * 0.2, sin(a) * r * 1.1))
	_emit_face(b, s, i, var_, PackedVector3Array([top[0], top[1], top[2]]))
	_emit_face(b, s, i, var_, PackedVector3Array([bot[2], bot[1], bot[0]]))
	for k: int in 3:
		var k2: int = (k + 1) % 3
		_emit_face(b, s, i, var_, PackedVector3Array([bot[k], bot[k2], top[k2], top[k]]))


## One irregular convex chunk: a bipyramid over a 4..6 sided ring whose angles, radii and
## heights are jittered, so no two pieces look alike and none reads as a cube (8..12 triangles).
static func _emit_polyhedron(b: _Builder, s: CineluxSamples, i: int, var_: float, rng: RandomNumberGenerator) -> void:
	var sides: int = 4 + rng.randi_range(0, 2)
	var ring: PackedVector3Array = PackedVector3Array()
	var stretch: Vector3 = Vector3(rng.randf_range(0.7, 1.3), 1.0, rng.randf_range(0.7, 1.3))
	for k: int in sides:
		var a: float = TAU * (float(k) + rng.randf_range(0.1, 0.9)) / float(sides)
		var r: float = rng.randf_range(0.36, 0.62)
		ring.append(Vector3(cos(a) * r * stretch.x, rng.randf_range(-0.14, 0.14), sin(a) * r * stretch.z))
	var top: Vector3 = Vector3(rng.randf_range(-0.12, 0.12), rng.randf_range(0.3, 0.55), rng.randf_range(-0.12, 0.12))
	var bot: Vector3 = Vector3(rng.randf_range(-0.12, 0.12), -rng.randf_range(0.3, 0.55), rng.randf_range(-0.12, 0.12))
	for k: int in sides:
		var k2: int = (k + 1) % sides
		_emit_face(b, s, i, var_, PackedVector3Array([top, ring[k], ring[k2]]))
		_emit_face(b, s, i, var_, PackedVector3Array([bot, ring[k2], ring[k]]))


static func _emit_face(b: _Builder, s: CineluxSamples, i: int, var_: float, pts: PackedVector3Array) -> void:
	var fn: Vector3 = (pts[2] - pts[0]).cross(pts[1] - pts[0])
	# Faces are given around the chunk's own centre (0, 0, 0): flip any that face inward.
	var centroid: Vector3 = Vector3.ZERO
	for q: Vector3 in pts:
		centroid += q
	if fn.dot(centroid) < 0.0:
		pts.reverse()
		fn = -fn
	fn = fn.normalized() if fn.length_squared() > 0.000001 else Vector3.UP
	var base: int = b.v.size()
	for j: int in pts.size():
		b.v.append(s.points[i])
		b.n.append(s.normals[i])
		b.t.append_array([fn.x, fn.y, fn.z, 1.0])
		b.uv.append(Vector2(pts[j].x, pts[j].y))
		b.uv2.append(Vector2(pts[j].z, float(i)))
		b.col.append(Color(s.uvs[i].x, s.uvs[i].y, var_, 1.0))
	b.idx.append_array([base, base + 1, base + 2])
	if pts.size() == 4:
		b.idx.append_array([base, base + 2, base + 3])


class _Builder extends RefCounted:
	var v: PackedVector3Array = PackedVector3Array()
	var n: PackedVector3Array = PackedVector3Array()
	var t: PackedFloat32Array = PackedFloat32Array()
	var uv: PackedVector2Array = PackedVector2Array()
	var uv2: PackedVector2Array = PackedVector2Array()
	var col: PackedColorArray = PackedColorArray()
	var idx: PackedInt32Array = PackedInt32Array()
	var bones: PackedInt32Array = PackedInt32Array()
	var weights: PackedFloat32Array = PackedFloat32Array()

	func build() -> ArrayMesh:
		var mesh: ArrayMesh = ArrayMesh.new()
		if v.is_empty():
			return mesh
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = n
		arrays[Mesh.ARRAY_TANGENT] = t
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
		arrays[Mesh.ARRAY_COLOR] = col
		arrays[Mesh.ARRAY_INDEX] = idx
		if bones.size() == v.size() * 4 and weights.size() == bones.size():
			arrays[Mesh.ARRAY_BONES] = bones
			arrays[Mesh.ARRAY_WEIGHTS] = weights
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh
