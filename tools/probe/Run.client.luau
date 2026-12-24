--!strict
-- Rodustry: original file (GPL-3.0).
-- Runs the probes that workspace's attribute Probes names, one after the other ("Standing Moving"; all without it, and none for ""), and prints
-- a table for each. The tables stay in the attributes of ReplicatedStorage.Probe, by the probe's name, and its Done says that all are.
--# selene: allow(undefined_variable)
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local folder = ReplicatedStorage:WaitForChild("Probe")
local probes = folder:WaitForChild("probes")
local wanted = workspace:GetAttribute("Probes") or "Looks Order Standing Moving Parked Properties Flags Counts Replay"
task.wait(3)
for name in string.gmatch(wanted :: string, "%a+") do
	folder:SetAttribute("Now", name)
	local ok, result: any = pcall(function(): any
		return (require(probes:WaitForChild(name)) :: any)()
	end)
	folder:SetAttribute(name, if ok then result.text else `FAILED: {result}`)
	if not ok then
		warn(name, result)
	end
	if name == "Looks" or name == "Order" then
		-- Somebody takes a picture of it.
		task.wait(20)
		local looks = workspace:FindFirstChild("ProbeLooks")
		if looks ~= nil then
			looks:Destroy()
		end
	end
end
folder:SetAttribute("Done", true)
