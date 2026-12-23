--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/ItemSelection.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the eight buildTable overloads are one function.

-- The picker a configurable block shows for choosing one content entry (a sorter's item, a
-- factory's unit): a grid of icon buttons over the entries the player has unlocked on this
-- planet, filtered by a search field once the grid runs long, in a scroll pane whose position the
-- block remembers. Picking one hands it (or nil, on unpicking) to the block's configure.
--
-- buildTable takes any of upstream's eight argument lists, in its order:
--   [block,] table, items, holder, consumer [, closeSelect] [, rows, columns]
-- and, without a block, also a single number after the consumer, which is the columns. Left out, closeSelect is true,
-- the rows 5 and the columns 4.
local ButtonGroup = require("../../arc/scene/ui/ButtonGroup")
local Core = require("../../arc/Core")
local Icon = require("../../gen/Icon")
local Mathf = require("../../arc/math/Mathf")
local Obj = require("../../java/Obj")
local ScrollPane = require("../../arc/scene/ui/ScrollPane")
local Strings = require("../../arc/util/Strings")
local Styles = require("../../ui/Styles")
local Table = require("../../arc/scene/ui/layout/Table")
local Tex = require("../../gen/Tex")
local TextureRegionDrawable = require("../../arc/scene/style/TextureRegionDrawable")
local Vars = require("../../Vars")

local ItemSelection = {}

-- The last search field made, which a later table without one still reads, cleared.
local search: any = nil
local rowCount = 0

local function build(
	block: any?,
	into: any,
	items: any,
	holder: () -> any,
	consumer: (any) -> (),
	closeSelect: boolean,
	rows: number,
	columns: number
)
	local group = ButtonGroup.new()
	group:setMinCheckCount(0)
	local cont: any = Table.new():top()
	cont:defaults():size(40)

	if search ~= nil then
		search:clearText()
	end

	local function rebuild()
		group:clear()
		cont:clearChildren()

		local text = if search ~= nil then search:getText() else ""
		local i = 0
		rowCount = 0

		local list = items:select(function(u: any): boolean
			return text == "" or Strings.matches(text, u.localizedName)
		end)
		for _, item in list do
			if not item:unlockedNow() or not item:isOnPlanet(Vars.state:getPlanet()) or item:isHidden() then
				continue
			end

			local button = cont:button(
				Tex.whiteui,
				Styles.clearNoneTogglei,
				Mathf.clamp(item.selectionSize, 0, 40),
				function()
					if closeSelect then
						(Vars :: any).control.input.config:hideConfig()
					end
				end
			)
				:tooltip(item.localizedName)
				:group(group)
				:get()
			button:changed(function()
				consumer(if button:isChecked() then item else nil)
			end)
			button:getStyle().imageUp = TextureRegionDrawable.new(item.uiIcon)
			button:update(function()
				button:setChecked(holder() == item)
			end)

			if i % columns == columns - 1 then
				cont:row()
				rowCount += 1
			end
			i += 1
		end
	end

	rebuild()

	local main: any = Table.new():background(Styles.black6)
	if rowCount > rows * 1.5 then
		main:tableCons(function(s: any)
			s:image(Icon.zoom):padLeft(4)
			search = s:field(nil, function(_text: string)
				rebuild()
			end)
				:padBottom(4)
				:left()
				:growX()
				:get()
			search:setMessageText("@players.search")
		end)
			:fillX()
			:row()
	end

	local pane: any = ScrollPane.new(cont, Styles.smallPane)
	pane:setScrollingDisabled(true, false)
	pane:exited(function()
		if pane:hasScroll() then
			(Core.scene :: any):setScrollFocus(nil)
		end
	end)

	if block ~= nil then
		pane:setScrollYForce(block.selectScroll)
		pane:update(function()
			block.selectScroll = pane:getScrollY()
		end)
	end

	pane:setOverscroll(false, false)
	main:add(pane):maxHeight(40 * rows)
	into:top():add(main)
end

function ItemSelection.buildTable(first: any, ...: any)
	if Obj.instanceOf(first, Table) then
		return ItemSelection.buildTable(nil, first, ...)
	end
	local into, items, holder, consumer, a, b, c = ...
	local closeSelect, rows, columns = true, 5, 4
	if type(a) == "boolean" then
		closeSelect, a, b = a, b, c
	end
	if b ~= nil then
		rows, columns = a, b
	elseif a ~= nil then
		columns = a
	end
	build(first, into, items, holder, consumer, closeSelect, rows, columns)
end

return ItemSelection
