--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/PlayerComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the entities' names, listed below.

-- A player: the unit they control, their team, what they aim at and type, and their connection when they have one.
--
-- Names (docs/ENTITY_COMPONENTS.md): `unit` and `team` are the fields, so unit() is dropped, unit(Unit) is setUnit and
-- team(Team) is setTeam. dead() has no field, and stays a method.
--   - kick(reason, duration?) takes a KickReason or a string, as NetConnection.kick does.
--   - sendMessage(text, from?, unformatted?). sendUnformatted(unformatted) and sendUnformatted(from, unformatted).
--   - lastPreviewPlanTimestamp is a long of milliseconds, one number here.
--   - NetServer.chatFormatter is a function.
--   - UnitController's afterRead(Unit) is empty, and so is EntityComp's afterRead(): one method.
local Align = require("../../arc/util/Align")
local BlockUnitComp = require("./BlockUnitComp")
local Call: any = require("../../gen/Call")
local Color = require("../../arc/graphics/Color")
local CommandAI = require("../../ai/types/CommandAI")
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawComp = require("./DrawComp")
local Drawf = require("../../graphics/Drawf")
local EntityComp = require("./EntityComp")
local EntityProcess = require("../EntityProcess")
local EventType = require("../../game/EventType")
local Events = require("../../arc/Events")
local Fill = require("../../arc/graphics/g2d/Fill")
local Fonts = require("../../ui/Fonts")
local GlyphLayout = require("../../arc/graphics/g2d/GlyphLayout")
local Icon = require("../../gen/Icon")
local Interp = require("../../arc/math/Interp")
local Layer = require("../../graphics/Layer")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Pools = require("../../arc/util/pooling/Pools")
local Ratekeeper = require("../../arc/util/Ratekeeper")
local Seq = require("../../arc/struct/Seq")
local Strings = require("../../arc/util/Strings")
local Structs = require("../../arc/util/Structs")
local Scl = require("../../arc/scene/ui/layout/Scl")
local SyncComp = require("./SyncComp")
local Team = require("../../game/Team")
local Time = require("../../arc/util/Time")
local TimerComp = require("./TimerComp")
local Tmp = require("../../arc/util/Tmp")
local UnitController = require("../units/UnitController")
local UnitTypes = require("../../content/UnitTypes")
local lazy = require("../../java/lazy")

local f32 = Num.f32

local vars = lazy(function(): any
	return (require :: any)("../../Vars")
end)

local PlayerComp = {}

PlayerComp.deathDelay = 60
PlayerComp.pingDuration = 20 * 60

export type Fields = {
	team: any,
	typing: boolean,
	shooting: boolean,
	boosting: boolean,
	selectedRotation: number,
	mouseX: number,
	mouseY: number,
	admin: boolean,
	name: string,
	locale: string,
	deathTimer: number,
	lastText: string,
	textFadeTime: number,
	pingX: number,
	pingY: number,
	pingTime: number,
	wrongReadUnits: number,
	lastPreviewPlanGroup: number,
	lastPreviewPlanGroupServer: number,
	lastPreviewPlanTimestamp: number,
	receivingNewPlanGroup: boolean,
	previewPlansDirty: boolean,
}

PlayerComp.fields = {
	team = Team.sharded,
	typing = false,
	shooting = false,
	boosting = false,
	selectedRotation = 0,
	mouseX = 0,
	mouseY = 0,
	admin = false,
	name = "frog",
	locale = "en",
	deathTimer = 0,
	lastText = "",
	textFadeTime = 0,
	pingX = 0,
	pingY = 0,
	pingTime = 0,
	wrongReadUnits = 0,
	lastPreviewPlanGroup = -1,
	lastPreviewPlanGroupServer = -1,
	lastPreviewPlanTimestamp = 0,
	receivingNewPlanGroup = false,
	previewPlansDirty = false,
} :: Fields

