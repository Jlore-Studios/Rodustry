--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/versions/LegacyIO.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: unitMap.

-- Data from versions before the current formats.
--
-- Partial (port/status.json): readServers reads the join dialog's old server list out of the settings. It is not yet
-- ported: it waits for JoinDialog.Server and Core.settings.
local StringMap = require("../../arc/struct/StringMap")

local LegacyIO = {}

-- Maps old unit names to new ones.
LegacyIO.unitMap = StringMap.of(
	"titan",
	"mace",
	"chaos-array",
	"scepter",
	"eradicator",
	"reign",
	"eruptor",
	"atrax",
	"wraith",
	"flare",
	"ghoul",
	"horizon",
	"revenant",
	"zenith",
	"lich",
	"antumbra",
	"reaper",
	"eclipse",
	"draug",
	"mono",
	"phantom",
	"poly",
	"spirit",
	"poly"
)

function LegacyIO.readServers(): never
	error("LegacyIO: not yet ported (readServers: JoinDialog.Server)", 2)
end

return LegacyIO
