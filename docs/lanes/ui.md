# Lane: ui

See [LANES.md](../LANES.md).

## Decisions

- **Scenes, not view-models.** Upstream's screens are written against Arc's `scene` library, and so are 86 files that
  aren't screens (stats, block settings, filter options, objectives, abilities). So the library itself is ported, to
  `src/core/arc/scene`, and each dialog and fragment is translated line by line onto it. Java builds the same dialogs
  headless, so whole trees are held to upstream's: every element's class, place, size, text and what a click does. The
  Roblox layer shows the tree. `WaveGraph`, `GridImage` and `MapView` came before the library, and stand in for an
  `Element` until they are made ones.
- **Who has what in `scene`.** The `arc` lane ported the core, the events, the actions, the drawables and `ui/layout`
  (`lane/arc-06` to `lane/arc-08`). This lane has `ui` itself (the widgets) and `utils/Elem` and `Selection`. Both lanes
  had started the core; arc's went in, and `lane/ui-06-scene` is dead: don't merge it.
- **Names in `scene`** are arc's: see its notes. A field that shares a method's name takes `Field`. A class made in place
  (`new Element(){ ... }`) is an instance with its own functions. A `Runnable`, a `Cons` and their kind are functions.
- **Text.** Roblox draws text with its own fonts, so a `Font` here will be widths a host measured, not a bitmap.
- **Two halves of `scene/ui`.** The widgets without text came first (slice 6). Those with text wait for arc's `Font`,
  `FontCache` and `GlyphLayout`.
- **A class says who it is once.** `Class.define` describes a class that `src/core/java/ClassData.luau` doesn't have. For
  one it has (`Button`, `ScrollPane`, `Dialog`, `Label`, ...) the call errors, but only if something asked for the class
  first, so a spec run alone can miss it.
- **A local ignore rule can hide vectors.** A pattern `upstream` in `.git/info/exclude` also matches `data/upstream`.
  Write `/upstream`, and look for the vectors in `git status`.
- **Vectors.** `tools/extract/VectorsUi.java` holds the lane's. Run it alone with
  `RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUi.java` (about 10 seconds). `inGame` boots a
  headless game with content. Upstream's scene elements run there too, given a scene, styles and an empty font: see
  `waveGraph()`.
- **Remotes.** Nothing stands in for the generated `Call` yet. Code that sends errors "not yet ported (Call.x)".

## Done

- Slice 1, `lane/ui-01-layout-dsl`: `ui/layout` (the tech tree's layouts), `ui/builder` but for `UiTreeBuilder`,
  `UiStyleLookup` and `UiHotReload`, `PlaceMode`, and `Character.isWhitespace`.
  - Mutants of `BranchTreeLayout` that survive are equivalent: an `f32` around a halving that is rounded again, or around
    a sum added to a leaf's zero mode; the `and` that also threads a leaf whose thread is nil, which 2,000 random trees
    don't tell apart; and the first level's starting size, which is always written over.

- Slice 2, `lane/ui-02-placement`: `input/Placement`, and `editor/WaveGraph` as the first view-model: `layout()` returns
  what upstream's `draw` draws, held to upstream's own graph drawn into a recording batch.
  - A block's `changePlacementPath` and `handlePlacementLine` can now call `Placement` (they error "not yet ported
    (Placement)"): `ItemBridge`, `DirectionBridge`, `Conveyor`, `Duct`, `Conduit`, `BeamNode`, `PowerNode`,
    `LightBlock`. Their lanes wire them. `tests/core/input/Placement.spec.luau` has each call.
  - The wave graph's spec adds a stand-in 70th unit until `BuildTurret` (`defense`) makes `turret-unit-build-tower`.
  - Mutants that survive are equivalent: larger scratch arrays and `infCost`, a cost every path has, swaps of equal ends,
    the graph's first values, what lies off its box, and an `f32` whose loss is under the drawing tolerance.

- Slice 3, `lane/ui-03-renderer`: the Roblox layer's base.
  - `client/render`: `SpriteFrame` shows a `src/view/DrawList` through a `Backend` and tells it only what changed.
    `Levels` turns the drawing order into heights, `Shapes` quads into rectangles and wedges. `PartBackend` is the
    backend of flat parts, `CameraRig` the camera, `ChunkGrid` and `FloorBaker` the baked floor. `Assets` gives a
    sprite's image by its name in the manifest (`view`'s `tools/sprites`, not there yet).
  - `client/Stage` ties them to `Core.batch`, `Core.camera` and `Core.atlas`. `DemoScene` draws shapes until `view` has
    the world's renderer: then delete it and draw that.
  - `server/Runner` (60 ticks a second on Heartbeat, 5 at most to catch up), `shared/Remotes` and both `Link`s (intents
    limited per player, snapshots in pieces an unreliable event can carry), `server/TextFilter` (text that can't be
    filtered is hidden).
  - `tests/roblox/host.luau` runs a module of `roblox/` under Lune with real datatypes and Instances. A class or
    property Roblox lacks is an error there. Use it for the screens too.
  - Mutants that survive are equivalent (first values, ties, a comparison's equal case) or a limit's exact number.

- Slice 4, `lane/ui-04-editor`: the map editor's core. `OperationStack`, `DrawOperation`, `EditorTile`, `EditorTool`,
  `MapEditor`, `EditorRenderer`, and the packed `TileOp` and `TileOpData` that upstream generates (`src/core/gen`).
  - `MapEditor` lacks what needs `MapIO`, `Map` and
    pixmaps: `beginEdit(map)`, `beginEdit(pixmap)`, `createMap` and `load`'s callers.
  - `EditorRenderer` keeps a chunk as a list of sprites, which takes `EditorSpriteCache`'s place. Its `draw` waits for
    the world's renderer (`view`).
  - With no `Vars.renderer`, a tile's change to the renderer is skipped on a headless game and errors elsewhere.
  - Writes in upstream that tell the renderer now do: `Tile.recache`, `recacheWall`, `setFloor`, `Building.recache`.
  - `tests/editing.luau` is a game to edit in, for the editor's specs. The recorder drives upstream's editor with the same
    strokes, and both hash the whole map after each.
  - `RODUSTRY_EDITOR_DUMP=<file>` makes the recorder write the maps' text, to find what a differing hash hides.

- Slice 5, `lane/ui-05-mapview`: the map editor's `MapView` (clicks, drags, keys, scrolling, gestures and what it
  draws), `GridImage`, `Binding`, and `EditorTool` on real `KeyCode`s. `WaveGraph` scales by `Scl`.
  - `Vars.mobile` and `Vars.android` are false until a host sets them, before the content loads.
  - Mutants that survive are equivalent: an `f32` of what a caller already rounded, and first values.

