@tool
@icon("res://addons/cinelux_fx/icons/dissolve.svg")
class_name CineluxDissolve3D
extends CineluxEffect3D
## Dissolves, petrifies, or melts any mesh (including skinned/animated characters).
##
## Attach as a child of a MeshInstance3D (or assign `target`).
## Calling dissolve(hit_point) triggers an erosion wavefront spreading across the surface.
## The target mesh and materials are never permanently modified; reset() restores everything 100%.

signal dissolve_started(point: Vector3)
signal petrified
signal shattered(point: Vector3)
signal dissolved
signal restored

enum Style { ASH, PETRIFY, ACID, DUST }
enum State { IDLE, DISSOLVING, PETRIFIED, SHATTERED, DISSOLVED, RESTORING }

const BODY_SHELL: Shader = preload("res://addons/cinelux_fx/shaders/cinelux_body_shell.gdshader")
const FLAKES: Shader = preload("res://addons/cinelux_fx/shaders/cinelux_flakes.gdshader")
const CHUNKS: Shader = preload("res://addons/cinelux_fx/shaders/cinelux_chunks.gdshader")
const REMAINS: Shader = preload("res://addons/cinelux_fx/shaders/cinelux_remains.gdshader")

const MAX_POINTS: int = 8
const FRONT_SCALE: float = 2.4

@export var target: MeshInstance3D:
	set(value):
		target = value
		_rebuild_queued = true

@export var style: Style = Style.ASH:
	set(value):
		style = value
		_palette_dirty = true
		_rebuild_queued = true

@export_group("Spread")
@export_range(0.01, 20.0, 0.01, "or_greater") var spread_speed: float = _default(&"spread_speed", 1.2)
@export_range(0.0, 1.0, 0.01) var irregularity: float = _default(&"irregularity", 0.5)
@export_range(0.01, 1.0, 0.01) var edge_width: float = _default(&"edge_width", 0.12)
@export_range(0.1, 10.0, 0.05) var dissolve_time: float = _default(&"dissolve_time", 1.6)
@export var auto_dissolve: bool = _default(&"auto_dissolve", false)
@export var auto_dissolve_point: Vector3 = _default(&"auto_dissolve_point", Vector3.ZERO)

@export_group("Flakes & Embers")
@export_range(0, 500, 1) var flakes: int = _default(&"flakes", 120):
	set(value):
		flakes = value
		_rebuild_queued = true
@export_range(0.005, 0.5, 0.005) var flake_size: float = _default(&"flake_size", 0.045)
@export_range(0.2, 5.0, 0.1) var flake_lifetime: float = _default(&"flake_lifetime", 1.2)

@export_group("Petrify & Shatter")
## Seconds after full petrification before auto shattering (-1 to disable auto shatter).
@export_range(-1.0, 10.0, 0.05) var shatter_delay: float = _default(&"shatter_delay", 0.45)
@export_range(0, 500, 1) var shards: int = _default(&"shards", 220):
	set(value):
		shards = value
		_rebuild_queued = true
@export_range(0.1, 20.0, 0.1) var shard_force: float = _default(&"shard_force", 4.0)
@export_range(0.5, 10.0, 0.1) var shard_lifetime: float = _default(&"shard_lifetime", 2.8)

@export_group("Remains Pile")
@export var remains_mound: bool = _default(&"remains_mound", true):
	set(value):
		remains_mound = value
		_rebuild_queued = true
@export var ground_from_raycast: bool = _default(&"ground_from_raycast", true)
@export var ground_y: float = _default(&"ground_y", 0.0)

@export_group("Animation")
@export var animation_node: NodePath = NodePath("")

var _state: State = State.IDLE
var _target_hidden: bool = false
var _mesh_saved: Mesh = null
var _surfaces_saved: Array[Material] = []
var _orig_anim_speed: float = 1.0
var _anim_speed_saved: bool = false

