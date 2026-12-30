--!strict
-- Rodustry: original file (GPL-3.0).
-- How the game runs for the players of a place, which their clients count (roblox/client/FrameReport) and the place hears as the event
-- "frameReport" (docs/API.md, "How it runs for your players"). Only with Server.start's option frameReport: { seconds?, shows? }.
--
--   FrameReport.check(options.frameReport)                                              errors if it can't be
--   FrameReport.new(options.frameReport, { tell = function(player, report) ... end, clock = os.clock }):serve()
--
-- A client says it of itself, so it may be made up, but it is one of few things: names and steps from a list, and numbers that go together. What
-- isn't, or comes too often, is dropped without a word. The remote is there only if the place wants reports, and a client that finds none counts nothing.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Report =
	require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("api"):WaitForChild("FrameReport")) :: any
local RateLimit = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("RateLimit")) :: any

local FrameReport = {}
FrameReport.__index = FrameReport

-- A RemoteEvent of ReplicatedStorage, whose attributes Seconds and Shows are the option.
FrameReport.REMOTE = "RodustryFrameReport"
-- How many seconds are between two reports of a client's if the place doesn't say, and at least.
FrameReport.SECONDS = 60
-- A client may send two in that time, one of them as it leaves what ran badly. So many may come at once, if the network held them up.
FrameReport.BURST = 3

export type Options = { seconds: number?, shows: boolean? }
export type Host = {
	-- Hears what a player's client says. report: src/api/FrameReport's.
	tell: (player: Player, report: any) -> (),
	clock: () -> number,
}

export type FrameReport = typeof(setmetatable(
	{} :: { seconds: number, shows: boolean, host: Host, limit: any },
	FrameReport
))

function FrameReport.check(options: any)
	for name, value in options do
		if name == "seconds" then
			if type(value) ~= "number" or not (value >= FrameReport.SECONDS and value < math.huge) then
				error(`Rodustry: the "seconds" of "frameReport" are a number from {FrameReport.SECONDS}`, 0)
			end
		elseif name == "shows" then
			if type(value) ~= "boolean" then
				error(`Rodustry: "shows" of "frameReport" is true or false`, 0)
			end
		else
			error(`Rodustry: "frameReport" has no "{tostring(name)}"`, 0)
		end
	end
end

function FrameReport.new(options: Options, host: Host): FrameReport
	local seconds = options.seconds or FrameReport.SECONDS
	return setmetatable({
		seconds = seconds,
		shows = options.shows == true,
		host = host,
		limit = RateLimit.new(FrameReport.BURST, 2 / seconds),
	}, FrameReport)
end

function FrameReport.take(self: FrameReport, player: Player, data: unknown)
	-- One that is wrong counts too.
	if not self.limit:take(player, 1, self.host.clock()) or type(data) ~= "buffer" or player.Parent == nil then
		return
	end
	-- With what a client had no room for the last time, and a minute for one that was held up.
	local report = Report.read(data, self.seconds * 2 + 60)
	if report ~= nil then
		self.host.tell(player, report)
	end
end

function FrameReport.serve(self: FrameReport)
	local remote = Instance.new("RemoteEvent")
	remote.Name = FrameReport.REMOTE
	remote:SetAttribute("Seconds", self.seconds)
	remote:SetAttribute("Shows", self.shows)
	remote.OnServerEvent:Connect(function(player: Player, data: unknown)
		self:take(player, data)
	end)
	remote.Parent = ReplicatedStorage
end

return FrameReport
