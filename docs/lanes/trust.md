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
2. `lane/trust-02-costly-asks`: small asks that took the server a second or more: a command that names one unit a thousand
   times, a processor's code asked for a hundred times a second, a thousand plans deleted among thousands.
3. `lane/trust-03-tower-defense`: in Tower Defense only a block's builder takes it down, but a plan that waited, a unit
   told to pick up blocks and a processor's unit did too. And one player could fill everyone's chat with votes.
4. `lane/trust-04-others-clients`: a client whose game fails on a packet is out of it, so what the server passes on must
   not make it fail: a unit that picks up a block unseen, and half of an emoji. And the specs with made-up packets.

## The made-up packets

`tests/hostile.luau` makes them, from a seed: intents of every type that upstream's calls give, right, nearly right or
spoiled, and a world with every block and unit to aim them at. A new intent needs its name in `hostile.INTENTS`.

- `tests/api/Hostile.spec.luau`, at the API: nothing is thrown out of an intent or a tick, a third team that can't be shot
  down keeps its player, buildings, configs and items, and asking for items makes none.
- `tests/roblox/Hostile.spec.luau`, the whole place: also bytes that are no intent, and the whole client of a player beside
  them, who is given all that the server sent her.

What looking for more takes: other seeds (`seed % 5 == 1` has fog), more rounds, and a look at the options for other rules.
Take a check out of the server to see that they notice. `Groups.build` has only buildings that update: a team's
`data().buildings` has all.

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
- Tower Defense's `BuildGuard` is asked for a plan, a break and a pick-up by hand, by any tile of a block. Configuring and
  rotating another's building, and taking its items, is open to the whole team, as upstream has it: docs/PLAN.md limits
  taking down only.
- The campaign's intents need `con.owner`.
- `Texts`: what a config of bytes inflates to has a budget, a text in a processor, plan, launch, menu or command is filtered
  or stays out, and what waits for the filter is bounded.
- What each intent costs, over and over (Lune, a 300x300 world): the dearest left are a processor's program (15 ms, at most
  25 in 6 s by upstream's interactRateLimit) and a command to a thousand different units (37 ms, 13 at once, then 1.6 a
  second). `finalBatch` is always true for an intent, so nothing stays in `queuedCommands`. `ControlPathfinder` lets go of
  the fields of targets that nobody goes to any more.

- `configure` of every block and `TypeIO`'s readers: some 75 seeds of the made-up packets at the API, and some 20 with a
  bystander's client (in a dozen it opened the buildings' windows too), found nothing but what is under Done.

## Still to look at

- The campaign's intents, `CampaignStore` and `CampaignNews`, `Packs` and `Files`: how much and how often.
- Made-up packets in the modes of our own and in a campaign.
- What waits in `Game` while a world loads, and players who never say that they have it (`connectConfirm`).
