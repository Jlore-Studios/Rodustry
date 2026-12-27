--!strict
-- Rodustry: original file (GPL-3.0).
-- The screens of the interface that tools/sight looks at, by lists, and what changes behind them.
--
--   behind.LISTS.game(it)      the screens of a list, once it is as they need it
--   behind.stir(round)         changes the world behind them, but for the clock
--   behind.leave(it, screen)   closes one
local every = require("../../tests/roblox/everyscreen")
local screens = require("../../tests/roblox/screens")

local Core = require("../../src/core/arc/Core") :: any
local Obj = require("../../src/core/java/Obj") :: any
local Rand = require("../../src/core/arc/math/Rand") :: any
local SectorInfo = require("../../src/core/game/SectorInfo") :: any
local ScrollPane = require("../../src/core/arc/scene/ui/ScrollPane") :: any
local Slider = require("../../src/core/arc/scene/ui/Slider") :: any
local StatusEffects = require("../../src/core/content/StatusEffects") :: any
local TextField = require("../../src/core/arc/scene/ui/TextField") :: any
local Tooltip = require("../../src/core/arc/scene/ui/Tooltip") :: any
local UnitTypes = require("../../src/core/content/UnitTypes") :: any
local Vars = require("../../src/core/Vars") :: any

local behind = {}

local rand = Rand.new(1)
local function int(from: number, to: number): number
	return rand:randomInt(from, to)
end

-- What can change behind a screen while a player looks at it.
function behind.stir(round: number)
	if not Vars.state:isGame() then
		return
	end
	local state, player = Vars.state, Vars.player
	local team, world = player.team, Vars.world
	local core = team:core()
	if core ~= nil then
		for _, name in { "copper", "lead", "graphite", "titanium", "silicon" } do
			core.items:set(Vars.content:item(name), int(0, core.storageCapacity))
		end
		core.health = core.maxHealth * int(1, 10) / 10
	end
	state.wave += 1
	state.wavetime = int(60, 9000)
	state.enemies = int(0, 40)
	local unit = player.unit
	if unit ~= nil and not player:dead() then
		unit.health = unit.maxHealth * int(1, 10) / 10
		unit:addItem(Vars.content:item(if round % 2 == 0 then "copper" else "lead"), int(1, 9))
	end
	for _ = 1, 3 do
		local kind = ({ UnitTypes.dagger, UnitTypes.flare, UnitTypes.mono })[int(1, 3)]
		kind:spawn(
			-- Others would end the player's unit, and the game.
			team,
			int(10, world:width() - 10) * 8,
			int(10, world:height() - 10) * 8
		)
	end
	local tile = world:tile(int(5, world:width() - 6), int(5, world:height() - 6))
	if tile.build == nil and not tile.floorField.isDeep then
		tile:setBlock(Vars.content:block("scrap-wall"), team, 0)
	end
	Vars.ui.chatfrag:addMessage(`line {round}`)
end

-- What one who has a base sees of a campaign: the planets, a sector of theirs, what it has, and one to send a core to.
local function campaign(it: any): { every.Screen }
	Core.settings:put("campaignselect", true)
	local zero, forest = Vars.content:sector("groundZero").sector, Vars.content:sector("frozenForest").sector
	Vars.control:playSector(zero)
	for _ = 1, 200 do
		it.settle()
		if Vars.state:isGame() and not Vars.player:dead() and screens.top() == Core.scene.root then
			break
		end
	end
	assert(Vars.state:isGame(), "no game")
	for _, item in Vars.content:items() do
		for _, stats in { zero.info.production, zero.info.export, zero.info.imports } do
			local stat = SectorInfo.ExportStat.new()
			stat.mean = 3.5
			stats:put(item, stat)
		end
		zero.info.resources:add(item)
		Vars.player.team:core().items:set(item, 4000)
	end
	zero.info.destination = forest
	forest.preset:quietUnlock()
	local function planet(name: string, sector: any?, ...: string): every.Screen
		local words = { ... }
		return {
			name = `campaign: {name}`,
			open = function()
				if sector == forest then
					Vars.state.rules.waves, zero.info.waves = false, false
				end
				Vars.ui.planet:show()
				it.settle()
				if sector ~= nil then
					Vars.ui.planet:lookAt(sector)
					Vars.ui.planet:selectSector(sector)
					it.settle()
				end
				for _, word in words do
					it.press(assert(screens.find(word), `no button {word}`))
					it.settle()
				end
			end,
		}
	end
	return {
		planet("the planets"),
		planet("a sector", zero),
		planet("its stats", zero, "Stats"),
		planet("another sector", forest),
		planet("a launch", forest, "Launch"),
	}
end

-- All of a kind under an element, in the order they lie.
local function under(root: any, kind: any): { any }
	local out = {}
	local function walk(element: any)
		if Obj.instanceOf(element, kind) then
			table.insert(out, element)
		end
		if element.getChildren ~= nil then
			for _, child in element:getChildren() do
				walk(child)
			end
		end
	end
	walk(root)
	return out
