--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/SyncComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the generated methods are empty here, and EntityProcess fills them in.

-- An entity whose state a server sends to its clients. EntityProcess gives snapSync, snapInterpolation, readSync,
-- writeSync, readSyncManual, writeSyncManual and interpolate their bodies (entities/EntityIO), as upstream's
-- annotation processor does; the ones here are what Java's component declares.
--
-- lastUpdated and updateSpacing are longs in Java. They hold milliseconds, which a double counts exactly for far
-- longer than a game runs, so each is one number.
local EntityComp = require("./EntityComp")
local Squares = require("../Squares")
local lazy = require("../../java/lazy")

local vars = lazy(function(): any
	return (require :: any)("../../Vars")
end)

local SyncComp = {}

export type Fields = {
	lastUpdated: number,
	updateSpacing: number,
}

SyncComp.fields = {
	lastUpdated = 0,
	updateSpacing = 0,
} :: Fields

SyncComp.component = {
	name = "SyncComp",
	depends = { EntityComp } :: { any },
	empty = {
		snapSync = true,
		snapInterpolation = true,
		readSync = true,
		writeSync = true,
		readSyncManual = true,
		writeSyncManual = true,
		afterSync = true,
		interpolate = true,
		handleSyncHidden = true,
	},
}

local function net(): any
	return vars().net
end

-- all these method bodies are internally generated
function SyncComp.snapSync(_entity: any) end
function SyncComp.snapInterpolation(_entity: any) end
function SyncComp.readSync(_entity: any, _read: any) end
function SyncComp.writeSync(_entity: any, _write: any) end
function SyncComp.readSyncManual(_entity: any, _buffer: any) end
function SyncComp.writeSyncManual(_entity: any, _buffer: any) end
function SyncComp.afterSync(_entity: any) end
function SyncComp.interpolate(_entity: any) end

function SyncComp.isSyncHidden(_entity: any, _team: any): boolean
	return false
end

function SyncComp.handleSyncHidden(_entity: any) end

function SyncComp.update(entity: any)
	-- interpolate the player if:
	-- - this is a client and the entity is everything except the local player
	-- - this is a server and the entity is a remote player
	if (net():client() and not entity:isLocal()) or entity:isRemote() then
		entity:interpolate()
		Squares.moved(entity)
	end
end

function SyncComp.remove(entity: any)
	-- notify client of removal
	if net():client() then
		vars().netClient:addRemovedEntity(entity.id)
	end
end

return SyncComp
