--!strict
-- Rodustry: original file (GPL-3.0).
-- A frame of the draw list as tools/extract/VectorsRenderers.java writes one of Java's: sprites, quads and the steps
-- between them, with what is drawn into, clipped to and seen through. That file's header says how each step reads.
local DrawList = require("../src/view/DrawList")
local Num = require("../src/core/java/Num")
local assert = require("./assert")
local drawn = require("./drawn")

local frames = {}

export type Frame = {
	list: any,
	-- The names of the frame buffers' textures.
	buffers: { [any]: string },
	projection: any,
	-- The projection that was written last.
	noted: { number },
	-- The same of the transform: { "trans", x scale, y scale, x, y }. A frame starts at the one that changes nothing. A
	-- recorder that writes the first one whatever it is, as VectorsLiquidsPreviews.java, sets moved to zeros, and
	-- one that writes none, as VectorsSavesEditor.java, to nil.
	transform: any,
	moved: { number }?,
}

function frames.new(list: any): Frame
	return {
		list = list,
		buffers = {},
		projection = nil,
		noted = { 0, 0, 0, 0 },
		transform = nil,
		moved = { 1, 1, 0, 0 },
	}
end

-- As Java's Arrays.equals has it: a NaN is another NaN.
local function matches(a: number, b: number): boolean
	return a == b or a ~= a and b ~= b
end

-- The matrix as a step called name, unless it is the one that was noted last. Notes it.
local function matrixStep(out: { any }, name: string, m: any, noted: { number }): { number }
	if
		m == nil
		or matches(m[1], noted[1])
			and matches(m[5], noted[2])
			and matches(m[7], noted[3])
			and matches(m[8], noted[4])
	then
		return noted
	end
	table.insert(out, { name, m[1], m[5], m[7], m[8] } :: { any })
	return { m[1], m[5], m[7], m[8] }
end

function frames.show(value: any): string
	if type(value) ~= "table" then
		return tostring(value)
	end
	local out = {}
	for i, item in value do
		out[i] = frames.show(item)
	end
	return `[{table.concat(out, " ")}]`
end

-- What is on the list, which is finished. drawnList, for a renderer that caches, says what to write for a step that draws
-- a list, given the step and its layer, or nil for nothing.
function frames.events(frame: Frame, drawnList: ((any, number) -> { any }?)?): { any }
	local list = frame.list
	local out: { any } = {}
	local targets = { "screen" }
	for i = 0, list.count - 1 do
		local kind, source = list:kind(i), list:source(i)
		if kind == DrawList.PROJECTION then
			frame.projection = source.val
		elseif kind == DrawList.TRANSFORM then
			frame.transform = source.val
		elseif kind == DrawList.BLIT then
			local event = { "blit", if source.texture == nil then "none" else frame.buffers[source.texture] or "?" }
			table.insert(event, source.shader.name)
			local blending = drawn.blendName(list:blend(i))
			if blending ~= "normal" then
				table.insert(event, blending)
			end
			table.insert(out, event)
		elseif kind == DrawList.STENCIL then
			table.insert(out, { "stencil", source })
		elseif kind == DrawList.CALL then
			if source.name == "bufferBegin" then
				local name = frame.buffers[source.buffer:getTexture()]
				table.insert(targets, name)
				table.insert(out, { "target", name })
				if source.clear ~= nil then
					local packed = Num.floatToRawIntBits(source.clear:toFloatBits()) % 4294967296
					table.insert(out, { "clear", packed } :: { any })
				end
			elseif source.name == "bufferEnd" then
				table.remove(targets)
				table.insert(out, { "target", targets[#targets] })
			elseif source.name == "scissor" and source.x ~= nil then
				table.insert(out, { "scissor", source.x, source.y, source.width, source.height } :: { any })
			elseif source.name == "list" and drawnList ~= nil then
				table.insert(out, drawnList(source, list:layer(i)))
			elseif source.name == "told" then
				table.insert(out, { "told", source.what })
			else
				table.insert(out, { source.name })
			end
		else
			frame.noted = matrixStep(out, "proj", frame.projection, frame.noted)
			if frame.moved ~= nil then
				frame.moved = matrixStep(out, "trans", frame.transform, frame.moved)
			end
			local command = drawn.command(list, i)
			command[2] = frame.buffers[source] or command[2]
			local shader = list:shader(i)
			table.insert(out, if shader == nil then command else { "shaded", shader.name, command } :: { any })
		end
	end
	assert.equal(targets, { "screen" }, "a frame buffer is left open")
	return out
end

local function same(got: any, want: any): boolean
	if got ~= nil and want ~= nil and want[1] == "p" then
		-- A white pixel: x, y, color and layer.
		return drawn.unlike(
			got,
			{ "r", "white", want[2], want[3], 0, 0, 1, 1, 0, want[4], 0, want[5], "normal", 0.25, 0.25, 0.75, 0.75 }
		) == nil
	elseif got == nil or want == nil or got[1] ~= want[1] then
		return false
	elseif got[1] == "shaded" then
		return got[2] == want[2] and same(got[3], want[3])
	elseif got[1] == "r" or got[1] == "q" then
		return drawn.unlike(got, want) == nil
	end
	for k = 1, math.max(#got, #want) do
		local equal = if (got[1] == "proj" or got[1] == "trans") and k > 1
			then drawn.near(got[k], want[k])
			else got[k] == want[k]
		if not equal then
			return false
		end
	end
	return true
end

-- The first step that isn't Java's, or nil.
function frames.difference(where: string, got: { any }, want: { any }): string?
	for i = 1, math.max(#got, #want) do
		if not same(got[i], want[i]) then
			local is, should = frames.show(got[i]), frames.show(want[i])
			return `{where}, step {i}: got {is}, Java {should} ({#got} and {#want})`
		end
	end
	return nil
end

-- What a kept list holds, against Java's mesh of it (an entry of a frame's "lists", whose names are numbers of allNames):
-- every sprite's name, and the corners of some. Returns the first that isn't Java's, or nil.
function frames.contents(allNames: { string }, list: any, want: any): string?
	local names = want.names
	if list.count ~= #names then
		return `{list.count} sprites, Java {#names}`
	end
	for i = 0, list.count - 1 do
		local name = allNames[names[i + 1] + 1]
		if list:source(i).name ~= name then
			return `sprite {i} is {list:source(i).name}, Java {name}`
		end
	end
	local some, at = want.some, 0
	for i = 0, list.count - 1, want.every do
		for n = 0, 3 do
			local x, y, color, u, v = list:corner(i, n)
			local a, b, c, d, e = table.unpack(some, at + 1, at + 5)
			at += 5
			local near = math.abs(x - a) < 0.012 and math.abs(y - b) < 0.012
			-- The page is 8192 pixels, and a texture coordinate on it 16 bits.
			if not near or color ~= c or math.abs(u - d) > 0.01 or math.abs(v - e) > 0.01 then
				local name = list:source(i).name
				return `sprite {i} ({name}), corner {n}: {x} {y} {color} {u} {v}, Java {a} {b} {c} {d} {e}`
			end
		end
	end
	assert.equal(at, #some)
	return nil
end

return frames
