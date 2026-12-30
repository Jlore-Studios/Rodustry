--!strict
-- Rodustry: original file (GPL-3.0).
-- Where to go once a sector is done, for the players of a campaign on a server. Upstream says "Sector Captured!" for a moment and leaves
-- the rest to a hint, and who has never seen the map of the planets doesn't know that there is one.
--
--   NextSector.listen()       once for each game's client (OwnerCampaign.listen)
--   NextSector.open()         has the box be there, for the owner
--   NextSector.refresh()      what the server says of the campaign has changed
--
-- - The owner gets a box, when the sector they play is captured and when another opens while it is: which one is next, or what is still to be
--   researched for it, with a button that opens the map there, and one that opens the tech tree at the first of these. It stays until the
--   map was opened or its cross was pressed.
-- - Upstream's hint about launching says the same, so it rests while the box is there, and so does any other that would lie under it.
-- - When all objectives of the sector where a planet begins are done and it isn't captured yet, everyone reads what is left to do.
local Core: any = require("../core/arc/Core")
local Events = require("../core/arc/Events")
local EventType = require("../core/game/EventType")
local Icon: any = require("../core/gen/Icon")
local Objectives: any = require("../core/game/Objectives")
local OwnedCampaign = require("../core/net/OwnedCampaign")
local Scl = require("../core/arc/scene/ui/layout/Scl")
local SectorPreset: any = require("../core/type/SectorPreset")
local Styles: any = require("../core/ui/Styles")
local Touchable = require("../core/arc/scene/event/Touchable")
local Vars: any = require("../core/Vars")

local NextSector = {}

-- What a player reads, beside upstream's own "Sector Captured", "Planet Map" and "Research".
NextSector.NEXT = "Next: %s"
NextSector.HOLD = "[accent]Objectives done![]\nHold out until wave %d to capture this sector."
-- For how long that stays, in seconds.
NextSector.SECONDS = 8
-- The box's name in the interface.
NextSector.NAME = "next sector"

-- The box while it is there, what it says, and what is to be researched first.
local box: any = nil
local text = ""
local first: any = nil

-- Of these sectors the one that follows this one in the tech tree, or else the nearest.
local function best(sectors: { any }, here: any): any?
	local found, least = nil, math.huge
	for _, sector in sectors do
		local node = sector.preset.techNode
		local follows = node ~= nil and node.parent ~= nil and node.parent.content == here.preset
		local far = if follows then -1 else sector.tile.v:dst(here.tile.v)
		if far < least then
			found, least = sector, far
		end
	end
	return found
end

-- The next one may still be closed: then there is only something to research, or to capture, in the way.
local function opensNext(sector: any): boolean
	local preset = sector.preset
	if preset == nil or not preset.requireUnlock or preset:isUnlocked() or preset.techNode == nil then
		return false
	end
	local parent = preset.techNode.parent
	return parent ~= nil
		and parent.content:isUnlocked()
		and SectorPreset.instanceOf(parent.content)
		and parent.content.sector:hasBase()
end

-- The sector to go to next from the one that is played, or nil if none is marked out: then any on the map will do.
function NextSector.find(): any?
	local here = Vars.state:getSector()
	if here == nil then
		return nil
	end
	local open, closed = {}, {}
	for _, sector in here.planet.sectors do
		if OwnedCampaign.isNext(sector) then
			table.insert(open, sector)
		elseif opensNext(sector) then
			table.insert(closed, sector)
		end
	end
	return best(open, here) or best(closed, here)
end

-- What an objective asks for. Upstream's text has ??? for what isn't in reach yet, which tells a newcomer nothing.
local function asks(objective: any): string
	local kind = getmetatable(objective)
	local key = if kind == Objectives.Research
		then "requirement.research"
		elseif kind == Objectives.Produce then "requirement.produce"
		else nil
	if key == nil then
		return objective:display()
	end
	local content = objective.content
	return Core.bundle:format(key, { content:emoji() .. " " .. content.localizedName })
end

