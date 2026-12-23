--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/Voronoi.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: sites are a Luau array, and what nothing reads is left out.

-- The borders between points, by Fortune's sweep: generate(values, minX, maxX, minY, maxY) returns a Seq of GraphEdges,
-- each a line from (x1, y1) to (x2, y2) within the given box, halfway between values[site1] and values[site2]. The two
-- are indices from 0, as Java's.
--
-- An edge's reg and ep are Luau arrays of its left and right site or end: Java's [LE] is [LE + 1]. A vertex' number and
-- an edge's, which upstream counts and never reads, aren't kept.
--
-- TODO in dire need of cleanup
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local Seq = require("../arc/struct/Seq")
local Sort = require("../arc/struct/Sort")
local Vec2 = require("../arc/math/geom/Vec2")

local f32, toInt = Num.f32, Num.toInt

local LE, RE = 0, 1

local Voronoi = {}
Voronoi.__index = Voronoi

type Site = { coord: any, sitenbr: number }

type Edge = {
	a: number,
	b: number,
	c: number,
	-- The ends, and the sites on each side.
	ep: { Site? },
	reg: { Site },
}

type Halfedge = {
	ELleft: Halfedge?,
	ELright: Halfedge?,
	ELedge: Edge?,
	deleted: boolean,
	ELpm: number,
	vertex: Site?,
	ystar: number,
	PQnext: Halfedge?,
}

export type GraphEdge = { x1: number, y1: number, x2: number, y2: number, site1: number, site2: number }

local minDistanceBetweenSites = 1

local function newSite(x: number, y: number, sitenbr: number): Site
	return { coord = Vec2.new(x, y), sitenbr = sitenbr }
end

function Voronoi.generate(values: { any }, minX: number, maxX: number, minY: number, maxY: number): Seq.Seq
	return (setmetatable({}, Voronoi) :: any):generateVoronoi(values, minX, maxX, minY, maxY)
end