- Slice 6, `lane/ui-07-widgets`: Arc's widgets without text: `Image`, `ColorImage`, `Button`, `ButtonGroup`, `ImageButton`,
  `ProgressBar`, `Slider`, `ScrollPane`, `Touchpad`, `TreeElement`, `Tooltip` and `Selection`, and what `Table` and `Cell`
  make of them.
  - `tools/extract/VectorsUiWidgets.java` runs random calls, touches, frames and drawing on upstream's widgets, and
    `tests/core/arc/scene/Widgets.spec.luau` runs the same on the port's, and compares every object after each step.
    `RODUSTRY_SCRIPTS=400` makes a longer search. Its header has the format.
  - A tooltip is shown and forgotten through `Timer`, so a host must run `Timer`'s thread (`arc`'s notes).
  - Quirks of upstream's that are kept: a `ScrollPaneStyle`'s copy leaves out `corner`, a `TreeStyle`'s copy has only
    `plus`, `minus` and `selection`, and `TreeElement.findExpandedObjects` always answers false.
  - Mutants that survive (of some 70 per file) change nothing anyone can see: an `f32` of what is a float already, or
    before a `round`; `<` for `<=` between random floats; first values that a constructor or a first layout sets again;
    `opaque` in a type's description; `Pools.free`; a `Seq`'s capacity; `remove(x, true)` for `false` where nothing else
    equals `x`; `Selection.changed`, which is empty; and in `Tooltip` a `pack` of what is packed and `showTooltip = nil`
    where the task that reads it is cancelled.

- Slice 7, `lane/ui-08-elements`: what `mindustry/ui` has without text: `BorderImage`, `WarningBar`, `ReqImage`,
  `MultiReqImage`, `Displayable` and `IntFormat`. `GridImage` and `MapView` are `Element`s now. And `gen/Tex`.
  - `Tex.pane` and the rest are nil until `Tex.load()`, which finds them in `Core.atlas`, as upstream's do. A module may
    hold `Tex` before that, but not `Tex.pane`. `lune run tools/ui-data generate` writes it from upstream's sprites.
  - `TextureAtlas.drawable(name)`, `getDrawable` and `getDrawables` are ported: `Core.atlas:drawable("pane")`.
  - `VectorsUi.java`'s `elements()` writes `ui-elements.json`, and `Elements.spec.luau` runs it. What `Lines` and `Fill`
    draw is compared with a tolerance (`tests/drawn.luau`).
  - `IntFormat` throws what Java's bundle does when its string wants more values than it's given.

- Slice 8, `lane/ui-09-text`: Arc's widgets with text: `Label`, `TextButton`, `CheckBox`, `TextField`, `TextArea`,
  `Dialog` and `utils/Elem`, and what `Table`, `Cell`, `Scene`, `ButtonGroup` and `ScrollPane` waited for. All of Arc's
  scene library is ported.
  - Text is as wide as a `Font` says, and a host makes the fonts: what Roblox's fonts measure, as a `Font.FontData`.
  - A `Label`'s text is a string. A char is a number (arc's fonts' rule): `field:typed(98, run)`, and a listener, a filter
    and a validator are functions: `(field, char)`, `(field, char)` and `(text)`.
  - An overload that takes a function is renamed, as elsewhere: `Label.setTextProv`, `Label.setEllipsisBool`,
    `Table.fieldFilter`, `Table.labelWrapString`. Each file's header lists its own.
  - `Character.isLetterOrDigit` holds for what Java 21's does.
  - The same recorder as slice 6's writes `widgets-text.json`, with fonts it makes up, and `Text.spec.luau` runs it. Both
    specs' runner is `tests/widgets.luau`.
  - Quirks of upstream's that are kept: a `TextFieldStyle`'s copy leaves out `invalidBackground`, and a
    `TextButtonStyle`'s copy writes `checkedOverFontColor` into `checkedFontColor`. A `TextArea` too low for a line
    searches for its cursor's line forever, so give one room for a line.
  - A script's number is the last thing in its record. The ones past the first 72 were picked: some from a search of 400
    that found mutants the 72 miss, and from 1000 on aimed ones (a dialog dragged and resized, an area of two lines typed
    in). An aimed script stops where upstream itself fails.
  - Mutants that survive are of slice 6's kinds, and: `Dialog`'s clamp to the scene's top, which upstream never drags;
    `TextButtonStyle.construct` in `CheckBoxStyle`, which only sets what is nil; a second `floor` of a whole number;
    and in `TextField`, a new password character, which upstream too shows only for what is typed after it.

