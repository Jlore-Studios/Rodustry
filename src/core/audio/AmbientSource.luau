--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/audio/AmbientSource.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a type, as Luau has no interfaces.

-- What SoundControl.addAmbientSource takes: a Position (getX and getY) that hums while it should.
export type AmbientSource = {
	getX: (self: any) -> number,
	getY: (self: any) -> number,
	isValid: (self: any) -> boolean,
	shouldAmbientSound: (self: any) -> boolean,
	getAmbientVolume: (self: any) -> number,
	getAmbientSound: (self: any) -> any,
}

return {}