var _points: Array[Vector4] = []
var _body_mat: ShaderMaterial
var _flakes_mat: ShaderMaterial
var _shard_mat: ShaderMaterial
var _remains_mat: ShaderMaterial
var _samples: CineluxSamples = CineluxSamples.new()
var _skel: Skeleton3D = null

var _burst_start: float = -1.0
var _burst_point: float = 0.0
var _burst_pos: Vector3 = Vector3.ZERO
var _burst_force: float = 1.0
var _restore_start: float = -1.0
var _restore_span: float = 1.5

var _local_bottom: float = 0.0
var _local_height: float = 1.0
var _local_span: float = 1.0
var _full_time: float = -1.0
var _petrified_emitted: bool = false
var _dissolved_emitted: bool = false
var _restored_emitted: bool = true
var _hold_timer: float = 0.0
var _preview_phase: int = 0
var _preview_hold: float = 0.0


func _ready() -> void:
	super._ready()
	if auto_dissolve and (Engine.is_editor_hint() or autoplay):
		trigger_local(auto_dissolve_point)


func _enter_tree() -> void:
	super._enter_tree()
	# The body and flake layers copy the target's transform just before drawing, after every _process
	# in the frame, so a character moved by a later script does not leave them one frame behind.
	if not RenderingServer.frame_pre_draw.is_connected(_follow_target):
		RenderingServer.frame_pre_draw.connect(_follow_target)


func _exit_tree() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_follow_target):
		RenderingServer.frame_pre_draw.disconnect(_follow_target)
	_restore_target()
	_restore_anim()


func _notification(what: int) -> void:
	if what == NOTIFICATION_EDITOR_PRE_SAVE:
		_restore_target()
		_restore_anim()


func get_state() -> State:
	return _state


func get_target() -> MeshInstance3D:
	if target:
		return target
	var p: Node = get_parent()
	return p as MeshInstance3D if p is MeshInstance3D else null


func _target_mesh() -> Mesh:
	if _target_hidden:
		return _mesh_saved
	var t: MeshInstance3D = get_target()
	return t.mesh if t else null


func get_dissolved_fraction() -> float:
	if _state == State.IDLE:
		return 0.0
	if _state == State.DISSOLVED or _state == State.PETRIFIED or _state == State.SHATTERED:
		return 1.0
	if _points.is_empty() or _samples.is_empty():
		return 0.0
	var speed: float = spread_speed / maxf(_target_scale(), 0.001)
	var count_covered: int = 0
	for p: Vector3 in _samples.points:
		var arr: float = CineluxFront.arrival(p, _points, speed, irregularity, FRONT_SCALE)
		if _time >= arr:
			count_covered += 1
	return float(count_covered) / float(maxi(_samples.size(), 1))


# ---------------------------------------------------------------- controls

func trigger_at(world_point: Vector3) -> void:
	var t: MeshInstance3D = get_target()
	if t == null:
		return
	var lp: Vector3 = t.global_transform.affine_inverse() * world_point if t.is_inside_tree() else world_point
	trigger_local(lp)


func dissolve(world_point: Vector3 = Vector3.INF) -> void:
	if world_point.is_finite():
		trigger_at(world_point)
	else:
		var t: MeshInstance3D = get_target()
		var center: Vector3 = t.global_position if t and t.is_inside_tree() else global_position
		trigger_at(center)


func trigger_local(local_point: Vector3) -> void:
	var t: MeshInstance3D = get_target()
	if t == null or _target_mesh() == null:
		return
	if _points.size() >= MAX_POINTS:
		_points.remove_at(0)
	_points.append(Vector4(local_point.x, local_point.y, local_point.z, _time))
	_state = State.DISSOLVING
	_petrified_emitted = false
	_dissolved_emitted = false
	_restored_emitted = false
	_hold_timer = 0.0
	_running = true
	_level = 1.0
	_hide_target()
	_update_full_time()
	_show_now()
	var wp: Vector3 = t.global_transform * local_point if t.is_inside_tree() else local_point
	dissolve_started.emit(wp)