function Voronoi.generateVoronoi(
	self: any,
	values: { any },
	minX: number,
	maxX: number,
	minY: number,
	maxY: number
): Seq.Seq
	self.allEdges = Seq.new()

	self.nsites = #values

	local rtsites = toInt(math.sqrt(self.nsites + 4))

	local sites: { Site } = table.create(self.nsites)
	self.sites = sites
	local first = values[1]
	local xmin, xmax = first.x, first.x
	local ymin, ymax = first.y, first.y
	for i, value in values do
		sites[i] = newSite(value.x, value.y, i - 1)

		if value.x < xmin then
			xmin = value.x
		elseif value.x > xmax then
			xmax = value.x
		end

		if value.y < ymin then
			ymin = value.y
		elseif value.y > ymax then
			ymax = value.y
		end
	end
	self.ymin = ymin

	Sort.instance():sort(sites, function(p1: Site, p2: Site): number
		local s1, s2 = p1.coord, p2.coord
		if s1.y < s2.y then
			return -1
		end
		if s1.y > s2.y then
			return 1
		end
		return Obj.compareTo(s1.x, s2.x) -- Float.compare
	end)

	self.deltay = f32(ymax - ymin)
	local deltax = f32(xmax - xmin)

	-- Check bounding box inputs - if mins are bigger than maxes, swap them
	if minX > maxX then
		minX, maxX = maxX, minX
	end
	if minY > maxY then
		minY, maxY = maxY, minY
	end
	self.borderMinX = minX
	self.borderMinY = minY
	self.borderMaxX = maxX
	self.borderMaxY = maxY

	self.siteidx = 0

	self.PQcount = 0
	self.PQmin = 0
	self.PQhashsize = 4 * rtsites
	-- By bucket, from 1: the head of its list.
	self.PQhash = table.create(self.PQhashsize)
	for i = 1, self.PQhashsize do
		self.PQhash[i] = self:newHe(nil, 0)
	end

	local ELhashsize = 2 * rtsites
	self.ELhashsize = ELhashsize
	-- By bucket, from 1: a half edge, or false.
	local ELhash: { any } = table.create(ELhashsize, false)
	self.ELhash = ELhash
	local ELleftend = self:newHe(nil, 0)
	local ELrightend = self:newHe(nil, 0)
	ELleftend.ELright = ELrightend
	ELrightend.ELleft = ELleftend
	ELhash[1] = ELleftend
	ELhash[ELhashsize] = ELrightend

	self.bottomsite = self:next()
	local newsite: Site? = self:next()
	-- The lowest vertex that waits: its x, and its ystar.
	local starX, starY = 0, 0
	while true do
		if self.PQcount ~= 0 then
			while self.PQhash[self.PQmin + 1].PQnext == nil do
				self.PQmin += 1
			end
			local lowest = self.PQhash[self.PQmin + 1].PQnext
			starX = lowest.vertex.coord.x
			starY = lowest.ystar
		end

		if
			newsite ~= nil
			and (self.PQcount == 0 or newsite.coord.y < starY or (newsite.coord.y == starY and newsite.coord.x < starX))
		then
			local coord = newsite.coord
			local bucket = toInt(f32(f32(f32(coord.x - xmin) / deltax) * ELhashsize))

			if bucket < 0 then
				bucket = 0
			end
			if bucket >= ELhashsize then
				bucket = ELhashsize - 1
			end

			local he: any = self:getHash(bucket)
			if he == nil then
				for i = 1, ELhashsize - 1 do
					he = self:getHash(bucket - i)
					if he ~= nil then
						break
					end
					he = self:getHash(bucket + i)
					if he ~= nil then
						break
					end
				end
			end
			if he == ELleftend or (he ~= ELrightend and self:right(he, coord)) then
				repeat
					he = he.ELright
				until not (he ~= ELrightend and self:right(he, coord))
				he = he.ELleft
			else
				repeat
					he = he.ELleft
				until not (he ~= ELleftend and not self:right(he, coord))
			end

			if bucket > 0 and bucket < ELhashsize - 1 then
				ELhash[bucket + 1] = he
			end
			local lbnd = he
			local rbnd = lbnd.ELright

			local bot = self:rightreg(lbnd)
			local e = self:bisect(bot, newsite)

			local bisector = self:newHe(e, LE)
			self:insert(lbnd, bisector)

			local p = self:intersect(lbnd, bisector)
			if p ~= nil then
				self:pqdelete(lbnd)
				self:pqinsert(lbnd, p, p.coord:dst(coord))
			end
			lbnd = bisector
			bisector = self:newHe(e, RE)
			self:insert(lbnd, bisector)

			p = self:intersect(bisector, rbnd)
			if p ~= nil then
				self:pqinsert(bisector, p, p.coord:dst(coord))
			end
			newsite = self:next()
		elseif self.PQcount ~= 0 then
			local curr = self.PQhash[self.PQmin + 1].PQnext
			self.PQhash[self.PQmin + 1].PQnext = curr.PQnext
			self.PQcount -= 1
			local lbnd = curr
			local llbnd = lbnd.ELleft
			local rbnd = lbnd.ELright
			local rrbnd = rbnd.ELright
			local bot = self:leftReg(lbnd)
			local top = self:rightreg(rbnd)

			local v = lbnd.vertex
			self:endpoint(lbnd.ELedge, lbnd.ELpm, v)
			self:endpoint(rbnd.ELedge, rbnd.ELpm, v)
			self:delete(lbnd)
			self:pqdelete(rbnd)
			self:delete(rbnd)
			local pm = LE

			if bot.coord.y > top.coord.y then
				bot, top = top, bot
				pm = RE
			end

			local e = self:bisect(bot, top)
			local bisector = self:newHe(e, pm)
			self:insert(llbnd, bisector)
			self:endpoint(e, RE - pm, v)

			local p = self:intersect(llbnd, bisector)
			if p ~= nil then
				self:pqdelete(llbnd)
				self:pqinsert(llbnd, p, p.coord:dst(bot.coord))
			end

			p = self:intersect(bisector, rrbnd)
			if p ~= nil then
				self:pqinsert(bisector, p, p.coord:dst(bot.coord))
			end
		else
			break
		end
	end

	local lbnd = ELleftend.ELright
	while lbnd ~= ELrightend do
		self:clipLine(lbnd.ELedge)
		lbnd = lbnd.ELright
	end

	return self.allEdges
end

function Voronoi.next(self: any): Site?
	self.siteidx += 1
	return self.sites[self.siteidx]
end

function Voronoi.bisect(_self: any, s1: Site, s2: Site): Edge
	-- get the difference in x dist between the sites
	local dx = f32(s2.coord.x - s1.coord.x)
	local dy = f32(s2.coord.y - s1.coord.y)
	-- make sure that the difference in positive
	local adx = if dx > 0 then dx else -dx
	local ady = if dy > 0 then dy else -dy
	local half = f32(f32(f32(dx * dx) + f32(dy * dy)) * 0.5)
	-- get the slope of the line
	local c = f32(f32(f32(s1.coord.x * dx) + f32(s1.coord.y * dy)) + half)
	local a, b

	if adx > ady then
		a = 1
		b = f32(dy / dx)
		c = f32(c / dx) -- set formula of line, with x fixed to 1
	else
		b = 1
		a = f32(dx / dy)
		c = f32(c / dy) -- set formula of line, with y fixed to 1
	end

	-- to begin with, there are no endpoints on the bisector - it goes to infinity
	return { a = a, b = b, c = c, ep = {}, reg = { s1, s2 } }
