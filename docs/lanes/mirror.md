# The mirror lane: what a player sees, held to what the server has

About fifty lanes made the game fast. This one looks for what that broke on the clients. It finds faults, and makes nothing faster.

## What nobody had held yet

`tools/soak` holds a client's world to the server's, but its clients have no screen (`Vars.renderer` does nothing), and none of
what `roblox/client/init.client.luau` turns on for a real one: `Turns` (`FarUnits`, `Turrets`, `Horizon`, `Shots`),
`Asks`, `PowerGraphs`, `Slow` and `Share`. `tools/play` has all of it, but only for the bases and the minutes that its scripts have.
So what a client leaves out or keeps was never held to the server over long games with everybody busy.

## The tool

```sh
lune run tools/mirror mode=survival players=2 plain=1 minutes=4 every=2 seed=1 plots=10 delay=6
```

`tools/mirror` is the soak (its server, its players who do something at random from a seed, its lost and late packets), whose
clients have a screen. `init.luau` lists what it takes. After each stretch the players pause, and:

1. the soak holds each client's world to the server's (`docs/lanes/soak.md`);
2. **the picture**: what a client draws from what it kept (its trees, cached chunks, shadows, darkness, fog, small map, the standing
   sprites) is held to the same moment drawn from nothing. `sight.luau` does it, `seen.luau` compares the lists and `painted.luau` the
   buffers. It is done as the players pause, and after the camera has jumped to other places at other zooms;
3. **the gauges**: each building in view is read over 7 seconds on both sides, twice (`gauge.luau`): health, efficiency, items,
   liquids, power, ammunition, warmth, belts, directions, shields. What is apart both times, by more than an eighth of what fits, is
   printed. `crowd.luau` counts the bullets, units, puddles and fires in view meanwhile.

`fog=1` gives the world a fog, `teams=1` puts a player into another team after each hold, `waits=9` and `13` are a slow client's, and
`grown=1` prints where each side holds more than after the first hold (`grown.luau`), for what grows over an hour.

`plain=1` gives the last player none of the shortcuts, as a control. `in view, plain too` is wrong for them as well, so it is no
fault of a shortcut. `in view, only with shortcuts` is what to look into. One game is one timeline: a change to the tool or the port
makes it another game from there on.

`tests/roblox/Mirror.spec.luau` is its quick part: two clients draw what they would draw from nothing, and a client that forgets to
draw anew is found out.

For other tools: `painted.new()` keeps the shadows, the darkness and the fog as pixels. `read(list)` takes what each finished list draws into them, and
`compare` and `blurred` hold one to another. `sight.look()` holds what a renderer kept to the same moment drawn from nothing, in any game that has a
renderer of `sight.begin`.

The renderer in it has the numbers of the real one (`waiting`, `ahead`), and floors count as baked: as sprites, the floor's chunks alone made it grow
to 8 GB in ten minutes with three screens. The MB that it prints are flat now: 576, 608 and 605 after 4, 8 and 12 minutes of `hexPvp` with 4 players.

Games without any difference, 2026-12-25: `hexPvp players=4 minutes=12 round=5 seed=61 turnover=2400 delay=6 loss=5` (teams that fall, five rounds,
players who leave and come back), `campaign players=2 minutes=8 round=3 seed=63 turnover=3600` (four sectors), `towerDefense players=2 minutes=12
seed=64 waits=13` and `pvp maps=veins players=4 minutes=8 round=3 seed=62 teams=1 turnover=1800 delay=12 loss=5`.

An hour (64 minutes) of `survival players=2 every=10 round=10 seed=57 plots=10 places=1 turnover=5400 grown=1`, ten rounds and the visits between them: 348, 363,
375, 364, 376 and 356 MB after each ten minutes, and nothing that a client holds more of from round to round. The only two differences were the
open pipes below.

Erekir's campaign (`mode=campaign planets=erekir sector=erekir-10 plots=20 delay=6 loss=5 turnover=3600`), seed 71 with 2 players for 12 minutes and seed 73
with 3 for 8, showed the beam nodes. After that only what is explained below. Then seed 75, 3 players, `minutes=24 every=4 round=8 waits=0,13`:
72 looks in three sectors, nothing. A client holds a fifth more from the second sector on, whose map is 300 by 300 for 256 by 256, and then stays there. `mode=sandbox zoo=1 seed=72 delay=6 loss=5 waits=9`: 42 looks, nothing.

