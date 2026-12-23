--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/payloads/Payload.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: all but EntityMapping, which reading a unit needs.

-- Something a building or a unit can carry: a built block (BuildPayload) or a
-- unit (UnitPayload), moved between payload blocks and dumped back into the
-- world.
--
-- The interface's default methods live here: a class that implements Payload
-- copies the ones it doesn't define (CLAUDE.md, rule 3). The statics are this
-- module's: write(payload, write) writes the flag and the payload, read(read)
-- reads them back.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - A unit payload out of a stream, until the entities lane's EntityMapping, upstream's entity id to class map, is in
--     Needs and EntityIO reads a unit.
local Needs = require("../../../entities/units/Needs")
local Vars = require("../../../Vars")

local Payload = {}

export type Payload = any

Payload.payloadUnit = 0
Payload.payloadBlock = 1

local function notPorted(what: string): never
	error(`Payload: not yet ported ({what})`, 3)
end

-- update this payload inside a container unit or building. either can be null.
function Payload.update(_self: Payload, _unitHolder: any?, _buildingHolder: any?) end

-- Whether this payload died for whatever reason (e.g. a reactor exploding itself).
function Payload.isDead(_self: Payload): boolean
	return false
end

-- Whether this payload was dumped.
function Payload.dump(_self: Payload): boolean
	return false
end

-- Whether this payload fits in a given size. 3 is the max for a standard 3x3 conveyor.
function Payload.fits(self: Payload, s: number): boolean
	return self:size() / Vars.tilesize <= s
end

-- The rotation of this payload.
function Payload.rotation(_self: Payload): number
	return 0
end

function Payload.destroyed(_self: Payload) end

function Payload.getX(self: Payload): number
	return self:x()
end

function Payload.getY(self: Payload): number
	return self:y()
end

function Payload.remove(_self: Payload) end

-- The static write(payload, write): a boolean says whether there is one.
function Payload.write(payload: Payload?, write: any)
	if payload == nil then
		write:bool(false)
	else
		write:bool(true)
		payload:write(write)
	end
end

-- The static read(read): what write wrote, or nil.
function Payload.read(read: any): Payload?
	local exists = read:bool()
	if not exists then
		return nil
	end

	local type = read:b()
	if type == Payload.payloadBlock then
		local BuildPayload = (require :: any)("./BuildPayload")
		local Team = (require :: any)("../../../game/Team")
		local block = Vars.content:block(read:s())
		local payload = BuildPayload.new(block, Team.derelict)
		local version = read:b()
		payload.build:readAll(read, version)
		payload.build.tile = Vars.emptyTile
		return payload
	elseif type == Payload.payloadUnit then
		local id = read:b()
		local EntityMapping = Needs.EntityMapping or notPorted("EntityMapping")
		local constructor = EntityMapping.mapInt(id)
		if constructor == nil then
			error(`RuntimeException: No type with ID {id} found.`, 2)
		end
		local unit = constructor()
		unit:read(read)
		return (require :: any)("./UnitPayload").new(unit)
	end
	error(`IllegalArgumentException: Unknown payload type: {type}`, 2)
end

return Payload
