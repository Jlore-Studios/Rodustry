--!strict
-- Rodustry: original file (GPL-3.0).
-- A campaign as one buffer, for a host to keep (docs/API.md, "The campaign"): a zip as upstream's "export data" makes it
-- (SettingsMenuDialog.exportData), with settings.bin and the sectors' saves in it. Of the settings it has only what is the
-- campaign's, and only that is taken from one: a player's own export holds their name, their servers and more.
local Core: any = require("../core/arc/Core")
local Fi = require("../core/arc/files/Fi")
local File = require("../core/java/File")
local MockSettings: any = require("../core/arc/mock/MockSettings")
local Streams: any = require("../core/arc/util/io/Streams")
local Throwable = require("../core/java/Throwable")
local Time = require("../core/arc/util/Time")
local Vars: any = require("../core/Vars")
local ZipFile = require("../core/java/ZipFile")
local ZipOutputStream = require("../core/java/ZipOutputStream")

local CampaignState = {}

local SETTINGS, SAVES = "settings.bin", "saves/"

-- The keys that hold a campaign: UnlockableContent's, TechNode's, Sector's, Planet's, Universe's and Saves'.
local EXACT = { utimei = true, turn = true, ["last-sector-save"] = true, ["launch-resources-seq"] = true }
local KEYS = {
	"%-unlocked$",
	"^req%-",
	"%-s%-%d+%-info$",
	"%-campaign%-rules$",
	"%-campaign%-stats$",
	"%-last%-sector$",
	"^save%-sector%-",
}

local function isCampaigns(key: string): boolean
	if EXACT[key] then
		return true
	end
	for _, pattern in KEYS do
		if string.find(key, pattern) ~= nil then
			return true
		end
	end
	return false
end

local function fail(message: string): never
	error(`World: {message}`, 0)
end

local function readEntry(zip: any, entry: any): buffer
	local stream = zip:getInputStream(entry)
	local ok, result = pcall(Streams.copyBytes, stream)
	stream:close()
	if not ok then
		error(result, 0)
	end
	return result
end

-- Reads a state into Core.settings and the save directory, which are empty. The saves of planets that mayPlay doesn't let
-- in aren't put there, but returned by their names.
function CampaignState.read(data: any, mayPlay: (planet: string) -> boolean): { [string]: buffer }
	if type(data) ~= "buffer" then
		fail(`the campaign's state is a buffer, not a {type(data)}`)
	end
	local aside: { [string]: buffer } = {}
	local file = Fi.new("/tmp/campaign.zip")
	local ok, err: any = pcall(function()
		file:writeBytes(data, false)
		local zip = ZipFile.new(File.new("/tmp/campaign.zip"))
		local hasSettings = false
		for _, entry in zip:entries() do
			local path = entry:getName()
			if path == SETTINGS then
				hasSettings = true
				local values = Fi.new("/tmp/campaign-settings.bin")
				values:writeBytes(readEntry(zip, entry), false)
				Core.settings:loadValues(values)
				values:delete()
				continue
			end
			local name, planet = string.match(path, "^saves/(sector%-(.+)%-%d+%.msav)$")
			if name == nil or planet == nil then
				continue
			end
			local bytes = readEntry(zip, entry)
			if mayPlay(planet) then
				Vars.saveDirectory:child(name):writeBytes(bytes, false)
			else
				aside[name] = bytes
			end
		end
		zip:close()
		if not hasSettings then
			error("it has no settings.bin", 0)
		end
	end)
	file:delete()
	if not ok then
		fail(`the campaign's state can't be read: {Throwable.of(err :: any):getMessage() or tostring(err)}`)
	end
	local keys: { string } = Core.settings:keys()
	for _, key in table.clone(keys) do
		if not isCampaigns(key) then
			Core.settings:remove(key)
		end
	end
	return aside
end

-- The settings that are the campaign's, as a file's bytes.
local function settingsFile(): buffer
	local from, kept = Core.settings, MockSettings.new()
	for _, key, value in from.values do
		if isCampaigns(key) then
			kept.values:put(key, value)
			kept.numberTypes[key], kept.longs[key] = from.numberTypes[key], from.longs[key]
		end
	end
	local directory = Fi.new("/tmp/campaign-settings")
	kept:setDataDirectory(directory)
	-- No backup of a file that is gone in a moment.
	kept.lastBackupTime = Time.millis()
	kept:saveValues()
	local bytes = kept:getSettingsFile():readBytes()
	directory:deleteDirectory()
	return bytes
end

-- The state now: Core.settings, the save directory, and the saves that read() returned.
function CampaignState.write(aside: { [string]: buffer }): buffer
	local names: { string } = {}
	local saves: { [string]: buffer } = table.clone(aside)
	for _, save in Vars.saveDirectory:list() do
		-- not the backup that SaveIO keeps of each
		if string.match(save:name(), "^sector%-.+%-%d+%.msav$") ~= nil then
			saves[save:name()] = save:readBytes()
		end
	end
	for name in saves do
		table.insert(names, name)
	end
	table.sort(names)

	local file = Fi.new("/tmp/campaign.zip")
	local zip = ZipOutputStream.new(file:write(false, 2048))
	local function add(path: string, bytes: buffer?)
		local entry = ZipFile.ZipEntry.new(path)
		entry:setTime(Time.millis())
		zip:putNextEntry(entry)
		if bytes ~= nil then
			zip:write(bytes)
		end
		zip:closeEntry()
	end
	add(SETTINGS, settingsFile())
	add(SAVES)
	for _, name in names do
		add(SAVES .. name, saves[name])
	end
	zip:close()
	local data = file:readBytes()
	file:delete()
	return data
end

return table.freeze(CampaignState)
