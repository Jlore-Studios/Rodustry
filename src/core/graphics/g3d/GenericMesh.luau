--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/g3d/GenericMesh.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an interface: its type.

-- What a planet can be drawn as: render(params, projection, transform) and dispose().
export type GenericMesh = {
	render: (self: any, params: any, projection: any, transform: any) -> (),
	dispose: (self: any) -> (),
}

return table.freeze({})
