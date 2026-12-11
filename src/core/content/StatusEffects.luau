--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/content/StatusEffects.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: the effects' values are data, and the reactions with tarred error at Effect.

-- The base game's status effects. Upstream's load() constructs each with its values in code. Here load() has
-- ContentData build them from the content dump (./data/status.luau), which sets these fields, upstream's names
-- (StatusEffects.none), as it goes; each is nil until load() runs. ContentData.finish sets their values once every
-- type is loaded.
--
-- The init blocks upstream's anonymous classes give some of them (their opposites and affinities, set up at init) are
-- code, so load() gives each its block once ContentData has made it; finish keeps a block the port already set. A
-- TransitionHandler's third parameter, Java's time, is duration here.
--
-- Partial (port/status.json): the burning and melting reactions with tarred deal their damage, then error "not yet
-- ported" where they would show Fx.burning (Effect).
local ContentData = require("./ContentData")
local EventType = require("../game/EventType")
local Events = require("../arc/Events")
local Fx = require("./Fx")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Vars = require("../Vars")

local f32 = Num.f32

local StatusEffects: { [string]: any } = {}

local function notPorted(what: string): never
	error(`StatusEffects: not yet ported ({what})`, 3)
end

-- effect.at(x, y): Fx's effects are stand-ins until Effect is ported.
local function effectAt(_effect: any, _x: number, _y: number)
	notPorted("Effect")
end

function StatusEffects.load()
	ContentData.load("status", "StatusEffects", StatusEffects)

	local burning = StatusEffects.burning
	burning:init(function()
		burning:opposite({ StatusEffects.wet, StatusEffects.freezing })
		burning:affinity(StatusEffects.tarred, function(unit: any, result: any, duration: number)
			unit:damagePierce(burning.transitionDamage)
			effectAt(
				Fx.burning,
				f32(unit.x + Mathf.range(f32(unit:bounds() / 2))),
				f32(unit.y + Mathf.range(f32(unit:bounds() / 2)))
			)
			result:set(StatusEffects.burning, Num.min(f32(duration + result.time), 300))
		end)
	end)

	local freezing = StatusEffects.freezing
	freezing:init(function()
		freezing:opposite({ StatusEffects.melting, StatusEffects.burning })

		freezing:affinity(StatusEffects.blasted, function(unit: any, _result: any, _duration: number)
			unit:damagePierce(freezing.transitionDamage)
			if unit.team == Vars.state.rules.waveTeam then
				Events.fire(EventType.Trigger.blastFreeze)
			end
		end)
	end)

	local slow = StatusEffects.slow
	slow:init(function()
		slow:opposite({ StatusEffects.fast })
	end)

	local fast = StatusEffects.fast
	fast:init(function()
		fast:opposite({ StatusEffects.slow })
	end)

	local wet = StatusEffects.wet
	wet:init(function()
		wet:affinity(StatusEffects.shocked, function(unit: any, _result: any, _duration: number)
			unit:damage(wet.transitionDamage)

			if unit.team == Vars.state.rules.waveTeam then
				Events.fire(EventType.Trigger.shock)
			end
		end)
		wet:opposite({ StatusEffects.burning, StatusEffects.melting })
	end)

	local melting = StatusEffects.melting
	melting:init(function()
		melting:opposite({ StatusEffects.wet, StatusEffects.freezing })
		melting:affinity(StatusEffects.tarred, function(unit: any, result: any, duration: number)
			unit:damagePierce(8)
			effectAt(
				Fx.burning,
				f32(unit.x + Mathf.range(f32(unit:bounds() / 2))),
				f32(unit.y + Mathf.range(f32(unit:bounds() / 2)))
			)
			result:set(StatusEffects.melting, Num.min(f32(duration + result.time), 200))
		end)
	end)

	local tarred = StatusEffects.tarred
	tarred:init(function()
		tarred:affinity(StatusEffects.melting, function(_unit: any, result: any, duration: number)
			result:set(StatusEffects.melting, f32(result.time + duration))
		end)
		tarred:affinity(StatusEffects.burning, function(_unit: any, result: any, duration: number)
			result:set(StatusEffects.burning, f32(result.time + duration))
		end)
	end)
end

return StatusEffects