func dissolve_instant() -> void:
	var t: MeshInstance3D = get_target()
	if t == null or _target_mesh() == null:
		return
	var c: Vector3 = _target_mesh().get_aabb().get_center()
	_points.clear()
	_points.append(Vector4(c.x, c.y, c.z, _time - 100.0))
	_hide_target()
	_update_full_time()
	if style == Style.PETRIFY:
		_state = State.PETRIFIED
	else:
		_state = State.DISSOLVED
	_show_now()


## The target's mesh is hidden at once, so the shell has to draw in this same frame: without a
## zero-time step here it only became visible on the next _process, and a hit that landed after
## this node's _process left the body missing for one frame (seen in every hit of the store
## GIFs, 2026-10-31).
func _show_now() -> void:
	if is_inside_tree() and not Engine.is_editor_hint():
		_process(0.0)


func shatter(world_point: Vector3 = Vector3.INF, force_mult: float = 1.0) -> void:
	var t: MeshInstance3D = get_target()
	if t == null:
		return
	var lp: Vector3
	if world_point.is_finite():
		lp = t.global_transform.affine_inverse() * world_point if t.is_inside_tree() else world_point
	else:
		lp = _mesh_center()
	_burst_start = _time
	_burst_pos = lp
	_burst_force = force_mult
	_state = State.SHATTERED
	if _body_mat:
		set_layer_enabled(_body_mat, false)
	if _flakes_mat:
		set_layer_enabled(_flakes_mat, true)
	if _shard_mat:
		set_layer_enabled(_shard_mat, true)
	var wp: Vector3 = t.global_transform * lp if t.is_inside_tree() else lp
	shattered.emit(wp)


func restore(seconds: float = -1.0) -> void:
	_restore_start = _time
	_restore_span = seconds if seconds > 0.0 else 1.5
	_state = State.RESTORING
	if _body_mat:
		set_layer_enabled(_body_mat, true)


func reset() -> void:
	_points.clear()
	_state = State.IDLE
	_burst_start = -1.0
	_restore_start = -1.0
	_full_time = -1.0
	_petrified_emitted = false
	_dissolved_emitted = false
	_restore_target()
	_restore_anim()
	if _body_mat:
		set_layer_enabled(_body_mat, false)
	if _flakes_mat:
		set_layer_enabled(_flakes_mat, false)
	if _shard_mat:
		set_layer_enabled(_shard_mat, false)
	if _remains_mat:
		set_layer_enabled(_remains_mat, false)


# ---------------------------------------------------------------- target handling

func _hide_target() -> void:
	var t: MeshInstance3D = get_target()
	if t == null or _target_hidden:
		return
	_mesh_saved = t.mesh
	_surfaces_saved.clear()
	for i: int in t.get_surface_override_material_count():
		_surfaces_saved.append(t.get_surface_override_material(i))
	_target_hidden = true
	t.mesh = null
	if _body_mat:
		set_layer_enabled(_body_mat, true)
	if _flakes_mat:
		set_layer_enabled(_flakes_mat, true)
	if _remains_mat and remains_mound:
		set_layer_enabled(_remains_mat, true)


func _restore_target() -> void:
	if not _target_hidden:
		return
	_target_hidden = false
	var t: MeshInstance3D = get_target()
	if t and _mesh_saved:
		t.mesh = _mesh_saved
		var n: int = mini(_surfaces_saved.size(), t.get_surface_override_material_count())
		for i: int in n:
			t.set_surface_override_material(i, _surfaces_saved[i])
	_mesh_saved = null
	_surfaces_saved.clear()


func _save_anim_speed() -> void:
	var an: Node = _anim_node()
	if an and not _anim_speed_saved:
		if an is AnimationPlayer:
			var ap: AnimationPlayer = an as AnimationPlayer
			_orig_anim_speed = ap.speed_scale
		_anim_speed_saved = true


func _restore_anim() -> void:
	if not _anim_speed_saved:
		return
	var an: Node = _anim_node()
	if an:
		if an is AnimationPlayer:
			var ap: AnimationPlayer = an as AnimationPlayer
			ap.speed_scale = _orig_anim_speed
	_anim_speed_saved = false


