# Lane: thin

See [LANES.md](../LANES.md). What a client in a server's game works out by itself at all, when it is too slow for all of it. [phones.md](phones.md) is about how often such a client
draws its world, [clientunits.md](clientunits.md) and [horizon.md](horizon.md) about what every client leaves out.

The lane began on 2026-12-25, on `main` at ed497b3c.

## The aim

30 frames a second at 6 times slower than the measured laptop in the fight and in the first level, and a clock that keeps up with the server's everywhere.

## How it is measured

`tools/play/run.sh` with `SLOW=6 PACE=6 FPS=real FRAME=1 PHONE=800x360 SETTLE=200` and a scene: the fight (`MODE=towerDefense`, `tools/play/fight.txt`), the wave of 400 units
(`tools/crowds/wave.txt`), the first level (`MENU=1 MODE=campaign SECTOR=groundZero`, `tools/frame/ground.txt`), and sector 27's core and crowd (`SECTOR=serpulo-27`,
`tools/bases/client.txt` and `fight.txt`). Two things make a run mean something:

- **Play 160 ticks before the measure** (`play(160)`). Without it the pictures of legs, bodies and effects are still being made in it. The fight then has 22 frames a second and the clock 0.82, and
  with it 30 and 0.98: this lane went by the first numbers for half a day.
- **Old and new in turns, three of each.** One run differs from the next by a tenth, more where the game's frames are whole.

`FPS=6 BY=function` says what share a part has, and that hardly differs between runs.

## Setting up

- `sh tools/sprites/run.sh` failed with "Could not find ..." for another file each time: Maven Central refuses some requests, and Gradle remembers that. What works: put the `.pom`, `.module` and `.jar`
  that it names into `~/.m2/repository`, where Gradle looks first, and run it again.
- A faster way than that: Google keeps a copy of Maven Central, `https://maven-central.storage-download.googleapis.com/maven2`, which refuses nothing.
