--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/audio/MusicContainer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- In serialization contexts, data assets may not be loaded yet. This provides a way to lazily get music from the asset
-- manager on demand.
local MusicContainer = {}
MusicContainer.__index = MusicContainer

type Fields = {
	name: string,
	cached: any?,
	accessed: boolean,
}

export type MusicContainer = typeof(setmetatable({} :: Fields, MusicContainer))

-- MusicContainer(name), or MusicContainer() with an empty name.
function MusicContainer.new(name: string?): MusicContainer
	return setmetatable({ name = name or "", cached = nil, accessed = false } :: Fields, MusicContainer)
end

function MusicContainer.instanceOf(x: any): boolean
	return type(x) == "table" and getmetatable(x) == MusicContainer
end

function MusicContainer.get(self: MusicContainer): any?
	if self.accessed then
		return self.cached
	end
	self.accessed = true

	self.cached = (require :: any)("./SoundControl").findMusic(self.name)
	return self.cached
end

function MusicContainer.toString(self: MusicContainer): string
	return self.name
end

return MusicContainer
