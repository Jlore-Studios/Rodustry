--!strict
-- Rodustry: original file (GPL-3.0).
-- The table a building is configured with, step by step against Java's: the "config" case of
-- tools/extract/VectorsUnitsFragments.java, whose buildings tell what they are asked.
local Align = require("../../../../src/core/arc/util/Align")
local BlockConfigFragment = require("../../../../src/core/ui/fragments/BlockConfigFragment")
local Core = require("../../../../src/core/arc/Core")
local Events = require("../../../../src/core/arc/Events")
local EventType = require("../../../../src/core/game/EventType")
local fragments = require("../../../fragments")
local Icon = require("../../../../src/core/gen/Icon") :: any
local keep = require("../../../keep")
local Tex = require("../../../../src/core/gen/Tex") :: any
local Vars = require("../../../../src/core/Vars") :: any

local tell, bits = fragments.tell, fragments.bits

local function building(name: string, block: string): any
	local build = { taps = true, hides = false, name = name, block = Vars.content:block(block), valid = true }
	function build.isValid(self: any): boolean
		return self.valid
	end
	function build.configTapped(self: any): boolean
		tell(name, "tapped")
		return self.taps
	end
	function build.shouldHideConfigure(self: any, _player: any): boolean
		return self.hides
	end
	function build.onConfigureClosed(_self: any)
		tell(name, "closed")
	end
	function build.updateTableAlign(_self: any, into: any)
		tell(name, "align", bits(into.originX), bits(into.originY))
		into:setPosition(120.5, 90, Align.top)
	end
	function build.buildConfiguration(_self: any, into: any)
		if name ~= "c" then
			into:background(Tex.pane)
		end
		into:button(Icon.play, function()
			tell(name, "played")
		end):size(40)
		into:add(name)
	end
	return build
end

return keep({ Core, Vars }, {
	["a building's configuration shows, hides and tells the building as Java's does"] = function()
		fragments.hosted(function()
			local f: any = nil
			local builds = { building("abc", "unloader"), building("bcaab", "sorter"), building("c", "unloader") }
			fragments.play("config", function(root)
				f = BlockConfigFragment.new()
				f:build(root)
			end, {
				show = function(v)
					f:showConfig(builds[v + 1])
				end,
				hide = function()
					f:hideConfig()
				end,
				force = function()
					f:forceHide()
				end,
				reset = function()
					Events.fire(EventType.ResetEvent.new())
				end,
				taps = function(v)
					builds[v + 1].taps = not builds[v + 1].taps
				end,
				hides = function(v)
					builds[v + 1].hides = not builds[v + 1].hides
				end,
				gone = function(v)
					builds[v + 1].valid = false
				end,
				back = function(v)
					builds[v + 1].valid = true
				end,
				air = function(v)
					builds[v + 1].block = Vars.content:block("air")
				end,
				tell = function()
					local selected = f:getSelected()
					tell(f:isShown(), if selected == nil then "none" else selected.name, f:hasConfigMouse())
				end,
			})
		end)
	end,
})
