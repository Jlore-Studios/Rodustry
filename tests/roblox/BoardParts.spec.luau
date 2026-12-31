--!strict
-- Rodustry: original file (GPL-3.0).
-- What stands and turns from picture to picture (src/view/Board.luau, roblox/client/render/BoardParts.luau) against the same drawn as
-- sprites: the same scene goes through two draw lists, one with a board, and the same parts have to be seen in the same places, whatever
-- comes, leaves, turns or gets out of step, and also when frames go by that nobody shows.
local assert = require("../assert")
local Assets = require("../../roblox/client/render/Assets")
local Board = require("../../src/view/Board")
local Color = require("../../src/core/arc/graphics/Color")
local Core = require("../../src/core/arc/Core")
local Draw = require("../../src/core/arc/graphics/g2d/Draw")
local DrawList = require("../../src/view/DrawList")
local drawn = require("../drawn")
local host = require("./host")
local keep = require("../keep")
local Rand = require("../../src/core/arc/math/Rand")
local roblox: any = require("@lune/roblox")
local SpriteFrame = require("../../roblox/client/render/SpriteFrame")
local TextureRegion = require("../../src/core/arc/graphics/g2d/TextureRegion")

type Rig = { list: any, sprites: any, folder: any, boards: any, stays: number, calls: number, moved: number }

