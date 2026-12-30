--!strict
-- Rodustry: original file (GPL-3.0).
-- Two results of the states side by side (docs/lanes/states.md):
--
--   lune run tools/states/compare before.txt after.txt     each is what a run printed, or a log with that in it
--   lune run tools/states/compare one.txt                  the two sides of a run that switched a flag
local fs = require("@lune/fs")
local process = require("@lune/process")

local json = require("../json") :: any
local Results = require("./Results")

local function read(path: string): Results.Result
	return Results.read(fs.readFile(path), json.decode)
end

if #process.args == 0 or #process.args > 2 then
	print("lune run tools/states/compare before.txt [after.txt]")
	process.exit(2)
end
local before = read(process.args[1])
local a, b = Results.sides(before)
if #process.args == 2 then
	local after = read(process.args[2])
	for _, what in { "viewport", "device", "graphics", "seconds" } do
		if before.about[what] ~= after.about[what] then
			print(`NOT THE SAME {what}: {before.about[what]} and {after.about[what]}`)
		end
	end
	print(`{before.about.label} and then {after.about.label}`)
	-- As each build is, whatever flag was switched beside.
	a, b = Results.sides(before) or before.rows, Results.sides(after) or after.rows
end
if a == nil or b == nil then
	error("this run switched no flag, so it has nothing to be compared with: give two files", 0)
end
for _, rows in { a, b } do
	if #rows > 0 and #rows[1].rounds < 4 then
		print("Fewer than 4 rounds: nothing can be told from so few.")
		break
	end
end
print(Results.versus(Results.compare(a, b)))
