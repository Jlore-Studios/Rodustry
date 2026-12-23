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

## Done

1. `lane/view-01-g2d`: Draw, Fill, Lines, Batch, TextureRegion, TextureAtlas (partial: no pixmaps, drawables or pack
   file), Camera, Texture (a name and a size), Blending, `Core` (partial: the statics drawing reads), and DrawList.
   Mutants that survive are initial values that every caller sets first, and FloatSeq capacities.

## Next

1. Effects: `Fx`'s renderers, `Effect.render`, `entities/effect`, `Drawf`, `Trail`.
2. The sprite manifest, `tools/sprites`. Upstream's `gradlew tools:pack -Pargs=x` makes the packed atlas, generated
   sprites included. Then `TextureAtlas` loads the manifest, and `Block.load` and the drawers' `load` can run.
3. The drawers (`world/draw`) and the parts (`entities/part`).
4. The renderers in `graphics/`, `Pixmap`, sounds and music, then `graphics/g3d`.

## Needs

- `entities`: `EffectState`, for `Effect.at`, `create` and `add`.
- `arc`: the rest of `Core`'s statics (`app`, `files`, `assets`, `bundle`), and `arc.scene.style` for
  `TextureAtlas.drawable`.

## Open problems

- If Gradle says a jar on Maven Central can't be found, it remembers that for a day. Remove
  `~/.gradle/caches/modules-2/metadata-*` and run it again.
