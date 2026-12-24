--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/entities/EntityCollisions.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: floats rounded per step; collide(EntityGroup) is collideEntityGroup.

-- Moves entities against solid tiles, and finds the entities that hit each other.
--
-- The translation:
--   - SolidPred, a functional interface, is a Luau function (x, y) -> boolean, x and y in tiles.
--   - move(entity, deltax, deltay) checks against EntityCollisions.solid, as Java's shorter overload does.
--   - collide(floats, out) keeps the name, and collide(EntityGroup) is collideEntityGroup (CLAUDE.md, rule 3).
--   - The scratch rectangles belong to the instance (Vars.collisions), as Java's fields do. overlapsTile reads the
--     width move last left in r1: that is upstream's code, and it is kept.
--   - Java looks at the tiles around the box in each of a move's steps, two or more. Mostly none of them is solid, so move first looks
--     at the tiles that the box comes to on its whole way, one to six, and if it can pass goes there at once (pass).
--   - A bullet asks the tree of units of each team but its own, and nearly all find nobody. So a pass over the bullets first marks
--     the squares of the map that a unit is in now, with its team, and a bullet in a square that has none of another team asks no
--     tree (nobodyNear). A tree's query goes by where its units are now, and so do the marks. What a hit runs may move units, so
--     each hit has them made anew, and after the third the pass goes on without.
local Geometry = require("../arc/math/geom/Geometry")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Rect = require("../arc/math/geom/Rect")
local Seq = require("../arc/struct/Seq")
local Squares = require("./Squares")
local Vec2 = require("../arc/math/geom/Vec2")
local lazy = require("../java/lazy")

local vars = lazy(function(): any
	return (require :: any)("../Vars")
end)

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

local EntityCollisions = {}
EntityCollisions.__index = EntityCollisions

export type SolidPred = (x: number, y: number) -> boolean

-- move in 1-unit chunks (can this be made more efficient?)
local seg, maxDelta = 1, 1000
-- Vars.tilesize
local tilesize = 8

type Fields = {
	-- tile collisions
	vector: any,
	l1: any,
	r1: Rect.Rect,
	r2: Rect.Rect,
	tmp: Rect.Rect,
	-- entity collisions
	arrOut: Seq.Seq,
	hitCons: (any) -> (),
	treeCons: (any) -> (),
}

export type EntityCollisions = typeof(setmetatable({} :: Fields, EntityCollisions))

-- Vars, on first use: it requires this module.
local function world(): any
	return vars().world
end

-- Java's Math.round(float).
local function round(value: number): number
	local whole = math.floor(value + 0.5)
	-- Num.toInt, but for what no map reaches
	return if whole > -2147483648 and whole < 2147483647 then whole + 0 else Num.toInt(whole)
end

-- BulletComp's getCollisions, which asks the teams' trees. It sets this.
EntityCollisions.asksTeams = nil :: any

-- The squares that units are in now, in world units a side: by row and column the id of the team, or MIXED.
local SQUARE, ROW, MIXED = 64, 65536, -1
-- What is farther out than any map isn't marked, nor is a bullet's box that is in more squares a side than this looked up.
local FAR, SPAN = 1000000, 3
local marks: { [number]: number } = {}
-- Whether they are right, and how often this pass may make them yet.
local marked, turns = false, 0
-- Whether the pass is a long one (collideEntityGroup).
local whole = false

-- Marks where the units of the teams' trees are: TeamData.units has the same as the tree, or more. False if it can't say.
local function mark(): boolean
	table.clear(marks)
	for _, data in vars().state.teams.present.items do
		local tree, units = data.unitTree, data.units
		-- A client's may wait to be asked, and will have these.
		if not data.treeWaits then
			if tree == nil or tree.totalObjects == 0 then
				continue
			elseif tree.totalObjects > units.size then
				return false
			end
		end
		local team = data.team.id
		for _, unit in units.items do
			local x, y, reach = unit.x, unit.y, unit.hitSize / 2 + 1
			if not (math.abs(x) < FAR and math.abs(y) < FAR and reach < FAR) then
				return false
			end
			for row = (y - reach) // SQUARE, (y + reach) // SQUARE do
				for at = row * ROW + (x - reach) // SQUARE, row * ROW + (x + reach) // SQUARE do
					local was = marks[at]
					if was == nil then
						marks[at] = team
					elseif was ~= team then
						marks[at] = MIXED
					end
				end
			end
		end
	end
	return true
