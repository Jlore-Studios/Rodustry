--!strict
-- Rodustry: original file (GPL-3.0).
-- What a family of sounds is (tools/sounds/made/families).
local Kit = require("./Kit")

export type Entry = {
	-- Makes it. Master sets how loud it is.
	make: (kit: Kit.Kit) -> Kit.Signal,
	-- What it is for: where the port plays it.
	use: string,
	-- How loud the port plays it, as a rule: the volume it asks for, and for what many blocks or units play together (a base's
	-- drills) those of as many as one sees at once, together.
	volume: number,
	-- Decibels over or under the rest of its family.
	over: number?,
	-- Its length, if it isn't upstream's (Sounds.luau says why it can be another).
	seconds: number?,
	-- Why its maker, who can't hear it, trusts it less than the others: a person listens to it first.
	doubt: string?,
	-- Whether it goes round, if the family doesn't say it.
	loop: boolean?,
}

export type Family = {
	title: string,
	-- How loud its sounds are when the port plays them at their volume, near by, in LUFS (Meter), and how far from this a sound
	-- of it may be.
	loudness: number,
	within: number,
	loop: boolean?,
	-- How many decibels a loop of it may go up and down by (Meter.swing), 5 if not said.
	swing: number?,
	sounds: { [string]: Entry },
}

return {}
