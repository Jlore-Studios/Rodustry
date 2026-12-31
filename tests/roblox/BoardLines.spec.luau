--!strict
-- Rodustry: original file (GPL-3.0).
-- Belts in a line as one part (roblox/client/render/BoardLines.luau): what is seen of a board has to be, in each frame and at each place, what it is
-- with a part for each belt.
local assert = require("../assert")
local Board = require("../../src/view/Board")
local BoardLines = require("../../roblox/client/render/BoardLines")
local BoardParts = require("../../roblox/client/render/BoardParts")
local Rand = require("../../src/core/arc/math/Rand")

local AWAY = "away"
local PIXELS = 32

-- A picture of 32 by 32, whose color says which it is.
local function region(red: number, width: number?): any
	return { red = red, width = width or PIXELS, height = PIXELS }
end

local function belt(from: number): { any }
	return { region(from), region(from + 1), region(from + 2), region(from + 3) }
end

-- A board on parts that only note what they are told. lined: whether belts in a line are one.
local function setup(lined: boolean): any
	local self: any = {
		board = Board.new(),
		sprites = {},
		told = 0,
		moved = 0,
		made = {},
		box = { -100, -100, 100, 100 },
		pixels = 4,
		level = 5,
	}
	local backend: any = { AWAY = AWAY }
	function backend.create(_self: any, look: any): any
		local sprite: any = { look = look }
		sprite.part = sprite
		self.sprites[sprite] = true
		return sprite
	end
	function backend.setLook(_self: any, sprite: any, look: any): boolean
		sprite.look = look
		return true
	end
	function backend.setColor() end
	function backend.setSize(_self: any, sprite: any, width: number, height: number)
		self.told += 1
		sprite.width, sprite.height = width, height
	end
	function backend.setFlip(_self: any, sprite: any, flipX: boolean, flipY: boolean)
		sprite.flipX, sprite.flipY = flipX, flipY
	end
	function backend.setPart(_self: any, sprite: any, u: number, v: number, u2: number, v2: number)
		sprite.shows = { u, v, u2, v2 }
	end
	function backend.frameOf(_self: any, _sprite: any, x: number, y: number, level: number, rotation: number): any
		return { x = x, y = y, level = level, rotation = rotation }
	end
	function backend.lifted(_self: any, frame: any, levels: number): any
		return if frame == AWAY
			then AWAY
			else { x = frame.x, y = frame.y, level = frame.level + levels, rotation = frame.rotation }
	end
	function backend.backOf(): any
		return AWAY
	end
	function backend.send(_self: any, parts: { any }, frames: { any })
		self.moved += #parts
		for n, sprite in parts do
			assert.truthy(self.sprites[sprite], "it is destroyed")
			sprite.at = frames[n]
		end
	end
	function backend.destroy(_self: any, sprite: any)
		self.sprites[sprite] = nil
	end
	local looks = {}
	local lines = if lined
		then BoardLines.new({
			read = function(from: any, ready: (any) -> ())
				local data = buffer.create(PIXELS * PIXELS * 4)
				for n = 0, PIXELS * PIXELS - 1 do
					buffer.writeu32(data, n * 4, 0xff000000 + from.red)
				end
				ready(if self.unread then nil else { data = data, width = PIXELS, height = PIXELS })
			end,
			make = function(width: number, height: number, pixels: buffer, ready: (any) -> ())
				local object = { width = width, height = height, red = buffer.readu8(pixels, 0) }
				table.insert(self.made, object)
				if self.wait then
					table.insert(self.wait, function()
						ready(object)
					end)
				else
					ready(object)
				end
			end,
		})
		else nil
	self.lines = lines
	self.parts = BoardParts.new(backend, function(from: any, x, y, width, height, rotation): any
		local look = looks[from]
		if look == nil then
			look = { kind = "image", red = from.red }
			looks[from] = look
		end
		return look, x, y, math.abs(width), math.abs(height), rotation, width < 0, height < 0
	end, lines)
	-- Belts are { x, y, turn, regions, flipped }, in tiles. clock says which picture.
	function self.frame(belts: { any }, clock: number)
		local board, box = self.board, self.box
		for _, one in belts do
			local member = one.standing
			if
				member ~= nil
				and member.group ~= nil
				and member.x == one.x * 8
				and member.y == one.y * 8
				and member.rotation == one.turn
			then
				member.turn = board.turn
				member.group.frame = clock % 4
				member.group.turn = board.turn
			else
				local width = if one.flipped then -8 else 8
				assert.truthy(board:join(one, one.regions, 1, clock % 4, one.x * 8, one.y * 8, width, 8, one.turn))
			end
		end
		board:sweep()
		self.told, self.moved = 0, 0
		if not self.skips then
			self.parts:see(board.step, self.level, box[1], box[2], box[3], box[4], self.pixels)
			self.parts:finish()
		end
		board:next()
	end
	-- What each tile in sight shows, and by how many parts.
	function self.seen(): ({ [string]: string }, number)
		local out, count = {}, 0
		local box = self.box
		for sprite in self.sprites do
			local at = sprite.at
			if at == nil or at == AWAY then
				continue
			end
			count += 1
			local look, tiles, red = sprite.look, 1, sprite.look.red
			local mirrored = sprite.flipX == true
			if look.object ~= nil then
				local shows = sprite.shows
				red = look.object.red
				mirrored = shows[3] < shows[1]
				tiles = math.abs(shows[3] - shows[1]) * 16
				assert.equal({ sprite.width, sprite.height, tiles % 1 }, { tiles * 8, 8, 0 })
				assert.equal(look.object.width, look.object.height * 16)
			end
			local cos, sin = math.cos(math.rad(at.rotation)), math.sin(math.rad(at.rotation))
			for n = 0, tiles - 1 do
				local along = (n - (tiles - 1) / 2) * 8
				-- 0 and not -0
				local x, y = math.round(at.x + cos * along) + 0, math.round(at.y + sin * along) + 0
				if x + 4 > box[1] and x - 4 < box[3] and y + 4 > box[2] and y - 4 < box[4] then
					local name, what = `{x} {y}`, `{red} {at.rotation} {mirrored} {at.level}`
					assert.truthy(out[name] == nil or out[name] == what, `{name}: {out[name]} and {what}`)
					out[name] = what
				end
			end
		end
		return out, count
	end
	return self
