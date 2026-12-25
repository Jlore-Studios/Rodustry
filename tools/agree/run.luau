--!strict
-- Rodustry: original file (GPL-3.0).
-- Plays a scene on both sides of tools/agree, update by update, and says after which they differ first.
local compare = require("./compare")
local crowd = require("./crowd")
local fresh = require("../soak/fresh")
local side = require("./side")
local Rand = require("../../src/core/arc/math/Rand") :: any

local run = {}

export type Settings = {
	updates: number,
	length: number | string,
	look: number,
	hash: number,
	after: number?,
	till: number?,
	save: number,
	-- After how many updates the quick side alone is saved, again and again, and goes on without being loaded.
	glance: number?,
	more: number,
	bursts: boolean?,
	without: { [string]: boolean },
	-- Whether what the quick side finds is held to asking afresh as well (tools/soak/fresh.luau).
	fresh: boolean,
	-- Whether its buildings rest as soon as they say they can (side.luau).
	eager: boolean?,
	bare: boolean?,
	from: string,
	as: string,
	ignore: { [string]: boolean },
	say: (text: string) -> (),
	-- Called before each update of the quick side with its modules, by a spec that sees to it that what goes wrong is found.
	meddle: ((update: number, load: (path: string) -> any) -> ())?,
}

export type Result = {
	-- After which update they differed, the last one after which they had not, and what differed.
	at: number?,
	good: number?,
	compared: compare.Compared?,
	-- What there was.
	about: string,
}

-- How many ticks each update is. A late server's are uneven: mostly short, then some long ones in a row.
function run.lengths(length: number | string, seed: number): (update: number) -> number
	if type(length) == "number" then
		return function(): number
			return length
		end
	end
	local rand, left, long = Rand.new(seed * 13 + 5), 0, 1
	local known: { number } = {}
	return function(update: number): number
		while #known < update do
			if left == 0 then
				left = rand:randomInt(1, 12)
				long = rand:randomInt(1, 4)
			end
			left -= 1
			table.insert(known, if rand:randomInt(5) == 0 then rand:randomInt(1, 4) else long)
		end
		return known[update]
	end
end

local function standing(one: any): { crowd.Target }
	local out = {}
	for _, tile in one.load("src/core/Vars").world.tiles do
		local build = tile.build
		if build ~= nil and build.tile == tile then
			table.insert(out, {
				x = tile.x,
				y = tile.y,
				block = build.block.name,
				team = build.team.name,
				size = build.block.size,
			})
		end
	end
	return out
end

function run.play(scene: any, settings: Settings): Result
	-- Another checkout plays as it was.
	local without = if settings.from == "" then settings.without else {}
	local plain = side(scene, { root = settings.from, as = settings.as, without = without })
	local quick =
		side(scene, { root = "", as = settings.as, without = {}, eager = settings.eager, bare = settings.bare })
	local orders = scene.orders
	if settings.more > 0 and scene.made == nil then
		local world = quick.load("src/core/Vars").world
		orders = crowd.more(
			scene.seed,
			standing(quick),
			settings.more,
			settings.updates,
			world:width(),
			world:height(),
			settings.bursts
		)
	end
	local good: number? = nil
	local out: Result? = nil
	-- From two teams on, so that most worlds have it.
	local asks = if settings.fresh then fresh(quick.load, 2) else nil
	local rested, looked, most = 0, 0, 0
	-- Whether what was found last does no harm, but is in the hash.
	local saved = false
	local failed: { [string]: boolean } = {}

	local function look(update: number): boolean
		local compared = compare.sides(plain, quick, settings.ignore, settings.from ~= "")
		saved = compared.saved > 0
		if compared.count > 0 then
			out = { at = update, good = good, compared = compared, about = "" }
			return true
		end
		good = update
		return false
	end
	local ok, problem: any = xpcall(function()
		if look(0) then
			return
		end
		local lengths = run.lengths(settings.length, scene.seed)
		local builds, idle = quick.load("src/core/gen/Groups"), quick.load("src/core/entities/Idle")
		for update = 1, settings.updates do
			local states = quick.load("src/core/Vars").state
			for _, what in orders[update] or {} do
				local a, b = plain.order(what), quick.order(what)
				if a ~= b then
					settings.say(`  update {update}: {what["do"]} at {what.x}, {what.y}: plain "{a}", quick "{b}"`)
				elseif a ~= nil and not failed[what["do"]] then
					-- an order that nobody carries out tries nothing
					failed[what["do"]] = true
					settings.say(`  update {update}: {what["do"]} fails on both sides: {a}`)
				end
			end
			if settings.meddle ~= nil then
				settings.meddle(update, quick.load)
			end
			local length = lengths(update)
			local before = states.updateId
			plain.step(length)
			quick.step(length)
			if states.updateId == before and not states.gameOver then
				error(`agree: the game stands still in update {update} ({states.state.name})`, 0)
			end
			local dense = settings.after ~= nil and update >= settings.after and update <= (settings.till or math.huge)
			if dense or update % settings.look == 0 or update == settings.updates then
				local group = builds.build
				for place = 1, group:size() do
					rested += if group.idle.untils[place] > group.idle.clock then 1 else 0
				end
				looked += group:size()
				most = math.max(most, builds.unit:size())
				if asks ~= nil then
					asks:squares()
				end
				if look(update) then
					return
				end
			elseif update % settings.hash == 0 and settings.from == "" and plain.world:hash() ~= quick.world:hash() then
				local differs = look(update)
				if not differs and not saved then
					settings.say(`  update {update}: another hash, and no field that differs`)
					out = { at = update, good = good, compared = compare.sides(plain, quick), about = "" }
				end
				if differs or not saved then
					return
				end
			end
			if settings.glance ~= nil and settings.glance > 0 and update % settings.glance == 0 then
				local _ = if scene.sector ~= nil then quick.world:saveCampaign() else quick.world:save()
			end
			if settings.save > 0 and update % settings.save == 0 then
				local a, b = plain.again(), quick.again()
				if settings.from == "" and buffer.tostring(a) ~= buffer.tostring(b) and not saved then
					settings.say(`  update {update}: another save, of {buffer.len(a)} and {buffer.len(b)} bytes`)
				end
				if look(update) then
					settings.say("  right after it was loaded")
					return
				end
			end
		end
		local _ = idle
	end, debug.traceback)
	if asks ~= nil then
		asks:stop()
		for what, found in asks.wrong do
			settings.say(`  asked afresh, {what} is another {found.count} times of {asks.checked[what]}: {found.first}`)
		end
	end
	plain.close()
	quick.close()
	if not ok then
		error(problem, 0)
	end
	return out
		or {
			about = string.format(
				"%.0f in 100 buildings rested, %d units at most",
				100 * rested / math.max(looked, 1),
				most
			),
		}
