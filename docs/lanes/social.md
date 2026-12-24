# The social lane

What a player meets of Roblox around the game, and of others in it: how they come in, invites, the list of players, their
stats, and what of Roblox's own features the client uses or gets in the way of.

## Working here

- Branches `lane/social-NN-name`, a pull request each, from `main`. What is new is an option of the server's or of the
  messages (`docs/API.md`), off unless a place asks for it, or something that any place wants.
- `src/core` stays upstream's. New code goes into `roblox/`, `src/api` and `src/view`.
- Read the current page of an engine's class before using it: `https://create.roblox.com/docs/reference/engine/classes/Player.md`
  is one as plain text.
- To see somebody's first minute in a campaign of a server's:
  `MODE=campaign OWNERS=Ana STRAIGHT=1 WINDOW=911x416 sh tools/play/run.sh script.txt out.png`, with `PHONE=small` for a phone and
  `LOCALE=es-es` for a language.

## 1. A campaign's server that begins at once

- No option was needed. With `straight` an owner whose campaign has nothing yet is in Ground Zero as their game has loaded
  (seen in Studio by the coordinator, and held by `tests/roblox/Beginning.spec.luau` on a small window and a phone).
- The texts of the objectives' markers were one line in the world, half of it under the list of blocks. `src/view/Signs.luau` breaks
  them into lines and moves them beside the interface, the shortest way, while their marker is on the screen.
  `MapObjectives.drawText` is its hook. `Beginning.spec` has every such text of Ground Zero and Frozen Forest in all of upstream's
  languages, at six places of three screens.
  - A text that finds no room gets shorter or longer lines, and then letters a fifth smaller, but no smaller than that.
  - Two texts at once go beside each other. A line of the chat can lie on one until it fades.
  - Beyond the edge of the screen a text goes back to its own place, over 15% of the screen's width.
  - Markers of a map's processors are upstream's: they can be anything.
  - It costs 0.06 ms a frame for each text (Lune), of the 0.4 that drawing it takes, and nothing without an objective.
- A phone has no button for the tech tree: it is in the menu. `gz.research` and `onset.research` said "Open the tech tree"
  there, and now begin with upstream's own `hint.research.mobile`, which no game showed.
- The map of the planets asked an owner whose only sector was lost for a planet to begin on. The server's place chose them.

## 2. Invites, and a line that goes away by itself

- `roblox/client/Invites.luau` asks Roblox once, and after a no once a minute while a menu is opened, whether the player can invite. The button is in
  the place of the one for hosting (`PausedDialog.invites`), as upstream has it on Steam, and in the list of players in that of
  Bans and Admins (`PlayerListFragment.invites`), which a client can never press. So neither gets any higher, and the text is
  upstream's `invitefriends`, in every language.
- `"invite"` in `paused` turns both off or on: a place that listed its entries before has no button until it adds it.
- `launchData` is asked on the press (`roblox/server/Invites.luau`, the RemoteFunction `RodustryInvite`): 3 seconds for the place, 5 in all for the client. `friend` is always nil
  so far: Roblox's window has the player choose.
- **The event is `inviteClosed`, not "invited, and how many"**: the second parameter of `SocialService.GameInvitePromptClosed` is "no longer
  populated; an empty array" (create.roblox.com, December 2026). A reward goes by `GetJoinData().ReferredByPlayerId` of who comes.
- `server:tell` waits for a player as `say` does, in the same queue, and is shown by `roblox/client/Toasts.luau`: between the boxes at the top, three
  at most, 160 letters each.

## 3. The list of players

- `PlayerListFragment.knownOf` gives what the host knows of a player: friend, picture, and what asks them to be one. `roblox/client/Friends.luau` is
  that for Roblox: `IsFriendsWithAsync` once for each when the list first shows them, `rbxthumb` for the picture, which costs no request of
  a script's, and `PromptSendFriendRequest`. `PlayerFriendedEvent` and `PlayerUnfriendedEvent` keep it right.
