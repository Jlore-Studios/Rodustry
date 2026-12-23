--!strict
-- Rodustry: derived from Arc arc-core/src/arc/Core.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a table whose fields a host sets.

-- Global references to all of Arc's core modules. All but bundle and executor are nil until a host, or a test, sets them:
-- Core.app = MyApplication.new(). Read them through the table each time (Core.app, not a local copy at load).
local I18NBundle = require("./util/I18NBundle")
local OS = require("./util/OS")
local Threads = require("./util/Threads")

local Core = {}

Core.app = nil :: any
-- The window's size and frame times: an object with upstream Graphics' methods (getWidth, getHeight).
Core.graphics = nil :: any
-- The audio player. A headless game's is a MockAudio.
Core.audio = nil :: any
Core.input = nil :: any
Core.files = nil :: any
Core.settings = nil :: any

Core.bundle = I18NBundle.createEmptyBundle()
Core.camera = nil :: any
-- What Draw draws into: src/view/DrawList, or nil.
Core.batch = nil :: any
Core.scene = nil :: any
Core.assets = nil :: any
Core.atlas = nil :: any
Core.executor = Threads.executor("Main Executor", OS.cores)

-- OpenGL, which the port has none of: these stay nil.
Core.gl = nil :: any
Core.gl20 = nil :: any
Core.gl30 = nil :: any

return Core
