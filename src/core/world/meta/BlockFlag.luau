--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/meta/BlockFlag.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: translated to Luau.

-- Stores special flags of blocks for easy querying. A JavaEnum; all is values(), in ordinal order: iterate that.
local JavaEnum = require("../../java/JavaEnum")

local BlockFlag: { [string]: any } = {
	-- Enemy core; primary target for all units.
	core = JavaEnum.value("core", 0),
	-- Vault/container/etc
	storage = JavaEnum.value("storage", 1),
	-- Something that generates power.
	generator = JavaEnum.value("generator", 2),
	-- Any turret.
	turret = JavaEnum.value("turret", 3),
	-- A block that transforms resources.
	factory = JavaEnum.value("factory", 4),
	-- Repair point.
	repair = JavaEnum.value("repair", 5),
	-- Block that stored power for resupply.
	battery = JavaEnum.value("battery", 6),
	-- Any reactor block.
	reactor = JavaEnum.value("reactor", 7),
	-- Blocks that extinguishes fires.
	extinguisher = JavaEnum.value("extinguisher", 8),
	-- Is a drill.
	drill = JavaEnum.value("drill", 9),
	-- Force projector block.
	shield = JavaEnum.value("shield", 10),

	-- special, internal identifiers
	launchPad = JavaEnum.value("launchPad", 11),
	unitCargoUnloadPoint = JavaEnum.value("unitCargoUnloadPoint", 12),
	unitAssembler = JavaEnum.value("unitAssembler", 13),
	hasFogRadius = JavaEnum.value("hasFogRadius", 14),
	steamVent = JavaEnum.value("steamVent", 15),
	blockRepair = JavaEnum.value("blockRepair", 16),
	synced = JavaEnum.value("synced", 17),
}

-- values(): computed before the all field joins the table, which JavaEnum.values would trip on.
local all = JavaEnum.values(BlockFlag :: any)
BlockFlag.all = table.freeze(all)

-- Values for logic only. Filters out some internal flags.
BlockFlag.allLogic = table.freeze({
	BlockFlag.core,
	BlockFlag.storage,
	BlockFlag.generator,
	BlockFlag.turret,
	BlockFlag.factory,
	BlockFlag.repair,
	BlockFlag.battery,
	BlockFlag.reactor,
	BlockFlag.drill,
	BlockFlag.shield,
})

return table.freeze(BlockFlag)
