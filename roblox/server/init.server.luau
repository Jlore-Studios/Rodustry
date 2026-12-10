--!strict
-- Rodustry: original file (GPL-3.0).
-- The demo place's server entry (demo.project.json). M16 turns it into the runner: a fixed 60 Hz step on Heartbeat,
-- the remotes and the world. Until then it proves the place loads the port.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Rodustry = require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("api")) :: any

print(`Rodustry demo server: porting Mindustry {Rodustry.upstream.MINDUSTRY_TAG}`)
