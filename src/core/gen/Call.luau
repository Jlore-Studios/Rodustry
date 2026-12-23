--!strict
-- Rodustry: original file (GPL-3.0).
-- The remote calls: mindustry.gen.Call, which upstream's annotation processor generates from every @Remote method.
-- Java's Call.x(...) runs x here and sends it to whoever else is in the game. The core sends nothing (the host's
-- remotes do that, docs/PLAN.md M16), so a call only runs its method. A lane that ports a @Remote method adds its
-- call here, under the method's name, requiring the method's module on first use.
local Events = require("../arc/Events")
local EventType = require("../game/EventType")

local Call: { [string]: any } = {}

-- Tile.buildDestroyed
function Call.buildDestroyed(build: any)
	(require :: any)("../world/Tile").buildDestroyed(build)
end

-- Tile's
function Call.removeTile(tile: any)
	(require :: any)("../world/Tile").removeTile(tile)
end

function Call.setTile(tile: any, block: any, team: any, rotation: number)
	(require :: any)("../world/Tile").setTile(tile, block, team, rotation)
end

function Call.setFloor(tile: any, floor: any, overlay: any)
	(require :: any)("../world/Tile").setFloor(tile, floor, overlay)
end

function Call.setOverlay(tile: any, overlay: any)
	(require :: any)("../world/Tile").setOverlay(tile, overlay)
end

function Call.setTeams(positions: { number }, team: any)
	(require :: any)("../world/Tile").setTeams(positions, team)
end

-- Teams'
function Call.destroyPayload(build: any)
	(require :: any)("../game/Teams").destroyPayload(build)
end

-- ConstructBlock's
function Call.deconstructFinish(tile: any, block: any, builder: any)
	(require :: any)("../world/blocks/ConstructBlock").deconstructFinish(tile, block, builder)
end

function Call.constructFinish(tile: any, block: any, builder: any, rotation: number, team: any, config: any)
	(require :: any)("../world/blocks/ConstructBlock").constructFinish(tile, block, builder, rotation, team, config)
end

-- Build's
function Call.beginBreak(unit: any, team: any, x: number, y: number)
	(require :: any)("../world/Build").beginBreak(unit, team, x, y)
end

function Call.beginPlace(unit: any, result: any, team: any, x: number, y: number, rotation: number, placeConfig: any?)
	(require :: any)("../world/Build").beginPlace(unit, result, team, x, y, rotation, placeConfig)
end

-- InputHandler.tileConfig, here until InputHandler is ported: what it does past the server's checks of a remote player
-- (Units.canInteract, the netServer action filter), which only a hosted game makes.
function Call.tileConfig(player: any?, build: any, value: any)
	if build == nil then
		return
	end
	if (require :: any)("../Vars").net:server() then
		error("Call: not yet ported (InputHandler.tileConfig on a server)", 2)
	end
	local unit = nil
	if player ~= nil and not player:dead() then
		unit = player:unit()
	end
	build:configured(unit, value)
	Events.fire(EventType.ConfigEvent.new(build, player, value))
end

-- The rest only pass their arguments on. The module that declares a call is required on the first one, since most of
-- them load the content.
local function remote(name: string, load: () -> any)
	Call[name] = function(...: any): ...any
		return load()[name](...)
	end
end

local function units(): any
	return (require :: any)("../entities/Units")
end

remote("unitCapDeath", units)
remote("unitEnvDeath", units)
remote("unitDeath", units)
remote("unitDestroy", units)
remote("unitDespawn", units)
remote("unitSafeDeath", units)

local function inputHandler(): any
	return (require :: any)("../input/InputHandler")
end

remote("payloadDropped", inputHandler)
remote("pickedBuildPayload", inputHandler)
remote("pickedUnitPayload", inputHandler)
remote("takeItems", inputHandler)
remote("transferItemTo", inputHandler)
remote("unitEnteredPayload", inputHandler)

local function build(): any
	return require("../world/Build")
end

remote("beginBreak", build)
remote("beginPlace", build)

return Call