end

-- Whether no unit of a team other than this one has a box that overlaps a rectangle.
local function nobodyNear(x: number, y: number, width: number, height: number, team: number): boolean
	if not marked then
		if turns == 0 then
			return false
		end
		turns -= 1
		marked = mark()
		if not marked then
			turns = 0
			return false
		end
	end
	local left, right = x // SQUARE, (x + width) // SQUARE
	local bottom, top = y // SQUARE, (y + height) // SQUARE
	if not (right - left < SPAN and top - bottom < SPAN and math.abs(x) < FAR and math.abs(y) < FAR) then
		return false
	end
	for row = bottom, top do
		for at = row * ROW + left, row * ROW + right do
			local is = marks[at]
			if is ~= nil and is ~= team then
				return false
			end
		end
	end
	return true
end

local updateCollision: (self: EntityCollisions, solid: any) -> ()

function EntityCollisions.new(): EntityCollisions
	local self = setmetatable(
		{
			vector = Vec2.new(),
			l1 = Vec2.new(),
			r1 = Rect.new(),
			r2 = Rect.new(),
			tmp = Rect.new(),
			arrOut = Seq.new(),
			hitCons = nil :: any,
			treeCons = nil :: any,
		} :: Fields,
		EntityCollisions
	)
	self.hitCons = function(solid: any)
		updateCollision(self, solid)
	end
	self.treeCons = function(tree: any)
		tree:intersect(self.r2, self.arrOut)
	end
	return self
end

function EntityCollisions.moveCheck(
	self: EntityCollisions,
	entity: any,
	deltax: number,
	deltay: number,
	solidCheck: SolidPred
)
	if not solidCheck(entity:tileX(), entity:tileY()) then
		self:move(entity, deltax, deltay, solidCheck)
	end
end

-- A coordinate after a move's steps in its direction, and the smallest and the largest near edge of the boxes that moveDelta would look
-- around with, all as it rounds them.
local function steps(at: number, half: number, delta: number): (number, number, number)
	local low, high = math.huge, -math.huge
	local sign = if delta < 0 then -1 else 1
	repeat
		local near = f32(at - half)
		local edge = f32(near + math.min(math.abs(delta), seg) * sign)
		at = f32(at + f32(edge - near))
		low, high = math.min(low, edge), math.max(high, edge)
		delta = if math.abs(delta) >= seg then f32(delta - seg * sign) else 0
	until delta == 0
	return at, low, high
end

-- The whole of a move, if nothing solid is on its way. False if something may be: then nothing was changed.
-- r1 is the entity's tile hitbox, a square around it.
local function pass(self: EntityCollisions, entity: any, deltax: number, deltay: number, solidCheck: SolidPred): boolean
	if math.abs(deltax) > tilesize or math.abs(deltay) > tilesize then
		return false
	end
	local r1 = self.r1
	local size, startY = r1.width, r1.y
	local half = f32(size / 2)
	local x, left, right = steps(entity.x, half, deltax)
	-- The steps to the side have made a float of it, and 0 of -0.
	local y, bottom, top = steps(f32(entity.y + 0), half, deltay)
	-- Its box while it goes to the side, and to the side while it goes up or down
	bottom, top = math.min(bottom, startY), math.max(top, startY)
	local endX = f32(x - half)
	left, right = math.min(left, endX), math.max(right, endX)

	-- the tiles that such a box overlaps: they are centered
	local firstColumn, lastColumn =
		(left + tilesize / 2) // tilesize, -(-(f32(right + size) + tilesize / 2) // tilesize) - 1
	local firstRow, lastRow = (bottom + tilesize / 2) // tilesize, -(-(f32(top + size) + tilesize / 2) // tilesize) - 1
	if solidCheck == EntityCollisions.solid then
		-- in place, as in moveDelta
		local tiles = vars().world.tiles
		local array, width = tiles.array, tiles.width
		if firstColumn < 0 or firstRow < 0 or lastColumn >= width or lastRow >= tiles.height then
			return false
		end
		for row = firstRow * width + 1, lastRow * width + 1, width do
			for at = row + firstColumn, row + lastColumn do
				local tile = array[at]
				if
					tile == nil
					or tile.blockField.solid
					or tile.floorField.solid
					or tile.build ~= nil and tile:solid()
				then
					return false
				end
			end
		end
	else
		for column = firstColumn, lastColumn do
			for row = firstRow, lastRow do
				if solidCheck(column, row) then
					return false
				end
			end
		end
	end
	entity:set(x, y)
	return true
