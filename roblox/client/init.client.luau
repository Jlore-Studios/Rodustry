--!strict
-- Rodustry: original file (GPL-3.0).
-- The demo place's client entry (demo.project.json). M16 turns it into the top-down camera, the renderer, input and
-- the UI. Until then it proves the client loads the port.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Rodustry = require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("api")) :: any

print(`Rodustry demo client: porting Mindustry {Rodustry.upstream.MINDUSTRY_TAG}`)
