# Free Dissolve Shader VFX for Godot 4 (from CINELUX)

![Free Dissolve Shader for Godot 4](media/lite_first_640x360.gif)

*Part of the [Free Godot 4 VFX](https://github.com/kai777123/godot-4-free-vfx) collection, MIT licensed.*
This is the free sample of **Death, Dissolve & Petrify VFX for Godot 4**:
https://gennai.itch.io/death-dissolve-petrify-vfx-godot-4?utm_source=github&utm_medium=readme&utm_campaign=dissolve

A 3D dissolve shader for Godot 4.4+: any `MeshInstance3D` (skinned or not) erodes from a hit
point behind a glowing crack front, then `reset()` brings it back 100%. One node,
`CineluxDissolve3D`, three edge-colour presets, one demo scene, free.

(In code the pack goes by CINELUX: the classes start with `Cinelux` and the folder is
`addons/cinelux_fx`.)

- Godot **4.4 or newer**, tested on **4.4.1 and 4.7.2**: import, editor open, editor preset
  load (all three presets) and the demo running, 0 errors and 0 warnings.
- **Forward+, Mobile and Compatibility.**
- No textures required, no imported meshes, no `GPUParticles`.
- No autoloads, no project settings, no input actions, no audio.

## Install

1. Copy `addons/cinelux_fx` into your own project (keep the folder name).
2. There's no plugin to enable. `CineluxDissolve3D` is a `class_name` and shows up in
   **Add Node** straight away.
3. Open this folder in Godot and run `demo/lite_demo_dissolve.tscn` to try it: Space dissolves
   the mannequin, press Space again once it is gone to bring it back, N changes the edge colour,
   H shows the help.

## Use it

Attach `CineluxDissolve3D` as a child of the `MeshInstance3D` you want to dissolve (or assign
`target`), then:

```gdscript
var fx := $MeshInstance3D/CineluxDissolve3D
fx.dissolve(hit_point)       # starts the erosion front at a world point
fx.dissolved.connect(func() -> void: print("gone"))
fx.reset()                   # brings the mesh back instantly, no transition
fx.restore(1.2)              # brings it back over 1.2 seconds instead
```

Or instance a preset in one line: `Cinelux.spawn(self, "dissolve_lite_cinder", $Mesh.global_position)`.

Properties used here: `style` (always `ASH` in this free pack), `spread_speed`, `irregularity`,
`edge_width`, `dissolve_time`, `palette`, plus the ones every effect has (`amount`, `time_scale`,
`fade_time`, `random_seed`, `quality`, `use_global_wind` / `wind`, the light group). Signals:
`dissolve_started`, `dissolved`, `restored`.

Three presets ship here, all `Style.ASH`, no flakes and no remains pile: `dissolve_lite_cinder`
(the default orange ember edge), `dissolve_lite_void` (a wider, more jagged magenta edge) and
`dissolve_lite_wraith` (a thin, smooth cyan edge).

## Known limitations

- This free pack ships the `ASH` style only; no flakes peel off and no ash pile is left behind
  (that is the full pack's `CineluxDissolve3D`, with `PETRIFY` / `ACID` / `DUST` styles too).
- Godot 4.4.1 on Direct3D 12 prints one engine notice at start ("PSO caching is not implemented
  yet in the Direct3D 12 driver"). It comes from the engine, not from the pack.

## What the Full version adds

[Death, Dissolve & Petrify VFX for Godot 4](https://gennai.itch.io/death-dissolve-petrify-vfx-godot-4?utm_source=github&utm_medium=readme&utm_campaign=dissolve)
is the full pack this comes from. On top of the one node and three presets here it has 7 more 3D
nodes and 2 2D nodes, 45 presets (against 3 here) and 6 palettes, a 3D showcase, a 2D showcase, a
playground and a benchmark scene, plus an addon-only zip and a browser demo on the store page:

- `CineluxDissolve3D` itself, the other three styles: `PETRIFY` (crack → physical chunk
  shatter), `ACID` (bubbling melt and slump) and `DUST` (crumbling sand drift), plus the ash
  flakes, shatter shards and smouldering remains pile this free pack leaves out.
- `CineluxShatterBurst3D`: one-shot physical shatter burst of stone, charred bone, crystal or
  slag chunks that bounce on the floor.
- `CineluxSoulRelease3D`: a translucent ghost of the target's own mesh lifts off the body,
  stands up if it was lying, floats up and erodes into drifting motes.
- `CineluxRemainsPile3D`: a persistent mound of ash or rubble left on the ground.
- `CineluxDeathSlash3D`: a one-shot crescent execution slash with an afterglow ribbon.
- `CineluxDoomMark3D`: a looping rotating rune ring and rising curse mist.
- `CineluxMiasmaCloud3D`: a looping volumetric plague mist / cinder swirl / void fog.
- `CineluxDeathBolt3D`: a projectile that flies and bursts, and can duck-type trigger a target's
  own `CineluxDissolve3D` on impact.
- `CineluxDissolve2D` and `CineluxSoulBurst2D`: the same ash / petrify / acid dissolve and a
  2D defeat burst for `Sprite2D` / `AnimatedSprite2D`, with a pixel-art mode.

To upgrade, copy its `addons/cinelux_fx/` over this one; every property this free pack has
exists in the full pack with the same default, at the same file path, with the same `.uid`.

## Rating

If this is useful to you, a rating on its itch page helps other Godot users find it:
https://gennai.itch.io/free-dissolve-shader-godot-4?utm_source=github&utm_medium=readme&utm_campaign=dissolve

## Support

If something breaks or you have a question, leave a comment on its itch page and I will answer.

## Tested

Godot 4.4.1 and 4.7.2, each on Forward+, Mobile and Compatibility. Importing the project and running the demo gave no errors and no warnings.


## Guides

- [Dissolve to ash in Godot 4](https://kai777123.github.io/gennai-vfx/vfx/dissolve-to-ash-godot-4.html): with a demo that runs in the page.
- [Why effects look different in Godot 4's Compatibility renderer and Web exports](https://kai777123.github.io/gennai-vfx/compatibility-renderer-vfx-godot-4.html): this sample runs on Forward+, Mobile and Compatibility, and this page shows what changes between them and why.
- All guides and the full list of packs: [kai777123.github.io/gennai-vfx](https://kai777123.github.io/gennai-vfx/)

## License

MIT, like everything in this repository: see [LICENSE](LICENSE). Use it in commercial or non-commercial projects, change it, ship it. `CREDITS.txt` lists where everything came from.