end

-- move(entity, deltax, deltay) and move(entity, deltax, deltay, solidCheck).
function EntityCollisions.move(
	self: EntityCollisions,
	entity: any,
	deltax: number,
	deltay: number,
	solidCheck: SolidPred?
)
	local check: SolidPred = if solidCheck ~= nil then solidCheck else EntityCollisions.solid
	-- check for NaN
	if (math.abs(deltax) < f32(0.0001) and math.abs(deltay) < f32(0.0001)) or deltax ~= deltax or deltay ~= deltay then
		return
	end

	deltax = Mathf.clamp(deltax, -maxDelta, maxDelta)
	deltay = Mathf.clamp(deltay, -maxDelta, maxDelta)

	local movedx = false
	entity:hitboxTile(self.r1)
	if pass(self, entity, deltax, deltay, check) then
		return
	end
	local r = math.max(round(f32(self.r1.width / tilesize)), 1)

	while math.abs(deltax) > 0 or not movedx do
		movedx = true
		self:moveDelta(entity, Num.min(math.abs(deltax), seg) * Mathf.sign(deltax), 0, r, true, check)

		if math.abs(deltax) >= seg then
			deltax = f32(deltax - seg * Mathf.sign(deltax))
		else
			deltax = 0
		end
	end

	local movedy = false

	while math.abs(deltay) > 0 or not movedy do
		movedy = true
		self:moveDelta(entity, 0, Num.min(math.abs(deltay), seg) * Mathf.sign(deltay), r, false, check)

		if math.abs(deltay) >= seg then
			deltay = f32(deltay - seg * Mathf.sign(deltay))
		else
			deltay = 0
		end
	end
end

function EntityCollisions.moveDelta(
	self: EntityCollisions,
	entity: any,
	deltax: number,
	deltay: number,
	r: number,
	x: boolean,
	solidCheck: SolidPred
)
	local r1, tmp = self.r1, self.tmp
	entity:hitboxTile(r1)
	-- Java keeps the first corner in r2, the same hitbox asked for again
	local startX, startY = r1.x, r1.y
	r1.x = f32(startX + deltax)
	r1.y = f32(startY + deltay)

	local tilex = round(f32(f32(r1.x + f32(r1.width / 2)) / tilesize))
	local tiley = round(f32(f32(r1.y + f32(r1.height / 2)) / tilesize))

	-- EntityCollisions.solid, in place: a unit that moves asks for eighteen tiles
	local plain = solidCheck == EntityCollisions.solid
	local tiles = if plain then vars().world.tiles else nil
	local array, width, height = nil, 0, 0
	if plain then
		array, width, height = tiles.array, tiles.width, tiles.height
	end

	for dx = -r, r do
		-- tmp:overlaps(r1), before the tile is asked for: the box is in one or two columns of the three, and as many rows. It
		-- moves only where a tile is in its way, so a column that it isn't in at the start has none.
		local column = f32((dx + tilex) * tilesize - tilesize / 2)
		if not (column < f32(r1.x + r1.width) and f32(column + tilesize) > r1.x) then
			continue
		end
		for dy = -r, r do
			local row = f32((dy + tiley) * tilesize - tilesize / 2)
			if not (row < f32(r1.y + r1.height) and f32(row + tilesize) > r1.y) then
				continue
			end
			local wx, wy = dx + tilex, dy + tiley
			local blocked = false
			if plain then
				local tile = if wx < 0 or wx >= width or wy < 0 or wy >= height then nil else array[wy * width + wx + 1]
				blocked = tile == nil
					or tile.blockField.solid
					or tile.floorField.solid
					or tile.build ~= nil and tile:solid()
			else
				blocked = solidCheck(wx, wy)
			end
			if blocked then
				tmp:setSize(tilesize):setCenter(wx * tilesize, wy * tilesize)

				if tmp:overlaps(r1) then
					local v = Geometry.overlap(r1, tmp, x)
					r1.x = f32(r1.x + v.x)
					r1.y = f32(r1.y + v.y)
				end
			end
		end
	end

	entity:trns(f32(r1.x - startX), f32(r1.y - startY))
