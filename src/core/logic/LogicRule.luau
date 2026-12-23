--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/LogicRule.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: plain-table constants.

-- The rules a setrule instruction can set. all is upstream's array of them, by ordinal.
local JavaEnum = require("../java/JavaEnum")

local LogicRule: { [string]: any } = {
	currentWaveTime = JavaEnum.value("currentWaveTime", 0),
	waveTimer = JavaEnum.value("waveTimer", 1),
	waves = JavaEnum.value("waves", 2),
	wave = JavaEnum.value("wave", 3),
	waveSpacing = JavaEnum.value("waveSpacing", 4),
	waveSending = JavaEnum.value("waveSending", 5),
	attackMode = JavaEnum.value("attackMode", 6),
	enemyCoreBuildRadius = JavaEnum.value("enemyCoreBuildRadius", 7),
	dropZoneRadius = JavaEnum.value("dropZoneRadius", 8),
	unitCap = JavaEnum.value("unitCap", 9),
	mapArea = JavaEnum.value("mapArea", 10),
	lighting = JavaEnum.value("lighting", 11),
	canGameOver = JavaEnum.value("canGameOver", 12),
	ambientLight = JavaEnum.value("ambientLight", 13),
	unitLight = JavaEnum.value("unitLight", 14),
	solarMultiplier = JavaEnum.value("solarMultiplier", 15),
	dragMultiplier = JavaEnum.value("dragMultiplier", 16),
	ban = JavaEnum.value("ban", 17),
	unban = JavaEnum.value("unban", 18),
	pauseDisabled = JavaEnum.value("pauseDisabled", 19),
	musicVolume = JavaEnum.value("musicVolume", 20),
	buildSpeed = JavaEnum.value("buildSpeed", 21),
	unitHealth = JavaEnum.value("unitHealth", 22),
	unitBuildSpeed = JavaEnum.value("unitBuildSpeed", 23),
	unitMineSpeed = JavaEnum.value("unitMineSpeed", 24),
	unitCost = JavaEnum.value("unitCost", 25),
	unitDamage = JavaEnum.value("unitDamage", 26),
	blockHealth = JavaEnum.value("blockHealth", 27),
	blockDamage = JavaEnum.value("blockDamage", 28),
	rtsMinWeight = JavaEnum.value("rtsMinWeight", 29),
	rtsMinSquad = JavaEnum.value("rtsMinSquad", 30),
}

LogicRule.all = table.freeze(JavaEnum.values(LogicRule))

return table.freeze(LogicRule)
