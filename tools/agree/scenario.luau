--!strict
-- Rodustry: original file (GPL-3.0).
-- A parity scenario that comes out another way with buildings at rest than with every one updated in full (lune run tools/parity check, and check awake),
-- made smaller: without all blocks, units, actions and ticks that it takes nothing from.
--
--   lune run tools/agree/scenario build/fuzz/scenarios/turrets2-7001.json build/small.json [seconds]
--
-- Java isn't asked, so it is quick. Hold what comes of it to Java before it becomes a scenario of its own (parity/README.md).
local fs = require("@lune/fs")
local process = require("@lune/process")
local Idle = require("../../src/core/entities/Idle") :: any
local json = require("../json")
local digest = require("../parity/digest") :: any
local lib = require("../parity/lib") :: any

local from, to = process.args[1], process.args[2]
if from == nil or to == nil then
	print("usage: lune run tools/agree/scenario <scenario.json> <smaller.json> [seconds]")
	process.exit(2)
end
local seconds = tonumber(process.args[3] or "50") :: number
local scenario = json.decode(fs.readFile(from), { null = digest.NULL }) :: any
lib.mapFile = function(name: string): buffer
	return buffer.fromstring(fs.readFile(`upstream/mindustry/core/assets/maps/{name}.msav`))
end
lib.asset = function(path: string): buffer?
	local file = `upstream/mindustry/core/assets/{path}`
	return if fs.isFile(file) then buffer.fromstring(fs.readFile(file)) else nil
end

-- What differs first, or nil.
local function differs(one: any): string?
	Idle.on = false
	local okA, awake = pcall(lib.run, "awake", one)
	Idle.on = true
	local okB, resting = pcall(lib.run, "resting", one)
	if not okA or not okB then
		return if okA == okB then nil else tostring(if okA then resting else awake)
	end
	return lib.compare(one, awake, resting, {}, 1)[1]
end

local began = os.clock()
local best = table.clone(scenario)
local found = differs(best)
if found == nil then
	print("the same, resting and awake")
	process.exit(0)
end
print(`awake for Java, resting for Luau: {found}`)
-- Only as long as it takes, with only what differs looked at, and as seldom as shows it. A look settles what rests, as a save does, so it can be the looks
-- that make the difference.
local function tight()
	local tick, metric = string.match(found :: string, "^tick (%d+): (%a+)")
	local last = tonumber(tick) or 0
	if last == 0 then
		return
	end
	for _, sample in { last, best.sample } do
		local small = table.clone(best)
		small.ticks, small.sample, small.metrics = last, sample, { metric }
		local problem = differs(small)
		if problem ~= nil then
			best, found = small, problem
			return
		end
	end
end
tight()

type Piece = { of: string, what: any }
local LISTS = { "actions", "units", "blocks" }
local pieces: { Piece } = {}
for _, list in LISTS do
	for _, what in best[list] or {} do
		table.insert(pieces, { of = list, what = what })
	end
end
local function of(kept: { Piece }): any
	local small = table.clone(best)
	for _, list in LISTS do
		small[list] = {}
	end
	for _, piece in kept do
		if piece.of ~= "actions" or piece.what.tick <= small.ticks then
			table.insert(small[piece.of], piece.what)
		end
	end
	return small
end
local size = math.ceil(#pieces / 2)
while #pieces > 0 and os.clock() - began < seconds do
	local first, less = 1, false
	while first <= #pieces and os.clock() - began < seconds do
		local kept = {}
		for i, piece in pieces do
			if i < first or i >= first + size then
				table.insert(kept, piece)
			end
		end
		local small = of(kept)
		local problem = differs(small)
		if problem ~= nil then
			pieces, best, found, less = kept, small, problem, true
		else
			first += size
		end
	end
	if size > 1 then
		size = math.ceil(size / 2)
	elseif not less then
		break
	end
end
best = of(pieces)
best.probe = scenario.probe
print(`{#pieces} pieces are left, a sample every {best.sample}: {found}`)
for i, piece in pieces do
	if i > 40 then
		print("  ...")
		break
	end
	print(`  {piece.of}: {(require("@lune/serde") :: any).encode("json", piece.what)}`)
end
fs.writeFile(to, (require("@lune/serde") :: any).encode("json", best, true))
