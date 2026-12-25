# Lane: entry

How long it takes until one can play, and what a player who joins costs the others. It goes on from [arrive.md](arrive.md) and [network.md](network.md). Roblox runs no native
code at the moment, so every number here is interpreted (`AS=none`), in a container.

## Measuring

```sh
AS=none lune run tools/arrive/server serpulo-27          # what a server stands still for as one joins, as it saves, as a world is made. BY=function too
AS=none lune run tools/hexserver/moments full-5          # the same in a round of Hex PvP
MODE=campaign SECTOR=serpulo-27 sh tools/arrive/run.sh   # a client, from its first line of code. arrive.md says more
```

`WorldView.show`'s time in the step "until the player is there" is mostly `PngReader`, which stands for Roblox's own reading of images: it isn't ours.
