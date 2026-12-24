--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/LaunchLoadoutDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: show(core, ...) is showCoreBlock; whose campaign a server plays is offered only what it accepts (OwnedCampaign); the list's columns are counted by what the scene's margins leave.

-- Dialog for selecting loadout at sector launch.
local Align = require("../../arc/util/Align")
local BaseDialog = require("./BaseDialog")
local Blocks = require("../../content/Blocks")
local ButtonGroup = require("../../arc/scene/ui/ButtonGroup")
local Class = require("../../java/Class")
local Core = require("../../arc/Core")
local Icon = require("../../gen/Icon")
local ItemSeq = require("../../type/ItemSeq")
local LoadoutDialog = require("./LoadoutDialog")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local OwnedCampaign = require("../../net/OwnedCampaign")
local PlanetDialog = require("./PlanetDialog")
local Room = require("../Room")
local SchematicImage = (require("./SchematicsDialog") :: any).SchematicImage
local Scl = require("../../arc/scene/ui/layout/Scl")
local Styles = require("../Styles")
local Table = require("../../arc/scene/ui/layout/Table")
local Vars = require("../../Vars")

local f32, toInt = Num.f32, Num.toInt

local LaunchLoadoutDialog: any = setmetatable({}, BaseDialog)
LaunchLoadoutDialog.__index = LaunchLoadoutDialog
LaunchLoadoutDialog.__newindex = (BaseDialog :: any).__newindex

export type LaunchLoadoutDialog = any

function LaunchLoadoutDialog.construct(self: any)
	BaseDialog.construct(self, "@configure")
	self.loadout = LoadoutDialog.new()
	-- total required items
	self.total = ItemSeq.new()
	-- currently selected schematic
	self.selected = nil
	-- validity of loadout items
	self.valid = false
	-- last calculated capacity
	self.lastCapacity = 0
end

function LaunchLoadoutDialog.new(): LaunchLoadoutDialog
	local self = setmetatable({}, LaunchLoadoutDialog)
	LaunchLoadoutDialog.construct(self)
	return self
end

