--!strict
-- Rodustry: original file (GPL-3.0).
-- Less detail while frames come late, and all of it again once there is time. What is left out is the dust of steps, the
-- smoke of shots and spent casings: small, short, many, and nobody aims by them. In a large fight they are a sixth of all
-- that is drawn. Upstream's setting "effects" leaves out every effect, for good.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local Fx = require(core:WaitForChild("content"):WaitForChild("Fx")) :: any

local Detail = {}

-- One of so many of each effect is made, from the first step on: with fewer frames a second than late, until there are
-- more than fine.
local STEPS = {
	{ of = 2, late = 30, fine = 34 },
	{ of = 4, late = 25, fine = 28 },
}
-- How long, in seconds, the frames are looked at, and the longest that one counts for: a world that loads isn't late.
local LOOKED, LONGEST = 1, 0.1

local SMALL = {
	"unitLandSmall",
	"crawlDust",
	"shootSmallSmoke",
	"shootBigSmoke",
	"shootBigSmoke2",
	"casing1",
	"casing2",
	"casing3",
	"casing4",
}

-- How many of each there would have been.
local counts: { [any]: number } = {}
-- A frame's length of late, in seconds.
local length = 1 / 60
-- The step it is at, 0 for all detail.
local step = 0

function Detail.reset()
	table.clear(counts)
	for _, name in SMALL do
		counts[Fx[name]] = 0
	end
	length, step = 1 / 60, 0
end

-- A frame took so many seconds.
function Detail.frame(seconds: number)
	seconds = math.min(seconds, LONGEST)
	length += (seconds - length) * math.min(seconds / LOOKED, 1)
	while step < #STEPS and length > 1 / STEPS[step + 1].late do
		step += 1
	end
	while step > 0 and length < 1 / STEPS[step].fine do
		step -= 1
	end
end

function Detail.step(): number
	return step
end

-- Effect.spares: whether an effect is left out.
function Detail.spares(effect: any): boolean
	if step == 0 then
		return false
	end
	local count = counts[effect]
	if count == nil then
		return false
	end
	counts[effect] = count + 1
	return count % STEPS[step].of ~= 0
end

return Detail