- Who is who goes by the attribute `RodustryName`, which the server sets: display names aren't unique, the world's names are.
- The list is made anew three times a second, and a press that lasted over that came to nothing, for Votekick too, as upstream. Now it stays while
  a button of it is pressed.
- Not there: **Watch**. The watch lane makes the client's side of watching and this list's button with it.

## 4. Between two places

- `roblox/first` runs in ReplicatedFirst and can require nothing: the rest of the place isn't there yet. So the attribute's name is in it and in
  `roblox/client/Arriving.luau`, and `Arriving.spec` holds the two together.
- `Arriving.done` is called after the client's first frame, which draws the loading screen, and by `Waiting` as it shows its text. If the client
  never gets that far, the script takes the screen away itself after 90 seconds. A kick's window is Roblox's, over all of it.

## 5. Events for goals and badges

- `src/api/Built.luau` listens to upstream's `BlockBuildEndEvent`, `UnitCreateEvent` and `UnitChangeEvent`, and changes nothing in the game. Blocks are counted for
  60 ticks and told by kind. A block costs a table's increment, and a world where nobody builds one comparison an update.
- Whose a factory is goes by upstream's `lastAccessed`, a colored name, compared with those of the team's players. A save doesn't have it.
- `everCaptured` is `SectorInfo.wasCaptured`, or captured now: a sector without enemies is captured without that.

## 6. Nobody plays under an advertisement

- `roblox/server/Presence.luau` runs what it is given once `Player.Presence` isn't `Loading`, and at once where the engine has no such property.
  `Game.enter` waits for that before it asks `isAdmin`, `isOwner` and `mayEnter`, so to every part of the server such a player isn't there yet.
- The attribute `RodustryHeld` is true on the `Player` meanwhile, and while the place's functions think. The client gives up on a world that
  doesn't come in 30 seconds (upstream's `dataTimeout`), and doesn't count while it is set.
- There is no limit of the server's own: Roblox says `Connected` after a few minutes of a device that never reports.

## 7. Values with names, and Roblox's own list

- `Server.setStats` writes `leaderstats` (`roblox/server/Stats.luau`), and the client reads them from there and from nowhere else (`roblox/client/PlayerStats.luau`),
  so those that a place makes itself are shown too. The list looks at them as it is made anew, three times a second while it is open.
- They stand under the name, at three quarters of its size, in one line and on a phone in two: beside it a phone's row has no room, which is 350 points wide with up to three buttons.
- `robloxList`: Roblox opens its list whenever it is enabled, also one that the player had closed, and draws it over the minimap. So it is enabled with
  the first Tab, by the hook `PlayerListFragment.instead`, and never disabled. After that Roblox takes the key itself, and HostInput leaves out what Roblox has
  taken. On a phone it is enabled as the player enters a world. **None of this can be seen without Studio.**

## 8. Roblox's setting Text Size

- Roblox draws every text larger for players who chose so (`GuiService.PreferredTextSize`), also a TextLabel of the game's, and there is no way out but
  `TextScaled`. Each of the game's letters is a label with a place of its own, so they would run into each other. `roblox/client/TextSize.luau` measures what
  Roblox adds and gives it the size that comes out right. For players who chose nothing that is one comparison for a letter that moves.
- The game doesn't take the setting for its own size: its layout goes by UI Scaling, which players have in the game's settings.

## 9. Roblox's own menu

- `roblox/client/OwnMenu.luau`: **Reset Character** (`ResetButtonCallback`) gives a new unit from the core, as V does, since there is no character to reset. With
  **Reduce Motion** the view doesn't shake, whatever the game's own setting says.

## 10. Voice

- Option `voice`, `"everyone"` or `"team"` (`roblox/server/Voice.luau`). Roblox's own voice comes from characters, and there are none, so nobody heard anybody.
- The server makes each player an `AudioDeviceInput`, wired to one `AudioDeviceOutput` in SoundService, and says by `SetUserIdAccessList` who may hear it: never the
  player themselves. Teams are looked at once a second. No client has a part in it.
