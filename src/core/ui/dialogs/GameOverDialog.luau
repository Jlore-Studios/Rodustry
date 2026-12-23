--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/GameOverDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the campaign can be the player's own on a server (OwnedCampaign).

-- What a game that's over came to. show(winner) is Java's show(Team), and any other call of show is Dialog's.
local Actions = require("../../arc/scene/actions/Actions") :: any
local Align = require("../../arc/util/Align")
local BaseDialog = require("./BaseDialog")
local Class = require("../../java/Class")
local Core = require("../../arc/Core") :: any
local Difficulty = require("../../game/Difficulty") :: any
local EventType = require("../../game/EventType") :: any
local Events = require("../../arc/Events") :: any
local FLabel = require("../../arc/flabel/FLabel") :: any
local GameState = require("../../core/GameState")
local Icon = require("../../gen/Icon") :: any
local Interp = require("../../arc/math/Interp")
local KeyCode = require("../../arc/input/KeyCode")
local Label = require("../../arc/scene/ui/Label") :: any
local Mathf = require("../../arc/math/Mathf")
local Obj = require("../../java/Obj")
local Num = require("../../java/Num")
local OwnedCampaign = require("../../net/OwnedCampaign")
local Pal = require("../../graphics/Pal")
local Styles = require("../Styles") :: any
local Table = require("../../arc/scene/ui/layout/Table") :: any
local Tex = require("../../gen/Tex") :: any
local Team = require("../../game/Team") :: any
local Time = require("../../arc/util/Time")
local Vars = require("../../Vars") :: any

local f32 = Num.f32

local StatLabel: any = setmetatable({}, Table)
StatLabel.__index = StatLabel
StatLabel.__newindex = Table.__newindex

function StatLabel.new(stat: string, value: number, delay_: number): any
	local self: any = setmetatable({}, StatLabel)
	Table.construct(self)
	self.progress = 0

	self:setTransform(true)
	self:setClip(true)
	self:setBackground(Tex.whiteui)
	self:setColor(Pal.accent)
	self:margin(2)

	local statLabel = FLabel.new(stat)
	statLabel:setStyle(Styles.outlineLabel)
	statLabel:setWrap(true)
	statLabel:pause()

	local valueLabel = Label.new("", Styles.outlineLabel)
	valueLabel:setAlignment(Align.right)

	self:add(statLabel):left():growX():uniformX():padLeft(5)
	self:add(valueLabel):right():growX():uniformX():padRight(5)

	self:actions({
		Actions.scaleTo(0, 1),
		Actions.delay(delay_),
		Actions.parallel(
			Actions.scaleTo(1, 1, f32(0.3), Interp.pow3Out),
			Actions.color(Pal.darkestGray, f32(0.3), Interp.pow3Out),
			Actions.sequence(
				Actions.delay(f32(0.3)),
				Actions.run(function()
					valueLabel:update(function()
						self.progress = math.min(1, f32(self.progress + f32(Time.delta / 60)))
						local progress = self.progress
						local shown = Mathf.lerp(0, value, if value < 10 then progress else Interp.slowFast(progress))
						valueLabel:setText(tostring(Num.toInt(shown)))
					end)
					statLabel:resume()
				end)
			)
		),
	})
	return self
end

Class.define(StatLabel, {
	name = "mindustry.ui.dialogs.GameOverDialog$StatLabel",
	kind = "class",
	super = "arc.scene.ui.layout.Table",
	opaque = true,
})

local GameOverDialog: any = setmetatable({}, BaseDialog)
GameOverDialog.__index = GameOverDialog
GameOverDialog.__newindex = (BaseDialog :: any).__newindex

export type GameOverDialog = any

local function addStat(parent: any, stat: string, value: number, delay_: number)
	parent:add(StatLabel.new(stat, value, delay_)):top():pad(5):growX():height(50):row()
end

function GameOverDialog.new(): GameOverDialog
	local self: any = setmetatable({}, GameOverDialog)
	BaseDialog.construct(self, "@gameover")
	self.winner = nil
	self.hudShown = false
	self:setFillParent(true)

	self.titleTable:remove()

	self:shown(function()
		self.hudShown = Vars.ui.hudfrag.shownField
		Vars.ui.hudfrag.shownField = false
		self:rebuild()
	end)

	self:hidden(function()
		Vars.ui.hudfrag.shownField = self.hudShown
	end)

	Events.on(EventType.ResetEvent, function()
		self:hide()
	end)
	return self
end