With the client changes of #707 and #713, 2026-12-25: 36 games of 4 minutes, `plain=1 every=1`, seeds 201 to 245, 2 to 4 players, delays of 0 to 12 ticks, some with 5 in 100 lost, a fog, slow
clients, changes of team and players who come and go. Six each of survival, sandbox (three with `zoo=1`), the campaign (three on Erekir), `towerDefense` and `pvp`, and three each of `hexPvp` and
`attack`. 688 looks. 22 games had nothing, and what the other 14 had is in the list below. One of those is left, and is older than the two.
`pvp` and `attack` need `maps=veins`, `glacier` or `passage`: without one they stop at once.

The two scenes of lane smallclient, 2026-12-26. The `circle-shadow` (`mode=sandbox players=2 minutes=3 every=1 plain=1 seed=23 zoo=1 delay=6`, tick 11790) was the tool's mistake and nothing
that a player sees: it is the shadow under the gun of a vanquish that is alive, and it ends 3.4 units below the view. The tool took the box of a round sprite by its turn, so a kept picture's, which is
turned with its unit, reached further than the same one drawn straight. A camera that shakes was another: only one of the two pictures was shaken (`framebuffer`). `tests/tools/Seen.spec.luau` has the
first. The conveyor's items were real, and are the last two of the table below.

Then 20 games of 6 minutes, `zoo=1 every=1`, seeds 2301 to 2310, each in the sandbox and in Serpulo's campaign, with 2 or 3 players, delays of 0 to 12 ticks, up to 5 in 100 lost, some with `plain=1` or a fog, and 3 on
Erekir, seeds 2321 to 2323: 1029 looks, no picture that differs, and in 17 of the 23 nothing at all. What the other six had was traced, and is in the list below. In four of the sandbox's games some looks weren't compared, as a round had just ended.
The sandbox of seed 2305 showed in a first run that a belt which is read loses its last item. It has nothing any more.

What it doesn't look at: `WorldView`'s own sheets for crowds (`Strides`, `Bodies`, `Bursts`), `Glides`, the floor's baked images, and
the interface.

## Found

| What a player would see | Why | Where |
| --- | --- | --- |
| A belt or pipe that they turn within some seconds of coming to it turns twice on their client, and stays that way | The server's answer to `showBuildings` has it turned already and is reliable. The forwarded `rotateBlock` says "a quarter further", was unreliable, and came after it | #656 |
| A force projector's shield is up that is down on the server, or the other way round, for up to half a minute after they come to it | Out of view it stands still, upstream doesn't sync it, and nobody asked for it | #656 |
| What a water extractor, or a drill with water, fills stays half empty for a minute after they come to it: 13 of water in the extractor where the server has 25, and the pipes behind it a third full where they are full there | Out of view it stands still, upstream doesn't sync it, and only the pipes themselves were asked for. It then drank what the pipes had, or filled up from where it once stood | #667 |
| After they change teams, patches that only the other team has explored are open on their map, for good | A client doesn't draw the world in every frame. What was explored in a frame without a drawing waited, and went onto the new team's map | #667 |
| A belt they come to in a game with fog, or after a pause, is empty where the server's has items, or holds what it had when they last saw it, until something comes over it | Two reasons. What was in the fog when they came to it got no answer, and was never asked for again once the fog was off it. And a belt that slept out of view and was woken there counted as live, so it wasn't asked for as it came into view in the same frame | #686 |
| In PvP with fog the round ends for everyone, and a new one begins: a player had left while the server waited for the other team | In a pause a team still has who was in it as the pause began, so the server wrote a snapshot for one who was gone, into a list that the host had taken already | #674 |
| Once a payload conveyor has been in view for about half a minute, no unit flashes white or green any more until they rejoin, and the client gets slower the longer such a conveyor is seen | Its top is cut elsewhere in each frame, and each cut got a pool, a part and a white image of its own. The white images reached their 8 MB, and the pools were never let go of. All cuts of an image from the sixteenth on now share one pool, whose sprites are told their part | #690 |
| On Erekir a bore, a crusher or a furnace stands still and dark, with its beams faded, though it runs on the server, if it is supplied over beam nodes that were built or changed beyond the screen, or in a sector that has just begun. The same of whatever a diode out of view feeds | A beam node ties itself to those it reaches in its own update, and a diode moves power in its own, and out of view they had none. Nodes out of view look around once a tile has changed, eight a frame, and diodes are always live | #702 |
| A belt from a drill that they come to fills up to its end, up to ten items more than there are, though on the server it is all but empty | The drill's belt was blocked when they last saw it, so it stood still out of view with ten items, which it then put onto the belt. The server's had long been rid of them. Only drills on a pipe were asked for | #716 |
| A belt that is blocked has an item less than the server's, or one more, or two on the same spot, from when they come to it until it moves | `Conveyor.read` ends with an update, as upstream's does, and that gave the item at the belt's end to the next one. Upstream's clients read belts only as a world loads, where none has a next one yet. Ours read them as they come into view, and the next one is told by the server what it holds: if it was told after that, the item was gone, and if before, it was there twice. One that rested didn't even hear of it, and moved all its items on as if nothing held them. A belt now hands nothing on as it is read | `lane/mirror-11-shadow` |
| The items on a belt run on into a full one that has just been read, for up to half a second, and then jump back, some onto the same spot | The belt behind relies on the next one to be told. While a snapshot is read nobody is woken, and the next one forgot whom to tell (`Idle.changed`, `wakeLinked`) | `lane/mirror-11-shadow` |

