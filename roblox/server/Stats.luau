--!strict
-- Rodustry: original file (GPL-3.0).
-- The few short values with names that a place gives a player (Server.setStats): in the list of players, and as `leaderstats` on
-- the Player, which Roblox's own list and other scripts read.
--
--   Stats.check(stats)            errors with what is wrong with them
--   Stats.set(player, stats)      nil or none takes them away
--
-- A place that makes `leaderstats` itself keeps what is in it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Title = require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("net"):WaitForChild("Title")) :: any

local Stats = {}

Stats.MOST = 4
-- What Roblox's list looks for.
Stats.FOLDER = "leaderstats"
-- The largest whole number that Luau's have none beside: above it they are no IntValues.
local WHOLE = 2 ^ 53

export type Stat = { name: string, value: number | string }

-- The values that this made for each player, in their order.
local made: { [Player]: { any } } = setmetatable({}, { __mode = "k" }) :: any

function Stats.check(stats: any)
	if stats == nil then
		return
	elseif type(stats) ~= "table" then
		error("stats is a list of { name, value }", 0)
	end
	local count, names = 0, {}
	for key in stats do
		count += 1
		if type(key) ~= "number" then
			error(`stats is a list of \{ name, value }, and has no "{tostring(key)}"`, 0)
		end
	end
	if count > Stats.MOST or count ~= #stats then
		error(`stats is a list of {Stats.MOST} at most`, 0)
	end
	for _, stat in stats do
		if type(stat) ~= "table" then
			error("stats is a list of { name, value }", 0)
		end
		local value = stat.value
		local wrong = Title.wrong(stat.name, "a stat's name")
		if wrong == nil and type(value) == "number" then
			wrong = if value ~= value or math.abs(value) == math.huge then `{stat.name} is no number` else nil
		elseif wrong == nil then
			wrong = Title.wrong(value, `{stat.name}, if it is no number,`)
		end
		if wrong == nil and names[stat.name] then
			wrong = `there are two stats named {stat.name}`
		end
		if wrong ~= nil then
			error(wrong, 0)
		end
		names[stat.name] = true
	end
end

local function classOf(value: number | string): string
	if type(value) == "string" then
		return "StringValue"
	end
	return if value % 1 == 0 and math.abs(value) <= WHOLE then "IntValue" else "NumberValue"
end

function Stats.set(player: Player, stats: { Stat }?)
	local want: { Stat } = if stats ~= nil then stats else {}
	local have: { any } = if made[player] ~= nil then made[player] else {}
	local folder: any = player:FindFirstChild(Stats.FOLDER)
	-- The same values with other numbers in them are changed where they are, so that no list has to begin anew.
	local same = #want == #have
	for i, stat in want do
		local value = have[i]
		same = same
			and value.Name == stat.name
			and value.ClassName == classOf(stat.value)
			and value.Parent ~= nil
			and value.Parent == folder
	end
	if same then
		for i, stat in want do
			have[i].Value = stat.value
		end
		return
	end
	for _, value in have do
		value:Destroy()
	end
	local values = {}
	if #want > 0 then
		local into: any = folder
		if into == nil then
			into = Instance.new("Folder")
			into.Name = Stats.FOLDER
		end
		for i, stat in want do
			local value: any = Instance.new(classOf(stat.value) :: any)
			value.Name = stat.name
			value.Value = stat.value
			value.Parent = into
			values[i] = value
		end
		-- Last, so that whoever finds it finds all of them.
		into.Parent = player
	elseif folder ~= nil and #have > 0 and #folder:GetChildren() == 0 then
		folder:Destroy()
	end
	made[player] = if #values > 0 then values else nil :: any
end

return table.freeze(Stats)
