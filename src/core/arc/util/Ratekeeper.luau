--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/Ratekeeper.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: lastTime is a number.

-- Keeps track of X actions in Y units of time. The time is Time.millis(), which the simulation's own clock gives.
local Time = require("./Time")

local Ratekeeper = {}
Ratekeeper.__index = Ratekeeper

export type Ratekeeper = typeof(setmetatable({} :: { occurences: number, lastTime: number }, Ratekeeper))

function Ratekeeper.new(): Ratekeeper
	return setmetatable({ occurences = 0, lastTime = 0 }, Ratekeeper)
end

-- Whether an action is allowed: at most cap of them in each chunk of `spacing` milliseconds.
function Ratekeeper.allow(self: Ratekeeper, spacing: number, cap: number): boolean
	if Time.timeSinceMillis(self.lastTime) > spacing then
		self.occurences = 0
		self.lastTime = Time.millis()
	end

	self.occurences += 1
	return self.occurences <= cap
end

function Ratekeeper.reset(self: Ratekeeper)
	self.occurences = 0
	self.lastTime = 0
end

return Ratekeeper
