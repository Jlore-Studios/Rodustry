--!strict
-- Rodustry: original file (GPL-3.0).
-- What Control.init asks about an interface scale that was changed, against liquids-question.json
-- (tools/extract/VectorsLiquidsQuestion.java, which says what its steps are): the scene's whole tree after each.
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local keep = require("../../keep")
local scenes = require("../../scenes")
local screens = require("../../screens")
local Button = require("../../../src/core/arc/scene/ui/Button")
local Control = require("../../../src/core/core/Control") :: any
local Core: any = require("../../../src/core/arc/Core")
local Obj = require("../../../src/core/java/Obj")
local Settings = require("../../../src/core/arc/Settings")
local Time = require("../../../src/core/arc/util/Time")
local Vars: any = require("../../../src/core/Vars")

local java: any = json.decode(fs.readFile("data/upstream/vectors/liquids-question.json"))

local BUNDLE = {
	confirm = "cab",
	["uiscale.reset"] = "abc {0} [scarlet]cab[]\nbca",
	["uiscale.cancel"] = "ac b",
	ok = "ba",
}

local function play(name: string, changed: boolean)
	screens.hosted(java, function()
		local told: { string } = {}
		local function tell(what: string)
			table.insert(told, what .. " ")
		end
		local app: any = scenes.app
		local exit = app.exit
		app.exit = function()
			tell("exit")
		end
		Core.settings = Settings.new()
		Core.settings:put("uiscale", 125)
		Core.settings:put("uiscalechanged", changed)
		Vars.platform = {
			updateRPC = function()
				tell("rpc")
			end,
		}
		local ok, why = pcall(screens.play, java.cases[name], function() end, {
			init = function()
				Control.init(setmetatable({}, Control))
			end,
			delta = function(v: number)
				Time.delta = v
			end,
			press = function(v: number)
				local at, i = 0, 0
				while screens.element(i) ~= nil do
					local e = screens.element(i)
					if Obj.instanceOf(e, Button) then
						if at == v then
							e:fireClick()
							return
						end
						at += 1
					end
					i += 1
				end
				error(`no button {v}`)
			end,
			settings = function()
				tell(tostring(Core.settings:getInt("uiscale")))
				tell(tostring(Core.settings:getBool("uiscalechanged")))
			end,
		}, told, true)
		app.exit = exit
		if not ok then
			error(why, 0)
		end
	end, BUNDLE)
end

return keep({ Core, Vars }, {
	["a new scale that is kept"] = function()
		play("kept", true)
	end,
	["a new scale that is taken back"] = function()
		play("cancelled", true)
	end,
	["a new scale that no one answers for"] = function()
		play("left", true)
	end,
	["a new scale that runs out to the frame"] = function()
		play("exact", true)
		play("nearly", true)
	end,
	["a scale that no one has set"] = function()
		screens.hosted(java, function()
			Core.settings = Settings.new()
			Vars.platform = { updateRPC = function() end }
			scenes.app.post = function()
				error("it asks")
			end
			Control.init(setmetatable({}, Control))
		end, BUNDLE)
	end,
	["a scale that didn't change"] = function()
		play("unchanged", false)
	end,
})
