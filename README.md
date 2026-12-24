# Roblox's API list, as selene saves it

`roblox.yml` is what [selene](https://github.com/Kampfkarren/selene) 0.32.0 makes of Roblox's public API dump
(`selene generate-roblox-std`). It holds the names, arguments and deprecations of Roblox's own functions, and nothing of
Rodustry's.

selene fetches that dump itself and trusts only its own certificates, so behind a proxy it can't. There, take this copy:

```sh
mkdir -p ~/.cache/selene
curl -fsSL https://raw.githubusercontent.com/Jlore-Studios/Rodustry/selene-roblox-std/roblox.yml -o ~/.cache/selene/roblox.yml
(cd roblox && selene .)
```

CI's runners have no such proxy, so CI lints with the newest list.