func _anim_node() -> Node:
	if animation_node.is_empty() or not is_inside_tree():
		return null
	var n: Node = get_node_or_null(animation_node)
	return n


# ---------------------------------------------------------------- layers build

func _build() -> void:
	var t: MeshInstance3D = get_target()
	if t == null or _target_mesh() == null:
		return
	var mesh: Mesh = _target_mesh()
	_skel = _find_skeleton(t)
	var skinned: bool = _skel != null and t.skin != null
	var welded: ArrayMesh = CineluxMeshes.weld_normals(mesh)

	# 1. Body shell (replaces target during erosion)
	_body_mat = make_layer(BODY_SHELL, welded, 0)
	set_layer_own_transform(_body_mat, true)
	_bind_skin(_body_mat, t, skinned)

	# 2. Surface samples for flakes and chunks
	var total_samples: int = count_for(flakes) + count_for(shards)
	_samples = CineluxMeshes.sample_surface(mesh, total_samples, seed_value)

	var n_flk: int = count_for(flakes)
	if n_flk > 0 and not _samples.is_empty():
		var flk_samples: CineluxSamples = _samples.slice(0, n_flk)
		_flakes_mat = make_layer(FLAKES, CineluxMeshes.surface_quads(flk_samples), 2)
		set_layer_own_transform(_flakes_mat, true)
		_bind_skin(_flakes_mat, t, skinned)

	var n_shd: int = count_for(shards)
	if n_shd > 0 and _samples.size() >= n_flk:
		var shd_samples: CineluxSamples = _samples.slice(n_flk, n_flk + n_shd)
		_shard_mat = make_layer(CHUNKS, CineluxMeshes.surface_chunks(shd_samples, seed_value + 109), 3)

	# 3. Remains mound quad
	if remains_mound:
		var qm: QuadMesh = QuadMesh.new()
		qm.size = Vector2.ONE
		qm.subdivide_width = 16
		qm.subdivide_depth = 16
		_remains_mat = make_layer(REMAINS, qm, -1)

	if _target_hidden:
		set_layer_enabled(_body_mat, _state != State.SHATTERED)
		set_layer_enabled(_flakes_mat, _state == State.DISSOLVING)
		set_layer_enabled(_shard_mat, _state == State.SHATTERED)
		set_layer_enabled(_remains_mat, remains_mound)
	else:
		set_layer_enabled(_body_mat, false)
		if _flakes_mat:
			set_layer_enabled(_flakes_mat, false)
		if _shard_mat:
			set_layer_enabled(_shard_mat, false)
		if _remains_mat:
			set_layer_enabled(_remains_mat, false)


func _find_skeleton(t: MeshInstance3D) -> Skeleton3D:
	if t == null or not t.is_inside_tree():
		return null
	if not t.skeleton.is_empty():
		var s: Skeleton3D = t.get_node_or_null(t.skeleton) as Skeleton3D
		if s:
			return s
	return t.get_parent() as Skeleton3D


func _bind_skin(mat: ShaderMaterial, t: MeshInstance3D, skinned: bool) -> void:
	if not skinned or _skel == null:
		return
	var mi: MeshInstance3D = get_layer_node(mat)
	if mi == null:
		return
	if t.is_inside_tree():
		mi.global_transform = t.global_transform
		mi.force_update_transform()
	mi.skin = t.skin
	mi.skeleton = mi.get_path_to(_skel)


# ---------------------------------------------------------------- per-frame tick

func _tick(delta: float) -> void:
	var t: MeshInstance3D = get_target()
	_update_local_bounds(t)
	var ts: float = _target_scale()
	var local_speed: float = spread_speed / maxf(ts, 0.001)

	var pts: PackedVector4Array = PackedVector4Array()
	for i: int in MAX_POINTS:
		pts.append(_points[i] if i < _points.size() else Vector4.ZERO)

	_sync_transforms(t)
	_push_front_data(pts, local_speed)
	_push_body_material(t)
	_push_flakes_material()
	_push_shard_material(ts)
	_push_remains_material(t, ts)

	_update_states(delta)
	_update_anim(delta)
	_update_light(t)
	_preview_cycle(delta)


