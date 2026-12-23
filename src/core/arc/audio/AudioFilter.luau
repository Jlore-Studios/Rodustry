--!strict
-- Rodustry: derived from Arc arc-core/src/arc/audio/AudioFilter.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- An effect on a sound or a bus: Filters has them.
local AudioFilter = {}
AudioFilter.__index = AudioFilter

export type AudioFilter = any

function AudioFilter.construct(self: AudioFilter, handle: number)
	self.handle = handle
end

return AudioFilter
