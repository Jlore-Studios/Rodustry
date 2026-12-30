# The corners lane: lines that meet

A player wrote that the boxes don't fill in their corners when they build. `Lines`, `Fill` and `Drawf` are as upstream has them, and so is every
corner in the draw list. What opened them was the way the world is shown: under a perspective camera, where what lies higher is drawn further out
from the middle of the screen. Each side of a box, each segment of a circle and each dash had a level of its own, over whatever lay beneath that side
alone. One level is a twentieth of a pixel near the screen's edge, and a base under one side of a box is dozens.

## What is there now

- `SpriteFrame`'s option `together` (WorldView sets it; the interface has no such camera and doesn't): plain rectangles and triangles that are drawn
  one after another, near each other, wait and are laid on one level, over what is beneath any of them. A line in another color over them, as the
  yellow one in a gray one, is a level higher as a whole. An image, or anything else that isn't a plain shape, ends the group, so the order stays.
- A half clear ring of up to eight sides has its ends cut as upstream's, so that no corner is seen twice. That takes three sprites for a side in
  place of one, there alone. Everything that is solid takes as many sprites as before, and there are no new images.
- The frame of a block that is being built is drawn around it, side after side, so that it is one group on a large block too.
- `ScreenBackend`: two pieces of a nine patch (`Tex.button`, the panes) could round the edge between them to different pixels where it lay on a
  half, which left a gap of a pixel or a pixel that both cover. Such an edge goes one way now (`TIE`).

## Looking at it

`lune run tools/corners` draws 18 shapes in every stroke, angle and zoom, on whole pixels and between them, with and without a heap of sprites under one
side, and compares the pixels at their corners with what upstream's batch shows. Its first lines list its switches: `BEFORE=1` shows them as they
were, `PICTURES=1` writes pictures. `tests/roblox/Corners.spec.luau` holds a part of it, the frame of a building site, the edges of force fields and
the nine patches.

## Decided

- Upstream's own corners are the measure. `Lines.rect` and two lines with caps cover each other at a corner in upstream too, so where they are seen
  through they are darker there in both.
- A see-through circle, or any ring of nine sides or more, keeps one rectangle for a side, and two of them cover each other a bit at each corner.
  To cut them would take three times as many sprites.
- A shape that the screen's edge parts may be two groups. Nothing meets there.

## Open

- `block-select` (the corners of a plan and of a selected building) is an image, drawn four times. Its places and turns are right to the pixel. Whether
  Roblox blends the outermost half pixel of such an image away can only be seen in Studio.
- Shapes that are drawn as triangles in a force field have a level for each piece of the fill. The edge around them, which is what is seen, is one group.
