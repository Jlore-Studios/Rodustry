--!strict
-- Rodustry: original file (GPL-3.0).
-- How many of each effect a client's picture has on average, for effects.luau: by SPARKS=1 (sparks.luau), 2026-12-24, 20 frames a second.
-- What there was less than a tenth of is left out.
local mixes: { [string]: { { any } } } = {}

-- tools/play/fight.txt: Tower Defense, 121 units, 36 turrets.
mixes.fight = {
	{ "unitLandSmall", 20.7 },
	{ "hitBulletColor", 5.4 },
	{ "shootSmallSmoke", 3.5 },
	{ "casing2", 3.4 },
	{ "artilleryTrail", 3.1 },
	{ "shootSmall", 2.4 },
	{ "casing1", 1.7 },
	{ "flakExplosion", 0.7 },
	{ "shootBig", 0.4 },
}

-- tools/bases/fight.txt: sector 27 of Serpulo, 108 units in the most crowded spot of its base. Not those that need a block or a target.
mixes.base = {
	{ "hitBulletColor", 17.9 },
	{ "blastExplosion", 8.0 },
	{ "flakExplosion", 8.7 },
	{ "hitLancer", 14.6 },
	{ "hitLiquid", 21.3 },
	{ "hitBulletSmall", 10.1 },
	{ "shootBigSmoke", 8.2 },
	{ "thoriumShoot", 9.1 },
	{ "unitLandSmall", 9.4 },
	{ "melting", 24.6 },
	{ "absorb", 4.2 },
	{ "shootSmallSmoke", 7.5 },
	{ "wet", 34.6 },
	{ "hitMeltdown", 5.8 },
	{ "steam", 16.4 },
	{ "missileTrail", 24.6 },
	{ "shootLiquid", 10.4 },
	{ "shootSmall", 5.9 },
	{ "shootBig", 4.7 },
	{ "casing2", 17.5 },
	{ "artilleryTrail", 12.8 },
	{ "lancerLaserCharge", 0.8 },
	{ "generatespark", 2.5 },
	{ "mineHuge", 1.3 },
	{ "burning", 3.8 },
	{ "pulverizeRed", 1.8 },
	{ "casing1", 6.7 },
	{ "sparkShoot", 1.3 },
	{ "shootSmallFlame", 1.3 },
	{ "shockwaveSmaller", 0.6 },
	{ "instHit", 1.2 },
	{ "lancerLaserChargeBegin", 1.0 },
	{ "lightning", 0.5 },
}

return mixes
