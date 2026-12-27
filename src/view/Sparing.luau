--!strict
-- Rodustry: original file (GPL-3.0).
-- Fewer effects while a client is late (Load). In a fight of two hundred they are a third of its frame: dust, smoke, sparks, hits, spots of a
-- trail, drops that fall off a wet unit, many of them on top of each other. What is left out isn't made, so nothing has to age it or
-- draw it either.
--
-- The screen has parts, some ACROSS of them from side to side. Of each kind of effect in KINDS a part has a new one only when the last one
-- there is so old: a share of its life that grows with the load. So the same effect many times in one place is there once, and one that is
-- alone in its place is always there. A client that is very late has parts twice as wide. The small ones are left out too for the first moments of a large explosion in their part, which
-- covers them.
--
-- Never left out: a kind that isn't in KINDS (warnings, beams, what a block or a click shows, what is as large as what it hurts), and
-- what is NEAR the player's own unit.
--
-- Of the weather's flakes, drops and splashes there are fewer by the load too, down to FEWEST of them.
--
--   Effect.spares = Sparing.spares     which a host sets
--   Weather.share = Sparing.weather
local Core = require("../core/arc/Core") :: any
local Fx = require("../core/content/Fx") :: any
local Load = require("./Load")
local Time = require("../core/arc/util/Time") :: any
local Vars = require("../core/Vars") :: any

local floor = math.floor

local Sparing = {}

-- How many parts the screen is wide, about, and the smallest side of one in world units. Each is twice as wide as the one before.
local ACROSS, SMALLEST = 10, 8
-- How near the player's unit nothing is left out, in world units.
local NEAR = 20
-- How much of its life a large explosion covers the small effects in its part.
local COVERS = 0.4
-- Numbers of parts to a side, in one key: more than any map has.
local WIDE = 65536
-- After how many ticks what is known of the parts is forgotten: more than any of these effects lasts.
local KEPT = 600
-- Which share of the weather there is at the least.
local FEWEST = 0.3
Sparing.FEWEST = FEWEST
Sparing.NEAR, Sparing.ACROSS, Sparing.SMALLEST = NEAR, ACROSS, SMALLEST

-- share: of its life, at full load, before a part has the next. fine: how many parts of its own each part has to a side. covers: it
-- hides small ones. small: it is hidden.
export type Kind = { share: number, fine: number, covers: boolean, small: boolean }

local SMALL: Kind = { share = 1, fine = 1, covers = false, small = true }
-- A trail stays one: a spot for each quarter of a part.
local TRAIL: Kind = { share = 1, fine = 4, covers = false, small = false }
-- A flash or a hit is seen where it is.
local HIT: Kind = { share = 1, fine = 2, covers = false, small = true }
local LARGE: Kind = { share = 0.5, fine = 1, covers = true, small = false }

local KINDS: { [string]: Kind } = {}
local function are(kind: Kind, names: { string })
	for _, name in names do
		KINDS[name] = kind
	end
