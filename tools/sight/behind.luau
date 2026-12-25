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
local Rand = require("../../src/core/arc/math/Rand") :: any
local SectorInfo = require("../../src/core/game/SectorInfo") :: any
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