end

-- What comes and goes by itself or under a hand, which no dialog of everyscreen's has: words over the game, a boss, lists that are rolled,
-- sliders that are dragged, a text with a part of it chosen, and what a block's button says under the mouse.
local function hands(it: any): { every.Screen }
	local ui = Vars.ui
	local out: { every.Screen } = {}
	local function add(name: string, open: () -> (), close: (() -> ())?)
		table.insert(out, { name = name, open = open, close = close or function() end } :: any)
	end
	add("a toast", function()
		ui.hudfrag:showToast("Something was found")
	end)
	add("something unlocked", function()
		ui.hudfrag:showUnlock(Vars.content:block("lancer"))
		ui.hudfrag:showUnlock(Vars.content:unit("mace"))
	end)
	add("words in the middle", function()
		ui:announce("[accent]A word[] in the middle", 1)
	end)
	add("words that fade", function()
		ui:showInfoFade("Gone in a moment", 1)
	end)
	add("words that stay a while", function()
		ui:showInfoToast("A toast of a server's", 1)
	end)
	add("words of a server's", function()
		ui.hudfrag:setHudText("[scarlet]Red[] and\n[#88ff88]green")
		ui.hudfrag:toggleHudText(true)
	end, function()
		ui.hudfrag:toggleHudText(false)
	end)
	local boss: any
	add("a boss", function()
		local spot = Vars.player.unit
		boss = UnitTypes.scepter:spawn(Vars.state.rules.waveTeam, spot.x + 80, spot.y + 80)
		boss:apply(StatusEffects.boss)
		boss.shield, boss.health = 900, boss.maxHealth * 0.6
	end, function()
		boss:remove()
	end)
	local tip: any
	add("what a button says", function()
		-- The first in the scene that says something, wherever it is.
		local function find(element: any): any
			for _, one in element:getListeners() do
				if Obj.instanceOf(one, Tooltip) then
					tip = one
					return element
				end
			end
			if element.getChildren ~= nil and element.visibleField ~= false then
				for _, child in element:getChildren() do
					local found = find(child)
					if found ~= nil then
						return found
					end
				end
			end
			return nil
		end
		local element = assert(find(Core.scene.root), "no tooltip")
		tip:show(element, 5, 5)
	end, function()
		tip:hide()
	end)
	local function rolled(name: string, dialog: any, far: number)
		add(`{name}, rolled to {far * 100}`, function()
			dialog:show()
			it.settle()
			for _, pane in under(dialog, ScrollPane) do
				pane:setScrollY(pane:getMaxY() * far)
				pane:setScrollX(pane:getMaxX() * far)
			end
		end, function()
			dialog:hide()
		end)
	end
	for _, far in { 0.37, 1 } do
		rolled("the database", ui.database, far)
		rolled("the controls", ui.controls, far)
		rolled("the schematics", ui.schematics, far)
	end
	add("sliders dragged", function()
		ui.settings:show()
		it.settle()
		it.press(assert(screens.find("Sound"), "no sound"))
		it.settle()
		for i, slider in under(ui.settings, Slider) do
			slider:setValue(slider:getMinValue() + (slider:getMaxValue() - slider:getMinValue()) * (i * 0.29 % 1))
		end
	end, function()
		ui.settings:hide()
	end)
	if Vars.mobile then
		-- A phone writes in a box of Roblox's own.
		return out
	end
	add("a text that is chosen", function()
		ui:showTextInput("A title", "What to write", 60, "some words to choose from", function() end)
		it.settle()
		local field = under(screens.top(), TextField)[1]
		Core.scene:setKeyboardFocus(field)
		field:setSelection(5, 13)
	end, function()
		screens.top():hide()
	end)
	return out
end

behind.LISTS = {
	menu = function()
		return every.MENU
	end,
	full = function(it)
		every.fill(it)
		return every.FULL
	end,
	game = function(it)
		every.play(it)
		return every.GAME
	end,
	categories = function(it)
		every.play(it)
		return every.CATEGORIES
	end,
	players = function(it)
		every.play(it)
		return every.PLAYERS
	end,
	blocks = function(it)
		every.play(it)
		return every.blocks(it)
	end,
	hints = function(it)
		every.play(it)
		return every.hints()
	end,
	campaign = campaign,
	hands = function(it)
		every.play(it)
		return hands(it)
	end,
	editor = function(it)
		every.edit(it)
		return every.EDITOR
	end,
} :: { [string]: (it: any) -> { every.Screen } }

function behind.leave(it: any, screen: any)
	if screen.close ~= nil then
		screen.close(it)
		it.settle()
		return
	end
	for _ = 1, 5 do
		local top = screens.top()
		if top == (if screen.base ~= nil then screen.base() else Core.scene.root) then
			return
		end
		top:hide()
		it.settle()
	end
end

return behind
