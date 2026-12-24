--!strict
-- Rodustry: original file (GPL-3.0).
-- tools/sounds against a stand-in for Roblox's Assets API, which answers as its documentation says, and for upstream's files.
local serde = require("@lune/serde")

local assert = require("../assert")
local lib = require("../../tools/sounds/lib")

local ASSETS, MADE = lib.ASSETS, lib.MADE

-- A WAV file as tools/sounds/made writes it, of samples that are all value, or fade out at the end.
local function wav(count: number, value: number, ends: boolean?): string
	local out = buffer.create(44 + count * 2)
	buffer.writestring(out, 0, "RIFF")
	buffer.writeu32(out, 4, 36 + count * 2)
	buffer.writestring(out, 8, "WAVEfmt ")
	buffer.writeu32(out, 16, 16)
	buffer.writeu16(out, 20, 1)
	buffer.writeu16(out, 22, 1)
	buffer.writeu32(out, 24, lib.RATE)
	buffer.writeu32(out, 28, lib.RATE * 2)
	buffer.writeu16(out, 32, 2)
	buffer.writeu16(out, 34, 16)
	buffer.writestring(out, 36, "data")
	buffer.writeu32(out, 40, count * 2)
	for i = 0, count - 1 do
		buffer.writei16(out, 44 + i * 2, if ends and i >= count - 100 then 0 else value + i % 10)
	end
	return buffer.tostring(out)
end

-- The first and the last page of an Ogg Vorbis file.
local function ogg(rate: number, samples: number, more: string?): string
	local first = buffer.create(28 + 16)
	buffer.writestring(first, 0, "OggS")
	buffer.writestring(first, 28, "\1vorbis")
	buffer.writeu8(first, 39, 2)
	buffer.writeu32(first, 40, rate)
	local last = buffer.create(27)
	buffer.writestring(last, 0, "OggS")
	buffer.writeu32(last, 6, samples)
	return buffer.tostring(first) .. (more or "") .. buffer.tostring(last)
end

local function hash(bytes: string): string
	return serde.hash("sha256", bytes)
end

local function term(file: string, use: string, bytes: string): any
	return { file = file, use = use, author = "Anuke", license = "GPL-3.0", source = "He said so", sha256 = hash(bytes) }
end

local function cloud(files: { [string]: string }): any
	local self: any = { posts = {}, asked = {}, logged = {}, saves = 0, saved = nil, answers = {}, convert = true }
	self.host = {
		request = function(request: any): any
			local ready = table.remove(self.answers, 1)
			if ready == "stop" then
				error("stopped")
			end
			if request.method == "POST" then
				if ready ~= nil then
					return ready
				end
				table.insert(self.posts, request)
				return { statusCode = 200, body = `\{"path":"operations/op{#self.posts}"}`, headers = {} }
			end
			table.insert(self.asked, request.url)
			if ready ~= nil then
				return ready
			end
			local number = string.match(request.url, "op(%d+)$")
			local result = `\{"assetId":"90{number}","moderationResult":\{"moderationState":"Approved"}}`
			return { statusCode = 200, body = `\{"done":true,"response":{result}}`, headers = {} }
		end,
		read = function(path: string): string
			return files[path]
		end,
		exists = function(path: string): boolean
			return files[path] ~= nil
		end,
		hash = hash,
		wait = function() end,
		log = function(text: string)
			table.insert(self.logged, text)
		end,
		save = function(known: any)
			self.saved = serde.encode("json", known)
			self.saves += 1
		end,
		loops = function(name: string): boolean
			return name == "door"
		end,
		convert = function(): string?
			return if self.convert then wav(441, 3000, true) else nil
		end,
	}
	return self
end

local SONG = ogg(44100, 44100 * 60)
local EXPLOSION = "sounds/explosions/blockExplodeExplosive"

local function files(): { [string]: string }
	return {
		[ASSETS .. "music/menu.ogg"] = SONG,
		[ASSETS .. "music/land.ogg"] = SONG,
		[ASSETS .. "music/boss1.ogg"] = ogg(96000, 96000),
		[ASSETS .. EXPLOSION .. ".ogg"] = "theirs",
		[ASSETS .. "sounds/block/click.ogg"] = "another's",
		[ASSETS .. "sounds/block/coreLand.ogg"] = "another's",
		[MADE .. "click.wav"] = wav(4410, 5000, true),
		[MADE .. "door.wav"] = wav(8820, 7),
		[MADE .. "shootDuo.wav"] = wav(2205, 9000, true),
		[MADE .. "blockExplodeExplosive.wav"] = wav(4410, 5000, true),
	}
end

