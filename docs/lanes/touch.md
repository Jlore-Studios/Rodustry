# The touch lane

Playing with fingers: the world, the HUD and the hands. The lane `screens` has the dialogs and menus.

## How to look

- `PHONE=small sh tools/play/run.sh - out.png` plays the demo place's server and client with fingers, and takes scripts line
  by line from its input, so that one game serves many of them (a script takes a second). `tap`, `swipe`, `pinch` and
  `finger(n, x, y)` are the fingers; `player.uis.WindowFocusReleased:fire()` is a call that comes in. `check(name)` lists
  what a finger can't touch well, `photo(name)` with `node tools/play/picture.js draw <folder>` shows it. It needs the packed
  sprites (`sh tools/sprites/run.sh`; run it again if Maven Central refuses a download).
- Maven Central answers Gradle's burst of requests with 429, and Gradle then remembers what it was refused as missing. A file
  in `~/.gradle/init.d` that puts Google's mirror (`maven-central.storage-download.googleapis.com/maven2`) in its place
  helps, after `rm -rf ~/.gradle/caches/modules-2/metadata-*`.
- `player.world.warnings` has the frames that failed. The script goes on after one, so look there when something is odd.
- `tests/roblox/Touch.spec.luau` has the whole client with fingers, `Host.spec` what Roblox's events become.
- A pixel here is a point of the phone's: upstream's numbers of pixels are for screens with two or three to a point.

## Done

- Slice 1, `lane/touch-01-coming-back`: the timers run again after another app was in front, a finger that Roblox takes away
  is let go of, and the prompt for a text has all the touches.
- Slice 2, `lane/touch-03-finger-distances`: a finger that keeps still is where it is, not over the button touched before;
  and a tap turns into a drag after 10 points in place of 20.

## Decisions

- Upstream takes 20 pixels for a tap that isn't a drag yet, 7 to 10 points of a phone. `GestureDetector.tapScale` makes them
  10 points on every screen with fingers: Roblox doesn't say how many pixels a point has.

- A finger that is taken away (the window loses the focus, Roblox's menu opens) is lifted where it was, as upstream's
  iOS does with a cancelled one. Android forgets it without a word, and its game keeps shooting until the next touch.
- One prompt for a text at a time. A second one cancels the first, whose asker hears so. Android would put one on the other.

## Looked at and right

Played on 667x375 unless it says otherwise.

- Pan, pinch in and out, and their limits.
- A block tapped in the list, plans tapped into the world, one tapped again to take it out, one dragged elsewhere, a line
  by a long press and a drag, and the plans confirmed and built.
- The core's and a container's items: all by a tap, one by holding, dropped into a container by dragging from the unit, and
  thrown away beside it. The panel can reach below the screen, and moves with the world. As upstream.
- A sorter's item, a bridge's other end, a node's link, and a tap elsewhere that closes each.
- The chat's prompt, a command in it, and its answer.
- The HUD and the menu on 667x375 and on 851x392 with a notch: nothing is under Roblox's bar or outside the safe area.
- The HUD's buttons are 30 points high, upstream's 48 units. On Android they are 32.
- Mining by a tap, and a tap elsewhere that ends it. Shooting by a long press, toward a finger that moves, and its end. A tap
  on an enemy, and the target the game takes by itself.
- Commands: one unit by a tap, several by a long press and a drag, orders, the queue, and the panel. A tap on the panel stays
  its own.
- A unit taken over by two taps, led by moving the camera, and back into the core by two taps on it.
- A schematic by dragging over buildings, moved, turned, mirrored and built.

## Next

- Respawning, breaking, signs, spectating, several fingers, and 844x390 and 1024x768.
