# The roughsprites lane: the sprites, rougher while a client can't keep up

What this lane is for: a client's sprites (`WorldView.show` and `glide`, `Bodies`, `Strides`, `Sheets`, `Stage`) may be rougher where nobody
notices, and only while there is more than a client can show in time. Nothing here touches a server or `src/core`.

## Where it stands

In work: `src/view/Wholes.luau`, a unit of a large crowd as one sprite. Behind `Wholes.on`, which is false.

## How to measure

`tools/crowds/turns.txt` plays one game and draws it one way and then the other in turns, so that nothing but the way differs:

```sh
FRAME=1 MODE=towerDefense WINDOW=911x416 WAYS=exact,wholes timeout 200 sh tools/play/run.sh tools/crowds/turns.txt | grep -E "TURNS|TOLD|WHO|rror"
```
