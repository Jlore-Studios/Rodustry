--!strict
-- Rodustry: original file (GPL-3.0).
-- What a client's start needs of the server is asked for in its first lines, beside the loading of its modules (roblox/client/Asking).
local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local host = require("./host")
local keep = require("../keep")
local KeptFiles = require("../../roblox/shared/KeptFiles")
local Vars = require("../../src/core/Vars") :: any

return keep({ Core, Vars, FileSystem }, {
	["it asks once the server is there, for all at once, and who needs an answer waits for that one"] = function()
		local world = host.new()
		local task = world.task
		world.services.LocalizationService = { RobloxLocaleId = "pt-br" }
		local frames: { thread } = {}
		task.wait = function(): number
			table.insert(frames, coroutine.running())
			coroutine.yield()
			return 1 / 60
		end
		local function frame()
			local waiting = frames
			frames = {}
			for _, thread in waiting do
				task.spawn(thread)
			end
		end
		local asked, answers = {}, {} :: { [string]: thread }
		local function invoke(name: string): any
			return {
				InvokeServer = function(_self: any, what: any): ...any
					local one = `{name} {what}`
					table.insert(asked, one)
					answers[one] = coroutine.running()
					return coroutine.yield()
				end,
			}
		end
		local asking = world.load("roblox/client/Asking").begin()
		local files, kept
		task.spawn(function()
			files = asking.files()
			kept = table.pack(asking.kept())
		end)
		frame()
		assert.equal({ #asked, files }, { 0 } :: any, "there is no server yet")

		world.replicated.RodustryFiles = invoke("file")
		world.replicated[KeptFiles.GET] = invoke("kept")
		frame()
		assert.truthy(files ~= nil)
		assert.equal(asked[#asked], "kept 1")
		assert.truthy(table.find(asked, "file bundles/bundle.properties") ~= nil)
		assert.truthy(table.find(asked, "file bundles/bundle_pt_BR.properties") ~= nil)
		assert.equal(#asked, 9)
		assert.equal(kept, nil)
		task.spawn(answers["kept 1"], nil)
		assert.equal(kept[2], false, "saving")
		assert.equal((asking.kept()), {}, "it is there for whoever asks later")
	end,

	["the client asks before it loads the game's modules"] = function()
		local loaded, before = 0, nil :: number?
		local ok, why = pcall(clients.playing(false, function(shown)
			shown.load()
		end, function(player)
			local world = player.world
			local Breaks = world.load("roblox/client/Breaks")
			local rest = Breaks.rest
			-- Once for each module, for one.
			Breaks.rest = function(...: any)
				loaded += 1
				rest(...)
			end
			local remote = world.replicated[KeptFiles.GET]
			local invoke = remote.InvokeServer
			function remote.InvokeServer(...: any): ...any
				before = before or loaded
				return invoke(...)
			end
		end))
		assert.truthy(ok, why)
		assert.equal(before, 0)
		assert.truthy(loaded > 1000)
	end,
})
