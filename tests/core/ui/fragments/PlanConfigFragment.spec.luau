--!strict
-- Rodustry: original file (GPL-3.0).
-- The table a build plan is configured with, step by step against Java's: the "plan" cases of
-- tools/extract/VectorsUnitsFragments.java, on real blocks and plans.
local BuildPlan = require("../../../../src/core/entities/units/BuildPlan")
local Core = require("../../../../src/core/arc/Core") :: any
local Events = require("../../../../src/core/arc/Events")
local EventType = require("../../../../src/core/game/EventType")
local fragments = require("../../../fragments")
local GameState = require("../../../../src/core/core/GameState") :: any
local keep = require("../../../keep")
local PlanConfigFragment = require("../../../../src/core/ui/fragments/PlanConfigFragment")
local screens = require("../../../screens")
local Seq = require("../../../../src/core/arc/struct/Seq")
local Team = require("../../../../src/core/game/Team") :: any
local Vars = require("../../../../src/core/Vars") :: any
local World = require("../../../../src/core/core/World") :: any

local tell, bits = fragments.tell, fragments.bits

local BLOCKS: { any } =
	{ "sorter", "ground-factory", "liquid-source", "copper-wall", "power-node", false, "sorter", "unloader" }

local function play(name: string)
	local content = Vars.content
	Vars.state = GameState.new()
	Vars.state:set(GameState.State.playing)
	-- Planets has the planets of the content loaded last, which another spec's can be
	Vars.state.rules.planet = content:planet("serpulo")
	Vars.world = World.new()
	Vars.world:resize(20, 20):fill()
	local unit = content:unit("alpha"):create(Team.sharded)
	Vars.player = {
		team = Team.sharded,
		unit = unit,
		dead = function(): boolean
			return unit.dead
		end,
	}
	local selected = Seq.new()
	Vars.control = {
		input = {
			selectPlans = selected,
			config = {
				hideConfig = function()
					tell("hideConfig")
				end,
			},
		},
	}
	for _, all in { content:liquids(), content:units() } do
		for _, of in all do
			of.uiIcon = Core.atlas:find(of.name .. "-shown")
			of.localizedName = of.name
		end
	end
	local plans: { any } = {}
	for i, block in BLOCKS do
		plans[i] = BuildPlan.new(
			i * 2,
			2 + i,
			0,
			if block then content:block(block) else nil,
			if i == 7 then content:item("lead") elseif i == 2 then 1 else nil
		)
		if i < 8 then
			unit.plans:addLast(plans[i])
		end
	end
	local f = PlanConfigFragment.new()
	fragments.play(name, function(root)
		f:build(root)
	end, {
		show = function(v)
			f:showConfig(plans[v + 1])
		end,
		hide = function()
			f:hide()
		end,
		force = function()
			f:forceHide()
		end,
		reset = function()
			Events.fire(EventType.ResetEvent.new())
		end,
		built = function(v)
			plans[v + 1]:tile().blockField = plans[v + 1].block
		end,
		razed = function(v)
			plans[v + 1]:tile().blockField = content:block("air")
		end,
		queue = function(v)
			if not unit.plans:remove(plans[v + 1]) then
				unit.plans:addLast(plans[v + 1])
			end
		end,
		select = function(v)
			if not selected:remove(plans[v + 1]) then
				selected:add(plans[v + 1])
			end
		end,
		move = function(v)
			plans[v // 100 + 1].x = v % 100
		end,
		dead = function(v)
			unit.dead = v > 0
		end,
		pick = function(v)
			local e = screens.element(v)
			if e ~= nil and e:isDescendantOf(screens.element(1)) then
				-- upstream throws for a button of a table that is hiding: it has no plan by then
				local ok, thrown = pcall(e.fireClick, e)
				if not ok then
					if f.selected ~= nil or not string.find(tostring(thrown), "index nil with 'config'") then
						error(thrown, 0)
					end
					tell("threw")
				end
			end
		end,
		tell = function()
			local at, configs = -1, {}
			for i, plan in plans do
				if plan == f.selected then
					at = i - 1
				end
				local config = plan.config
				configs[i] = (if type(config) == "table" then config.name elseif config == nil then "null" else config)
					.. ","
			end
			tell(f.table.visibleField, bits(f.table.originX), bits(f.table.originY), at, table.concat(configs))
		end,
	})
end

local function played(from: number, to: number): () -> ()
	return function()
		fragments.hosted(function()
			for i = from, to do
				play(`plan{i}`)
			end
		end)
	end
end

return keep({ Core, Vars }, {
	["a plan's configuration shows, is picked and hides as Java's"] = played(0, 0),
	["and through random steps"] = played(1, 2),
})
