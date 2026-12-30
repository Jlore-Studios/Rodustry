# Lane: wire

See [LANES.md](../LANES.md). What a server sends in each state of a game, and what taking it in costs a client. The aim is under 30 KB a second to a
client in every state, less to a phone, and under 1 ms a frame. [network.md](network.md) says how the snapshots work, [roughnet.md](roughnet.md) what
is rounded and what is passed over.

## Measuring

`tools/wire` has a world for each state:

| | |
|---|---|
| `base`, `large` | one base, 2 players; 2,160 buildings, 2 players |
| `sector` | sector 27 of Serpulo |
| `tower` | tower defense at wave 40 |
| `hex`, `hex16` | Hex PvP with 8 players, and with 16 |
| `fight`, `units300`, `units600` | 316 units in 16 bases; a crowd of 300 on the move, and of 600 |
| `show` | a world behind a menu, with no player |
| `watch` | somebody who only watches |

It does what the demo place's server does: units are passed over from 60 on, and snapshots come further apart when a client would get more than
`Game.SNAPSHOT_BYTES` (`--most`; `--host 0` leaves both out). `--entities 1` says what the entity snapshots are of, by field.

Bytes and hashes are the same in every run, so one run is enough: `--as native --seconds 8`.

`--client none` has a client's game take in what came, interpreted as on a player's computer, as `HostNet` does: ms a frame, and entities read in one,
which hardly depend on the machine. It also says which calls had the rest of a snapshot read at once. `--hold 60` has a second's packets come all
at once. `tower` has no client.

## What it is

Bytes a second to one client, with what `Frames` puts around each packet, before and after `lane/fast-wire-01-states`:

| | all | entity snapshots | the most in one second |
|---|---|---|---|
| base | 1,694 to 1,452 | 1,338 to 1,095 | 2,074 to 1,861 |
| large | 4,201 to 3,670 | 2,713 to 2,204 | 5,942 to 5,249 |
| sector | 13,294 to 13,175 | 1,041 to 923 | 14,567 to 14,973 |
| tower | 5,861 to 4,739 | 5,183 to 4,076 | 8,247 to 6,546 |
| hex | 6,254 to 5,059 | 3,942 to 2,752 | 8,285 to 6,677 |
| hex16 | 10,926 to 9,705 | 5,246 to 3,938 | 16,631 to 14,008 |
| watch | 5,103 to 4,311 | 2,791 to 2,004 | 6,791 to 5,697 |
| show | 3,563 to 3,185 | 2,197 to 1,820 | 5,327 to 4,680 |
| fight | 11,093 to 9,603 | 6,747 to 5,003 | 14,701 to 12,903 |
| units300 | 39,010 to 34,884 | 38,526 to 34,381 | 45,533 to 37,581 |
| units600 | 40,667 to 40,890 | 39,930 to 40,118 | 51,942 to 52,946 |

`Game.SNAPSHOT_BYTES` holds the crowds to some 40 KB, so there the smaller units come more often instead: `units300` has a snapshot every 200 ms (276
before) and `units600` every 395 ms (625 before). The world on joining is 4.5 KB for the base, 21 KB for `hex` and `units300`, 37 KB for the fight and 38 KB for `units600`.

## What was done

1. `lane/fast-wire-01-states`: the worlds above, and `src/net/UnitDelta`. A unit that changed went as the bytes that differ, and in a fight a float's
   low bytes nearly all do. Now what goes is what it did: a step, a turn, where it aims, and only those guns that aim elsewhere than the unit and the gun
   before them. A unit takes 21.8 bytes instead of 30.3 in `units300`, and 13.2 instead of 17.7 in the fight. The client still puts together the server's
   bytes exactly. What the form has no place for (plans, a queue of orders, a stance) goes as bytes that differ.

   It costs the client about 1 µs a unit (3 to 4 µs interpreted, in a noisy container): with 1,000 units a second, 0.02 ms a frame.