PlayerComp.component = {
	name = "PlayerComp",
	depends = { EntityComp, SyncComp, TimerComp, DrawComp } :: { any },
	base = true,
	nulls = {
		"unit",
		"con",
		"selectedBlock",
		-- command the unit had before it was controlled.
		"lastCommand",
		"pingText",
		"lastReadUnit",
		"justSwitchFrom",
		"justSwitchTo",
		"previewPlanTree",
		"planEachable",
	},
	fresh = {
		{ name = "color", make = Color.new :: any },
		{ name = "itemDepositRate", make = Ratekeeper.new :: any },
		{
			name = "previewPlansCurrent",
			make = function(): any
				return Seq.new()
			end,
		},
		{
			name = "previewPlansAssembling",
			make = function(): any
				return Seq.new()
			end,
		},
	},
	syncLocal = {
		typing = true,
		shooting = true,
		boosting = true,
		selectedBlock = true,
		selectedRotation = true,
		mouseX = true,
		mouseY = true,
	},
	noSync = { lastCommand = true },
	replace = { clipSize = true },
}

PlayerComp.hit = UnitController.hit
PlayerComp.updateUnit = UnitController.updateUnit
PlayerComp.removed = UnitController.removed

-- Float.MAX_VALUE
local FLOAT_MAX = 3.4028234663852886e38

-- ms needed after first plan is received to "commit" the plans.
local TIME_TO_COMMIT = 100

function PlayerComp.getPreviewPlans(entity: any): any
	if Time.timeSinceMillis(entity.lastPreviewPlanTimestamp) >= TIME_TO_COMMIT and entity.receivingNewPlanGroup then
		entity.receivingNewPlanGroup = false
		entity.previewPlansDirty = true
		entity.previewPlansCurrent:set(entity.previewPlansAssembling)
		entity.previewPlansAssembling:clear()
	end

	return entity.previewPlansCurrent
end

function PlayerComp.handlePreviewPlans(entity: any, groupId: number, plans: any?)
	if groupId > entity.lastPreviewPlanGroup then --new group received, prepare to add plans for this group
		entity.previewPlansAssembling:clear()
		entity.lastPreviewPlanGroup = groupId
		entity.receivingNewPlanGroup = true
		entity.lastPreviewPlanTimestamp = Time.millis()
	elseif groupId < entity.lastPreviewPlanGroup then --packet is outdated, likely sent out of order
		return
	elseif not entity.receivingNewPlanGroup then --the window has closed, no more plans will be received
		return
	end

	if plans == nil then
		return
	end

	local added = math.min(plans.size, vars().maxPlayerPreviewPlans - entity.previewPlansAssembling.size)
	if added > 0 then
		entity.previewPlansAssembling:addAll(plans, 0, added)
	end
end

function PlayerComp.isBuilder(entity: any): boolean
	return entity.unit ~= nil and entity.unit:canBuild()
end

function PlayerComp.closestCore(entity: any): any?
	return vars().state.teams:closestCore(entity.x, entity.y, entity.team)
end

function PlayerComp.core(entity: any): any?
	return entity.team:core()
end

-- @return largest/closest core, with the largest cores getting priority
function PlayerComp.bestCore(entity: any): any?
	local cores = entity.team:cores()
	--if someone screws up the map and adds an invalid core, prioritize the core that's supported
	--if there's only one core, there are no other options
	return cores:min(
		function(b: any): boolean
			return cores.size == 1 or b.block.unitType:supportsEnv(vars().state.rules.env)
		end,
		Structs.comps(
			Structs.comparingInt(function(c: any): number
				return -c.block.size
			end),
			Structs.comparingFloat(function(c: any): number
				return c:dst2(entity.x, entity.y)
			end)
		)
	)
end

function PlayerComp.icon(entity: any): any
	--display default icon for dead players
	if entity:dead() then
		if entity:core() == nil then
			return (UnitTypes :: any).alpha.uiIcon
		end
		local bestCore = entity:bestCore()
		if bestCore == nil then
			return (UnitTypes :: any).alpha.uiIcon
		end
		return bestCore.block.unitType.uiIcon
	end

	return entity.unit:icon()
end

function PlayerComp.displayAmmo(entity: any): boolean
	return EntityProcess.is(entity.unit, BlockUnitComp.component.name)
end

