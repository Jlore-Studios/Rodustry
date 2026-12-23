--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/Tmp.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: static fields are the module's fields.

-- Shared temporaries, for a method to use and leave as garbage: never hold one across a call that may use it too.
local Bezier = require("../math/geom/Bezier")
local Circle = require("../math/geom/Circle")
local Color = require("../graphics/Color")
local Mat = require("../math/Mat")
local Point2 = require("../math/geom/Point2")
local Rect = require("../math/geom/Rect")
local TextureRegion = require("../graphics/g2d/TextureRegion")
local Vec2 = require("../math/geom/Vec2")
local Vec3 = require("../math/geom/Vec3")

local Tmp = {
	v1 = Vec2.new(),
	v2 = Vec2.new(),
	v3 = Vec2.new(),
	v4 = Vec2.new(),
	v5 = Vec2.new(),
	v6 = Vec2.new(),

	v31 = Vec3.new(),
	v32 = Vec3.new(),
	v33 = Vec3.new(),
	v34 = Vec3.new(),

	r1 = Rect.new(),
	r2 = Rect.new(),
	r3 = Rect.new(),

	cr1 = Circle.new(),
	cr2 = Circle.new(),
	cr3 = Circle.new(),

	t1 = Vec2.new(),

	c1 = Color.new(),
	c2 = Color.new(),
	c3 = Color.new(),
	c4 = Color.new(),

	p1 = Point2.new(),
	p2 = Point2.new(),
	p3 = Point2.new(),

	m1 = Mat.new(),
	m2 = Mat.new(),
	m3 = Mat.new(),
	m4 = Mat.new(),

	bz2 = Bezier.new(),
	bz3 = Bezier.new(),

	tr1 = TextureRegion.new(),
	tr2 = TextureRegion.new(),
}

return Tmp
