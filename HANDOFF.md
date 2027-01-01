# Handoff

Where the port stands on 2026-12-31 (UTC). Every session reads this first. The coordinator keeps it current; a lane writes in
`docs/lanes/` ([docs/LANES.md](docs/LANES.md)).

**Part 1 is complete** by docs/PLAN.md's list, and released. The latest release is `v0.1.10` (2027-01-01 UTC), a small one after
`v0.1.9` (`97f5a21b7`, a player's first minutes, and speed in every state of the game). **The work on speed ended with it**, by the owner's word:
what is left is under "Open problems". What shows that Part 1 is complete:

- No file is `todo` or `partial`: 1,105 tested, 34 ported (upstream's own tests, and interfaces and small classes), 39
  replaced and 86 skipped, each with its reason (`port/status.json`).
- CI passes: upstream's own tests, the port's specs, the content parity with nothing pending, and some 300 parity scenarios, with
  one or more for each block class, each AI type and each unit type's weapons. The worlds' hashes and the scenarios are the same on every run.
- The demo place builds, and `docs/API.md` has nothing "To come".
- What still says "not yet ported" in `src/` was read through on 2026-12-23. It guards corners of Java's library that nothing
  here uses (zip64 archives, some of a pattern's classes), or a class that isn't ported, of which there is none left. All 156
  calls of the net have code, and all 36 languages their names and numbers.

## Done

- **Every upstream file in scope is settled**: 1,264 of 1,264 (`PORT_STATUS.md`), since #322.
- M0 to M14: the port, held to Java by vectors (`data/upstream/vectors/`), the content dump, upstream's own tests and some 290
  parity scenarios, with at least one for each block class and each AI type (`tests/Parity.spec.luau`).
- M15, the public API: worlds, rounds of Hex PvP and Tower Defense, intents, snapshots with deltas, maps, saves, content
  packs and schematics (`docs/API.md`).
- M16, the Roblox layer: the demo place's server and client. It was played in Roblox Studio on 2026-12-23, from inside its
  client: joining, building, waves, the campaign on both planets, custom games, the map editor, schematics, saves, a
  round of Tower Defense, Hex PvP alone, a sandbox server with a processor and its logic editor, a round of attack on
  Glacier to its end, building by touch at a phone's size, and a server held up by 30 and 50 ms a Heartbeat, which kept its
  60 ticks a second.
- M17: the bench (`bench/README.md`), native code where it helps, and its check in CI.

- **Where a client's frame may end** (in v0.1.10): within a snapshot and between two bullets, effects, fires or puddles (#867), and longer pieces
  while Roblox itself starts (#874, off with the attribute `RodustryRests` = "before"). Neither has a proven gain of frames or of a start's seconds.
  One piece of 403 ms in #867's own count, with a busy PC, was never explained.
- **Speed in every state** (2026-12-30 and 31, in v0.1.9), by trains of pull requests of which each was measured in Studio by turns against `main`; what brought nothing
  there was left out, however good its counts were. The numbers are in `docs/lanes/` (states, dialogs2, bases, belts, units, crowds, music, start):
  - Trains 1 to 6 (#795, #811, #817, #829, #832, #844): puddles, walls and belts as few parts, layers for dialogs, a map of the planets that is a picture, crowds on a client,
    battles behind a menu that are made ahead and come with their floor (their images are asked for one after another, #847), texts made ready.
  - A dialog shows in the frame that opens it, and a press goes first in a fight (#851). A list that is scrolled is one frame that moves, what hums is asked by turns, and
    sets that were large once are let go (#854). What is in sight is asked once (#858). The small map's marks of places under attack are told of what changed alone (#868).
  - A server's save is written beside its game, of one tick, for the game's own and for a host's (#853, `writeSave` and `writeCampaign`).
  - A client's belts are worked out and drawn from lists as a server's are, a base that falls turns derelict a hundred buildings a tick, the licenses come some paragraphs a frame,
    a mark on the small map is one object, and a start can say where its seconds go (#877, attribute `RodustryMarks`).
  - A belt that rests relies on none that stands still outside the view: before, items were lost or doubled in a client's picture there (#880, `BeltSeen.spec`).
  - What Roblox charges for, measured in an empty place: a decal whose Transparency, Texture or ZIndex changes 7 to 11 µs, one whose UVOffset does 7 to 23, a part that is
    moved 1; 3,000 hidden parts that lie in a cell in sight 1.1 ms a frame, far away nothing. An object that moves in a ScreenGui has all of it laid out anew.
  - Measure with the graphics card awake: under Studio's small load a laptop's may stay at a tenth of its clock, and each picture waits for it. And with an empty log: warnings
    of a tool's own cost Studio 5 to 9 ms a frame.
  - Tried, and left out for no gain in Studio: #837, #845, #859, #862, #869, #874. #867 waits for a measurement. Their branches stay.
- **Music in every minute** (#839): `music = "always"` has no pause, the opening's track goes from the first frames, and the next one is loaded 30 s ahead.
- **Who keeps losing a sector** is offered an easier one, and Frozen Forest is lost as in Mindustry (#786). The music's specs are lighter (#787).
- **The first minutes of a player** (2026-12-30, in v0.1.9), after somebody played v0.1.8 and said what was wrong:
  - The map of the planets has no slow frame of its own any more (#770): 13 to 16 frames a second were 60 at rest in Studio. Moving a part in a
    ViewportFrame has Roblox sort all of its still parts anew, 25 to 35 ms; a part in a Model of its own with a Humanoid moves for nothing.
  - The menu in a world leads to the map of the planets and to research, fits low windows, and can hold entries of a place's own (#771,
    `roblox/shared/Entries.luau`). One band at the top beside Roblox's own buttons, and the key under Escape opens the menu too (#779, `roblox/client/Band.luau`). In a low window
    the small map gives way to the blocks, and the boxes and hints at the bottom share one place (#783, `roblox/client/Foot.luau`).
  - While a dialog is open, what lies behind it is acted and drawn twice a second (#774, `src/view/Panes.luau`).
  - A sector that is lost can be started again, nothing leads back into a dead world, and a captured one says where to go
    and what to research for it (#776, #782, `src/view/NextSector.luau`). What an objective says can be read where its place isn't on the screen, as in Frozen
    Forest in a small window (#781, `src/view/Signs.luau`).
  - What takes long is spread over frames: a map that grows (#772), schematics, rules and unlocks (#777).
  - Music within seconds of a world's beginning, if the place says so (`music = "always"`), and on the loading screen (#775).
  - Boxes and lines meet at their corners (#773). At night the pools of light are smooth, there is no bright border, and a place can set
    a least light (#778, `leastLight`).

  Played in Studio on 2026-12-30, all of it but #774 and #783: a new campaign from its first second, the way on to Frozen Forest, its night, giving up and starting again, the capture, each dialog,
  a base of 560 buildings and 100 enemies in it. 60 frames a second, but for the map of the planets while it is turned (39) and over that base (37).
- **A unit that walks into view no longer ends the picture** (2026-12-30 UTC, in v0.1.8): a unit that strolled out of view with
  another ability than a repair field, such as a pulsar's plates, failed each frame of the client from the one in which it came into view, and
  the world stayed black. In v0.1.4 to v0.1.7. Seen in Studio at wave 28 of a survival map; `src/view/FarUnits.luau`, `tests/view/UnitSteps.spec.luau`.
- **A world behind a menu** (2026-12-29, in v0.1.7): the mode `"show"`, four battles that go on by themselves (`src/core/modes/Show.luau`, `ShowScenes.luau`,
  `ShowConfig.luau`), the server's option `backdrop` with `server:look`, and a client that only shows the world (`roblox/client/Backdrop.luau`).
  A tick of all four takes 8 ms under Lune on the laptop.

## Next

1. **60 frames a second for a player**, the owner's goal. In Roblox Studio on a good laptop, viewport 911x416, on 2026-12-24. The first
   column of numbers is v0.1.2, the second the ninth batch (#530), the third the tenth, with paced frames (#517) and kept units (#510):

   | frames a second | v0.1.2 | #530 | now |
   |---|---|---|---|
   | a small quiet world | 60 | 60 | 60 |
   | the fight's world at its core, the fight out of view | | | 60 |
   | a fight of 121 units and 36 turrets, 55 units in view | 27.8 | 32 | 41 to 48 |
   | Serpulo 27 at the core | 25.6 | 57 to 58 | 60 |
   | Serpulo 27 at its most crowded spot, tile 520, 54 | 10 | 40 to 43 | 58 to 59 |

   The laptop's speed drifts by the hour, up to twice as slow. So only what was measured in turns within one run can be compared: in the
   same runs, whole frames in place of paced ones had 33 in the fight, 54 to 60 at Serpulo 27's core and 47 at its crowded spot. What made
   the difference: sprites as Decals (#495), what nobody sees stands still on a client (#503), units cost half (#500, #516), the interface
   in panes, each drawn when it is due (#501), and a game's frame in slices beside the screen's (#517).
   What is left is the fight. Of its paced frame, 22 ms, the script has 8.5 and Roblox's own render thread 13, of which 7.7 are there
   without any world. The interface costs nothing. **How many parts move isn't what costs**: legs drawn as labels of one part (#550, left
   out) took 30 in 100 of them away, and in turns within one run the fight had 30.3 frames against 29.9. Neither the kinds of changes nor
   the number of images matter either (#502). **Nor do draw calls or what lies over what** (#555, a trial in Studio, left out): with one image
   for every sprite there are 95 calls for 595, and 42.0 frames for 40.9; with sprites a quarter as large 41.9. With every second sprite
   gone 46.7, and with none at all 52.1: then a frame still takes 19.2 of 24.5 ms. So what is open is our own script (`WorldView.show` is a
   third of it) and how many sprites there are. That the parts of what glides take turns (#554, left out) gave nothing.
   **The fourteenth batch**, each part in turns within one run in Studio: an effect as one sprite and not 5 to 30 (#568) gives the fight 50.1
   frames for 46.4, and its slowest hundredth take 30 ms for 39. Kept lasers (#570) give Serpulo 27 at tile 520, 54, zoomed out, 42.9 for
   35.8. A fight at night (#571) costs what one by day does, 44.0 and 43.5, where it was 37.6 and 48.5. **A crowd was far off**: with 400 units,
   277 in view, there were 14 frames a second and 42 ms of script, on a busy PC. **With the fifteenth batch** there are 26.5 and 17.6: what is
   under a mech is one sprite (#584; without it, in the same run, 22.4 and 23.1), and `WorldView.show` takes 3.6 ms where it took 16.5
   (#576). What is largest now is Roblox's own render thread: 18 ms there, 12.8 in the fight of 121 units, 7.7 without a world. It doesn't
   go by what moves: with nothing gliding it still has 17.0 (#586). So what counts is how much stands on the screen.
   Two trials by turns in the same crowd say what is left (#591, #592): a unit's body as one sprite 31.3 frames for 26.8, insects without legs
   33.6, both 37.0. Moving a part costs the render thread nothing, while a hundred sprites a frame that change their part of an image or their
   color cost about 1 ms. On a late client the world is drawn less often (#594): 26.7 frames for 20.6.
   **With the nineteenth batch**, where eight or more of a type are in the picture, an insect's legs and a unit's body are one sprite each
   (#599, #602): in turns within one run on a warm laptop 33.5 frames for 22.1, 350 draw calls for 1,029, and 42.1 with the steps for a late
   client. #600, which has a sprite change its part of an image less often, gained nothing in Studio and stayed out.
   In the usual fight of 121 units they are 53.1 frames for 50.7 (script 6.1 ms, render thread 11.6). Sector 27 holds 60 at its core and at its
   most crowded spot, 95 in 100 of its frames within 20.5 ms. What is left for 60 is that fight: some 2 ms.
   **A late client gives the game less of each frame** (#620, `Share`), in turns within one run: the usual fight has 57.7 frames for 54.0 (script 5.1 ms
   for 6.1, 99 in 100 within 23.4 ms for 24.4), sector 27's most crowded spot 59.3 for 54.2, its core 60 either way. The game's own frames are 32 ms
   apart in that fight for 26, and what moves glides on in between. Who presses or drags something has the whole budget.
   **Its server under attack** (a hundred units that shoot at its most crowded place, server and client on one laptop) has 53 to 58 ticks a
   second with the twentieth batch (#565, #597), 44 to 48 before (one run after, two before). The longest update of 20 s takes 99 to 114 ms for 130 to 156.
   **A flight over sector 27** at 24 tiles a second (#611): our script takes 7.3 ms at most in 95 of 100 frames where it was 9.0, and 9.5 in 99 for
   11.8. The frames themselves stay at 57 a second, 29 ms in the slowest hundredth: the script isn't what makes those long.
   **What the longest frames of a flight are** (#615's trial in Studio, one run, nine switches in turns): not the floor, which costs as much
   painted as left out. It is what stands on it: 53.5 frames a second and 31.7 ms in 99 of 100 as it is, 58.5 and 23.8 without the sprites. In the
   longest frames 500 to 2,300 parts move at once, and the two longest (58 and 51 ms) made over 300 new ones.
   **Those are fewer now** (#621): a chunk's blocks come into the world by and by, levels stay as the camera goes, and tanks change their image without new
   parts. The same flight, in turns in one run: 57.1 frames a second for 55.2, 99 in 100 within 25.8 ms for 30.5, the longest 35.4 for 53.8.
   The usual fight ran at 59.7 with it. A picture may not grow high for this: the camera is a perspective one at 400 studs, so what lies high is drawn
   further out. `Levels` bounds it, and `KeptFrames.spec` holds that.
   **In the Roblox app itself**, on Roblox's own servers (2026-12-25 UTC, a private place without upstream's sprites, 1536x864, the same laptop):

   | | frames a second | 99 in 100 within, ms | script, ms | server's update, ms | updates a second |
   |---|---|---|---|---|---|
   | the usual fight, 121 units | 60.0 | 20 to 21 | 6.5 to 6.6 | 9.5 to 9.9 | 60 |
   | a crowd, 401 units | 52.5 to 55.1 | 31 to 34 | 14 to 15 | 29 to 30 | 25 |
   | sector 27, its core | 60.1 | 20.8 | 5.8 | 23.6 | 37 |
   | sector 27, its most crowded spot | 59.6 | 22.3 | 6.2 | 22.1 | 41 |
   | a flight over sector 27 | 60.0 | 23.3 | 6.2 | 22.2 | 38 |
   | the first 3 s after a jump there | 54 to 57 | 53 to 74 | 7 to 10 | 21 to 23 | 40 |

   One run each. The servers were two machines, and the fight's was the slower (the same loop took 41 ms for 26). All had 60 ticks a second. **Not yet measured there:** upstream's sprites, a phone, several players.
   With "Allow Mesh / Image APIs" off the crowd had 41 to 43. A published game may make no images until its owner allows it: each one errors when it is used, and after 300 such frames
   the client sent its player away. `Editable` tries the first one, and the game goes on without them (`Editable.spec`).
   **Roblox runs no native code at the moment.** On its servers, three runs, and in Studio 0.751 a loop with `--!native` or `@native` is as slow as without, also in an almost empty place. Lune's native code has it ten times
   as fast. Roblox's staff wrote on its forum that they had to switch it off for a week in July 2026, and on October 30 that servers, Android and Studio's plays have it, so it will most likely be back. Until then
   what counts on a server is interpreted time, and #630, which marks the 410 functions that are worth it in place of 145 modules, waits.
   **A jump of the camera** (a respawn, a tap on the small map) to a place not seen before (#625): the floor is whole after 0.2 to 0.4 s near and 0.9 to 1.6 zoomed
   out, where it was 0.2 to 0.6 and 1.5 to 1.8 (one run each, at different times). All that is seen is baked at once, and the sprites are read ahead. The jump still has some seven frames over 50 ms,
   and one of 100 on average: 400 new sprites come in a frame at most (#628). What is left of it is Roblox's.
   **A server in sector 27 is the largest thing left** (Studio, interpreted, one player who does nothing, 2026-12-25 UTC): an update takes 32 to 46 ms in the first minute and 50 to 78 after four to six,
   so there are 25 updates a second and later 12 to 18, each of them for as many ticks as passed. The buildings have 82 in 100 of it at first, 1,750 of 14,833 awake; later 2,300 to 2,700 are, and
   the enemy's factories have made 60 units. After the fifth minute it grows no more. **No single thing is behind it** (#635, `docs/lanes/longsector.md`): more of the base has work to do, and more units fight. Nothing that was found
   takes 5 in 100 off it, so with interpreted code such a server stays at 12 to 40 updates a second, each for as many ticks as passed. Two things would change that: native code on Roblox again, or cheaper updates for whole families of
   buildings, as #633 has them for liquids (crafters and drills next, 4 to 5 in 100 by estimate). `tools/bases/long` plays such a game, and `pair --from` goes on from any minute of it.
   **Liquids there cost less now** (#633): some 1,000 routers, bridges, pumps and extractors that only pass liquid on do just their flow, from a flat list. The new way was turned on and off in one game in Studio, seven to
   eleven minutes in, 14 rounds of 4 turns: 56.6 to 51.9 ms an update (0.87 to 0.97 of it in each round), and the buildings' part 41.7 to 37.5. In the first six minutes the same by turns of 10 s, 70 to 66 with more noise.
   Lune's measurement from the start of the game has 0.85. `docs/lanes/update27.md` says why nothing else there is worth 5 in 100.
   **Open, and small:** a secret name of upstream's (Serpulo's sector 27) is in Canadian syllabics, which its font has and Roblox's doesn't: a player sees ten Roblox logos in "Sector ... lost!".
   **A long fight in sector 27** (#612, 600 units in six waves, five minutes, the camera going round): the client's memory comes back to
   373 to 386 MB each time that Roblox collects, also after the fight. One run with the fix, none without it.
   **Fixed on the way:** eight snapshots failed to be read in #615's run (`IdleSync`, a building whose boost had ended on the server but not yet on
   the client). `IdleSync.spec` has it. It wasn't seen again in the five minutes above, which may not have met the same case.
   **Entering a place** (#619): the maps and their pictures, some 435 to 505 KB, come once the menu is up, and never to a player who joins at once. In
   Studio they came 3.4 s after the menu without a long frame. A list of maps asked for at once opened 2.4 to 2.6 s after the menu, and its button
   gives up. Joined at once: playing 2.4 s after the menu, no map asked for.
   **Power and logic on a server** (#617, #618): the bench has 5 to 9 in 100 less time for Hex PvP and for 300 processors, sector 27 next to nothing.
   In Studio panels, battery and graph follow a light that a world processor changes in every update, and a processor's message is the same on the client.
   **A unit inside a building of a hex that is lost** (#613), two players in Studio's local server, four times in one round: with Java's bare
   `killed()` a dagger that is gone stayed on both screens in one of two, with the fix in none of two.
   **A new round of Hex PvP** (two players, Studio's local server, four rounds each): both play 1.5 s after `startRound`, where it was 3.7 before
   #563, #564, #577, #589 and #593, and each has their name, team and core. **Sector 27** is on the screen 22 to 26 s after the client's first line, where it was
   30 to 40; 7 s of that are the tries at a data store that an unpublished place doesn't have. Its client's memory is level over 17 minutes.
   **Several cores** (#637, the probe `tools/cores`; Studio 0.751, 8 cores with 16 threads, two runs): Actors do run at the same time. Four do 50 ms of work in 13.4,
   eight do 123 in 16.7, and there are 16 at once at most. But a frame waits for them: no ordinary event comes while one works. An Actor begins 0.1 to 0.2 ms after the code that sent it a message, its
   answer comes with the next Heartbeat, and 1 MB costs 0.3 ms to send. So work that is split over several within a tick gains, and moving one thing to one Actor doesn't. How many cores a server
   of Roblox's has isn't measured yet.
   **All units go through one loop** (#641, `Ranks`), and their AI asks nothing twice. In Studio, interpreted, a crowd of 401 units costs its server 16.5 and 17.3 ms an update (two runs) where the main before it
   has 21.0 (one run between them); by turns within one game the loop alone has 0.77 of the mean, less in each of ten rounds. In Lune the crowd has 0.84, the usual fight 0.87, Hex PvP 0.91, Tower Defense 0.90.
   Their trees, pushing and aiming take less too (#644), and **a rounding to Java's float costs half** (#638: `vector.create(x, 0).x`, with no third number; `Rounding.spec` fails if a module of `src/` has one).
   Both and #640 together, in Studio in turns with the main before them, two runs each, in ms an update of the server: the fight 5.48 and 5.61 before, 5.27 and 4.83 after; the crowd 14.2 and 18.1 before, 13.6 and 13.6 after.
   **Who joins stops the server for what is written, and the packing goes on beside the game** (#640, `src/net/WorldJobs`, `world:packets(id, enough)`). In Studio with two players the longest update as one is sent sector 27 is
   515 to 621 ms where it was 1,292 to 1,721, and the updates of the five seconds after it take some 20 ms more. In a new round of Hex PvP it is 62 to 67 ms. `docs/lanes/entry.md` has what is left of it.
   **Drills, crafters, generators and landing pads have their updates done from a list on a server** (#664, `WorkFlow`), as pipes and unloaders do. In Studio, sector 27, by a switch within one run, an update takes
   0.94 of its time (28.5 ms for 31.0 in the middle). `tools/agree` played it for 102 made-up worlds and 134,000 ticks, and nothing differed. Menders, domes and bridges would give 1 in 100, so they stay as they are (#666).
   **What a join writes of the map is kept for the next one** (#653, `MapBytes`, `Tiles.kept`). In Studio a second player's world in sector 27 is written in 224 to 251 ms where it was 400 to 484. Whoever changes a tile's floor, overlay, block or building has to tell it (`Tile`'s setters do).
   **Three more things a slow client does less of.** A calm unit in view has one update for each picture, and the repair fields of a frame ask once who is hurt (#673, `FarUnits.ONCE`; over the crowd 0.94 of the script in a container). A late client's turret that has a target looks for a better
   one once a second (#675, `Turrets.late`, `Turrets.seldom` for a comparison; 0.95 over the crowd, nothing in sector 27). The small map's units are one step of its list (#672, `Panes.DOTS`; 0.95 at 10 frames a second). Each has a switch that works while the game runs. In Studio on 2026-12-25, over the crowd of 401, 14 short turns of each in one run, the script of a frame against its round's mean: with all three 0.94, without `FarUnits.ONCE` 1.04, without `Panes.DOTS` 1.04, with `Turrets.seldom` 0.86 and without it 0.96. So about a tenth each, but the laptop's noise is half of that: with none of the three it read 1.01.
   **A round of PvP in the fog no longer ends when somebody leaves while it waits for the other team** (#674, `Connection.disconnect` sends the last packet itself). In upstream and here, who joins such a waiting round with fog is thrown out after 20 seconds.
   **Two tools hold the shortcuts to what they stand for.** `tools/mirror` (#661) plays a server with clients and holds what each player sees to what the server has. `tools/agree` (#670, `docs/lanes/agree.md`, a small part of it in `tests/Agree.spec.luau`)
   plays a world twice, with every shortcut and with every building updated in full. They have found eight faults so far: #656's two; turrets at rest that changed their ammunition too soon, told processors old values or aimed behind a unit that a shield pushed out (#660); a phase
   conduit that could stay without power after its other end was built again (#662); a drill, a generator or a crafter that went on as if it had liquid after its last drops (#668); an extractor that showed too little water for a minute after a player came to it, and a map on which
   the fog of the team one has left was open (#667, both on clients).
   **Five places where the port played on otherwise than Java** are mended (#681, each with a scenario): crawlers that never drowned with their middle on a rock, missiles of a resting
   scathe, a turret with a nearly empty tank, what rests as several buildings go at once, and the pathfinders' clock where ticks differ in length. `check seldom`, `check saves`, `fights.luau` and `programs.luau` in `tools/parity` found them (#685).
   A factory at rest hears at once what a processor says that units cost (#679). A belt that comes out of the fog isn't empty on a client any more (#686). Vents and trees on the border of two squares of the floor are whole (#678), and units of a crowd keep their team's
   color in a hit's flash (#677). A hundred build plans of a client that half came to nothing were blocks that only the server had unlocked, with `quietUnlock()` (#684): upstream does the same, and `unlock()` tells the clients.
   **`tools/sight`** (#671, `docs/lanes/sight.md`, a small part of it in `tests/roblox/Sight.spec.luau`) draws an instant twice, with every short way of the client and with none, and compares them pixel by pixel. It found the three of #677, #678 and #683, and in 1,200 looks nothing else.
  **The planets** are drawn as upstream draws them (#691 to #694, found the same way): the sectors' icons, the arc from one sector to another, the atmosphere's light over the dark sectors, and a chosen sector without its sides showing through. A core that lands or starts keeps its size on the screen, with clouds up to its edges (#696, #697). `tools/sight/globe` and `tools/sight/launch` hold both to upstream's shaders and sprite batch (#698).
  A payload conveyor in view no longer uses up the white images that units flash with (#690). A turret at rest tells the fog of its next ammunition's range in the next update (#695).
   **The walk over all buildings** of an update holds 1 to 2 in 100 at most (#659, `docs/lanes/walk.md`), and is left as it is.
   **A slow client keeps up with the server's clock** (#654, `Longer`, `LongFrames`; `Longer.LONGEST = 4 / 60` turns it off). A frame that comes late holds all the time that went by, up to 16 ticks, and the player's own unit and the belts have it in parts of four.
   In Studio, over the crowd of 401, a client held to 8 to 11 frames a second has its clock at 0.89 and 0.91 of the server's where it was 0.49 and 0.64. The player's own ship flies 305 and 357 units in two seconds, as on a fast client (314 and 353), where it flew 164 and 135.
   Nobody has walked along a wall with it yet, nor played it on a phone.
   **A belt that is turned as it comes to the view turns once, and a force projector shows whether its shield is up** (#656).
   **Sliding a crowd's sprites gave nothing** (#655, not merged): by turns 32.0 and 39.1 frames a second with it, 33.0 and 37.1 without. A crowd's world is drawn anew only 5 to 6 times a second in Studio (`Slow`), so new pictures a second are what to raise there, and the
   units' own update is the largest part of the script: 6.7 of 20 ms.
   **The units of a crowd are drawn in one loop** (#652, `Pictures.join` and `spread`, `DrawList.File`; `Stage.FILES = false` turns it off). In Studio a crowd of 401 has 42.0 frames a second and 9.8 ms of script where main has 37.5 and 38.8,
   and 12.0 and 11.5 ms; the usual fight gains next to nothing there. What is left of the crowd's script, by shares: the units' own simulation 30 in 100, moving sprites 44, the interface 13.
   **Who goes straight into a world asks for it before the interface is made** (#651, `HostNet.ahead`). In Studio, where server and client share a core, the first level comes 0.2 s sooner on average of two runs each, which is within
   what they differ by; the lane has 0.4 to 0.7 s of 4 in Lune. **The interpreter's own costs** (#649, `bench/instructions.sh`): calls, searches, globals and constants hold nothing that gives 3 in 100.
   **An autosave stops the game for its writing alone** (#643): in Studio a campaign's save in sector 27 stops its server for 388 to 409 ms where it was 1,739 to 2,227, and the rest, 1.1 to 1.2 s, goes on in slices after the updates.
   **Unloaders have lists as routers and pumps do** (#645, `UnloadFlow`), and **a building hears of its neighbors once as a world is loaded** (#647, `Neighbors`; a client's trees get what is near its camera, `Waiting`).
   In Studio, sector 27, updates of one, two and three ticks take a mean of 20.3, 25.5 and 28.5 ms where main has 23.0, 27.0 and 31.5 (two runs each, in turns), and the world is there 8.8 and 9.6 s after the client asked
   for it where it was 10.4 and 11.1. **How to measure a server that is late**: with `world:step(n, n)` of a fixed n. Its own updates grow until they fill the time, and ms a tick are some 15 whatever the code costs.
   **What a building's update costs around its own work** (#639, `docs/lanes/dispatch.md`): 14 of 48 to 58 ms in sector 27, in seven parts, none of which can give 4 in 100. Three changes were tried and left out.
   **Lanes at work on speed since 2026-12-25**: `works` (crafters, drills, unloaders), `crowdserver`, `rounding`, `parallel` (several cores) and `entry` (joining) for servers, `recipes`
   (drawing) and `thin` (slow phones) for clients. `dispatch` is done.
   **Twenty lanes worked on it on 2026-12-24**, each with its own files and scene, beside `pace`, `retained`, `hud`, `horizon`,
   `clientunits`, `memory` and `network`. A client's: `light`, `sheets` (draw calls), `sparks` (effects), `overlays`, `spikes` (long frames),
   `phones`, `arrive` (the time until one can play). A server's: `hexserver`, `tdserver`, `bigfights`, `paths`, `belts`, `flows` (power, liquids,
   logic), `bullets2`, `native`. Both: `targets`, `collide`, `unitcost`, `garbage`, `crowds` (300 to 800 units). Each brings three
   pull requests at most, of 3 in 100 of its scene or more, and writes down what it tried without one.
2. **Friends around the game**, what a place on Roblox wants. A place can let players in who only watch, has an Invite button, friends
   first in the list of players with their pictures, says a line to a player (`server:tell`), and has a screen for the seconds between
   Roblox's loading screen and the game's (`docs/API.md`). New
   are values under a player's name (#529), the game's texts with Roblox's larger Text Size (#534), Reset Character and Reduce Motion (#535), and voice as a
   place's option (#536), which nobody has heard yet. Two real clients on one server were tried in Studio on 2026-12-24: watching, playing again,
   values under a name and a line to one player work. A gamepad alone plays the game since #540, tried with a stand-in for one only.
   A server refuses a pack that can't be as it starts, by the pack's name (#508).
   And what the soak found (#539): a guest could end a campaign's game with `/votekick`, what was unlocked was lost as a rule changed, and a
   titan without hydrogen never shot again. Belts that come into view have on them what the server has (#549).
3. Several real players at once and a real phone are still to be tried. A few simulated players and Studio's simulated phones were.
4. What a game built on this port finds wrong in it is fixed here, with a test.

## Required checks

`main`'s branch protection should require these CI jobs: `format`, `lint`, `types`, `test`, `test-2`, `test-3`, `build`,
`tracker`, `content`, `content-again`, `parity` and `bench`.

## For the person

- Tower Defense: may the path end at the core's edge, so that three of the core's sides are free to build at (`TowerConfig.coreSides`,
  off; `docs/lanes/modes.md` has rounds played with it)? In Hex PvP it is decided: a player's first core is open to attack from the start.
- Sounds and music: decided on 2026-12-25. The owner took 15 of Mindustry's 16 tracks, the one sound that may be used, and
  Rodustry's own effects for the rest ([LICENSES.md](LICENSES.md), `data/sounds/terms.json`), and has put the 23 files on Roblox. Its
  moderators passed them all. The ids are in no repository: `build/sounds.json`, which has them, has to be kept. Still open: what people think
  of the effects, which nobody has listened to yet, and whether to ask Anuke about the other sounds.
- The name: decided on 2026-12-25. The game says Rodustry wherever upstream's texts say Mindustry (`src/view/OwnName.luau`), and
  "by Jlore Studios". Its credits say that it is built on Mindustry, by Anuke and contributors. The main menu shows the name in letters of our own
  drawing (`tools/upload/wordmark.luau`), if the place's images are packed after this.
- Who may kick, ban and skip waves on a server: `ServerStorage`'s attribute `RodustryAdmins` takes user ids, and names
  nobody until they are filled in.
- The sprites have to be uploaded to Roblox before the demo place shows any (`tools/upload`).
- Drawings on logic displays and canvases can't pass a text filter: a published game allows them or not.

## Open problems

- `Simplex.spec`'s `rawTiled` is off by 1 ulp on ARM Macs and on Windows, whose math library isn't Linux's. On Windows,
  `Integer.spec` and `JsonValue.spec` each fail one test over the text of an error. CI, on Linux, passes them all.
- A frame's work that runs for ten seconds without a pause is stopped by Roblox. Long loads call `Threads.rest()`.
- A client has 80 MB for all the images and meshes it can edit, together.
- **Belts in sight can stand still on a client** while they run on the server: in a base that is one piece of more than 1,500 belts and
  routers (`Horizon.MOST`, since v0.1.8), the farthest rest, and once they are full all before them back up. The mend is small: a belt
  that hands on to one that rests loses the item instead. Not begun.
- Roblox's own part of a frame is most of what is left in a fight. Of 23.4 ms with 300 units over a base of 1,469 buildings, Present takes
  7.3, our scripts 9.2, Roblox's other work 4.6. So 14 ms are there without a line of ours on that laptop, and 60 frames a second can't be
  had there. Also: a moved part wakes its cell of 128 studs with every part in it, hidden or not; a decal told another image, offset or
  transparency costs 7 to 23 microseconds; and `debug.profileend` once more than begun writes a warning each time, 3 to 7 ms a frame.
- Measured once more with the PC quiet, v0.1.9, server in its own process, over 1,469 buildings: 300 units 47 to 51 frames a second, 200 51 to 53, 100
  55 to 58, 50 58 to 60; our scripts 7.4 to 7.8 ms a frame at 300. The largest single costs there are moved parts and the start of sounds.
- **Zooming far out over a very large base** (5,977 buildings): all slow frames are "show the world", one piece of 14 to 50 ms without a place to
  rest, and Roblox takes 20 to 60 ms more after it. Once the parts were made, a flight there has 56 to 60 frames a second. Not begun.
- Numbers from Studio say little while the laptop's graphics card sleeps, or with the PC over about 55 % busy. The client's work in
  milliseconds says more than its frames.