end
-- Dust, smoke, casings, and what falls off a unit.
are(SMALL, {
	"airBubble",
	"ballfire",
	"blastsmoke",
	"blockExplosionSmoke",
	"breakProp",
	"bubble",
	"burning",
	"casing1",
	"casing2",
	"casing2Double",
	"casing3",
	"casing3Double",
	"casing4",
	"coalSmeltsmoke",
	"conveyorPoof",
	"coreBurn",
	"corrosionVapor",
	"crawlDust",
	"electrified",
	"fallSmoke",
	"fireHit",
	"fireSmoke",
	"fireballsmoke",
	"fluxVapor",
	"formsmoke",
	"freezing",
	"fuelburn",
	"generate",
	"generatespark",
	"incinerateSlag",
	"lancerLaserShootSmoke",
	"lava",
	"magmasmoke",
	"melting",
	"muddy",
	"oily",
	"overclocked",
	"overdriven",
	"plasticburn",
	"producesmoke",
	"pulverize",
	"pulverizeMedium",
	"pulverizeRed",
	"pulverizeSmall",
	"reactorsmoke",
	"redgeneratespark",
	"ripple",
	"sapped",
	"shieldApply",
	"shieldWave",
	"shootBigSmoke",
	"shootBigSmoke2",
	"shootSmallSmoke",
	"shootSmokeDisperse",
	"smeltsmoke",
	"smoke",
	"smokeCloud",
	"smokePuff",
	"sporeSlowed",
	"steam",
	"steamCoolSmoke",
	"unitDust",
	"unitLand",
	"unitLandSmall",
	"vapor",
	"vaporSmall",
	"wet",
})
are(TRAIL, {
	"artilleryTrail",
	"artilleryTrailSmoke",
	"bulletSparkSmokeTrailSmall",
	"colorTrail",
	"disperseTrail",
	"incendTrail",
	"missileTrail",
	"missileTrailShort",
})
are(HIT, {
	"absorb",
	"circleColorSpark",
	"colorSpark",
	"despawn",
	"hitBeam",
	"hitBulletBig",
	"hitBulletColor",
	"hitBulletSmall",
	"hitFlameBeam",
	"hitFlamePlasma",
	"hitFlameSmall",
	"hitFuse",
	"hitLancer",
	"hitLancerLow",
	"hitLaser",
	"hitLaserBlast",
	"hitLaserColor",
	"hitLiquid",
	"hitMeltHeal",
	"hitMeltdown",
	"hitScepterSecondary",
	"hitSquaresColor",
	"pointHit",
	"shootBig",
	"shootBig2",
	"shootBigColor",
	"shootHeal",
	"shootHealYellow",
	"shootLiquid",
	"shootPyraFlame",
	"shootScepterSecondary",
	"shootSmall",
	"shootSmallColor",
	"shootSmallFlame",
	"sparkShoot",
	"thoriumShoot",
})
are(LARGE, {
	"blastExplosion",
	"explosion",
	"flakExplosion",
	"flakExplosionBig",
	"plasticExplosion",
	"plasticExplosionFlak",
})
Sparing.KINDS = KINDS

-- Parts are twice as wide above the one level, until it is below the other.
local COARSE, FINE = 0.6, 0.4
local coarse = false

-- What is known of a kind: when each part last had one.
type Its = { kind: Kind, last: { [number]: number } }

-- By the effect. One that isn't in it is never left out.
local known: { [any]: Its } = {}
-- Until when the small ones of a part are covered.
local covered: { [number]: number } = {}
-- The side of a part, and when what is known was last forgotten.
local side, since = 0, 0
-- How many there were since reset(), and how many of them were left out.
Sparing.asked, Sparing.left = 0, 0

local function forget(now: number)
	for _, its in known do
		table.clear(its.last)
	end
	table.clear(covered)
	since = now
end

function Sparing.reset()
	table.clear(known)
	for name, kind in KINDS do
		known[Fx[name]] = { kind = kind, last = {} }
	end
	forget(0)
	side, coarse, Sparing.asked, Sparing.left = 0, false, 0, 0
end

-- The side of a part while a camera is so wide.
function Sparing.side(width: number): number
	return (if coarse then 2 else 1)
		* SMALLEST
		* 2 ^ math.max(floor(math.log(math.max(width, 1) / Sparing.ACROSS / SMALLEST, 2) + 0.5), 0)
end

-- Effect.spares: whether an effect at x, y is left out.
function Sparing.spares(effect: any, x: number, y: number): boolean
	local level = Load.level
	if level <= 0 then
		return false
	end
	local its = known[effect]
	if its == nil then
		return false
	end
	Sparing.asked += 1
	coarse = level > (if coarse then FINE else COARSE)
	local now, wide = Time.time, Sparing.side(Core.camera.width)
	if wide ~= side or now - since > KEPT or now < since then
		side = wide
		forget(now)
	end
	local kind, last = its.kind, its.last
	local part = floor(y / side) * WIDE + floor(x / side)
	local own = side / kind.fine
	local key = if kind.fine == 1 then part else floor(y / own) * WIDE + floor(x / own)
	local before = last[key]
	if
		(before ~= nil and now - before < effect.lifetime * kind.share * level)
		or (kind.small and now < (covered[part] or 0))
	then
		local player = Vars.player
		local unit = if player ~= nil then player.unit else nil
		if unit == nil or math.abs(unit.x - x) > NEAR or math.abs(unit.y - y) > NEAR then
			Sparing.left += 1
			return true
		end
	end
	last[key] = now
	if kind.covers then
		covered[part] = now + effect.lifetime * COVERS * level
	end
	return false
end

-- Weather.share
function Sparing.weather(): number
	return 1 - (1 - FEWEST) * Load.level
end

return Sparing
