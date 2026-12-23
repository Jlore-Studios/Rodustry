--!strict
-- Rodustry: original file (GPL-3.0).
-- LoadDialog and SaveDialog against upstream's: the "load" case of tools/extract/VectorsArcSaveDialogs.java.
local dialogs = require("../../../dialogs")
local keep = require("../../../keep")
local savedialogs = require("../../../savedialogs")
local Core = require("../../../../src/core/arc/Core") :: any
local DataOutputStream = require("../../../../src/core/java/DataOutputStream") :: any
local DeflaterOutputStream = require("../../../../src/core/java/DeflaterOutputStream") :: any
local ByteArrayOutputStream = require("../../../../src/core/java/ByteArrayOutputStream") :: any
local Fi = require("../../../../src/core/arc/files/Fi")
local FileSystem = require("../../../../src/core/java/FileSystem")
local ImageAsset = require("../../../../src/core/mod/data/ImageAsset") :: any
local LoadDialog = require("../../../../src/core/ui/dialogs/LoadDialog")
local SaveDialog = require("../../../../src/core/ui/dialogs/SaveDialog")
local SaveIO = require("../../../../src/core/io/SaveIO") :: any
local SectorPresets = require("../../../../src/core/content/SectorPresets") :: any
local Seq = require("../../../../src/core/arc/struct/Seq")
local SoundAsset = require("../../../../src/core/mod/data/SoundAsset") :: any
local Vars = require("../../../../src/core/Vars") :: any

local case, slot = savedialogs.case, savedialogs.slot
local tell = dialogs.tell

-- What SaveIO.getMeta reads of a save.
local function write(file: any, ...: string)
	local tags = { ... }
	local out = DataOutputStream.new(DeflaterOutputStream.new(file:write(false)))
	local bytes = ByteArrayOutputStream.new()
	local meta = DataOutputStream.new(bytes)
	meta:writeShort(#tags / 2)
	for _, tag in tags do
		meta:writeUTF(tag)
	end
	out:write(buffer.fromstring(string.char(table.unpack(SaveIO.header))))
	out:writeInt(SaveIO.getVersion().version)
	out:writeInt(bytes:size())
	out:write(bytes:toByteArray())
	out:close()
end

return keep({}, {
	["the saves: what's searched for, what's done with one, one that's loaded, and one that's saved over"] = function()
		savedialogs.content()
		local system = FileSystem.current
		FileSystem.current = FileSystem.memory()
		local root = Fi.new("/tmp/abcSaved/saves")
		write(root:child("a.msav"), "saved", "5")
		write(root:child("b.msav"), "saved", "5")
		write(root:child("c.msav"), "saved", "5", "rules", "{sector:serpulo-15}")
		root:child("d.msav"):writeString("abc")
		local files = {}
		for i, chosen in { { "a" }, { "d", "c", "b", "a" }, { "out" } } do
			files[i] = {}
			for n, name in chosen do
				files[i][n] = root:child(name .. ".msav")
			end
		end
		local sound = SoundAsset.new()
		sound:setPath("bca.ogg")
		local missing = Seq.new()

		local ok, thrown = pcall(savedialogs.play, "load", function()
			local data = Vars.state.data
			function data.getMissingAssets(): any
				return missing
			end
			slot(1, 1000, 65000, nil, 3, "{}")
			slot(2, 3000, 4000000, "abc", 12, "{infiniteResources:true}", "mods", "[b,cab]"):setName("[red]Cab")
			slot(3, 5000, 0, nil, 1, "{sector:serpulo-15}"):setName("sector")
			slot(4, 2000, 100, "cab", 8, "{pvp:true}", "hasExternalAssets", "true"):setName(
				"abc bca abc cab bca abc cab bca"
			)
			slot(5, 3000, 0, nil, 9, "{attackMode:true}"):setName("bc")
			slot(6, 2500, 0, nil, 0, "{}"):setName("C")
			Core.settings:put("save-6-autosave", false)
			dialogs.all = { LoadDialog.new(), SaveDialog.new() }
		end, {
			choose = function(v: number)
				savedialogs.trying(function()
					case.asked:handleChooseResult(files[v + 1])
				end)
			end,
			picture = function(v: number)
				case.picture = if v > 0 then Core.atlas:find("a").texture else nil
			end,
			missing = function(v: number)
				missing = if v > 0 then Seq.with(ImageAsset.new("abc/cab.png", buffer.create(32)), sound) else Seq.new()
			end,
			sector = function()
				Vars.state.rules.sector = SectorPresets.groundZero.sector
				Vars.state.rules.editor = true
			end,
			told = function()
				tell(`{Vars.state.rules.sector == nil} {Vars.state.rules.editor}`)
			end,
		})
		FileSystem.current = system
		if not ok then
			error(thrown, 0)
		end
	end,
})
