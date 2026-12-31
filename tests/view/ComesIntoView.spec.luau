--!strict
-- Rodustry: original file (GPL-3.0).
-- A client's buildings that were left alone for a while, as the view comes to them: in the first frame that shows one it is what it is on a
-- client that updated it all along (src/view/FarBuildings, src/view/Turrets). And how many are asked for in a frame.
local Api = require("../../src/api")
local Camera: any = require("../../src/core/arc/graphics/Camera")
local Core: any = require("../../src/core/arc/Core")
local FarBuildings = require("../../src/view/FarBuildings")
local Groups: any = require("../../src/core/gen/Groups")
local Horizon = require("../../src/view/Horizon")
local Idle: any = require("../../src/core/entities/Idle")
local Items: any = require("../../src/core/content/Items")
local Team: any = require("../../src/core/game/Team")
local Threads = require("../../src/core/arc/util/Threads")
local Time: any = require("../../src/core/arc/util/Time")
local Turrets = require("../../src/view/Turrets")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local keep = require("../keep")

-- What is drawn of a kind, and how far apart it may be: what grows by itself is worked out in one step in place of many.
local SHOWN: { [string]: { [string]: number } } = {
	["silicon-smelter"] = { progress = 0.03, warmup = 0.02, totalProgress = 1.5 },
	["mechanical-drill"] = { progress = 1, warmup = 0.02, timeDrilled = 1.5 },
	["combustion-generator"] = { productionEfficiency = 0, totalTime = 1 },
	mender = { charge = 1, heat = 0.02, phaseHeat = 0.02 },
	["overdrive-projector"] = { charge = 1, heat = 0.02 },
	["force-projector"] = { radscl = 0.02, warmup = 0.02, buildup = 0.1 },
	["water-extractor"] = { warmup = 0.02, pumpTime = 1.5 },
	duo = { rotationField = 0.5, reloadCounter = 1.5, shootWarmup = 0.02 },
	hail = { rotationField = 0.5, reloadCounter = 1.5, shootWarmup = 0.02 },
}
local LIQUIDS = { ["liquid-router"] = true, ["liquid-tank"] = true, ["bridge-conduit"] = true, ["rotary-pump"] = true }

-- `waited`: for how many ticks it had no update as that frame began, and `behind` as it was drawn.
type Shown = { tick: number, waited: number, behind: number, fields: { [string]: number }, liquid: number? }