2. `lane/fast-wire-02-late`: `src/net/Intake`. A snapshot came, and was read, in one frame. Now it is read over the frames until half of the time to
   the next one has passed, a millisecond in each or as much as it takes to be done by then, and the packet with the player's own unit is
   the first. After a second without packets the newest snapshot is read first, and of the older ones only the units that it hasn't. Three runs, the
   middle and all, ms in the longest frame, and the most entities read in one:

   | | before | after |
   |---|---|---|
   | `units300` | 11.9 (6.9 to 12.3), 384 | 3.9 (2.5 to 4.8), 133 |
   | `units600` | 19.1 (one run), 818 | 2.8 (one run), 153 |
   | `units300 --hold 60` | 30.3 (28.3 to 37.0), 1,876 | 3.1 (2.4 to 3.6), 95 |
   | `fight --hold 60` | 14.5 (one run), 373 | 8.9 (one run), 73 |

   What a frame takes on average is as it was, 0.5 to 1 ms in the crowd: the machine was busy. A unit's updates come as regularly as before: they are sent in the same order
   each time. Since the client answers later, a crowd takes up to 5 % more bytes (`--delay 7` for `--delay 3`).

   **Which calls wait.** One that isn't in `HostNet.APART` has the rest of the newest snapshot read before it, and the older ones dropped: what takes a unit
   away without its id would leave it there for good if a snapshot from before came after it. Add to `APART` only what has nothing to do with units, or
   goes by a unit's id and has it remembered as gone.

3. `lane/fast-wire-03-server`: what a server does for its snapshots (`tools/wire/server`, which says it by part and by count). Snapshots are in one
   tick of twelve, which takes 5 to 10 ms more than the others in a crowd.

   - A snapshot is one packet up to where it is taken apart (`NetServer.entitySnapshotSize`). Each of upstream's packets of 800 bytes went to each player,
     only to be put together again: 730 calls of `Connection.send` a snapshot with 16 players, now 148.
   - With fog each team gets a snapshot of its own. A unit that several see is now written once, and compared once with what they had
     (`Provider.reuses`). Only within one `sync`, and only once `isSyncHidden` has let it through for that team.
   - A unit that is far from everybody's view isn't written (`Provider.isUnseen`). No client was sent it anyway. It goes twice when it is new, with every
     fifth snapshot, and to whoever has just come or looks there. If a client hasn't said what it sees, all are written.
   - `Steady` and `UnitDelta` say `--!native` (93 and 99 KB): 40 and 25 in 100 less of their time.
   - A view that jumped just when `beginSteady` looked at it anyway, one time in five, wasn't seen as a jump: what was there could come a second late. Fixed.

   Compiled as a server, 20 snapshots a run, three runs each way in turns, the middle one and all, ms for each snapshot in `NetServer.sync`:

   | | before | after |
   |---|---|---|
   | 300 units fighting, 1 player | 6.2 (5.1 to 6.5) | 4.9 (4.1 to 5.8), within the spread |
   | the same, 8 players | 6.9 (6.5 to 7.5) | 5.7 (5.7 to 6.0) |
   | the same, 16 players | 9.3 (9.1 to 10.6) | 7.6 (6.7 to 8.5) |
   | Hex PvP with fog, 8 teams | 5.7 (5.5 to 6.5) | 3.8 (3.3 to 3.9) |
   | the same, units written | 381 | 107 |

   Clients are sent as many bytes and events in each scene as before, and the hashes are the same. Spread over the twelve ticks it is 0.1 to 0.2 ms of each, so
   of a crowd's 16 to 18 ms on a server nearly all is the game itself. In `tools/place` (1, 8 and 16 players) `sync` is 0.1 ms of a tick, before and after: units are capped there.

## Tried and dropped

- **A unit's step guessed from its speed.** It saves 0.7 of 18 bytes, since both are rounded.
- **Health in 1/16.** What a player sees of it must be the server's (`tests/api/Clients.spec`), and few units are hit in any one snapshot.

## What is left

- In a full place what players send costs a server more than what it sends: `clientSnapshot` takes 0.11 ms, 240 times a second with 16 players, and a join 125 ms in one tick.
- The buildings of a second's packets are still read in one frame: 4 to 5 ms in the fight.
- Reading a unit takes some 18 µs interpreted, about a third of it to put its bytes together.
- A phone gets as much as a desktop.
- A world behind a menu and one that is watched get snapshots as often as one that is played.
- `buildHealthUpdate` is 2.2 KB a second in `hex16`, on the reliable stream, to everyone.
- Crowds are over 30 KB a second. With `Game.SNAPSHOT_BYTES` at 28,000 instead of 40,000, `units300` has 27,528 bytes at 273 ms and `units600` 27,660 at
  613 ms, so as often as before `UnitDelta`. `roblox/Game.spec` expects what 40,000 gives, so whether to change both is the coordinator's to say.