## Looked at and found right, or known

- **A hundred plans queued at once, of which half never stand** (found in a Ground Zero campaign, 111 plans, `cheat`, speed 4.5 and 14).
  Upstream's too, so nothing was changed. The most likely cause is content that the server has unlocked and the client doesn't know of.
  - What happens: the client's `BuilderComp` asks `unlockedNowHost()`, which on a client is `rules.researched`, and drops a plan whose
    block isn't in it, a few each tick. The server knows better and builds what the snapshots bring it meanwhile. Once the client has
    dropped a plan, the next snapshot takes it out of the server's queue too, and what was begun stays a site. `BuilderComp.java`,
    `UnlockableContent.java` and `NetServer.java` do the same.
  - How to get there: `quietUnlock()` or `unlocked = true` on the server. Upstream's `unlock()` fires `UnlockEvent`, which sends
    `Call.researched`. The game itself unlocks blocks only with `unlock()`, so no player gets there by playing.
  - What was measured with `tools/play` (server and client in two processes, the client's input and all, `SECTOR=groundZero`), 111 plans of
    conveyors, drills, duos and walls, 4000 of each item, speed 14: with `quietUnlock()` the client's queue is empty after 2 seconds, 58
    stand, 10 are sites, 43 never began; the same on a phone. With `unlock()`, before or after the rules are sent, or with the rules changed on
    the server alone: 111 stand after 3.5 seconds. In survival on `fork`: 111. At speed 1, 100 conveyors, junctions and walls: 100
    after 30 seconds.
  - With `tools/soak` and all its shortcuts, up to 12 ticks of delay, 10% of the snapshots lost and 1 to 4 ticks an update, speeds 4.5 and 14:
    no plan was dropped that didn't stand.
  - `cheat` has blocks run without power and items, but building still costs items (`infiniteResources` is the rule for that). When the core runs
    out, the plans stay in the client's queue and wait, which isn't this.
  - To tell in a place: on the client, `Vars.content:block("conveyor"):unlockedNowHost()` is false where the server says true.
  - `tests/roblox/PlansInLine.spec.luau` queues 100 plans at speed 14, with late and lost packets, and at speed 1. All stand.
- A pipe beside a source that holds a third on one side and is full on the other, for as long as one looks (hydrogen in the attack game of
  seed 51, ozone in the PvP game of seed 53). The ozone one was traced: the pipe ends in the open, so it is filled to 20 and leaks 13.33 of it each tick
  (`leakResistance` 1.5). Where the source comes before the pipe in the group, 6.67 is left after a tick, and where it comes after it, 20. The order
  is each side's own, in upstream as well. In the survival game of seed 57 a hydrogen
  one and a cryofluid one were traced as well: the same.
- A link or setting that a player makes while their own `/sync` is on its way is missing for them, until it is changed again (a power node of seed 71). The world was
  written before the change, and the server tells everyone of a change but the one who made it (`forward = true`): upstream too.
- A black tile where a world processor stood in the dark (seed 73, 300, 127). It has `forceDark` and isn't static, and only static blocks have the
  darkness drawn anew as they go (`Tile.setBlock`): upstream too.
- Single tiles at the edge of what is discovered that stay black (seed 75: 12 on a map of 90,000 tiles, 3 beside each other at most). The fog is painted as
  polygons of 20 sides and known by tiles as a circle, "not reflected on the CPU" in upstream's words. The tool goes by the largest patch now.
- Units in the fog were counted by the tool as missing (an evoke, a merui). It leaves them out now.
- A building healed by a quad's bomb has up to 15% more health on a client than on the server, or the bomb's edge reaches one there that it misses here, until its health changes
  again (the survival game of seed 32: two for 20 seconds, one at the edge for more than a minute). Each side drops the bombs of its own quad and heals by them (`BulletType.createSplashDamage`),
  and the server says what a building has as its own bomb falls. A client's falls some ticks later and heals once more. Upstream too, and the client without shortcuts had the same two.
- One item more on a belt that is blocked, once a client has been told what it holds (the same game, 27, 37). Items go as bytes, cut toward zero (`(byte)(ys * 255 - 128)`), so the first
  of the next belt is at 0.102 there and not at 0.1. The one behind it then goes on to 0.702, and from 0.7 on a belt takes one more from its side. Upstream too, in the world that
  a client gets as it joins.
- The shadow of a site that was seen, where the building was finished in the fog and hasn't been seen (seed 241, a large power node). A change in the fog draws no shadow anew
  (`TileChangeEvent` in `BlockRenderer`): upstream too.
- Two players who set the same source in the same tick each have the other's setting, and the server one of the two (seed 225). The server tells everyone but the one who made it: upstream too.
- A belt whose `timeScale` is still an overdrive projector's though none reaches it (seed 238). It sleeps, and nothing counts that down: upstream too, and nothing shows it.
- While the game is paused, a belt that the camera is moved to shows what it had when it was last seen (seeds 242 and 243, a team without players in PvP). It is asked for as the game goes on.
- Units far from the view are 60 to 72 ticks behind the server with a delay of 6 (seeds 242 and 243), as `EntityDeltas.FAR` has it. Those in view are 18 behind, which is the delay and one snapshot.
- A turret that comes into view first ends the reload that it stood still in, and drinks for that. Pipes behind it that hardly fill, as their extractors have too little power, are a fifth
  lower for a minute (seed 237).
- Items that a player drops onto a belt are missing for another whose packet was lost (`transferItemTo` is unreliable), until the belt moves or they come to it anew (the campaign of seed
  2301, 121, 62: two items): upstream too.
- Lightning (`bullet 1`) in one of a few looks at a client and not at the server (the campaign of seed 2304). It lives for 10 ticks and comes every 140. Counted from tick 3600 to 5700 the server had 18 volleys, and the
  clients 18, 16 and 17.
- A belt before a duo with an item more than the server's (the campaign of seed 2306, 131, 54): the client's duo took its items at another time, as each side's turrets shoot for themselves.
- A belt that stays blocked before a mass driver, though the server's is empty (the sandbox of seed 2308, 21, 30). The player had just linked the driver, and a snapshot from before that took the link back on their client. The server's
  driver took ten items meanwhile, theirs has them from the next snapshot, and their belts still have those ten: upstream too.
- A processor that two players set within a moment shows each of them the other's code (the campaign of seed 2309): upstream too. Here the server also has code with texts of a player's own wait for the text filter, so the moment is
  longer. 950 ticks went by there.
- Left: an item or two too many on a belt that is blocked (seed 241). Looked at again: the last one there is the 0.702 of above. Where more than `Asks.MOST` come live at once, the rest are asked for 12 to 36 ticks later, and what one of those had gets
  onto a belt that has been told already. To keep them still until their answer is there would need to know which never get one.
- A sprite of less than a tenth of a unit whose turn is old: too small to see (seed 207).
- A liquid source that still holds some of what it was set to before: nothing shows it, and it gives only what it is set to.
- Which item comes next on a belt or router, one item more or less on it, and how full a pipe between two fillings is: each side's own, in
  upstream as well.
- What a crafter or turret out of view holds: it stands still there and is put right every six seconds (`DIFFERENT building's items`).
- What a drill or pump on no pipe holds for some seconds after it came into view: accepted in `docs/lanes/horizon.md`.
- After a change of teams, the new team's walls out of view are missing from the small map until they are seen once: upstream too, as a wall has
  no update that would look.
- Whether the floor under a wall is drawn goes by what stood around the wall when the chunk was drawn, as upstream.
- A node's laser to one out of view comes once the camera has moved by a tile, as upstream.
- In PvP with fog, who joins while the server waits for the other team is thrown out after 20 seconds ("no snapshots"): upstream too, as its
  teams aren't gone over in a pause, and with fog the snapshots go by team.
- Left: a shielded wall's shield that broke out of view shows up for up to 10 seconds. Asking for each of them would delay the belts.
