--!strict
-- Rodustry: original file (GPL-3.0).
-- SyncComp (src/core/entities/comp/SyncComp.luau) and the methods EntityIO generates for it, against a Java unit's
-- (data/upstream/vectors/entity-base.json): reading a state, moving to it, and both snaps. Between two states, the
-- port's millis() is game time, which has no Java twin, so that is checked on its own.

local assert = require("../../../assert")
local entities = require("../../../entities")
local EntityIO = require("../../../../src/core/entities/EntityIO")
local EntityProcess = require("../../../../src/core/entities/EntityProcess")
local Groups = require("../../../../src/core/gen/Groups")
local PosComp = require("../../../../src/core/entities/comp/PosComp")
local RotComp = require("../../../../src/core/entities/comp/RotComp")
local SyncComp = require("../../../../src/core/entities/comp/SyncComp")
local Time = require("../../../../src/core/arc/util/Time")
local Vars = require("../../../../src/core/Vars")

local Synced = EntityProcess.define({ name = "Synced", value = { SyncComp, PosComp, RotComp } })

local function buffer(values: { number }): any
	local at = 0
	return {
		values = values,
		get = function(_self: any): number
			at += 1
			return values[at]
		end,
		put = function(_self: any, value: number)
			table.insert(values, value)
		end,
	}
end

-- Runs at a game time, in ticks.
local function at(ticks: number, run: () -> ())
	local before = Time.globalTime
	Time.globalTime = ticks
	local ok, err = pcall(run)
	Time.globalTime = before
	if not ok then
		error(err, 0)
	end
end

return {
	["reading, moving and snapping are Java's"] = function()
		at(100000, function()
			for i, steps in entities.vectors("base").sync do
				local e = Synced.create()
				local target = {}
				e.rotation, e.x, e.y, target[1], target[2], target[3] = entities.floats(steps[1])
				local function check(n: number)
					entities.same({ e.rotation, e.x, e.y }, steps[n], `entity {i}, state {n}`)
				end
				e:readSyncManual(buffer(target))
				check(2)
				e.lastUpdated = 1
				e.updateSpacing = 16
				e:interpolate()
				check(3)
				if i % 2 == 1 then
					e:snapSync()
				else
					e:snapInterpolation()
				end
				e.lastUpdated = 1
				e:interpolate()
				check(4)
				local out = buffer({})
				e:writeSyncManual(out)
				entities.same(out.values, steps[5], `entity {i}, written`)
				e.updateSpacing = 0
				e.lastUpdated = 0
				e:readSyncManual(buffer({
					entities.add(target[1], 1),
					entities.add(target[2], 1),
					entities.add(target[3], 1),
				}))
				e:interpolate()
				check(6)
			end
		end)
	end,

	["it moves over the time between two updates, by the game's clock"] = function()
		local e = Synced.create()
		at(0, function()
			assert.equal(EntityIO.millis(), 1)
			e:readSyncManual(buffer({ 0, 10, 20 }))
		end)
		at(6, function()
			-- a tenth of a second later
			e.x, e.y = 10, 20
			e:readSyncManual(buffer({ 90, 20, 40 }))
			assert.equal(e.updateSpacing, 100)
		end)
		at(9, function()
			e:interpolate()
			assert.equal({ e.rotation, e.x, e.y }, { 45, 15, 30 })
		end)
		at(60, function()
			-- never past twice the step
			e:interpolate()
			assert.equal({ e.x, e.y }, { 30, 60 })
		end)
	end,

	["only a client's other entities interpolate"] = function()
		local net = Vars.net
		local e = Synced.create()
		e:readSyncManual(buffer({ 0, 10, 20 }))
		e:update()
		assert.equal(e.x, 0)
		net.activeField = true
		local ok, err = pcall(function()
			assert.truthy(net:client() and not net:server())
			e:update()
			assert.equal(e.x, 10)
			-- a server doesn't
			net.serverField = true
			assert.truthy(net:server() and not net:client())
			e.x = 0
			e:update()
			assert.equal(e.x, 0)
			-- a client tells its connection what it removed
			net.serverField = false
			local told: { number } = {}
			Vars.netClient = {
				addRemovedEntity = function(_: any, id: number)
					table.insert(told, id)
				end,
			}
			SyncComp.remove(e)
			assert.equal(told, { e.id })
		end)
		net.activeField, net.serverField = false, false
		Vars.netClient = nil
		assert.truthy(ok, err)
	end,

	["it joins the sync group, and a class upstream has no revisions of can't be saved"] = function()
		local e = Synced.create()
		e:add()
		assert.truthy(Groups.sync:getByID(e.id) == e)
		e:remove()
		assert.equal(Groups.sync:getByID(e.id), nil)
		for _, method in { "readSync", "writeSync", "read", "write" } do
			local ok, err = pcall(e[method], e, {
				s = function(): number
					return 0
				end,
			})
			assert.truthy(not ok and string.find(tostring(err), "Synced has no revisions", 1, true) ~= nil, method)
		end
	end,
}