## Runs just before drawing (RenderingServer.frame_pre_draw) and again inside _tick.
func _follow_target() -> void:
	_sync_transforms(get_target())


func _sync_transforms(t: MeshInstance3D) -> void:
	if t and t.is_inside_tree():
		if _body_mat:
			var mi_b: MeshInstance3D = get_layer_node(_body_mat)
			if mi_b:
				mi_b.global_transform = t.global_transform
				# Hand it to the renderer now: from frame_pre_draw the tree would flush it next frame.
				mi_b.force_update_transform()
		if _flakes_mat:
			var mi_f: MeshInstance3D = get_layer_node(_flakes_mat)
			if mi_f:
				mi_f.global_transform = t.global_transform
				mi_f.force_update_transform()


func _push_front_data(pts: PackedVector4Array, local_speed: float) -> void:
	var all_mats: Array[ShaderMaterial] = [_body_mat, _flakes_mat, _shard_mat, _remains_mat]
	for m: ShaderMaterial in all_mats:
		if m == null:
			continue
		m.set_shader_parameter("cn_points", pts)
		m.set_shader_parameter("cn_point_count", _points.size())
		m.set_shader_parameter("cn_spread_speed", local_speed)
		m.set_shader_parameter("cn_irregularity", irregularity)
		m.set_shader_parameter("cn_front_scale", FRONT_SCALE)
		m.set_shader_parameter("cn_restore_start", _restore_start)
		m.set_shader_parameter("cn_restore_span", _restore_span)
		m.set_shader_parameter("cn_local_bottom", _local_bottom)
		m.set_shader_parameter("cn_local_height", _local_height)
		m.set_shader_parameter("cn_local_span", _local_span)


func _push_body_material(t: MeshInstance3D) -> void:
	if _body_mat == null:
		return
	_body_mat.set_shader_parameter("style", int(style))
	_body_mat.set_shader_parameter("dissolve_time", dissolve_time)
	_body_mat.set_shader_parameter("edge_width", edge_width)

	var bm: BaseMaterial3D = _target_base_material(t)
	if bm:
		_body_mat.set_shader_parameter("base_color", bm.albedo_color)
		_body_mat.set_shader_parameter("base_roughness", bm.roughness)
		if bm.albedo_texture:
			_body_mat.set_shader_parameter("albedo_tex", bm.albedo_texture)
			_body_mat.set_shader_parameter("tex_on", 1)
		else:
			_body_mat.set_shader_parameter("tex_on", 0)
	else:
		_body_mat.set_shader_parameter("base_color", Color.WHITE)
		_body_mat.set_shader_parameter("base_roughness", 0.7)
		_body_mat.set_shader_parameter("tex_on", 0)


func _push_flakes_material() -> void:
	if _flakes_mat == null:
		return
	_flakes_mat.set_shader_parameter("style", int(style))
	_flakes_mat.set_shader_parameter("flake_size", flake_size)
	_flakes_mat.set_shader_parameter("flake_lifetime", flake_lifetime)
	_flakes_mat.set_shader_parameter("flake_speed", 0.9)
	# Flakes peel off once the crust has charred, not the moment the front arrives.
	_flakes_mat.set_shader_parameter("flake_delay", dissolve_time * 0.4 if style == Style.ASH else 0.0)


