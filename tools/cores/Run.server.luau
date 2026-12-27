--!strict
-- Rodustry: original file (GPL-3.0).
-- tools/cores: the probe on a server, a few seconds after it started.
--# selene: allow(undefined_variable)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local folder = ReplicatedStorage:WaitForChild("CoresProbe")
local probe = require(folder:WaitForChild("Probe") :: any) :: any
task.wait(5)
probe("Server", script:GetActor(), folder:WaitForChild("ServerHand"))
