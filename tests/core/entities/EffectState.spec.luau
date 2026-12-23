--!strict
-- Rodustry: original file (GPL-3.0).
-- EffectState (src/core/entities/EffectState.luau) against Java's (data/upstream/vectors/entity-base.json): an
-- assembled class through its whole life, following a parent (ChildComp) and timing out (TimedComp). Then what a pool
-- does to it.

local assert = require("../../assert")
local entities = require("../../entities")
local EffectState = require("../../../src/core/entities/EffectState")
local EntityProcess = require("../../../src/core/entities/EntityProcess")
local Groups = require("../../../src/core/gen/Groups")
local Num = require("../../../src/core/java/Num")
local PosComp = require("../../../src/core/entities/comp/PosComp")
local PosTeam = require("../../../src/core/entities/PosTeam")
local RotComp = require("../../../src/core/entities/comp/RotComp")

local vectors = entities.vectors("base")

local Turning = EntityProcess.define({ name = "Turning", value = { PosComp, RotComp }, excludeGroups = { "all" } })

-- A state row ends with whether it is added and how many entities Groups.draw and Groups.effect gained.
local function check(e: any, row: { number }, draw: number, effect: number, label: string)
	entities.same({
		e.x,
		e.y,
		e.rotation,
		e.offsetX,
		e.offsetY,
		e.offsetPos,
		e.offsetRot,
		e.time,
		e:fin(),
		e:fout(),
		e:fout(0.30000001192092896),
		e:fslope(),
		e:finpow(),
		e:foutpow(),
		e:finpowdown(),
		e:foutpowdown(),
		e:isAdded(),
	}, { table.unpack(row, 1, 17) }, label)
	assert.equal({ Groups.draw:size() - draw, Groups.effect:size() - effect }, { row[18], row[19] }, label)
end

return {
	["follows its parent and times out as Java's does"] = function()
		for i, steps in vectors.children do
			local draw, effect = Groups.draw:size(), Groups.effect:size()
			local first = steps[1]
			local parent: any = if first[1] == 1 then Turning.create() else PosTeam.create()
			local e = EffectState.create()
			parent:set(entities.floats({ first[3], first[4] }))
			if first[1] == 1 then
				parent.rotation = entities.float(first[5])
			end
			e.x, e.y, e.rotation, e.lifetime = entities.floats({ table.unpack(first, 6, 9) })
			e.rotWithParent = first[10] == 1
			e.parent = if first[2] == 1 then parent else nil
			e:add()
			-- adding it again does nothing
			e:add()
			check(e, steps[2], draw, effect, `effect {i}, added`)
			for j = 3, #steps do
				local input, want = steps[j][1], steps[j][2]
				local delta, px, py, turn = entities.floats(input)
				parent.x, parent.y = px, py
				if first[1] == 1 then
					parent.rotation = Num.f32(parent.rotation + turn)
				end
				entities.withDelta(delta, function()
					e:update()
				end)
				check(e, want, draw, effect, `effect {i}, step {j - 2}`)
			end
			if e:isAdded() then
				e:remove()
			end
		end
		Groups.updatePooling()
	end,

	["a removed effect is freed on the next update, and its reset clears it"] = function()
		local e = EffectState.create()
		local id = e.id
		e.x, e.time, e.lifetime, e.data, e.parent = 5, 2, 3, "data", PosTeam.create()
		e.color:set(1, 0, 0, 1)
		local color = e.color
		e:add()
		assert.equal(e.index__effect, Groups.effect:size() - 1)
		e:remove()
		assert.equal(e.index__effect, -1)
		assert.equal(e.x, 5, "until the next update it keeps its state")
		Groups.updatePooling()
		assert.equal({ e.x, e.time, e.lifetime, e.added }, { 0, 0, 0, false } :: { any })
		assert.equal({ e.data == nil, e.parent == nil }, { true, true })
		assert.truthy(e.id > id, "a reset takes a new id")
		assert.truthy(e.color == color and e.color.g == 0, "a reset leaves objects as they are, as Java's does")
		assert.truthy(EffectState.create() == e, "the pool hands it out again")
		e.x = 5
		Groups.updatePooling()
		assert.equal(e.x, 5, "it is freed once")
	end,

	["it knows its components and its class"] = function()
		local e = EffectState.create()
		assert.truthy(EntityProcess.is(e, "ChildComp") and EntityProcess.is(e, "PosComp"))
		assert.truthy(not EntityProcess.is(e, "UnitComp") and not EntityProcess.is(5, "PosComp"))
		assert.truthy(EffectState.instanceOf(e) and not PosTeam.instanceOf(e))
		assert.equal({ e:classId(), e:serialize() }, { 9, false } :: { any })
	end,
}