end

function EntityCollisions.overlapsTile(self: EntityCollisions, rect: Rect.Rect, solidChecker: SolidPred?): boolean
	if solidChecker == nil then
		return false
	end

	local vector = self.vector
	rect:getCenter(vector)
	local r = math.max(round(f32(self.r1.width / tilesize)), 1)

	-- assumes tiles are centered
	local tilex = round(f32(vector.x / tilesize))
	local tiley = round(f32(vector.y / tilesize))

	for dx = -r, r do
		for dy = -r, r do
			local wx, wy = dx + tilex, dy + tiley
			if solidChecker(wx, wy) then
				if self.r2:setCentered(wx * tilesize, wy * tilesize, tilesize):overlaps(rect) then
					return true
				end
			end
		end
	end
	return false
end

function EntityCollisions.updatePhysics(_self: EntityCollisions, group: any)
	group:fillTree()

	-- HitboxComp.updateLastPosition for each
	local items = group.array.items
	for i = 1, group.array.size do
		local entity = items[i]
		local x, y = entity.x, entity.y
		entity.deltaX = f32(x - entity.lastX)
		entity.deltaY = f32(y - entity.lastY)
		entity.lastX = x
		entity.lastY = y
	end
end

function EntityCollisions.legsSolid(x: number, y: number): boolean
	local tile = world():tile(x, y)
	return tile == nil or tile:legSolid()
end

function EntityCollisions.waterSolid(x: number, y: number): boolean
	local tile = world():tile(x, y)
	return tile == nil or tile:solid() or not tile:floor().isLiquid
end

function EntityCollisions.solid(x: number, y: number): boolean
	-- world.tile(x, y), in place: a unit that moves asks for eighteen tiles
	local tile = vars().world.tiles:get(x, y)
	return tile == nil or tile:solid()
end

local function checkCollide(self: EntityCollisions, a: any, b: any)
	local r1, r2, l1 = self.r1, self.r2, self.l1
	a:hitbox(r1)
	b:hitbox(r2)

	r1.x = f32(r1.x + f32(a.lastX - a:getX()))
	r1.y = f32(r1.y + f32(a.lastY - a:getY()))
	r2.x = f32(r2.x + f32(b.lastX - b:getX()))
	r2.y = f32(r2.y + f32(b.lastY - b:getY()))

	local vax = f32(a:getX() - a.lastX)
	local vay = f32(a:getY() - a.lastY)
	local vbx = f32(b:getX() - b.lastX)
	local vby = f32(b:getY() - b.lastY)

	if a ~= b and a:collides(b) and b:collides(a) then
		l1:set(a:getX(), a:getY())
		local collide = r1:overlaps(r2)
			or EntityCollisions.collide(
				r1.x,
				r1.y,
				r1.width,
				r1.height,
				vax,
				vay,
				r2.x,
				r2.y,
				r2.width,
				r2.height,
				vbx,
				vby,
				l1
			)
		if collide then
			marked = false
			a:collision(b, l1.x, l1.y)
			b:collision(a, l1.x, l1.y)
		end
	end
end

-- Whether two moving boxes touch within a frame, and where the first one's center is when they do.
function EntityCollisions.collide(
	x1: number,
	y1: number,
	w1: number,
	h1: number,
	vx1: number,
	vy1: number,
	x2: number,
	y2: number,
	w2: number,
	h2: number,
	vx2: number,
	vy2: number,
	out: any
): boolean
	local px, py = vx1, vy1

	vx1 = f32(vx1 - vx2)
	vy1 = f32(vy1 - vy2)

	local xInvEntry, yInvEntry
	local xInvExit, yInvExit

	if vx1 > 0 then
		xInvEntry = f32(x2 - f32(x1 + w1))
		xInvExit = f32(f32(x2 + w2) - x1)
	else
		xInvEntry = f32(f32(x2 + w2) - x1)
		xInvExit = f32(x2 - f32(x1 + w1))
	end

	if vy1 > 0 then
		yInvEntry = f32(y2 - f32(y1 + h1))
		yInvExit = f32(f32(y2 + h2) - y1)
	else
		yInvEntry = f32(f32(y2 + h2) - y1)
		yInvExit = f32(y2 - f32(y1 + h1))
	end

	local xEntry = f32(xInvEntry / vx1)
	local xExit = f32(xInvExit / vx1)
	local yEntry = f32(yInvEntry / vy1)
	local yExit = f32(yInvExit / vy1)

	local entryTime = Num.max(xEntry, yEntry)
	local exitTime = Num.min(xExit, yExit)

	if entryTime > exitTime or xExit < 0 or yExit < 0 or xEntry > 1 or yEntry > 1 then
		return false
	else
		local dx = f32(f32(x1 + f32(w1 / 2)) + f32(px * entryTime))
		local dy = f32(f32(y1 + f32(h1 / 2)) + f32(py * entryTime))

		out:set(dx, dy)

		return true
	end
