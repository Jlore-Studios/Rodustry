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

1. `lane/view-01-g2d`: Draw, Fill, Lines, Batch, TextureRegion, TextureAtlas (partial: no drawables), Camera, Texture (a name and a size), Blending, `Core` (partial: the statics drawing reads), and DrawList.
   Mutants that survive are initial values that every caller sets first, and FloatSeq capacities.

2. `lane/view-02-effects`: every content effect's renderer, `Effect` (creating, rendering, shakes, dust, the listener),
   `entities/effect`, `Drawf`, `Trail`, `Lod`, `LightRenderer`, `InverseKinematics`. Not yet: decals, a sound effect's
   sound and `Drawf` with a font. `DrawList.source` is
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

6. `lane/view-06-blocks`: the defense blocks but the turrets, the power blocks and a block under construction draw, and
   `Block.drawPotentialLinks` and `findPlan` work. `WorldDraws.spec` holds them to Java's over ten small worlds: each
   building in one to three random states, placing each block, and a node's links among plans. `EnvironmentMaps.spec` is a
   second check on the floors, walls and overlays, over 22 maps. It found that a draw list couldn't take a smooth colored
   floor's quad, whose corners have no mix color.
   Long lists (a dashed circle is hundreds of lines) are written as their length and every 13th draw (`sampled`).

7. `lane/view-07-pixmaps`: `Pixmap`, `Pixmaps`, `PixmapRegion`, `PixmapIO` (PNGs), `PixmapPacker`, `MultiPacker`,
   `createIcons` of all but the build tower (the defense lane's), and the canvas's drawing. A `Texture` made of a pixmap has its
   pixels in `image`, a new `Pixmap` at each change, and `DrawList.image(i)` is what a draw showed. `Pixmap.spec` replays
   some 1,300 cases, `PixmapPacker.spec` whole pages, and `CreateIcons.spec` every icon the content makes, on made-up
   pixels (`tests/images.luau`): the vectors hold only sizes and CRCs.

8. `lane/view-08-fonts`: `ui/Fonts`, `gen/Icon`, the text the world draws (`Drawf.text`, `drawPlaceText`,
   `WorldLabel.drawAt` and the markers' texts, a unit's item count, why a core can't be placed), a processor's `draw print`,
   and what waited for an icon (the payloads' warnings, a disabled building's mark, two effects). `Fonts.spec` holds all of
   it to Java's, on font files made for the vectors (`tests/gamefonts.luau` loads them). `WorldDraws.spec` now draws the
   target dummies and the thermal generator to their end.

9. `lane/view-09-loading`: `LoadRenderer`, the loading screen, held to Java's step by step on 48 screens
   (`tools/extract/VectorsViewLoading.java`); a removed fire's sprite, so `Fx` is whole; and a mod's sounds and music from
   its files, in `SoundControl` and `ContentParser`. `CreateIcons.spec` and `Fx.spec` excuse nothing any more.
   Upstream's glow there is `arc.fx`'s `BloomFilter`: here it is `Bloom` with that filter's numbers, so a host has one glow
   to do. `Gl.viewport` is new.

10. `lane/view-10-world`: the client's world on Roblox. `WorldView` (`roblox/client/render`) shows what `Renderer.draw()`
   leaves in the list, and `Stage.game()` runs the frame. See "On Roblox" below.
11. `lane/view-11-senses`: what was missing there: lights that light, images in buffers (logic displays), sounds, and the
   menu's background in the interface.
12. `lane/view-12-planets`: the planets on Roblox: the planet dialog's, one behind a map (`Rules.planetBackground`), and the
   loading screen's lines. Stencils cut, and a viewport moves what follows it.
13. `lane/view-13-markers`: what markers show of a logic display and a canvas, held to Java
   (`tools/extract/VectorsViewMarkers.java`, `MarkerPictures.spec`): the port is `world`'s, on `lane/world-10-sweep`. And
   `Core.graphics:readPixels` on Roblox (`Images.read`).
   Upstream never adds a canvas to the world's entities, as it doesn't update, so a marker that points at one shows the
   error region. The port does the same.

14. `lane/view-14-second-reading`: `arc/scene` and `arc/graphics` read again next to their Java, which the `ui` lane and
    this one had ported. What was found and mended, each with a test that fails without it (`tests/core/arc/Reading.spec`,
    by `VectorsViewReading.java`, unless another is named):
    - `TextArea`: in an area lower than one line, the search for the cursor's line never ended, and the frame hung. Java's
      ends too, once its int has wrapped: two billion steps, after which the area shows no line. The port goes there at
      once, and what follows wraps as Java's does. (`tests/widgets.luau` and `VectorsUiWidgets.java`, both `ui`'s, still
      say that upstream searches forever, and keep their areas tall.)
    - `PixmapIO.readPNG`: it inflated all of a PNG's data and refused what is damaged after the image. Java stops at the
      last row, so a small file can't ask for hundreds of megabytes.
    - Floats: `NinePatch.scale` and its totals, which layouts take (`NinePatch.spec`, now to the bit); a light's opacity,
      in `LightRenderer` (its spec), which mends every light at once; a font's scale; an action's duration, scale and
      alpha; an element's scale; a cell's `fill` and a collapser's duration.
    - `PlaneBatch3D.discard` did nothing, and `VertexBatch3D.vertex(array)` forgot the texture coordinates counted so far
      (`graphics/g3d/Batches.spec`, whose numbers are read from the Java and not recorded).
    - `TextureAtlas`: `new(name)` and `isDisposed` were missing, two atlases of one `TextureAtlasData` shared their
      textures, a region removed through an iterator could still be found, and `blankAtlas`'s pixel had no image. (The first and
      the third are read from the Java, not recorded.)
    - What Java refuses, refused: a nil text, a text laid out past its end, a pointer outside 0 to 19, `find(nil)`,
      `isOver(nil, x, y)`. `writePng` says it failed only for an `IOException`. `setGlyph` takes a char from -511, as Java's
      division does. `TextField` is `Disableable` in the class data.

    Read whole on both sides: every module of `arc/scene` (`Action`, `Element`, `Group`, `Scene`, `actions/`, `event/`,
    `style/`, `utils/`, `ui/` and `ui/layout/`). In `arc/graphics`: `Blending`,
    `Camera`, `Color`, `Colors`, `Mesh`, `Pixmap`, `PixmapIO`, `Pixmaps`, `Texture`, `VertexAttribute`, `gl/FrameBuffer`;
    in `g2d` `Animation`, `Batch`, `Bloom`, `CacheBatch`, `Draw`, `Fill`, `Font`, `FontCache`, `GlyphLayout`, `Lines`,
    `NinePatch`, `PixmapPacker`, `PixmapRegion`, `ScissorStack`, `TextureAtlas`, `TextureRegion`; and all of `g3d`. The
    layouts were also run against upstream's own arithmetic compiled as C++ floats: 7,506 layouts of 3,000 random tables,
    none different.

    Seen and left, since nothing calls it so: a nil style takes the scene's where Java fails; `Slider.setSnapToValues`,
    `Lines.stroke` and `Animation`'s negative time keep what they're given; `TextureRegionDrawable.new(nil)` is `new()`;
    a listener that errors leaves pooled events as they were; `PngReader` used again after a failure reads the second file.

