--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/Puddles.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: deposit's overloads by their arguments; floats rounded per step.

-- The puddles on the world's tiles, at most one on each.
--
-- deposit is one method for (tile, source, liquid, amount, initial?, cap?), which deposits between tile and source, and
-- (tile, liquid, amount).
local Env = require("../world/meta/Env")
local Fires = require("./Fires")
local Fx = require("../content/Fx")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Team = require("../game/Team")
local Time = require("../arc/util/Time")

local f32 = Num.f32

local Puddles = {}

local maxLiquid = 70
Puddles.maxLiquid = maxLiquid

-- Vars and Bullets need the content, which needs this module's users, so they are required on first use. So is Puddle,
-- whose component needs this module.
local puddleClassModule: any = nil
local function puddleClass(): any
	if puddleClassModule == nil then
		puddleClassModule = (require :: any)("./Puddle")
	end
	return puddleClassModule
end

local varsModule: any = nil
local function vars(): any
	if varsModule == nil then
		varsModule = (require :: any)("../Vars")
	end
	return varsModule
end

local bulletsModule: any = nil
local function bullets(): any
	if bulletsModule == nil then
		bulletsModule = (require :: any)("../content/Bullets")
	end
	return bulletsModule
end

-- Returns whether the first liquid can 'stay' on the second one.
local function canStayOn(liquid: any, other: any): boolean
	return liquid.canStayOn:contains(other)
end

-- Reacts two liquids together at a location.
local function reactPuddle(dest: any?, liquid: any, amount: number, tile: any, x: number, y: number): number
	if dest == nil then
		return 0
	end

	if
		(dest.flammability > f32(0.3) and liquid.temperature > f32(0.7))
		or (liquid.flammability > f32(0.3) and dest.temperature > f32(0.7))
	then --flammable liquid + hot liquid
		Fires.create(tile)
		if Mathf.chance(0.006 * amount) then
			bullets().fireball:createNet(Team.derelict, x, y, Mathf.random(360), -1, 1, 1)
		end
	elseif dest.temperature > f32(0.7) and liquid.temperature < f32(0.55) then --cold liquid poured onto hot Puddle
		if Mathf.chance(f32(0.5 * amount)) then
			Fx.steam:at(x, y)
		end
		return f32(-f32(0.1) * amount)
	elseif liquid.temperature > f32(0.7) and dest.temperature < f32(0.55) then --hot liquid poured onto cold Puddle
		if Mathf.chance(f32(f32(0.8) * amount)) then
			Fx.steam:at(x, y)
		end
		return f32(-f32(0.7) * amount)
	end
	return dest:react(liquid, amount, tile, x, y)
end

-- Returns the Puddle on the specified tile. May return nil.
function Puddles.get(tile: any?): any?
	return if tile == nil then nil else vars().world.tiles:getPuddle(tile:array())
end

function Puddles.deposit(tile: any?, a: any, b: any, c: number?, d: boolean?, cap: boolean?)
	if c == nil then
		-- Deposits a Puddle at a tile.
		Puddles.deposit(tile, tile, a, b, true)
		return
	end
	local source, liquid, amount, initial = a, b, c, d ~= false
	if tile == nil then
		return
	end

	local ax = f32(f32(tile:worldx() + source:worldx()) / 2)
	local ay = f32(f32(tile:worldy() + source:worldy()) / 2)

	if liquid:willBoil() then
		if Mathf.chanceDelta(f32(0.16)) then
			liquid.vaporEffect:at(ax, ay, liquid.gasColor)
		end
		return
	end

	local Vars = vars()
	if Vars.state.rules:hasEnv(Env.space) then
		if Mathf.chanceDelta(f32(0.11)) and tile ~= source then
			bullets().spaceLiquid:create(
				nil,
				source:team(),
				ax,
				ay,
				f32(source:angleTo(tile) + Mathf.range(50)),
				-1,
				Mathf.random(0, f32(0.2)),
				Mathf.random(f32(0.6), 1),
				liquid
			)
		end
		return
	end

	local floor = tile:floor()
	if floor.isLiquid and floor.liquidDrop ~= nil and not canStayOn(liquid, floor.liquidDrop) then
		reactPuddle(floor.liquidDrop, liquid, amount, tile, ax, ay)

		local p = Puddles.get(tile)

		if initial and p ~= nil and p.lastRipple <= f32(Time.time - 40) then
			Fx.ripple:at(ax, ay, 1, tile:floor().liquidDrop.color)
			p.lastRipple = Time.time
		end
		return
	end

	if floor.solid then
		return
	end

	local p = Puddles.get(tile)
	if p == nil or p.liquid == nil then
		if not Vars.net:client() then
			--do not create puddles clientside as that destroys syncing
			local puddle = puddleClass().create()
			puddle.tile = tile
			puddle.liquid = liquid
			puddle.amount = Num.min(amount, maxLiquid)
			puddle:set(ax, ay)
			Puddles.register(puddle)
			puddle:add()
		end
	elseif p.liquid == liquid then
		p.accepting = Num.max(amount, p.accepting)

		if initial and p.lastRipple <= f32(Time.time - 40) and p.amount >= f32(maxLiquid / 2) then
			Fx.ripple:at(ax, ay, 1, p.liquid.color)
			p.lastRipple = Time.time
		end
	else
		local added = reactPuddle(
			p.liquid,
			liquid,
			amount,
			p.tile,
			f32(f32(p.x + source:worldx()) / 2),
			f32(f32(p.y + source:worldy()) / 2)
		)

		if cap then
			added = Mathf.clamp(f32(maxLiquid - p.amount), 0, added)
		end

		p.amount = f32(p.amount + added)
	end
end

function Puddles.hasLiquid(tile: any?, liquid: any): boolean
	if tile == nil then
		return false
	end
	local p = Puddles.get(tile)
	return p ~= nil and p.liquid == liquid and p.amount >= 0.5
end

function Puddles.remove(tile: any?)
	if tile == nil then
		return
	end

	vars().world.tiles:setPuddle(tile:array(), nil)
end

function Puddles.register(puddle: any)
	vars().world.tiles:setPuddle(puddle.tile:array(), puddle)
end

return Puddles
