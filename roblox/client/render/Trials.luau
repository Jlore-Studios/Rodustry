--!strict
-- Rodustry: original file (GPL-3.0).
-- NOT TO BE MERGED: switches that say what of the world's picture Roblox's render thread spends its time on, in a running game. The picture
-- is wrong with most of them. In Studio, with the client's side shown, set workspace's attribute RodustryTrial:
--
--   ""            the game as it is
--   "run"         goes through all of them by itself, in turns, and prints two tables: some 5 minutes
--   "run prices"  a third table, some 5 minutes: what a change costs, by how many there are
--   "run stands"  the first table alone, "run told" the second
--
-- What stands. "still" holds the picture: Roblox is told nothing of the world, while the game goes on. Each of the others is with it, and
-- takes away one kind of what stands there, so that what it is less than "still" is Roblox's alone:
--
--   "still parked"     the parts that wait far below, out of sight, are out of the world
--   "still more"       MORE of those more: a Decal on a clear part each
--   "still sprites"    no Decals and plain parts in sight
--   "still decals"     the same parts in sight, without their Decals: clear parts with nothing on them
--   "still guis"       no units' bodies and letters: SurfaceGuis
--   "still floor"      no floor
--   "still world"      none of all these
--   "still interface"  no ScreenGuis
--   "still grading"    no effects on the whole screen
--
-- What is told. The game goes on, and Roblox isn't told one kind of change:
--
--   "moves", "sizes" (and which part of an image shows), "colors", "labels" (all that changes on units' bodies)
--
-- What a change costs. The picture is held, and in each frame so many of those in sight change a little, back and forth, too little to see:
--
--   "still move 400"     Decals and plain parts move, by one call. "all" in place of a number is every one
--   "still move 400 calls"     the same by 7 calls
--   "still size 200", "still cell 200", "still color 200"     their size, which part of the image shows, their color
--   "still body 100"     units' bodies move
--   "still label 10"     one label on each of so many bodies changes how clear it is
--   "still picture 10"   one label on each shows another part of its image
local Trials = {}

Trials.ATTRIBUTE = "RodustryTrial"
Trials.STANDS = {
	"still",
	"still parked",
	"still more",
	"still sprites",
	"still decals",
	"still guis",
	"still floor",
	"still world",
	"still interface",
	"still grading",
}
Trials.TOLD = { "", "still", "moves", "sizes", "colors", "labels" }
Trials.PRICES = {
	"still",
	"still move 50",
	"still move 400",
	"still move all",
	"still move 400 calls",
	"still parked move 400",
	"still size 200",
	"still cell 200",
	"still color 200",
	"still body 10",
	"still body all",
	"still label 10",
	"still label all",
	"still picture all",
}
-- How many more wait with "more".
Trials.MORE = 3000
local ROUNDS, SETTLE, SECONDS = 3, 2, 4
-- What stands for our script while the picture is held, in seconds: without it a frame could wait for the screen.
local SCRIPT = 0.01
-- What is lower than this waits (PartBackend's AWAY).
local BELOW = -5000
-- Those after which the sprites don't know any more what Roblox shows.
local TELLS = { "moves", "sizes", "colors", "labels" }

Trials.on = {} :: { [string]: boolean }
-- What the world was last made to be, and how many times that changed.
local names, version, applied = "", 0, 0
-- What gives back what was taken away.
local undo: { () -> () } = {}
-- What there was as the picture was held last.
Trials.counts = ""

-- From the next picture on.
function Trials.set(new: string)
	names = new
	version += 1
end

local function put(object: any, property: string, value: any)
	local before = object[property]
	object[property] = value
	table.insert(undo, function()
		object[property] = before
	end)
end

type Kinds = { parked: { any }, sprites: { any }, guis: { any } }

local function kindsOf(folder: any): Kinds
	local kinds: Kinds = { parked = {}, sprites = {}, guis = {} }
	for _, part in folder:GetChildren() do
		table.insert(
			if part.CFrame.Y < BELOW
				then kinds.parked
				elseif part:FindFirstChildOfClass("SurfaceGui") ~= nil then kinds.guis
				else kinds.sprites,
			part
		)
	end
	return kinds
end

-- What each frame does to the held picture, once in one way and once in the other.
local change: ((on: boolean) -> ())? = nil
local turn = false
-- How many calls "calls" moves by: as many as a picture of the game has.
local CALLS = 7

-- The first so many that `of` gives something for, by what it gives.
local function some(parts: { any }, most: number, of: (part: any) -> any): { any }
	local found = {}
	for _, part in parts do
		local it = if #found < most then of(part) else nil
		if it ~= nil then
			table.insert(found, it)
		end
	end
	return found
end

-- Has each frame give a property of these one of two values: what it is, and what `other` makes of that.
local function flips(objects: { any }, property: string, other: (value: any) -> any)
	local first, second = {}, {}
	for n, object in objects do
		first[n], second[n] = object[property], other(object[property])
	end
	change = function(on: boolean)
		local values = if on then second else first
		for n, object in objects do
			object[property] = values[n]
		end
	end
end

local function moving(parts: { any }, calls: number)
	local first, second, groups = {}, {}, {}
	for n = 1, calls do
		first[n], second[n], groups[n] = {}, {}, {}
	end
	for n, part in parts do
		local at = n % calls + 1
		table.insert(groups[at], part)
		table.insert(first[at], part.CFrame)
		-- A third of a pixel of the usual zoom.
		table.insert(second[at], part.CFrame + Vector3.new(0.005, 0, 0))
	end
	change = function(on: boolean)
		for n, group in groups do
			workspace:BulkMoveTo(group, if on then second[n] else first[n], Enum.BulkMoveMode.FireCFrameChanged)
		end
	end
end

local function changing(on: { [string]: boolean }, kinds: Kinds)
	local most = if on.all then math.huge else tonumber(string.match(names, "%d+")) or math.huge
	local function whole(part: any): any
		return part
	end
	local function decal(part: any): any
		return part:FindFirstChildOfClass("Decal")
	end
	local function label(part: any): any
		return part:FindFirstChildOfClass("SurfaceGui"):FindFirstChildOfClass("ImageLabel")
	end
	if on.move then
		moving(some(kinds.sprites, most, whole), if on.calls then CALLS else 1)
	elseif on.body then
		moving(some(kinds.guis, most, whole), 1)
	elseif on.size then
		flips(some(kinds.sprites, most, whole), "Size", function(size: any): any
			return size * Vector3.new(1.01, 1, 1)
		end)
	elseif on.cell then
		flips(some(kinds.sprites, most, decal), "UVOffset", function(offset: any): any
			return offset + Vector2.new(0.001, 0)
		end)
	elseif on.color then
		flips(some(kinds.sprites, most, decal), "Transparency", function(clear: any): any
			return if clear > 0.5 then clear - 0.02 else clear + 0.02
		end)
	elseif on.label then
		flips(some(kinds.guis, most, label), "ImageTransparency", function(clear: any): any
			return if clear > 0.5 then clear - 0.02 else clear + 0.02
		end)
	elseif on.picture then
		flips(some(kinds.guis, most, label), "ImageRectOffset", function(offset: any): any
			return offset + Vector2.new(1, 0)
		end)
	end
	turn = false
	if change ~= nil then
		table.insert(undo, function()
			(change :: any)(false)
			change = nil
		end)
	end
end

-- A frame of the screen's.
function Trials.step()
	if change ~= nil then
		turn = not turn
		change(turn)
	end
end

-- So many parts as those that wait, with the image of one that does.
local function more(folder: any, kinds: Kinds)
	local texture = ""
	for _, part in kinds.sprites do
		local decal = part:FindFirstChildOfClass("Decal")
		-- One that was made as the game runs has none.
		local ok, its = pcall(function(): any
			return decal.Texture
		end)
		if ok and its ~= "" then
			texture = its
			break
		end
	end
	local made: { any } = {}
	for n = 1, Trials.MORE do
		local part = Instance.new("Part")
		part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery, part.CastShadow = true, false, false, false, false
		part.Transparency = 1
		part.Size = Vector3.new(1, 0.001, 1)
		part.CFrame = CFrame.new(0, 2 * BELOW, 0)
		local decal = Instance.new("Decal")
		decal.Face = Enum.NormalId.Top
		decal.Texture = texture
		decal.Parent = part
		part.Parent = folder
		made[n] = part
	end
	table.insert(undo, function()
		for _, part in made do
			part:Destroy()
		end
	end)
end

local function away(objects: { any })
	for _, object in objects do
		put(object, "Parent", nil)
	end
end

-- Has the world be what was set last: WorldView calls it before a picture. sprites and floors are the folders of those. Returns whether the
-- picture is held, and whether the sprites have to be made anew.
function Trials.apply(sprites: any, floors: { any }): (boolean, boolean)
	if applied == version then
		return Trials.on.still == true, false
	end
	applied = version
	for n = #undo, 1, -1 do
		undo[n]()
	end
	table.clear(undo)
	local anew = false
	for _, name in TELLS do
		anew = anew or Trials.on[name] == true
	end
	local on: { [string]: boolean } = {}
	for name in string.gmatch(names, "%a+") do
		on[name] = true
	end
	Trials.on = on
	if not on.still then
		return false, anew
	end
	local kinds, chunks = kindsOf(sprites), 0
	for _, floor in floors do
		chunks += #floor:GetChildren()
	end
	Trials.counts =
		`{#kinds.sprites} Decals and plain parts in sight, {#kinds.guis} SurfaceGuis in sight, {#kinds.parked} parts that wait far below, {chunks} of the floor`
	changing(on, kinds)
	if on.more then
		more(sprites, kinds)
	end
	if on.parked then
		away(kinds.parked)
	end
	if on.sprites then
		away(kinds.sprites)
	end
	if on.guis then
		away(kinds.guis)
	end
	if on.decals then
		for _, part in kinds.sprites do
			away({ part:FindFirstChildWhichIsA("Decal") })
		end
	end
	if on.floor or on.world then
		away(floors)
	end
	if on.world then
		put(sprites, "Parent", nil)
	end
	if on.interface then
		local player: any = (game:GetService("Players") :: any).LocalPlayer
		for _, gui in player:WaitForChild("PlayerGui"):GetDescendants() do
			if gui:IsA("ScreenGui") then
				put(gui, "Enabled", false)
			end
		end
	end
	if on.grading then
		for _, effect in game:GetService("Lighting"):GetChildren() do
			if effect:IsA("PostEffect") then
				put(effect, "Enabled", false)
			end
		end
	end
	return true, false
end

type Row = { frames: { number }, sums: { [string]: number } }

-- Roblox's own numbers: what the column is called, its name there, and what it is times.
local STATS = {
	{ "render cpu", "RenderCPUFrameTime", 1000 },
	{ "render gpu", "RenderGPUFrameTime", 1000 },
	{ "draw calls", "SceneDrawcallCount", 1 },
	{ "of guis in the world", "UI3DDrawcallCount", 1 },
	{ "primitives", "PrimitivesCount", 1 },
	{ "that move", "MovingPrimitivesCount", 1 },
} :: { { any } }

local function stat(name: string): number
	local ok, value: any = pcall(function(): any
		return (game:GetService("Stats") :: any)[name]
	end)
	return if ok and type(value) == "number" then value else 0
end

local function timed(ways: { string }): string
	local RunService = game:GetService("RunService")
	local rows: { [string]: Row } = {}
	local before = ""
	for round = 1, ROUNDS do
		-- Every other round goes backwards, so that a computer that slows down is as unkind to all.
		for n = 1, #ways do
			local way = ways[if round % 2 == 1 then n else #ways + 1 - n]
			local row = rows[way] or { frames = {}, sums = {} }
			rows[way] = row
			Trials.set(way)
			local held = string.find(way, "still", 1, true) ~= nil
			local starts = os.clock() + SETTLE
			local last, ends = 0, starts + SECONDS
			repeat
				RunService.PreRender:Wait()
				local now = os.clock()
				if last > 0 then
					table.insert(row.frames, (now - last) * 1000)
					for _, column in STATS do
						row.sums[column[2]] = (row.sums[column[2]] or 0) + stat(column[2]) * column[3]
					end
				end
				last = if now >= starts then now else 0
				while held and os.clock() - now < SCRIPT do
				end
			until last >= ends
			if held and before == "" then
				before = Trials.counts
			end
		end
	end
	Trials.set("")
	local head, line = "| way | frames a second | ms a frame | 95 in 100 within |", "|---|---|---|---|"
	for _, column in STATS do
		head ..= ` {column[1]} |`
		line ..= "---|"
	end
	local lines = { `At first: {before}. At last: {Trials.counts}.`, head, line }
	for _, way in ways do
		local row = rows[way]
		local frames, sum = row.frames, 0
		for _, ms in frames do
			sum += ms
		end
		table.sort(frames)
		local n = math.max(1, #frames)
		local text = string.format(
			"| %s | %.1f | %.2f | %.2f |",
			if way == "" then "as it is" else way,
			1000 * n / math.max(sum, 1e-9),
			sum / n,
			frames[math.ceil(n * 0.95)] or 0
		)
		for _, column in STATS do
			text ..= string.format(if column[3] == 1 then " %.0f |" else " %.2f |", (row.sums[column[2]] or 0) / n)
		end
		table.insert(lines, text)
	end
	return table.concat(lines, "\n")
end

local function run(which: string)
	local told = {}
	-- What stands comes first: after a change that wasn't told the sprites are made anew, and then hardly any wait.
	for _, table_ in
		{
			{ name = "stands", ways = Trials.STANDS },
			{ name = "told", ways = Trials.TOLD },
			{ name = "prices", ways = Trials.PRICES },
		}
	do
		if (which == "run" and table_.name ~= "prices") or which == `run {table_.name}` then
			table.insert(told, timed(table_.ways))
			print(told[#told])
		end
	end
	workspace:SetAttribute("RodustryTrials", table.concat(told, "\n\n"))
end

local running = false
function Trials.follow()
	if (workspace :: any).GetAttributeChangedSignal == nil then
		-- Not Roblox's.
		return
	end
	game:GetService("RunService").PreRender:Connect(Trials.step)
	workspace:GetAttributeChangedSignal(Trials.ATTRIBUTE):Connect(function()
		local new = tostring(workspace:GetAttribute(Trials.ATTRIBUTE) or "")
		if running then
			return
		elseif string.sub(new, 1, 3) ~= "run" then
			Trials.set(new)
			return
		end
		running = true
		task.spawn(function()
			local ok, why: any = pcall(run :: any, new)
			running = false
			if not ok then
				Trials.set("")
				warn(`Trials: {why}`)
			end
		end)
	end)
end

return Trials
