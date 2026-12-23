# Lane: arc

See [LANES.md](../LANES.md). The vectors' Java is `VectorsArc.java`, `VectorsArcScene.java` for `scene`,
`VectorsArcLayout.java` for its tables, `VectorsArcFont.java` for fonts, `VectorsArcLoaders.java` for the assets made of
images, `VectorsArcSigma.java` for the case of a sigma, `VectorsArcReaders.java` for JSON's readers and writers,
`VectorsArcFlabel.java` for `arc/flabel`, and `VectorsArcDialogs.java`, `VectorsArcMapDialogs.java`,
`VectorsArcSaveDialogs.java` and `VectorsArcSchematicsDialog.java` for `mindustry/ui/dialogs`.

## Done

- **arc-01, util and the application.** `Core`, `Application`, `ApplicationListener`, `ApplicationCore`,
  `MockApplication`; `Time`'s clocks, `Timer`, `Timekeeper`, `Ratekeeper`, `TaskQueue`; `OS`, `Threads`; `I18NBundle`,
  `TextFormatter`, `PropertiesUtils`; `CommandHandler`, `Scaling`. In `src/core/java`: the readers and writers, `Locale`,
  `NumberFormat`, `MessageFormat`, `ExecutorService`.
- **arc-02, files and settings.** `Files`, `Fi`, `ZipFi`, `MockFiles`, `Settings`, `MockSettings`,
  `Streams.copyString`. In `src/core/java`: `File`, `FileSystem`, the file streams, `OutputStreamWriter`, `ZipFile`,
  `HashMap`; `Zlib` and `InflaterInputStream` now give what comes before a damaged part, and refuse the codes zlib does.

- **arc-03, input and `Graphics`.** All of `arc/input`, `Input`, `MockInput`, `MockGraphics` and `Angles.mouseAngle`.
- **arc-04, audio and assets.** All of `arc/audio`, `MockAudio`; `assets`, with the loaders of sounds, music and bundles.
- **arc-06, the scene graph's core.** `util/viewport`; `scene`: `Scene`, `Group`, `Element`, `Action`, the events and
  listeners, `Style`, `Drawable`, `Scl`, `Cullable`, `Disableable`.
- **arc-07, actions and drawables.** All of `scene/actions`, and `scene/style`.
- **arc-08, layout.** All of `scene/ui/layout`, `Group.fill` and `Scene.table`. `Table`'s methods that make a widget
  (`label`, `button`, `image`, `pane`, `field`), and `Cell`'s for one, error until it's ported.
