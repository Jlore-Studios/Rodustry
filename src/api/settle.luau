--!strict
-- Rodustry: original file (GPL-3.0).
-- Gives the classes of the blocks, their buildings and their consumers a copy of every method they inherit.
--
-- A call on an object finds a method of its own class at once. One of a class further up is looked for in each class on
-- the way, by a slower path, native code or not, and a building is four or five classes deep. Java's classes do the same
-- when they load: a class's table of methods has the inherited ones.
--
-- After this, a method that is put into a parent class no longer reaches the classes below it. So it isn't done on its
-- own: a server asks for it once its first world is there, and a test, which may replace a method, doesn't.

type Class = { [any]: any }

-- Copies into a class what it inherits, from the nearest class that has it. Fields stay where they are, since a class
-- can hold what tells it from its parent (Block's buildClass).
local function settleClass(class: Class)
	local parent = getmetatable(class :: any)
	while type(parent) == "table" and rawget(parent, "__index") == parent do
		for name, value in next, parent :: Class do
			if
				type(value) == "function"
				and type(name) == "string"
				and string.sub(name, 1, 2) ~= "__"
				and rawget(class, name) == nil
			then
				class[name] = value
			end
		end
		parent = getmetatable(parent)
	end
end

local settle = {}

settle.class = settleClass

-- The classes of all content that is loaded. What was done before is done again at no cost to what it does.
function settle.content(content: any)
	local done: { [any]: boolean } = {}
	local function once(class: any)
		if type(class) == "table" and rawget(class, "__index") == class and not table.isfrozen(class) then
			if not done[class] then
				done[class] = true
				settleClass(class)
			end
		end
	end
	for _, block in content:blocks() do
		local class = getmetatable(block)
		once(class)
		-- The building's class is the one that this class or the nearest above it declares.
		once(rawget(block, "buildClass"))
		while type(class) == "table" do
			local declared = rawget(class, "buildClass")
			if declared ~= nil then
				once(declared)
				break
			end
			class = getmetatable(class)
		end
		for _, consumer in block.consumers do
			once(getmetatable(consumer))
		end
	end
end

return table.freeze(settle)