15. `lane/view-15-studio`: what the coordinator saw in Roblox Studio and left open.
    - **The map editor** put a label on the screen for each tile. Its floor was images already (`Charts`, `ui`'s), and now
      its buildings are, and the menu's floor and walls (`Sheets`; "The interface" below). Filling a map cost a `require`
      for each tile and 81 neighbors for each wall. Now those are looked up once, a chunk's walls are gathered once for a
      window of them, and floods, undo and redo rest. In Lune, the fill and then its undo, without the drawing
      (`lune run tools/frame/editor 200 500`), in ms:

      | filled with | 200 by 200, before | now | 500 by 500, before | now |
      | --- | --- | --- | --- | --- |
      | sand-floor | 862, 1,013 | 65, 249 | 5,461, 6,193 | 421, 1,283 |
      | deep-water | 891, 1,038 | 76, 270 | 5,668, 6,411 | 596, 1,659 |
      | ore-copper | 111, 975 | 105, 190 | 674, 6,422 | 695, 1,489 |
      | stone-wall | 1,312, 2,427 | 468, 482 | 8,255, 13,366 | 2,867, 3,207 |
      | copper-wall | 1,554, 3,510 | 630, 1,516 | 9,715, 20,271 | 4,239, 9,631 |

    - **The seams between darkened sectors** weren't in the geometry: neighbors share their corners to the bit. Each half-clear
      triangle was two turned labels, whose place and size Roblox rounds to whole pixels. All fills of a frame are now one
      image, in which each pixel is in exactly one triangle (`Fills`).
    - **A launch.** A frame of the game goes on through many of Roblox's (`Breaks`), so what a player waits for is all of
      it. Ground zero's in Lune: 0.3 s to read the map, 0.3 s of filters, 0.45 s to make the first picture, some 0.1 s each for
      the floor's chunks, the minimap and the darkness, and 0.02 to 0.05 s for each of the rest. A planet's mesh that is made
      anew at each save took 1.35 s beside all that. A sector that is generated took far longer, in one piece without a
      rest: number 101, 418 by 418, had one of 35.7 s, which Roblox would have stopped. Now every pass rests at each row
      (`BasicGenerator`, `PlanetGenerator`, `Astar`, `World`, `Pathfinder`, `BlockIndexer`, `BlockRenderer`), and is cheaper:
      `Simplex` looks its permutation up (eight times as fast, for the planets' meshes as well), a path asks for no tile twice, the
      caves are a buffer, and a tile's distance to the sector's edge is worked out once. In the play tool that sector
      takes 14 s where it took 43 and ground zero 2.8 s where it took 3.2, and no launch has a stretch of 0.12 s without a rest.
      The shadows' and the darkness's first picture is a rectangle for each run of tiles, where upstream draws each tile
      (`BlockRenderer.joins`, which only the client sets, since `Renderers.spec` holds each step to Java's).
    - Two tools: `lune run tools/frame/sector <id> [planet] [top]` times a sector's making and its longest stretch without a
      rest, with a profile on request, and `MENU=1 sh tools/play/run.sh tools/play/launch.txt` does so for whole launches
      (`stretches` in `client.luau`).

## On Roblox

- **One call a frame:** `stage:game()` runs `Vars.renderer:update()`, shows its list and puts Roblox's camera where the
  list's was, shake and all. It begins the next list at once, since a world that loads draws into its buffers between
  frames. In a menu it shows nothing. `DemoScene` and `stage:frame()` are for a place without a renderer.
- **What isn't built again:** a chunk of the floor, and a chunk of blocks that don't change by themselves, are lists of
  their own that `FloorRenderer` and `BlockRenderer` keep. Their step names its place (`spot`, `chunk`, `x`, `y`, `layer`).
  - The floor's go to `Floors`, which bakes a chunk a frame into two images, the ground and the walls, since the blocks'
    shadow lies between. If it can't (no memory, no right to read an image), its sprites show one by one.
  - The blocks' have a `SpriteFrame` each, told of a change only when its step is another.
  - Everything else is matched with the frame before, sprite by sprite, so a backend hears only of what differs.
- **Levels:** a sprite is one level over the highest it may touch. What covers the map, or is kept, has room under it, so
  that a flicker under a chunk doesn't move the chunk (`Levels.over`).
- **Buffers** (`Images`): the shadows, the darkness and the fog have a pixel to a tile, so they are one map-wide
  `EditableImage` each, whose rows are written again only where they change. What the team's units see is drawn every sixth
  frame. A buffer as large as the screen (shields, build beams, water) isn't one: what is drawn into it shows as it is
  drawn, as faint as its shader makes it. Any other (logic displays, the menu's shadows) has its shapes and images drawn
  one by one. An image's pixels are read once (`Sources`, which cuts a sprite out of its page and keeps the last page it
  read), which can take a moment: one that comes late is drawn over what came after it. An image that is stretched along
  another axis than its own can't be drawn so, and is off by the shear.
- **Lights** (`Lights`, `LightMap`): the dark is one small image over what is seen, a pixel to a tile, with upstream's
  blending. It is drawn every other frame, and costs up to 3 ms more with every light of `tools/frame` on. A light is a
  round glow, by a formula within 0.04 of `circle-shadow`'s alpha, whatever region it has.
- **The interface** (`Screen`) shares the stage's `images`, for the menu's shadows and the minimap. A kept
  list without a place in the world whose step has a `sheet` and an `area` (the editor's buildings, the menu's floor and
  walls) is baked into images of 240 units a side (`Sheets`): the nearest to the middle first, 10 ms a frame, only what is
  seen, and an old one stays until the new is whole. The menu is 10 objects where it was thousands of labels.
  - `Prints` makes the images, for `Sheets` and `Charts`: they share a room of 20 MB for those that can be edited, and soon
    give way to content that can't be, which costs none of the client's 80 MB.
  - What an image can't show (a sprite that can't be read) stays sprites, cut to the screen. A list's step with a `spot`
    is made whole.
- **Planets** (`Scene`): the steps of `PlanetRenderer` become a `ViewportFrame` with a mesh for each body, under images for
  the atmospheres (`Air`, drawn by upstream's shader's formula) and a list of flat sprites for the lines and texts over
  them (`Flat`: `Eye` puts a point of space on the screen, and what a body hides isn't drawn).
  - A body's `EditableMesh`es (`Globe`) are made once, 250 tiles before a frame gets to go by, so serpulo's 7,292 tiles take
    some 40 frames to show. Upstream's light is worked out for each tile, 1,500 a frame, and only while the light or the
    camera moves: the viewport itself lights nothing.
  - The planet dialog on serpulo costs 1.2 to 1.6 ms a frame to draw and 2.4 to 2.8 ms to show, in Lune, once its meshes are
    there: 8 meshes with 41,129 triangles.
  - Behind a map (`Background`) the scene stands under the floor in place of the buffer's picture. It works until it is as
    the buffer would have it, and then costs nothing.
  - The sky is six images of 1024 by 1024 (`cubemaps/stars`, in `Pictures`), so `tools/upload` sends 58 images, not 52.
  - The sectors' fills are one image of at most 512 pixels a side (`Fills`), made again only when they change. A pixel of it
    is two or more of the screen's on a larger planet, and it lies under the other lines.
- **Stencils** cut to the box around their mask, whatever its shape. The loading screen's bars have slanted ends, which come
  out straight.
- **Sounds:** `src/view/SoundEngine` sets the functions of `arc/audio/Soloud`: voices, buses, fades, limits and
  priorities. `roblox/client/audio/Speakers` plays each voice on a `Sound`. `SoundPack` says which sounds there are.
  - Upstream's may not be shipped (LICENSES.md), so the pack is empty and the game silent. Whoever owns the place uploads
    sounds and names them in `init.client.luau`. A sound's file, as the game loads it, is a reference: the asset and its
    length.
  - The limits (`maxConcurrent`, groups, priorities, `minConcurrentInterrupt`) are as `AudioSource.java` words them. The
    native code that decides them isn't in the fetched trees.
  - The lowpass that muffles a paused game is an equalizer's three bands. An echo is an echo. The other filters aren't heard:
    only a mod would use them.
- **The bill,** by `lune run tools/frame 60`: 60 units a side fighting before a base of some 300 buildings, at 1920 by
  1080, in Lune, so without native code, and without Roblox's own cost of a part:

  | | `Renderer.draw` | showing it | parts on screen | moved a frame |
  | --- | --- | --- | --- | --- |
  | the first frame | 7.2 ms | 5.9 ms | 1,329 | 1,328 |
  | standing still | 4.5 ms | 2.5 ms | 1,332 | 0 |
  | the game runs | 6.2 ms | 3.7 ms | 3,438 at the end | 1,787 |
  | the camera moves too | 7.1 ms | 4.4 ms | 1,151 at the end | 2,214 |

  Without the baked floor the first frame has 7,898 parts and takes 19.7 ms to show. A baked chunk is 3.7 MB, and twice
  that with walls: `WorldView` keeps 24. Most of a fight's parts are the segments of the effects' rings.
- **What isn't as upstream has it:** shaders' waves and stripes, additive blending, weather's moving noise, and any glow
  (`Bloom`). An atmosphere lies over a moon that is before it. The headers of `SpriteFrame` and `Scene` list them.
- **Specs:** `tests/roblox/WorldView.spec` runs all of it on a game (`busyworld.luau`), with images that hold their pixels
  (`pixels.luau`). `KeptFrames`, `Images` and `Floors` hold each piece. `Scene`, `Globe`, `Air`, `Flat` and
  `Eye`, `Sheets` and `Fills` have theirs. With `glsl.luau` they
  say upstream's shaders again line by line, and hold the air's and the light's colors to that.
- Not run in Roblox itself: nobody here can. The images need uploading by someone who owns the place (`Assets.add`).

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

## Fonts

- Upstream's font files aren't shipped, so a host makes the fonts: it sets `Fonts.generator`, which takes a file's name and
  a parameter (the size, the border, the shadow). `src/view/HostFonts.luau` makes one from what a host measures of its own
  font, and says in its header how a host then draws the text: each quad on a font's page is a character or an icon, and
  `HostFonts.find` says which.
- `Fonts.generator = ...`, then `loadDefaultFont`, `loadFonts`, `Core.assets:finishLoading()`,
  `mergeFontAtlas(Core.atlas)`, `loadContentIcons` and `Icon.load`, in upstream's order. A server calls
  `loadContentIconsHeadless` instead.
- "On the logo's page" is a texture whose `page` is "ui": the manifest marks the sprites under `ui/`.
- **One Fonts.** The `ui` lane wrote its own at the same time (`lane/ui-10-styles` to `lane/ui-11-displays`, which this
  slice contains). This one stays, and so does ui's list of icons, `Iconc.ICONS`, with `Iconc.NAMES` in the font's order.
  What a caller of ui's changes:

  | ui's | now |
  | --- | --- |
  | `Fonts.loader(name, file, parameters)`, called at once | `Fonts.generator(file, parameter)`, called as `Core.assets` loads |
  | `loadFonts()`, then `loadDefaultFont()`, either alone | `loadDefaultFont()` first: it gives `Core.assets` the loader |
  | the fonts are set when those return | they are set by `Core.assets:finishLoading()` or its updates |
  | `parameters.fallback`, names of fonts | functions that return the fonts |
  | absent parameters | every field is there, with FreeType's defaults |
  | `Fonts.unicodeIcons`, `stringIcons`, `largeIcons`, `unicodeToNameField` | private, as upstream's: ask `getUnicode`, `getUnicodeStr`, `unicodeToName`; `Fonts.clearIcons()` empties them |
  | `mergeFontAtlas` errors | it works, and does nothing for a font whose page can't `pack` |

  `Icon` and `Styles` are used as they were. `Icon.unload()` is new, for tests.

## Next

`arc/graphics`, `graphics/` but for the classes below, `content/Fx`, `entities/effect`, `entities/part`, `world/draw` and
`audio/` are done. Left:

1. What waited for drawing in other folders is done, or changed on a branch of its owner's: the logic and message blocks'
   texts, `Tile`, `EditorRenderer`, a schematic's picture and `Renderer`'s minimap. All of it is in `train/1223-1700`.
2. Pixels read back: `Images.read` gives what a frame has drawn into a buffer. `lane/production-09-ends` has what asks for
   it (`ScreenUtils`). Roblox's images have 1024 pixels to a side, so a map of more than 128 tiles has no screenshot, and
   the game says so in its error dialog. A map's floor and blocks, which are kept lists, aren't drawn into a buffer yet.
3. The glow (`Bloom`) of effects, planets and the loading screen: Roblox has none for a part of a frame.
4. On Roblox, only Studio can show, since Roblox's docs don't say:
   - that an image drawn into another turns clockwise in degrees;
   - that a sound around a fixed listener pans, and which tones an equalizer's bands hold;
   - how the images of `Sheets` and `Fills` look at every zoom, and how long a launch and the editor's opening now take;
   - that a planet's triangles face outward, that its vertex colors show unlit in a viewport, that a viewport shows in a
     `SurfaceGui`, and which way the sky's sides turn.

`ParticleRenderer`'s "points" have no host: nothing upstream uses them.

## For the renderers

- A chunk of floor, or of cached blocks, can be a draw list of its own, which a `CALL` step of the frame's list draws, so a
  host bakes it and keeps it until it is made anew. A frame buffer's begin, end, clear and blit can be such steps too.
- Upstream's `CacheBatch` ignores layers, blending and mix colors. The floor's batch grows each sprite by 0.04 where
  `growSprites` is set.
- `DrawList` only notes a matrix that is set. `Draw.proj(x, y, w, h)` sets it, so a port writes that for upstream's
  `Draw.proj().setOrtho(x, y, w, h)`, which changes the matrix in place.
- A view must not move the simulation's random numbers. Upstream's drawing uses the shared `Mathf.rand` in places
  (`DrawFlame`, `EffectSpawnerPart`, the ground's dust), so the renderer should put a state of its own in it while it draws.
- To hold a renderer to Java's: put a `Recorder` in its `batch` field, as `VectorsView.renderer` makes one without its
  constructor.

## Needs

- `ui`: `docs/lanes/ui.md` still names `host/Silence` and `SpriteFrame`'s `culled`. Both are gone: `HostApplication` has a
  sound engine, the `Launcher` loads the sounds and the music where upstream does, and `SpriteFrame` cuts by itself.

## Open problems

- If Gradle says a jar on Maven Central can't be found, it remembers that for a day. Remove
  `~/.gradle/caches/modules-2/metadata-*` and run it again.
