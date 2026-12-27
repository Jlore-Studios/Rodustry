--!strict
-- Rodustry: original file (GPL-3.0).
-- What happens in the worlds of tools/agree besides what they do by themselves. An order is plain data, so that a world and its orders can be written
-- down and made smaller (shrink.luau): `do` says what, and where is a tile, never a building, which may be another by then. The parity scenarios'
-- actions (tools/parity/lib.luau) are here too, and what those lack: what boosts, slows, freezes, carries off, fills, empties and drains.
-- What lives on Erekir, where a sector's orders bring these instead of Serpulo's.
local EREKIR = string.split(
	"stell locus precept vanquish conquer merui cleroi anthicus tecta collaris elude avert obviate quell disrupt evoke incite emanate",
	" "
)

return function(load: (path: string) -> any, world: () -> any): (what: any) -> string?
	local lib = load("tools/parity/lib")
	local Vars = load("src/core/Vars")
	local Groups, Team = load("src/core/gen/Groups"), load("src/core/game/Team")
	local Num, Mathf = load("src/core/java/Num"), load("src/core/arc/math/Mathf")
	local InputHandler = load("src/core/input/InputHandler")
	local Damage = load("src/core/entities/Damage")
	local Idle = load("src/core/entities/Idle")
	local BuildPlan = load("src/core/entities/units/BuildPlan")
	lib.begin()

	local NULL = load("tools/parity/digest").NULL
	-- The same with this side's null.
	local function own(value: any): any
		if type(value) ~= "table" then
			return value
		elseif value.null == true then
			return NULL
		end
		local out = {}
		for key, one in value do
			out[key] = own(one)
		end
		return out
	end

	local function team(name: string): any
		for _, one in Team.all do
			if one.name == name then
				return one
			end
		end
		return error(`no team {name}`, 0)
	end
	local function build(what: any): any
		local found = Vars.world:build(what.x, what.y)
		return if found ~= nil and not found.dead then found else nil
	end
	-- All that stand, by their tiles.
	local function standing(): { any }
		local all, tiles = {}, Vars.world.tiles
		for i = 0, tiles.width * tiles.height - 1 do
			local tile = tiles:geti(i)
			if tile.build ~= nil and tile.build.tile == tile then
				table.insert(all, tile.build)
			end
		end
		return all
	end
	-- What it takes, by its own word: some of each, up to `most` of one.
	local function fill(one: any, most: number)
		for _, item in Vars.content:items() do
			for _ = 1, most do
				if one.items == nil and one.ammo == nil or not one:acceptItem(one, item) then
					break
				end
				one:handleItem(one, item)
			end
		end
		if one.liquids ~= nil then
			for _, liquid in Vars.content:liquids() do
				if one:acceptLiquid(one, liquid) then
					one:handleLiquid(
						one,
						liquid,
						Num.f32(Num.f32(one.block.liquidCapacity - one.liquids:get(liquid)) * 0.5)
					)
					break
				end
			end
		end
	end
	-- A type of units by its name, or if those die in this world's environment, as all of Serpulo's do on Erekir, another that lives there.
	local function lives(name: string, other: string?): any
		local kind = Vars.content:unit(name)
		if kind:supportsEnv(Vars.state.rules.env) then
			return kind
		end
		return Vars.content:unit(other or if name == "poly" then "incite" else EREKIR[kind.id % #EREKIR + 1])
	end
	local function unit(what: any): any
		local all = Groups.unit
		return if all:size() == 0 then nil else all:index(what.unit % all:size())
	end

	local ACTS: { [string]: (what: any) -> () } = {
		put = function(what)
			local tile = Vars.world:tile(what.x, what.y)
			if tile ~= nil then
				tile:setNet(Vars.content:block(what.block), team(what.team or "sharded"), what.rotation or 0)
			end
		end,
		away = function(what)
			local one = build(what)
			if one ~= nil then
				one.tile:remove()
			end
		end,
		-- as a player's hand does (InputHandler.rotateBlock)
		turned = function(what)
			local one = build(what)
			if one ~= nil then
				one.rotation = Mathf.modInt(one.rotation + (what.by or 1), 4)
				one:updateProximity()
				one:noSleep()
			end
		end,
		hurt = function(what)
			local one = build(what)
			if one ~= nil then
				one:damage(Num.f32(one.maxHealth * what.part))
			end
		end,
		healed = function(what)
			local one = build(what)
			if one ~= nil then
				one:heal()
			end
		end,
		killed = function(what)
			local one = build(what)
			if one ~= nil then
				one:kill()
			end
		end,
		filled = function(what)
			local one = build(what)
			if one ~= nil then
				fill(one, what.most)
			end
		end,
		-- A map's ruins are the player's and work, and so does what stands outside the part of it that is open yet.
		revived = function()
			Vars.state.rules.limitMapArea = false
			for _, one in standing() do
				if one.team == Team.derelict then
					one:changeTeam(Vars.state.rules.defaultTeam)
				end
				if not one.enabled and one:allowUpdate() then
					Idle.changed(one)
					one.enabled = true
				end
			end
		end,
		-- All of the player's buildings get a little of what they take, and batteries a charge.
		stocked = function(what)
			for _, one in standing() do
				if one.team == Vars.state.rules.defaultTeam then
					fill(one, what.most)
					if one.block.consPower ~= nil and one.block.consPower.buffered then
						one.power.graph:chargeBatteries(what.most * 100)
					end
				end
			end
		end,
		-- as somebody's hand does
		given = function(what)
			local one, item = build(what), Vars.content:item(what.item)
			local amount = if one ~= nil and one.items ~= nil then one:acceptStack(item, what.amount, nil) else 0
			if amount > 0 then
				one:handleStack(item, amount, nil)
			end
		end,
		emptied = function(what)
			local one = build(what)
			if one ~= nil then
				-- A belt counts its items apart from where they lie, so they are taken off it, as an unloader or a unit does.
				if one.items ~= nil and one.block.group == load("src/core/world/meta/BlockGroup").transportation then
					for _, item in Vars.content:items() do
						one:removeStack(item, one.items:get(item))
					end
				elseif one.items ~= nil then
					one.items:clear()
				end
				if one.liquids ~= nil then
					one.liquids:clear()
				end
			end
		end,
		taken = function(what)
			local one = build(what)
			if one ~= nil and one.items ~= nil and one.items:first() ~= nil then
				one:removeStack(one.items:first(), what.amount)
			end
		end,
		team = function(what)
			local one = build(what)
			if one ~= nil then
				one:changeTeam(team(what.team))
			end
		end,
		boosted = function(what)
			local one = build(what)
			if one ~= nil then
				one:applyBoost(what.by, what.ticks)
			end
		end,
		slowed = function(what)
			local one = build(what)
			if one ~= nil then
				one:applySlowdown(what.by, what.ticks)
			end
		end,
		switched = function(what)
			local one = build(what)
			if one ~= nil then
				one:control(load("src/core/logic/LAccess").enabled, if one.enabled then 0 else 1, 0, 0, 0)
			end
		end,
		drained = function(what)
			local one = build(what)
			if one ~= nil and one.power ~= nil and one.power.graph ~= nil then
				one.power.graph:useBatteries(what.amount)
			end
		end,
		-- to or from what stands at another tile
		linked = function(what)
			local one, other = build(what), Vars.world:build(what.to[1], what.to[2])
			if one ~= nil and other ~= nil then
				one:onConfigureBuildTapped(other)
			end
		end,
		suppressed = function(what)
			local one = build(what)
			if one ~= nil then
				one:applyHealSuppression(what.ticks)
			end
		end,
		-- One that carries comes for it, and puts it down elsewhere
		carried = function(what)
			local one = build(what)
			if one ~= nil then
				local by = lives(what.by or "oct", "emanate"):spawn(one.team, one.x, one.y)
				InputHandler.pickedBuildPayload(by, one, true)
			end
		end,
		dropped = function(_what)
			for _, one in Groups.unit:copy() do
				if one.payloads ~= nil and one.payloads.size > 0 then
					InputHandler.payloadDropped(one, one.x, one.y)
				end
			end
		end,
		blast = function(what)
			Damage.damage(
				if what.team ~= nil then team(what.team) else nil,
				what.x * 8,
				what.y * 8,
				what.radius * 8,
				what.amount
			)
		end,
		come = function(what)
			local one = lives(what.type):spawn(team(what.team), what.x * 8, what.y * 8)
			if what.command ~= nil and one.controller.command ~= nil then
				one.controller:command(load("src/core/ai/UnitCommand")[what.command .. "Command"])
			end
			if what.plan ~= nil and one.plans ~= nil then
				one:addBuild(
					if what.plan.breaking
						then BuildPlan.new(what.plan.x, what.plan.y)
						else BuildPlan.new(
							what.plan.x,
							what.plan.y,
							what.plan.rotation or 0,
							Vars.content:block(what.plan.block)
						)
				)
			end
		end,
		hit = function(what)
			local one = unit(what)
			if one ~= nil then
				one:damage(Num.f32(one.maxHealth * what.part))
			end
		end,
		goes = function(what)
			local one = unit(what)
			if one ~= nil and one.controller.commandPosition ~= nil then
				one.controller:commandPosition(load("src/core/arc/math/geom/Vec2").new(what.x * 8, what.y * 8))
			end
		end,
		mines = function(what)
			local one = unit(what)
			if one ~= nil then
				one.mineTile = Vars.world:tile(what.x, what.y)
			end
		end,
		ruled = function(what)
			Vars.state.rules[what.rule] = what.value
		end,
		-- What comes from other sectors, an item a second.
		imported = function(what)
			local info, items = Vars.state.rules.sector.info, Vars.content:items()
			local rates = table.create(items.size, 0)
			for name, rate in what.rates do
				local item = Vars.content:item(name)
				-- a pad takes only what is known
				item:quietUnlock()
				rates[item.id + 1] = rate
			end
			info.importRateCache = rates
		end,
		next = function()
			load("src/api/Host").current().logic:runWave()
		end,
		join = function(what)
			world():join({ id = what.id, name = what.id, team = what.team, admin = true })
		end,
		asks = function(what)
			world():apply(what.id, what.intent)
		end,
	}

	return function(ordered: any): string?
		local what = own(ordered)
		if what.near then
			-- counted from the core
			local core = Vars.state.rules.defaultTeam:core()
			if core == nil then
				return nil
			end
			for _, place in { what, what.record } do
				if place.x ~= nil then
					place.x += core.tile.x
					place.y += core.tile.y
				end
			end
		end
		local act = ACTS[what["do"]]
		local ok, problem = pcall(
			if act ~= nil
				then act
				elseif what["do"] == "fill" then function()
					lib.fill(what.record, what.record.x, what.record.y)
				end
				elseif what["do"] == "unit-put" then function()
					lib.spawnUnit(what.record)
				end
				else lib.act,
			what
		)
		return if ok then nil else string.gsub(string.split(tostring(problem), "\n")[1], "^.-src/", "src/") :: any
	end
end
