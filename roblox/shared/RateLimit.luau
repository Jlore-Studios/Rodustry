--!strict
-- Rodustry: original file (GPL-3.0).
-- How much each player may ask of the server: a bucket of so many tokens that fills again at a steady rate. The time is
-- the caller's, in seconds.
local RateLimit = {}
RateLimit.__index = RateLimit

export type RateLimit = typeof(setmetatable(
	{} :: { burst: number, perSecond: number, buckets: { [any]: { tokens: number, at: number } } },
	RateLimit
))

function RateLimit.new(burst: number, perSecond: number): RateLimit
	return setmetatable({ burst = burst, perSecond = perSecond, buckets = {} }, RateLimit)
end

-- Takes cost tokens from a player's bucket, or none and returns false when it holds fewer.
function RateLimit.take(self: RateLimit, who: any, cost: number, now: number): boolean
	local bucket = self.buckets[who]
	if bucket == nil then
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

-- Takes cost tokens whether the bucket holds them or not, for what is known only once it is done: until as many have
-- come in again, take() gets none.
function RateLimit.drain(self: RateLimit, who: any, cost: number, now: number)
	self:take(who, 0, now)
	self.buckets[who].tokens -= cost
end

-- Forgets a player who left.
function RateLimit.forget(self: RateLimit, who: any)
	self.buckets[who] = nil
end

return RateLimit
