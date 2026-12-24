--!strict
-- Rodustry: original file (GPL-3.0).
-- What has to hold of a round at any time, whoever plays it: tools/rounds looks every so often and tells what doesn't.
local CoreBlock: any = require("../../src/core/world/blocks/storage/CoreBlock")
local Groups: any = require("../../src/core/gen/Groups")
local Vars: any = require("../../src/core/Vars")

local Look = {}

type Say = (what: string) -> ()

-- How long an enemy may take to get PATH further along, in ticks, before it stands still. PathAI moves one on after five
-- seconds in which it got less far than that.
local STILL, PATH = 20 * 60, 8

function Look.hex(mode: any, say: Say)
	if not mode.running then
		return
	end
	local grid = mode.grid
	local held: { [any]: number } = {}
	for hex = 0, grid.count - 1 do
		local owner = mode:owner(hex)
		held[owner] = (held[owner] or 0) + 1
		local x, y = grid:middle(hex)
		local build = Vars.world:build(x, y)
		if build == nil or not CoreBlock.instanceOf(build.block) then
			say(`hex {hex} has no core`)
		elseif build.team ~= owner then
			say(`hex {hex} is {owner.name}'s, and its core {build.team.name}'s`)
		end
	end
	for _, entry in mode.entries do
		local cores = entry.team:cores().size
		if entry.fell == nil then
			if cores == 0 then
				say(`{entry.name} plays without a core`)
			elseif cores ~= (held[entry.team] or 0) then
				say(`{entry.name} has {cores} cores and {held[entry.team] or 0} hexes`)
			elseif entry.player.team ~= entry.team then
				say(`{entry.name} plays on {entry.player.team.name}, not on their own team`)
			end
		else
			if cores > 0 then
				say(`{entry.name} is out and has a core`)
			elseif entry.player.unit ~= nil and entry.player:isAdded() and entry.player.team.id ~= 0 then
				say(`{entry.name} is out and plays on {entry.player.team.name}`)
			end
			-- What is left of them dies within five seconds.
			if mode.elapsed - entry.fell > 10 * 60 then
				for _, unit in Groups.unit do
					if unit.team == entry.team then
						say(
							`{entry.name} is out, and still has {unit.type.name} {unit.id} at {unit.x // 8}, {unit.y // 8}`
						)
						break
					end
				end
				for _, build in Groups.build do
					if build.team == entry.team then
						say(`{entry.name} is out, and still has a {build.block.name}`)
						break
					end
				end
			end
		end
	end
	for _, build in Groups.build do
		local team = build.team
		if team.id ~= 0 and build.tile ~= nil then
			if not mode:mayStand(build) then
				say(`a {build.block.name} of {team.name} stands in another's hex, at {build.tile.x}, {build.tile.y}`)
				break
			end
		end
	end
end

-- The places, worked out another way than the mode does: a player's is one more than how many did better.
function Look.places(event: any, rows: { any }, say: Say)
	local function better(a: any, b: any): boolean
		if a.fell == nil and b.fell == nil then
			return a.hexes > b.hexes
		elseif a.fell ~= nil and b.fell ~= nil then
			return a.fell > b.fell
		end
		return a.fell == nil
	end
	for i, row in rows do
		local ahead = 0
		for _, other in rows do
			if better(other, row) then
				ahead += 1
			end
		end
		if row.place ~= ahead + 1 then
			say(`{row.name} is placed {row.place}, and {ahead} did better`)
		elseif i > 1 and rows[i - 1].place > row.place then
			say(`the places aren't in order`)
		end
	end
	if event.reason == "lastPlayer" and (#rows < 2 or rows[1].fell ~= nil or rows[2].fell == nil) then
		say("the last player isn't the only one left")
	end
end

export type Marks = { [number]: { along: number, since: number } }

function Look.tower(mode: any, now: number, marks: Marks, say: Say)
	if not mode.running then
		return
	end
	local path, config = mode.path, mode.config
	local known: { [number]: boolean } = {}
	for _, enemy in mode.enemies do
		local unit = enemy.unit
		known[unit.id] = true
		if unit.dead or not unit:isAdded() then
			continue
		end
		local along = unit.controller.along
		if along == nil then
			say(`a {unit.type.name} doesn't walk the path`)
			continue
		end
		local mark = marks[unit.id]
		if mark == nil or along - mark.along >= PATH then
			marks[unit.id] = { along = along, since = now }
		elseif now - mark.since > STILL then
			say(
				`a {unit.type.name} of wave {enemy.wave} stands still, {math.round(along)} of {math.round(path.length)}`
			)
			mark.since = now
		end
		local px, py = path:point(along)
		if math.sqrt((unit.x - px) ^ 2 + (unit.y - py) ^ 2) > (config.pathReach + 6) * 8 then
			say(`a {unit.type.name} is off the path`)
		end
	end
	local waveTeam = Vars.state.rules.waveTeam
	for _, unit in Groups.unit do
		if unit.team == waveTeam and not known[unit.id] then
			say(`a {unit.type.name} of the enemies isn't one of a wave`)
		end
	end
	for _, build in Groups.build do
		if build.tile:floor().name == config.pathFloor and not CoreBlock.instanceOf(build.block) then
			say(`a {build.block.name} stands on the path`)
			break
		end
	end
	if mode.cleared > Vars.state.wave - 1 or mode.cleared < 0 then
		say(`{mode.cleared} waves cleared, and {Vars.state.wave - 1} came`)
	end
end

return Look
