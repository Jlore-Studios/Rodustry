--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/audio/MusicContainer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: the name, not the music it finds.

-- In serialization contexts, data assets may not be loaded yet. This provides a way to lazily get music from the asset
-- manager on demand.
--
-- Partial (port/status.json): get needs SoundControl.findMusic, and errors "not yet ported".
local MusicContainer = {}
MusicContainer.__index = MusicContainer

export type MusicContainer = typeof(setmetatable({} :: { name: string }, MusicContainer))

function MusicContainer.new(name: string?): MusicContainer
	return setmetatable({ name = name or "" }, MusicContainer)
end

function MusicContainer.get(_self: MusicContainer): never
	error("MusicContainer: not yet ported (SoundControl.findMusic)", 2)
end

function MusicContainer.toString(self: MusicContainer): string
	return self.name
end

MusicContainer.__tostring = MusicContainer.toString

return MusicContainer