end

function Voronoi.pqbucket(self: any, he: Halfedge): number
	local bucket = toInt(f32(f32(f32(he.ystar - self.ymin) / self.deltay) * self.PQhashsize))
	if bucket < 0 then
		bucket = 0
	end
	if bucket >= self.PQhashsize then
		bucket = self.PQhashsize - 1
	end
	if bucket < self.PQmin then
		self.PQmin = bucket
	end
	return bucket
end

-- push the HalfEdge into the ordered linked list of vertices
function Voronoi.pqinsert(self: any, he: Halfedge, v: Site, offset: number)
	he.vertex = v
	he.ystar = f32(v.coord.y + offset)
	local last: Halfedge = self.PQhash[self:pqbucket(he) + 1]
	local next = last.PQnext
	while
		next ~= nil
		and (he.ystar > next.ystar or (he.ystar == next.ystar and v.coord.x > (next.vertex :: Site).coord.x))
	do
		last = next
		next = last.PQnext
	end
	he.PQnext = last.PQnext
	last.PQnext = he
	self.PQcount += 1
end

-- remove the HalfEdge from the list of vertices
function Voronoi.pqdelete(self: any, he: Halfedge)
	if he.vertex ~= nil then
		local last = self.PQhash[self:pqbucket(he) + 1]
		while last.PQnext ~= he do
			last = last.PQnext
		end

		last.PQnext = he.PQnext
		self.PQcount -= 1
		he.vertex = nil
	end
end

function Voronoi.newHe(_self: any, e: Edge?, pm: number): Halfedge
	return {
		ELleft = nil,
		ELright = nil,
		ELedge = e,
		deleted = false,
		ELpm = pm,
		vertex = nil,
		ystar = 0,
		PQnext = nil,
	}
end

function Voronoi.leftReg(self: any, he: Halfedge): Site
	local edge = he.ELedge
	if edge == nil then
		return self.bottomsite
	end
	return if he.ELpm == LE then edge.reg[LE + 1] else edge.reg[RE + 1]
end

function Voronoi.insert(_self: any, lb: Halfedge, newHe: Halfedge)
	newHe.ELleft = lb
	newHe.ELright = lb.ELright;
	(lb.ELright :: Halfedge).ELleft = newHe
	lb.ELright = newHe
end

-- This delete routine can't reclaim node, since pointers from hash table may be present.
function Voronoi.delete(_self: any, he: Halfedge)
	(he.ELleft :: Halfedge).ELright = he.ELright;
	(he.ELright :: Halfedge).ELleft = he.ELleft
	he.deleted = true
end

-- Get entry from hash table, pruning any deleted nodes
function Voronoi.getHash(self: any, b: number): Halfedge?
	if b < 0 or b >= self.ELhashsize then
		return nil
	end
	local he = self.ELhash[b + 1]
	if not he then
		return nil
	end
	if not he.deleted then
		return he
	end

	-- Hash table points to deleted half edge. Patch as necessary.
	self.ELhash[b + 1] = false
	return nil
end

function Voronoi.clipLine(self: any, e: Edge)
	local x1, x2 = e.reg[1].coord.x, e.reg[2].coord.x
	local y1, y2 = e.reg[1].coord.y, e.reg[2].coord.y

	-- if the distance between the two points this line was created from is less than the square root of 2, then ignore it
	local w, h = f32(x2 - x1), f32(y2 - y1)
	if math.sqrt(f32(f32(w * w) + f32(h * h))) < minDistanceBetweenSites then
		return
	end
	local pxmin, pxmax = self.borderMinX, self.borderMaxX
	local pymin, pymax = self.borderMinY, self.borderMaxY
	local a, b, c = e.a, e.b, e.c

	local s1, s2
	if a == 1 and b >= 0 then
		s1, s2 = e.ep[2], e.ep[1]
	else
		s1, s2 = e.ep[1], e.ep[2]
	end

	if a == 1 then
		y1 = pymin
		if s1 ~= nil and s1.coord.y > pymin then
			y1 = s1.coord.y
		end
		if y1 > pymax then
			y1 = pymax
		end
		x1 = f32(c - f32(b * y1))
		y2 = pymax
		if s2 ~= nil and s2.coord.y < pymax then
			y2 = s2.coord.y
		end

		if y2 < pymin then
			y2 = pymin
		end
		x2 = f32(c - f32(b * y2))
		if (x1 > pxmax and x2 > pxmax) or (x1 < pxmin and x2 < pxmin) then
			return
		end
		if x1 > pxmax then
			x1 = pxmax
			y1 = f32(f32(c - x1) / b)
		end
		if x1 < pxmin then
			x1 = pxmin
			y1 = f32(f32(c - x1) / b)
		end
		if x2 > pxmax then
			x2 = pxmax
			y2 = f32(f32(c - x2) / b)
		end
		if x2 < pxmin then
			x2 = pxmin
			y2 = f32(f32(c - x2) / b)
		end
	else
		x1 = pxmin
		if s1 ~= nil and s1.coord.x > pxmin then
			x1 = s1.coord.x
		end
		if x1 > pxmax then
			x1 = pxmax
		end
		y1 = f32(c - f32(a * x1))
		x2 = pxmax
		if s2 ~= nil and s2.coord.x < pxmax then
			x2 = s2.coord.x
		end
		if x2 < pxmin then
			x2 = pxmin
		end
		y2 = f32(c - f32(a * x2))
		if (y1 > pymax and y2 > pymax) or (y1 < pymin and y2 < pymin) then
			return
		end
		if y1 > pymax then
			y1 = pymax
			x1 = f32(f32(c - y1) / a)
		end
		if y1 < pymin then
			y1 = pymin
			x1 = f32(f32(c - y1) / a)
		end
		if y2 > pymax then
			y2 = pymax
			x2 = f32(f32(c - y2) / a)
		end
		if y2 < pymin then
			y2 = pymin
			x2 = f32(f32(c - y2) / a)
		end
	end

	self.allEdges:add({
		x1 = x1,
		y1 = y1,
		x2 = x2,
		y2 = y2,
		site1 = e.reg[1].sitenbr,
		site2 = e.reg[2].sitenbr,
	} :: GraphEdge)
