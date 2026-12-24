--!strict
-- Rodustry: original file (GPL-3.0).
-- Holds what the port keeps, or finds on a shorter way, to what comes of asking anew as Java does, while a side of the soak plays:
--   - whom a turret finds among the buildings, which it keeps (BlockIndexer.findEnemyTile)
--   - which unit is found (Units.closestEnemy, bestEnemy), for which only the teams are asked that may be near (Squares)
--   - that Squares leaves nobody out: no unit of a team's tree, and no building (squares)
--   - where a move ends that meets nothing solid (EntityCollisions.move), step by step
-- With `many`, the lists and squares of units are used from so many teams on (Teams.MANY).
export type Fresh = {
	wrong: { [string]: { count: number, first: string } },
	checked: { [string]: number },
	-- Goes through all units and buildings. Between two updates.
	squares: (self: Fresh) -> (),
	stop: (self: Fresh) -> (),
}

return function(load: (path: string) -> any, many: number?): Fresh
	local Vars = load("src/core/Vars")
	local BlockIndexer, Units = load("src/core/ai/BlockIndexer"), load("src/core/entities/Units")
	local Squares, Teams = load("src/core/entities/Squares"), load("src/core/game/Teams")
	local EntityCollisions, Mathf = load("src/core/entities/EntityCollisions"), load("src/core/arc/math/Mathf")
	local Num = load("src/core/java/Num")
	local f32 = Num.f32

	local self: any = { wrong = {}, checked = {} }
	local undo: { () -> () } = {}

	local function count(what: string)
		self.checked[what] = (self.checked[what] or 0) + 1
	end
	local function wrong(what: string, text: string)
		local known = self.wrong[what]
		if known == nil then
			self.wrong[what] = { count = 1, first = text }
		else
			known.count += 1
		end
	end
	local function replace(class: any, name: string, by: (was: any) -> any)
		local was = class[name]
		class[name] = by(was)
		table.insert(undo, function()
			class[name] = was
		end)
	end
	local function name(what: any): string
		if what == nil then
			return "nobody"
		end
		local kind = what.type or what.block
		return `{kind.name} {what.id} of {what.team.name} at {what.x}, {what.y}`
	end

	if many ~= nil then
		local was = Teams.MANY
		Teams.MANY = many
		table.insert(undo, function()
			Teams.MANY = was
		end)
	end

	-- With every tree asked, as upstream asks them.
	local all = false
	local function mayBe(was: any): any
		return function(...: any): (boolean, number)
			if all then
				return true, 0
			end
			return was(...)
		end
	end
	replace(Squares, "look", mayBe)
	replace(Squares, "anyUnit", mayBe)

	-- How often something was kept, and how often a change of buildings ended it.
	replace(Squares, "holds", function(was)
		return function(squares: any, puts: number, ...: any): boolean
			local holds = was(squares, puts, ...)
			if squares.puts ~= puts then
				count(if holds then "kept past a change" else "ended by a change")
			end
			return holds
		end
	end)

	replace(BlockIndexer, "findEnemyTile", function(was)
		return function(
			indexer: any,
			team: any,
			x: number,
			y: number,
			range: number,
			a: any,
			b: any,
			source: any,
			keeper: any
		): any
			local found = was(indexer, team, x, y, range, a, b, source, keeper)
			if not all then
				all = true
				local anew = was(indexer, team, x, y, range, a, b, source, nil)
				all = false
				local what = if keeper ~= nil then "a turret's building" else "a building"
				count(what)
				if anew ~= found then
					wrong(what, `{name(keeper)} of range {range} has {name(found)}, and it is {name(anew)}`)
				end
			end
			return found
		end
	end)
	for _, which in { "closestEnemy", "bestEnemy" } do
		replace(Units, which, function(was)
			return function(...: any): any
				local found = was(...)
				if not all then
					all = true
					local anew = was(...)
					all = false
					count(which)
					if anew ~= found then
						local team, x, y, range = ...
						wrong(which, `{team.name} at {x}, {y} within {range} has {name(found)}, and it is {name(anew)}`)
					end
				end
				return found
			end
		end)
	end

	replace(EntityCollisions, "move", function(was)
		return function(collisions: any, entity: any, deltax: number, deltay: number, solidCheck: any)
			local fromX, fromY = entity.x, entity.y
			was(collisions, entity, deltax, deltay, solidCheck)
			if
				deltax ~= deltax
				or deltay ~= deltay
				or (math.abs(deltax) < f32(0.0001) and math.abs(deltay) < f32(0.0001))
			then
				return
			end
			local x, y = entity.x, entity.y
			entity.x, entity.y = fromX, fromY
			entity:hitboxTile(collisions.r1)
			local around = math.max(Mathf.round(f32(collisions.r1.width / 8)), 1)
			local check = if solidCheck ~= nil then solidCheck else EntityCollisions.solid
			for _, sideways in { true, false } do
				local delta = math.clamp(if sideways then deltax else deltay, -1000, 1000)
				repeat
					local step = math.min(math.abs(delta), 1) * Mathf.sign(delta)
					collisions:moveDelta(
						entity,
						if sideways then step else 0,
						if sideways then 0 else step,
						around,
						sideways,
						check
					)
					delta = if math.abs(delta) >= 1 then f32(delta - Mathf.sign(delta)) else 0
				until delta == 0
			end
			count("a move")
			if entity.x ~= x or entity.y ~= y then
				wrong(
					"a move",
					`{name(entity)} went from {fromX}, {fromY} by {deltax}, {deltay} to {x}, {y}, and it is {entity.x}, {entity.y}`
				)
			end
			entity.x, entity.y = x, y
		end
	end)

	function self.squares(_self: any)
		local teams, indexer = Vars.state.teams, Vars.indexer
		if Squares.owned() == teams.number then
			for _, data in teams.present.items do
				for i = 1, data.units.size do
					local unit = data.units.items[i]
					local half = unit.hitSize / 2
					-- Short looks go by the fine squares, long ones by the broad.
					for _, reach in { 0, 150 } do
						local _, look = Squares.anyUnit(
							teams.number,
							nil,
							unit.x - half - reach,
							unit.y - half - reach,
							unit.x + half + reach,
							unit.y + half + reach
						)
						count("a unit's squares")
						if look > 0 and (Squares.units.seen[data.team.id] or 0) < look then
							wrong("a unit's squares", `{name(unit)} isn't in them`)
						end
					end
				end
			end
		end
		for _, build in load("src/core/gen/Groups").build do
			-- Only those that stand on their tile are in a tree.
			if build.tile ~= nil and build.tile.build == build and teams:get(build.team).buildingTree ~= nil then
				local half = build:hitSize() / 2
				for _, reach in { 0, 150 } do
					local left, bottom = build.x - half - reach, build.y - half - reach
					local _, look =
						indexer.squares:look(-1, left, bottom, build.x + half + reach, build.y + half + reach)
					count("a building's squares")
					if look > 0 and (indexer.squares.seen[build.team.id] or 0) < look then
						wrong("a building's squares", `{name(build)} isn't in them`)
					end
				end
			end
		end
	end

	function self.stop(_self: any)
		for i = #undo, 1, -1 do
			undo[i]()
		end
		table.clear(undo)
	end

	return self
end
