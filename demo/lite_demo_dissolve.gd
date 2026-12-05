extends Node3D
## CINELUX Lite demo: the free pack's one node (CineluxDissolve3D) and its three edge-colour
## presets, on a plain mannequin. Space dissolves it from a hit point with a glowing edge; press
## Space again once it is gone to bring it back (reset() restores it 100%). N switches the edge
## colour and pattern (cinder / void / wraith). The mannequin loops dissolve/restore by itself so
## the scene never sits still.
## Command line (after --): --autotest, --noui.
##
## Self-contained on purpose: the Lite zip carries this file and the kit, not the demo's other
## scripts, so it names nothing that only the full pack has.

const P3: String = "res://addons/cinelux_fx/presets/3d/"
## The full pack's store page (the Lite band and its button point here).
const FULL_URL: String = "https://gennai.itch.io/death-dissolve-petrify-vfx-godot-4"
const PRESETS: PackedStringArray = ["dissolve_lite_cinder", "dissolve_lite_void", "dissolve_lite_wraith"]
const NAMES: PackedStringArray = ["cinder", "void", "wraith"]
## Seconds between the automatic dissolve/restore toggles (a toggle mid-animation is a no-op).
const LOOP_EVERY: float = 2.6

var stage: CineluxDemoStage
var lite: CineluxDemoLite
var timers: CineluxDemoTimers
var target: MeshInstance3D
var fx: CineluxDissolve3D
var _preset: int = 0
var _next_toggle: float = 1.4


func _ready() -> void:
	stage = CineluxDemoStage.new()
	stage.look = CineluxDemoStage.LOOK_STUDIO
	add_child(stage)
	target = stage.mannequin(Vector3.ZERO)
	stage.eye_camera(Vector3(0.0, 0.95, 0.0), 3.6, 18.0, 42.0, 1.35)
	_spawn_fx()
	lite = CineluxDemoLite.new()
	lite.url = FULL_URL
	lite.help_heading = "Free dissolve shader  -  one node, three edge colours"
	lite.add_action("Dissolve", "Space", KEY_SPACE, _toggle,
		"Space: dissolve the mannequin from the hit point, press again once it is gone to bring it back")
	lite.add_cycle("Edge", "N", KEY_N, NAMES, _on_preset, "Edge: switch the glow colour and pattern")
	lite.autotest_steps = [_toggle, func() -> void: lite.step_cycle("Edge")]
	lite.autotest_every = LOOP_EVERY
	timers = lite.make_timers()
	add_child(lite)
	lite.start()
	lite.info("Free: dissolve shader", "A glowing erosion front eats the mesh away, then reset() brings it back 100%.",
		"fx.dissolve(hit_point)   # CineluxDissolve3D")


func _process(delta: float) -> void:
	if lite == null or lite.is_paused() or lite.autotest:
		return
	_next_toggle -= delta
	if _next_toggle <= 0.0:
		_next_toggle = LOOP_EVERY
		_toggle()


func _spawn_fx() -> void:
	var scene: PackedScene = load(P3 + PRESETS[_preset] + ".tscn") as PackedScene
	fx = scene.instantiate() as CineluxDissolve3D
	fx.autoplay = false
	target.add_child(fx)


func _toggle() -> void:
	if fx == null:
		return
	var state: int = fx.get_state()
	if state == CineluxDissolve3D.State.IDLE:
		fx.dissolve(target.global_position + Vector3(0.0, 1.0, 0.0))
	elif state == CineluxDissolve3D.State.DISSOLVED:
		fx.restore(1.2)


func _on_preset(i: int) -> void:
	_preset = i
	if fx:
		fx.reset()
		fx.queue_free()
	_spawn_fx()
