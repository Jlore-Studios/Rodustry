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

1. `lane/view-01-g2d`: Draw, Fill, Lines, Batch, TextureRegion, TextureAtlas (partial: no pixmaps or drawables), Camera, Texture (a name and a size), Blending, `Core` (partial: the statics drawing reads), and DrawList.
   Mutants that survive are initial values that every caller sets first, and FloatSeq capacities.

2. `lane/view-02-effects`: every content effect's renderer, `Effect` (creating, rendering, shakes, dust, the listener),
   `entities/effect`, `Drawf`, `Trail`, `Lod`, `LightRenderer`, `InverseKinematics`. Not yet: decals, a sound effect's
   sound, `Drawf` with a font or a shader (`construct`), and three effects (icons, `Fire`'s regions). `DrawList.source` is
   now always the texture, with the part drawn in `uv`.

3. `lane/view-03-sprites`: the sprite manifest, pack files in `TextureAtlas`, `NinePatch`, `Animation`, `ScissorStack`.

4. `lane/view-04-drawers`: the drawers (`world/draw`) and the parts (`entities/part`), `Block`'s own `load`, `icons`
   and drawing, `UnlockableContent.loadIcon`, and `LiquidBlock.drawTiledFrames`. `src/core/gen/ContentRegions.luau` is
   the `@Load` fields that upstream's annotation processor fills. The content dump now says which function each `Interp`
   and part progress is (`"$fn"`), so they draw as Java's do. `DrawerDraws.spec` holds each drawer and part, with random
   fields and as the game's blocks have them, `BlockRegions.spec` every block's regions, icons and
   plan, and `Block.spec` the methods that draw a block itself.

5. `lane/view-05-buildings`: `BuildingComp`'s drawing (all but `drawDisabled`, which needs an icon), `Block.drawShadow`,
   `Drawf.construct`, an item's animated icon, and `Shaders`: a shader is a name and its parameters, for the host to draw
   by. A draw list copies the parameters of one that changes from draw to draw (`capture`), as `apply()` hands them to Gl
   upstream. `BuildingDraws.spec` holds them to Java's over 90 buildings.
   `VectorsView`'s Recorder also lists which draws had a shader (`shaded`).

## The sprites

- `sh tools/sprites/run.sh` runs upstream's sprite generator and packer in `upstream/`, then writes
  `data/upstream/sprites.json` (each sprite's name, file, size, crop and nine patch splits) and
  `src/view/SpriteData.luau`. No image is committed. CI doesn't run it: run it again when the upstream pin moves.
- `require("src/view/Sprites").atlas()` is the atlas for `Core.atlas`. Each sprite is a `Texture` of its own, named as the
  sprite. Upstream's packer crops the empty border of a sprite the same amount on opposite sides, so a crop never
  moves a sprite's middle.
- The scorch marks are drawn at random each time upstream packs, so the manifest has them whole. Mindustry's logo is left
  out.
- Upstream sets the filter of every page to linear as the game loads (its "linear" setting). The manifest has what the
  pack file says, nearest.

## Next

Each block lane draws its own blocks (`load`, `icons`, `drawPlace`, `draw`), as `payloads` and `production` have done.
`BlockRegions.spec` counts the blocks that still wait for that (its `waiting`).

1. `FloorRenderer` and `BlockRenderer`: a floor chunk and a chunk of cached blocks are each a draw list of their own, which
   the frame's list says to draw, so a host bakes or keeps one until it is made anew. A frame buffer is two steps of the
   list. Upstream's `CacheBatch` ignores layers, blending and mix colors, and so should the port's.
   The branch `lane/view-05-environment` waits for them and for `production`'s slice 4, whose floors and walls it took. It
   has a second check on those: `environmentdraws.json`, 22 maps of every floor, overlay and wall. That found
   `RemoveOre` and `RemoveWall` drawing a plan without an alpha wrong.
2. The other renderers in `graphics/`, and `core/Renderer`. A view must not move the simulation's random numbers.
   Upstream's drawing code uses the shared `Mathf.rand` in places (`DrawFlame`, `EffectSpawnerPart`, the ground's dust), so
   the renderer should put a state of its own in it while it draws.
3. `Pixmap` (`arc` waits for it), sounds and music, then `graphics/g3d`.

## Needs

- `production`: slice 4 finished, for the renderers' proof. On its branch, `draws.of("empty")` fails when it runs alone: a
  tiled floor makes its squares as it is first drawn, so replaying some of a map's draws makes others than Java did.
- `entities`: `Decal`, for `Effect.decal` with a renderer.
- `bullets`: `FireComp`'s regions, for `Fx.fireRemove`.
- `units`: `UnitType.drawSoftShadow`, for `Fx.payloadDriver`'s thrown units, and units themselves (`Fx.spec` has stand-ins).
- `ui`: `Icon` and fonts, for `Fx.unitCapKill`, `Fx.unitEnvKill` and `Drawf.text`.
- `arc`: the rest of `Core`'s statics (`app`, `files`, `assets`, `bundle`), and `arc.scene.style` for
  `TextureAtlas.drawable`.

## Open problems

- If Gradle says a jar on Maven Central can't be found, it remembers that for a day. Remove
  `~/.gradle/caches/modules-2/metadata-*` and run it again.
