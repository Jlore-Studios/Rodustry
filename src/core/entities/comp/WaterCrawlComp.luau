--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/WaterCrawlComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin.

-- A crawling unit that swims.
local CrawlComp = require("./CrawlComp")
local HitboxComp = require("./HitboxComp")
local PosComp = require("./PosComp")
local UnitComp = require("./UnitComp")
local VelComp = require("./VelComp")
local WaterMoveComp = require("./WaterMoveComp")

local WaterCrawlComp = {}

WaterCrawlComp.fields = {}

WaterCrawlComp.component = {
	name = "WaterCrawlComp",
	depends = { PosComp, VelComp, HitboxComp, UnitComp, CrawlComp } :: { any },
	replace = { solidity = true, onSolid = true, floorSpeedMultiplier = true },
}

-- Upstream repeats WaterMoveComp's bodies.
WaterCrawlComp.solidity = WaterMoveComp.solidity
WaterCrawlComp.onSolid = WaterMoveComp.onSolid
WaterCrawlComp.floorSpeedMultiplier = WaterMoveComp.floorSpeedMultiplier
WaterCrawlComp.onLiquid = WaterMoveComp.onLiquid

return WaterCrawlComp
