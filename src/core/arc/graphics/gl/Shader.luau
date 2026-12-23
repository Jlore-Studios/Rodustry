--!strict
-- Rodustry: original file (GPL-3.0).
-- A shader, in the place of Arc's gl/Shader (tracker reason gl-rendering): a name, which says which program it is, and the
-- numbers that the drawing code sets on it, its uniforms, by their names. A host draws by them. There is no GLSL here.
--
-- A uniform is a number, or a Luau array of them: a matrix has 16, a column after another, as Mat3D.val does. They stay
-- set until they are set again, as OpenGL's do. snapshot() is the shader as it is now, which a mesh's step holds.
local Shader = {}
Shader.__index = Shader

export type Shader = any

-- parameters: the fields of an upstream subclass (Shaders), which its apply() makes uniforms from.
function Shader.new(name: string, parameters: { [string]: any }?): Shader
	local self: any = parameters or {}
	self.name = name
	self.uniforms = {}
	return setmetatable(self, Shader)
end

-- Makes this the program that draws, for GL.
function Shader.bind(_self: Shader) end

-- Sets the uniforms that come from the shader's parameters. A shader with any has its own.
function Shader.apply(_self: Shader) end

-- setUniformf(name, value), with 1 to 4 numbers, or a Vec3.
function Shader.setUniformf(self: Shader, name: string, a: any, ...: number)
	if type(a) == "table" then
		self.uniforms[name] = { a.x, a.y, a.z }
	elseif select("#", ...) > 0 then
		self.uniforms[name] = { a, ... }
	else
		self.uniforms[name] = a
	end
end

function Shader.setUniformi(self: Shader, name: string, value: number)
	self.uniforms[name] = value
end

function Shader.setUniformMatrix4(self: Shader, name: string, values: { number })
	self.uniforms[name] = table.clone(values)
end

-- What the uniforms are now: { name, uniforms }. Setting one makes a new value, so the values are shared.
function Shader.snapshot(self: Shader): any
	return { name = self.name, uniforms = table.clone(self.uniforms) }
end

function Shader.dispose(_self: Shader) end

return Shader