local function say()
	local sector = NextSector.find()
	text, first = "", nil
	if sector == nil then
		return
	end
	local lines = { string.format(NextSector.NEXT, sector:name()) }
	local node = sector.preset.techNode
	if not sector.preset:isUnlocked() and node ~= nil then
		for _, objective in node.objectives do
			if objective:complete() then
				continue
			end
			local line = `[lightgray]> {asks(objective)}[]`
			if table.find(lines, line) == nil then
				table.insert(lines, line)
			end
			if first == nil and getmetatable(objective) == Objectives.Research then
				first = objective.content
			end
		end
	end
	text = table.concat(lines, "\n")
end

local function close()
	if box ~= nil then
		box:remove()
		box = nil
	end
end

-- What is in the box, for what there is to say.
local function fill(c: any)
	c:clearChildren()
	c:margin(8)
	c:tableCons(function(head: any)
		head:add("@sector.curcapture"):style(Styles.outlineLabel):growX():left()
		head:button(Icon.cancel, Styles.cleari, close):size(40):name("put away")
	end)
		:growX()
		:row()
	c:add(text):left():padBottom(6):row()
	c:tableCons(function(buttons: any)
		buttons:defaults():height(50)
		-- Smaller pictures than upstream's 32, so that no text breaks and the box is no wider than there is room for beside the blocks to build.
		buttons
			:button("@planetmap", Icon.map, 24, function()
				local sector = NextSector.find()
				close()
				Vars.ui.planet:showAt(sector)
			end)
			:width(152)
			:name("planetmap")
		if first ~= nil then
			buttons
				:button("@research", Icon.tree, 24, function()
					Vars.ui.research:showAt(first)
				end)
				:width(136)
				:padLeft(4)
				:name("research")
		end
	end)
end

-- Whether a hint is to wait until the box is gone (HintsFragment.rests).
local function rests(hint: any): boolean
	if box == nil then
		return false
	end
	-- A hint's text and its margins, from the left edge.
	local wide = Scl.scl(if Vars.mobile then 282 else 412)
	return hint:name() == "launch" or box:getChildren():first().x < wide
end

function NextSector.open()
	say()
	if box ~= nil then
		fill(box:getChildren():first())
		return
	end
	Vars.ui.hints.rests = rests
	Vars.ui.hudGroup:fill(function(t: any)
		box = t
		t.name = NextSector.NAME
		t.touchableField = Touchable.childrenOnly
		t:bottom()
		t:visible(function(): boolean
			local sector = Vars.state:getSector()
			return Vars.ui.hudfrag:shown() and sector ~= nil and sector:isCaptured()
		end)
		t:update(function()
			if Vars.ui.planet:isShown() then
				close()
			end
		end)
		t:table(Styles.black6, fill):padBottom(8)
	end)
end

function NextSector.refresh()
	if box ~= nil then
		local said, asked = text, first
		say()
		if text ~= said or first ~= asked then
			fill(box:getChildren():first())
		end
	end
end

function NextSector.listen()
	-- Whether objectives have been seen to run in this world.
	local running = false
	Events.on(EventType.ResetEvent, function()
		running = false
		close()
	end)
	Events.on(EventType.SectorCaptureEvent, function(e: any)
		if OwnedCampaign.ask ~= nil and rawequal(e.sector, Vars.state:getSector()) then
			NextSector.open()
		end
	end)
	Events.on(EventType.UnlockEvent, function(e: any)
		local here = Vars.state:getSector()
		if
			OwnedCampaign.ask ~= nil
			and here ~= nil
			and SectorPreset.instanceOf(e.content)
			and here:isCaptured()
			and Vars.state:isGame()
			and not Vars.ui.planet:isShown()
		then
			NextSector.open()
		end
	end)
	Events.run(EventType.Trigger.update, function()
		local state = Vars.state
		local rules = state.rules
		local sector = rules.sector
		if sector == nil or not Vars.net:client() or not rawequal(sector, sector.planet:getStartSector()) then
			return
		end
		local objectives = rules.objectives
		if objectives:any() then
			running = true
		elseif running then
			running = false
			-- A capture and a loss clear them.
			if objectives.all.size > 0 and rules.waves and rules.winWave > state.wave and not state.gameOver then
				Vars.ui:announce(string.format(NextSector.HOLD, rules.winWave), NextSector.SECONDS)
			end
		end
	end)
end

return NextSector
