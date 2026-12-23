--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/content/Loadouts.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: Schematics is required on first use.

-- The base game's launch loadouts: one core each. The fields are nil until load() runs, as upstream's are.
local Loadouts: { [string]: any } = {}

-- The schematics as base64 text, upstream's constants.
Loadouts.text = table.freeze({
	basicShard = "bXNjaAF4nGNgZmBmZmDJS8xNZZDJKCkpKLbS16/MLy0p1UtK1XcNi/Q3cKwwyqkyYOBOSS1OLsosKMnMz2NgYGDLSUxKzSlmYIqOZWTgSs4vStUtzkgsSgFKMYIQkAAAhSEXTA==",
	basicFoundation = "bXNjaAF4nGNgYWBhZmDJS8xNZWBNSk3MK2bgTkktTi7KLCjJzM9jYGBgy0lMSs0pZmCKjmVk4E/OL0rVTcsvzUtJhMozghCQAACx6RHB",
	basicNucleus = "bXNjaAF4nA3CwQ2AIBAEwAXFjxRBA1ZkfCDcgwh3BiTG7iUzMDATZvaFYGOK7pPuLpYXa6QWarqfJAxVsGR/Um7Q+6Fgg1TauIdMvQFQgB7wAza8E4M=",
	basicBastion = "bXNjaAF4nGNgYWBhZmDJS8xNZWBNzMsEUtwpqcXJRZkFJZn5eQyClfmlCin5Cnn5JQqpFZnFJVwMbDmJSak5xQxM0bGMDDzJ+UWpukmJxWDVDAyMIAQkACMdFqE=",
})

function Loadouts.load()
	-- Schematics requires this module.
	local Schematics = (require :: any)("../game/Schematics")
	Loadouts.basicShard = Schematics.readBase64(Loadouts.text.basicShard)
	Loadouts.basicFoundation = Schematics.readBase64(Loadouts.text.basicFoundation)
	Loadouts.basicNucleus = Schematics.readBase64(Loadouts.text.basicNucleus)
	Loadouts.basicBastion = Schematics.readBase64(Loadouts.text.basicBastion)
end

return Loadouts