function LaunchLoadoutDialog.showCoreBlock(
	self: LaunchLoadoutDialog,
	core: any,
	sector: any,
	destination: any,
	confirm: () -> ()
)
	local universe, schematics, content = Vars.universe :: any, (Vars :: any).schematics, Vars.content
	local cont, buttons, total = self.cont, self.buttons, self.total
	cont:clear()
	buttons:clear()

	buttons:defaults():size(160, 64)
	buttons:button("@back", Icon.left, function()
		self:hide()
	end)

	self:addCloseListener()

	local sitems = sector:items()
	-- A server decides, and refuses the whole launch for one thing in it.
	local asks = OwnedCampaign.ask ~= nil
	local function accepts(schem: any): boolean
		return not asks or OwnedCampaign.loadoutProblem(schematics, schem, core, sector) == nil
	end

	-- hide nonsensical items
	local launch = universe:getLaunchResources()
	if sector.planet.allowLaunchLoadout then
		for _, item in content:items() do
			if not item:isOnPlanet(sector.planet) then
				launch:set(item, 0)
			end
		end
		universe:updateLaunchResources(launch)
	end

	-- updates sum requirements
	local function update()
		local cap = toInt(f32(sector.planet.launchCapacityMultiplier * self.selected:findCore().itemCapacity))
		self.lastCapacity = cap

		-- cap resources based on core type
		local schems = self.selected:requirements()
		local resources = universe:getLaunchResources()
		resources:min(cap)

		local capacity = self.lastCapacity

		if not destination:allowLaunchLoadout() then
			resources:clear()
			if destination.preset ~= nil then
				local rules = destination.preset.generator.map:rules()
				for _, stack in rules.loadout do
					if stack.item:isOnPlanet(sector.planet) then
						resources:add(stack.item, stack.amount)
					end
				end
			end
		elseif self:getMax() then
			for _, item in content:items() do
				resources:set(item, Mathf.clampInt(sitems:get(item) - schems:get(item), 0, capacity))
			end
		end

		if asks and destination:allowLaunchLoadout() then
			for _, item in content:items() do
				if not OwnedCampaign.takesItem(sector, item) then
					resources:set(item, 0)
				end
			end
		end

		universe:updateLaunchResources(resources)

		total:clear()
		self.selected:requirements():each(function(item: any, amount: number)
			total:add(item, amount)
		end)
		universe:getLaunchResources():each(function(item: any, amount: number)
			total:add(item, amount)
		end)
		self.valid = (sitems:has(total) or PlanetDialog.debugSelect) and accepts(self.selected)
	end

	local function rebuild(table: any)
		table:clearChildren()
		local i = 0

		local schems = self.selected:requirements()
		local launches = universe:getLaunchResources()

		for _, s in total do
			local as, al = schems:get(s.item), launches:get(s.item)

			if as + al == 0 then
				continue
			end

			table:image(s.item.uiIcon):left():size(Vars.iconSmall)

			local amountStr = `{al + as}{if destination:allowLaunchLoadout() then `[gray] ({al} + {as})` else ""}`

			table
				:add(
					if sitems:has(s.item, s.amount)
						then amountStr
						else `[scarlet]{math.min(sitems:get(s.item), s.amount)}[lightgray]/{amountStr}`
				)
				:padLeft(2)
				:left()
				:padRight(4)

			i += 1
			if i % 4 == 0 then
				table:row()
			end
		end
	end

	local items = Table.new()

	local function rebuildItems()
		rebuild(items)
	end

	if destination:allowLaunchLoadout() then
		buttons
			:button("@resources.max", Icon.add, Styles.togglet, function()
				self:setMax(not self:getMax())
				update()
				rebuildItems()
			end)
			:checkedBoolf(function(_b: any): boolean
				return self:getMax()
			end)

		buttons
			:button("@resources", Icon.edit, function()
				local stacks = universe:getLaunchResources()
				local out = stacks:toSeq()

				local realItems = sitems:copy()
				self.selected:requirements():each(function(item: any, amount: number)
					realItems:remove(item, amount)
				end)

				self.loadout:showStacks(self.lastCapacity, realItems, out, function(i: any): boolean
					return i:isUnlocked() and i:isOnPlanet(sector.planet)
				end, function()
					out:clear()
				end, function() end, function()
					universe:updateLaunchResources(ItemSeq.new(out))
					update()
					rebuildItems()
				end)
			end)
			:disabledBoolf(function(_b: any): boolean
				return self:getMax()
			end)
	end

	local rows = Core.graphics:isPortrait() and Vars.mobile

	if rows then
		buttons:row()
	end

	local cell = buttons
		:button("@launch.text", Icon.ok, function()
			universe:updateLoadout(core, self.selected)
			confirm()
			self:hide()
		end)
		:disabledBoolf(function(_b: any): boolean
			return not self.valid
		end)

	if rows then
		cell:colspan(2):size(160 + 160 + 4, 64)
	end

	local cols = math.max(toInt(f32(Room.width() / Scl.scl(230))), 1)
	local group = ButtonGroup.new()
	self.selected = universe:getLoadout(core)
	if self.selected == nil then
		self.selected = schematics:getLoadouts():get((Blocks :: any).coreShard):first()
	end
	if asks and not (destination:allowLaunchSchematics() and accepts(self.selected)) then
		-- what the server launches if it isn't told
		self.selected = schematics:getDefaultLoadout(core) or self.selected
	end

	cont:add(Core.bundle:format("launch.from", { sector:name() })):row()

	if destination:allowLaunchSchematics() then
		cont:paneCons(function(t: any)
			local i = 0

			local function handler(s: any)
				if
					s.tiles:containsBoolf(function(tile: any): boolean
						return not tile.block:supportsEnv(sector.planet.defaultEnv)
							-- make sure block can be built here.
							or not tile.block:isOnPlanet(sector.planet)
					end) or not accepts(s)
				then
					return
				end

				t:buttonCons(
					function(b: any)
						b:add(SchematicImage.new(s))
					end,
					Styles.togglet,
					function()
						self.selected = s
						update()
						rebuildItems()
					end
				)
					:group(group)
					:pad(4)
					:checked(s == self.selected)
					:size(200)

				i += 1
				if i % cols == 0 then
					t:row()
				end
			end

			if destination:allowLaunchSchematics() or schematics:getDefaultLoadout(core) == nil then
				for _, entry in schematics:getLoadouts() do
					if entry.key.size <= core.size then
						for _, s in entry.value do
							handler(s)
						end
					end
				end
			else
				-- only allow launching with the standard loadout schematic
				handler(schematics:getDefaultLoadout(core))
			end
		end)
			:growX()
			:scrollX(false)

		cont:row()

		cont:label(function(): string
			return Core.bundle:format("launch.capacity", { tostring(self.lastCapacity) })
		end):row()
		cont:row()
	elseif destination.preset ~= nil and destination.preset.description ~= nil then
		cont:paneCons(function(p: any)
			p:add(destination.preset.description):grow():wrap():labelAlign(Align.center)
		end)
			:pad(10)
			:grow()
			:row()
	end

	cont:pane(items)
	cont:row()
	cont:add("@sector.missingresources"):visibleBoolp(function(): boolean
		return not self.valid
	end)

	update()
	rebuildItems()

	self:show()
end

-- Package-private.
function LaunchLoadoutDialog.setMax(_self: LaunchLoadoutDialog, max: boolean)
	Core.settings:put("maxresources", max)
end

-- Package-private.
function LaunchLoadoutDialog.getMax(_self: LaunchLoadoutDialog): boolean
	return Core.settings:getBool("maxresources", true)
end

Class.define(LaunchLoadoutDialog, {
	name = "mindustry.ui.dialogs.LaunchLoadoutDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(LaunchLoadoutDialog) :: any