local function terms(): { any }
	return {
		term("music/menu", "yes", SONG),
		term("music/land", "unknown", SONG),
		term("music/boss1", "yes", ogg(96000, 96000)),
		term(EXPLOSION, "yes", "theirs"),
		term("sounds/block/click", "unknown", "another's"),
		term("sounds/block/coreLand", "no", "another's"),
	}
end

local USER = { kind = "user" :: "user", id = "12" }
local tests: { [string]: () -> () } = {}

tests["the effects go many into a file, a folder of theirs each, and a track by itself"] = function()
	local set = cloud(files())
	local out, lacking = lib.files(set.host, terms())
	local names = {}
	for _, file in out do
		table.insert(names, file.name)
	end
	assert.equal(names, { "block", "explosions", "shoot", "music/menu" })
	assert.equal(#lacking, 1, "the track that is too fine for Roblox is named")
	assert.truthy(string.find(lacking[1], "boss1", 1, true))

	local block = out[1]
	assert.equal(#block.parts, 2)
	local click, door = block.parts[1], block.parts[2]
	assert.equal(click.name, "sounds/block/click")
	assert.equal(click.by, nil)
	assert.near(click.from :: number, 0.25, 1e-9)
	assert.near(click.seconds, 0.1, 1e-9)
	assert.near(door.from :: number, 0.25 + 0.1 + 0.5, 1e-9)
	-- What is there is the sound itself, with silence around it.
	local samples = lib.samples("block", block.bytes)
	assert.near(buffer.len(samples) / 2 / lib.RATE, block.seconds, 1e-9)
	local first = math.round(click.from :: number * lib.RATE)
	assert.equal(buffer.readi16(samples, first * 2 - 2), 0)
	assert.equal(buffer.readi16(samples, first * 2), 5000)
	assert.equal(buffer.readi16(samples, first * 2 + 14), 5007)
	assert.equal(buffer.readi16(samples, (first + 4410) * 2), 0)
	-- Around one that goes round is itself, however quiet it is there.
	first = math.round(door.from :: number * lib.RATE)
	assert.equal(buffer.readi16(samples, first * 2 - 2), 16)
	assert.equal(buffer.readi16(samples, first * 2 - 4), 15)
	assert.equal(buffer.readi16(samples, first * 2), 7)
	assert.equal(buffer.readi16(samples, (first + 8820) * 2), 7)
	assert.equal(buffer.readi16(samples, (first + 8820) * 2 + 2), 8)

	assert.equal(out[4].bytes, SONG, "a track is upstream's file, as it is")
	assert.equal(out[4].parts, { { name = "music/menu", seconds = 60, by = "Anuke, GPL-3.0" } })
end

tests["nothing but a yes of upstream's gets into a pack"] = function()
	local set = cloud(files())
	local wanted = terms()
	for _, entry in wanted do
		entry.use = "unknown"
	end
	for _, file in lib.files(set.host, wanted) do
		assert.equal(file.ending, "wav")
		for _, part in file.parts do
			assert.equal(part.by, nil)
		end
	end
	-- Nor another version of a file that may be used.
	local changed = files()
	changed[ASSETS .. "music/menu.ogg"] = ogg(44100, 44100 * 60, "someone's engines")
	local out, lacking = lib.files(cloud(changed).host, terms())
	assert.equal(out[#out].name, "shoot")
	assert.truthy(string.find(table.concat(lacking, "\n"), "music/menu: not the file", 1, true))
end

tests["one of upstream's effects takes the made one's place, and gives it back where ffmpeg isn't"] = function()
	local set = cloud(files())
	local part = lib.files(set.host, terms())[2].parts[1]
	assert.equal(part.name, EXPLOSION)
	assert.equal(part.by, "Anuke, GPL-3.0")
	assert.near(part.seconds, 0.01, 1e-9)
	set.convert = false
	local out, lacking = lib.files(set.host, terms())
	assert.equal(out[2].parts[1].by, nil)
	assert.near(out[2].parts[1].seconds, 0.1, 1e-9)
	assert.truthy(string.find(table.concat(lacking, "\n"), "ffmpeg", 1, true))
end

tests["a sheet ends before Roblox's limits, and a file no sheet takes is an error"] = function()
	local all = files()
	-- Two of 130 seconds: 23 MB.
	all[MADE .. "click.wav"], all[MADE .. "door.wav"] = wav(130 * 44100, 1, true), wav(130 * 44100, 2, true)
	local out = lib.files(cloud(all).host, {})
	assert.equal(out[1].name, "block")
	assert.equal(out[2].name, "block2")
	for _, file in out do
		assert.truthy(#file.bytes <= lib.MOST_BYTES and file.seconds <= lib.MOST_SECONDS)
	end
	assert.errors(function()
		lib.samples("x", "no sound at all")
	end, "no WAV")
	local stereo = buffer.fromstring(wav(100, 1))
	buffer.writeu16(stereo, 22, 2)
	assert.errors(function()
		lib.samples("x", buffer.tostring(stereo))
	end, "one channel")
	assert.errors(function()
		lib.ogg("x", wav(100, 1))
	end, "no Ogg")
end

tests["it uploads each file once, as the API asks for it, and the key is written nowhere"] = function()
	local set = cloud(files())
	local out = lib.files(set.host, terms())
	local known: lib.Known = {}
	assert.equal(lib.run(set.host, "secret", USER, out, known), 4)
	assert.equal(#set.posts, 4)
	local post = set.posts[4]
	assert.equal(post.url, "https://apis.roblox.com/assets/v1/assets")
	assert.equal(post.headers["x-api-key"], "secret")
	assert.truthy(string.find(post.body, "Content-Type: audio/ogg\r\n\r\n" .. SONG .. "\r\n--", 1, true))
	local request = serde.decode("json", string.match(post.body, "\r\n\r\n({.-})\r\n") :: string)
	assert.equal(request.assetType, "Audio")
	assert.equal(request.creationContext, { creator = { userId = "12" } })
	assert.truthy(string.find(request.description, "Anuke, GPL-3.0", 1, true))
	assert.truthy(string.find(set.posts[1].body, "Content-Type: audio/wav", 1, true))
	assert.truthy(string.find(lib.body({ kind = "group", id = "7" }, out[1], "x"), '{"groupId":"7"}', 1, true))

	local module, named = lib.module(set.host, out, known)
	assert.equal(named, 5)
	assert.truthy(string.find(module, "\nsounds/block/door 901 0.85 0.2\n", 1, true), module)
	assert.truthy(string.find(module, "\nmusic/menu 904 - 60 Anuke, GPL-3.0\n", 1, true), module)
	for _, text in { module, set.saved, table.concat(set.logged, "\n"), lib.page(out) } do
		assert.equal(string.find(text, "secret", 1, true), nil)
	end
	-- Again, from what is saved: nothing is new.
	known = lib.known(set.saved)
	assert.equal(lib.run(set.host, "secret", USER, out, known), 0)
	assert.equal(#set.posts, 4)
	assert.equal(lib.module(set.host, out, known), module)
end

tests["stopped while Roblox is at a file, it asks for that one again and doesn't upload it twice"] = function()
	local set = cloud(files())
	local out = lib.files(set.host, terms())
	local request = set.host.request
	set.host.request = function(asked: any): any
		if asked.method == "GET" then
			error("stopped")
		end
		return request(asked)
	end
	assert.errors(function()
		lib.run(set.host, "secret", USER, out, {})
	end, "stopped")
	assert.equal(#set.posts, 1)
	set.host.request = request
	local known = lib.known(set.saved)
	assert.equal(#lib.pending(set.host, out, known), 4)
	assert.equal(lib.run(set.host, "secret", USER, out, known), 4)
	assert.equal(#set.posts, 4)
	assert.truthy(string.find(set.asked[1], "operations/op1", 1, true))
	-- An operation that Roblox has forgotten is begun anew.
	known[out[1] and hash(out[1].bytes)] = { name = "block", operation = "operations/old" }
	set.answers = { { statusCode = 404, body = "gone", headers = {} } }
	assert.equal(lib.run(set.host, "secret", USER, out, known), 1)
	assert.equal(#set.posts, 5)
end

tests["what Roblox refuses is silent, and isn't uploaded over and over"] = function()
	local set = cloud(files())
	local out = lib.files(set.host, terms())
	local known: lib.Known = {}
	local ok = { statusCode = 200, body = '{"path":"operations/op9"}', headers = {} }
	set.answers = {
		ok,
		{
			statusCode = 200,
			body = '{"done":true,"response":{"assetId":"5","moderationResult":{"moderationState":"Rejected"}}}',
			headers = {},
		},
		ok,
		{ statusCode = 200, body = '{"done":true,"error":{"message":"too loud"}}', headers = {} },
	}
	assert.equal(lib.run(set.host, "secret", USER, out, known), 2)
	assert.equal(known[hash(out[1].bytes)].refused, "its moderators rejected it")
	assert.equal(known[hash(out[2].bytes)].refused, "too loud")
	local module = lib.module(set.host, out, known)
	assert.equal(string.find(module, "sounds/block", 1, true), nil)
	assert.equal(#lib.pending(set.host, out, known), 0)
	-- A key without the right to it stops at once.
	set.answers = { { statusCode = 403, body = "", headers = {} } }
	assert.errors(function()
		lib.run(set.host, "secret", USER, out, {})
	end, "refused the key")
end

return tests
