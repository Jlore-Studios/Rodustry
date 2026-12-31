--!strict
-- Rodustry: original file (GPL-3.0).
-- Lists that are scrolled (src/view/Slide): Roblox is told of one frame that moves, and what is seen, where the pointer hits and how a list glides on
-- after a finger is the same as with each of its sprites moved by itself, which is what upstream's sprite batch shows.
local Align = require("../../src/core/arc/util/Align") :: any
local assert = require("../assert")
local BaseDialog = require("../../src/core/ui/dialogs/BaseDialog") :: any
local Core = require("../../src/core/arc/Core") :: any
local CustomRulesDialog = require("../../src/core/ui/dialogs/CustomRulesDialog") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local Group = require("../../src/core/arc/scene/Group") :: any
local Icon = require("../../src/core/gen/Icon") :: any
local items = require("../../tools/sight/items")
local keep = require("../keep")
local Obj = require("../../src/core/java/Obj")
local Panes = require("../../src/view/Panes") :: any
local players = require("./players")
local Rules = require("../../src/core/game/Rules") :: any
local ScrollPane = require("../../src/core/arc/scene/ui/ScrollPane") :: any
local smallgame = require("./smallgame")
local Time = require("../../src/core/arc/util/Time") :: any
local Vars = require("../../src/core/Vars") :: any
local Vec2 = require("../../src/core/arc/math/geom/Vec2") :: any
local Window = require("../../tools/sight/window")

local SIZE = { width = 620, height = 680, edges = { 0, 0, 0, 0 }, fingers = false }
-- As SightInterface has it: a few pixels at the edge of what is turned.
local FEW = 6000
-- How many frames a list is scrolled for.
local FRAMES = 40

-- The list that has the most below what is seen of it, in what is open.
local function listOf(root: any): any
	local best: any, most = nil, 0
	local function look(element: any)
		if Obj.instanceOf(element, ScrollPane) and element:isScrollY() and element:getMaxY() > most then
			best, most = element, element:getMaxY()
		end
		if Obj.instanceOf(element, Group) then
			for _, child in element:getChildren() do
				look(child)
			end
		end
	end
	look(root)
	return best or error("nothing in it can be scrolled")
end

