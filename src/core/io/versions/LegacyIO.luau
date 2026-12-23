--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/versions/LegacyIO.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Data from versions before the current formats.
local ByteArrayInputStream = require("../../java/ByteArrayInputStream")
local Core: any = require("../../arc/Core")
local DataInputStream = require("../../java/DataInputStream")
local Log = require("../../arc/util/Log")
local Seq = require("../../arc/struct/Seq")
local StringMap = require("../../arc/struct/StringMap")
local Throwable = require("../../java/Throwable")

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

-- The servers of the settings' "server-list". One that can't be read ends the list where it is.
function LegacyIO.readServers(): Seq.Seq
	local Server = (require :: any)("../../ui/dialogs/JoinDialog").Server
	local arr = Seq.new()

	local ok, thrown = pcall(function()
		local bytes = Core.settings:getBytes("server-list")
		local stream = DataInputStream.new(ByteArrayInputStream.new(bytes))

		local length = stream:readInt()
		if length > 0 then
			--name of type, irrelevant
			stream:readUTF()

			for _ = 1, length do
				local server = Server.new()
				server.ip = stream:readUTF()
				server.port = stream:readInt()
				arr:add(server)
			end
		end
	end)
	if not ok then
		-- Java prints it.
		Log.errThrowable(Throwable.of(thrown))
	end
	return arr
end

return LegacyIO
