--!strict
-- Rodustry: original file (GPL-3.0).
-- Where to go once a sector is done, for the players of a campaign on a server. Upstream says "Sector Captured!" for a moment and leaves
-- the rest to a hint, and who has never seen the map of the planets doesn't know that there is one.
--
--   NextSector.listen()       once for each game's client (OwnerCampaign.listen)
--   NextSector.refresh()      what the server says of the campaign has changed
--
-- - The owner gets a box, when the sector they play is captured and when another opens while it is: which one is next, or what is still to be
--   researched for it, and a button that opens the map there. It stays until that or its cross was pressed, or they saw the map otherwise.
-- - When all objectives of the sector where a planet begins are done and it isn't captured yet, everyone reads what is left to do.
local Events = require("../core/arc/Events")
local EventType = require("../core/game/EventType")
local Icon: any = require("../core/gen/Icon")
local OwnedCampaign = require("../core/net/OwnedCampaign")
local SectorPreset: any = require("../core/type/SectorPreset")
local Styles: any = require("../core/ui/Styles")
local Touchable = require("../core/arc/scene/event/Touchable")
local Vars: any = require("../core/Vars")

local NextSector = {}

-- What a player reads, beside upstream's own "Sector Captured".
NextSector.MAP = "World Map"
NextSector.NEXT = "Next: %s"
NextSector.HOLD = "[accent]Objectives done![]\nHold out until wave %d to capture this sector."
-- For how long that stays, in seconds.
NextSector.SECONDS = 8
-- The box's name in the interface.
NextSector.NAME = "next sector"

-- The box while it is there, and what it says.
local box: any = nil
local text = ""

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

local function say()
	local sector = NextSector.find()
	if sector == nil then
		text = ""
		return
	end
	local lines = { string.format(NextSector.NEXT, sector:name()) }
	local node = sector.preset.techNode
	if not sector.preset:isUnlocked() and node ~= nil then
		for _, objective in node.objectives do
			if not objective:complete() then
				table.insert(lines, `[lightgray]> {objective:display()}[]`)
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

local function open()
	if box ~= nil then
		say()
		return
	end
	say()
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
		t:table(Styles.black6, function(c: any)
			c:margin(8)
			c:add("@sector.curcapture"):style(Styles.outlineLabel):colspan(2):row()
			c:label(function(): string
				return text
			end)
				:colspan(2)
				:left()
				:padBottom(6)
				:row()
			c:button(NextSector.MAP, Icon.planet, function()
				local sector = NextSector.find()
				close()
				Vars.ui.planet:showAt(sector)
			end)
				:size(180, 50)
				:name("world map")
			c:button(Icon.cancel, Styles.cleari, close):size(50):padLeft(4):name("put away")
		end):padBottom(8)
	end)
end

function NextSector.refresh()
	if box ~= nil then
		say()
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
			open()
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
			open()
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
