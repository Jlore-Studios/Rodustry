--!strict
-- Rodustry: original file (GPL-3.0).
-- Writes tests/roblox/saves/campaign-v0.1.8.json: what a server of the release v0.1.8 has in its data store, once a campaign with a base on each of two
-- sectors was played there. To be run in a checkout of that tag, with this file and keptcampaigns.luau in it: lune run tests/roblox/oldcampaign
--
-- --read FILE [OUT] has whatever release this is run in go on with such a file instead, prints what it finds there and what files it saves in turn,
-- and writes its own data store to OUT.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local campaigns = require("./campaigns")
local keptcampaigns = require("./keptcampaigns")

local FILE = "tests/roblox/saves/campaign-v0.1.8.json"

if process.args[1] == "--read" then
	local file = serde.decode("json", fs.readFile(process.args[2]))
	local count, files = keptcampaigns.goesOn(file.data)
	print(serde.encode("json", { count = count, files = files }))
	if process.args[3] ~= nil then
		fs.writeFile(process.args[3], serde.encode("json", { data = file.data }))
	end
	process.exit(0)
end

local data: any
campaigns.setup(function(it: any)
	it.start(campaigns.campaign(it))
	local ana = it.enter("ana")
	it.beat(2)
	campaigns.capture()
	keptcampaigns.base()
	campaigns.capture()
	it.beat(2)
	ana.link:send({ type = "research", content = "conveyor" })
	ana.link:send(campaigns.LAUNCH)
	ana.link:send({ type = "connectConfirm" })
	it.beat(2)
	keptcampaigns.base()
	ana.link:send({ type = "research", content = "junction" })
	it.beat(5)
	it.server:stop()
	data = it.data
end)()
local saved = serde.encode("json", data)
-- v0.1.8's own save is of the tick before, while this file is compared with one of the same.
local count, _, files = keptcampaigns.goesOn(serde.decode("json", saved))
fs.writeFile(FILE, serde.encode("json", { data = serde.decode("json", saved), count = count, files = files }))
print(FILE, #saved, serde.encode("json", count), serde.encode("json", files))