- Slice 9, `lane/ui-10-styles`: `mindustry/ui/Fonts` and `Styles`, and the generated `gen/Icon`.
  - A host sets `Fonts.loader` before `Fonts.loadDefaultFont()` and `Fonts.loadFonts()`: `(name, file, parameters) -> Font`.
    `Fonts.luau`'s header lists the parameters. Then `Tex.load()`, `Icon.load()`, `Styles.load()` and `Tex.loadStyles()`,
    in that order.
  - `Icon.power` is a drawable of the icon font and `Icon.powerSmall` one of the text's. `Iconc.power` is the character's
    code, a number, and so is a content's: `Iconc.blockRouter`. `tools/logic-data.luau` (the `logic` lane's) writes `Iconc`
    from `icons.properties` too now. `Iconc.codes` is as it was.
  - `UnlockableContent.emoji()`, `emojiChar()` and `hasEmoji()`, and `UI.formatIcons`, ask `Fonts`. They answer as before
    until something loads the content's icons. A server has to call `Fonts.loadContentIconsHeadless()` once, as upstream's
    `ServerLauncher` does. A host whose fonts are Roblox's needs those characters drawn some other way.
  - `VectorsUiStyles.java` writes `styles.json`: each style's fields by what they're called, what each icon draws, and the
    glyphs the content's icons become.
  - `Fonts` is partial: `mergeFontAtlas` needs `PixmapPacker` (`lane/view-07-pixmaps`).
  - For the lanes that waited for `Icon` or `Fonts` (`UnitCommand`, `UnitStance`, `Fx`, `ContentParser`, `LExecutor`'s
    `Fonts.logic`, `UnitType`'s `Fonts.outline`): they're here, and nil until a host loads them.
- Slice 10, `lane/ui-11-displays`: `Bar`, `ItemsDisplay`, `CoreItemsDisplay`, `MobileButton`, `Elems` and `Links`, and
  `UI.formatAmount` and `formatTime`.
  - A host calls `UI.loadUnits()` once `Core.bundle` is there, for the letters `formatAmount` writes.
  - **The harness for every screen from here on:** `VectorsUiScreens.java` builds a table, takes steps with it (act, draw,
    click, hover, leave, and the case's own) and writes down the whole tree and the drawing after each. `tests/screens.luau`
    replays that, and `Screens.spec.luau` has the cases. The recorders run together:
    `sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java`.
  - **Another lane's screens** go in a recorder of its own, `Vectors<Lane>Screens.java`, run with those two. Its test calls
    `VectorsUiScreens.record("<file>", <the bundle's texts>, out -> out.add("\"cases\": ...play(...)))`, and its spec
    `screens.hosted(vectors, run, <the same texts>)` with `screens.play` inside. For a dialog, set the `Case`'s `whole`,
    and pass `true` last to `screens.play`: the tree is then the whole scene's, and starts at its root.
  - `act` first runs what was posted to `Core.app`, as a frame does (`closeOnBack` posts its `hide`).
  - The tree has what an element's tooltip shows, under `tooltip`. What moves only while the mouse is still or a `Timer`
    runs isn't stepped.
  - A recorder's random regions are made of their names alone. Upstream's build writes `Tex` in the order the disk lists
    the sprites, so whatever depends on the order of the lookups differs between two machines.
  - Mutants that survive change nothing that shows: first values set again before they're read, `f32` of a float,
    `Table.left` of a table with nothing left over, a background that `Button.draw` sets each frame, and `opaque`.
- Slice 11, `lane/ui-12-dialogs` (on arc's `BaseDialog`): what the game says to the player. `UI`'s boxes, toasts, popups and
  text input, `Menus`, `UiTreeBuilder` and `UiStyleLookup`, `MenuBuilder`'s sending, `LoadingFragment` and `FadeInFragment`.
  - `VectorsUiMenus.java` records them and `Menus.spec.luau` replays them: each box closed in every way it can be, each
    remote method of `Menus` with and without its text, offline, as a server and as a client, and ninety random sources'
    trees. A tree that an earlier step had is only that step's number.
  - `UI` stays partial: `init` waits for the fragments and dialogs. Slice 12 has `update` and `resize`, and 13
    `loadSync`.
  - `Call` doesn't know a nil connection for one, so `MenuBuilder.show` to a player without one does nothing unless this is
    a server, where it errors, as Java's does. **For whoever owns `gen/Remote`:** `Call.x(player.con, ...)` with a nil `con`
    errors "no overload takes these arguments" even offline, where Java's does nothing.
  - **For the units lane:** `UI` reads `hudfrag.shownField`, and `Menus` calls `hudfrag:setHudText(text)`,
    `hudfrag:toggleHudText(shown)` and `hudfrag:showToast(icon, text)`.
  - Upstream throws on a `space` with an id or a color, from a server's source too. So does the port.
- Slice 12, `lane/ui-13-chat` (on slice 11): the rest of the lane's fragments. `ChatFragment`, `ConsoleFragment`,
  `PlayerListFragment`, `PerformanceFragment` and `MenuFragment`, `FileChooser` and `UiHotReload`.
  - `VectorsUiFragments.java` records them and `Fragments.spec.luau` replays them, on a computer and on a phone, with
    `UI`'s `update` and `resize` in a case of their own. `tests/stages.luau` is what this spec and
    `Menus.spec` share: a game's roles, what a step told, and the frames.
  - `FileChooser` is partial: the game's own chooser waits for `FileChooserDialog` (the `arc` lane's general dialogs).
    A host that has a chooser of its own gives it as `Vars.platform:showFileChooser(params)`.
  - `ConsoleFragment` runs a command through `Vars.mods:getScripts():runConsole(text)`, which is a host's to give: the
    port has no scripts.
  - `Timer` has a clock of its own, `Time.nanos()`, so a `time` step doesn't run what `Time.runTask` was given. The
    recorder's `later` step does.
  - `tests/screens.luau` takes a float within a hair of Java's, but a color only if it is Java's: a dark, half clear color,
    read as a float, is so near 0 that a hair is any other color.
  - `UI.showLabel` makes `WorldLabel`s; `Menus.spec` has its case, `labels`. `UI` requires `WorldLabel`, and `MapObjectives`
    requires `UI`, on first use: all three meet in `Vars`, and Lune hangs without a word on modules that wait for each
    other. A spec that prints nothing and uses no processor is that.
  - `HudFragment`'s field is `shownField`, and `ChatFragment.shown()` and `ConsoleFragment.shown()` are methods.
- Slice 13, `lane/ui-14-minimap` (on slice 12): `Minimap`, and `WaveGraph` as the element upstream's is.
  - `VectorsUiMaps.java` records them and `Maps.spec.luau` replays them: the wheel, clicks, drags, two fingers, units
    hidden one by one and at once. It has `UI.loadSync` too, on a computer and on a phone.
  - `Minimap` draws what `Vars.renderer.minimap` gives, which is the `pathfinding` lane's `MinimapRenderer`
    (`lane/pathfinding-10-minimap`, not in `main` yet). Both sides of the case use a stand-in for it.
  - `WaveGraph.color` is `colorOf`, since an `Element` has a field `color`. It answers in `Tmp.c1`, as upstream's does. The
    view-model it was (`layout()`, `toggle()`) is gone; its older spec reads the same off what the element draws.
- Slice 14, `lane/ui-15-screen` (on slice 13): the interface on Roblox's screen.
  - `client/Screen` lets the game's scene draw into a draw list of its own, and `render/ScreenBackend` shows it:
    ImageLabels, Frames and TextLabels in one ScreenGui, placed from its bottom edge, a ZIndex for each level.
  - `SpriteFrame` now heeds transforms and scissors, for the world too, and shows the characters and images of a font's page
    (`HostFonts.find`). An unturned sprite is cut at a scissor's edge; a turned one shows if its middle is inside.
  - `Faces` gives `HostFonts` its fonts: Roblox's, measured by `TextService:GetTextSize`. A character of the icon font is
    the sprite `icon-font/<name>` of an asset pack. Without one it is a magenta box, as any missing image is.
- Slice 15, `lane/ui-16-input` (on slice 14): Roblox as the game's host, in `client/host`, and the demo place's interface.
  - `HostApplication` is `Core.app`: a frame at a time, in `SdlApplication`'s order. A player with only fingers is Android to
    the game. `HostGraphics` and `HostInput` are `Core.graphics` and `Core.input`. Roblox's events wait for the next frame.
  - **Escape** is Roblox's own key, so Backspace and Backquote, the key under Escape, send the game `escape` when no text is being written.
  - **Typing:** Roblox tells a game which keys go down, not what they write. `Typing` has a TextBox nobody sees, with
    Roblox's focus while a field of the game has the keyboard, and passes on what appears in it. On a phone `TextPrompt`
    asks instead, as Android's dialog does upstream.
  - **The clipboard** is the game's own, since Roblox gives a game no access to the system's. Ctrl+V in a field pastes the
    system's (through the box), unless the game copied something since the player last left the window.
  - `Interface.load` sets up the atlas, the fonts, the styles and `UI.loadSync`; `DemoScreen` shows a dialog of common
    elements. `Host.spec` clicks its button through Roblox's events and reads the answer off the TextLabels.
  - Nothing sounds (`MockAudio`).
- Slice 16, `lane/ui-17-intents` (on slice 15 and train 1223-1230): the client's side of what goes to the server and comes
  from it.
  - `host/Outbox` makes the API's intents (docs/API.md) of the calls the game's client sends, and `host/HostNet` is
    `Vars.net`'s provider on a client. `HostNet.spec` gives each intent to a real world of the API and checks that the
    server makes the very call the client did. Batches of a command become one intent.
  - `menuChoose` and `textInputResult` go out in the same way, though the API doesn't take them yet. `menuBuilderChoose`,
    `adminRequest` and `setPlayerTeamEditor` can't be asked, and say so once in the log.
  - `tools/files` packs upstream's texts, maps and base parts into `build/files`, which isn't committed. With it,
    `rojo build` puts them in `ServerStorage.RodustryFiles`. `server/Files.read(path)` reads them there, and suits
    `FileSystem.current.resource`. A client gets the texts from `server/Files.serve`, one language at a time.
  - `Interface.load` runs upstream's `Vars.loadSettings`, in the language Roblox says the player has. Without the packed files the
    interface shows the names of its texts.
  - `host/HostFiles` is the game's file system, in memory. `app.keep(changes)` gets what the player changed (settings,
    saves, maps, schematics), every 10 seconds and when they leave the window. `HostFiles.new(kept)` takes it back.
- Slice 17, `lane/ui-18-init` (on slice 16, `lane/units-14-hud` and `lane/arc-14-settings`): `UI.init` is upstream's.
  - `UIInit.spec` holds it to the real one: `tools/extract/VectorsUiInit.java` runs upstream's own `init()`, with all its
    fragments and dialogs, on a computer and on a phone, in the menu and in a game. What `DesktopInput` and `MobileInput`
    add to the screen isn't in it, since both sides have a plain `InputHandler`.
  - A dialog that no lane has ported stands in for itself: `absent("JoinDialog")` says it isn't shown, and errors "not yet
    ported" on anything else. **Whoever ports one** puts `(require :: any)("../ui/dialogs/JoinDialog").new()` in its place
    in `UI.init`, takes its line out of `ABSENT` in `UIInit.spec`, and adds a step that opens it to
    `VectorsUiInit.java` and to the spec's `acts`.
  - `EffectsDialog` measures each effect on a batch of its own, and upstream leaves that batch in `Core.batch` if an effect
    throws. It does so where the regions are missing, as in a recorder.
  - Two lanes had ported `ZipOutputStream`. The `arc` lane's stays, since it keeps an entry's time as Java does:
    `putNextEntry` takes a `ZipOutputStream.ZipEntry.new(name)`.

- Slice 18, `lane/ui-19-launcher` (on slice 17, train 1223-1330, `lane/ai-08-desktop`, `lane/mod-10-mods` and
  `lane/production-07-savegames`): the demo place runs the game, from its loading screen to its main menu.
  - `client/Launcher` is upstream's `ClientLauncher`: the same steps in the same order, a 20th of a second of loading to a
    frame. Its header lists where it differs. `Demo.spec` runs the place's own entry script through all of it, clicks, and
    has a phone.
  - `Vars.renderer` draws into `Stage`'s list and the interface into `Screen`'s, each with its own sprites.
  - `Textures` gives the pictures that aren't in the atlas (`sprites/clouds.png`) a name and a size, no pixels.
    `host/HostPlatform` is `Vars.platform`.
  - The menu says "Rodustry" where upstream has its logo, which isn't ours to use (LICENSES.md), and `Version.RODUSTRY` is
    the version of both ends: **the server calls `Version.init(Version.RODUSTRY)` too**.
  - A click on a dialog nobody has ported errors once in the log, and the game goes on.
  - `DemoScene` and `DemoScreen` are for the specs now: a scene and a dialog without a game.

- Slice 19, `lane/ui-20-upload` (on slice 18): the sprites on Roblox.
  - `tools/upload` packs the 5,160 sprites on 38 pages of 1024 by 1024, as upstream's packer does, and uploads those and 22
    single pictures through Open Cloud. It goes on where it stopped, and uploads only what changed.
  - An `Asset` can be on a page (`left`, `top`). `ScreenBackend`, `PartBackend` and `FloorBaker` show the part of it.
  - `tools/upload/icons.luau` has the icon font's characters: upstream's own PNG icons (GPL-3.0), or drawings of ours where
    the font has another icon set's glyph.
  - `tools/files` takes `block_colors.png` along once upstream's packer has made it.

- Slice 20, `lane/ui-21-join` (on slice 19, train 1223-1500, `lane/api-13-snapshots`, `lane/server-04-packs`,
  `lane/entities-09-join`, `lane/arc-16-save-dialogs`, `lane/systems-08-dialogs`, train 1223-1700,
  `lane/view-12-planets` and `lane/server-06-card`): a player joins the server's world.
  - The place's server is the one server nearby: `HostNet.discoverServers` and `pingHost` name it, so upstream's own Join
    dialog lists it under Local Servers, with the map and the players that the server says it has (`link:about()`). A click there is upstream's `connect`, whose `ConnectPacket` becomes
    `link:enter`. Disconnecting is `link:leave`. A packet that can't be read or handled is shown, and ends the connection.
  - `Join.spec` runs the demo place's server for 90 ticks, keeps what it fires at a player, and gives that to the whole
    client: from the menu into the world, out, and in again.
  - `Kept` and `Packs` run in the client's entry script. `Notices` has what the place tells a player in its own words.
  - `UI.init` makes all of its dialogs but two: `SchematicsDialog`, which `arc` has, and `DiscordDialog`, which the port
    skips. A phone has `MobileInput`.
  - **Players talk in Roblox's own chat window.** From May 2027 every game must use it, and then no script can read what a
    player says (docs: "Platform-integrated chat"), so `ChatFragment` can't show it. The game's chat has what the server
    says, and takes commands. The window stands at the left's middle, clear of the wave and of the game's chat.
  - **No links.** Roblox opens no web page, and its rules let a game send players to few. The menu has no Discord button and
    the About dialog only its credits. The game's page on Roblox has to say where the source is (GPL-3.0).
  - Content has its texts now: `ContentData` kept the dump's, which is made without a bundle, so every block and item was
    called by its internal name. (`src/core/content/ContentData.luau` is `world`'s file.)
  - A player's name is Roblox's display name, set at each start. The Join dialog's own field for it changes nothing on the
    server.
  - The sprites stay in `ReplicatedStorage.RodustryImages`, for every client, and `Packs` adds to them. As a pack of the
    server's they would come after the menu is up.

- Slice 21, `lane/ui-22-printed` (on slice 20): what a processor prints shows once Roblox's filter has seen it.
  - `UI.printed` is a host's to set: what this player may see of a text. A message block and a display's `draw print` show
    `UI.shown(text)`. On Roblox that is `client/Printed`, which asks the server. A message left as it was shown isn't
    written over.
  - Not covered: letters drawn one at a time (each alone passes any filter), and the texts of a world processor
    (`setmarker`, `message`), which only a map's maker can place.
  - Files of other lanes: `MessageBlock` and `LExecutor` (`systems`).
- Slice 22, `lane/ui-23-played` (on slice 21, `lane/arc-17-schematics` and `lane/game-11-played`): the client played against the server, and what
  that found.
  - **A frame that fails no longer stops the game.** Upstream's client closes with a report. Here `HostApplication.step` logs
    the fault once, forgets the key that led to it, puts the draw lists right (`clean`) and goes on. A fault before the game
    has loaded, or in 300 frames in a row, sends the player out with a message. In a spec, `shown.frame` raises a frame's
    fault unless `shown.fails` is set.
  - Every dialog of `UI.init` is there but `DiscordDialog`, which is skipped.
  - **A player's own game has upstream's maps.** The client asks the server for the list of the files there are, for a
    folder of small ones at a time, and for a sector's map as the player lands there. A frame that reads a file waits for
    it, and `HostApplication.step` begins no other meanwhile, so nothing closes `Files` once the game has loaded.
  - `tools/files` makes the pictures of upstream's maps too, since a client took 21 seconds over them, in one frame. The
    launcher has the game make those of a player's own maps one a frame. It takes half a minute, and needs
    `tools/sprites/run.sh` first (the blocks' colors). It also writes `basepartnames` and `locales` when upstream's Gradle
    build, which makes them, hasn't run.
  - **Long work has breaks.** Roblox draws nothing while a frame runs. `client/Breaks.rest()` waits for one of Roblox's
    frames if the last was 50 ms ago, and the core's own long work calls it as `Threads.rest()` (nothing without a host):
    between the dialogs of `UI.init`, after each content, in the planets' meshes, and as a world is loaded. The backends
    rest as they make objects, and `Files` for each file. In Lune the longest piece went from 2.1 s to 0.4 (the settings'
    dialog, and a dialog's modules as they load). Put `Threads.rest()` in whatever else turns out long.
  - `HostApplication` sets the game's date (`Time.setMillis`). Nothing did, so a save was from 1970.
  - `NetClient.new` makes its three timers due again. They are statics, and an earlier spec with a later date left them in
    the future: `Join.spec`'s line about `clientSnapshot`.
  - **The world has letters.** `PartBackend` drew each character as a box. `render/Letters` makes one for both backends:
    a `TextLabel`, on the screen or on a `SurfaceGui`.
  - **Small icons, and icons in texts.** Upstream's `font.woff` has the icons too, so `Faces` gives that font them as
    images. Each showed as a character the font lacks.
  - Host Multiplayer Game says that nobody can join a player's own game (`Notices.cantHost`).
  - A picture's texture has the name that `tools/upload` gives its image. The two planets of the campaign's first dialog
    had none before.
  - `sh tools/play/run.sh tools/play/wave.txt [picture.png]` plays the demo place without Roblox: the server and the client
    in a process each, with only the remotes' data between them, and a script for the player. It takes a picture of the end.
    `MENU=1` begins in the menu, and `say("Campaign")` clicks a text.
    Played so far, by mouse and by touch: joining, moving, building, mining, taking items and loading a turret, a wave,
    schematics, the pause menu, commands in the chat, losing the core, and the next round. Alone: a custom game on
    Glacier, the campaign from its first dialog to Ground Zero, saving and quitting there, and finding it again.
- Slice 23, `lane/ui-24-editor` (on slice 22 and train 1223-1900): the map editor on the screen, and every page of the menus looked at.
  - **The editor's floor is baked images.** `render/Charts` does for the screen what `Floors` does for the world: an
    image for a chunk's floor and one for its walls, 0.5 to 4 pixels to a unit, sharper as the player zooms in. It bakes
    for up to 10 ms a frame, and shows an old image until the new one is there. After 120 frames without the editor it
    frees them all. A map of 200 by 200 took 40,000 objects before. As in the world, an image soon gives way to content
    that can't be edited (`CreateDataModelContentAsync`), so at most 20 of a client's 80 MB for editable images are these.
  - `SpriteFrame` forgets an image made as the game runs 600 frames after its last use. It kept each one, so a session of
    editing would have filled the memory.
  - A scissor cuts kept lists and masks too. Boulders and the walls' shadows drew over the editor's buttons.
  - **Opening a map has breaks.** One of 500 by 500 took 5.1 s without a frame in Lune, now 0.45. `Threads.rest()` is in
    `World`, `SaveVersion`, `ShortChunkSaveVersion`, `BlockRenderer`, `FloorRenderer`, `MinimapRenderer` and
    `EditorRenderer`, and `SpriteFrame` rests every 2048 steps (its option `rest`).
  - **What Roblox can't do is said.** `Notices`: no mods, no files of the player's own (Import, Export and Open Folder, some
    30 buttons, which raised a fault or did nothing), no web pages. `HostPlatform.showFileChooser` and
    `HostApplication.openFolder` and `openURI` call them.
  - **The About dialog says what the game is**, that Mindustry's authors don't endorse it, its license, and where its source
    is, as the GPL asks. It was empty, since the links are gone. Its words are English only.
  - **A letter's border and shadow take the text's color.** Upstream has both in the glyph's own pixels
    (`FreeTypeFontGenerator`), so its batch multiplies them. Gray outlined text couldn't be read. `ScreenBackend.spec`
    expected a red shadow under green text, a value written by hand and not Java's; it is black.
  - The play tool's pictures show images made as the game runs (the minimap, baked floors), and smooth the shadows and the
    darkness as Roblox does.
  - Played alone, with pictures: the editor (a new map, drawing, undo, walls, cores, zoom, saving, playtest, Generate, Edit
    In-Game, Map Info, a large map), Settings (all pages but Developer Options), Database, Schematics, About, Credits, Load
    Game after Save & Quit, and the campaign: both planets, the tech tree, and landing on Ground Zero.
  - Files of other lanes: `Floors`, `FloorBaker`, `SpriteFrame` and `WorldView` (`view`), and the seven named under breaks.
    `lane/world-11-reading` changes `FloorRenderer` too.
- Slice 24, `lane/ui-25-shadows` (on slice 23): a phone's size, and the shadows of icons.
  - **A phone's interface fits its screen.** `Scl` never draws a unit smaller than a pixel. Roblox's pixel on a phone is
    a point, and upstream's phones have 1.5 units to a point, so a dialog was half again too large: a custom game's Play
    button was below the screen. `HostGraphics.phoneScale` is 2/3, or less where Roblox's top bar leaves under 500 units
    of height, but at least 1/2. `Interface` multiplies the UI Scaling setting by it, so 100% is what fits.
  - The coordinator ran it in Studio at 874 by 402 with touch: the menu, Settings, the map list, a map's dialog, Join Game
    and the game fit and read well, with no errors and 4.3 ms a frame. `getSafeInsets` gives a top of 58 there.
  - A small icon in a text has its font's shadow (`Letters.down`, `ScreenSprite.shade`), and one in the outlined font its
    border: the icon again on eight sides (`ScreenSprite.rim`).
  - The play tool's phone is 844 by 390 points with Roblox's top bar of 58, and its touches are from below the bar, as
    Roblox's are thought to be. `PHONE=1` chooses it, and `answer(text)` answers a phone's prompt.
  - A line in the console (Developer Options) raised a fault: there is no script engine. `Notices.scripts` stands in for it
    and says so.
  - `Demo.spec` follows a language from its button to the player's next visit.
  - Pictures before this slice have a dark strip on the right. That is upstream's own strip for a notch
    (`scene.marginRight`): the stand-in for `GetGuiInset` gave 3 there. With 0 there is none.
  - `lane/ui-06-scene`'s old `Scene.spec`: all 16 cases pass on `arc`'s version with their own vectors, so `arc` has
    nothing to fix.
  - Played, with pictures: Erekir's The Onset, Customize Rules, and on a phone the menu, Join Game, Settings, a custom
    game, the tech tree, landing on Ground Zero, a new map in the editor and its menu, and the map's
    assets. Developer Options too: hitboxes, the metrics and the console.
- Slice 25, `lane/ui-26-frames` (on slice 24): the longest frames.
  - `longest()` in a script of the play tool says how long the longest frames took. A frame that waits (`Breaks`) counts
    as several. In Lune: the start 205 ms where it was 320, all of them behind the loading screen; opening the campaign
    100, once; landing on Ground Zero 120, behind the loading screen; a game on the way 5.
  - The settings took 270 ms in one frame, since upstream makes a page again for each setting it adds. They rest after each
    now, and `UI.init` and `MapEditorDialog` between their dialogs.
  - What is left at the start is modules as they load, up to 170 ms for the editor's. A `require` can't rest. Lune compiles
    them then and Roblox has them compiled, so there it should be less: look in Studio.
  - Played on a phone against the server: joining, choosing a block, tapping a tile and the checkmark, and it is built.
  - `run.sh` could take the last server's "ready" for this one's, and its client found no server.
- Slice 26, `lane/ui-27-logic-editor` (on slice 25 and main): the logic editor is drawn, and `EditorUi` is gone.
  - **`LogicDialog` and `GlobalVarsDialog` are BaseDialogs, and `LCanvas` is a Table** with its `DragLayout`,
    `StatementElem`, `JumpButton` and `JumpCurve`. `LStatement` and `LStatements` fill the scene's own tables. The objectives'
    dialog uses `LStatement.showAlignSelect` now; it had a copy of it.
  - `LogicEditor.spec` keeps every expected value. It reads the real elements, in a scene as `VectorsSystems.scene()` makes it
    (styles, icons and a font that carry names), and clicks through their own listeners. The statements' preferred
    heights, which it once fed in, are the layout's own and equal to Java's.
  - **What a scissor's edge crosses is cut** (`SpriteFrame`, `Shapes.within`): a turned rectangle by its length, one turned
    by a quarter exactly, any other plain shape as a polygon. They showed whole or not at all, so a jump's line ran on
    below its pane. A bent line's segment is a rectangle and two small ends (`Shapes.bar`), without a seam along it.
  - A statement's popup stays out of the scene's margins. Its first row was under Roblox's top bar on a phone. With no
    margin it is where upstream has it.
  - **A program the server refuses isn't lost.** The server takes a player's new text once a minute, and a program counts as
    one, so an edit soon after another is put back. It is in the game's clipboard then, and the notice says so
    (`Notices.keepCode`). The play tool's server tells of refusals now, as the real one does.
  - Played by mouse and by touch, with pictures: add with the search, by its name and Enter; drag; copy; remove; connect a
    jump, also to a statement that moves; the operators' popup; a field, on a phone by its prompt; the variables as the
    program runs; the built-in ones; the clipboard both ways; close, and the message block counts. 300 statements take
    about 20 ms more a frame than a closed editor does, in Lune with its server.
- Slice 28, `lane/ui-28-edits` (on `lane/ui-27-logic-editor`): editing a processor again within a minute.
  - Upstream has no limit on it but 25 interactions in 6 seconds (`Administration`), which the world has here too. Roblox
    lets a player put up a new text once a minute.
  - **The language's own words aren't new text** (`Code.words`'s second result): instructions, operators and options, the
    names a statement has when the editor adds it (`result`, `x`), the variables there are (`@copper`, not any `@word`),
    and what links are called (`message1`). What is in quotes or a comment is always the player's. The filter still sees
    every word of every program before anyone else does. It is asked 25 times in 6 seconds at most for one player
    (`Texts.ASKS`), and the refusal is "often".
  - **A program with new words waits for its minute** (`Texts.update`), and is then applied. Each processor has the newest
    one only, and one goes a minute, first come first. For 10 processors at most: the next is refused with "soon", as a
    sign is. No other new text goes before one that waits.
  - One that waits is dropped, and the filter not asked, if the player left, a new round began, or the processor is gone,
    another, or another team's. Also once a newer program is set there, by anyone, or a newer one of the player's is
    refused.
  - It gets the links that the processor has by then: who links something while it waits keeps that.
  - The client hears "textWaits", and says so (`Notices.waits`). If the filter then refuses the program, it is in the
    clipboard, whatever was written since.
  - **A link's name goes through the filter too.** A client could give one any name that begins as the game's does
    (`message1 ...`), and it shows in the world.

## Trying it in Studio

Once, on a computer with this repository, JDK 21, Roblox Studio, and an account that may edit the place:

1. `sh tools/install-tools.sh && . tools/env.sh`, then `sh tools/fetch-upstream.sh`.
2. `sh tools/sprites/run.sh`: upstream's packer makes the sprites.
3. `lune run tools/files`: the game's texts, maps and base parts, into `build/files`. **Without it the client stops and says
   so.** CI's own artifact is built without them.
4. Make an API key at create.roblox.com/dashboard/credentials with the Assets API's Read and Write, for the account or the
   group that will own the place: Roblox lets a place read the pixels of its owner's images only. Then
   `ROBLOX_API_KEY=... lune run tools/upload user <user id>` (or `group <group id>`): 52 images. Keep `build/images.json`.
   Without this step the game runs, with plain rectangles for sprites. `lune run tools/upload pack` only writes the images
   to `build/images`, to look at.
5. `rojo build demo.project.json -o build/RodustryDemo.rbxl`, open that in Studio, and press Play. In the game: Play,
   Join Game, and the server "Rodustry".
6. To publish it: in the game's settings, turn on "Allow Mesh / Image APIs" (Security). Shadows, fog, baked floors and sloped
   shapes are images made as the game runs (`EditableImage`), which a published game may only make with it on.

After a change to the code, step 5 is enough. The coordinator has run a place without the images in Studio, from
scripts: the menu after 9 seconds, joining, building, 4 to 5 ms a frame, no errors. Nobody has looked at it or clicked yet: `ScreenBackend`'s and `PartBackend`'s headers
list what only Studio can show.

## Next

The coordinator shared the menus out. This lane has nothing left to port. It waits for what the first look
in Studio shows, and how long the longest frame of a start is there.

`arc` has the general dialogs, `units` the HUD, hints, placement, block config, block inventory, plan config and minimap
fragments, `defense` the editor's dialogs, and `systems`, `game` and `mod` their own. A dialog or a fragment is proven as
`Screens.spec` proves the displays: a `Case` in `VectorsUiScreens.java` and one in a spec, played by `tests/screens.luau`.

## Needs

- `bullets`: `Texts`, `Code`, `Game` and `RateLimit` have changes of slice 28: see there.
- `view`: `SpriteFrame` and `Shapes` have changes of slice 26: see there.
- `bullets`: `/t` and `/a` send what a player writes through the game's own chat, and `/votekick` its reason. Roblox wants
  all of a game's chat in its own from May 2027. The demo's server had best not have the first two.
- `bullets`: the server's date is never set either. `Time.setMillis(DateTime.now().UnixTimestampMillis)` before the world
  is made does it, if `Host` leaves it alone; kicks and saves have dates.
- `arc`: `Threads.rest` and `Threads.setRest`, and `Fi.exists` asking `FileSystem`'s `hasResource`, are this lane's
  additions to its files.

## What Roblox Studio showed

On 2026-12-23, with a picture of four colors, patches of known colors, and the World on a real screen:

- How an image lies on a part's top face: a decal upside down, a SurfaceGui a quarter turn counterclockwise
  (`render/TopFace`). `PartBackend` and `FloorBaker` turn their parts back.
- An `ImageRectSize` below 0 mirrors an image, either way.
- `PartBackend.OFFSET` is 1: a larger offset moves the image left and up.
- `DrawImageTransformed` turns clockwise in degrees, about the image's middle.
- A decal on a front face in a viewport is upright, with its left on the viewer's left, as `Scene` puts the sky's sides.
- Roblox's light, fog and tone curve change every color of a part (84 became 78, then 92 zoomed out, and white 224).
  `CameraRig` sets them so that parts, decals and SurfaceGuis have their own colors, and puts black under the world.
- Roblox draws nothing that is far from the camera, by the player's graphics quality: at level 1 what was 400 studs away
  showed and 500 didn't, at levels 4 and 10 1400 did and 2000 didn't. Quality starts low and climbs for half a minute. With
  the camera 3000 studs up, as it was, the world was missing until then, and on a weak phone for good. `Space.camera` keeps
  it within 400. To see it: `settings().Rendering.QualityLevel = Enum.QualityLevel.Level01`, and `Automatic` afterwards.
- Clear parts are drawn in the order of their heights at any field of view, each kind by itself at 0.0003 studs apart. But a
  decal shows above a clear part, and a SurfaceGui above both, unless they are more than 0.02 studs lower:
  `Space.LEVEL_HEIGHT` is 0.03.
- `Camera.ProjectionType` has an orthographic camera, but only as a Studio beta: published games can't use it yet. Once
  they can, it replaces `Space.camera`'s field of view.

## Only Roblox Studio can show

- That a character stands in the middle of its TextLabel's line, and `Faces.LETTERS`: how a Roblox font's line divides.
- What `GetGuiInset` gives on a phone with a notch, and how a phone in the hand reads (`phoneScale`): Studio's own
  phone was fine.
- That a touch's `InputObject.Position` is from below the top bar while `GetMouseLocation` is from the window's top.
- That Backspace and pasted text change the hidden TextBox as `Typing` expects, and that a phone's keyboard comes up for
  `TextPrompt`.
- Whether a nine-patch shows seams: Roblox smooths an image at the edge of its `ImageRectSize`. `ResampleMode` may help.
- What hundreds of TextLabels, one for each character, cost in a frame that changes them all.
- What [liquids.md](liquids.md) lists of images that repeat.
- The unreliable event's limit (`Pieces.MOST_BYTES`).
- That content made by `CreateDataModelContentAsync` shows in an ImageLabel within 10 frames, as in a Decal (`Charts`).

## Open problems

- When the shared recorder (`VectorsUiScreens.java`, `VectorsUiStyles.java`) writes something else than before, run all of
  `tools/extract/run.sh` and commit each file that changes: `arc`, `defense`, `units` and `power` record with it too.
- `JsonReader`'s private `isWhitespace` takes U+2007 and misses U+205F, unlike Java's. `Character.isWhitespace` (now
  held to Java for every char) can replace it: the `arc` lane's file.
