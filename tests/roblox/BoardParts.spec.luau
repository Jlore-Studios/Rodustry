--!strict
-- Rodustry: original file (GPL-3.0).
-- What stands and turns from picture to picture and what it carries (src/view/Board.luau, roblox/client/render/BoardParts.luau and
-- CarriedParts.luau) against the same drawn as sprites: the same scene goes through two draw lists, one with a board, and the same parts have to be seen in the same places, whatever
-- comes, leaves, turns or gets out of step, with the same one on top wherever two overlap, and also when frames go by that nobody shows.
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
local Num = require("../../src/core/java/Num")
local Rand = require("../../src/core/arc/math/Rand")
local roblox: any = require("@lune/roblox")
local SpriteFrame = require("../../roblox/client/render/SpriteFrame")
local TextureRegion = require("../../src/core/arc/graphics/g2d/TextureRegion")

local f32 = Num.f32

type Rig = { list: any, sprites: any, folder: any, calls: number, moved: number }

local function setup(board: boolean): Rig
	local list = drawn.setup()
	local world = host.new()
	local rig: Rig = { list = list, sprites = nil, folder = roblox.Instance.new("Folder"), calls = 0, moved = 0 }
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
		still = 0,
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
			return BoardParts.new(backend, resolve)
		end
		list.board = Board.new()
	end
	rig.sprites = SpriteFrame.new(backend, options)
	return rig
end

local function round(value: number): number
	return math.round(value * 1000) / 1000 + 0
end

-- What is seen: each part as what it shows and where, in the order of these texts, and the box it is within and its height.
type Seen = { line: string, left: number, right: number, top: number, bottom: number, height: number }
local function seen(rig: Rig): { Seen }
	local out: { Seen } = {}
	for _, part in rig.folder:FindFirstChild("Sprites"):GetChildren() do
		if part.CFrame.Y > -1000 then
			local decal, gui = part:FindFirstChildOfClass("Decal"), part:FindFirstChildOfClass("SurfaceGui")
			-- What is on it, and where the picture's right side points, which is another way for each (TopFace). One that was
			-- mirrored once stays a gui.
			local at, size = part.CFrame, part.Size
			local image, rest, right, width, height = "", "", at.RightVector, size.X, size.Z
			if decal ~= nil then
				image, rest, right = decal.Texture, `0, 0 32, 32 {decal.Color3} {decal.Transparency}`, -right
			elseif gui ~= nil then
				local label = gui:FindFirstChildOfClass("ImageLabel")
				image = label.Image
				rest = `{label.ImageRectOffset} {label.ImageRectSize} {label.ImageColor3} {label.ImageTransparency}`
				right, width, height = at.LookVector, size.Z, size.X
			end
			local line =
				`{image} {rest} at {round(at.X)} {round(at.Z)} to {round(right.X)} {round(right.Z)} size {round(width)} {round(
					height
				)}`
			local halfX, halfZ = size.X / 2, size.Z / 2
			if math.abs(at.RightVector.X) < 0.5 then
				halfX, halfZ = halfZ, halfX
			end
			table.insert(out, {
				line = line,
				left = at.X - halfX,
				right = at.X + halfX,
				top = at.Z - halfZ,
				bottom = at.Z + halfZ,
				height = at.Y,
			})
		end
	end
	table.sort(out, function(a: Seen, b: Seen): boolean
		return a.line < b.line
	end)
	return out
end

