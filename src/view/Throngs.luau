--!strict
-- Rodustry: original file (GPL-3.0).
-- The effects of a crowd. Each unit that burns, shoots or is hit makes some, so where hundreds fight in one view there are 1,500 at once,
-- more than half of all that is drawn. They lie over each other and over the units, and what goes on can't be seen for them.
--
-- So once the view is full of them, an effect isn't made while one of its kind is still to be seen at its place: a square of a tile and a
-- half. How many effects there are then goes by how much ground the fight covers and by how many kinds there are, and no more by how many
-- units there are. A burning unit among others that burn has their flames, and not its own.
--
--   up to 250 at once     all are made, as upstream: a fight of a hundred units has 150 to 330
--   up to 450             three of a kind at a place
--   up to 700             two
--   more                  one
--
-- Only the small ones that come by the dozen are asked for here, of units' states, shots, trails and hits (KINDS). What tells of something
-- that happens once is always there: a unit or a building that dies, a beam, a charge, a wave that mends, whatever is built. Sounds,
-- bullets and what they do have nothing to do with it.
--
-- It is a client's alone (Effect.spares). Nothing of the game is kept, only until when a place is taken.
local Fx = require("../core/content/Fx") :: any
local Groups = require("../core/gen/Groups") :: any
local Time = require("../core/arc/util/Time")

local Throngs = {}

-- Up to so many effects at once, so many of a kind may be at a place.
local STEPS = {
	{ upTo = 250, most = math.huge },
	{ upTo = 450, most = 3 },
	{ upTo = 700, most = 2 },
	{ upTo = math.huge, most = 1 },
}
-- A place's side, in world units.
local SIDE = 12
-- When so many places are kept, those that are free again are let go of.
local KEPT = 4096

local KINDS = {
	-- what a unit's state gives off
	"burning",
	"freezing",
	"melting",
	"wet",
	"muddy",
	"sapped",
	"electrified",
	"sporeSlowed",
	"oily",
	"overdriven",
	"overclocked",
	-- its steps, and what a shot leaves
	"unitLandSmall",
	"unitDust",
	"crawlDust",
	"ripple",
	"casing1",
	"casing2",
	"casing3",
	"casing4",
	"shootSmall",
	"shootSmallColor",
	"shootHeal",
	"shootHealYellow",
	"shootSmallSmoke",
	"shootBig",
	"shootBig2",
	"shootBigColor",
	"shootBigSmoke",
	"shootBigSmoke2",
	"shootSmallFlame",
	"shootPyraFlame",
	"shootLiquid",
	"lightningShoot",
	-- what flies
	"artilleryTrail",
	"missileTrail",
	"missileTrailShort",
	"incendTrail",
	"colorTrail",
	"disperseTrail",
	-- where it hits
	"hitBulletSmall",
	"hitBulletColor",
	"hitSquaresColor",
	"hitFuse",
	"hitBulletBig",
	"hitFlameSmall",
	"hitFlamePlasma",
	"hitFlameBeam",
	"hitLiquid",
	"hitLancer",
	"hitLancerLow",
	"hitLaser",
	"hitLaserColor",
	"hitBeam",
	"despawn",
	"absorb",
	"flakExplosion",
	"flakExplosionBig",
	"blastExplosion",
	"plasticExplosion",
	"plasticExplosionFlak",
	"sapExplosion",
	"fireHit",
}

-- The effects of KINDS, by themselves.
local small: { [any]: number } = {}
for i, name in KINDS do
	small[Fx[name]] = i
end

-- Until when each of the three that a place may have of a kind is there, by a number made of the kind, the place and which one it is.
local ends: { [number]: number } = {}
local kept = 0

-- Lets go of all, for another world.
function Throngs.reset()
	table.clear(ends)
	kept = 0
end

local function tidy(now: number)
	kept = 0
	for key, until_ in ends do
		if until_ <= now then
			ends[key] = nil
		else
			kept += 1
		end
	end
end

-- How many of a kind may be at one place now.
function Throngs.most(): number
	local count = Groups.effect:size()
	for _, step in STEPS do
		if count <= step.upTo then
			return step.most
		end
	end
	return 1
end

-- Whether an effect that is about to be made there is left out.
function Throngs.spares(effect: any, x: number, y: number): boolean
	local kind = small[effect]
	if kind == nil then
		return false
	end
	local most = Throngs.most()
	if most == math.huge then
		return false
	end
	local now = Time.time
	local lifetime = effect.lifetime
	-- A place may be a little off the map.
	local place = ((x // SIDE + 1024) * 65536 + (y // SIDE + 1024)) * #KINDS * 4 + kind * 4
	for i = 1, most do
		local until_ = ends[place + i]
		-- The time begins again with another world.
		if until_ == nil or until_ <= now or until_ > now + lifetime then
			if until_ == nil then
				if kept >= KEPT then
					tidy(now)
				end
				kept += 1
			end
			ends[place + i] = now + lifetime
			return false
		end
	end
	return true
end

return Throngs
