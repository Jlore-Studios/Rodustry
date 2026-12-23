# Lane: ai

See [LANES.md](../LANES.md). Java's vectors for this lane come from `tools/extract/VectorsAi.java` and
`tools/extract/VectorsAiInput.java`, into `data/upstream/vectors/ai-*.json`.

## Done

1. **`lane/ai-01-controllers`: every controller.** `AIController`, the 17 AI types and `RtsAI`, whole. `UnitCommand` gives
   each command its AI. What calls `Call` stays partial until it lands.
   - Proof: `ControllerVectors.spec`. 418 controllers, of every type but `NoAI`, on unit types, weapons and rules drawn at
     random, run for 90 ticks on a small map whose units and buildings change each tick. 40 `RtsAI` teams give orders the
     same way. Every call on the unit, every field and every draw from `Mathf.rand` is held to Java's to the bit.
     Java's run drives upstream's own `Call`; the spec stands in for it.
   - `Controllers.spec` has what no drawn case reaches: the defaults, `NoAI`, `CommandAI.afterRead`, a type with no
     commands, and `RtsAI`'s core units. Every branch runs but `RtsAI.handleSquad`'s empty squad, which its caller never
     gives.
   - 34 of 39 random mutants failed the spec at first. One survivor was a real gap (`BuilderAI` dropping a plan another
     player breaks), now covered. The other four move a comparison's exact edge, which random floats don't land on.

2. **`lane/ai-02-units`, on slice 1 and `lane/bullets-02-damage`: the real `Units` and `Predict`.** The cases' units are in
   a real `Groups.unit` and really move, so predictions lead them. `UnitCommand` and `UnitStance` give their text and
   their icon's character. All but `CargoAI`, `CommandAI`, `MinerAI` and `PrebuildAI` are tested now.
   - Proof: the same 458 cases, and `ai-text.json` for the text. 20 of 21 new mutants failed; the last one showed that no
     test filled `CommandAI`'s queue, and `Controllers.spec` does now.

3. **`lane/ai-03-paths`: `ControlPathfinder`.** `CommandAI` calls the real one, held to Java by the same cases. It has no
   pull request of its own: slice 4 is stacked on it and contains it.

4. **`lane/ai-04-input`: `InputHandler`'s remote methods.** Every `@Remote` method, `createItemTransfer`, and the
   chunked orders, called through `gen/Call`. That settles the last four AI types: `CargoAI`, `CommandAI`, `MinerAI` and
   `PrebuildAI`. `QueryEachable` is `lane/liquids-04-drawing`'s, copied, and slice 5 tests it.
   - Proof: the 458 cases of slice 1 now run the real methods, and `ai-remotes.json` has 112 cases more: 6,720 calls to
     all 38 methods, on units, buildings and players in every state, with nulls, orders to cancel and pickups at the
     edge of reach. The last 32 cases are a hosted game, whose admins (the real `Administration`) refuse some of what is
     asked. Events, effects, items, liquids, orders, formations, what the admins are told, refusals and draws are held
     to Java's to the bit.

5. **`lane/ai-05-placement`, on slice 4: the rest of `InputHandler` but its drawing.** Plans, lines, schematics in hand,
   flushing, rebuilding, taps, configs, mining, repairs, item drops, payloads, control groups, commands, `checkUnit`,
   `update` and `updateState`.
   - Proof: `InputHandler.spec` and `ai-input.json`. 120 cases, each a real world with real blocks, buildings and units,
     and a real handler that takes 70 random operations. Its plans, its fields, its selections, its calls to the
     fragments, the plans the admins are asked about, the world's events and the draws are held to Java's to the bit.
     Probes stand for the player, the pointer, the scene, the renderer and the three block fragments.
   - `ControllerVectors`' units are real ones now, with only what `VectorsAi`'s probes override on top.
   - About 600 random mutants in five batches. Each gap a survivor showed was covered. Those still alive drop a rounding
     step that is exact here, unset a field that starts as nil, or leave out a check that is made again later.
6. **`InputHandler`'s drawing, `add` and `remove`** (`lane/ai-06-drawing`, stacked on `lane/ai-05-placement`).
   - `VectorsAiInput.java` writes a second file, `ai-input-draws.json`: 40 worlds of 30 steps, each an operation and then one
     of 12 drawings, from the same seeded stream on both sides. The file holds some of each drawing's commands, and a hash of
     every command's name and colors.
   - The same file has the handler's place in the scene: `add` and `remove` with and without a scene, with a second
     handler, and what reaches the handler from presses, drags and two fingers.
7. **What waited for the ui's `Fonts` and `Icon`** (`lane/ai-07-text`): `drawSelection`'s text, the icons of a looping
   payload order, `showSchematicSave`, and `getIcon` of `UnitCommand` and `UnitStance`, which are whole now. Their keybinds
   are `Binding`'s, set in `loadAll`. In `InputHandler` only the three fragments it makes are missing.
