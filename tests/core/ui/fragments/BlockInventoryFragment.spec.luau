--!strict
-- Rodustry: original file (GPL-3.0).
-- The items of a building the player tapped, step by step against Java's: the "inventory" cases of
-- tools/extract/VectorsUnitsFragments.java, a written one and random ones, with what they ask of the server.
local BlockInventoryFragment = require("../../../../src/core/ui/fragments/BlockInventoryFragment")
local Core = require("../../../../src/core/arc/Core")
local Events = require("../../../../src/core/arc/Events")
local EventType = require("../../../../src/core/game/EventType")
local fragments = require("../../../fragments")
local GameState = require("../../../../src/core/core/GameState") :: any
local keep = require("../../../keep")
local Num = require("../../../../src/core/java/Num")
local PosComp = require("../../../../src/core/entities/comp/PosComp") :: any
local Team = require("../../../../src/core/game/Team") :: any
local Tile = require("../../../../src/core/world/Tile")
local Vars = require("../../../../src/core/Vars") :: any

local tell, bits = fragments.tell, fragments.bits
local f32 = Num.f32

local STATES = { "paused", "playing", "menu" }

local function place(name: string, x: number, y: number): any
	local block = Vars.content:block(name)
	local build = block:newBuilding():create(block, Team.crux)
	local tile: any = Tile.new(x, y)
	build.tile = tile
	tile.build = build
	build:set(f32(x * 8 + block.offset), f32(y * 8 + block.offset))
	return build
end

local function play(name: string)
	Vars.state = GameState.new()
	Vars.state:set(GameState.State.playing)
	local unit = Vars.content:unit("alpha"):create(Team.sharded)
	local player = {
		team = Team.sharded,
		unit = unit,
		x = 60,
		y = 50,
		within = PosComp.within,
		getX = PosComp.getX,
		getY = PosComp.getY,
	}
	function player.dead(_self: any): boolean
		return unit.dead
	end
	Vars.player = player
	local items = Vars.content:items()
	local builds = {
		place("container", 9, 8),
		place("vault", 3, 4),
		place("bridge-conveyor", 12, 1),
		place("copper-wall", 5, 5),
	}
	local f: any, parent: any = nil, nil
	local locked = false
	builds[1].canWithdraw = function(): boolean
		return not locked
	end
	fragments.client = true
	fragments.play(name, function(root)
		f = BlockInventoryFragment.new()
		f:build(root)
		parent = root
	end, {
		show = function(v)
			f:showFor(builds[v + 1])
		end,
		hide = function()
			f:hide()
		end,
		load = function()
			Events.fire(EventType.WorldLoadEvent.new())
		end,
		copper = function(v)
			builds[v // 10 + 1].items:set(Vars.content:item("copper"), v % 10)
		end,
		fill = function(v)
			local build = builds[v // 100 + 1]
			local i = 0
			for _, item in items do
				build.items:set(item, if i % (1 + v % 100) == 0 then 1 + (i + 1) ^ 3 * 37 else 0)
				i += 1
			end
		end,
		empty = function(v)
			builds[v + 1].items:clear()
		end,
		lock = function(v)
			locked = v > 0
		end,
		lead = function(v)
			builds[1].items:set(Vars.content:item("lead"), v)
		end,
		many = function(v)
			builds[2].items:set(Vars.content:item("lead"), v)
		end,
		away = function(v)
			player.x, player.y = v, 50
		end,
		held = function(v)
			if v < 0 then
				unit:clearItem()
			else
				unit.stack:set(items:get(v // 100), v % 100)
			end
		end,
		dead = function(v)
			unit.dead = v > 0
		end,
		state = function(v)
			Vars.state:set(GameState.State[STATES[v + 1]])
		end,
		gone = function(v)
			builds[v + 1].tile.build = nil
		end,
		back = function(v)
			builds[v + 1].tile.build = builds[v + 1]
		end,
		client = function(v)
			fragments.client = v > 0
		end,
		tell = function()
			local last = f.lastItem
			tell(
				f.holding,
				f.held,
				bits(f.holdTime),
				bits(f.emptyTime),
				f.buildField ~= nil,
				if last == nil then nil else last.name,
				parent:isTransform(),
				f.table:hasActions()
			)
		end,
	})
end

local function played(from: number, to: number): () -> ()
	return function()
		fragments.hosted(function()
			Events.on(EventType.WithdrawEvent, function(e: any)
				tell("withdrawn", e.tile.block.name, e.player == Vars.player, e.item.name, e.amount)
			end)
			for i = from, to do
				play(`inventory{i}`)
			end
		end)
	end
end

return keep({ Core, Vars }, {
	["the items of a building show, and are taken, as Java's"] = played(0, 0),
	["and through random steps"] = played(1, 4),
})