end

-- collide(EntityGroup).
-- With `long`, for a client's bullets that made the way of several ticks at once (src/view/Shots), each meets all that are in its box.
-- Without it, as upstream has it, checkCollide leaves the box of the first one it asked, and only what overlaps that is asked after it.
function EntityCollisions.collideEntityGroup(self: EntityCollisions, groupa: any, long: boolean?)
	-- one that begins within another leaves that one's marks to be made anew
	marked, turns, whole = false, 3, long == true
	groupa:each(self.hitCons)
	marked, turns, whole = false, 0, false
end

function updateCollision(self: EntityCollisions, solid: any)
	local r1, r2, arrOut = self.r1, self.r2, self.arrOut
	arrOut:clear()

	-- on a server, the number of a look at the squares that the units are in (Squares), by which few trees are asked
	local teams, look = nil :: any, 0
	if solid.getCollisions == EntityCollisions.asksTeams then
		-- the box below, or a little more
		local x, y, lastX, lastY, size = solid.x, solid.y, solid.lastX, solid.lastY, solid.hitSize + 2
		local left, bottom = math.min(x, lastX) - size / 2, math.min(y, lastY) - size / 2
		local width, height = math.abs(x - lastX) + size, math.abs(y - lastY) + size
		local others
		teams = vars().state.teams
		others, look = Squares.anyUnit(teams.number, solid.team, left, bottom, left + width, bottom + height)
		if not others or (look == 0 and nobodyNear(left, bottom, width, height, solid.team.id)) then
			return
		end
	end

	solid:hitbox(r1)
	r1.x = f32(r1.x + f32(solid.lastX - solid:getX()))
	r1.y = f32(r1.y + f32(solid.lastY - solid:getY()))

	solid:hitbox(r2)
	r2:merge(r1)

	-- get all targets based on what entity wants to collide with
	if look > 0 then
		-- BulletComp's, but for the teams that have nobody there. Whom a bullet meets first goes by the order, but most meet one at most: then
		-- the lists of units will do.
		local seen, team = Squares.units.seen, solid.team
		local right, top = f32(r2.x + r2.width), f32(r2.y + r2.height)
		local all = true
		for _, other in teams.present.items do
			if other.team ~= team and (seen[other.team.id] or 0) >= look and other.units.size > 0 then
				all = other:listed(r2.x, r2.y, right, top, arrOut) and arrOut.size <= 1
				if not all then
					arrOut:clear()
					break
				end
			end
		end
		if not all then
			for _, other in teams.present.items do
				if other.team ~= team and (seen[other.team.id] or 0) >= look and other.units.size > 0 then
					other:tree():intersect(r2, arrOut)
				end
			end
		end
	else
		solid:getCollisions(self.treeCons)
	end

	-- Java holds the array and its size here, so a collision that starts another pass doesn't cut this one short
	local items = arrOut.items
	local size = arrOut.size
	local x, y, width, height = r2.x, r2.y, r2.width, r2.height

	for i = 1, size do
		local sc = items[i]
		sc:hitbox(r1)
		if r2:overlaps(r1) then
			checkCollide(self, solid, sc)
			if whole then
				r2.x, r2.y, r2.width, r2.height = x, y, width, height
			end
			-- break out of loop when this object hits something
			if not solid:isAdded() then
				return
			end
		end
	end
end

return EntityCollisions
