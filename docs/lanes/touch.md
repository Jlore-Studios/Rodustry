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
- Slice 3, `lane/touch-04-hands`: `/break` of Tower Defense is about the building that a phone's player tapped last.
- Slice 4, `lane/touch-05-rebuild`: the prompt for a text is no wider than the screen, and shows all of a longer message.

## Decisions

- A phone has no pointer: what the server knows as one is where the finger was last, which is on the chat's button when a
  command is written. A command about a place takes the last tap instead, and says so if there was none (`Game.taps`).
- Upstream takes 20 pixels for a tap that isn't a drag yet, 7 to 10 points of a phone. `GestureDetector.tapScale` makes them
  10 points on every screen with fingers: Roblox doesn't say how many pixels a point has.

- A finger that is taken away (the window loses the focus, Roblox's menu opens) is lifted where it was, as upstream's
  iOS does with a cancelled one. Android forgets it without a word, and its game keeps shooting until the next touch.
- The prompt shows a message of several lines without its title: there is no room for both above a small phone's keyboard.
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
- Breaking by taps and by a drag, and its confirming. A line that pans the camera at the screen's edge. A second finger that
  ends a line as it lifts. A pan that turns into a pinch and back, with either finger. Shooting that goes on with a second
  finger and ends when any lifts. A drag that begins on a panel, beside its buttons, pans the camera. All as upstream.
- Dying, looking around while dead, and coming back. A turret taken over by two taps, shot with, and left by the portrait. A
  mega that picks up a building and drops it, by a long press.
- A sign: its pencil, the prompt, the text. The chat's prompt keeps its buttons when the window loses the focus.
- The list of players: a tap on a picture moves the camera there once. Three taps ping.
- Scrolling the list of blocks picks none. A block's info.
- `check()` of the HUD with plans, a sorter's items, the core's, commands, and folded, on 667x375, on 851x392 with a notch and
  on 1024x768. The HUD's texts and toasts, and the first minute of Hex PvP, Tower Defense and the campaign's ground zero. The
  texts in the world can run off the screen, as upstream.
- The panel that saves and turns a schematic shows again for later plans, once one was built. As upstream.
- 11 seeds of 40 rounds of random fingers, up to three, with the focus lost at times: nothing is stuck, and no frame fails.
  `input.down` can stay true, without effect. As upstream.
- `MobileInput` line by line against `MobileInput.java`, every branch on `mobile`, and `InputHandler`'s taps, selections and
  commands.
- Rebuilding what was destroyed, by the copy button, the wrench and a drag, and a factory's rally point: on 844x390.
- A finger that shoots while another opens the chat, and lifts before the prompt closes or after it.
- The HUD on 390x844 (held upright, which upstream allows too) and on 568x320, where the blocks are 24 points wide. Erekir's
  first minute on 667x375.

## Next

- Nothing is left that is known. What only a real phone shows is in the pull requests, under "To try in Studio".
