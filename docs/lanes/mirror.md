# The mirror lane: what a player sees, held to what the server has

About fifty lanes made the game fast. This one looks for what that broke on the clients. It finds faults, and makes nothing
faster.

## What nobody had held yet

`tools/soak` holds a client's world to the server's, but its clients have no screen (`Vars.renderer` does nothing), and none of
what `roblox/client/init.client.luau` turns on for a real one: `Turns` (`FarUnits`, `Turrets`, `Horizon`, `Shots`),
`Asks`, `PowerGraphs`, `Slow` and `Share`. `tools/play` has all of it, but only for the bases and the minutes that its scripts have.
So what a client leaves out or keeps was never held to the server over long games with everybody busy.

## The plan

1. `tools/mirror`: the soak's server and players, with clients that have those shortcuts and the real renderer.
2. After each stretch the players pause, and each client is held to the server (the soak's `hold`, and what is in view besides), to
   a client that joins then, and to itself: what it draws from what it kept, against the same moment drawn from nothing.
3. Each fault as the smallest world that shows it, in a spec, and then its fix.
