--!strict
-- Rodustry: original file (GPL-3.0).
-- Plays a scene on both sides of tools/agree, update by update, and says after which they differ first.
local compare = require("./compare")
local crowd = require("./crowd")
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
	more: number,
	without: { [string]: boolean },
	from: string,
	as: string,
	ignore: { [string]: boolean },
	say: (text: string) -> (),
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
	local plain = side(scene, { root = settings.from, as = settings.as, without = settings.without })
	local quick = side(scene, { root = "", as = settings.as, without = {} })
	local orders = scene.orders
	if settings.more > 0 and scene.made == nil then
		local world = quick.load("src/core/Vars").world
		orders = crowd.more(scene.seed, standing(quick), settings.more, settings.updates, world:width(), world:height())
	end
	local good: number? = nil
	local out: Result? = nil
	local rested, looked, most = 0, 0, 0

	local function look(update: number): boolean
		local compared = compare.sides(plain, quick, settings.ignore)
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
			for _, what in orders[update] or {} do
				local a, b = plain.order(what), quick.order(what)
				if a ~= b then
					settings.say(`  update {update}: {what["do"]} at {what.x}, {what.y}: plain "{a}", quick "{b}"`)
				end
			end
			local length = lengths(update)
			plain.step(length)
			quick.step(length)
			local dense = settings.after ~= nil and update >= settings.after and update <= (settings.till or math.huge)
			if dense or update % settings.look == 0 or update == settings.updates then
				local group = builds.build
				for place = 1, group:size() do
					rested += if group.idle.untils[place] > group.idle.clock then 1 else 0
				end
				looked += group:size()
				most = math.max(most, builds.unit:size())
				if look(update) then
					return
				end
			elseif update % settings.hash == 0 and settings.from == "" and plain.world:hash() ~= quick.world:hash() then
				if not look(update) then
					settings.say(`  update {update}: another hash, and no field that differs`)
					out = { at = update, good = good, compared = compare.sides(plain, quick), about = "" }
				end
				return
			end
			if settings.save > 0 and update % settings.save == 0 then
				local a, b = plain.again(), quick.again()
				if settings.from == "" and buffer.tostring(a) ~= buffer.tostring(b) then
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

function run.shrink(_scene: any, _settings: Settings, _result: Result): any
	return {}
end

return run
