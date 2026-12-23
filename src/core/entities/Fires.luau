--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/entities/Fires.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: get takes a tile or two coordinates.

-- The fires on the world's tiles, at most one on each.
local Env = require("../world/meta/Env")
local Events = require("../arc/Events")
local EventType = require("../game/EventType")
local Fx = require("../content/Fx")
local Num = require("../java/Num")
local Structs = require("../arc/util/Structs")
local Time = require("../arc/util/Time")

local f32 = Num.f32

local Fires = {}

local baseLifetime = 1000

-- Vars needs the content, which needs this module's users, so it is required on first use. So is Fire, whose component
-- needs this module.
local fireClassModule: any = nil
local function fireClass(): any
	if fireClassModule == nil then
		fireClassModule = (require :: any)("./Fire")
	end
	return fireClassModule
end

local varsModule: any = nil
local function vars(): any
	if varsModule == nil then
		varsModule = (require :: any)("../Vars")
	end
	return varsModule
end

local function set(tile: any, fire: any?)
	vars().world.tiles:setFire(tile:array(), fire)
end

-- Start a fire on the tile. If there already is a fire there, refreshes its lifetime.
function Fires.create(tile: any?)
	local Vars = vars()
	local rules = Vars.state.rules
	if Vars.net:client() or tile == nil or not rules.fire or not rules:hasEnv(Env.oxygen) then
		return --not clientside.
	end

	local fire: any = Fires.get(tile)

	if fire == nil then
		fire = fireClass().create()
		fire.tile = tile
		fire.lifetime = baseLifetime
		fire:set(tile:worldx(), tile:worldy())
		fire:add()
		set(tile, fire)
		Events.fire(EventType.Trigger.fireCreate)
	else
		fire.lifetime = baseLifetime
		fire.time = 0
	end
end

-- get(tile) and get(x, y).
function Fires.get(a: any?, y: number?): any?
	local world = vars().world
	if y ~= nil then
		local x = a :: number
		return if Structs.inBounds(x, y, world:width(), world:height())
			then world.tiles:getFire(world:packArray(x, y))
			else nil
	end
	local tile: any = a
	return if tile == nil then nil else world.tiles:getFire(tile:array())
end

function Fires.has(x: number, y: number): boolean
	local world = vars().world
	if not Structs.inBounds(x, y, world:width(), world:height()) then
		return false
	end
	local fire = Fires.get(x, y)
	return fire ~= nil
		and fire:isAdded()
		and fire:fin() < 1
		and fire.tile ~= nil
		and fire.tile.x == x
		and fire.tile.y == y
end

-- Attempts to extinguish a fire by shortening its life. If there is no fire here, does nothing.
function Fires.extinguish(tile: any?, intensity: number)
	if tile ~= nil then
		local fire = Fires.get(tile)
		if fire ~= nil then
			fire.time = f32(fire.time + f32(intensity * Time.delta))
			Fx.steam:at(fire)
			if fire.time >= fire.lifetime then
				Events.fire(EventType.Trigger.fireExtinguish)
			end
		end
	end
end

function Fires.remove(tile: any?)
	if tile ~= nil then
		set(tile, nil)
	end
end

function Fires.register(fire: any)
	if fire.tile ~= nil then
		set(fire.tile, fire)
	end
end

return Fires
