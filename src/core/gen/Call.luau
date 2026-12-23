--!strict
-- Rodustry: original file (GPL-3.0).
-- The remote calls: mindustry.gen.Call, which upstream's annotation processor generates from every @Remote method.
-- Java's Call.x(...) runs x here and sends it to whoever else is in the game. The core sends nothing (the host's
-- remotes do that, docs/PLAN.md M16), so a call only runs its method. A lane that ports a @Remote method adds its
-- call here, under the method's name, requiring the method's module on first use.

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

-- Logic's
function Call.sectorCapture()
	(require :: any)("../core/Logic").sectorCapture()
end

function Call.updateGameOver(winner: any)
	(require :: any)("../core/Logic").updateGameOver(winner)
end

function Call.gameOver(winner: any)
	(require :: any)("../core/Logic").gameOver(winner)
end

-- Only sent to the clients, which run Logic.researched and NetClient.setRules.
function Call.researched(_content: any) end

function Call.setRules(_rules: any) end

-- NetClient.clearObjectives, here until NetClient is ported
function Call.clearObjectives()
	(require :: any)("../Vars").state.rules.objectives:clear()
end

-- Weather's
function Call.createWeather(weather: any, intensity: number, duration: number, windX: number, windY: number)
	(require :: any)("../type/Weather").createWeather(weather, intensity, duration, windX, windY)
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

-- The rest only pass their arguments on. The module that declares a call is required on the first one, since most of
-- them load the content.
local function remote(name: string, load: () -> any)
	Call[name] = function(...: any): ...any
		return load()[name](...)
	end
end

-- A call to one client, which only a server makes: it runs nothing here, and sends the connection a packet with the
-- method's name in call, and the arguments under their names. How they travel is the host's connection's to say.
local function sendTo(connection: any, packet: { call: string, [string]: any }, unreliable: boolean?)
	if (require :: any)("../Vars").net:server() then
		connection:send(packet, not unreliable)
	end
end

-- NetClient's: a chat message, already formatted, with what the player who sent it wrote.
function Call.sendMessage(playerConnection: any, message: string, unformatted: string?, playersender: any?)
	sendTo(playerConnection, {
		call = "sendMessage",
		message = message,
		unformatted = unformatted,
		playersender = playersender,
	})
end

-- NetClient's. The reason is a KickReason or a string.
function Call.kick(playerConnection: any, reason: any)
	sendTo(playerConnection, { call = "kick", reason = reason })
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

remote("transferItemEffect", inputHandler)
remote("takeItems", inputHandler)
remote("transferItemToUnit", inputHandler)
remote("setItem", inputHandler)
remote("setItems", inputHandler)
remote("setTileItems", inputHandler)
remote("clearItems", inputHandler)
remote("setLiquid", inputHandler)
remote("setLiquids", inputHandler)
remote("setTileLiquids", inputHandler)
remote("clearLiquids", inputHandler)
remote("transferItemTo", inputHandler)
remote("deletePlans", inputHandler)
remote("pingLocation", inputHandler)
remote("commandUnits", inputHandler)
remote("setUnitCommand", inputHandler)
remote("setUnitStance", inputHandler)
remote("commandBuilding", inputHandler)
remote("requestItem", inputHandler)
remote("transferInventory", inputHandler)
remote("requestUnitPayload", inputHandler)
remote("requestBuildPayload", inputHandler)
remote("pickedUnitPayload", inputHandler)
remote("pickedBuildPayload", inputHandler)
remote("requestDropPayload", inputHandler)
remote("payloadDropped", inputHandler)
remote("unitEnteredPayload", inputHandler)
remote("rotateBlock", inputHandler)
remote("tileConfig", inputHandler)
remote("tileTap", inputHandler)
remote("buildingControlSelect", inputHandler)
remote("unitBuildingControlSelect", inputHandler)
remote("unitControl", inputHandler)
remote("unitClear", inputHandler)

-- A client's own request: the player is this game's.
function Call.dropItem(angle: number)
	inputHandler().dropItem((require :: any)("../Vars").player, angle)
end

-- InputHandler.removeQueueBlock runs only on the client of the connection a server sends it to, so a game that isn't
-- hosted does nothing here.
function Call.removeQueueBlock(_playerConnection: any, _x: number, _y: number, _breaking: boolean) end

return Call
