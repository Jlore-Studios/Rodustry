--!strict
-- Rodustry: original file (GPL-3.0).
-- What stands at the bottom of the screen in the middle (roblox/client/Foot): the box after a captured sector, the hints for building
-- and a schematic's controls, each at the very bottom alone, and never one on another, on the blocks to build or on the chat.

local assert = require("../assert")
local BuildPlan = require("../../src/core/entities/units/BuildPlan") :: any
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local Events = require("../../src/core/arc/Events")
local EventType = require("../../src/core/game/EventType") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local GameState = require("../../src/core/core/GameState") :: any
local keep = require("../keep")
local NextSector = require("../../src/view/NextSector")
local OwnedCampaign = require("../../src/core/net/OwnedCampaign") :: any
local players = require("./players")
local roblox: any = require("@lune/roblox")
local screens = require("./screens")
local Vars = require("../../src/core/Vars") :: any

type Shown = clients.Shown

local tests = {}

local function apart(a: any, b: any): boolean
	return a.left >= b.right - 0.5 or a.right <= b.left + 0.5 or a.bottom >= b.top - 0.5 or a.top <= b.bottom + 0.5
end

local function game(phone: boolean, width: number, height: number, test: (shown: Shown) -> ()): () -> ()
	return clients.playing(phone, function(shown: Shown)
		local player = shown.player
		player.camera.ViewportSize = roblox.Vector2.new(width, height)
		player.edges, player.bars, player.free = { 0, 0, 0, 0 }, { 0, 58, 0, 0 }, { 164, 0 }
		shown.load()
		Vars.state.rules.canGameOver = false
		Vars.ui.hudfrag.shownField = true
		Vars.state:set(GameState.State.playing)
		-- Who builds has a unit.
		local unit = Vars.content:unit("alpha"):create(Vars.player.team)
		unit:set(100, 100)
		unit:add()
		Vars.player:setUnit(unit)
		shown.frame(60)
		local asked = OwnedCampaign.ask
		local sector = Vars.content:sector("groundZero").sector
		local ok, err = pcall(test, shown)
		-- It would think that its box is there still.
		local away = Vars.ui.hudGroup:find("put away")
		if away ~= nil then
			away:fireClick()
		end
		OwnedCampaign.ask = asked
		sector.isCaptured = nil
		if not ok then
			error(err, 0)
		end
	end, function(player: players.Player)
		screens.letters(player)
	end)
end

-- Each of the three, as the game has them: from there on until it is taken away.
local function hints(on: boolean)
	local input = Vars.control.input
	input.isBuilding = false
	input.showHint = function(): boolean
		return on
	end
end

local function captured()
	local sector = Vars.content:sector("groundZero").sector
	sector.isCaptured = function(): boolean
		return true
	end
	Vars.state.rules.sector = sector
	OwnedCampaign.ask = function() end
	Events.fire(EventType.SectorCaptureEvent.new(sector, true))
end

local function schematic(on: boolean)
	local input = Vars.control.input
	input.selectPlans:clear()
	input.lastSchematic = nil
	if on then
		input.lastSchematic = {}
		input.selectPlans:add(BuildPlan.new(1, 1, 0, Vars.content:block("conveyor")))
	end
end

local function sectorBox(): any
	return screens.boxOf(Vars.ui.hudGroup:find(NextSector.NAME):getChildren():first())
end

-- The input's own: the hints are its first, the controls its second.
local function inputBox(index: number): any
	local all = Vars.control.input.uiGroup:getChildren():get(index)
	assert.truthy(all.visibleField, `{index} is there`)
	return screens.boxOf(all:getChildren():first())
end