function PlayerComp.reset(entity: any)
	entity.team = vars().state.rules.defaultTeam
	entity.admin, entity.typing = false, false
	entity.textFadeTime = 0
	entity.x, entity.y = 0, 0
	entity.lastPreviewPlanTimestamp = 0
	entity.lastPreviewPlanGroup = -1
	entity.lastPreviewPlanGroupServer = -1
	entity.previewPlanTree = nil
	entity.planEachable = nil
	entity.previewPlansCurrent:clear()
	entity.previewPlansAssembling:clear()
	entity.receivingNewPlanGroup = false
	entity.previewPlansDirty = false
	if not entity:dead() then
		entity.unit:resetController()
		entity.unit = nil
	end
end

function PlayerComp.isValidController(entity: any): boolean
	return entity:isAdded()
end

function PlayerComp.isLogicControllable(_entity: any): boolean
	return false
end

function PlayerComp.clipSize(_entity: any): number
	return FLOAT_MAX
end

function PlayerComp.afterSync(entity: any)
	--fix rubberbanding:
	--when the player recs a unit that they JUST transitioned away from, use the new unit instead
	--reason: we know the server is lying here, essentially skip the unit snapshot because we know the client's
	--information is more recent
	if
		entity:isLocal()
		and entity.unit == entity.justSwitchFrom
		and entity.justSwitchFrom ~= nil
		and entity.justSwitchTo ~= nil
	then
		entity.unit = entity.justSwitchTo
		--if several snapshots have passed and this unit is still incorrect, something's wrong
		entity.wrongReadUnits += 1
		if entity.wrongReadUnits >= 2 then
			entity.justSwitchFrom = nil
			entity.wrongReadUnits = 0
		end
	else
		entity.justSwitchFrom = nil
		entity.justSwitchTo = nil
		entity.wrongReadUnits = 0
	end

	--simulate a unit change after sync
	local set = entity.unit
	entity.unit = entity.lastReadUnit
	entity:setUnit(set)
	entity.lastReadUnit = entity.unit
	local unit = entity.unit
	if unit ~= nil then
		unit:aim(entity.mouseX, entity.mouseY)
		--this is only necessary when the thing being controlled isn't synced
		unit:controlWeapons(entity.shooting, entity.shooting)
		--extra precaution, necessary for non-synced things
		unit:setController(entity)
	end
end

function PlayerComp.update(entity: any)
	if entity.unit ~= nil and not entity.unit:isValid() then
		entity:clearUnit()
	end

	if not entity:dead() then
		local unit = entity.unit
		entity:set(unit)
		unit:setTeam(entity.team)
		entity.deathTimer = 0

		--update some basic state to sync things
		if unit.type.canBoost then
			local shouldBoost = unit:onSolid() or entity.boosting or (unit:isFlying() and not unit:canLand())
			unit.elevation = Mathf.approachDelta(
				unit.elevation,
				if shouldBoost then 1 else 0,
				if shouldBoost then unit.type.riseSpeed else unit.type.descentSpeed
			)
		end
	else
		local core = entity:bestCore()
		if core ~= nil then
			--have a small delay before death to prevent the camera from jumping around too quickly
			--(this is not for balance, it just looks better this way)
			entity.deathTimer = f32(entity.deathTimer + Time.delta)
			if entity.deathTimer >= PlayerComp.deathDelay then
				--request spawn - this happens serverside only
				core:requestSpawn(entity)
				entity.deathTimer = 0
			end
		end
	end

	entity.textFadeTime = f32(entity.textFadeTime - f32(Time.delta / (60 * 5)))
end

function PlayerComp.checkSpawn(entity: any)
	local core = entity:bestCore()
	if core ~= nil then
		core:requestSpawn(entity)
	end
end

function PlayerComp.remove(entity: any)
	--clear unit upon removal
	if entity.unit ~= nil then
		entity:clearUnit()
	end

	entity.lastReadUnit = nil
	entity.justSwitchTo, entity.justSwitchFrom = nil, nil
end

function PlayerComp.setTeam(entity: any, team: any)
	entity.team = team
	if entity.unit ~= nil then
		entity.unit:setTeam(team)
	end
end

function PlayerComp.clearUnit(entity: any)
	entity:setUnit(nil)
end

