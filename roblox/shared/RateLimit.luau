--!strict
-- Rodustry: original file (GPL-3.0).
-- How much each player may ask of the server: a bucket of so many tokens that fills again at a steady rate. The time is
-- the caller's, in seconds.
--
-- A bucket is kept after its player has left, since they could come back at once for a new one. A full one is the same
-- as none, so those are cleared away now and then.
local RateLimit = {}
RateLimit.__index = RateLimit

export type RateLimit = typeof(setmetatable(
	{} :: {
		burst: number,
		perSecond: number,
		buckets: { [any]: { tokens: number, at: number } },
		-- How many buckets there are, and how many there may be before the full ones go.
		count: number,
		most: number,
	},
	RateLimit
))

-- More than a place has players.
local MOST = 200

function RateLimit.new(burst: number, perSecond: number): RateLimit
	return setmetatable({ burst = burst, perSecond = perSecond, buckets = {}, count = 0, most = MOST }, RateLimit)
end

local function clear(self: RateLimit, now: number)
	for who, bucket in self.buckets do
		if bucket.tokens + (now - bucket.at) * self.perSecond >= self.burst then
			self:forget(who)
		end
	end
	self.most = math.max(MOST, 2 * self.count)
end

-- Takes cost tokens from a player's bucket, or none and returns false when it holds fewer.
function RateLimit.take(self: RateLimit, who: any, cost: number, now: number): boolean
	local bucket = self.buckets[who]
	if bucket == nil then
		if self.count >= self.most then
			clear(self, now)
		end
		self.count += 1
		bucket = { tokens = self.burst, at = now }
		self.buckets[who] = bucket
	end
	bucket.tokens = math.min(self.burst, bucket.tokens + math.max(0, now - bucket.at) * self.perSecond)
	bucket.at = now
	if bucket.tokens < cost then
		return false
	end
	bucket.tokens -= cost
	return true
end

-- Whether take() would get as many now.
function RateLimit.has(self: RateLimit, who: any, cost: number, now: number): boolean
	local bucket = self.buckets[who]
	return bucket == nil or math.min(self.burst, bucket.tokens + math.max(0, now - bucket.at) * self.perSecond) >= cost
end

-- Takes cost tokens whether the bucket holds them or not, for what is known only once it is done: until as many have
-- come in again, take() gets none.
function RateLimit.drain(self: RateLimit, who: any, cost: number, now: number)
	self:take(who, 0, now)
	self.buckets[who].tokens -= cost
end

-- Forgets a player who left.
function RateLimit.forget(self: RateLimit, who: any)
	if self.buckets[who] ~= nil then
		self.buckets[who] = nil
		self.count -= 1
	end
end

return RateLimit
