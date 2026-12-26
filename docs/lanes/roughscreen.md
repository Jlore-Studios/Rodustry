# Lane: roughscreen

See [LANES.md](../LANES.md). What the interface may show a little late, rounded or shared while a client has much to do, and what that saves. It goes on from [hud.md](hud.md) and
[interface.md](interface.md), whose ways all show the very same picture. This lane needn't, for what is unimportant.

It began on 2026-12-26, on `main` at c593d9ec.

## Where it goes

A container, interpreted, `tools/crowds/wave.txt` (401 units), 911 by 416, `FPS=10`: a frame has some 21 ms of script, and `Screen.turn` 4.7 of them, 22 in 100. One pass of the interface, which comes in every
second frame, in ms: the small map 2.5 (0.96 drawing, 1.54 showing), the other panes that show the same again 2.4 (0.8 acting, 1.5 drawing), and the scene around them the rest of 6.7. The coordinator's 6 ms a pass in
Studio is the same.
