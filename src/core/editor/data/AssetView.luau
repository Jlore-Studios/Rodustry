--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/data/AssetView.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a type for the interface.

-- How MapAssetsDialog shows one kind of asset: a class that has these two methods.
export type AssetView = {
	build: (self: any, diag: any, list: any) -> (),
	buildButtons: (self: any, diag: any, buttons: any) -> (),
	[any]: any,
}

return table.freeze({})
