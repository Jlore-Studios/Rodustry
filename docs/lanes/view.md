# Lane: view

See [LANES.md](../LANES.md).

## How drawing works here

- Arc's `Draw`, `Fill` and `Lines` are ported to `src/core/arc/graphics/g2d` and draw into `Core.batch`. A host sets it
  to a `src/view/DrawList`, which takes the place of upstream's `SpriteBatch`: it sorts by layer the same way and leaves a
  list of sprites and quads (its header says how to read one). `DrawList.call` is for a step upstream makes on Gl.
- Positions are doubles, compared with a tolerance. Colors match Java exactly, and so do angles before a sine, since the
  last bit picks the sine table's entry.
- **Proof:** `tools/extract/VectorsView.java` draws upstream's code into a recording batch, from an atlas of regions with
  sizes and no images. `tests/drawn.luau` sets up the same atlas and compares a list with what Java recorded.
- An effect, a drawer or a renderer that draws ports the same way: call it in `VectorsView`, replay it in a spec.
  `Cases.call` there and `tests/drawcases.luau` here do it for static methods.
- A game with no `Vars.renderer` is headless: no effects, shakes or decals. `Effect.listener` hears of them as events, for
  a server to send (M14), and never changes the world. `Vars.renderer` is what drawing reads: `lights`, `bubbles`,
  `animateShields`, `enableEffects`; `tests/drawn.luau`'s `setupRenderer` makes one.
- A lambda the content dump only names has its renderer in `Fx.renderers`, by field, or in its class's `renderers`, by the
  lambda's name (`ContentData.RENDERER_HOLDERS`).

## Done

1. `lane/view-01-g2d`: Draw, Fill, Lines, Batch, TextureRegion, TextureAtlas (partial: no pixmaps, drawables or pack
   file), Camera, Texture (a name and a size), Blending, `Core` (partial: the statics drawing reads), and DrawList.
   Mutants that survive are initial values that every caller sets first, and FloatSeq capacities.

2. `lane/view-02-effects`: every content effect's renderer, `Effect` (creating, rendering, shakes, dust, the listener),
   `entities/effect`, `Drawf`, `Trail`, `Lod`, `LightRenderer`, `InverseKinematics`. Not yet: decals, a sound effect's
   sound, `Drawf` with a font or a shader (`construct`), and three effects (icons, `Fire`'s regions). `DrawList.source` is
   now always the texture, with the part drawn in `uv`.

## Next

1. The sprite manifest, `tools/sprites`. Upstream's `gradlew tools:pack -Pargs=x` makes the packed atlas, generated
   sprites included. Then `TextureAtlas` loads the manifest, and `Block.load` and the drawers' `load` can run.
2. The drawers (`world/draw`) and the parts (`entities/part`).
3. The renderers in `graphics/`, `Pixmap`, sounds and music, then `graphics/g3d`.

## Needs

- `entities`: `Decal`, for `Effect.decal` with a renderer.
- `bullets`: `FireComp`'s regions, for `Fx.fireRemove`.
- `units`: `UnitType.drawSoftShadow`, for `Fx.payloadDriver`'s thrown units, and units themselves (`Fx.spec` has stand-ins).
- `ui`: `Icon` and fonts, for `Fx.unitCapKill`, `Fx.unitEnvKill` and `Drawf.text`.
- `arc`: the rest of `Core`'s statics (`app`, `files`, `assets`, `bundle`), and `arc.scene.style` for
  `TextureAtlas.drawable`.

## Open problems

- If Gradle says a jar on Maven Central can't be found, it remembers that for a day. Remove
  `~/.gradle/caches/modules-2/metadata-*` and run it again.