func _push_shard_material(ts: float) -> void:
	if _shard_mat == null:
		return
	var t: MeshInstance3D = get_target()
	var resolved_ground: float = _resolve_ground(t)
	_shard_mat.set_shader_parameter("burst_start", _burst_start)
	_shard_mat.set_shader_parameter("burst_point", _burst_pos)
	_shard_mat.set_shader_parameter("force", shard_force * _burst_force * maxf(ts, 0.2))
	_shard_mat.set_shader_parameter("gravity", 9.8 * maxf(ts, 0.2))
	_shard_mat.set_shader_parameter("ground_y", resolved_ground)
	_shard_mat.set_shader_parameter("lifetime", shard_lifetime)
	_shard_mat.set_shader_parameter("size", 0.13 * ts)
	_shard_mat.set_shader_parameter("stone_mix", 1.0 if style == Style.PETRIFY else 0.0)

	var bm: BaseMaterial3D = _target_base_material(t)
	if bm:
		_shard_mat.set_shader_parameter("base_color", bm.albedo_color)
		if bm.albedo_texture:
			_shard_mat.set_shader_parameter("albedo_tex", bm.albedo_texture)
			_shard_mat.set_shader_parameter("tex_on", 1)
		else:
			_shard_mat.set_shader_parameter("tex_on", 0)


func _push_remains_material(t: MeshInstance3D, ts: float) -> void:
	if _remains_mat == null:
		return
	var resolved_ground: float = _resolve_ground(t)
	var center: Vector3 = t.global_position if t and t.is_inside_tree() else global_position
	var frac: float = get_dissolved_fraction()
	_remains_mat.set_shader_parameter("style", int(style))
	_remains_mat.set_shader_parameter("grow_progress", frac)
	_remains_mat.set_shader_parameter("mound_radius", _mesh_span() * ts * 0.45)
	_remains_mat.set_shader_parameter("mound_center", Vector3(center.x, resolved_ground, center.z))


func _target_base_material(t: MeshInstance3D) -> BaseMaterial3D:
	if t == null:
		return null
	if t.material_override is BaseMaterial3D:
		return t.material_override as BaseMaterial3D
	if _target_hidden:
		for m_saved: Material in _surfaces_saved:
			if m_saved is BaseMaterial3D:
				return m_saved as BaseMaterial3D
	else:
		for i: int in t.get_surface_override_material_count():
			var m_ov: Material = t.get_surface_override_material(i)
			if m_ov is BaseMaterial3D:
				return m_ov as BaseMaterial3D
	var tm: Mesh = _target_mesh()
	if tm:
		for i: int in tm.get_surface_count():
			var m2: Material = tm.surface_get_material(i)
			if m2 is BaseMaterial3D:
				return m2 as BaseMaterial3D
	return null


func _resolve_ground(t: MeshInstance3D) -> float:
	if not ground_from_raycast or t == null or not t.is_inside_tree():
		return ground_y
	var w: AABB = _world_aabb()
	return ground_below(w.get_center(), w.size.y * 0.5 + 40.0, ground_y)


func _update_states(delta: float) -> void:
	if _state == State.DISSOLVING:
		if _full_time > 0.0 and _time >= _full_time:
			if style == Style.PETRIFY:
				_state = State.PETRIFIED
				if not _petrified_emitted:
					_petrified_emitted = true
					petrified.emit()
			else:
				_state = State.DISSOLVED
				if not _dissolved_emitted:
					_dissolved_emitted = true
					dissolved.emit()
	elif _state == State.PETRIFIED:
		if shatter_delay >= 0.0:
			_hold_timer += delta
			if _hold_timer >= shatter_delay:
				shatter()
	elif _state == State.RESTORING:
		if _restore_start >= 0.0 and _time >= _restore_start + _restore_span:
			reset()
			if not _restored_emitted:
				_restored_emitted = true
				restored.emit()


func _update_anim(_delta: float) -> void:
	var an: Node = _anim_node()
	if an == null:
		return
	_save_anim_speed()
	if an is AnimationPlayer:
		var ap: AnimationPlayer = an as AnimationPlayer
		if _state == State.PETRIFIED or _state == State.SHATTERED:
			ap.speed_scale = 0.0
		elif _state == State.DISSOLVING and style == Style.PETRIFY:
			var frac: float = get_dissolved_fraction()
			ap.speed_scale = _orig_anim_speed * clampf(1.0 - frac * 1.2, 0.0, 1.0)
		elif _state == State.IDLE or _state == State.RESTORING:
			ap.speed_scale = _orig_anim_speed


