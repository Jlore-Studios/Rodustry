--!strict
-- Rodustry: original file (GPL-3.0).
-- What the bullets of a scene cost in a tick, and what they look at:
--
--   lune run tools/bullets fight                          one of the bench's scenes, native code as on a server
--   lune run tools/bullets tools/bullets/heavy counts     any other by its path. With how often, which makes the times longer
--   UNITS=800 lune run tools/bullets bench/crowd
--
-- `fly` is Groups.bullet:update(), `hit` what they meet of units, `note` what their tree is filled from, and `shields` the units' own.
-- What a bullet runs when it hits is in there. The parts below them are parts of them.
local process = require("@lune/process")
local loader = require("../bench/loader")

local name, counts = process.args[1], process.args[2] == "counts"
if name == nil then
	print("bullets takes a scene of the bench, or the path of one")
	process.exit(2)
end

local load = loader.new("server")
local scene = load(if string.find(name, "/") then name else `bench/scenarios/{name}`)
local times: { [string]: number }, calls: { [string]: number } = {}, {}

local function clock(of: any, method: string, label: string)
	local run = of[method]
	times[label], calls[label] = 0, 0
	of[method] = function(...)
		local began = os.clock()
		local result = run(...)
		times[label] += os.clock() - began
		calls[label] += 1
		return result
	end
end

-- Before the world is made, which copies what a class inherits.
clock(load("src/core/entities/abilities/ForceFieldAbility"), "update", "shields")
clock(load("src/core/world/blocks/defense/ForceProjector").ForceBuild, "deflectBullets", "force projectors")
if counts then
	local Bullet, Damage = load("src/core/entities/Bullet"), load("src/core/entities/Damage")
	clock(Bullet, "getCollisions", "  asked the trees of units")
	load("src/core/entities/EntityCollisions").asksTeams = Bullet.getCollisions
	clock(Bullet, "collision", "  met a unit")
	clock(Bullet, "tileRaycast", "  looked at the tiles on their way")
	clock(Bullet, "remove", "  ended")
	clock(Damage, "damage", "  circles")
	clock(Damage, "tileDamage", "  circles over buildings")
	clock(Damage, "collideLine", "  lines")
	clock(load("src/core/entities/Lightning"), "create", "  lightning")
	clock(load("src/core/entities/Units"), "closestTarget", "  looked for a target")
	clock(load("src/core/entities/LateTree"), "fill", "  trees filled late")
end

local world = scene.start(scene.seed)
load("src/api").settleClasses()
local bullets = load("src/core/gen/Groups").bullet
for method, label in { update = "fly", collide = "hit", updatePhysics = "note" } do
	local of = getmetatable(bullets)
	bullets[method] = function(self: any, ...)
		return of[method](self, ...)
	end
	clock(bullets, method, label)
end
for tick = 1, scene.warm do
	scene.act(world, tick)
	world:step()
end
for label in times do
	times[label], calls[label] = 0, 0
end

local ticks = math.min(scene.ticks, 180)
local total, flying, most = 0, 0, 0
for tick = scene.warm + 1, scene.warm + ticks do
	scene.act(world, tick)
	local began = os.clock()
	world:step()
	total += os.clock() - began
	flying += bullets.array.size
	most = math.max(most, bullets.array.size)
end

print(string.format("%s: a tick %.2f ms, %.0f bullets, %d at most", name, total / ticks * 1000, flying / ticks, most))
local labels: { string } = {}
for label in times do
	table.insert(labels, label)
end
table.sort(labels, function(a, b)
	local partA, partB = string.sub(a, 1, 1) == " ", string.sub(b, 1, 1) == " "
	if partA ~= partB then
		return partB
	end
	return if times[a] ~= times[b] then times[a] > times[b] else a < b
end)
for _, label in labels do
	local share = times[label] / total * 100
	print(
		string.format(
			"%-36s %7.3f ms %5.1f%% %8.1f times",
			label,
			times[label] / ticks * 1000,
			share,
			calls[label] / ticks
		)
	)
end
