# Lane: effects

See [LANES.md](../LANES.md). Sound effects of the port's own, made by a program: `tools/sounds/made`. Upstream's files mostly say nothing of whose
they are ([LICENSES.md](../../LICENSES.md)), so nothing of theirs is used but how long each is. The lane `sounds` has the music, the effects whose
terms are clear, and the tool that packs and uploads. It takes ours from `build/sounds/made/<name>.wav`.

```sh
lune run tools/sounds/made page        # every sound, and build/sounds/index.html: listen there
lune run tools/sounds/made shootDuo    # one, or a family by its file's name, with its picture in build/sounds/pictures
lune run tools/sounds/made hashes      # after a change that is meant
lune run tests/run MadeSounds          # the check
```

## How it is built

| File | What |
|---|---|
| `Kit` | Noise, tones, FM, filters that move, bodies that ring, the room, curves. Loops go round by themselves in it |
| `Parts` | A gun, a blast, a laser, a rocket, a knock, a crackle, a hum, and the notes: D minor without its sixth |
| `families/` | Each sound: how it is made, what it is for, how loud the port plays it. `doubt` says why a person should listen to it first |
| `Master` | The last step: no lows below 28 Hz, no click, the right loudness, no sample over -1 dB |
| `Meter` | BS.1770's K weighting; a sound's loudest 400 ms, or a loop's mean. It agrees with ffmpeg's `ebur128` to 0.1 LU |
| `Sounds` | The catalogue. `pending.luau` lists the names that nobody has made, `cleared.luau` those of upstream's that may be used |
| `Scenes`, `Page`, `Picture` | The three scenes, the page, the spectrograms |

- **The bytes are the same on every machine**: sin, exp, log and tan are made from + - * /, and the seed is the sound's name. To change a sound's
  noise and nothing else, draw once more from the kit before it.
- **A loop's length** is a whole number of upstream's, at least 4 s: one that comes round each second is heard to. The port asks a
  sound's length to show it in the editor, and for how soon another may take its voice: half of it, at most 0.25 s
  (`setMinConcurrentInterruptFraction`), which is the same for a longer loop.
- **Clicks of the interface** are shorter than upstream's files, whose silence would hold one of 48 voices for 1.7 s.
- **Loudness**: a family has one as the game plays it. A file's is that, less the volume that the port plays it at. A machine's volume is that of as many
  as one sees at once, since the port adds them up (`SoundControl.loopData`).
- What a family sounds like goes by how often it is heard. Small guns stay under 4 kHz.

## Slices

1. `lane/effects-01-most-heard`: the tool, the page, the check, and the 38 sounds that are heard most.

2. `lane/effects-02-guns`: every gun, laser, beam, missile, flame, arc and charge. Large guns that fire fast are a family between the small and the heavy.
   A phone's loudspeaker has nothing below 250 Hz, and there the first heavy guns were quieter than a duo: they have a chest now, and the check holds
   them over the small ones on a phone too.

3. `lane/effects-03-world`: explosions by size, breaking, placing and carrying, mass drivers and what else moves a load, the core's and the pads'
   journeys, shields, healing, the interface. `cleared.luau` lists what the lane `sounds` has cleared, which needs no sound of ours: one so far.

## Next

The other names, by families: `pending.luau`. What the lane `sounds` clears needs no sound of ours: take it out of its family, and into `cleared.luau`.
Then whatever a person who has listened says.

## Timed by the game

The port starts these before what they are for, so their height is at a time that the game sets. Whoever changes one keeps it.

| Sound | When | By |
|---|---|---|
| `coreLand` | The core is down at 2.67 s | `CoreBlock.landDuration`, 160 ticks |
| `padLand` | The pod is down at 2.5 s | `LandingPad.arrivalDuration`, 150 ticks |
| `acceleratorCharge` | The core leaves at 3.67 s | the interplanetary accelerator's charge, 220 ticks |
| `chargeLancer`, `chargeVela`, `chargeCorvus` | The shot leaves at 0.67 s, 0.67 s, 1.33 s | the weapons' `firstShotDelay` |