func _update_light(t: MeshInstance3D) -> void:
	var l: OmniLight3D = get_light()
	if l == null:
		return
	if _state == State.IDLE:
		set_light_level(0.0)
		return
	var act: float = 1.0
	if _state == State.SHATTERED and _burst_start >= 0.0:
		act = exp(-maxf(_time - _burst_start, 0.0) * 4.0) * 0.85
		if style == Style.PETRIFY:
			l.light_color = Color(0.68, 0.78, 0.92)
	elif _state == State.DISSOLVED:
		act = 0.08
	set_light_level(act * effective_amount())
	if t and t.is_inside_tree():
		l.top_level = true
		l.global_position = t.global_transform * _mesh_center()


func _update_local_bounds(t: MeshInstance3D) -> void:
	var m: Mesh = _target_mesh()
	if m == null:
		return
	var ab: AABB = m.get_aabb()
	_local_bottom = ab.position.y
	_local_height = maxf(ab.size.y, 0.001)
	_local_span = maxf(ab.size.length(), 0.001)


func _update_full_time() -> void:
	if _points.is_empty() or _samples.is_empty():
		_full_time = _time + dissolve_time
		return
	var speed: float = spread_speed / maxf(_target_scale(), 0.001)
	var latest: float = -1.0e9
	for p: Vector3 in _samples.points:
		latest = maxf(latest, CineluxFront.arrival(p, _points, speed, irregularity, FRONT_SCALE))
	_full_time = latest + dissolve_time * 0.45


func _mesh_center() -> Vector3:
	var m: Mesh = _target_mesh()
	return m.get_aabb().get_center() if m else Vector3.ZERO


func _mesh_span() -> float:
	var m: Mesh = _target_mesh()
	if m == null:
		return 1.0
	var s: Vector3 = m.get_aabb().size
	return maxf((s.x + s.y + s.z) / 3.0, 0.05)


func _target_scale() -> float:
	var t: MeshInstance3D = get_target()
	if t == null or not t.is_inside_tree():
		return 1.0
	var sc: Vector3 = t.global_basis.get_scale()
	return (sc.x + sc.y + sc.z) / 3.0


func _world_aabb() -> AABB:
	var t: MeshInstance3D = get_target()
	var m: Mesh = _target_mesh()
	if t == null or m == null:
		return AABB(Vector3.ZERO, Vector3.ONE)
	var ab: AABB = m.get_aabb()
	var x: Transform3D = t.global_transform if t.is_inside_tree() else t.transform
	var out: AABB = AABB(x * ab.position, Vector3.ZERO)
	for i: int in 8:
		out = out.expand(x * ab.get_endpoint(i))
	return out


func _preview_cycle(delta: float) -> void:
	if not Engine.is_editor_hint() or not preview_in_editor or not auto_dissolve:
		return
	_preview_hold += delta
	match _preview_phase:
		0:
			reset()
			trigger_local(auto_dissolve_point)
			_preview_phase = 1
			_preview_hold = 0.0
		1:
			if _state == State.SHATTERED:
				_preview_phase = 2
				_preview_hold = 0.0
			elif (_state == State.DISSOLVED or _state == State.PETRIFIED) and _preview_hold >= maxf(preview_interval, 1.0):
				if style == Style.PETRIFY and _state == State.PETRIFIED:
					shatter()
				else:
					restore(1.2)
				_preview_phase = 2
				_preview_hold = 0.0
			elif _preview_hold > 15.0:
				_preview_phase = 0
		2:
			var done: bool = _state == State.IDLE
			if _state == State.SHATTERED:
				done = _preview_hold >= minf(shard_lifetime, 2.0)
			if done or _preview_hold > 20.0:
				_preview_phase = 3
				_preview_hold = 0.0
		_:
			if _preview_hold >= 0.4:
				_preview_phase = 0
