--!strict
-- Rodustry: derived from Arc arc-core/test/math/IntersectorTest.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: JUnit's asserts are assert's; it has no tests, as upstream.

-- Arc's IntersectorTest holds only a helper and no @Test, so this holds the helper and no tests. Intersector's own
-- spec (tests/core/arc/math/geom/Intersector.spec.luau) tests the class.

local assert = require("../../../assert")
local Mathf = require("../../../../src/core/arc/math/Mathf")

-- Compares two triangles for equality. Triangles must have the same winding, but may begin with different vertex.
-- Values are epsilon compared, with default tolerance. Triangles are assumed to be valid triangles - no duplicate
-- vertices. base and comp are float[]s (Luau arrays): Java's base[b] is base[b + 1].
-- selene: allow(unused_variable)
local function triangleEquals(base: { number }, baseOffset: number, stride: number, comp: { number }): boolean
	assert.truthy(stride >= 3)
	assert.truthy(#base - baseOffset >= 9)
	assert.equal(#comp, 9)

	local offset = -1
	-- Find first comp vertex in base triangle
	for i = 0, 2 do
		local b = baseOffset + i * stride
		if
			Mathf.equal(base[b + 1], comp[1])
			and Mathf.equal(base[b + 2], comp[2])
			and Mathf.equal(base[b + 3], comp[3])
		then
			offset = i
			break
		end
	end
	assert.truthy(offset ~= -1, "Triangles do not have common first vertex.")
	-- Compare vertices
	for i = 0, 2 do
		local b = baseOffset + ((offset + i) * stride) % (3 * stride)
		local c = i * stride
		if
			not Mathf.equal(base[b + 1], comp[c + 1])
			or not Mathf.equal(base[b + 2], comp[c + 2])
			or not Mathf.equal(base[b + 3], comp[c + 3])
		then
			return false
		end
	end
	return true
end

return {}
