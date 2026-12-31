--!strict
-- Rodustry: original file (GPL-3.0).
-- The interface in panes (src/view/Panes): it shows what upstream's scene draws, a fifth of a second late at most and at once where
-- something asks for it. Scenes of simple elements are played beside the same scene drawn as a whole in each frame.
local Actions: any = require("../../src/core/arc/scene/actions/Actions")
local Blending: any = require("../../src/core/arc/graphics/Blending")
local Core: any = require("../../src/core/arc/Core")
local Dialog: any = require("../../src/core/arc/scene/ui/Dialog")
local Draw: any = require("../../src/core/arc/graphics/g2d/Draw")
local DrawList: any = require("../../src/view/DrawList")
local Element: any = require("../../src/core/arc/scene/Element")
local Group: any = require("../../src/core/arc/scene/Group")
local Mat: any = require("../../src/core/arc/math/Mat")
local Panes: any = require("../../src/view/Panes")
local Scene: any = require("../../src/core/arc/scene/Scene")
local ScissorStack: any = require("../../src/core/arc/graphics/g2d/ScissorStack")
local Rect: any = require("../../src/core/arc/math/geom/Rect")
local Time: any = require("../../src/core/arc/util/Time")
local WidgetGroup: any = require("../../src/core/arc/scene/ui/layout/WidgetGroup")
local Tally = require("../../tools/memory/tally")
local assert = require("../assert")
local keep = require("../keep")
local scenes = require("../scenes")

local FRAME = 1 / 60

local texture = { name = "white" }
local region = { texture = texture, u = 0, v = 0, u2 = 1, v2 = 1, width = 8, height = 8 }

-- What a list shows, one line for each draw. Where nothing is drawn isn't told.
local function lines(list: any): { string }
	local out = {}
	for i = 0, list.count - 1 do
		local kind = list:kind(i)
		if kind == DrawList.SPRITE then
			table.insert(
				out,
				table.concat({
					list:source(i).name,
					tostring(list:image(i)),
					tostring(list:color(i)),
					table.concat({ list:rect(i) } :: { any }, " "),
					table.concat({ list:uv(i) } :: { any }, " "),
				}, " ")
			)
		elseif kind == DrawList.CALL then
			local step = list:source(i)
			table.insert(out, `{step.name} {step.x} {step.y} {step.width} {step.height}`)
		end
	end
	return out
end

local function block(x: number, y: number, class: any?): any
	local base = class or Element
	local element: any = setmetatable({}, base)
	Element.construct(element)
	element:setBounds(x, y, 20, 10)
	-- A dialog's listeners aren't there.
	element.setScene, element.act, element.layout = Element.setScene, Element.act, Element.layout
	element.touchableField = (require("../../src/core/arc/scene/event/Touchable") :: any).disabled
	function element.draw(self: any)
		local color = self.color
		Draw.color(color.r, color.g, color.b, color.a * self.parentAlpha)
		Draw.rect(region, self.x + self.width / 2, self.y + self.height / 2, self.width, self.height)
		self:validate()
	end
	return element
end

local function holder(): any
	local group = WidgetGroup.new()
	group:setFillParent(true)
	return group
end

type Stage = {
	scene: any,
	panes: any,
	-- Acts and draws a frame. Returns what the panes show then, from the back.
	frame: (seconds: number?) -> { string },
	-- What upstream's drawing makes of the scene as it is.
	whole: () -> { string },
	pane: (element: any) -> any,
}

local function staged(test: (stage: Stage) -> ()): () -> ()
	return function()
		scenes.hosted(function()
			local graphics = Core.graphics
			graphics.deltaTime = FRAME
			function graphics.getDeltaTime(self: any): number
				return self.deltaTime
			end
			function graphics.requestRendering() end
			local scene = Scene.new()
			Core.scene = scene
			local panes = Panes.new()
			scene.panes = panes
			local stage: any = { scene = scene, panes = panes }
			function stage.whole(): { string }
				local list = DrawList.new()
				local before = Core.batch
				list:begin()
				Core.batch = list
				scene.panes = nil
				Draw.reset()
				scene:draw()
				list:finish()
				scene.panes = panes
				Core.batch = before
				return lines(list)
			end
			function stage.frame(seconds: number?): { string }
				graphics.deltaTime, Time.delta = seconds or FRAME, (seconds or FRAME) * 60
				panes:next(graphics.deltaTime, Time.delta)
				scene:act()
				scene:draw()
				local out = {}
				for _, pane in panes.panes do
					for _, line in lines(pane.list) do
						table.insert(out, line)
					end
				end
				return out
			end
			function stage.pane(element: any): any
				return panes:find(element)
			end
			test(stage)
		end)
	end