local function check(name: string, look: Window.Look)
	local seen = {}
	for _, patch in look.patches do
		if patch.pixels * patch.worst > FEW then
			table.insert(seen, patch)
		end
	end
	assert.truthy(#seen == 0, `{name}: {#seen} patches\n{items.text(seen, 3)}`)
end

type Told = { moved: number, most: number, made: number, frames: number, slid: number }

-- What Roblox is told of the interface's sprites in each frame.
local function listens(it: any): (run: () -> ()) -> Told
	local backend = it.shown.player.world.load("roblox/client/render/ScreenBackend")
	local move, create, slide = backend.move, backend.create, backend.slide
	local told: Told = { moved = 0, most = 0, made = 0, frames = 0, slid = 0 }
	local now = 0
	function backend.move(self: any, sprites: any, placements: any, count: number, ...: any)
		told.moved += count
		now += count
		return move(self, sprites, placements, count, ...)
	end
	function backend.create(self: any, ...: any): any
		told.made += 1
		now += 1
		return create(self, ...)
	end
	function backend.slide(self: any, x: number, y: number)
		if self.slidX ~= x or self.slidY ~= y then
			told.slid += 1
		end
		return slide(self, x, y)
	end
	return function(run: () -> ()): Told
		told.moved, told.most, told.made, told.frames, told.slid = 0, 0, 0, 0, 0
		local frame = it.shown.frame
		it.shown.frame = function(count: number, seconds: number?)
			for _ = 1, count do
				now = 0
				frame(1, seconds)
				told.frames += 1
				told.most = math.max(told.most, now)
			end
		end
		run()
		it.shown.frame = frame
		return table.clone(told)
	end
end

-- Turns the wheel over a list, a turn every five frames, as far as FRAMES go.
local function wheel(it: any, turns: number)
	for i = 1, FRAMES do
		if i % 5 == 1 then
			it.shown.player.uis.InputChanged:fire(players.event("MouseWheel", nil, 0, 0, turns), false)
		end
		it.shown.frame(1)
	end
end

local function point(it: any, x: number, y: number)
	it.shown.player.mouse = { X = x, Y = y }
	it.shown.player.uis.InputChanged:fire(players.event("MouseMovement"), false)
	it.shown.frame(1)
end

local rules: any
local LISTS: { { name: string, open: () -> any } } = {
	{
		name = "the custom rules",
		open = function(): any
			rules = CustomRulesDialog.new()
			rules:showRules(Rules.new(), function(): any
				return Rules.new()
			end)
			return rules
		end,
	},
	{
		name = "the database",
		open = function(): any
			Vars.ui.database:show()
			return Vars.ui.database
		end,
	},
	{
		name = "the settings",
		open = function(): any
			local settings = Vars.ui.settings
			settings:show()
			settings.menu:getChildren():get(1):fireClick()
			return settings
		end,
	},
}

return keep({ Core, FileSystem, Panes, Time, Vars }, {
	["a list that is scrolled is one frame that moves, and looks as upstream's"] = Window.playing(
		SIZE,
		function(it, looks)
			smallgame.play(it)
			local tells = listens(it)
			for _, list in LISTS do
				local dialog = list.open()
				it.shown.frame(40)
				local pane = listOf(dialog)
				-- Beside what has a tooltip.
			point(it, 530, SIZE.height / 2)
				it.shown.frame(5)
				check(`{list.name}, at rest`, looks.now())
				for _, way in { -1, 1 } do
					local before = pane:getVisualScrollY()
					local told = tells(function()
						wheel(it, way)
					end)
					local went = math.abs(pane:getVisualScrollY() - before)
					assert.truthy(went > 60, `{list.name} went {went}`)
					check(`{list.name}, as it goes {way}`, looks.now())
					local each = told.moved / told.frames
					local says = `{list.name}: {each} sprites a frame are told where they are, {told.most} at most`
					assert.truthy(told.slid > FRAMES * 3 / 4, `{list.name} slid in {told.slid} frames of {FRAMES}`)
					-- Without a frame that moves it is 35, 105 and 138, and 43, 131 and 247 at most. What is left is the rows that come into view.
					assert.truthy(each <= 20 and told.most <= 70, says)
				end
				dialog:hide()
				it.shown.frame(40)
			end
		end,
		{ real = false }
	),

	["a finger drags it, lets it glide and presses what is in it as with each sprite moved by itself"] = Window.playing(
		SIZE,
		function(it)
			local scene, uis = Core.scene, it.shown.player.uis
			-- Where the list is in each frame, and what is under some places in it.
			local function goes(on: boolean): { string }
				Panes.LISTS = on
				local dialog = LISTS[1].open()
				it.shown.frame(40)
				local pane = listOf(dialog)
				local trace = {}
				local function frame(count: number)
					for _ = 1, count do
						it.shown.frame(1)
						local under = {}
						for y = 60, SIZE.height - 60, 40 do
							local at = scene:screenToStageCoordinates(Vec2.new(150, y))
							local hit = scene:hit(at.x, at.y, true)
							local corner = if hit ~= nil then hit:localToStageCoordinates(Vec2.new(0, 0)) else nil
							table.insert(
								under,
								if corner ~= nil then `{corner.x},{corner.y},{hit.width},{hit.height}` else "none"
							)
						end
						table.insert(trace, `{pane:getVisualScrollY()} {table.concat(under, " ")}`)
					end
				end
				local function drag(from: number, by: number, frames: number)
					point(it, 150, from)
					uis.InputBegan:fire(players.event("MouseButton1"), false)
					frame(1)
					for i = 1, frames do
						it.shown.player.mouse = { X = 150, Y = from + by * i }
						uis.InputChanged:fire(players.event("MouseMovement"), false)
						frame(1)
					end
					uis.InputEnded:fire(players.event("MouseButton1"), false)
				end
				drag(400, -14, 12)
				frame(20)
				local far = pane:getVisualScrollY()
				assert.truthy(far > 168, `it glides on, to {far}`)
				-- Pressed while it glides.
				uis.InputBegan:fire(players.event("MouseButton1"), false)
				frame(2)
				uis.InputEnded:fire(players.event("MouseButton1"), false)
				frame(20)
				drag(300, 25, 14)
				frame(40)
				dialog:hide()
				it.shown.frame(40)
				return trace
			end
			local apart = goes(false)
			assert.equal(goes(true), apart)
		end,
		{ real = false }
	),

	["what is cut within a list is cut as it moves, and one with something turned in it is drawn as before"] = Window.playing(
		SIZE,
		function(it, looks)
			smallgame.play(it)
			local tells = listens(it)
			local turned: any
			local function open(turns: boolean): (any, any, any)
				local dialog, inner = BaseDialog.new("A list"), nil :: any
				local outer = dialog.cont
					:paneCons(function(rows: any)
						for i = 1, 40 do
							rows:add(`Row {i}`):height(40):row()
							if i == 6 then
								inner = rows:paneCons(function(more: any)
									for n = 1, 20 do
										more:add(`Within {n}`):height(30):row()
									end
								end)
									:size(200, 95)
									:get()
								rows:row()
							elseif i == 8 and turns then
								turned = rows:image(Icon.warning):size(40):get()
								turned:setOrigin(Align.center)
								turned.rotation = 30
								rows:row()
							end
						end
					end)
					:size(400, 400)
					:get()
				dialog:show()
				it.shown.frame(40)
				return dialog, outer, inner
			end
			for _, turns in { false, true } do
				local name = if turns then "with something turned" else "within a list"
				local dialog, outer, inner = open(turns)
				local function goes(pane: any, from: number, to: number): number
					local slid = 0
					for y = from, to, 11 do
						pane:setScrollYForce(y)
						slid += tells(function()
							it.shown.frame(1)
						end).slid
						-- What is turned isn't cut by the edge, as nothing that is turned is.
						local at = if turns then turned:localToAscendantCoordinates(outer, Vec2.new(0, 0)).y else 60
						if (y - from) // 11 % 6 == 5 and at > 50 and at < 300 then
							check(`{name}, at {y}`, looks.now())
						end
					end
					return slid
				end
				goes(inner, 0, 200)
				local slid = goes(outer, 0, 420)
				assert.truthy(if turns then slid == 0 else slid > 30, `{name} it slid {slid} times`)
				dialog:hide()
				it.shown.frame(40)
			end
		end,
		{ real = false }
	),
})
