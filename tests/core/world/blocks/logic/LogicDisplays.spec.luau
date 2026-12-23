--!strict
-- Rodustry: original file (GPL-3.0).
-- What the logic displays draw against upstream's own (tools/extract/VectorsSystems.java, logicdisplays.json): scenes of
-- plain displays, tiled ones that merge and split, and commands of every kind but print's, drawn for some frames with
-- upstream's batch and frame buffers. A buffer is "buffer 1", "buffer 2", ... by when it was first drawn into.
local assert = require("../../../../assert")
local Blending = require("../../../../../src/core/arc/graphics/Blending")
local bullets = require("../../../../bullets")
local ByteArrayInputStream = require("../../../../../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../../../../../src/core/java/ByteArrayOutputStream")
local ContentType = require("../../../../../src/core/ctype/ContentType")
local Core: any = require("../../../../../src/core/arc/Core")
local DataInputStream = require("../../../../../src/core/java/DataInputStream")
local DataOutputStream = require("../../../../../src/core/java/DataOutputStream")
local DisplayCmd = require("../../../../../src/core/logic/DisplayCmd")
local Draw = require("../../../../../src/core/arc/graphics/g2d/Draw")
local DrawList = require("../../../../../src/view/DrawList")
local drawn = require("../../../../drawn")
local Events = require("../../../../../src/core/arc/Events")
local EventType = require("../../../../../src/core/game/EventType")
local Fonts: any = require("../../../../../src/core/ui/Fonts")
local FrameBuffer: any = require("../../../../../src/core/arc/graphics/gl/FrameBuffer")
local fs = require("@lune/fs")
local Groups: any = require("../../../../../src/core/gen/Groups")
local io = require("../../../../io")
local json = require("../../../../../tools/json")
local keep = require("../../../../keep")
local LAccess = require("../../../../../src/core/logic/LAccess")
local Layer = require("../../../../../src/core/graphics/Layer")
local LogicDisplay = require("../../../../../src/core/world/blocks/logic/LogicDisplay")
local LongSeq = require("../../../../../src/core/arc/struct/LongSeq")
local Mat = require("../../../../../src/core/arc/math/Mat")
local Num = require("../../../../../src/core/java/Num")
local Reads = require("../../../../../src/core/arc/util/io/Reads")
local Team = require("../../../../../src/core/game/Team")
local Texture = require("../../../../../src/core/arc/graphics/Texture")
local UnlockableContent = require("../../../../../src/core/ctype/UnlockableContent")
local Vars: any = require("../../../../../src/core/Vars")
local Writes = require("../../../../../src/core/arc/util/io/Writes")

local vectors = json.decode(fs.readFile("data/upstream/vectors/logicdisplays.json"))

local ICONS = { "plain", "wide", "half" }
local BLOCKS = { "tile-logic-display", "logic-display", "large-logic-display" }

local function f(value: number): string
	return string.format("%08x", Num.floatToRawIntBits(value) % 0x100000000)
end

local function mat(m: any): { string }
	local out = {}
	for i, value in m.val do
		out[i] = f(value)
	end
	return out
end

local frame = 0

-- Runs body(list) with the atlas, the icons and the graphics of Java's displays().
local function screens(body: (any) -> ()): () -> ()
	return bullets.headless(function()
		local list = drawn.setup()
		local function add(name: string)
			Core.atlas:addRegion(name, Texture.new(name, 32, 32), 0, 0, 32, 32)
		end
		for i = 0, 46 do
			add(`tile-logic-display-{i}`)
		end
		add("tile-logic-display-back")
		add("logic-display")
		add("large-logic-display")
		for _, name in BLOCKS do
			Vars.content:block(name):load()
		end
		local icons = {}
		for _, kind in ContentType.all do
			Vars.content:getBy(kind):each(function(c: any)
				if UnlockableContent.instanceOf(c) then
					icons[c] = if c.fullIcon == nil then false else c.fullIcon
					c.fullIcon = Core.atlas:find(ICONS[c.id % 3 + 1])
				end
			end)
		end
		Core.graphics = {
			getFrameId = function()
				return frame
			end,
		}
		Vars.renderer = { drawDisplays = true }
		local dispose = FrameBuffer.dispose
		local ok, err = pcall(body, list)
		FrameBuffer.dispose = dispose
		for c, icon in icons do
			c.fullIcon = if icon == false then nil else icon
		end
		Draw.reset()
		if not ok then
			error(err, 0)
		end
	end)
end

local did: { [string]: (...any) -> () } = {
	place = function(name: string, x: number, y: number)
		Vars.world:tile(x, y):setBlock(Vars.content:block(name), Team.sharded, 0)
	end,
	remove = function(x: number, y: number)
		Vars.world:tile(x, y):setAir()
	end,
	draw = function(x: number, y: number, text: string)
		local commands = LongSeq.new()
		for hi, lo in string.gmatch(text, "(%x%x%x%x%x%x%x%x)(%x%x%x%x%x%x%x%x)") do
			commands:add(tonumber(hi, 16) :: number, tonumber(lo, 16) :: number)
		end
		Vars.world:build(x, y):drawLongSeq(commands)
	end,
	show = function(on: boolean)
		Vars.renderer.drawDisplays = on
	end,
}

