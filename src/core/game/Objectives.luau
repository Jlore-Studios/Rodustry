--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/game/Objectives.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: no build(Table), an empty default for a UI screen.

-- Holds objective classes: what a tech tree node needs besides its items. Each has complete(), whether the objective is
-- met, and display(), the text shown for it, in imperative form.
--
-- Core.bundle, which display() reads, is null until a host sets one: Core errors "not yet ported" then.
local Core = require("../arc/Core")
local Obj = require("../java/Obj")

local Objectives = {}

local Research = {}
Research.__index = Research
Objectives.Research = Research

function Research.new(content: any?): any
	return setmetatable({ content = content }, Research)
end

function Research.complete(self: any): boolean
	return self.content:unlockedHost()
end

function Research.display(self: any): string
	local content = self.content
	return Core.bundle:format(
		"requirement.research",
		-- TODO broken for multi tech nodes.
		if content.techNode == nil
				or content.techNode.parent == nil
				or content.techNode.parent.content:unlockedHost()
			then content:emoji() .. " " .. content.localizedName
			else "???"
	)
end

function Research.toString(self: any): string
	return "research: " .. Obj.toString(self.content)
end

local Produce = {}
Produce.__index = Produce
Objectives.Produce = Produce

function Produce.new(content: any?): any
	return setmetatable({ content = content }, Produce)
end

function Produce.complete(self: any): boolean
	return self.content:unlockedHost()
end

function Produce.display(self: any): string
	local content = self.content
	return Core.bundle:format(
		"requirement.produce",
		if content:unlockedHost() then content:emoji() .. " " .. content.localizedName else "???"
	)
end

function Produce.toString(self: any): string
	return "produce: " .. Obj.toString(self.content)
end

local SectorComplete = {}
SectorComplete.__index = SectorComplete
Objectives.SectorComplete = SectorComplete

function SectorComplete.new(zone: any?): any
	return setmetatable({ preset = zone }, SectorComplete)
end

function SectorComplete.complete(self: any): boolean
	local sector = self.preset.sector
	return sector.save ~= nil and sector:isCaptured() and sector:hasBase()
end

function SectorComplete.display(self: any): string
	return Core.bundle:format("requirement.capture", self.preset.localizedName)
end

function SectorComplete.toString(self: any): string
	return "sectorComplete: " .. Obj.toString(self.preset)
end

local OnSector = {}
OnSector.__index = OnSector
Objectives.OnSector = OnSector

function OnSector.new(zone: any?): any
	return setmetatable({ preset = zone }, OnSector)
end

function OnSector.complete(self: any): boolean
	return self.preset.sector:hasBase()
end

function OnSector.display(self: any): string
	return Core.bundle:format("requirement.onsector", self.preset.localizedName)
end

function OnSector.toString(self: any): string
	return "onSector: " .. Obj.toString(self.preset)
end

local OnPlanet = {}
OnPlanet.__index = OnPlanet
Objectives.OnPlanet = OnPlanet

function OnPlanet.new(planet: any?): any
	return setmetatable({ planet = planet }, OnPlanet)
end

function OnPlanet.complete(self: any): boolean
	return self.planet.sectors:containsBoolf(function(sector: any): boolean
		return sector:hasBase()
	end)
end

function OnPlanet.display(self: any): string
	return Core.bundle:format("requirement.onplanet", self.planet.localizedName)
end

function OnPlanet.toString(self: any): string
	return "onPlanet: " .. Obj.toString(self.planet)
end

return table.freeze(Objectives)