-- Everything of them is on the screen, and off each other and what else is there.
local function clear(name: string, boxes: { any })
	local fragment = Vars.ui.hudfrag.blockfrag
	local all = table.clone(boxes)
	table.insert(all, screens.boxOf(fragment.mainStack))
	if fragment.topTable.visibleField then
		table.insert(all, screens.boxOf(fragment.topTable))
	end
	for i, one in boxes do
		assert.truthy(one.right - one.left > 50 and one.top - one.bottom > 15, `{name}: {i} has something in it`)
		assert.truthy(
			one.left >= 0 and one.right <= Core.scene:getWidth() and one.bottom >= 0,
			`{name}: {i} is on the screen`
		)
		for j = i + 1, #all do
			assert.truthy(apart(one, all[j]), `{name}: {i} and {j}`)
		end
	end
end

for name, size in { window = { 1280, 720 }, studio = { 1140, 520 }, low = { 911, 416 } } do
	tests[`nothing at the bottom lies on anything: {name}`] = game(false, size[1], size[2], function(shown: Shown)
		local middle = size[1] / 2
		-- One alone is where upstream has it.
		hints(true)
		shown.frame(60)
		local alone = inputBox(0)
		clear("the hints", { alone })
		assert.truthy(
			alone.bottom < 15 and math.abs((alone.left + alone.right) / 2 - middle) < 2,
			"at the bottom in the middle"
		)

		captured()
		shown.frame(5)
		local both = { sectorBox(), inputBox(0) }
		clear("and the sector", both)
		assert.truthy(
			both[1].bottom < 15 and math.abs((both[1].left + both[1].right) / 2 - middle) < 2,
			"the box is the lowest"
		)
		-- The player's unit is in the middle of the screen.
		local unit = { left = middle - 15, right = middle + 15, bottom = size[2] / 2 - 15, top = size[2] / 2 + 15 }
		for _, one in both do
			assert.truthy(apart(one, unit), "the unit is seen")
		end

		-- The controls come while the hints fade, and stay where they are when those are gone.
		hints(false)
		schematic(true)
		shown.frame(5)
		clear("and a schematic", { sectorBox(), inputBox(1), inputBox(0) })
		local controls = inputBox(1)
		shown.frame(120)
		assert.equal(Vars.control.input.uiGroup:getChildren():get(0).visibleField, false)
		assert.equal(inputBox(1), controls)

		-- Once the box is put away they are at the bottom again.
		schematic(false)
		hints(true)
		Vars.ui.hudGroup:find("put away"):fireClick()
		shown.frame(60)
		assert.equal(inputBox(0), alone)
	end)
end

for name, size in { phone = { 844, 390 }, small = { 720, 360 }, upright = { 390, 844 }, short = { 360, 640 } } do
	tests[`on a phone the box after a sector is beside the blocks or over them: {name}`] = game(
		true,
		size[1],
		size[2],
		function(shown: Shown)
			captured()
			shown.frame(10)
			clear("the box", { sectorBox() })
			-- The blocks are higher while they say what one costs.
			Vars.control.input.block = Vars.content:block("ripple")
			shown.frame(30)
			assert.truthy(Vars.ui.hudfrag.blockfrag.topTable.visibleField)
			clear("a block is chosen", { sectorBox() })
			Vars.control.input.block = nil
		end
	)
end

tests["what stands at the bottom is over the chat's lines while they are read"] = game(
	false,
	1280,
	720,
	function(shown: Shown)
		local chat = Vars.ui.chatfrag
		-- It is there on a server only.
		local net = Vars.net
		net.active = function(): boolean
			return true
		end
		hints(true)
		shown.frame(60)
		local before = inputBox(0)
		chat:addMessage("one")
		chat:addMessage("two")
		shown.frame(30)
		local over = inputBox(0)
		local lines = chat.offsety + chat.chatspace + 2 * chat.textspacing + chat.lines[0].height + chat.lines[1].height
		assert.truthy(over.bottom >= lines, "over both lines")
		chat:clearMessages()
		shown.frame(30)
		assert.equal(inputBox(0), before)
		-- One that isn't shown takes no room, whatever it said last.
		chat:addMessage("one")
		shown.frame(30)
		assert.truthy(inputBox(0).bottom > before.bottom)
		net.active = nil
		shown.frame(30)
		assert.equal(inputBox(0), before)
	end
)

return keep({ Core, Vars, FileSystem }, tests)