function GameOverDialog.show(self: GameOverDialog, ...: any): any
	local winner = ...
	if select("#", ...) ~= 1 or (winner ~= nil and not Obj.instanceOf(winner, Team)) then
		return (BaseDialog :: any).show(self, ...)
	end
	self.winner = winner
	Vars.state.afterGameOver = true
	self:show()
	if winner == Vars.player.team then
		Events.fire(EventType.WinEvent.new())
	else
		Events.fire(EventType.LoseEvent.new())
	end
	return nil
end

-- Asks a player who lost a few times whether to change the difficulty.
local function guide(planet: any)
	local dialog = BaseDialog.new("@difficulty.guide.title")
	local function hide()
		dialog:hide()
	end
	dialog:setFillParent(false)
	dialog.cont
		:add("@difficulty.guide")
		:width(if Vars.mobile then 400 else 500)
		:wrap()
		:pad(10)
		:get()
		:setAlignment(Align.center, Align.center)
	dialog.buttons:defaults():size(200, 60):pad(2)
	dialog.buttons:button("@hide", Icon.cancel, hide)
	dialog.buttons:button("@difficulty.guide.confirm", Icon.book, function()
		dialog:hide()
		Vars.ui.campaignRules:showPlanet(planet)
	end)
	dialog:keyDown(KeyCode.escape, hide)
	dialog:keyDown(KeyCode.back, hide)
	dialog:show()
end

function GameOverDialog.rebuild(self: GameOverDialog)
	local state, control = Vars.state, Vars.control
	local buttons, cont, bundle = self.buttons, self.cont, Core.bundle
	buttons:clear()
	cont:clear()

	buttons:margin(10)

	cont:tableCons(function(t: any)
		if state.rules.pvp and self.winner ~= nil then
			t:add(bundle:format("gameover.pvp", { self.winner:coloredName() })):center():pad(6)
		else
			t
				:add(
					if state:isCampaign()
						then bundle:format("sector.lost", { state:getSector():name() })
						else "@gameover"
				)
				:center()
				:pad(6)
		end
		t:row()

		if control:isHighScore() then
			t:add("@highscore"):pad(6)
			t:row()
		end

		t:paneCons(function(p: any)
			p:margin(13)
			p:left():defaults():left()
			p:left():defaults():left()
			p:setBackground(Styles.black3)

			p:tableCons(function(stats: any)
				local all = state.stats
				if state.rules.waves then
					addStat(stats, bundle:get("stats.wave"), all.wavesLasted, 0)
				end
				addStat(stats, bundle:get("stats.unitsCreated"), all.unitsCreated, f32(0.05))
				addStat(stats, bundle:get("stats.enemiesDestroyed"), all.enemyUnitsDestroyed, f32(0.1))
				addStat(stats, bundle:get("stats.built"), all.buildingsBuilt, f32(0.15))
				addStat(stats, bundle:get("stats.destroyed"), all.buildingsDestroyed, f32(0.2))
				addStat(stats, bundle:get("stats.deconstructed"), all.buildingsDeconstructed, 0.25)
			end)
				:top()
				:grow()
				:row()

			if control.saves:getCurrent() ~= nil then
				p:tableCons(function(pt: any)
					pt:add(FLabel.new(bundle:get("stats.playtime"))):left():pad(5):growX()
					pt:add(FLabel.new("[accent]" .. control.saves:getCurrent():getPlayTime())):right():pad(5)
				end):growX()
			end
		end)
			:grow()
			:pad(12)
			:top()
	end)
		:center()
		:minWidth(370)
		:maxSize(600, 550)
		:grow()

	if state:isCampaign() and OwnedCampaign.isGuest() then
		cont:row()
		cont:add("@gameover.waiting"):padTop(20):row()
	end

	if state:isCampaign() then
		local prev = state:getSector()
		if OwnedCampaign.isGuest() then
			buttons
				:button("@gameover.disconnect", function()
					Vars.logic:reset()
					Vars.net:reset()
					self:hide()
					Vars.state:set(GameState.State.menu)
				end)
				:size(170, 60)
		else
			buttons
				:button("@continue", function()
					self:hide()
					Vars.ui.planet:show()

					if
						prev.planet.allowCampaignRules
						and prev.info.attempts >= 2
						and prev.planet.campaignRules.difficulty == Difficulty.normal
						and Core.settings:getBoolOnce("difficultyguide")
					then
						Time.runTask(10, function()
							guide(prev.planet)
						end)
					end
				end)
				:size(170, 60)
		end
	else
		buttons
			:button("@menu", function()
				self:hide()
				if not Vars.ui.paused:checkPlaytest() then
					Vars.logic:reset()
				end
			end)
			:size(140, 60)
	end
end

Class.define(GameOverDialog, {
	name = "mindustry.ui.dialogs.GameOverDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(GameOverDialog) :: any
