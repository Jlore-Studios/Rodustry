--!strict
-- Rodustry: original file (GPL-3.0).
-- How Roblox lays what is on a part's top face. Its docs don't say. A picture of four colors showed it in Studio on
-- 2026-12-23, seen from above with -Z up the screen and +X to its right:
--
-- - A Decal and a Texture lie upside down. Their left top is at the face's +X +Z corner, their width runs to -X and
--   their height to -Z. A Texture's offset is into the image, from that corner.
-- - A SurfaceGui lies a quarter turn counterclockwise. Its left top is at the face's -X +Z corner, its width runs along
--   the part's Z, to -Z, and its height along the part's X, to +X.
--
-- So a part is turned by these for its picture to have its top toward -Z, and one with a SurfaceGui has the picture's
-- width along its Z.
local TopFace = {}

-- Around +Y, in radians.
TopFace.IMAGE_TURN = math.pi
TopFace.GUI_TURN = -math.pi / 2
TopFace.IMAGE = CFrame.Angles(0, TopFace.IMAGE_TURN, 0)
TopFace.GUI = CFrame.Angles(0, TopFace.GUI_TURN, 0)

return TopFace