-- Holds what two rigs show to each other: the same, and wherever two overlap the same one is on top.
local function same(got: { Seen }, want: { Seen }, label: string)
	assert.equal(#got, #want, label)
	for i, one in want do
		assert.equal(got[i].line, one.line, label)
	end
	for i, a in want do
		-- Which of two that look the same is which can't be told.
		if (want[i - 1] and want[i - 1].line == a.line) or (want[i + 1] and want[i + 1].line == a.line) then
			continue
		end
		for j = i + 1, #want do
			local b = want[j]
			if
				a.left < b.right - 1e-3
				and b.left < a.right - 1e-3
				and a.top < b.bottom - 1e-3
				and b.top < a.bottom - 1e-3
				and (want[j - 1].line ~= b.line and (want[j + 1] == nil or want[j + 1].line ~= b.line))
			then
				assert.truthy(
					math.abs(got[i].height - got[j].height) > 1e-3,
					`{label}: {a.line} and {b.line} are as high`
				)
				assert.equal(got[i].height > got[j].height, a.height > b.height, `{label}: {a.line} over {b.line}`)
			end
		end
	end
end

type Owner = {
	x: number,
	y: number,
	rotation: number,
	belt: number,
	kind: number,
	flipped: boolean,
	standing: any,
	load: any,
}

-- What the owners draw, as conveyors do, between something below and something above, and things on the layers between the items: `others`
-- says after how many owners each is drawn, and on which layer and where. After `cut` owners all that waits is drawn. odds: 1 if what one
-- carries is of another size, 2 if it is drawn twice, 3 if a large thing is over all, and 4 if one is over everything there is.
type Other = { after: number, z: number, x: number, y: number }
local function scene(
	owners: { Owner },
	belts: { { any } },
	clock: number,
	below: number,
	strange: Owner?,
	others: { Other }?,
	cut: number?,
	odds: number?
)
	for i = 1, below do
		Draw.z(10 + i)
		Draw.rect(Core.atlas:find("circle"), 0, 0, 400, 400)
	end
	for n, owner in owners do
		for _, other in others or {} do
			if other.after == n then
				Draw.z(other.z)
				Draw.rect(Core.atlas:find("circle"), other.x, other.y, 9, 9)
			end
		end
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
		if owner.load ~= nil then
			Draw.carry(owner.load, if odds == 1 and n == 3 then 7 else 5)
			if odds == 2 and n % 5 == 0 then
				Draw.carry(owner.load, 5)
			end
		end
		if n % 7 == 0 then
			Draw.z(30)
			Draw.rect(Core.atlas:find("half"), owner.x * 8 + 1, owner.y * 8, 5, 5)
		end
		if cut == n then
			Draw.flush()
		end
	end
	if odds == 3 or odds == 4 then
		Draw.z(31)
		local size = if odds == 3 then 72 else 300
		for i = 0, 1 do
			Draw.rect(Core.atlas:find("circle"), i * 90 - 40, 3, size, size)
		end
	end
end

-- A layer of the few that the items are on, so that many are on the same one.
local function layerOf(rand: any, deep: boolean): number
	return f32((if deep then 3 else 29.9) + rand:randomInt(12) / 2 ^ 18)
end

-- Gives an owner other items, as many as it says.
local function fill(rand: any, owner: Owner, deep: boolean)
	local names = { "plain", "wide", "half" }
	local load = owner.load
	load.count = rand:randomInt(3)
	for i = 1, load.count do
		local at = vector.create(
			f32(owner.x * 8 + rand:randomInt(12) - 6),
			f32(owner.y * 8 + rand:randomInt(12) - 6),
			layerOf(rand, deep)
		)
		-- Half of them only move.
		local item = load.items[i]
		if item == nil then
			item = { region = Core.atlas:find(names[1 + rand:randomInt(2)]), at = at }
			load.items[i] = item
		end
		item.at = at
		if rand:randomInt(1) == 0 then
			item.region = Core.atlas:find(names[1 + rand:randomInt(2)])
		end
	end
end

local function newLoad(): any
	return { count = 0, items = {}, turn = 0, first = 0, after = 0 }
end

-- The same as another rig's owner has.
local function copy(from: any, to: any)
	to.count = from.count
	for i = 1, from.count do
		to.items[i] = to.items[i] or {}
		to.items[i].region, to.items[i].at = from.items[i].region, from.items[i].at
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
		for seed = 1, 4 do
			local rand = Rand.new(seed)
			local boarded, plain = setup(true), setup(false)
			local belts = beltsOf()
			local owners: { Owner }, twins: { Owner } = {}, {}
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
							load = newLoad(),
						}
						local taken = false
						for _, other in owners do
							taken = taken or (other.x == owner.x and other.y == owner.y)
						end
						if taken then
							continue
						end
						local twin = table.clone(owner)
						twin.load = newLoad()
						table.insert(owners, owner)
						table.insert(twins, twin)
					elseif what == 3 then
						table.remove(owners, at)
						table.remove(twins, at)
					elseif what == 4 then
						owners[at].kind = rand:randomInt(2)
						twins[at].kind = owners[at].kind
					elseif what == 5 then
						owners[at].rotation = rand:randomInt(3)
						twins[at].rotation = owners[at].rotation
					else
						below = rand:randomInt(12)
					end
				end
				if turn % 31 == 0 then
					table.clear(owners)
					table.clear(twins)
				end
				local deep = rand:randomInt(9) == 0
				for n, owner in owners do
					if deep or turn % 10 == 0 or rand:randomInt(2) == 0 then
						fill(rand, owner, deep)
					elseif owner.load.count > 0 and owner.load.items[1].at.z < 20 then
						fill(rand, owner, false)
					end
					copy(owner.load, twins[n].load)
				end
				local others: { Other } = {}
				for i = 1, rand:randomInt(3) do
					local near = owners[1 + rand:randomInt(math.max(#owners - 1, 0))]
					if near ~= nil then
						local after = 1 + rand:randomInt(#owners - 1)
						others[i] = { after = after, z = layerOf(rand, false), x = near.x * 8 + i / 3, y = near.y * 8 }
					end
				end
				local odd = if rand:randomInt(4) == 0 then 1 + rand:randomInt(#owners) else 0
				local cut = if rand:randomInt(9) == 0 then 1 + rand:randomInt(#owners) else 0
				local odds = rand:randomInt(6)
				frameOf(boarded, function()
					scene(owners, belts, turn // 2, below, owners[odd], others, cut, odds)
				end)
				frameOf(plain, function()
					scene(twins, belts, turn // 2, below, twins[odd], others, cut, odds)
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
				same(seen(boarded), seen(plain), `seed {seed}, turn {turn}`)
			end
			boarded.sprites:destroy()
			assert.equal(#boarded.folder:FindFirstChild("Sprites"):GetChildren(), 0, "nothing stays")
		end
	end,

	["items that don't move cost no call, and those that do one for all"] = function()
		local rig = setup(true)
		local loads = {}
		for i = 1, 30 do
			local load = newLoad()
			load.count = 2
			for k = 1, 2 do
				local x = i * 8 - 120 + k * 3
				load.items[k] =
					{ region = Core.atlas:find("plain"), at = vector.create(x, i, f32(29.9 + (x + i) / 2 ^ 16)) }
			end
			loads[i] = load
		end
		local function turn(): (number, number)
			rig.calls, rig.moved = 0, 0
			frameOf(rig, function()
				for _, load in loads do
					Draw.carry(load, 5)
				end
				assert.equal(Draw.z(), loads[30].items[2].at.z, "the layer it leaves")
			end)
			show(rig)
			return rig.calls, rig.moved
		end
		assert.equal(select(2, turn()), 60)
		assert.equal((turn()), 0)
		for i = 1, 10 do
			local item = loads[i * 3].items[1]
			item.at += vector.create(0, 0.5, 0)
		end
		local calls, moved = turn()
		assert.equal(calls, 1)
		assert.equal(moved, 10)
		assert.equal(rig.list.count, 1, "one step for all")
		-- Something on a layer between them divides them, and only then are there two.
		frameOf(rig, function()
			for _, load in loads do
				Draw.carry(load, 5)
			end
			Draw.z(loads[15].items[1].at.z)
			Draw.rect(Core.atlas:find("circle"), 0, 0, 9, 9)
		end)
		assert.equal(rig.list.count, 3)
	end,

	["an item is under a large thing that covers only its edge, wherever it is"] = function()
		local rig = setup(true)
		local load = newLoad()
		load.count = 1
		load.items[1] = { region = Core.atlas:find("plain"), at = vector.zero }
		for place = -70, 70 do
			for side = 0, 3 do
				local x, y = place, place * 7 % 64
				load.items[1].at = vector.create(x, y, f32(29.9))
				frameOf(rig, function()
					Draw.carry(load, 5)
					Draw.z(31)
					local dx = if side == 0 then 38 elseif side == 1 then -38 else 0
					local dy = if side == 2 then 38 elseif side == 3 then -38 else 0
					Draw.rect(Core.atlas:find("circle"), x + dx, y + dy, 72, 72)
				end)
				show(rig)
				local got = seen(rig)
				assert.equal(#got, 2)
				assert.truthy(string.find(got[1].line, "circle", 1, true) ~= nil)
				assert.truthy(got[1].height > got[2].height + 1e-3, `at {x}, {y}, side {side}`)
			end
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
				if part.CFrame.Y > -1000 then
					assert.near(-part.CFrame.Z * 20, 24 + turn % 3, 1e-3, `turn {turn}`)
				end
			end
		end
	end,

	["parts that nobody needs any more are gone after a while"] = function()
		local rig = setup(true)
		local belts = beltsOf()
		local owner =
			{ x = 1, y = 1, rotation = 0, belt = 1, kind = 1, flipped = false, standing = nil, load = newLoad() }
		owner.load.count = 1
		owner.load.items[1] = { region = Core.atlas:find("plain"), at = vector.create(8, 8, f32(29.9)) }
		frameOf(rig, function()
			scene({ owner }, belts, 0, 0)
		end)
		show(rig)
		local function count(): number
			return #rig.folder:FindFirstChild("Sprites"):GetChildren()
		end
		assert.equal(count(), 2, "the belt's and the item's")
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
