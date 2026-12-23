--!strict
-- Rodustry: original file (GPL-3.0).
-- settleClasses: a class gets what it inherits, from the nearest class above it, and nothing else about it changes. That
-- a game plays the same with settled classes is for the bench's worlds to show (bench/baseline.json). No spec settles the
-- port's own classes: specs share a process, and some replace a method of Building or Block.
local Api = require("../../src/api")
local assert = require("../assert")
local settle = require("../../src/api/settle")
local Vars = require("../../src/core/Vars")

local function class(parent: any?): any
	local made: any = if parent == nil then {} else setmetatable({}, parent)
	made.__index = made
	return made
end

local function returns(value: string): () -> string
	return function(): string
		return value
	end
end

return {
	["a class gets the methods it inherits, the nearest one of each"] = function()
		local top = class()
		top.far, top.near, top.own = returns("top"), returns("top"), returns("top")
		local middle = class(top)
		middle.near = returns("middle")
		local bottom = class(middle)
		bottom.own = returns("bottom")
		settle.class(bottom)
		for name, want in { far = "top", near = "middle", own = "bottom" } do
			assert.equal((rawget(bottom, name) :: any)(), want, name)
			assert.equal(setmetatable({}, bottom)[name](), want, name)
		end
		assert.equal(rawget(middle, "far"), nil, "the class above is as it was")
		assert.equal(getmetatable(bottom), middle)
	end,

	["a field, a metamethod and a marker stay in the class that has them"] = function()
		local top = class()
		top.size, top.buildClass = 3, class()
		top.__tostring = returns("top")
		top[top] = returns("marker")
		local bottom = class(top)
		settle.class(bottom)
		assert.equal(rawget(bottom, "size"), nil)
		assert.equal(rawget(bottom, "buildClass"), nil)
		assert.equal(rawget(bottom, "__tostring"), nil)
		assert.equal(rawget(bottom, top), nil)
		assert.equal(bottom.size, 3, "and is still inherited")
	end,

	["of content, the classes of blocks, their buildings and their consumers"] = function()
		local Build, Consume, Block = class(), class(), class()
		Build.a, Consume.b, Block.c = returns("a"), returns("b"), returns("c")
		local WallBuild, ConsumeItems, Wall = class(Build), class(Consume), class(Block)
		-- A subclass that declares no building's class has its parent's.
		Wall.buildClass = WallBuild
		local Door = class(Wall)
		local OwnBuild = class(Build)
		settle.content({
			blocks = function(): any
				return {
					setmetatable({ consumers = { setmetatable({}, ConsumeItems) } }, Door),
					setmetatable({ consumers = {}, buildClass = OwnBuild }, Door),
				}
			end,
		})
		assert.truthy(rawget(WallBuild, "a") and rawget(OwnBuild, "a"))
		assert.truthy(rawget(ConsumeItems, "b"))
		assert.truthy(rawget(Door, "c"))
	end,

	["without a world there is nothing to settle"] = function()
		local content = Vars.content
		Vars.content = nil :: any
		local ok, err = pcall(Api.settleClasses)
		Vars.content = content
		assert.equal(ok, false)
		assert.truthy(string.find(tostring(err), "there is no world yet", 1, true))
	end,
}
