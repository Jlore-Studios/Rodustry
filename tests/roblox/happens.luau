--!strict
-- Rodustry: original file (GPL-3.0).
-- What may happen to a campaign's world in each tick while it is written beside its game (SaveAhead), for the specs of that: with
-- keptcampaigns.base() in it.
local Call = require("../../src/core/gen/Call") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local keptcampaigns = require("./keptcampaigns")
local Vars = require("../../src/core/Vars") :: any

local item, put, core = keptcampaigns.item, keptcampaigns.put, keptcampaigns.core

local function unit(name: string): any
	for _, one in Groups.unit do
		if one.type.name == name then
			return one
		end
	end
	return error(`no {name}`)
end

-- What may happen in each tick of a save. (x, y) is the core's tile, and base() says what is by it.
export type Happens = {
	name: string,
	plain: boolean?,
	begin: ((it: any, x: number, y: number) -> ())?,
	each: (beat: number, x: number, y: number, ana: any) -> (),
}

local happens: { Happens } = {
	{
		name = "buildings are put and broken",
		each = function(beat, x, y)
			put("router", x - 20 + beat % 20, y - 12)
			if beat >= 4 then
				Vars.world:tile(x - 20 + (beat - 4) % 20, y - 12):setAir()
			end
		end,
	},
	{
		name = "a unit builds, and the core pays",
		begin = function(_, x, y)
			for i = 0, 5 do
				Call.setTile(
					Vars.world:tile(x - 4 + i * 2, y + 6),
					Vars.content:block("air"),
					Vars.state.rules.defaultTeam,
					0
				)
			end
		end,
		each = function(beat, x, y)
			local BuildPlan = require("../../src/core/entities/units/BuildPlan") :: any
			local alpha = unit("alpha")
			if beat % 3 == 0 and beat < 18 then
				alpha:addBuild(BuildPlan.new(x - 4 + beat // 3 * 2, y + 6, 0, Vars.content:block("copper-wall")))
				alpha.updateBuilding = true
			end
		end,
	},
	{
		name = "items go from a storage by the core and from one far off into it",
		each = function(_, x, y)
			local near, far = Vars.world:build(x + 3, y), Vars.world:build(x + 10, y + 10)
			near.items:remove(item("titanium"), 1)
			core().items:add(item("titanium"), 1)
			far.items:remove(item("silicon"), 3)
			core().items:add(item("silicon"), 3)
		end,
	},
	{
		name = "a launch pad is filled and emptied",
		each = function(beat, x, y)
			local pad = Vars.world:build(x + 16, y)
			local amount = if beat % 6 < 3 then 5 else -5
			pad.items:add(item("copper"), amount)
			core().items:add(item("copper"), -amount)
		end,
	},
	{
		name = "a unit picks up a storage and a crafter with what is in them, and puts them down elsewhere",
		each = function(beat, x, y)
			local mega = unit("mega")
			if beat % 4 == 0 then
				mega:set((x + 20) * 8, (y + 6) * 8)
				mega:dropLastPayload()
				mega:dropLastPayload()
			elseif beat % 4 == 2 then
				local from = if beat % 8 == 2 then Vars.world:build(x + 10, y - 6) else nil
				mega:pickup(from or Vars.world:build(x + 20, y + 6))
			end
		end,
	},
	{
		name = "a unit takes items out of a crafter and brings them to a turret, another crafter and the core",
		begin = function(_, x, y)
			Vars.world:build(x + 10, y - 6).items:set(item("graphite"), 60)
			local turret = Vars.world:build(x + 14, y - 6)
			turret.ammo:clear()
			turret.totalAmmo = 0
			unit("poly"):clearItem()
		end,
		each = function(beat, x, y)
			local poly, press = unit("poly"), Vars.world:build(x + 10, y - 6)
			if beat % 2 == 0 then
				Call.takeItems(press, item("graphite"), 1, poly)
			else
				local to = if beat % 6 == 1
					then Vars.world:build(x + 14, y - 6)
					elseif beat % 6 == 3 then press
					else core()
				Call.transferItemTo(poly, item("graphite"), 1, poly.x, poly.y, to)
			end
		end,
	},
	{
		name = "something is researched, and the core pays",
		each = function(beat, _, _, ana)
			if beat == 5 then
				ana.link:send({ type = "research", content = "conveyor" })
			elseif beat == 9 then
				ana.link:send({ type = "research", content = "junction" })
			end
		end,
	},
	{
		name = "a unit that carries items and a building is lost, and so are buildings",
		each = function(beat, x, y)
			if beat == 6 then
				unit("mega"):kill()
				unit("poly"):kill()
			elseif beat == 8 then
				Vars.world:build(x + 10, y + 10):kill()
				Vars.world:build(x + 14, y - 6):kill()
			end
		end,
	},
}

return happens
