--!strict
-- Rodustry: original file (GPL-3.0).
-- PhysicsComp with VelComp, HitboxComp, HealthComp and PosComp, assembled, against a Java unit's
-- (data/upstream/vectors/entity-base.json).

local assert = require("../../../assert")
local entities = require("../../../entities")
local EntityProcess = require("../../../../src/core/entities/EntityProcess")
local HealthComp = require("../../../../src/core/entities/comp/HealthComp")
local Num = require("../../../../src/core/java/Num")
local PhysicsComp = require("../../../../src/core/entities/comp/PhysicsComp")
local Rect = require("../../../../src/core/arc/math/geom/Rect")
local Vec2 = require("../../../../src/core/arc/math/geom/Vec2")
local World = require("../../../../src/core/core/World")

local vectors = entities.vectors("base")

local Body = EntityProcess.define({
	name = "Body",
	value = { PhysicsComp, HealthComp },
	excludeGroups = { "all" },
})

return {
	["impulses, moves, boxes, healing and distances are Java's"] = function()
		for i, body in vectors.bodies do
			local u = Body.create()
			local vx, vy, a, b, amount
			u.health, u.maxHealth, u.hitSize, vx, vy, u.x, u.y, a, b, amount = entities.floats(body[1])
			u.vel:set(vx, vy)
			entities.same({ u:healthf(), u:damaged(), u:mass(), u:moving() }, body[2], `body {i}`)

			local out = {}
			u:heal(amount)
			table.insert(out, u.health)
			u:healFract(Num.f32(a / 100))
			table.insert(out, u.health)
			u:impulse(a, b)
			table.insert(out, u.vel.x)
			table.insert(out, u.vel.y)
			u:impulseNet(Vec2.new(b, a))
			table.insert(out, u.vel.x)
			table.insert(out, u.vel.y)
			u:velAddNet(a, b)
			u:move(Num.f32(a / 7), Num.f32(b / 7))
			local tile, box = Rect.new(), Rect.new()
			u:hitboxTile(tile)
			u:hitbox(box)
			for _, value in
				{ u.vel.x, u.vel.y, u.x, u.y, tile.x, tile.y, tile.width, box.x, box.y, box.width } :: { any }
			do
				table.insert(out, value)
			end
			for _, value in { u:dst(a, b), u:angleTo(a, b), u:within(a, b, 250), u:dst2(a, b) } :: { any } do
				table.insert(out, value)
			end
			local want = body[3]
			entities.same(out, { table.unpack(want, 1, #want - 3) }, `body {i}, after`)
			assert.equal({ World.toTile(u.x), u:tileX(), u:tileY() }, { table.unpack(want, #want - 2) })

			u:heal()
			entities.same({ u.health }, body[4], `body {i}, healed`)
		end
	end,

	["the merged update moves, slows and fades as Java's does"] = function()
		for i, update in vectors.updates do
			local u = Body.create()
			local delta, vx, vy
			delta, u.hitTime, u.drag, vx, vy, u.x, u.y = entities.floats(update[1])
			u.vel:set(vx, vy)
			entities.withDelta(delta, function()
				u:update()
			end)
			entities.same({ u.hitTime, u.vel.x, u.vel.y, u.x, u.y }, update[2], `update {i}`)
		end
	end,

	["a body without a solidity passes anywhere"] = function()
		local u = Body.create()
		assert.equal({ u:ignoreSolids(), u:canPass(3, 4), u:canPassOn() }, { false, true, true })
	end,
}
