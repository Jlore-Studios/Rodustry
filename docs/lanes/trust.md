# Lane: trust

What a player with a changed client can do to a server and to the others on it. On Roblox a client can be made to send
anything, at any time, as often as it likes. This lane goes through each thing a server takes from one, makes a fault
happen before it counts as one, and fixes it with a test that fails without the fix. Where ours does what Java does, it is
right, unless Roblox makes it worse: a server has 10 seconds a script and little memory, and runs on one thread what Java
gives to others.

## The way in

`Intents` (a remote) → `roblox/server/Link` (bytes only, their size and rate) → `Game.take` (`Plain.decode`, the bucket
`acts`) → `Texts.pass` (the text filter) → `World.apply` → `src/api/Intents` (types, sizes, finite floats) →
`Remote.handleServer` → the methods of `NetServer` and `InputHandler`, with `Administration.allowAction`'s filters.

Besides it: `RodustryKept` and `RodustryKeep` (a player's files, `server/Kept`), `RodustryPacks`, `RodustryFiles` and
`RodustryPrinted`.

An error in a tick makes `Game` give up the round for everyone, so that is the worst a client can cause; next is work that
takes long, since all share the server's one thread.

## Done

1. `lane/trust-01-files-and-admins`: a player's files can't keep the server busy, and who is no admin any more has no
   admin tools on their next visit.

## Looked at, and right

- `Link`: takes buffers only, 65,536 bytes at most, 120 a second and 131,072 bytes a second.
- `src/api/Intents`: NaN, infinity, numbers past a float, fractions, ids that are gone, unknown fields and lists over 1,000
  are refused. Intents before joining, after a kick and while a world loads do nothing or wait.
- `Remote.handleServer` always has the connection's own player: none can name another.
- `InputHandler`'s remote methods, from `takeItems` to `unitClear`, and `NetServer`'s `clientSnapshot`, `adminRequest`,
  `clientPlanSnapshot`, `requestWorld`, `connect`, `connectConfirm` and the commands for votes and `/sync`: line by line
  what Java checks. Java checks no distance for `tileConfig`, `rotateBlock` and `buildingControlSelect` either.
- `PlayerComp.handlePreviewPlans` has a limit, and preview plans hold no text.
- `Kept`: packets after a player left, whose files they are (by `UserId`), names, sizes and how many. Asking for the first
  chunk again and again packs 4 MB each time, but 200 at once are 0.6 s, and one a second after that.
- `GameFiles.forClients` lets no other path through.
- The campaign's intents need `con.owner`.

## Still to look at

- What `requestBlockSnapshot`, `commandUnits` and `deletePlans` cost, over and over.
- `configure` of every block, `TypeIO`'s readers, texts that others see, `BuildGuard`, votes, the campaign.
- A spec with made-up packets of every kind.
