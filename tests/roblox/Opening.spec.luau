--!strict
-- Rodustry: original file (GPL-3.0).
-- The loading screen's music (roblox/client/audio/Opening), by itself: when it begins, how it fades in, and what comes in its place.
-- MusicAlways.spec has it in a whole client.
local assert = require("../assert")
local Core = require("../../src/core/arc/Core") :: any
local host = require("./host")
local keep = require("../keep")

-- A Music that isn't on Roblox: arrives is after how many seconds of its playing it is heard, and nil for never.
local function newMusic(arrives: number?): any
	local self: any = { plays = false, volume = -1, passed = 0, began = 0 }
	function self.valid(): boolean
		return self.unread ~= true
	end
	function self.setLooping(_: any, on: boolean)
		self.loops = on
	end
	function self.setVolume(_: any, volume: number)
		self.volume = volume
	end
	function self.play()
		self.plays, self.began = self.missing ~= true, self.began + 1
	end
	function self.stop()
		self.plays, self.passed = false, 0
	end
	function self.isPlaying(): boolean
		return self.plays
	end
	function self.getPosition(): number
		return if self.plays and arrives ~= nil then math.max(self.passed - arrives, 0) else 0
	end
	return self
end

-- volume: the player's setting, nil on a first visit.
local function setup(musics: { [string]: any }, volume: number?): (any, (seconds: number, frame: number?) -> ())
	Core.assets = {
		getOrNull = function(_: any, name: string): any
			return musics[name]
		end,
	}
	Core.settings = {
		getInt = function(_: any, name: string, default: number): number
			assert.equal(name, "musicvol")
			return volume or default
		end,
	}
	local opening = host.new().load("roblox/client/audio/Opening").new()
	return opening,
		function(seconds: number, frame: number?)
			local each = frame or 0.1
			for _ = 1, math.round(seconds / each) do
				for _, music in musics do
					music.passed += if music.plays then each else 0
				end
				opening:update(each)
			end
		end
end

local function into(opening: any): any
	local got: any = nil
	opening:into({
		goesOnWith = function(_: any, music: any, fade: number)
			got = { music = music, fade = fade }
		end,
	})
	return got
end

return keep({ Core }, {
	["it begins with the first frame, fades in over two seconds once it is heard, and is handed over as it is"] = function()
		local menu = newMusic(1)
		local opening, pass = setup({ ["music/menu.ogg"] = menu })
		pass(0.1)
		assert.equal({ menu.plays, menu.loops, menu.volume }, { true, true, 0 } :: any)
		pass(1)
		assert.equal(menu.volume, 0)
		pass(1)
		assert.near(menu.volume, 0.5, 0.06)
		local got = into(opening)
		assert.equal(got.music, menu)
		assert.near(got.fade, menu.volume, 1e-9)
		pass(3)
		assert.equal({ menu.volume, menu.began }, { 1, 1 })
	end,

	["a frame that takes a second doesn't have it come at once"] = function()
		local menu = newMusic(0)
		local _, pass = setup({ ["music/menu.ogg"] = menu })
		pass(2, 1)
		assert.near(menu.volume, 0.125, 1e-9)
	end,

	["it is as loud as the player has it, and with the music off nothing is loaded"] = function()
		local menu = newMusic(0)
		local _, pass = setup({ ["music/menu.ogg"] = menu }, 30)
		pass(4)
		assert.near(menu.volume, 0.3, 1e-9)
		menu = newMusic(0)
		local opening
		opening, pass = setup({ ["music/menu.ogg"] = menu }, 0)
		pass(20)
		assert.equal(menu.began, 0)
		assert.equal(into(opening), nil)
	end,

	["one that the place hasn't, that never comes or that isn't read makes way for the launch's, and there is no third"] = function()
		for kind, waits in { missing = 0.5, late = 10.5, unread = 10.5 } do
			local menu, launch = newMusic(nil), newMusic(0)
			menu.missing, menu.unread = kind == "missing", kind == "unread"
			local opening, pass = setup({ ["music/menu.ogg"] = menu, ["music/launch.ogg"] = launch })
			pass(waits)
			assert.equal({ menu.plays, launch.plays }, { false, true }, kind)
			pass(3)
			assert.equal(into(opening).music, launch, kind)
			launch.plays = false
			pass(30)
			assert.equal({ menu.began <= 1, launch.began }, { true, 1 } :: any, kind)
			assert.equal(into(opening), nil, kind)
		end
	end,
})
