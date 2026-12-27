--!strict
-- Rodustry: original file (GPL-3.0).
-- The entity groups: mindustry.gen.Groups, which upstream's annotation processor generates from GroupDefs
-- (docs/ENTITY_COMPONENTS.md). init() makes each group in GroupDefs as a field of this module.
local EntityGroup = require("../entities/EntityGroup")
local Flight = require("../entities/Flight")
local GroupDefs = require("../entities/GroupDefs")
local Idle = require("../entities/Idle")
local Pools = require("../arc/util/pooling/Pools")
local Ranks = require("../entities/Ranks")
local Seq = require("../arc/struct/Seq")

local Groups = {}

Groups.all = (nil :: any) :: EntityGroup.EntityGroup
Groups.effect = (nil :: any) :: EntityGroup.EntityGroup
Groups.player = (nil :: any) :: EntityGroup.EntityGroup
Groups.bullet = (nil :: any) :: EntityGroup.EntityGroup
Groups.unit = (nil :: any) :: EntityGroup.EntityGroup
Groups.build = (nil :: any) :: EntityGroup.EntityGroup
Groups.sync = (nil :: any) :: EntityGroup.EntityGroup
Groups.draw = (nil :: any) :: EntityGroup.EntityGroup
Groups.weather = (nil :: any) :: EntityGroup.EntityGroup
Groups.powerGraph = (nil :: any) :: EntityGroup.EntityGroup

Groups.isClearing = false

local freeQueue = Seq.new()

function Groups.init()
	for _, def in GroupDefs.groups do
		local index = `index__{def.name}`
		local group = EntityGroup.new(def.spatial == true, def.mapping == true, function(e: any, pos: number)
			e[index] = pos
		end)
		if def.name == "build" then
			group.idle = Idle.new()
		elseif def.name == "bullet" then
			group.fly = Flight.update
		elseif def.name == "unit" then
			group.fly = Ranks.update
		end
		(Groups :: any)[def.name] = group
	end
end

function Groups.clear()
	Groups.isClearing = true
	for _, def in GroupDefs.groups do
		(Groups :: any)[def.name]:clear()
	end
	Groups.isClearing = false
end

-- Frees a pooled object at the start of the next update.
function Groups.queueFree(obj: any)
	freeQueue:add(obj)
end

-- Resizes the spatial groups' quadtrees.
function Groups.resize(x: number, y: number, w: number, h: number)
	for _, def in GroupDefs.groups do
		if def.spatial then
			(Groups :: any)[def.name]:resize(x, y, w, h)
		end
	end
end

function Groups.updatePooling()
	for i = 0, freeQueue.size - 1 do
		Pools.free(freeQueue:get(i))
	end
	freeQueue:clear()
end

function Groups.update()
	Groups.updatePooling()
	for _, def in GroupDefs.groups do
		if def.spatial then
			(Groups :: any)[def.name]:updatePhysics()
		end
	end
	for _, def in GroupDefs.groups do
		if def.update then
			(Groups :: any)[def.name]:update()
		end
	end
	for _, def in GroupDefs.groups do
		if def.collide then
			(Groups :: any)[def.name]:collide()
		end
	end
end

-- Java's fields are null until the launcher calls init(). The core has no launcher, so they start made.
Groups.init()

return Groups