- The two properties of `VoiceChatService` are the place's to set in Studio, since nothing says that a script may do so while the game runs. The server warns.
- Seen by nobody yet: it needs two people with voice in a published place.

## 11. A gamepad

- `roblox/client/host/Gamepad.luau`: before, somebody on a console couldn't press Play. The right stick moves a pointer of the game's own, and the rest are the mouse's
  buttons and the keys that upstream begins with, so `src/core` knows nothing of it. The list is in `docs/API.md` and in `Notices.gamepad`, which
  each player sees once.
- It is made at the first sign of a gamepad, and shown once a player uses one. Whoever moves a mouse has that back at once.
- Who only watches has `WatchPad`'s buttons instead, and this one only opens the menu. In the menu it is the other way round.
- `tools/play/pad.txt` plays what a console player does most in the first level, with a hand that sees the pointer 0.2 s late, and counts. Three hands,
  1920x1080, and what each took before and after slice 12:

  | | Before | Now | |
  | --- | --- | --- | --- |
  | A conveyor from the menu | 2 presses, 3.0 s | 4 presses, 1.3 s | The D-pad chooses, from any place. The same block again is one press |
  | A line of 9 | 1, 3.1 s | 1, 2.7 s | The pointer doesn't come from the menu |
  | The next one turned, and placed | 2, 1.0 s | 2, 0.9 s | |
  | A built one, turned | 3, 1.3 s | 3, 1.2 s | |
  | Ore by hand | 1, 1.4 s | 1, 1.4 s | |
  | The research, opened | 1, 1.7 s | 1, 1.7 s | |
  | A node beyond the edge | 2, 4.8 s | 1, 2.8 s | The left stick moves the tree |
  | All of it | 12, 16.3 s | 13, 12.0 s | At 1280x720 it was 17.2 s and is 12.8 s |

- The D-pad's keys are upstream's own for choosing blocks (arrows, comma, period). What it did before (the map, pause, clear, hold) is with Y held.
  In menus it goes from button to button, `roblox/client/host/Buttons.luau`, which looks for them only when it is pressed.
- That the pointer is drawn to what it is for shows in no number: with `WAY=pointer` that hand takes 16.1 s for all of it. It aims well by itself, and
  whether a player's hand has more of it has to be felt. A faster pointer (2 heights of the screen a second for 1.3) was tried: what it saves on a
  long way it loses on a short one.
- The pointer is drawn to a button only while the stick leans slowly toward it, and in the world to none that it isn't on: building beside the menu
  would be a trouble. Nothing of it runs for a mouse or a finger.
- Keys that the player bound otherwise in the game's settings aren't followed: a button presses the key, and not what it is for.
- A game for fingers (a phone or a tablet, also with a gamepad) takes none: it has no pointer.

## What Roblox has besides, and what became of it

| Feature | |
| --- | --- |
| Text Size, Reduce Motion, Reset Character, voice, gamepads | sections 8 to 11 |
| Captures and sharing, Roblox's camera button, self view | Left on. The client turns off only what stands for a character or in the way: the backpack, health, emotes, and the list of players |
| Language | The game begins in Roblox's (`Interface.luau`), and players can choose another |
| The screen's insets, notches | `HostGraphics` keeps the interface inside them |
| Background Transparency (`PreferredTransparency`) | Not followed. The game's own panels are part of upstream's look, and most are dark enough to read on |
| Haptics | None. Upstream asks for none (`Input.vibrate` has no caller), so what should shake would be a choice of design |
| Screen readers | Can't work: the game's buttons are drawn, and Roblox knows them only as letters and images |

## Left

- On a television the interface may be small from a sofa. Players have UI Scaling. `GuiService.ViewportDisplaySize` could choose a larger one at first.
- Texts typed on a console go through Roblox's own keyboard for a `TextBox`, which nobody has tried with the game's fields.
- Buttons of the gamepad that players can choose themselves.
- A built block is still turned with three presses, and the research opened with the pointer: no button of the gamepad is left for them.
- Entering while the client still loads would save the time of the world's data. The network lane is at work on both ends of
  that.