-- 600 ticks of a base whose view stands far away, and then comes over it at `speed`, or is there at once if that is 0. `all`: every one has every
-- update. What each building shows in the first frame that has it in view.
local function comes(speed: number, all: boolean): { [string]: Shown }
	local blocks: { any } = { { block = "core-shard", x = 40, y = 40, team = "sharded" } }
	local function place(block: string, x: number, y: number)
		table.insert(blocks, { block = block, x = x, y = y, team = "sharded" })
	end
	place("silicon-smelter", 30, 20)
	place("power-source", 30, 23)
	place("mechanical-drill", 34, 20)
	place("combustion-generator", 37, 20)
	place("mender", 40, 20)
	place("overdrive-projector", 43, 20)
	place("force-projector", 47, 20)
	place("power-source", 44, 23)
	place("water-extractor", 52, 20)
	place("power-source", 52, 23)
	place("rotary-pump", 30, 30)
	place("power-source", 30, 33)
	place("liquid-router", 32, 30)
	place("bridge-conduit", 33, 30)
	place("bridge-conduit", 36, 30)
	place("liquid-tank", 38, 30)
	place("duo", 55, 30)
	place("hail", 57, 30)
	local world = Api.createWorld({
		map = {
			width = 80,
			height = 60,
			blocks = blocks,
			ground = {
				{ x = 34, y = 20, x2 = 35, y2 = 21, floor = "stone", overlay = "ore-lead" },
				{ x = 30, y = 30, x2 = 31, y2 = 31, floor = "deep-water" },
			},
		} :: any,
		mode = "survival",
		seed = 3,
	})
	local net = Vars.net
	local clientOf, camera, was, internal = rawget(net, "client"), Core.camera, Time.delta, Time.getInternalTime()
	local out: { [string]: Shown } = {}
	local ok, why = pcall(function()
		local function at(x: number, y: number): any
			return assert.truthy(Vars.world:build(x, y), `nothing stands at {x}, {y}`)
		end
		local function link(x: number, y: number, ...: any)
			for _, other in { ... } do
				at(x, y):configured(nil, other:pos())
			end
		end
		link(30, 23, at(30, 20))
		link(44, 23, at(40, 20), at(43, 20), at(47, 20))
		link(52, 23, at(52, 20))
		link(30, 33, at(30, 30))
		at(33, 30):configured(nil, at(36, 30):pos())
		at(30, 20).items:add(Items.coal, 2000)
		at(30, 20).items:add(Items.sand, 4000)
		at(37, 20).items:add(Items.coal, 1000)
		for _, turret in { at(55, 30), at(57, 30) } do
			for _ = 1, 10 do
				turret:handleItem(turret, Items.graphite)
			end
			-- It shoots nothing, so nothing changes what it aims at.
			function turret.shoot() end
		end
		-- nearer than the least range of neither
		Vars.content:unit("dagger"):spawn(Team.crux, 56 * 8, 40 * 8)
		Groups.unit:updatePhysics()
		Vars.state.teams:updateTeamStats()

		local updated: { [any]: number } = {}
		local now = 0
		for _, build in Groups.build do
			updated[build] = 0
			local update = build.update
			build.update = function(self: any)
				updated[self] = now
				update(self)
			end
		end
		function net.client(): boolean
			return true
		end
		Core.camera = Camera.new()
		Core.camera:resize(200, 200)
		local view = Core.camera.position
		view:set(if speed > 0 then -600 * speed else -4000, 200)
		Time.delta = 1
		local waited: { [any]: number } = {}
		for tick = 1, 900 do
			now = tick
			if speed > 0 then
				view.x = math.min(view.x + speed, 400)
			elseif tick == 600 then
				view.x = 300
			elseif tick == 601 then
				view.x = 400
			end
			Time.update()
			Vars.state.updateId += 1
			Groups.powerGraph:update()
			for build, last in updated do
				waited[build] = math.max(tick - 1 - last, 0)
			end
			if all then
				Groups.build:update()
			else
				Turrets.update(tick % 2 == 0)
			end
			for build in updated do
				local name, half = build.block.name, build.block.size * 4
				if
					out[name] == nil
					and math.abs(build.x - view.x) < 100 + half
					and math.abs(build.y - view.y) < 100 + half
				then
					Idle.settled(build)
					local fields = {}
					for field in SHOWN[name] or {} do
						-- one that shares its name with a method
						fields[field] = build[if type(build[field]) == "number" then field else field .. "Field"]
					end
					out[name] = {
						tick = tick,
						waited = waited[build],
						behind = tick - updated[build],
						fields = fields,
						liquid = if LIQUIDS[name]
							then build.liquids:currentAmount() / build.block.liquidCapacity
							else nil,
					}
				end
			end
		end
	end)
	net.client, Time.delta, Core.camera = clientOf, was, camera
	Time.setInternalTime(internal)
	world:close()
	if not ok then
		error(why, 0)
	end
	return out
end

return keep({ Core, Vars, Time, Idle, Horizon }, {
	["one that was left alone is right in the first frame that shows it"] = function()
		-- All are live, as those are that are in one piece with the view: what stands still is Horizon.spec's.
		Horizon.on = false
		for _, resting in { false, true } do
			Idle.on = resting
			for _, speed in { 0, 1, 3, 11 } do
				local want, got = comes(speed, true), comes(speed, false)
				local waited, compared = 0, 0
				for name, shown in want do
					local seen = got[name]
					local which = `{name} at {speed} a tick{if resting then ", resting" else ""}`
					assert.equal(seen.tick, shown.tick, which)
					waited = math.max(waited, seen.waited)
					-- a turret waits for the frame that draws
					assert.truthy(resting or seen.behind <= 1, `{which}: {seen.behind} ticks behind`)
					for field, value in shown.fields do
						compared += 1
						local far = math.abs(seen.fields[field] - value)
						if field == "progress" and name == "silicon-smelter" then
							-- from the end of one to the beginning of the next
							far = math.min(far, 1 - far)
						end
						assert.truthy(far <= SHOWN[name][field], `{which}: {field} is {seen.fields[field]} for {value}`)
					end
					if shown.liquid ~= nil then
						compared += 1
						assert.near(seen.liquid :: number, shown.liquid :: number, 0.03, which)
					end
				end
				assert.truthy(compared > 25, `{compared} compared`)
				assert.truthy(resting or speed > 0 or waited > 10, `none waited for more than {waited} ticks`)
			end
		end
	end,
})
