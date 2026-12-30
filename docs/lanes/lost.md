# Lane: lost

What comes after a sector of a campaign on a server is lost, given up or captured. Upstream's way out
is its main menu, which a server's campaign doesn't have: a player who gave Ground Zero up stood in a dead world.

- **Lost** (`GameOverDialog`, `OwnedCampaign.lost`): the owner's first button is Start Again, and the second the map of the
  planets, only if there is another sector to go to (`OwnedCampaign.elsewhere`). As long as the world is a lost one the dialog
  comes back whenever no other is open, so no way out of the map or the menu ends in it. Guests have it without the buttons that choose.
  Who joins a lost world has it at once.
- **On the server** (`src/api/Campaign.luau`): the objectives and markers of a lost world go at once, for everyone. Four seconds later it
  stands still. A client counts upstream's three by the game's own time, which must not stop before.
- **Start Again is a launch** as the map makes it: with upstream's loadout screen if a base reaches the sector, else with a core
  alone. The campaign's rules decide, on the server.
- **What is next** (`src/view/NextSector.luau`): the box over the bottom of the screen, for the owner alone, after a capture. It names the
  open sector that wasn't landed on yet, or what the closed one that follows still needs, by name even where upstream's map has ???.
  Planet Map opens the map there. Research opens the tech tree at the first thing that is missing, or at what leads there
  (`ResearchDialog.showAt`), as long as something is. Upstream's hint about launching rests meanwhile (`HintsFragment.rests`), and in a
  window so narrow that the box would lie over a hint, all do.
- When the first sector's objectives end, a line only says to hold out: they end before its last wave. On the map, sectors that are open
  and new have a border that pulses.
- All of it is off where no server's campaign is played: upstream's own dialogs, held to Java's by the vector specs, stay.

The specs: `tests/api/CampaignLost`, `tests/roblox/LostSector` (the owner), `LostSectorGuests` (who comes along, or later) and
`NextSector`. `tests/roblox/losing.luau` has the server play first and then shows each player's client what it was sent.

The box lies between the unit's buttons and the blocks to build, clear of both at 911x416 and on phones of 720x360 and 844x390.
To see all of it without Studio: `MODE=campaign OWNERS=Ana sh tools/play/run.sh <script> <picture.png>`, with `say("Abandon")` in the menu.
