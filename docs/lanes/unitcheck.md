# Lane: unitcheck

See [LANES.md](../LANES.md). This lane audits units, weapons, bullets, abilities, status effects, AI, orders and waves:
does each do what Java's does? A fault counts once it has been made to happen. Where ours does what Java does, it is right.

## Done

1. `lane/unitcheck-01-audit`: three faults, 40 scenarios, and the parity check with no building at rest.
   - In a campaign, an order to two units or more was answered "the game failed to do this", and they kept no formation.
     `Campaign.new` put a stand-in in `Core.executor` that ran nothing, so that saves drew no picture. A headless game's
     saves draw none by themselves now (`Saves.luau`). Spec: `tests/api/CampaignHost.spec.luau`.
   - A scathe's missile kept turning to where its launcher aimed after the launcher was destroyed. Java's `dead()` asks
     the turret. Scenario: `turret-scathe-lost`.
   - A unit that carried a block with power took an extra entity id, which shifted the ids of all that came after.
     Scenario: `payload-carried-power`.
   - The harness gives orders (`order`), has players (`player`), sets and runs waves (`wave`), kills units
     (`killUnits`), reads statuses (`statuses`) and takes `spawns` (`parity/README.md`).
   - `lune run tools/parity check awake` is the check with `Idle.on = false`. `tests/ParityAwake.spec.luau` runs it, but
     for the whole maps and the campaign's journeys, which agree too.

2. `lane/unitcheck-02-corners`: three places where the same game could go another way the second time a server ran it, and
   20 scenarios of corners. Java iterates sets there by identity hashes, which are arbitrary, and ours counted on from
   the games before. Now the order is that of the game itself. Spec: `tests/SameGame.spec.luau`, one case each.
   - Ways: units ordered to one place at the same moment (`ControlPathfinder`'s sets of requests).
   - A unit that attacks at random in a game without waves (`Pathfinder`'s `EnemyCoreField`).
   - Which of two cores under attack at once an enemy with `rtsAi` defends (`RtsAI`).
   - The scenarios: `units-space`, `waves-closed`, `ai-prebuild-mines`, `build-against`, `build-hold`,
     `orders-mine-stances`, `orders-mixed-2`, `orders-boost`, `orders-payload-rules`, `logic-build`,
     `logic-build-instant`, `ai-no-core`, `build-costly`, `rts-cut-off`, `unit-cap-rules`, `unit-cargo-moved`,
     `fight-reload`, `orders-reload`, `waves-reload`, `waves-default-4`.

3. `lane/unitcheck-03-types`: 18 scenarios, and players who really play in the harness. No fault was found.
   - The first two slices went by which lines of Java no scenario ran. That says nothing of content, nor of what people do
     with units, since `InputHandler` looked like a client's code.
   - `types-*`: every unit type a player can have fires all it has at a wall and an enemy, next to hurt friends.
     `turret-scathe-hits` and `turret-splinters` have the splinters of scathe, titan and afflict. With these every
     bullet of `content/` that flies is in some digest, or in one of the random sweeps'.
   - `play-*`: people who steer, aim, shoot, mine, take, bring, carry, build, take turrets, dock and respawn, by
     `NetServer.clientSnapshot` and `InputHandler`'s remote methods. 300 more at random agree too, half of them with
     `Idle.on = false`.
   - Each scenario starts Java's clock on a whole minute now, as the port's does. Where a player's unit is between two
     snapshots goes by milliseconds, so it depended on how long the scenarios before took.

## How it was looked for

Scenarios were made at random, some 2,700 of them, run in Java, and compared, a part of them also with
`Idle.on = false`. JaCoCo, on Java, said which lines no scenario reached. Those that were committed are the ones that
reached the most lines the others didn't, besides those written by hand. The scripts aren't in the repository.

- A scenario that throws in Java leaves things behind that change the scenarios after it in the same run. Run one that
  differs after a failure alone before you believe it.
- With `waves` off no team is an AI's, so units take orders (`CommandAI`). `evoke`, `incite` and `emanate` build
  (`BuilderAI`), `latum` and `renale` have `HugAI`. With `attackMode` or `waves`, crux's units take no order.
- A scenario can leave a static changed for the next ones in the port too. That is how the campaign's fault was found:
  run the whole check, not only the new scenarios.

## Looked at and found right

Compared with Java's digests: places, turns, health, shields, ammo, statuses, targets and shots.

- Every turret with every ammo, against ground and air units of the other team.
- Every status effect on units, those that react with each other among them, and fights in which they are applied.
- Fights of unit types of Serpulo and Erekir at random, with their weapons and abilities, on land, on water and in the
  air, over odd floors, with walls between them, and with multipliers of the rules.
- Units that die over deep water, tar, slag and space, and what big ones fall on.
- `CommandAI`: move, attack, queues, patrol, ram, hold fire, pursue, boost, mine by item, assist, rebuild, repair, load and
  unload units and blocks, loops, enter a payload block; formations, and gaps that are too narrow for some.
- `GroundAI`, `FlyingAI`, `SuicideAI`, `HugAI`, `DefenderAI`, `RepairAI`, `FlyingFollowAI`, `MinerAI`, `BuilderAI`,
  `PrebuildAI`, `CargoAI`, `MissileAI` and logic's units, with a core and without one.
- `RtsAI`: squads that gather, attack and defend, cores that make their own units.
- Players who take units and turrets, fight, mine, carry, build and leave, and units that help them.
- The unit cap at factories and reconstructors, with `unitCapVariable` and without.
- The default waves 1 to 60, each of them, `Waves.generate`'s, their guardians, shields and effects.
- Bases with no way in, under waves, and units that nothing leads to: who stands, who breaks in, and where.
- Miners at a full core and with stances that change; mechs sent over walls; cargo units whose points are changed or go.
- Builders whose work a player takes down, who hold their position, and who mine for what they build.
- Fires and puddles in space, and fights there.
- Fights, orders and waves that are saved and loaded in the middle.
- Rules few games set: whitelists, build costs and refunds, instant building, core capture, polygonal core protection,
  filled cores, teams' own multipliers, no cap and a cap of 0.
- The path finders with the server's limits a tick (`ControlPathfinder`), and with tiny ones: units only set out later.
- Some 500 games played twice in one process, with other identity hashes: the same digest, but for what slice 2 fixed.
- Every other call of `dead()` in upstream: none can meet a turret's unit but `MissileAI`'s.

## Next

Nothing is known to be wrong. By JaCoCo, what Java's AI holds that no scenario has run is code that no game reaches
(`BoostAI`, `CargoAI.sortTargets`, unused branches) or that needs a client.

- A filled core (`fillItems`) near a fire: Java's `items.total` overflows an int and the core doesn't burn. Ours burned
  until the lane blockcheck's change to `ItemModule`; `fight` scenarios with `fillItems` and `fire` can be made after it.