function PlayerComp.setUnit(entity: any, unit: any?)
	--refuse to switch when the unit was just transitioned from
	if
		entity:isLocal()
		and unit == entity.justSwitchFrom
		and entity.justSwitchFrom ~= nil
		and entity.justSwitchTo ~= nil
	then
		return
	end

	local before = entity.unit
	if before == unit then
		return
	end

	--save last command this unit had
	if unit ~= nil and CommandAI.instanceOf(unit.controller) then
		entity.lastCommand = unit.controller.commandField
	end

	if before ~= nil then
		--un-control the old unit
		before:resetController()
		--restore last command issued before it was controlled
		if entity.lastCommand ~= nil and CommandAI.instanceOf(before.controller) then
			before.controller:command(entity.lastCommand)
		end
	end
	entity.unit = unit
	if unit ~= nil then
		unit:setTeam(entity.team)
		unit:setController(entity)

		--this player just became remote, snap the interpolation so it doesn't go wild
		if unit:isRemote() and not vars().net:client() then
			unit:snapInterpolation()
		end

		--reset selected block when switching units
		if not vars().headless and entity:isLocal() then
			vars().control.input.block = nil
		end
	end

	Events.fire(EventType.UnitChangeEvent.new(entity, unit))
end

function PlayerComp.dead(entity: any): boolean
	return entity.unit == nil or not entity.unit:isValid()
end

function PlayerComp.ip(entity: any): string
	return if entity.con == nil then "localhost" else entity.con.address
end

function PlayerComp.uuid(entity: any): string
	return if entity.con == nil then "[LOCAL]" else entity.con.uuid
end

function PlayerComp.usid(entity: any): string
	return if entity.con == nil then "[LOCAL]" else entity.con.usid
end

function PlayerComp.kick(entity: any, reason: any, duration: number?)
	entity.con:kick(reason, duration)
end

function PlayerComp.draw(entity: any)
	entity:drawPing()
	entity:drawName()
end

function PlayerComp.isPinging(entity: any): boolean
	return entity.pingTime > 0
end

function PlayerComp.drawPing(entity: any)
	local Vars = vars()
	if
		entity.pingTime <= 0
		or not Vars.renderer.showPings
		or entity.name == nil
		or (not Vars.state.rules.showOtherTeamPings and entity.team ~= Vars.player.team)
	then
		return
	end

	local alpha = Num.min(
		Interp.pow5Out(Mathf.clamp(Mathf.map(entity.pingTime, f32(1 / 20), 0, 1, 0))),
		Interp.pow5Out(Mathf.map(entity.pingTime, 1, f32(0.98), 0, 1))
	)

	Tmp.c1:set(entity.color):aFloat(alpha)

	entity.pingTime = f32(entity.pingTime - f32(Time.delta / PlayerComp.pingDuration))

	local s = f32(Scl.scl(4) / Vars.renderer:getDisplayScale())

	Draw.z(Layer.playerName)
	local z = Drawf.text()
	local hover = Mathf.absin(5, 1)
	local scaling = f32(1 + f32(Mathf.clamp(Interp.pow5In(Mathf.map(entity.pingTime, 1, f32(0.96), 1, 0))) * 3))

	local x, y = entity.pingX, entity.pingY
	local back = Tmp.c3:set(Color.darkGray):mul(entity.color):aFloat(Tmp.c1.a)
	Drawf.square(x, y, f32(f32(2 * scaling) * s), 45, Tmp.c1, back, s)
	Drawf.fillPoly(x, f32(f32(y + f32(9 * s)) + f32(hover * s)), 3, f32(3 * s), -90, Tmp.c1, Tmp.c3, s)

	if entity.pingText ~= nil then
		Drawf.text(entity.name, x, f32(y + f32(f32(20 + hover) * s)), Tmp.c1, f32(f32(0.7) * s))
		Drawf.text(entity.pingText, x, f32(y + f32(f32(16 + hover) * s)), Tmp.c2:set(1, 1, 1, Tmp.c1.a), s)
	else
		Drawf.text(entity.name, x, f32(y + f32(f32(16 + hover) * s)), Tmp.c1, s)
	end

	Draw.reset()
	Draw.z(z)
end

