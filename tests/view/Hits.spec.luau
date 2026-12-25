--!strict
-- Rodustry: original file (GPL-3.0).
-- What a late client's bullets do to whom they hit (src/view/Hits): they fly, end and are as long as ever, and whoever is hit flashes, but only
-- the server says what health is left. The player's own unit has all of it at once.
local BulletType: any = require("../../src/core/entities/bullet/BulletType")
local Core: any = require("../../src/core/arc/Core")
local Damage: any = require("../../src/core/entities/Damage")
local EntityGroup: any = require("../../src/core/entities/EntityGroup")
local Groups: any = require("../../src/core/gen/Groups")
local Hits = require("../../src/view/Hits")
local Mathf: any = require("../../src/core/arc/math/Mathf")
local Player: any = require("../../src/core/entities/Player")
local Team: any = require("../../src/core/game/Team")
local Time: any = require("../../src/core/arc/util/Time")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local busyworld = require("../roblox/busyworld")
local keep = require("../keep")

type How = { late: boolean?, without: boolean?, alone: boolean?, own: number? }
type Played = { full: number, health: { number }, flashed: { boolean }, ends: { string }, long: number }

-- Six daggers in a row are shot at with bolts, shells and a beam. own: which of them is the player's.
local function played(how: How): Played
	local out: Played = { full = 0, health = {}, flashed = {}, ends = {}, long = 0 }
	EntityGroup.lastId = 100000
	Mathf.rand:setSeed(0, 4)
	local busy = busyworld.new(0, 900, 400)
	local net, delta = Vars.net, Time.delta
	local clientOf = rawget(net, "client")
	if not how.without then
		Hits.install()
	end
	Hits.late = how.late == true
	local ok, why = pcall(function()
		busyworld.look(360, 260, 1)
		local units: { any } = {}
		for i = 1, 6 do
			units[i] = Vars.content:unit("dagger"):spawn(Team.crux, 100 + i * 24, 440)
			out.flashed[i] = false
			out.full = units[i].maxHealth
		end
		local mine = if how.own ~= nil then units[how.own] else nil
		local own = Player.create()
		Vars.player = own
		Vars.netClient = { addRemovedEntity = function() end }
		own:add()
		if mine ~= nil then
			own.team = mine.team
			own:setUnit(mine)
		end
		function net.client(): boolean
			return how.alone ~= true
		end
		local bolt = Vars.content:unit("dagger").weapons:first().bullet
		local shell = Vars.content:unit("fortress").weapons:first().bullet
		local beam = Vars.content:block("lancer").shootType
		for frame = 1, 90 do
			Time.delta = 1
			if frame % 30 == 1 then
				bolt:create(nil, Team.sharded, 70, 440, 0)
				-- between the fourth and the fifth
				shell:create(nil, Team.sharded, 208, 420, 90)
				local shot = beam:create(nil, Team.sharded, 100, 440, 0)
				out.long += shot.fdata
			end
			Vars.state.teams:updateTeamStats()
			Groups.unit:updatePhysics()
			Groups.bullet:updatePhysics()
			Groups.bullet:update()
			Groups.bullet:collide()
			table.insert(out.ends, `{frame}: {Groups.bullet:size()}`)
			for i, unit in units do
				out.flashed[i] = out.flashed[i] or unit.hitTime == 1
			end
		end
		for i, unit in units do
			out.health[i] = unit.health
		end
	end)
	Hits.late = false
	net.client, Time.delta = clientOf, delta
	busy.close()
	if not ok then
		error(why, 0)
	end
	return out
end

local function play(how: How): Played
	local out: Played
	keep({ Core, Vars, Damage, BulletType, Hits }, {
		play = function()
			out = played(how)
		end,
	}).play()
	return out
end

return {
	["a late client's bullets end where they would and are as long, and leave health to the server"] = function()
		local want, got = play({}), play({ late = true })
		local hurt = 0
		for i, health in want.health do
			hurt += if health < want.full then 1 else 0
			assert.equal(got.health[i], want.full, `dagger {i}`)
		end
		assert.truthy(hurt >= 3, `{hurt} hurt`)
		assert.equal(got.ends, want.ends)
		assert.equal(got.long, want.long)
		assert.truthy(got.long > 100, tostring(got.long))
		assert.truthy(
			want.flashed[1] and got.flashed[1],
			`the first is hit by a bolt: {want.flashed[1]}, {got.flashed[1]}`
		)
	end,

	["the player's own unit is hurt as ever"] = function()
		local hurt = 0
		for own = 1, 6 do
			local want, got = play({ own = own }), play({ late = true, own = own })
			assert.equal(got.health[own], want.health[own], `dagger {own}`)
			hurt += if got.health[own] < want.full then 1 else 0
		end
		assert.truthy(hurt >= 3, `{hurt} hurt`)
	end,

	["a server, a world of one's own and a client that isn't late have all of it"] = function()
		assert.equal(play({ alone = true, late = true }), play({ alone = true, without = true }))
		assert.equal(play({}), play({ without = true }))
	end,
}