local function setup(board: boolean): Rig
	local list = drawn.setup()
	local world = host.new()
	local rig: Rig = {
		list = list,
		sprites = nil,
		folder = roblox.Instance.new("Folder"),
		boards = nil,
		stays = 0,
		calls = 0,
		moved = 0,
	}
	world.workspace.BulkMoveTo = function(_self: any, parts: { any }, frames: { any })
		assert.equal(#parts, #frames)
		rig.calls += 1
		rig.moved += #parts
		local seen = {}
		for i, part in parts do
			assert.truthy(not seen[part], "a part goes to two places in one call")
			seen[part] = true
			part.CFrame = frames[i]
		end
	end
	local assets = Assets.new()
	for _, name in { "plain", "wide", "half", "circle" } do
		assets:add({ [name] = { image = `rbxassetid://{name}`, width = 32, height = 32 } })
	end
	local backend = world.load("roblox/client/render/PartBackend").new(assets, rig.folder)
	local options: any = {
		cropped = function(texture: any): (number?, number?, number?, number?)
			if texture.name == "wide" then
				return 0.25, 0, 1, 0.5
			end
			return nil, nil, nil, nil
		end,
	}
	if board then
		local BoardParts = world.load("roblox/client/render/BoardParts")
		options.boards = function(resolve: any): any
			rig.boards, rig.stays = BoardParts.new(backend, resolve), BoardParts.STAYS
			return rig.boards
		end
		list.board = Board.new()
	end
	rig.sprites = SpriteFrame.new(backend, options)
	return rig
end

local function round(value: number): number
	return math.round(value * 1000) / 1000 + 0
end

-- Whether a part is seen from above: one that waits is far below, or lies in its place with its picture down.
local function up(part: any): boolean
	return part.CFrame.Y > -1000 and part.CFrame.UpVector.Y > 0
end

-- The parts that are seen, each as what it shows and where, and how high the lowest and the highest of an image is.
local function seen(rig: Rig): ({ string }, { [string]: { number } })
	local out: { string }, heights: { [string]: { number } } = {}, {}
	for _, part in rig.folder:FindFirstChild("Sprites"):GetChildren() do
		if up(part) then
			local decal, gui = part:FindFirstChildOfClass("Decal"), part:FindFirstChildOfClass("SurfaceGui")
			-- What is on it, and where the picture's right side points, which is another way for each (TopFace).
			local at, size = part.CFrame, part.Size
			local image, rest, right, width, height = "", "", at.RightVector, size.X, size.Z
			if decal ~= nil then
				-- The part of it that shows, in the pixels of its 32 by 32.
				image, right = decal.Texture, -right
				rest = `{decal.UVOffset * 32} {decal.UVScale * 32} {decal.Color3} {decal.Transparency}`
			elseif gui ~= nil then
				local label = gui:FindFirstChildOfClass("ImageLabel")
				image = label.Image
				rest = `{label.ImageRectOffset} {label.ImageRectSize} {label.ImageColor3} {label.ImageTransparency}`
				right, width, height = at.LookVector, size.Z, size.X
			end
			table.insert(
				out,
				`{image} {rest} at {round(at.X)} {round(at.Z)} to {round(right.X)} {round(right.Z)} size {round(width)} {round(
					height
				)}`
			)
			if string.find(rest, "1, 1, 1", 1, true) ~= nil then
				-- One in another color is a sprite, and as high as it has to be.
				local range = heights[image] or { math.huge, -math.huge }
				heights[image] = { math.min(range[1], at.Y), math.max(range[2], at.Y) }
			end
		end
	end
	table.sort(out)
	return out, heights
end

type Owner = { x: number, y: number, rotation: number, belt: number, kind: number, flipped: boolean, standing: any }

-- What the owners draw, as conveyors do, between something below and something above.
local function scene(owners: { Owner }, belts: { { any } }, clock: number, below: number, strange: Owner?)
	for i = 1, below do
		Draw.z(10 + i)
		Draw.rect(Core.atlas:find("circle"), 0, 0, 400, 400)
	end
	for _, owner in owners do
		local frame = if owner.kind == 0 then 0 else clock * owner.kind % 4
		Draw.z(29.8)
		if owner == strange then
			Draw.color(Color.new(1, 0, 0, 1))
		end
		Draw.stand(
			owner,
			belts[owner.belt],
			owner.kind,
			frame,
			owner.x * 8,
			owner.y * 8,
			if owner.flipped then -8 else 8,
			8,
			owner.rotation * 90
		)
		Draw.color()
		Draw.z(29.9)
		Draw.rect(Core.atlas:find("half"), owner.x * 8 + 1, owner.y * 8, 5, 5)
	end
end

local function beltsOf(): { { any } }
	local plain, wide = Core.atlas:find("plain"), Core.atlas:find("wide")
	local part, back = TextureRegion.new(plain, 0, 0, 16, 16), TextureRegion.new(plain)
	back:flip(true, false)
	return { { plain, wide, part, back }, { wide, plain, plain, part } }
end

local function frameOf(rig: Rig, draw: () -> ())
	Core.batch = rig.list
	rig.list:begin()
	Draw.reset()
	rig.list:setSort(true)
	draw()
	rig.list:setSort(false)
	rig.list:finish()
end

local function show(rig: Rig)
	rig.sprites:show(rig.list, -200, -200, 200, 200)
end

local tests: { [string]: () -> () } = {
	["what stands is seen as if it were drawn as sprites, whatever happens to it"] = function()
		for seed = 1, 3 do
			local rand = Rand.new(seed)
			local boarded, plain = setup(true), setup(false)
			local belts = beltsOf()
			local owners: { Owner }, others: { Owner } = {}, {}
			local below = 1
			for turn = 1, 70 do
				for _ = 1, rand:randomInt(4) do
					local what, at = rand:randomInt(6), rand:randomInt(math.max(#owners - 1, 0)) + 1
					if what <= 2 or #owners == 0 then
						local owner = {
							x = turn % 20 - 10,
							y = rand:randomInt(20) - 10,
							rotation = rand:randomInt(3),
							belt = 1 + rand:randomInt(1),
							kind = rand:randomInt(2),
							flipped = rand:randomInt(3) == 0,
							standing = nil,
						}
						table.insert(owners, owner)
						table.insert(others, table.clone(owner))
					elseif what == 3 then
						table.remove(owners, at)
						table.remove(others, at)
					elseif what == 4 then
						owners[at].kind = rand:randomInt(2)
						others[at].kind = owners[at].kind
					elseif what == 5 then
						owners[at].rotation = rand:randomInt(3)
						others[at].rotation = owners[at].rotation
					else
						below = rand:randomInt(12)
					end
				end
				if turn % 31 == 0 then
					table.clear(owners)
					table.clear(others)
				end
				local odd = if rand:randomInt(4) == 0 then 1 + rand:randomInt(#owners) else 0
				frameOf(boarded, function()
					scene(owners, belts, turn // 2, below, owners[odd])
				end)
				frameOf(plain, function()
					scene(others, belts, turn // 2, below, others[odd])
				end)
				local how = rand:randomInt(9)
				if how == 0 then
					-- nobody shows this one
					continue
				elseif how == 1 then
					boarded.sprites:destroy()
				elseif how == 2 then
					show(boarded)
				end
				show(boarded)
				show(plain)
				local got, heights = seen(boarded)
				local want = seen(plain)
				assert.equal(#got, #want, `seed {seed}, turn {turn}`)
				for i, line in want do
					assert.equal(got[i], line, `seed {seed}, turn {turn}`)
				end
				local above = heights["rbxassetid://half"]
				for _, name in { "plain", "wide" } do
					local stands = heights[`rbxassetid://{name}`]
					if stands ~= nil then
						assert.truthy(stands[2] < above[1], "what is drawn over it is over it")
						local under = heights["rbxassetid://circle"]
						assert.truthy(under == nil or under[2] < stands[1], "and it over what is under it")
					end
				end
			end
			boarded.sprites:destroy()
			assert.equal(#boarded.folder:FindFirstChild("Sprites"):GetChildren(), 0, "nothing stays")
		end
	end,

	["a turn to the next picture is two calls, and none if there isn't one"] = function()
		local rig = setup(true)
		local belts = beltsOf()
		local owners = {}
		for i = 1, 40 do
			owners[i] = { x = i, y = 0, rotation = i % 4, belt = 1, kind = 1, flipped = false, standing = nil }
		end
		local function turn(clock: number): (number, number)
			rig.calls, rig.moved = 0, 0
			frameOf(rig, function()
				for _, owner in owners do
					Draw.z(29.8)
					Draw.stand(owner, belts[1], 1, clock % 4, owner.x * 8 - 160, 0, 8, 8, owner.rotation * 90)
				end
			end)
			show(rig)
			return rig.calls, rig.moved
		end
		for clock = 0, 4 do
			turn(clock)
		end
		local calls, moved = turn(5)
		assert.equal(calls, 2)
		assert.equal(moved, 80)
		assert.equal((turn(5)), 0)
		assert.equal(rig.list.count, 1, "one step for all")
	end,

	["a picture that isn't shown lies in its place with its picture down, and so does what nobody has any more"] = function()
		local rig = setup(true)
		local belts = beltsOf()
		local owners: { any } = {}
		for i = 1, 40 do
			owners[i] = {}
		end
		local far, down, away = 0, 0, 0
		local before: { [any]: any } = {}
		local function frame(clock: number)
			frameOf(rig, function()
				Draw.z(29.8)
				for i, owner in owners do
					Draw.stand(owner, belts[1], 1, clock % 4, (owner.at or i) * 8 - 160, 0, 8, 8, i % 4 * 90)
				end
			end)
			show(rig)
			assert.equal(#(seen(rig)), #owners)
			far, down, away = 0, 0, 0
			for _, part in rig.folder:FindFirstChild("Sprites"):GetChildren() do
				local at, was = part.CFrame, before[part]
				if was ~= nil and (at.Position - was.Position).Magnitude > 1e-3 then
					far += 1
				end
				down += if at.Y > -1000 and not up(part) then 1 else 0
				away += if at.Y < -1000 then 1 else 0
				before[part] = at
			end
		end
		for clock = 0, 7 do
			frame(clock)
		end
		assert.equal({ down, away }, { 120, 0 })
		-- All belts turn, and nothing goes anywhere.
		for clock = 8, 12 do
			frame(clock)
			assert.equal(far, 0)
		end
		-- One goes, and another comes elsewhere. A picture hears of it at the latest when it is shown.
		owners[7], owners[40].at = table.remove(owners), 60
		for clock = 13, 20 do
			frame(clock)
		end
		assert.equal({ down, away }, { 39 * 3 + 4, 0 })
		table.clear(owners)
		frame(21)
		assert.equal({ down, away }, { 160, 0 })
	end,

	["a late client's belts turn in every second frame, between two of their pictures, and the parts of the others go"] = function()
		local rig = setup(true)
		local belts = beltsOf()
		local owners: { any } = {}
		for i = 1, 60 do
			owners[i] = {}
		end
		local clock = 0
		local shown: { [string]: number } = {}
		-- So many frames in which all belts turn: how many parts move, not counting those that go for good.
		local function run(frames: number): number
			local moved = 0
			for _ = 1, frames do
				clock += 1
				rig.calls, rig.moved = 0, 0
				frameOf(rig, function()
					Draw.z(29.8)
					for i, owner in owners do
						Draw.stand(owner, belts[1], 1, clock % 4, i % 20 * 8 - 80, i // 20 * 8 - 80, 8, 8, 0)
					end
				end)
				show(rig)
				moved += rig.moved
				local lines = seen(rig)
				assert.equal(#lines, #owners, "each belt is seen once")
				table.clear(shown)
				for _, line in lines do
					local what = string.match(line, "^(.-) at ") :: string
					shown[what] = (shown[what] or 0) + 1
				end
			end
			return moved
		end
		local function lying(): number
			local count = 0
			for _, part in rig.folder:FindFirstChild("Sprites"):GetChildren() do
				count += if part.CFrame.Y > -1000 and not up(part) then 1 else 0
			end
			return count
		end
		run(8)
		assert.equal(lying(), 180)
		assert.equal(run(12), 12 * 120)

		rig.boards.late = true
		run(8)
		assert.equal(lying(), 60, "one other picture lies there, not three")
		assert.truthy(run(12) <= 6 * 120, "half as many move")
		-- Clocks that go on by an odd number show both.
		local kinds: { [string]: boolean } = {}
		for turn = 1, 6 do
			clock += turn % 2
			run(1)
			for what in shown do
				kinds[what] = true
			end
		end
		local count = 0
		for _ in kinds do
			count += 1
		end
		assert.equal(count, 2)

		-- One goes and another comes in its place. That has a new part in the picture that shows, the other picture takes what the first had there, and
		-- so one part is over.
		owners[5] = {}
		run(4)
		assert.equal(lying(), 61)

		rig.boards.late = false
		run(rig.stays - 1)
		assert.equal(lying(), 61, "it holds a while")
		run(1)
		local first = lying()
		assert.truthy(first < 180, `they come back a few in a frame, not all at once: {first}`)
		run(12)
		assert.equal(lying(), 180)
		assert.equal(run(12), 12 * 120)
	end,

	["a client at the border of being late keeps its belts as they are, and none steps back"] = function()
		local rig = setup(true)
		local belts = beltsOf()
		local owners: { any } = {}
		for i = 1, 40 do
			owners[i] = {}
		end
		local clock = -1
		local pictures: { [string]: number } = {}
		-- A frame in which all belts turn: the picture that they show, which is one for all.
		local function frame(): string
			clock += 1
			frameOf(rig, function()
				Draw.z(29.8)
				for i, owner in owners do
					Draw.stand(owner, belts[1], 1, clock % 4, i % 20 * 8 - 80, i // 20 * 8 - 80, 8, 8, 0)
				end
			end)
			show(rig)
			local lines, what = seen(rig), nil
			assert.equal(#lines, #owners, "each belt is seen once")
			for _, line in lines do
				local its = string.match(line, "^(.-) at ")
				assert.truthy(what == nil or its == what, "all show the same")
				what = its
			end
			return what :: string
		end
		for n = 0, 7 do
			pictures[frame()] = n % 4
		end
		local last = 3
		local function step()
			local now = pictures[frame()]
			assert.truthy((now - last) % 4 < 3, `from picture {last} to {now} at {clock}`)
			last = now
		end
		-- How many parts are in the world, and how many were ever made for the belts.
		local function parts(): { number }
			local there = 0
			for _, part in rig.folder:FindFirstChild("Sprites"):GetChildren() do
				there += if part.CFrame.Y > -1000 then 1 else 0
			end
			return { there, rig.boards.made }
		end
		-- Late in every other frame, and from each of the four pictures.
		for from = 1, 4 do
			for n = 1, 40 do
				rig.boards.late = n % 2 == 1
				step()
			end
			local before = parts()
			assert.equal(before[1], 80)
			for n = 1, 60 do
				rig.boards.late = n % 7 == 0
				step()
				assert.equal(parts(), before, "none is made, and none goes or comes")
			end
			rig.boards.late = false
			for _ = 1, rig.stays + 20 + from do
				step()
			end
		end
	end,

	["what stands is seen in its place while a client is late now and then"] = function()
		local function places(rig: Rig): { string }
			local out = {}
			for _, line in seen(rig) do
				local where = string.gsub(line, "^.- at (%S+ %S+) to .- size", "%1")
				table.insert(out, where)
			end
			table.sort(out)
			return out
		end
		for seed = 1, 3 do
			local rand = Rand.new(seed)
			local boarded, plain = setup(true), setup(false)
			local belts = beltsOf()
			local owners: { Owner }, others: { Owner } = {}, {}
			local since = 0
			for turn = 1, 160 do
				if rand:randomInt(12) == 0 and turn < 120 then
					boarded.boards.late = not boarded.boards.late
					-- As if it had been so for long.
					boarded.boards.was = -math.huge
				elseif turn == 120 then
					boarded.boards.late, boarded.boards.was = false, -math.huge
					since = turn
				end
				for _ = 1, if turn < 120 then rand:randomInt(4) else 0 do
					local what, at = rand:randomInt(4), rand:randomInt(math.max(#owners - 1, 0)) + 1
					if what <= 2 or #owners == 0 then
						local owner = {
							x = turn % 20 - 10,
							y = rand:randomInt(20) - 10,
							rotation = rand:randomInt(3),
							belt = 1 + rand:randomInt(1),
							kind = rand:randomInt(2),
							flipped = rand:randomInt(3) == 0,
							standing = nil,
						}
						table.insert(owners, owner)
						table.insert(others, table.clone(owner))
					elseif what == 3 then
						table.remove(owners, at)
						table.remove(others, at)
					else
						owners[at].kind = rand:randomInt(2)
						others[at].kind = owners[at].kind
					end
				end
				frameOf(boarded, function()
					scene(owners, belts, turn, 1)
				end)
				frameOf(plain, function()
					scene(others, belts, turn, 1)
				end)
				if turn < 120 and rand:randomInt(9) == 0 then
					-- nobody shows this one
					continue
				end
				show(boarded)
				show(plain)
				assert.equal(places(boarded), places(plain), `seed {seed}, turn {turn}`)
				if since > 0 and turn > since + 30 then
					assert.equal((seen(boarded)), (seen(plain)), `as before, seed {seed}, turn {turn}`)
				end
			end
			boarded.sprites:destroy()
			assert.equal(#boarded.folder:FindFirstChild("Sprites"):GetChildren(), 0, "nothing stays")
		end
	end,

	["those that come have a part for the picture that is shown, and for the others later"] = function()
		local rig = setup(true)
		local belts = beltsOf()
		local owners: { any } = {}
		local function parts(): number
			return #rig.folder:FindFirstChild("Sprites"):GetChildren()
		end
		local function frame(clock: number)
			frameOf(rig, function()
				Draw.z(29.8)
				for i, owner in owners do
					Draw.stand(owner, belts[1], 1, clock % 4, i % 20 * 8 - 80, i // 20 * 8 - 80, 8, 8, 0)
				end
			end)
			show(rig)
			assert.equal(#(seen(rig)), #owners)
		end
		owners[1] = {}
		for clock = 0, 4 do
			frame(clock)
		end
		assert.equal(parts(), 4)
		for i = 2, 201 do
			owners[i] = {}
		end
		frame(4)
		assert.equal(parts(), 4 + 200 + 40)
		frame(4)
		assert.equal(parts(), 4 + 200 + 80)
		-- All of the next one has to be there now.
		frame(5)
		assert.equal(parts(), 4 + 400 + 40)
		for _ = 1, 20 do
			frame(5)
		end
		assert.equal(parts(), 201 * 4)
	end,

	["one more layer under them lifts the parts, and none is another's"] = function()
		local rig = setup(true)
		local belts = beltsOf()
		local owners: { any } = {}
		for i = 1, 30 do
			owners[i] = {}
		end
		local function frame(clock: number, layers: number): { [any]: any }
			frameOf(rig, function()
				for n = 1, layers do
					Draw.z(10 + n)
					Draw.rect(Core.atlas:find("half"), 0, 0, 5, 5)
				end
				Draw.z(29.8)
				for i, owner in owners do
					Draw.stand(owner, belts[1], 1, clock % 4, i * 8 - 120, 0, 8, 8, 0)
				end
			end)
			show(rig)
			local at = {}
			for _, part in rig.folder:FindFirstChild("Sprites"):GetChildren() do
				if up(part) and part.Size.X * 20 > 6 then
					at[part] = part.CFrame
				end
			end
			return at
		end
		for clock = 0, 8 do
			frame(clock, 1)
		end
		local before, after = frame(8, 1), frame(8, 4)
		local count = 0
		for part, at in after do
			local was = before[part]
			assert.truthy(was ~= nil, "it is another part")
			assert.equal({ at.X, at.Z }, { was.X, was.Z })
			assert.truthy(at.Y > was.Y)
			count += 1
		end
		assert.equal(count, 30)
		-- The next picture is as high.
		local high = (select(2, next(after)) :: any).Y
		for _, at in frame(9, 4) do
			assert.near(at.Y, high, 1e-6)
			count += 1
		end
		assert.equal(count, 60)
	end,

	["one that is drawn twice in a frame stands where it was drawn last"] = function()
		local rig = setup(true)
		local belts = beltsOf()
		local owners = {}
		for i = 1, 6 do
			owners[i] = { standing = nil }
		end
		for turn = 1, 12 do
			frameOf(rig, function()
				Draw.z(29.8)
				for again = 1, 3 do
					for i, owner in owners do
						Draw.stand(owner, belts[1], 1, turn // 5, i * 8, again * 8 + turn % 3, 8, 8, 0)
					end
				end
			end)
			show(rig)
			assert.equal(#(seen(rig)), 6, `turn {turn}`)
			for _, part in rig.folder:FindFirstChild("Sprites"):GetChildren() do
				if up(part) then
					assert.near(-part.CFrame.Z * 20, 24 + turn % 3, 1e-3, `turn {turn}`)
				end
			end
		end
	end,

	["one that is drawn after a flush in mid-frame is over what was drawn before it"] = function()
		for _, boarded in { true, false } do
			local rig = setup(boarded)
			local belts = beltsOf()
			local first: any, second: any = {}, {}
			for turn = 1, 3 do
				frameOf(rig, function()
					Draw.z(29.8)
					Draw.stand(first, belts[1], 1, 0, 0, 0, 8, 8, 0)
					Draw.z(29.9)
					Draw.rect(Core.atlas:find("half"), 8, 0, 5, 5)
					Draw.flush()
					Draw.z(29.8)
					Draw.stand(second, belts[1], 1, 0, 8, 0, 8, 8, 0)
				end)
				show(rig)
				local under, over = nil :: number?, nil :: number?
				for _, part in rig.folder:FindFirstChild("Sprites"):GetChildren() do
					local at = part.CFrame
					if up(part) and math.abs(at.X * 20 - 8) < 1 then
						-- The belt is 8 wide, what was there before it 5.
						if part.Size.X * 20 > 6 then
							over = at.Y
						else
							under = at.Y
						end
					end
				end
				assert.truthy(under ~= nil and over ~= nil, "both are shown")
				assert.truthy((over :: number) > (under :: number), `turn {turn}, with a board: {boarded}`)
			end
		end
	end,

	["parts that nobody needs any more are gone after a while"] = function()
		local rig = setup(true)
		local belts = beltsOf()
		local owner = { x = 1, y = 1, rotation = 0, belt = 1, kind = 1, flipped = false, standing = nil }
		frameOf(rig, function()
			scene({ owner }, belts, 0, 0)
		end)
		show(rig)
		local function count(): number
			return #rig.folder:FindFirstChild("Sprites"):GetChildren()
		end
		assert.equal(count(), 2)
		for _ = 1, 1300 do
			frameOf(rig, function() end)
			show(rig)
		end
		assert.equal(count(), 0)
	end,

	["what doesn't look as its picture is drawn as a sprite"] = function()
		local list = drawn.setup()
		list.board = Board.new()
		local regions = { Core.atlas:find("plain"), Core.atlas:find("wide") }
		local function stands(change: () -> ()): boolean
			list:begin()
			Draw.reset()
			list:setSort(true)
			Draw.z(5)
			assert.truthy(list:stand({}, regions, 1, 0, 0, 0, 8, 8, 0))
			local before = list.records
			change()
			Draw.stand({}, regions, 1, 0, 8, 0, 8, 8, 0)
			local asSprite = list.records > before
			Draw.reset()
			Draw.blend()
			Draw.zTransform(nil)
			DrawList.who = nil
			list:own(nil)
			list:setSort(false)
			list:finish()
			return not asSprite
		end
		assert.truthy(stands(function() end))
		for name, change in
			{
				color = function()
					Draw.color(Color.new(1, 1, 1, 0.5))
				end,
				mix = function()
					Draw.mixcol(Color.new(1, 0, 0, 1), 1)
				end,
				blend = function()
					Draw.blend(drawn.blendings.additive)
				end,
				layer = function()
					Draw.z(6)
				end,
				raised = function()
					Draw.zTransform(function(z: number): number
						return z + 1
					end)
				end,
				flushed = function()
					Draw.flush()
				end,
				look = function()
					DrawList.who = { skin = "s" }
				end,
				owned = function()
					list:own({ x = 0, y = 0 })
				end,
				unsorted = function()
					list:setSort(false)
				end,
				step = function()
					-- another of its kind shows the second picture
					list:begin()
					list:setSort(true)
					Draw.z(5)
					list:stand({}, regions, 1, 1, 0, 0, 8, 8, 0)
				end,
			} :: { [string]: () -> () }
		do
			assert.truthy(not stands(change), name)
		end
	end,
}

return keep({ Core, DrawList }, tests)
