--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/LaunchAnimator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: translated to Luau; landMusic is nil, as music isn't ported.

-- A building that animates a core launch: drawn and updated while launching,
-- told to begin and to end, and asked how long the launch runs and how far
-- the camera zooms. The translation: an interface's default methods live in
-- its module (CLAUDE.md, rule 3), each taking the building as self, and a
-- class that implements it copies the ones it doesn't define.
-- drawLaunchGlobalZ is upstream's empty default. landMusic is Musics.land
-- upstream; music isn't ported, so it is nil here, as CoreBlock's is.
local LaunchAnimator = {}

export type LaunchAnimator = {
	drawLaunch: (self: any) -> (),
	beginLaunch: (self: any, launching: boolean) -> (),
	endLaunch: (self: any) -> (),
	updateLaunch: (self: any) -> (),
	launchDuration: (self: any) -> number,
	zoomLaunch: (self: any) -> number,
}

function LaunchAnimator.drawLaunchGlobalZ(_self: any) end

function LaunchAnimator.landMusic(_self: any): any
	return nil -- Musics.land (music isn't ported)
end

return table.freeze(LaunchAnimator)
