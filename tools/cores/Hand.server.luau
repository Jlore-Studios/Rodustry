--!strict
-- Rodustry: original file (GPL-3.0).
-- tools/cores: an Actor's script on a server. Probe copies the Actor and gives it a number.
--# selene: allow(undefined_variable)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local actor = script:GetActor() :: Actor
local hand = require(ReplicatedStorage:WaitForChild("CoresProbe"):WaitForChild("Hand") :: any) :: any
hand(actor, actor:GetAttribute("Id"))
