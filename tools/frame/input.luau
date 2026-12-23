--!strict
-- Rodustry: original file (GPL-3.0).
-- What a player's input costs in each frame: `lune run tools/frame/input`. For each state that a player can be in, how
-- long the handler's update and its drawing take, and how many sprites it draws. The modules load as the bench's do
-- (bench/loader): without that, each require inside a function takes 15 us or more in Lune, which Roblox doesn't.
local loader = require("../../bench/loader")

loader.new("server")("tools/frame/inputstates")
