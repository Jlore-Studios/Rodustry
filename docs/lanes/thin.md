# Lane: thin

See [LANES.md](../LANES.md). What a client in a server's game works out by itself at all, when it is too slow for all of it. [phones.md](phones.md) is about how often such a client
draws its world, [clientunits.md](clientunits.md) and [horizon.md](horizon.md) about what every client leaves out.

The lane began on 2026-12-25, on `main` at ed497b3c.

## The aim

30 frames a second at 6 times slower than the measured laptop in the fight and in the first level, and a clock that keeps up with the server's everywhere.

## Setting up

- `sh tools/sprites/run.sh` failed with "Could not find ..." for another file each time: Maven Central refuses some requests, and Gradle remembers that. What works: put the `.pom`, `.module` and `.jar`
  that it names into `~/.m2/repository`, where Gradle looks first, and run it again.