8. **`DesktopInput`** (`lane/ai-08-desktop`), whole. `VectorsAiInput.desktop()` gives a handler 50 updates in each of 40
   worlds, by seeded keys, axes and flags of the scene, the interface and the game. `VectorsAiDesktop.java` has what it
   builds: the hints, the schematic's controls and the buttons over the blocks. `tests/inputs.luau` holds the world, the
   stand-ins and the log that the specs of the input share.
9. **`MobileInput`, and the last paths of `InputHandler` and `SettingsMenuDialog`** (`lane/ai-09-mobile`), all whole.
   - `VectorsAiMobile.java` takes 40 worlds through 50 steps each: a state, a gesture, an update and a drawing.
     `VectorsAiDesktop.java` has the touch buttons, step by step.
   - About 1,200 random mutants of `MobileInput`. Those alive drop a rounding that is exact here, unset a field that is nil
     already, or leave out `onNewPlan`, which no block of upstream's overrides.
   - A phone's setting for the keyboard makes a `DesktopInput` or a `MobileInput`, and `communityservers` fetches: the
     "settings" case of `VectorsArcDialogs.java`.
10. **Speed for `mindustry/input`** (`lane/ai-10-input-speed`). `lune run tools/frame/input` measures a real handler in the
    states a player can be in, with the modules compiled as the bench's "server" does. Most cost under 1.5 ms a frame. 400
    belts in hand cost a phone 21.4 ms of drawing and now 13.8, since `validPlace` is asked once for each plan where
    upstream asks three times in one drawing. A line of belts takes 15% less on both.

## Decisions

- **A gesture's `touchDown` is `touchDownGesture`** on a handler. Java has two overloads, ints from `InputProcessor` and
  floats from `GestureListener`. The detector's listener is a small table that forwards to the handler, in its `handler`.
- **`add` takes out only the first processor that is a handler's**, as upstream's does, so a second handler added before
  the first is removed leaves one of the first's behind.
- **`unit.controller` is a field**, as the entities lane's `UnitComp` has it, and `setController` its setter.
  `player.unit(unit)` is `player:setUnit(unit)`.
- **`Call` only runs the method.** Nothing is sent. In a game that isn't hosted that is all upstream's does.
- **Names that clash with a method** (CLAUDE.md, rule 3): the fields are `targetField`, `fallbackField`, `commandField` and
  `commandQueueField`. A controller's `unit(Unit)` is `setUnit(unit)`.
- **`instanceof` an entity interface** is `EntityProcess.is(x, "VelComp")`.
- **A case in `VectorsAi.java` is one stream of draws.** The spec makes the same draws in the same order. To find where
  the two part, set `STEP` to 1 in a copy of the Java file: the log then keeps every row.
- **A pooled `PlayerAction` keeps some fields**, as upstream's `reset` leaves them, so a hosted case empties the pool first.
- **What a remote case can't ask for**, since upstream throws or never ends on it: `pickedBuildPayload` with no unit (its
  sound needs a place), and units that carry each other in a ring.
- **`InputHandler` loads `Binding` with its first handler**, not with the module. Key bindings read the settings, and
  whatever only wants `QueryEachable` or a remote method may have none.
- **`InputHandler` is a class** whose instance is `Vars.control.input`, and its remote methods stay functions of the module.
  The field `allPlans` is `allPlansField`, `removeSelection` with a flag is `removeSelectionBool`, and the fragments
  (`inv`, `config`, `planConfig`) error by name until the ui lane's are set.
- **What upstream carries over** between cases has to be reset by hand in both files: a line's rotation, `Tmp.v1` (which
  `canDropPayload` reads before anything sets it) and the handler's own fields.
- **`texts()` runs last in `VectorsAi`.** It makes a `UnitCommand`, which joins the content that other cases draw from.

- **A static that upstream works out from `mobile`** as its class loads (`playerSelectRange`) is read when it is used. A
  module here can load before the game knows that it is on a phone, or after another spec said that it is.
- **What `Core.app` is told to run** waits in `MobileInput.spec` for a frame that never comes, as it does in Java's tests.
- **`DesktopInput` and the clock.** Java's `Time.millis` can't be set, so a time is either far ahead of it or 0, and the
  log only says whether an update changed it. The spec's clock stands still.
- **What the net can be** in those worlds: a host or a client, never both, and a client is active. Upstream's `Call` runs
  the method on neither side of a state that can't be.

## Next

Nothing that this lane can do alone. A schematic in hand is still the dearest thing in a client's frame (10 ms on a desktop
and 14 on a phone for 400 belts), and what is left of it is in other lanes' files.

## Needs

- **distribution or liquids:** `Autotiler.buildBlending` asks `blendsBuildPlan` 14 times for a belt's four directions.
  Asking once for each and keeping the four answers took 2.3 ms off a phone's 400 belts when tried. Buildings use it too.
- **world:** `Build.validPlaceIgnoreUnits` takes 24 us for a belt with the profiler on, a quarter of a plan's cost.

## Open problems

- `FlyingAI` reads the end of `targetFlags` as Java's trailing null. A content pack whose list has no null can't say so
  (for the mod lane).