end

local function row(count: number, regions: { any }, y: number?, turn: number?): { any }
	local out = {}
	for n = 1, count do
		out[n] = { x = n - 1, y = y or 0, turn = turn or 0, regions = regions }
	end
	return out
end

local function count(set: any): number
	return (select(2, set.seen()))
end

return {
	["belts in a line are one part, once they have stood for some frames"] = function()
		local set, belts = setup(true), row(40, belt(1))
		set.box = { -400, -400, 400, 400 }
		for _ = 1, 15 do
			set.frame(belts, 0)
		end
		assert.equal(count(set), 40, "not yet")
		for _ = 1, 25 do
			set.frame(belts, 0)
		end
		assert.equal(count(set), 3, "16, 16 and 8")
		assert.equal(set.told, 0)
		set.frame(belts, 1)
		assert.equal(set.moved, 6, "to turn to the next picture moves 3 away and 3 there")
		assert.equal(set.made[1].width, 512)
	end,

	["those that come side by side are a line at once, if its image has been on the screen for long enough"] = function()
		local set, belts = setup(true), row(16, belt(1))
		-- They share their pictures with these.
		local others = row(40, belts[1].regions, 3)
		set.box = { -400, -400, 400, 400 }
		for _ = 1, 50 do
			set.frame(belts, 0)
		end
		assert.equal(count(set), 1)
		local before = 0
		for _ in set.sprites do
			before += 1
		end
		for _, one in others do
			table.insert(belts, one)
		end
		set.frame(belts, 0)
		assert.equal(count(set), 4, "16, 16 and 8, and the one that was there")
		local plain = setup(false)
		plain.box = set.box
		local alike = row(16, belts[1].regions)
		for _, one in row(40, belts[1].regions, 3) do
			table.insert(alike, one)
		end
		plain.frame(alike, 0)
		assert.equal((set.seen()), (plain.seen()))
		-- One by itself is one by itself.
		table.insert(belts, { x = 3, y = 9, turn = 0, regions = belts[1].regions })
		set.frame(belts, 0)
		assert.equal(count(set), 5)
	end,

	["what a line takes the place of stays under it while its image loads"] = function()
		local set, belts = setup(true), row(10, belt(1))
		local most = 0
		for _ = 1, 40 do
			set.frame(belts, 0)
			most = math.max(most, count(set))
		end
		assert.equal({ most, count(set) }, { 11, 1 })
	end,

	["one that goes or turns is seen to in that frame, and the others are a line again later"] = function()
		for _, when in { 23, 60 } do
			for _, change in { "goes", "turns" } do
				local set, plain = setup(true), setup(false)
				local belts, others = row(16, belt(1)), row(16, belt(1))
				for _ = 1, when do
					set.frame(belts, 0)
				end
				for _, all in { belts, others } do
					if change == "goes" then
						table.remove(all, 6)
					else
						all[6].turn = 90
					end
				end
				set.frame(belts, 0)
				plain.frame(others, 0)
				assert.equal((set.seen()), (plain.seen()), change)
				if when == 60 then
					assert.equal(count(set), if change == "goes" then 2 else 3, "the others are two lines at once")
				end
				for _ = 1, 60 do
					set.frame(belts, 0)
				end
				assert.equal((set.seen()), (plain.seen()), change)
				assert.equal(count(set), if change == "goes" then 2 else 3)
			end
		end
	end,

	["there are no lines while their images aren't there, nor where they can't be"] = function()
		local set, belts = setup(true), row(16, belt(1))
		set.wait = {}
		for _ = 1, 50 do
			set.frame(belts, 0)
		end
		assert.equal(count(set), 16)
		for _, ready in set.wait do
			ready()
		end
		for _ = 1, 20 do
			set.frame(belts, 0)
		end
		assert.equal(count(set), 1)
		local without = setup(true)
		without.unread = true
		for _ = 1, 50 do
			without.frame(row(16, belt(1)), 0)
		end
		assert.equal(count(without), 16)
	end,

	["images are as sharp as the screen has use for"] = function()
		local set, belts = setup(true), row(16, belt(1))
		local function height(): number
			for sprite in set.sprites do
				if sprite.at ~= nil and sprite.at ~= AWAY then
					return sprite.look.object.height
				end
			end
			return 0
		end
		for _, zoom in { { 4, 32 }, { 1.5, 16 }, { 0.5, 8 }, { 3, 32 } } do
			set.pixels = zoom[1]
			for _ = 1, 50 do
				set.frame(belts, 0)
			end
			assert.equal({ count(set), height() }, { 1, zoom[2] }, `{zoom[1]} pixels to a unit`)
		end
	end,

	["who is out of sight isn't moved as all turn, and shows the right picture once it is in sight"] = function()
		for _, lined in { true, false } do
			local set, belts = setup(lined), {}
			for y = 1, 12 do
				table.move(row(16, belt(1), y * 2), 1, 16, #belts + 1, belts)
			end
			-- All stay, as after a zoom.
			local function look(top: number, clock: number)
				set.box = { -200, 0, 200, top }
				set.board.box = { -200, 0, 200, 400 }
				set.frame(belts, clock)
			end
			for n = 1, 60 do
				look(400, n // 10)
			end
			local each = if lined then 1 else 16
			look(400, 100)
			look(400, 101)
			assert.equal(set.moved, 12 * each * 2, "all turn")
			-- The lowest three are in sight.
			for clock = 102, 130 do
				look(56, clock)
				assert.equal(set.moved, 3 * each * 2, `picture {clock}`)
				look(56, clock)
				assert.equal(set.moved, 0, "nothing turns")
			end
			look(88, 130)
			assert.equal(set.moved, 2 * each * 2, "two more come into sight")
			look(400, 130)
			assert.equal(set.moved, 7 * each * 2, "and the others")
		end
	end,

	["each belt in sight shows its picture, whatever comes, goes and turns as the camera zooms and flies"] = function()
		for seed = 1, 6 do
			local rand = Rand.new(seed)
			local kinds = { belt(1), belt(5) }
			local set = setup(seed % 2 == 0)
			local world: { any }, taken = {}, {}
			local function put(x: number, y: number, turn: number, regions: { any }, flipped: boolean)
				if taken[`{x} {y}`] == nil then
					taken[`{x} {y}`] = true
					table.insert(world, { x = x, y = y, turn = turn, regions = regions, flipped = flipped })
				end
			end
			for _ = 1, 25 do
				local x, y, turn = rand:randomInt(50) - 25, rand:randomInt(50) - 25, rand:randomInt(3)
				local kind, flipped = kinds[1 + rand:randomInt(1)], rand:randomInt(4) == 0
				for n = 0, rand:randomInt(20) do
					put(
						if turn % 2 == 0 then x + n else x,
						if turn % 2 == 0 then y else y + n,
						turn * 90,
						kind,
						flipped
					)
				end
			end
			local x, looked = 0, 0
			for round = 1, 700 do
				-- Out and in, and now and then to the side.
				local half = 100 + 70 * math.sin(round / 5)
				if round % 200 > 150 then
					x += 5
				elseif round % 200 == 0 then
					x = 0
				end
				if rand:chance(0.3) then
					local n = 1 + rand:randomInt(#world - 1)
					local one = world[n]
					if rand:chance(0.5) then
						one.turn = rand:randomInt(3) * 90
					else
						taken[`{one.x} {one.y}`] = nil
						table.remove(world, n)
						put(rand:randomInt(50) - 25, rand:randomInt(50) - 25, 0, kinds[1], false)
					end
				end
				if rand:chance(0.03) then
					set.level = 4 + rand:randomInt(3)
				end
				local box = { x - half, -half, x + half, half }
				set.box, set.board.box = box, box
				set.pixels = if round // 150 % 2 == 0 then 4 else 1
				local clock, drawn, want = round // 3, {}, {}
				for _, one in world do
					local left, bottom = one.x * 8 - 4, one.y * 8 - 4
					-- What is drawn reaches a tile farther than what is seen.
					if left - 8 < box[3] and left + 16 > box[1] and bottom - 8 < box[4] and bottom + 16 > box[2] then
						table.insert(drawn, one)
					end
					if left < box[3] and left + 8 > box[1] and bottom < box[4] and bottom + 8 > box[2] then
						local red = one.regions[clock % 4 + 1].red
						want[`{one.x * 8} {one.y * 8}`] = `{red} {one.turn} {one.flipped} {set.level}`
						looked += 1
					end
				end
				set.skips = round % 137 < 3
				set.frame(drawn, clock)
				if not set.skips then
					assert.equal((set.seen()), want, `seed {seed}, frame {round}`)
				end
			end
			assert.truthy(looked > 30000, `{looked} belts looked at`)
			set.parts:finish()
			set.parts:destroy()
			assert.equal(next(set.sprites), nil)
		end
	end,

	["what is seen is the same in every frame, whatever comes, goes and turns as the camera flies"] = function()
		for seed = 1, 4 do
			local rand = Rand.new(seed)
			local kinds = { belt(1), belt(5) }
			local with, without = setup(true), setup(false)
			-- Two worlds that are the same: a belt knows where it stands on one board.
			local world: { any }, other: { any } = {}, {}
			local taken = {}
			local function put(x: number, y: number, turn: number, regions: { any }, flipped: boolean)
				if taken[`{x} {y}`] == nil then
					taken[`{x} {y}`] = true
					table.insert(world, { x = x, y = y, turn = turn, regions = regions, flipped = flipped })
					table.insert(other, { x = x, y = y, turn = turn, regions = regions, flipped = flipped })
				end
			end
			for _ = 1, 40 do
				local x, y, turn = rand:randomInt(80) - 40, rand:randomInt(80) - 40, rand:randomInt(3)
				local kind, flipped = kinds[1 + rand:randomInt(1)], rand:randomInt(4) == 0
				for n = 0, rand:randomInt(30) do
					put(
						if turn % 2 == 0 then x + n else x,
						if turn % 2 == 0 then y else y + n,
						turn * 90,
						kind,
						flipped
					)
				end
			end
			local x, y, toX, toY = 0, 0, 0, 0
			local parts, belts = 0, 0
			for round = 1, 900 do
				if round % 90 == 1 then
					toX, toY = rand:random(-250, 250), rand:random(-250, 250)
				end
				x += math.clamp(toX - x, -7, 7)
				y += math.clamp(toY - y, -7, 7)
				if rand:chance(0.1) then
					local n = 1 + rand:randomInt(#world - 1)
					if rand:chance(0.5) then
						local turn = rand:randomInt(3) * 90
						world[n].turn, other[n].turn = turn, turn
					else
						taken[`{world[n].x} {world[n].y}`] = nil
						table.remove(world, n)
						table.remove(other, n)
						put(rand:randomInt(80) - 40, rand:randomInt(80) - 40, 0, kinds[1], false)
					end
				end
				local pixels = if round // 200 % 2 == 0 then 4 else 1
				for n, set in { with, without } do
					set.box, set.pixels = { x - 120, y - 90, x + 120, y + 90 }, pixels
					local drawn = {}
					for _, one in if n == 1 then world else other do
						-- What is drawn reaches a tile farther than what is seen.
						if math.abs(one.x * 8 - x) < 132 and math.abs(one.y * 8 - y) < 102 then
							table.insert(drawn, one)
						end
					end
					set.skips = round % 137 < 3
					set.frame(drawn, round // 6)
				end
				if not with.skips then
					local a, fewer = with.seen()
					local b, most = without.seen()
					assert.equal(a, b, `seed {seed}, frame {round}`)
					parts += fewer
					belts += most
				end
			end
			assert.truthy(parts < belts * 0.75, `{parts} parts of {belts}`)
			-- Nothing is left once nobody shows it.
			for _, set in { with, without } do
				set.parts:finish()
				set.parts:destroy()
				assert.equal(next(set.sprites), nil)
			end
			assert.equal(next(with.lines.known), nil)
		end
	end,
}
