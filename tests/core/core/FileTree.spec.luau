--!strict
-- Rodustry: original file (GPL-3.0).
-- FileTree (src/core/core/FileTree.luau) against Java's: the files it finds, and the sounds and the music it asks the
-- assets for, from data/upstream/vectors/liquids-services.json.
local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local keep = require("../../keep")
local AssetManager = require("../../../src/core/arc/assets/AssetManager") :: any
local Core = require("../../../src/core/arc/Core")
local Fi = require("../../../src/core/arc/files/Fi")
local FileSystem = require("../../../src/core/java/FileSystem") :: any
local FileTree: any = require("../../../src/core/core/FileTree")
local Log: any = require("../../../src/core/arc/util/Log")
local MockFiles = require("../../../src/core/arc/mock/MockFiles") :: any
local Music = require("../../../src/core/arc/audio/Music")
local Sound = require("../../../src/core/arc/audio/Sound")
local Sounds: any = require("../../../src/core/gen/Sounds")
local Vars: any = require("../../../src/core/Vars")

local NULL = "null"
local java: any = json.decode(fs.readFile("data/upstream/vectors/liquids-services.json"), { null = NULL }).tree

return keep({ Core, Vars, Log, FileSystem }, {
	["it finds and loads what Java's does"] = function()
		FileSystem.current = FileSystem.memory()
		local root = Fi.new("made")
		root:mkdirs()
		for _, name in { "a.ogg", "b.mp3", "c.ogg", "c.mp3" } do
			root:child(name):writeString(name)
		end
		local warned: { string } = {}
		Log.logger = function(level: any, text: string)
			table.insert(warned, `{level.name} {Log.removeColors(text)}`)
		end
		local tree = FileTree.new()
		Vars.tree = tree
		local files = MockFiles.new()
		local known: { [any]: number } = {}
		local count = 0
		for i, step in java do
			if i == 1 or i == 201 then
				Core.assets = AssetManager.new(tree)
			end
			local op, arg = step[1], step[2]
			Vars.headless = step[4]
			Core.files = if step[5] then nil else files
			table.clear(warned)
			local queued = Core.assets.loadQueue.size
			local asked: any = nil
			local result = "none"
			local ok = pcall(function()
				if op == "clear" then
					tree:clear()
				elseif op == "add" then
					tree:addFile(arg, root:child(step[3]))
				elseif op == "path" then
					result = FileTree.getAudioPath(arg) or NULL
				elseif op == "sound" or op == "music" then
					asked = if op == "sound" then tree:loadSound(arg) else tree:loadMusic(arg)
					if asked ~= Sounds.none then
						local is = if known[asked] == nil then "new" else "old"
						if known[asked] == nil then
							known[asked] = count
							count += 1
						end
						result = `{is} {known[asked]}`
					end
				else
					local f = if op == "resolve"
						then tree:resolve(arg)
						else tree:get(arg, if op == "safe" then true else nil)
					result = if f:path():sub(1, 5) == "made/" then `made {f:name()}` else `{f:type().name} {f:path()}`
				end
			end)
			local label = `step {i}, {op} {arg}`
			assert.equal(if ok then result else "NullPointerException", step[6], label)
			assert.equal(warned, step[7], label)
			local queue = Core.assets.loadQueue
			if queue.size > queued then
				local desc = queue:peek()
				assert.equal(
					{
						desc.fileName,
						if desc.type == Sound then "Sound" elseif desc.type == Music then "Music" else "?",
						(desc.params.sound or desc.params.music) == asked,
						desc.errored ~= nil,
					} :: { any },
					step[8],
					label
				)
			else
				assert.equal(NULL, step[8], label)
			end
		end
	end,
})