end

function Voronoi.endpoint(self: any, e: Edge, lr: number, s: Site)
	e.ep[lr + 1] = s
	if e.ep[RE - lr + 1] == nil then
		return
	end
	self:clipLine(e)
end

function Voronoi.right(_self: any, el: Halfedge, p: any): boolean
	local e = el.ELedge :: Edge
	local topsite = e.reg[2].coord
	local rightOf = p.x > topsite.x
	if rightOf and el.ELpm == LE then
		return true
	end
	if not rightOf and el.ELpm == RE then
		return false
	end

	local above
	if e.a == 1 then
		local b = e.b
		local dyp = f32(p.y - topsite.y)
		local dxp = f32(p.x - topsite.x)
		local fast = false
		if (not rightOf and b < 0) or (rightOf and b >= 0) then
			above = dyp >= f32(b * dxp)
			fast = above
		else
			above = f32(p.x + f32(p.y * b)) > e.c
			if b < 0 then
				above = not above
			end
			if not above then
				fast = true
			end
		end
		if not fast then
			local dxs = f32(topsite.x - e.reg[1].coord.x)
			-- The right side is a double's.
			above = f32(b * f32(f32(dxp * dxp) - f32(dyp * dyp))) < f32(dxs * dyp) * (1 + 2 * dxp / dxs + f32(b * b))
			if b < 0 then
				above = not above
			end
		end
	else
		local yl = f32(e.c - f32(e.a * p.x))
		local t1 = f32(p.y - yl)
		local t2 = f32(p.x - topsite.x)
		local t3 = f32(yl - topsite.y)
		above = f32(t1 * t1) > f32(f32(t2 * t2) + f32(t3 * t3))
	end
	return (el.ELpm == LE) == above
end

function Voronoi.rightreg(self: any, he: Halfedge): Site
	local edge = he.ELedge
	if edge == nil then
		return self.bottomsite
	end

	return if he.ELpm == LE then edge.reg[RE + 1] else edge.reg[LE + 1]
end

function Voronoi.intersect(_self: any, el1: Halfedge, el2: Halfedge): Site?
	local e1, e2 = el1.ELedge, el2.ELedge
	if e1 == nil or e2 == nil then
		return nil
	end

	local top1, top2 = e1.reg[2], e2.reg[2]
	if top1 == top2 then
		return nil
	end

	local d = f32(f32(e1.a * e2.b) - f32(e1.b * e2.a))
	if -1.0e-10 < d and d < 1.0e-10 then
		return nil
	end

	local xint = f32(f32(f32(e1.c * e2.b) - f32(e2.c * e1.b)) / d)
	local yint = f32(f32(f32(e2.c * e1.a) - f32(e1.c * e2.a)) / d)

	local el, e
	if top1.coord.y < top2.coord.y or (top1.coord.y == top2.coord.y and top1.coord.x < top2.coord.x) then
		el, e = el1, e1
	else
		el, e = el2, e2
	end

	local rightOfSite = xint >= e.reg[2].coord.x
	if (rightOfSite and el.ELpm == LE) or (not rightOfSite and el.ELpm == RE) then
		return nil
	end

	return newSite(xint, yint, 0)
end

return Voronoi
