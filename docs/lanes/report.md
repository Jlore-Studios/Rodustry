# Lane: report

See [LANES.md](../LANES.md). Frame times from players' devices, for a place that wants them: the option `frameReport` (docs/API.md, "How it runs for your players").

## Slices

1. `lane/fast-report-01-frames`: the option, the event and the line for a developer.
   - `src/api/FrameReport`: the states and steps, a histogram for each state, the bytes of a report, and the reading of them, which takes nothing on trust.
   - `roblox/client/FrameReport`: `follow(app, behind)` lays itself around `app.step`, if the server has the remote. A frame counts for what the client shows once its script
     is done, so the frame in which a dialog is made is the dialog's.
   - `roblox/server/FrameReport`: the remote `RodustryFrameReport` with the option as its attributes, made before the others, and at most two reports in `seconds`, three at once.
   - 22 mutants of the new lines each fail `tests/api/FrameReport.spec` or `tests/roblox/FrameReport.spec`.

## What it costs

`lune run tools/frame/report`, interpreted, 25 rounds of 2,000 frames by turns with empty ones, in a container: 1.8 microseconds a frame in a world without units, and
2.9 to 3.1 with 60 to 800 (all rounds from 1.7 to 4.5). No garbage: 0 KB after 20,000 frames, which `tests/roblox/FrameReport.spec` holds in the whole client. In Roblox two
reads of `Stats` come on top of that. Units are looked at 24 a frame, so a crowd costs no more than sixty, only later.

## What a script can read of a device

From Roblox's reference and its API dump (December 2026): `UserInputService.PreferredInput`, `GuiService.ViewportDisplaySize`, `Stats` (`RenderCPUFrameTime`, `RenderGPUFrameTime`,
`GetTotalMemoryUsageMb`), and `UserGameSettings.SavedQualityLevel`, which is what the player has set, `Automatic` for most. Closed to a game's scripts: the level that Roblox is at
(`RenderSettings.QualityLevel`, `UserGameSettings.GraphicsQualityLevel`), the limit of frames a second (`FramerateCap`), the platform (`GetPlatform`), and how much memory a device has.

## Open

- Nobody has seen it in Studio or on a phone yet: whether `WindowFocusReleased` comes on a phone as the app goes to the back, and which devices have no `RenderGPUFrameTime`.
- The seconds before the client's first own frame, while Roblox brings the place and runs its modules, aren't in `loading`.
