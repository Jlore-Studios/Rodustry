--!strict
-- Rodustry: derived from Arc arc-core/src/arc/ApplicationListener.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an interface's default methods, to inherit or copy.

-- An ApplicationListener is called when the Application is created, resumed, rendering, paused or destroyed. All methods
-- are called on the main loop.
--
-- Every method has a default that does nothing. A listener that extends nothing else is a class whose metatable is this
-- one (setmetatable(Foo, ApplicationListener)); one that extends another class copies the methods it doesn't define
-- (CLAUDE.md, rule 3).
-- @author mzechner
local ApplicationListener = {}
ApplicationListener.__index = ApplicationListener

-- Called when the Application is first created. Only gets called if the application is created before the listener is
-- added.
function ApplicationListener.init(_self: any) end

-- Called when the Application is resized. This can happen at any point during a non-paused state but will never happen
-- before a call to init(). The size is in pixels.
function ApplicationListener.resize(_self: any, _width: number, _height: number) end

-- Called when the Application should update itself.
function ApplicationListener.update(_self: any) end

-- Called when the Application is paused, usually when it's not active or visible on screen. An Application is also
-- paused before it is destroyed.
function ApplicationListener.pause(_self: any) end

-- Called when the Application is resumed from a paused state, usually when it regains focus.
function ApplicationListener.resume(_self: any) end

-- Called when the Application is destroyed. Preceded by a call to pause().
function ApplicationListener.dispose(_self: any) end

-- Called when the applications exits gracefully, either through Core.app:exit() or through a window closing. Never
-- called after a crash, unlike dispose().
function ApplicationListener.exit(_self: any) end

-- Called when an external file is dropped into the window, e.g from the desktop.
function ApplicationListener.fileDropped(_self: any, _file: any) end

return table.freeze(ApplicationListener)
