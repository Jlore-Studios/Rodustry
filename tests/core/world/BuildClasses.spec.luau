--!strict
-- Rodustry: original file (GPL-3.0).
-- BuildClasses (src/core/world/BuildClasses.luau) against upstream's Java files, and what it does: a block class whose
-- Java version declares a building that isn't ported errors, and never makes its superclass's building.

local fs = require("@lune/fs")
local assert = require("../../assert")

local Block = require("../../../src/core/world/Block")
local BuildClasses = require("../../../src/core/world/BuildClasses")
local Building = require("../../../src/core/entities/Building")
local Vars = require("../../../src/core/Vars")

local ROOT = "upstream/mindustry/core/src/mindustry/world/blocks"

-- Every Java file under dir that declares a class extending a building class: its path from ROOT, and the class.
local function scan(dir: string, found: { [string]: string })
	for _, entry in fs.readDir(`{ROOT}{dir}`) do
		local path = `{dir}/{entry}`
		if fs.isDir(`{ROOT}{path}`) then
			scan(path, found)
			continue
		end
		local text = fs.readFile(`{ROOT}{path}`)
		for name, rest in string.gmatch(text, "class (%w+)([^{\n]*)") do
			-- without its type parameters, which can hold an extends of their own
			local parent = string.match(string.gsub(rest, "%b<>", ""), "^ extends ([%w.]+)")
			if parent ~= nil and (string.match(parent, "Build$") or string.match(parent, "Building$")) then
				local key = string.gsub(string.sub(path, 2), "%.java$", "")
				assert.equal(found[key], nil, `{key} declares two building classes`)
				found[key] = name
			end
		end
	end
end

return {
	["the list is upstream's"] = function()
		local found: { [string]: string } = {}
		scan("", found)
		local count = 0
		for path, name in found do
			count += 1
			assert.equal(BuildClasses.names[path], name, path)
		end
		for path in BuildClasses.names do
			assert.truthy(found[path] ~= nil, path)
		end
		assert.truthy(count > 100, "the scan read the Java files")
	end,

	["every listed block has its building ported under Java's name, or errors"] = function()
		local oldState, oldContent = Vars.state, Vars.content
		Vars.init()
		local ok, err = pcall(function()
			for path, name in BuildClasses.names do
				local class = (require :: any)(`../../../src/core/world/blocks/{path}`)
				assert.equal(BuildClasses.of(class), name)
				local block = setmetatable({}, class) :: any
				Block.initBuilding(block)
				local declared = rawget(class, "buildClass")
				if declared == nil then
					assert.errors(function()
						block:newBuilding()
					end, `not yet ported ({name})`)
				else
					assert.equal(class[name], declared, path)
					assert.truthy(Building.instanceOf(setmetatable({}, declared)), path)
				end
			end
		end)
		Vars.state, Vars.content = oldState, oldContent
		if not ok then
			error(err, 0)
		end
	end,

	["a block class that declares none isn't listed"] = function()
		assert.equal(BuildClasses.of(Block), nil)
		assert.equal(BuildClasses.of(require("../../../src/core/world/blocks/environment/Floor")), nil)
	end,
}