function PlayerComp.drawName(entity: any)
	--check clipping for name
	local unit = entity.unit
	if unit == nil or entity.name == nil then
		return
	end

	local clip = f32(unit.type.hitSize * 2)
	if
		not Core.camera
			:bounds(Tmp.r1)
			:overlaps(f32(entity.x - f32(clip / 2)), f32(entity.y - f32(clip / 2)), clip, clip)
	then
		return
	end

	if unit:inFogTo(vars().player.team) then
		return
	end

	Draw.z(Layer.playerName)
	local z = Drawf.text()

	local font = Fonts.outline
	local layout = Pools.obtain(GlyphLayout, GlyphLayout.new :: any)
	local nameHeight, textHeight = 11, 15
	local name, color = entity.name, entity.color

	local ints = font:usesIntegerPositions()
	font:setUseIntegerPositions(false)
	font:getData():setScale(f32(0.25 / Scl.scl(1)))
	layout:setText(font, name)

	if not entity:isLocal() then
		Draw.color(0, 0, 0, f32(0.3))
		Fill.rect(
			unit.x,
			f32(f32(unit.y + nameHeight) - f32(layout.height / 2)),
			f32(layout.width + 2),
			f32(layout.height + 3)
		)
		Draw.color()
		font:setColor(color)
		font:draw(name, unit.x, f32(unit.y + nameHeight), 0, Align.center, false)

		if entity.admin then
			local s = 3
			local x = f32(f32(f32(unit.x + f32(layout.width / 2)) + 2) + 1)
			local y = f32(unit.y + nameHeight)
			local icon = Icon.adminSmall:getRegion()
			Draw.color(f32(color.r * 0.5), f32(color.g * 0.5), f32(color.b * 0.5), 1)
			Draw.rect(icon, x, f32(y - 1.5), s, s)
			Draw.color(color)
			Draw.rect(icon, x, f32(y - 1), s, s)
		end
	end

	local lastText = entity.lastText
	local typing = entity.textFadeTime <= 0 or lastText == nil
	if Core.settings:getBool("playerchat") and (not typing or entity.typing) then
		local text = if typing then "[lightgray]" .. Strings.animated(Time.time, 4, 15, ".") else lastText
		local width = 100
		local alpha = if typing then 1 else f32(1 - Mathf.curve(f32(1 - entity.textFadeTime), f32(0.9)))
		font:setColor(1, 1, 1, alpha)

		layout:setText(font, text, Color.white, width, Align.bottom, true)

		Draw.color(0, 0, 0, f32(f32(0.3) * alpha))
		local top = f32(f32(unit.y + textHeight) + layout.height)
		Fill.rect(unit.x, f32(top - f32(layout.height / 2)), f32(layout.width + 2), f32(layout.height + 3))
		font:draw(text, f32(unit.x - width / 2), top, width, Align.center, true)
	end

	Draw.reset()
	Pools.free(layout)
	font:getData():setScale(1)
	font:setColor(Color.white)
	font:setUseIntegerPositions(ints)

	Draw.z(z)
end

-- @return name with a markup color prefix
function PlayerComp.coloredName(entity: any): string
	return `[#{string.upper(entity.color:toString())}]{entity.name or "null"}`
end

function PlayerComp.plainName(entity: any): string
	return Strings.stripColors(entity.name)
end

function PlayerComp.sendMessage(entity: any, text: string, from: any?, unformatted: string?)
	if entity:isLocal() then
		if vars().ui ~= nil then
			vars().ui.chatfrag:addMessage(text)
		end
	else
		Call.sendMessage(entity.con, text, unformatted, from)
	end
end

function PlayerComp.sendUnformatted(entity: any, ...: any)
	local from: any?, unformatted: string? = ...
	if select("#", ...) == 1 then
		from, unformatted = nil, from
	end
	entity:sendMessage(vars().netServer.chatFormatter(from, unformatted), from, unformatted)
end

function PlayerComp.getInfo(entity: any): any
	if entity:isLocal() then
		error("IllegalArgumentException: Local players cannot be traced and do not have info.", 0)
	end
	return vars().netServer.admins:getInfo(entity:uuid())
end

return PlayerComp