- **arc-09, fonts.** `Font`, `FontCache` and `GlyphLayout`.
- **arc-10, what images were in the way of.** The loaders of fonts, images, textures and atlases, a `Font`'s own images,
  `Graphics.newCursor`, and `Strings` on a capital sigma (`src/core/java/WordBreak.luau`, Java's words).
- **arc-11, JSON's inputs and outputs.** `JsonReader`, `UBJsonReader`, `Json` and `Jval` read a `Reader`, a stream or a `Fi`,
  and `Json`, `JsonWriter`, `JsonValue` and `Jval` write to a `Writer` or a `Fi`. `Double.parseDouble` and `Float.parseFloat`,
  to the bit, are `src/core/java/FloatingDecimal.luau`, which `Num.parseFloat` uses. It reads text by steps that every
  platform does alike, since Windows' `tonumber` can be a bit off: read a decimal with it, never with `tonumber`. Java's
  `Math.pow(10, n)` is its `pow10(n)`.
- **arc-12, `BaseDialog`.** **Every other dialog waited for it, in every lane: it's here.** A dialog sets its metatable to
  `BaseDialog`, copies `__newindex` and calls `BaseDialog.construct(self, title, style?)`, then sets `shouldPause`.
  - Its proof is a harness for any dialog. `VectorsArcDialogs.java` makes dialogs in a scene, and after each step (show,
    hide, act, draw, click, hover, a key, a resize, the game's state, online or not) writes the whole tree, the drawing, who
    has the focus and the game's state. `tests/dialogs.luau` replays that: `dialogs.play(case, build, ops)`. A new dialog is
    one `Play` there and one spec here. Another lane that wants it copies the class into its own `Vectors<Lane>.java`.
- **arc-13, the small dialogs.** `FullTextDialog`, `ColorPicker`, `PaletteDialog`, `IconSelectDialog`, `LanguageDialog`,
  `AboutDialog`, `KeybindDialog` and `FileChooserDialog`. Java's overloads of `show` are `showText`, `showColor`, `showCons`
  and `showIntc`. A host sets `Vars.locales`, which `LanguageDialog` lists.
- **arc-14, `SettingsMenuDialog`.** A mod's page is `addCategory(name, [icon,]
  builder)`, whose table has `checkPref`, `sliderPref`, `textPref` and `areaTextPref`. `java/ZipOutputStream` writes a zip to
  Java's bytes, for the export of a player's data. `FileChooser`'s own chooser is `FileChooserDialog`.
- **arc-15, the maps' and the rules' dialogs.** `MapListDialog`, `CustomGameDialog`, `EditorMapsDialog`, `MapPlayDialog`,
  `CustomRulesDialog` and `LoadoutDialog`. Java's overloads of `show` are `showMap`, `showRules` and `showStacks`. The maps'
  list keeps its filters in `MapListDialog.statics.view`, Java's static `settings`.
  - Their harness is `dialogs.playMaps(case, build, ops)`, with a button pressed by its text (`press`), the player's answers
    (`yes`, `input`) and what no size shows (`facts`).
  - `Seq.distinct` leaves what an order has as equal in the order of identity hashes, in Java too: a case's maps need names
    of their own.
- **arc-16, a game's dialogs, and `arc/flabel`.** `LoadDialog`, `SaveDialog`, `GameOverDialog` and
  `PausedDialog`, which `UI.init` makes. `GameOverDialog.show(winner)` takes a team or nil; without an argument it's Dialog's. `flabel` is Arc's extension
  for a label that types itself, which `GameOverDialog` uses: its files are now in the tracker's scope. `FListener.end` is
  `end_`, and `SickEffect.random` stands for `Math.random()`.
  - Their harness is `tests/savedialogs.luau`: a game with saves, whose interface, net and logic tell what's asked of them.
- **arc-17, `SchematicsDialog`.** Whole, with `SchematicImage`, a schematic's picture as an element
  (`SchematicsDialog.SchematicImage.new(schematic)`), and `SchematicInfoDialog`, whose `show(schem)` is `showSchematic`.
  `UI.init` makes every dialog now but `DiscordDialog`, which is left out.
  - Several recorders run at once, each in a JVM of its own: one that needs a fixed folder in `/tmp` takes one that no
    other class uses.
  - A text field drops what its font has no letter for, so a recorder that types one gives its font that letter first.
- **arc-18, the open problems of the first weeks** (the end of [HISTORY.md](../HISTORY.md)). Lone surrogates and shared colors
  were real, and their notes are below. The others were settled already: its pull request says by which commit.

Decisions other lanes meet:

- **The clock.** `Time.millis()` and `Time.nanos()` tell simulated time, what `Time.updateGlobal()` has counted at 60
  ticks a second, so replays agree. A host calls `Time.updateGlobal()` every frame as well as `Time.update()`
  (`Application.defaultUpdate` does), and may call `Time.setMillis(epoch)` once, as it starts. Both are plain numbers
  and start thirty days past 0.
- **Core.** `Core.app`, `Core.settings`, `Core.atlas` and the rest are nil until a host or a test sets them. Read them as
  `Core.x` each time. `Core.bundle` is an empty bundle until then, as Java's.
- **An application** is a class whose metatable is `Application`, with `getListeners`, `getType`, `post` and `exit`. The
  api lane's host makes the real one. A listener's metatable is `ApplicationListener`, or it copies the defaults.
- **Threads.** An executor runs a task where it's submitted, and its Future is done. `Threads.thread` and `daemon` error:
  a loop on a thread needs a place in the main loop.
- **Timer** posts tasks through `Core.app` as its listeners update, so nothing runs without an application that keeps its
  listeners (`MockApplication` doesn't).
- **Files.** `java/File` works on `FileSystem.current`, a table of eight functions, in memory until a host sets its own.
  A host's bundled assets are its `resource(path)`: what a classpath or an internal `Fi` finds. A test that writes files
  sets `FileSystem.current = FileSystem.memory()` and puts the old one back.
  Java leaves a folder's order to the disk. In memory it's by name, so a copy or a move of a folder that fails partway
  always stops at the same file: the error names that one, and the children before it are left copied. A host's own file
  system should list by name too. The vectors' Java lists by name as well (`ByName` in `VectorsArc.java`).
- **Settings.** `Core.settings` is nil until a host or a test sets `Settings.new()` or `MockSettings.new()`. A plain
  number keeps the type its setting has; a new one is an Integer, a Long if it doesn't fit, or a Float if it isn't whole.
  To pick, use `putInt`, `putFloat`, or `put` with a `JavaNumber`.
- **Input and Graphics** are abstract classes: a host inherits `Input` and `Graphics`, and their headers list what it
  defines. It sends its events to `Core.input:getInputMultiplexer()` and calls `getKeyboard():postUpdate()` after each
  frame. Event times are on `Time.nanos()`'s clock. A `KeyCode`'s own name is `name` and its display name `value`; the
  constant `end` is `KeyCode["end"]`. `Graphics.clear` calls the host's `clearBuffer(r, g, b, a)`, which isn't upstream's.
- **Audio.** The sound engine is a table of functions, `arc/audio/Soloud`, whose header lists them. A host sets them, then
  `Core.audio = Audio.new()`. A headless one sets `MockAudio.new()`, as upstream's does. `Sound.play` with a bus after its
  other arguments, the one a subclass overrides, is `playAudioBus`. A headless `RandomSound` still draws from
  `Mathf.rand`, as Java's.
- **Assets.** An asset's type is its class table: `Core.assets:get("a.png", Texture)`. A resolver is a function or an
  object with `resolve` (`FileTree`). Loading happens inside `update()`, so a host that shows progress calls it once a
  frame. `update(millis)` loads everything, since the clock stands still.
  `Font`, `Pixmap`, `Texture` and `TextureAtlas` have loaders. `Shader` and `Cubemap` have none, being GL's.
- **Cursors.** `newCursor(String, ...)` is `newCursorString`, and the one of a Pixmap and a color is `newCursorColor`. Both
  call the host's `newCursor(pixmap, x, y)`, and dispose of the image after, so a host keeps what it needs of it.
- **The scene is ported, as a model.** 47 core files build a `Table` somewhere (`StatValues`, a consumer's `build`,
  `buildConfiguration`, `LStatement`, `FilterOption`), so without one they could never be more than `partial`. Arc's
  `scene` is plain logic apart from drawing: it lays out, answers input and runs its actions with no screen. A host
  passes its input to `Core.scene`, calls its `act()` and `draw()`, and shows what lands in `Core.batch`. Or it reads the
  tree and makes its own interface from it.
  - A field with a method's name has the suffix `Field`: `visibleField`, `touchableField`, `updateField`. Writing
    `element.visible = false` is an error that says so.
  - A class that extends `Element` has it as its metatable, copies its `__newindex`, and calls `construct(self)`.
  - Actions: `Actions.sequence(...)` and `parallel(...)` take any number, `repeat` is `repeatInt`, and a
    `TemporalAction`'s `end()` is `end_`. An action or drawable a lane adds calls `Class.define`, if its `toString` matters.
  - `Table`: `table(cons)` is `tableCons(cons)`, `add(Element...)` is `addElements({...})`, `stack({...})`, and
    `labelWrap(String)` is `labelWrapString`. `fill`, `table(background, cons)` and `margin` keep their names. A `Cell`'s
    `visible(Boolp)` is `visibleBoolp`, `disabled(Boolf)` is `disabledBoolf`, `fill(boolean)` is `fillBool`. Each module's
    header lists its own.
  - Widgets: the module's `construct` calls its parent's, and `Table` is required by `require("./layout/Table")`. `Table`
    must require a widget inside the method that makes it, since the widget extends `Table`.
  - A style is kept by its class table: `Core.scene:getStyle(Label.LabelStyle)`.
  - A touch's y goes up from the bottom of the screen, as everywhere in Arc.
- **Fonts.** `Font.new(data, regions, integer)` or `Font.new(fontFile, region, flip)`, with `Font.FontData.new(fontFile, flip)`
  read from a BMFont text file. A char is its number, `data:getGlyph(string.byte("x"))`, and a text's indices count UTF-16
  units. `GlyphLayout.new(font, text)` measures with no screen. `Font.draw`, `FontCache.addText` and `GlyphLayout.setText`
  are each one method for all of Java's overloads. A font whose `FontData` a host fills itself (from Roblox's own fonts,
  say) needs `setGlyph`, the fields `lineHeight`, `capHeight`, `ascent`, `descent` and `down`, and one region.
- **JSON.** `Json.toJson` closes what it writes to, and closes the objects a serializer left open, as Java's does. `toUBJson`
  writes nothing, as Java's: set a `UBJsonWriter` with `setWriter` instead. An IOException is an error whose text begins with
  its name, and `Throwable.isIOException` tells one.
- **HashMap** is for the few of upstream's whose order shows. Everything else keeps a table or an `ObjectMap`.
- **A surrogate on its own** is its 3-byte UTF-8 form in a Luau string. `JavaString.toChars` and `JavaString.codePoints` read
  it, and `Obj`, `Integer`, `Pattern`, `Jval` and `Color` read through them. `Pattern` errors as not yet ported on a back
  reference that would match half of a pair, which no regex of upstream's has.
- **Shared colors.** The dump says which colors are one object: `"static"` names the field of `Color`, `Pal` or a team, and
  `"shared"` is a number. `ContentData` gives such fields the same `Color`, since a data patch of `heatColor.r` changes it for
  every field that has it, as in Java. So never change a content's color in place where Java makes a new one.
- **OS** is a Linux server with one core until a host calls `OS.setProps`.

## The second reading (arc-19)

Every file of `arc/struct`, `arc/math` (with `extensions/g3d`), `arc/util` and `arc/files` that has a module, read whole next
to its Java, but `VectorTable`, whose numbers a script compared. Of the primitive `Seq`s, queues and maps, `LongSeq`,
`ShortSeq`, `ByteSeq`, `FloatSeq`, `LongMap`, `LongQueue`, `IntFloatMap` and `ObjectFloatMap` were read as differences from a
sibling read whole. What it found is held to `arcreading.json` (`tools/extract/VectorsArcReading.java`) by
`SecondReading.spec`, and the pull request lists it. Left as they are, since nothing shows them:

- The structs' own checks raise Java's text for the caller's line, without the exception's class.
- A float parameter that Java rounds as it's passed (`Interval`, `Strings.fixed`, `Ridged`'s frequency) isn't rounded here:
  pass a float.
- `Simplex.rawTiled`'s last digit, which is the platform's sine's. Nothing calls it.
- `Time.update` called by a task that `Time.update` runs: Java then leaves finished tasks in its list. Nothing calls it so.

An array with nulls is a Luau array with its length in `n` (`table.pack`), for `ObjectSet.addAll`, `ObjectMap.putAll`,
`Sort.sort`, `Log.infoList`, `Strings.join` and `Json`. A `JsonValue`'s `toJson` of a null is nil. `JsonWriter.value` takes a whole
number for an int, so a double or a long for a writer with `quoteLongValues` goes to `valueDouble` or `valueLong`.

## Next

The second reading of `src/core/arc/{struct,math,util,files}` next to the Java (docs/LANES.md). Every dialog given to this
lane is in. `LaunchLoadoutDialog` (`game`) can use `SchematicImage` now.

Not this lane's: content info, the database, effects and the canvas (`systems`), the campaign's (`game`), the network's and
the mods' (`mod`), `mindustry/editor` (`defense`).

## Needs

Nothing now.

## Open problems

- git ignores what `.git/info/exclude` lists: a line `upstream` there hides `data/upstream/` too, and new vectors stay
  uncommitted. Check `git ls-files data/upstream/vectors` for them before a push.
- A `HashMap` with nine keys in one bucket of a table of 64 or more errors: Java turns it into a tree there.
