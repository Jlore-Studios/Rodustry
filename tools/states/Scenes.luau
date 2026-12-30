--!strict
-- Rodustry: original file (GPL-3.0).
-- What the server of the place that plays the states (Place.server.luau) puts into its world for those that need more than an empty sector:
--
--   local scenes = Scenes(module)     module: gives a module of the game's by its path under src/core, "gen/Groups"
--   scenes.base()                     2,000 buildings around the core. All of them stand, and nothing runs out
--   scenes.fight()                    300 units, a third of them the core's, the rest against them. None dies, so it goes on as long as it is looked at
--   scenes.clear()                    takes all of that away again
--   scenes.sector()                   has the sector that is played captured, and the next one open, as somebody has it who goes there
--
-- The same each time: a base has the same buildings at the same places, and a fight begins with the same units. It is no place's to have in a game.
return function(module: (path: string) -> any): any
	local Groups = module("gen/Groups")
	local Call = module("gen/Call")
	local ContentType = module("ctype/ContentType")
	local Vars = module("Vars")

	local scenes = {}
	scenes.BUILDINGS, scenes.UNITS = 2000, 300
	-- So much more than usual does each of those who fight stand.
	scenes.TOUGH = 100000

	local BLOCKS = {
		"conveyor",
		"duo",
		"conveyor",
		"copper-wall",
		"conveyor",
		"junction",
		"hail",
		"conveyor",
		"router",
		"battery",
		"conveyor",
		"titanium-wall",
		"conveyor",
		"solar-panel",
		"conveyor",
		"arc",
		"conveyor",
		"bridge-conveyor",
		"conveyor",
		"sorter",
	}
	-- About as the bench's crowd has them.
	local KINDS = { "dagger", "nova", "flare", "dagger", "mace", "atrax", "dagger", "zenith", "horizon", "fortress" }

	local put: { any } = {}
	local came: { any } = {}
	local rulesBefore: { canGameOver: boolean, infiniteResources: boolean }? = nil

	-- What is there stays, whatever hits it, and the round goes on.
	local function rules(on: boolean)
		local own = Vars.state.rules
		if on and rulesBefore == nil then
			rulesBefore = { canGameOver = own.canGameOver, infiniteResources = own.infiniteResources }
			own.canGameOver, own.infiniteResources = false, true
		elseif not on and rulesBefore ~= nil then
			own.canGameOver, own.infiniteResources = rulesBefore.canGameOver, rulesBefore.infiniteResources
			rulesBefore = nil
		end
		for _, team in { own.defaultTeam, own.waveTeam } do
			local of = own.teams:get(team)
			of.unitHealthMultiplier = if on then scenes.TOUGH else 1
			of.blockHealthMultiplier = if on then scenes.TOUGH else 1
		end
		Call.setRules(own)
	end

	function scenes.base(): number
		local team = Vars.state.rules.defaultTeam
		local core = team:core()
		rules(true)
		for ring = 4, math.max(Vars.world:width(), Vars.world:height()) do
			for y = -ring, ring do
				for x = -ring, ring do
					if math.max(math.abs(x), math.abs(y)) ~= ring or #put >= scenes.BUILDINGS then
						continue
					end
					local tile = Vars.world:tile(core.tile.x + x, core.tile.y + y)
					if
						tile ~= nil
						and tile:block():isAir()
						and not tile:floor():isDeep()
						and not tile:floor().isLiquid
					then
						local block = Vars.content:block(BLOCKS[#put % #BLOCKS + 1])
						tile:setNet(block, team, (x + y) % 4)
						table.insert(put, tile)
					end
				end
			end
		end
		return #put
	end

	function scenes.fight(): number
		local own, other = Vars.state.rules.defaultTeam, Vars.state.rules.waveTeam
		local core = own:core()
		rules(true)
		local size = Vars.tilesize
		for i = 0, scenes.UNITS - 1 do
			local ours = i % 3 == 0
			-- In rows, those of the core around it and the others beyond.
			local turn = i * 2.4
			local far = (if ours then 6 else 16) + i % 10
			local unit = Vars.content:unit(KINDS[i % #KINDS + 1]):spawn(
				if ours then own else other,
				core.x + math.cos(turn) * far * size,
				core.y + math.sin(turn) * far * size
			)
			table.insert(came, unit)
		end
		return #came
	end

	function scenes.clear(): number
		local air = Vars.content:block("air")
		for _, tile in put do
			tile:setNet(air)
		end
		for _, unit in came do
			if unit:isAdded() then
				Call.unitDespawn(unit)
			end
		end
		Groups.bullet:clear()
		table.clear(put)
		table.clear(came)
		rules(false)
		return 0
	end

	function scenes.sector(): number
		local sector = Vars.state.rules.sector
		if not sector:isCaptured() then
			Call.sectorCapture()
		end
		Vars.content:getByName(ContentType.sector, "frozenForest"):unlock()
		for _, name in { "copper", "lead" } do
			Vars.state.rules.defaultTeam:core().items:set(Vars.content:item(name), 4000)
		end
		return 0
	end

	return scenes
end
