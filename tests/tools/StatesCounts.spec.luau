--!strict
-- Rodustry: original file (GPL-3.0).
-- What lune run tools/states makes of a frame, and what it says got worse (tools/states/counter, tools/states/Counts).
local assert = require("../assert")
local Counts = require("../../tools/states/Counts")
local counter = require("../../tools/states/counter")
local fs = require("@lune/fs")
local json = require("../../tools/json") :: any
local standins = require("../../tools/frame/standins")

local function state(name: string, counts: { [string]: number }): Counts.State
	return { state = name, frames = 60, counts = counts }
end

return {
	["what Roblox is told goes into the count that it costs"] = function()
		for key, kind in
			{
				["parts moved"] = "moved",
				["Part.CFrame"] = "moved",
				["ImageLabel.Position"] = "moved",
				["Frame.Size"] = "resized",
				["Decal.Color3"] = "recolored",
				["TextLabel.TextTransparency"] = "recolored",
				["ImageLabel.ImageRectOffset"] = "re-imaged",
				["new Part"] = "created",
				["Part:Destroy"] = "destroyed",
				["EditableImage:WritePixelsBuffer"] = "images written",
				["EditableMesh:SetColor"] = "tiles lit",
			} :: { [string]: string }
		do
			assert.equal(Counts.kindOf(key), kind, key)
		end
		assert.equal(Counts.kindOf("EditableImage:ReadPixelsBuffer"), nil)
		assert.equal(Counts.kindOf("Part.Name"), nil)
	end,

	["a count is worse if it grew by more than its share, and by more than nothing"] = function()
		local kept = { state("flying", { calls = 10000, sprites = 100, created = 0 }) }
		local function told(counts: { [string]: number }): { string }
			local out = {}
			for i, one in Counts.compare(kept, { state("flying", counts) }) do
				out[i] = `{one.worse} {one.count}`
			end
			return out
		end
		assert.equal(told({ calls = 10400, sprites = 102, created = 0.9 }), {})
		assert.equal(told({ calls = 10600, sprites = 100, created = 0 }), { "true calls" })
		assert.equal(told({ calls = 9000, sprites = 110, created = 2 }), {
			"false calls",
			"true sprites",
			"true created",
		})
		local changes, missing = Counts.compare(kept, { state("zooming", { calls = 1 }) })
		assert.equal(changes, {})
		assert.equal(missing, { "zooming" })
	end,

	["scenes that were counted alone take their places among the kept"] = function()
		local a, b, new, other = state("a", {}), state("b", {}), state("a", { calls = 1 }), state("c", {})
		assert.equal(Counts.merge({ a, b }, { other, new }, false), { new, b, other })
		assert.equal(Counts.merge({ a, b }, { new }, true), { new })
	end,

	["the kept file has every count of every state, and is as the tool writes it"] = function()
		local text = fs.readFile("tools/states/kept.json")
		local kept = json.decode(text)
		assert.equal(Counts.write(kept), text)
		local seen: { [string]: boolean } = {}
		for _, one in kept do
			assert.truthy(not seen[one.state], one.state)
			seen[one.state] = true
			for _, column in Counts.COLUMNS do
				assert.truthy(one.counts[column.name] ~= nil, `{one.state}: {column.name}`)
			end
		end
		assert.equal({ Counts.compare(kept, kept) }, { {}, {} } :: any)
	end,

	["one object that is moved lays out its whole ScreenGui, and no other"] = function()
		standins.hears = counter.hears
		counter.told = standins.told
		local function gui(count: number): any
			local screen = standins.Instance.new("ScreenGui")
			local frame = standins.Instance.new("Frame")
			frame.Parent = screen
			for _ = 2, count do
				standins.Instance.new("ImageLabel").Parent = frame
			end
			return frame
		end
		local first = gui(10)
		local off = gui(200)
		-- What was made isn't the state's.
		counter.frame()
		local lines: { any } = {}
		counter.says = function(one: any)
			table.insert(lines, one)
		end
		counter.begin()
		first.Position = standins.UDim2.new()
		first.Size = standins.UDim2.new()
		counter.frame()
		first.BackgroundTransparency = 1
		-- One that is off isn't laid out at all.
		off.Parent.Enabled = false
		off.Position = standins.UDim2.new()
		counter.frame()
		counter.ends("one moves")
		counter.begin()
		first.Position = standins.UDim2.new()
		counter.frame()
		counter.frame()
		counter.ends("both", true)
		standins.hears = nil
		local one, both = lines[1].counts, lines[2].counts
		assert.equal(lines[1].frames, 2)
		assert.equal(one["guis laid out"], 0.5)
		assert.equal(one["objects laid out"], 5)
		assert.equal({ one.moved, one.resized, one.recolored }, { 1, 0.5, 0.5 })
		assert.equal(both["objects laid out"], 10)
	end,
	["what stands is in a gui that is switched on"] = function()
		local lines: { any } = {}
		counter.says = function(one: any)
			table.insert(lines, one)
		end
		local whole = {}
		local on, off = { whole = whole, seen = true }, { whole = whole, seen = false }
		local within = { whole = off, seen = true }
		local function show(backend: any, used: number, world: any)
			counter.shown({
				backend = backend,
				options = { lights = world },
				order = { { used = used } },
				kept = { { hidden = false, frame = { order = { { used = 1 } } } }, { hidden = true, frame = nil } },
			}, nil)
		end
		show(whole, 10, {})
		show(whole, 20, nil)
		show(on, 40, nil)
		show(off, 80, nil)
		show(within, 160, nil)
		counter.begin()
		counter.frame()
		counter.ends("stands", true)
		assert.equal(lines[1].counts.sprites, 11)
		assert.equal(lines[1].counts.interface, 21 + 41)
	end,
} :: { [string]: () -> () }
