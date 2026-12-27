--!strict
-- Rodustry: original file (GPL-3.0).
-- tools/cores: the probe on a client, once the server's is done: in Studio both have the same processor. It prints the server's answers too, so that
-- a player of a published place has both in the developer console (F9).
--# selene: allow(undefined_variable)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local folder = ReplicatedStorage:WaitForChild("CoresProbe")
local probe = require(folder:WaitForChild("Probe") :: any) :: any
local began = os.clock()
while folder:GetAttribute("ServerDone") == nil and os.clock() - began < 180 do
	task.wait(0.5)
end
print(folder:GetAttribute("Server") or "cores: the server's probe isn't done after 180 s")
task.wait(2)
probe("Client", script:GetActor(), folder:WaitForChild("ClientHand"))