-- An empty world for a scene, and the names its buffers get.
local function scene(list: any): (any) -> string
	Groups.clear()
	Events.fire(EventType.ResetEvent.new())
	bullets.emptyWorld(40, 40)
	Vars.renderer.drawDisplays = true
	local names: { [any]: string } = {}
	local made = 0
	local function nameOf(texture: any): string
		if names[texture] == nil then
			made += 1
			names[texture] = `buffer {made}`
		end
		return names[texture]
	end
	list:begin()
	Draw.proj(0, 0, 200, 150)
	Draw.trans(Mat.new())
	Draw.reset()
	return nameOf
end

-- The list as Java's Screen wrote its batch down. disposed holds what was disposed of, by how much was drawn before.
local function written(list: any, sorted: boolean, before: { any }, nameOf: (any) -> string, disposed: { any }): { any }
	local out: { any } = {}
	local proj, trans = before[1], before[2]
	local projected, transformed = "", ""
	local into: { string } = { "screen" }
	local next = 1
	local function disposals(count: number)
		while next <= #disposed and disposed[next][1] <= count do
			table.insert(out, { "dispose", nameOf(disposed[next][2]) })
			next += 1
		end
	end
	for i = 0, list.count - 1 do
		disposals(i)
		local kind, source = list:kind(i), list:source(i)
		if kind == DrawList.PROJECTION then
			proj = mat(source)
		elseif kind == DrawList.TRANSFORM then
			trans = mat(source)
		elseif kind == DrawList.CALL then
			if source.name == "bufferBegin" then
				table.insert(into, nameOf(source.buffer:getTexture()))
				table.insert(out, { "into", into[#into] })
			elseif source.name == "bufferEnd" then
				table.remove(into)
				table.insert(out, { "into", into[#into] })
			else
				assert.equal(source.name, "clear")
			end
			local c = source.clear
			if c ~= nil then
				table.insert(out, { "clear", c.r, c.g, c.b, c.a } :: { any })
			end
		else
			local p, t = table.concat(proj, " "), table.concat(trans, " ")
			if p ~= projected then
				table.insert(out, { "proj", proj } :: { any })
			end
			if t ~= transformed then
				table.insert(out, { "trans", trans } :: { any })
			end
			projected, transformed = p, t
			local layer = list:layer(i)
			if sorted then
				layer = 0
			elseif layer > Layer.block + 0.0005 and layer < Layer.block + 0.0115 then
				layer = -1
			end
			local name = if source.name == "framebuffer" then nameOf(source) else source.name
			local command: { any } = { "q", name, layer, drawn.blendName(list:blend(i)), list:mixColor(i) }
			for n = 0, 3 do
				for _, value in { list:corner(i, n) } do
					table.insert(command, value)
				end
			end
			table.insert(out, command)
		end
	end
	disposals(math.huge)
	return out
end

local function text(value: any): string
	if type(value) ~= "table" then
		return tostring(value)
	end
	local out = {}
	for i, item in value do
		out[i] = text(item)
	end
	return `[{table.concat(out, ", ")}]`
end

local function same(got: any, want: any): boolean
	if got == nil or want == nil or got[1] ~= want[1] then
		return false
	elseif got[1] == "q" then
		return drawn.unlike(got, want) == nil
	elseif got[1] == "clear" then
		for k = 2, 5 do
			if not drawn.near(got[k], want[k]) then
				return false
			end
		end
		return true
	end
	return text(got) == text(want)
end

return keep({ Core, Vars }, {
	["scenes of displays draw what Java's draw"] = screens(function(list)
		for n, s in vectors.scenes do
			local nameOf = scene(list)
			for _, name in BLOCKS do
				Vars.content:block(name).scaleFactor = s.scale
			end
			local places: { { number } } = {}
			local disposed: { any } = {}
			local dispose = FrameBuffer.dispose
			FrameBuffer.dispose = function(self: any)
				table.insert(disposed, { list.count, self:getTexture() } :: { any })
				dispose(self)
			end
			for i, frameOf in s.frames do
				local before = { mat(Draw.proj()), mat(Draw.trans()) }
				list:begin()
				table.clear(disposed)
				for _, step in frameOf.did do
					local name = step[1]
					if name == "update" then
						for _, p in places do
							Vars.world:build(p[1], p[2]):updateTile()
						end
						continue
					end
					did[name](table.unpack(step, 2))
					if name == "place" then
						table.insert(places, { step[3], step[4] })
					elseif name == "remove" then
						for k, p in places do
							if p[1] == step[2] and p[2] == step[3] then
								table.remove(places, k)
								break
							end
						end
					end
				end
				frame += 1
				Draw.sort(s.sorted)
				for _, p in places do
					Draw.z(Layer.block)
					Vars.world:build(p[1], p[2]):draw()
					Draw.reset()
				end
				Draw.flush()
				Draw.sort(false)

				local got = written(list, s.sorted, before, nameOf, disposed)
				local at = `scene {n}, frame {i}`
				for k = 1, math.max(#got, #frameOf.drawn) do
					local mine, java = got[k], frameOf.drawn[k]
					if not same(mine, java) then
						error(`{at}, {k}: got {text(mine)}, Java {text(java)}`)
					end
				end
				for k, p in places do
					local b = Vars.world:build(p[1], p[2])
					local buffer = if b.buffer == nil then "none" else nameOf(b.buffer:getTexture())
					local transform = if b.transform == nil then "null" else `[{table.concat(mat(b.transform), ", ")}]`
					assert.equal(
						`{b.index} {b.commands.size} {b.operations} {f(b.color)} {f(b.stroke)} {b.processing} {b.rootDisplay.index} {b:sense(
							LAccess.displayWidth
						)} {b:sense(LAccess.displayHeight)} {buffer} {transform}`,
						frameOf.after[k],
						`{at}, display {p[1]}, {p[2]}`
					)
				end
			end
			FrameBuffer.dispose = dispose
			for k, p in places do
				local b = Vars.world:build(p[1], p[2])
				local out = ByteArrayOutputStream.new()
				b:write(Writes.new(DataOutputStream.new(out)))
				local bytes = out:toByteArray()
				local at = `scene {n}, display {p[1]}, {p[2]}`
				assert.equal(io.hex(bytes), s.saved[k], at)
				local fresh = b.block:newBuilding()
				fresh:read(Reads.new(DataInputStream.new(ByteArrayInputStream.new(bytes))), b:version())
				assert.equal(
					if fresh.transform == nil then "null" else mat(fresh.transform),
					if b.transform == nil then "null" else mat(b.transform) :: any,
					at
				)
			end
		end
	end),

	["each screen has a layer of its own, just above the blocks"] = screens(function(list)
		scene(list)
		did.place("tile-logic-display", 5, 5)
		did.place("tile-logic-display", 9, 5)
		local layers = {}
		for _, x in { 5, 9 } do
			local build = Vars.world:build(x, 5)
			build:updateTile()
			list:begin()
			frame += 1
			build:draw()
			for i = 0, list.count - 1 do
				if list:kind(i) == DrawList.SPRITE and list:source(i).name == "framebuffer" then
					table.insert(layers, list:layer(i))
					assert.equal(list:blend(i), Blending.disabled)
				end
			end
		end
		assert.equal(#layers, 2)
		assert.truthy(layers[1] ~= layers[2], "two screens on one layer")
		for _, layer in layers do
			assert.truthy(layer > Layer.block and layer < Layer.block + 0.02, tostring(layer))
		end
	end),

	["a display that isn't there can't be drawn to"] = screens(function(list)
		scene(list)
		did.place("logic-display", 5, 5)
		local build = Vars.world:build(5, 5)
		assert.equal(build:drawable({ privileged = true }), true)
		assert.equal(build:drawable({ privileged = false, team = Team.sharded }), true)
		assert.equal(build:drawable({ privileged = false, team = Team.crux }), false)
		did.remove(5, 5)
		assert.equal(build:drawable({ privileged = true }), false)
	end),

	["ensureBuffer makes a tiled display's whole screen, once"] = screens(function(list)
		scene(list)
		did.place("tile-logic-display", 5, 5)
		did.place("tile-logic-display", 6, 5)
		local root, other = Vars.world:build(5, 5), Vars.world:build(6, 5)
		root:updateTile()
		assert.equal(other.rootDisplay, root)
		-- Linking one links them all, once.
		assert.equal({ root.needsUpdate, other.needsUpdate }, { false, false })
		list:begin()
		other:ensureBuffer()
		local buffer = root.buffer
		assert.equal(other.buffer, nil)
		assert.equal({ buffer:getWidth(), buffer:getHeight() }, { 52, 20 })
		assert.equal(list:source(0).clear, root.block.backgroundColor)
		root:ensureBuffer()
		assert.equal(root.buffer, buffer)
		assert.equal(list.count, 2)
	end),

	["a character that the logic font lacks draws nothing"] = screens(function(list)
		scene(list)
		did.place("logic-display", 5, 5)
		local build = Vars.world:build(5, 5)
		build:draw()
		local commands = LongSeq.new()
		commands:add(DisplayCmd.get(LogicDisplay.commandPrint, 0, 0, 65, 0, 0, 0))
		local asked = {}
		Fonts.logic = {
			getData = function(): any
				return {
					getGlyph = function(_self: any, ch: number)
						table.insert(asked, ch)
						return nil
					end,
				}
			end,
		}
		build:drawLongSeq(commands)
		list:begin()
		build:draw()
		Fonts.logic = nil
		assert.equal(asked, { 65 })
		assert.equal(build.commands.size, 0)
		for i = 0, list.count - 1 do
			assert.truthy(list:source(i).name ~= "Fonts.logic", "nothing of the font's is drawn")
		end
	end),
})
