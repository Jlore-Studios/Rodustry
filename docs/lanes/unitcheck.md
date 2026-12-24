# Lane: unitcheck

See [LANES.md](../LANES.md). This lane audits units, weapons, bullets, abilities, status effects, AI, orders and waves:
does each do what Java's does? A fault counts once it has been made to happen. Where ours does what Java does, it is right.

## Done

1. `lane/unitcheck-01-audit`: three faults, 39 scenarios, and the parity check with no building at rest.
   - In a campaign, an order to two units or more was answered "the game failed to do this", and they kept no formation.
     `Campaign.new` put a stand-in in `Core.executor` that ran nothing, so that saves drew no picture. A headless game's
     saves draw none by themselves now (`Saves.luau`). Spec: `tests/api/CampaignHost.spec.luau`.
   - A scathe's missile kept turning to where its launcher aimed after the launcher was destroyed. Java's `dead()` asks
     the turret. Scenario: `turret-scathe-lost`.
   - A unit that carried a block with power took an extra entity id, which shifted the ids of all that came after. The lane
     blockcheck found it too, and the change is the same as its. Scenario: `orders-payload`.
   - The harness gives orders (`order`), has players (`player`), sets and runs waves (`wave`), kills units
     (`killUnits`), reads statuses (`statuses`) and takes `spawns` (`parity/README.md`).
   - `lune run tools/parity check awake` is the check with `Idle.on = false`. `tests/ParityAwake.spec.luau` runs it, but
     for the whole maps and the campaign's journeys, which agree too.

## How it was looked for

Scenarios were made at random, some 1,400 of them, run in Java, and compared, a part of them also with
`Idle.on = false`. JaCoCo, on Java, said which lines no scenario reached. The 39 that were committed are the ones that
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
- Players who take units, build and leave, and units that help them.
- The unit cap at factories and reconstructors, with `unitCapVariable` and without.
- The default waves 1 to 60 (41 to 60 every other one, and 60), `Waves.generate`'s, their guardians, shields and effects.
- Every other call of `dead()` in upstream: none can meet a turret's unit but `MissileAI`'s.

## Next

Not run in Java by any scenario yet:

- `CommandAI`: a unit that is blocked by another for long, targets that can't be reached.
- `BoostAI` under an order; `BuilderAI` when another player takes down what it builds; `MinerAI` with a core that is full.
- Fires and puddles in space.
- A base with no way in, over the length of a siege (short ones agree).
