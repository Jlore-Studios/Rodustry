--!strict
-- Rodustry: derived from Arc arc-core/src/arc/mock/MockAudio.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a class whose metatable is Audio.

-- The headless backend does its best to mock elements. This is intended to make code-sharing between server and client as
-- simple as possible. Its sounds never load, and playing one gives -1.
local Audio = require("../audio/Audio")

local MockAudio: any = setmetatable({}, Audio :: any)
MockAudio.__index = MockAudio

function MockAudio.new(): any
	local self = setmetatable({}, MockAudio)
	Audio.construct(self)
	return self
end

function MockAudio.initialize(_self: any)
	--doesn't even try to initialize
end

return MockAudio