end

-- The smallest scene that still differs in one of the fields that this one did: without all blocks, units and orders that it takes nothing from. It is
-- tried again and again without a half of them, a quarter and so on, for `seconds` at most.
function run.shrink(scene: any, settings: Settings, result: Result, seconds: number): (any, Result)
	local began = os.clock()
	local kinds = (result.compared :: compare.Compared).kinds
	local tried: Settings = table.clone(settings)
	tried.say = function() end
	tried.more = 0

	local function differs(small: any): Result?
		local ok, found = pcall(run.play, small, tried)
		if ok and found.at ~= nil then
			for kind in (found.compared :: compare.Compared).kinds do
				if kinds[kind] ~= nil then
					return found
				end
			end
		end
		return nil
	end

	-- After which update exactly.
	tried.updates, tried.look = result.at :: number, 1
	local best = scene
	local last = differs(best)
	if last == nil then
		settings.say("  not the same difference with a look after every update")
		return scene, result
	end

	-- Everything that can be left out, in one list.
	type Piece = { of: string, what: any, at: number? }
	local pieces: { Piece } = {}
	for _, block in if scene.made ~= nil then scene.made.blocks else {} do
		table.insert(pieces, { of = "block", what = block })
	end
	for _, what in scene.first do
		table.insert(pieces, { of = "first", what = what })
	end
	for at = 1, last.at :: number do
		for _, what in scene.orders[at] or {} do
			table.insert(pieces, { of = "order", what = what, at = at })
		end
	end
	local function of(kept: { Piece }): any
		local small = table.clone(scene)
		small.first, small.orders = {}, {}
		local blocks = {}
		for _, piece in kept do
			if piece.of == "block" then
				table.insert(blocks, piece.what)
			elseif piece.of == "first" then
				table.insert(small.first, piece.what)
			else
				local at = piece.at :: number
				small.orders[at] = small.orders[at] or {}
				table.insert(small.orders[at], piece.what)
			end
		end
		if scene.made ~= nil then
			small.made = table.clone(scene.made)
			small.made.blocks = blocks
		end
		return small
	end
	local size = math.ceil(#pieces / 2)
	while #pieces > 0 and os.clock() - began < seconds do
		local from, less = 1, false
		while from <= #pieces and os.clock() - began < seconds do
			local kept = {}
			for i, piece in pieces do
				if i < from or i >= from + size then
					table.insert(kept, piece)
				end
			end
			tried.updates = (last :: Result).at :: number
			local small = of(kept)
			local found = differs(small)
			if found ~= nil then
				pieces, best, last, less = kept, small, found, true
			else
				from += size
			end
		end
		if size > 1 then
			size = math.ceil(size / 2)
		elseif not less then
			break
		end
	end
	settings.say(`  {#pieces} blocks, units and orders are left, and it differs after update {(last :: Result).at}`)
	return best, last :: Result
end

return run
