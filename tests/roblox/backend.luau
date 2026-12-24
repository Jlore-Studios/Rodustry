--!strict
-- Rodustry: original file (GPL-3.0).
-- A renderer's backend (roblox/client/render/Backend) that keeps each sprite's state and counts the calls.
local assert = require("../assert")

return function(): any
	local backend: any = { sprites = {}, calls = {} }
	local function count(name: string)
		backend.calls[name] = (backend.calls[name] or 0) + 1
	end
	function backend.create(_self: any, look: any): any
		count("create")
		local sprite = { look = look, shown = false, alive = true, flipX = false, flipY = false }
		table.insert(backend.sprites, sprite)
		return sprite
	end
	function backend.setSize(_self: any, sprite: any, width: number, height: number)
		count("size")
		sprite.width, sprite.height = width, height
	end
	function backend.setFlip(_self: any, sprite: any, x: boolean, y: boolean)
		count("flip")
		sprite.flipX, sprite.flipY = x, y
	end
	function backend.setLook(_self: any, sprite: any, look: any): boolean
		count("look")
		if backend.stiff then
			return false
		end
		sprite.look = look
		return true
	end
	function backend.setPart(_self: any, sprite: any, u: number, v: number, u2: number, v2: number)
		count("part")
		sprite.u, sprite.v, sprite.u2, sprite.v2 = u, v, u2, v2
	end
	function backend.setColor(_self: any, sprite: any, r: number, g: number, b: number, a: number)
		count("color")
		sprite.r, sprite.g, sprite.b, sprite.a = r, g, b, a
	end
	function backend.move(_self: any, sprites: { any }, placements: { number }, n: number)
		count("move")
		backend.calls.moved = (backend.calls.moved or 0) + n
		for i = 1, n do
			local s, at = sprites[i], (i - 1) * 4
			s.shown = true
			s.x, s.y, s.level, s.rotation = table.unpack(placements, at + 1, at + 4)
		end
	end
	function backend.hide(_self: any, sprite: any)
		count("hide")
		sprite.shown = false
	end
	function backend.destroy(_self: any, sprite: any)
		count("destroy")
		assert.truthy(sprite.alive, "destroyed twice")
		sprite.alive, sprite.shown = false, false
	end
	function backend.visible(): { any }
		local out = {}
		for _, sprite in backend.sprites do
			if sprite.shown then
				table.insert(out, sprite)
			end
		end
		return out
	end
	return backend
end