end

-- Runs frames until all wait as long as they do.
local function settle(stage: Stage)
	for _ = 1, 40 do
		stage.frame()
	end
end

local function count(element: any): any
	local counts = { acts = 0, draws = 0, seconds = 0, ticks = 0, drawTicks = 0 }
	local draw = element.draw
	function element.act(self: any, delta: number)
		counts.acts += 1
		counts.seconds += delta
		counts.ticks += Time.delta
		Element.act(self, delta)
	end
	function element.draw(self: any)
		counts.draws += 1
		counts.drawTicks += Time.delta
		draw(self)
	end
	return counts
end

return keep({ Core, Time, Panes }, {
	["the panes together are what upstream draws"] = staged(function(stage)
		local root = stage.scene.root
		local hud, within = holder(), holder()
		root:addChild(block(3, 4))
		root:addChild(hud)
		root:addChild(block(50, 60))
		hud:addChild(block(100, 20))
		hud:addChild(within)
		hud:addChild(block(7, 8))
		within:addChild(block(200, 100))
		local group = Group.new()
		group:setBounds(300, 200, 50, 50)
		group:addChild(block(5, 5))
		group:addChild(block(9, 9))
		within:addChild(group)
		stage.scene.marginLeft, stage.scene.marginBottom = 30, 40
		hud.color.a, group.color.a = 0.5, 0.25
		hud.translation:set(3, 7)
		group.translation:set(1, 2)
		local shown = stage.frame()
		assert.equal(shown, stage.whole())
		assert.equal(#shown, 7)
		-- A holder of holders isn't one.
		assert.equal(#stage.panes.panes, 6)
		assert.truthy(stage.pane(group.children:get(0)).element == group)
	end),

	["one that shows little holds little, and one that shows much shows all of it"] = staged(function(stage)
		local root = stage.scene.root
		local little, much, many = block(3, 4), block(50, 60), 0
		root:addChild(little)
		root:addChild(much)
		function much.draw(self: any)
			Draw.color(1, 1, 1, 1)
			for n = 1, many do
				Draw.rect(region, n, n % 7, 8, 8)
			end
			self:validate()
		end
		-- Up and down, so that both of its lists have been full.
		for _, n in { 1, 16, 17, 100, 3, 40, 200, 0, 9 } do
			many = n
			settle(stage)
			local shown = stage.frame()
			assert.equal(#shown, n + 1)
			assert.equal(shown, stage.whole())
		end
		local pane, tally = stage.pane(little), Tally.new()
		-- Not Core: the panes are in it.
		tally:pass(texture, Blending.normal, DrawList, Mat)
		local bytes = tally:of(pane.list) + tally:of(pane.spare)
		assert.truthy(bytes > 0 and bytes < 13000, `{bytes} bytes`)
	end),

	["what changes shows a fifth of a second later at most, and never as it wasn't"] = staged(function(stage)
		local random = 77
		local function draws(n: number): number
			random = (random * 1103515245 + 12345) % 2147483648
			return random // 65536 % n
		end
		local root = stage.scene.root
		local hud = holder()
		root:addChild(hud)
		local all: { any } = {}
		local function add()
			local element = block(draws(700), draws(500))
			if draws(2) == 0 then
				local group = Group.new()
				group:setBounds(draws(300), draws(300), 100, 100)
				group:addChild(element)
				local parent = if draws(2) == 0 then hud else root
				parent:addChild(group)
			else
				hud:addChild(element)
			end
			table.insert(all, element)
		end
		for _ = 1, 8 do
			add()
		end
		-- What each of the last frames is as a whole.
		local past: { { string } } = {}
		for frame = 1, 1200 do
			-- Now and then nothing happens for a while.
			if frame % 200 < 140 and draws(6) == 0 then
				local element = all[draws(#all) + 1]
				local what = draws(5)
				if what == 0 then
					element.color:set(draws(9) / 8, draws(9) / 8, 1, 1)
				elseif what == 1 then
					element.visibleField = not element.visibleField
				elseif what == 2 then
					element:setPosition(draws(700), draws(500))
				elseif what == 3 and #all < 14 then
					add()
				elseif what == 4 and #all > 4 then
					local place = draws(#all) + 1
					all[place]:remove()
					table.remove(all, place)
				end
			end
			local shown, whole = stage.frame(), stage.whole()
			table.insert(past, whole)
			-- As long as it takes for all to have their turn.
			if #past > 15 then
				table.remove(past, 1)
			end
			for _, line in shown do
				local was = false
				for _, one in past do
					was = was or table.find(one, line) ~= nil
				end
				assert.truthy(was, `frame {frame}: {line}`)
			end
			if frame % 200 > 156 then
				-- All that changed is seen by now.
				assert.equal(shown, whole, `frame {frame}`)
			end
		end
	end),

	["one that shows the same waits, and one that changes has thirty frames a second"] = staged(function(stage)
		local still, busy = block(0, 0), block(50, 0)
		stage.scene.root:addChild(still)
		stage.scene.root:addChild(busy)
		busy:update(function()
			busy.x += 1
		end)
		settle(stage)
		local a, b = count(still), count(busy)
		for _ = 1, 60 do
			stage.frame()
		end
		assert.equal(a.draws, 5)
		assert.equal(b.draws, 30)
		assert.equal(b.acts, 30)
		-- One whose changes nobody can tell apart.
		stage.panes:slow(busy, 0.1)
		settle(stage)
		b.draws = 0
		for _ = 1, 60 do
			stage.frame()
		end
		assert.equal(b.draws, 10)
	end),

	["those that only wait take turns, two in a frame"] = staged(function(stage)
		local counts = {}
		for i = 1, 9 do
			local element = block(i * 30, 0)
			stage.scene.root:addChild(element)
			counts[i] = count(element)
		end
		settle(stage)
		local most = 0
		local before = 0
		for _, one in counts do
			before += one.draws
		end
		for _ = 1, 60 do
			stage.frame()
			local now = 0
			for _, one in counts do
				now += one.draws
			end
			most = math.max(most, now - before)
			before = now
		end
		assert.equal(most, 2)
		for _, one in counts do
			assert.truthy(one.draws >= 5)
		end
	end),

	["each has all of the time that goes by"] = staged(function(stage)
		local element = block(0, 0)
		stage.scene.root:addChild(element)
		stage.frame()
		local counts = count(element)
		for i = 1, 100 do
			stage.frame(if i % 3 == 0 then 0.05 else 0.01)
		end
		-- And up to date in the last frame.
		element.color.r = 0
		element:invalidate()
		stage.frame(0.01)
		local whole = 33 * 0.05 + 67 * 0.01 + 0.01
		assert.near(counts.seconds, whole, 1e-6)
		assert.near(counts.ticks, whole * 60, 1e-4)
		assert.near(counts.drawTicks, whole * 60, 1e-4)
		assert.truthy(counts.acts < 60)
		-- But none while it is hidden.
		element.visibleField = false
		stage.frame()
		counts.seconds, counts.ticks, counts.drawTicks = 0, 0, 0
		for _ = 1, 50 do
			stage.frame()
		end
		element.visibleField = true
		stage.frame(0.01)
		assert.near(counts.seconds, 0.01, 1e-9)
		assert.near(counts.ticks, 0.6, 1e-9)
		assert.near(counts.drawTicks, 0.6, 1e-9)
		-- What the frame's own time is stays.
		assert.equal(Core.graphics.deltaTime, 0.01)
	end),

	["what is added, laid out anew, shown or hidden is seen at once"] = staged(function(stage)
		local root = stage.scene.root
		local hud = holder()
		root:addChild(hud)
		local group = WidgetGroup.new()
		group:setBounds(10, 10, 100, 100)
		hud:addChild(group)
		group:addChild(block(0, 0))
		settle(stage)
		assert.equal(#stage.frame(), 1)
		group:addChild(block(20, 20))
		assert.equal(#stage.frame(), 2)
		settle(stage)
		local other = block(300, 300)
		hud:addChild(other)
		assert.equal(#stage.frame(), 3)
		settle(stage)
		other.visibleField = false
		assert.equal(#stage.frame(), 2)
		settle(stage)
		other.visibleField = true
		assert.equal(#stage.frame(), 3)
		settle(stage)
		-- A supplier's answer, and a whole group's.
		local on = false
		hud:visible(function(): boolean
			return on
		end)
		assert.equal(#stage.frame(), 0)
		settle(stage)
		on = true
		assert.equal(stage.frame(), stage.whole())
		assert.equal(#stage.frame(), 3)
		-- What is added as others are acted.
		settle(stage)
		local late = block(400, 400)
		root:update(function()
			if late.parent == nil then
				hud:addChild(late)
			end
		end)
		assert.equal(#stage.frame(), 4)
		root:update(nil)
		late:remove()
		-- What is taken away is gone, and the host hears of it.
		local pane = stage.pane(other)
		other:remove()
		assert.equal(#stage.frame(), 2)
		assert.truthy(table.find(stage.panes.gone, pane) ~= nil)
		stage.frame()
		assert.equal(#stage.panes.gone, 0)
		-- And order counts.
		settle(stage)
		local top = block(0, 200)
		hud:addChild(top)
		stage.frame()
		top:toBack()
		assert.equal(stage.frame(), stage.whole())
	end),

	["one that goes between two frames is on the screen until the host has taken it off"] = staged(function(stage)
		local root = stage.scene.root
		local element, other = block(0, 0), block(100, 0)
		root:addChild(element)
		root:addChild(other)
		stage.frame()
		local pane = stage.pane(element)
		pane.view = "a layer"
		-- As when something was unlocked (ResearchDialog).
		element:remove()
		stage.scene:act()
		for _ = 1, 2 do
			assert.equal(#stage.frame(), 1)
			assert.truthy(#stage.panes.gone == 1 and stage.panes.gone[1] == pane)
		end
		pane.view = nil
		stage.frame()
		assert.equal(#stage.panes.gone, 0)
	end),

	["those that go together go in the order they stood in"] = staged(function(stage)
		local group, elements = holder(), {}
		stage.scene:add(group)
		for i = 1, 12 do
			elements[i] = block(i * 25, 10)
			group:addChild(elements[i])
		end
		stage.frame()
		local wants = {}
		for i, element in elements do
			wants[i] = stage.pane(element)
			wants[i].view = "a layer"
		end
		for _, i in { 7, 2, 12, 1, 9, 4, 11, 3, 10, 6, 8, 5 } do
			elements[i]:remove()
		end
		stage.frame()
		local gone = stage.panes.gone
		assert.equal(#gone, 12)
		for i, pane in gone do
			assert.truthy(pane == wants[i], `the pane {i}`)
		end
	end),
	["an action is acted in every frame, from the next on"] = staged(function(stage)
		local element = block(0, 0)
		stage.scene.root:addChild(element)
		settle(stage)
		assert.equal(stage.panes:moves(), false)
		element:addAction(Actions.alpha(0, 0.25))
		assert.equal(stage.panes:moves(), true)
		local counts = count(element)
		for i = 1, 15 do
			local shown = stage.frame()
			assert.equal(shown, if element.color.a > 0 then stage.whole() else {}, `frame {i}`)
		end
		assert.equal(counts.acts, 15)
		stage.frame()
		stage.frame()
		assert.equal(element.color.a, 0)
		assert.equal(stage.panes:moves(), false)
	end),

	["a press is there for all, and drawn at once where the pointer is"] = staged(function(stage)
		local counts, elements = {}, {}
		for i = 1, 6 do
			local element = block(i * 30, 0)
			stage.scene.root:addChild(element)
			elements[i], counts[i] = element, count(element)
		end
		settle(stage)
		for _, one in counts do
			one.acts, one.draws = 0, 0
		end
		stage.scene.mouseOverElement = nil
		elements[6].touchableField = (require("../../src/core/arc/scene/event/Touchable") :: any).enabled
		stage.scene.mouseScreenX, stage.scene.mouseScreenY = 185, 5
		for _, element in elements do
			element.color.g = 0
		end
		stage.panes.pressed, stage.panes.lively = true, true
		stage.frame()
		stage.panes.pressed, stage.panes.lively = false, false
		assert.truthy(stage.scene.mouseOverElement == elements[6])
		for i, one in counts do
			assert.equal(one.acts, 1, `element {i}`)
		end
		assert.equal(counts[6].draws, 1)
		-- The rest is there soon.
		stage.frame()
		stage.frame()
		assert.equal(stage.frame(), stage.whole())
	end),

	["what was put there with an action has a frame before it is a pane"] = staged(function(stage)
		local group = Group.new()
		local first, second = block(0, 0), block(20, 0)
		stage.scene.root:addChild(first)
		settle(stage)
		second:addAction(Actions.alpha(0, 1))
		group:addChild(second)
		assert.equal(stage.panes:moves(stage.scene.root), false)
		stage.scene.root:addChild(group)
		assert.equal(stage.panes:moves(stage.scene.root), true)
		group.visibleField = false
		assert.equal(stage.panes:moves(stage.scene.root), false)
	end),

	["what was behind a dialog comes back by turns as that fades away, and all at once if something is pressed"] = staged(
		function(stage)
			local counts = {}
			for i = 1, 9 do
				local element = block(i * 20, 0)
				stage.scene.root:addChild(element)
				counts[i] = count(element)
			end
			local dialog = block(200, 0, Dialog)
			stage.scene.root:addChild(dialog)
			local own = count(dialog)
			-- How many of them were drawn in a frame, and the dialog.
			local function drawn(): { number }
				local before, dialogs = 0, own.draws
				for _, one in counts do
					before -= one.draws
				end
				stage.frame()
				for _, one in counts do
					before += one.draws
				end
				return { before, own.draws - dialogs }
			end
			local function behind()
				stage.panes.cover = dialog
				dialog.color.a = 1
				settle(stage)
				for i = 1, 9 do
					-- Something that takes all of their turns.
					counts[i].acts = 0
				end
			end
			behind()
			own.seconds = 0
			dialog:addAction(Actions.fadeOut(0.1))
			stage.panes.cover = nil
			-- The first frame is for what comes back behind them.
			assert.equal(drawn(), { 0, 0 })
			assert.equal({ drawn(), drawn(), drawn() }, { { 3, 1 }, { 3, 1 }, { 3, 1 } })
			-- The fade has the time that went by meanwhile.
			assert.near(own.seconds, 4 * FRAME, 1e-6)
			assert.near(dialog.color.a, 1 - 4 * FRAME / 0.1, 1e-3)
			settle(stage)
			behind()
			dialog:addAction(Actions.fadeOut(0.1))
			stage.panes.cover = nil
			stage.panes.pressed = true
			drawn()
			for _, one in counts do
				assert.truthy(one.acts >= 1, "a press is there for all")
			end
			stage.panes.pressed = false
			settle(stage)
			-- One that is gone at once has nothing fade over them.
			behind()
			stage.panes.cover = nil
			assert.equal(drawn()[1], 9)
		end
	),

	["what is held, written in or up as a dialog has every frame"] = staged(function(stage)
		local held, field = block(0, 0), block(100, 0)
		local dialog = block(200, 0, Dialog)
		for _, element in { held, field, dialog } do
			stage.scene.root:addChild(element)
		end
		settle(stage)
		local a, b, c = count(held), count(field), count(dialog)
		for _ = 1, 60 do
			stage.frame()
		end
		-- A dialog that shows the same has half of them.
		assert.equal({ a.draws, b.draws, c.draws }, { 5, 5, 30 })
		stage.scene:addTouchFocus({ handle = function() end }, held, held, 0, nil)
		stage.scene.keyboardFocus = field
		dialog:update(function()
			dialog.x += 1
		end)
		stage.frame()
		stage.frame()
		stage.frame()
		a.draws, b.draws, c.draws = 0, 0, 0
		for _ = 1, 60 do
			stage.frame()
		end
		assert.equal({ a.draws, b.draws, c.draws }, { 60, 60, 60 })
		-- One that isn't written in any more shows that at once.
		stage.scene.keyboardFocus = nil
		b.draws = 0
		stage.frame()
		assert.equal(b.draws, 1)
	end),

	["whatever differs in what is drawn is shown"] = staged(function(stage)
		local element = block(0, 0)
		stage.scene.root:addChild(element)
		local function plain()
			Draw.rect(region, 10, 10, 20, 20)
		end
		local function cut(x: number, y: number, width: number, height: number): () -> ()
			return function()
				ScissorStack.push(Rect.new(x, y, width, height))
				plain()
				ScissorStack.pop()
			end
		end
		local other = table.clone(region) :: any
		other.texture = { name = "other" }
		local pixels = table.clone(region) :: any
		pixels.texture = { name = "white", image = {} }
		local newer = table.clone(region) :: any
		newer.texture = pixels.texture
		local shader = {
			bind = function() end,
			apply = function() end,
		}
		local two = function(first: number, second: number): () -> ()
			return function()
				Core.batch:setSort(true)
				Draw.z(first)
				Draw.rect(region, 10, 10, 20, 20)
				Draw.z(second)
				Draw.rect(region, 11, 10, 20, 20)
				Draw.flush()
				Core.batch:setSort(false)
				Draw.z(0)
			end
		end
		local looks: { () -> () } = {
			plain,
			function()
				Draw.rect(region, 10, 10, 20, 21)
			end,
			function()
				Draw.rect(other, 10, 10, 20, 20)
			end,
			function()
				Draw.rect(pixels, 10, 10, 20, 20)
			end,
			function()
				Draw.color(1, 0, 0, 1)
				plain()
			end,
			function()
				Draw.mixcol(Core.graphics.red or (require("../../src/core/arc/graphics/Color") :: any).red, 0.5)
				plain()
				Draw.mixcol()
			end,
			function()
				Draw.blend(Blending.additive)
				plain()
				Draw.blend()
			end,
			function()
				Draw.shader(shader)
				plain()
				Draw.shader()
			end,
			function()
				plain()
				plain()
			end,
			function()
				local at = { 10, 10, 30, 10, 30, 30, 10, 30 }
				local corners = {}
				for i = 1, 8, 2 do
					for _, value in { at[i], at[i + 1], Draw.getColorPacked(), 0, 0, Draw.getMixColorPacked() } do
						table.insert(corners, value)
					end
				end
				Draw.vert(texture, corners, 0, 24)
			end,
			cut(0, 0, 50, 50),
			cut(0, 0, 50, 51),
			cut(0, 0, 51, 51),
			cut(1, 0, 51, 51),
			cut(1, 1, 51, 51),
			two(1, 2),
			two(2, 1),
			function()
				Draw.trans((require("../../src/core/arc/math/Mat") :: any).new():setToTranslation(5, 0))
				plain()
				Draw.trans((require("../../src/core/arc/math/Mat") :: any).new())
			end,
			function()
				Draw.trans((require("../../src/core/arc/math/Mat") :: any).new():setToTranslation(6, 0))
				plain()
				Draw.trans((require("../../src/core/arc/math/Mat") :: any).new())
			end,
		}
		local pane
		local function changed(look: () -> ()): boolean
			function element.draw()
				Draw.reset()
				look()
			end
			for _ = 1, 7 do
				stage.frame()
				pane = pane or stage.pane(element)
				if table.find(stage.panes.changed, pane) ~= nil then
					return true
				end
			end
			return false
		end
		for i, look in looks do
			assert.equal(changed(look), true, `look {i}`)
			assert.equal(changed(look), false, `look {i} again`)
			if i > 1 then
				assert.equal(changed(plain), true, `after look {i}`)
				assert.equal(changed(plain), false, `after look {i} again`)
				assert.equal(changed(look), true, `look {i} after another`)
			end
		end
		-- The pixels of a texture that were made anew.
		changed(looks[4])
		pixels.texture.image = {}
		assert.equal(changed(looks[4]), true)
		-- A step that a host goes on with is its in every frame.
		local function step()
			Draw.flush()
			Core.batch:call({ name = "mesh" })
		end
		changed(step)
		for _ = 1, 5 do
			stage.frame()
			assert.truthy(stage.panes.changed[1] == pane)
		end
		-- And after it was forgotten.
		changed(plain)
		assert.equal(changed(plain), false)
		stage.panes:forget()
		stage.frame()
		assert.truthy(stage.panes.changed[1] == pane)
	end),

	["what is clear isn't drawn, but what is black and half clear is"] = staged(function(stage)
		local element = block(0, 0)
		stage.scene.root:addChild(element)
		element.color:set(1, 1, 1, 0)
		assert.equal(#stage.frame(), 0)
		for _, a in { 1 / 255, 0.5, 129 / 255, 1 } do
			element.color:set(0, 0, 0, a)
			element:invalidate()
			assert.equal(#stage.frame(), if a < 0.01 then 0 else 1, `alpha {a}`)
		end
	end),

	["one that has the scene act once more is acted again, and only it"] = staged(function(stage)
		local element, other = block(0, 0), block(50, 0)
		stage.scene.root:addChild(element)
		stage.scene.root:addChild(other)
		settle(stage)
		local a, b = count(element), count(other)
		local again = false
		element:update(function()
			if not again then
				again = true
				stage.scene:act(0)
				again = false
			end
		end)
		for _ = 1, 60 do
			stage.frame()
		end
		assert.equal({ a.acts, b.acts }, { 10, 5 })
		assert.near(a.seconds, b.seconds, 0.21)
	end),

	["without keeping, each has every frame"] = staged(function(stage)
		local element = block(0, 0)
		stage.scene.root:addChild(element)
		settle(stage)
		local counts = count(element)
		Panes.KEEPS = false
		for _ = 1, 10 do
			stage.frame()
		end
		assert.equal({ counts.acts, counts.draws }, { 10, 10 })
	end),

	["a label's text is asked in each frame, and shows in the frame that it changes"] = staged(function(stage)
		local said, asks, fails = "a", 0, false
		-- As Label has it, whose letters need a font.
		local label = block(0, 0)
		label.text = ""
		function label.textProv(): string
			asks += 1
			if fails then
				error("what it asked about is gone")
			end
			return said
		end
		function label.setText(self: any, text: string)
			if self.text ~= text then
				self.text = text
				self:setSize(10 + #text, 10)
				self.color.a = 1 / (1 + #text)
				self:invalidateHierarchy()
			end
		end
		label:update(function()
			stage.panes:reads(label)
			label:setText(label.textProv())
		end)
		local group = Group.new()
		group:addChild(label)
		local counts = { draws = 0 }
		local draw = group.draw
		function group.draw(self: any)
			counts.draws += 1
			draw(self)
		end
		stage.scene.root:addChild(group)
		settle(stage)

		-- It waits as long as any, and is asked meanwhile.
		counts.draws, asks = 0, 0
		for _ = 1, 30 do
			stage.frame()
		end
		assert.equal(counts.draws, 2)
		assert.equal(asks, 30)
		-- Steps of any length, each in its frame, and drawn once for it.
		counts.draws = 0
		for step = 1, 8 do
			for frame = 1, 10 do
				if frame == 1 then
					said = `step {step}`
				end
				stage.frame()
				assert.equal(label.text, said)
			end
		end
		assert.truthy(counts.draws >= 8 and counts.draws <= 24, tostring(counts.draws))

		-- One that isn't seen isn't asked, nor one that was taken out.
		group:visible(function(): boolean
			return false
		end)
		settle(stage)
		asks = 0
		stage.frame()
		assert.equal(asks, 0)
		group:visible(function(): boolean
			return true
		end)
		settle(stage)
		label:remove()
		stage.frame()
		asks = 0
		settle(stage)
		assert.equal(asks, 0)

		-- When it can't say, its pane is acted, in which whatever knows that it is gone comes first.
		group:addChild(label)
		settle(stage)
		fails = true
		group:update(function()
			label.visibleField = false
		end)
		stage.frame()
		assert.equal(label.visibleField, false)
	end),
})
