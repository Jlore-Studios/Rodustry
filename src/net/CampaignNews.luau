--!strict
-- Rodustry: original file (GPL-3.0).
-- How a server that plays a campaign tells its owners' clients what is in it (docs/API.md, "The campaign"), so that they
-- have upstream's own screens for it: the settings that hold the campaign (CampaignContent), as they change, and which
-- sectors have a save. It goes as upstream's packet for what is a server's own, clientBinaryPacketReliable. No other client
-- is sent any, as none of upstream's knows more of the host's campaign than the sector and what is researched.
local ByteArrayInputStream = require("../core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../core/java/ByteArrayOutputStream")
local DataInputStream = require("../core/java/DataInputStream")
local DataOutputStream = require("../core/java/DataOutputStream")

local CampaignNews = {}

CampaignNews.TYPE = "rodustry-campaign"

-- A packet's byte[] has a length of 16 bits. Each has a byte before it: whether more follow.
local MOST = 30000
local LAST, MORE = 0, 1

local BOOLEAN, NUMBER, TEXT, BYTES = 0, 1, 2, 3

-- A setting. A number has the type that Settings keeps for it.
export type Setting = { key: string, value: any, number: number? }
-- A sector with a save, and for how many milliseconds it was played.
export type Save = { planet: string, id: number, played: number }

-- A sector.
export type Place = { planet: string, id: number }

export type News = {
	-- whether this is all there is, and not what has changed
	whole: boolean,
	-- the campaign's planets
	planets: { string },
	saves: { Save },
	settings: { Setting },
	-- the settings that are gone
	removed: { string },
	-- the sectors that enemies have just come to
	invaded: { Place }?,
}

local function writeSetting(out: any, setting: Setting)
	local value = setting.value
	out:writeUTF(setting.key)
	if type(value) == "boolean" then
		out:writeByte(BOOLEAN)
		out:writeBoolean(value)
	elseif type(value) == "number" then
		out:writeByte(NUMBER)
		out:writeByte(setting.number)
		out:writeDouble(value)
	elseif type(value) == "string" then
		out:writeByte(TEXT)
		out:writeUTF(value)
	else
		out:writeByte(BYTES)
		out:writeInt(buffer.len(value))
		out:write(value)
	end
end

local function readSetting(from: any): Setting
	local key, kind = from:readUTF(), from:readByte()
	if kind == BOOLEAN then
		return { key = key, value = from:readBoolean() }
	elseif kind == NUMBER then
		local number = from:readByte()
		return { key = key, value = from:readDouble(), number = number }
	elseif kind == TEXT then
		return { key = key, value = from:readUTF() }
	elseif kind ~= BYTES then
		error(`CampaignNews: a setting of kind {kind}`)
	end
	local bytes = buffer.create(from:readInt())
	from:readFully(bytes)
	return { key = key, value = bytes }
end

local function writeAll<T>(out: any, all: { T }, write: (out: any, one: T) -> ())
	out:writeInt(#all)
	for _, one in all do
		write(out, one)
	end
end

local function readAll<T>(from: any, read: (from: any) -> T): { T }
	local all: { T } = {}
	for i = 1, from:readInt() do
		all[i] = read(from)
	end
	return all
end

local function writeText(out: any, text: string)
	out:writeUTF(text)
end

local function readText(from: any): string
	return from:readUTF()
end

-- The contents of the packets that say it, in order.
function CampaignNews.write(news: News): { buffer }
	local bytes = ByteArrayOutputStream.new()
	local out: any = DataOutputStream.new(bytes)
	out:writeBoolean(news.whole)
	writeAll(out, news.planets, writeText)
	writeAll(out, news.saves, function(to: any, save: Save)
		to:writeUTF(save.planet)
		to:writeInt(save.id)
		to:writeDouble(save.played)
	end)
	writeAll(out, news.settings, writeSetting)
	writeAll(out, news.removed, writeText)
	writeAll(out, news.invaded or {}, function(to: any, place: Place)
		to:writeUTF(place.planet)
		to:writeInt(place.id)
	end)

	local all: buffer = bytes:toByteArray()
	local packets: { buffer }, size = {}, buffer.len(all)
	for from = 0, size - 1, MOST do
		local count = math.min(MOST, size - from)
		local packet = buffer.create(count + 1)
		buffer.writeu8(packet, 0, if from + count < size then MORE else LAST)
		buffer.copy(packet, 1, all, from, count)
		table.insert(packets, packet)
	end
	return packets
end

-- As they were sent: nothing, for no places.
local function none(places: { Place }): { Place }?
	return if #places == 0 then nil else places
end

-- Puts together what came in parts. Give it each packet's contents: it returns the news once they are whole.
function CampaignNews.reader(): (packet: buffer) -> News?
	local parts: { string } = {}
	return function(packet: buffer): News?
		table.insert(parts, buffer.readstring(packet, 1, buffer.len(packet) - 1))
		if buffer.readu8(packet, 0) == MORE then
			return nil
		end
		local from: any = DataInputStream.new(ByteArrayInputStream.new(buffer.fromstring(table.concat(parts))))
		parts = {}
		return {
			whole = from:readBoolean(),
			planets = readAll(from, readText),
			saves = readAll(from, function(of: any): Save
				return { planet = of:readUTF(), id = of:readInt(), played = of:readDouble() }
			end),
			settings = readAll(from, readSetting),
			removed = readAll(from, readText),
			invaded = none(readAll(from, function(of: any): Place
				return { planet = of:readUTF(), id = of:readInt() }
			end)),
		}
	end
end

return table.freeze(CampaignNews)
