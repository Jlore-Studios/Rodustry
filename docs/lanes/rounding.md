# Lane: rounding

See [LANES.md](../LANES.md). What it costs that Java's float has 32 bits and Luau's number 64: `Num.f32` and each module's own `f32`, interpreted, since
Roblox runs no native code at the moment.

## Measuring

```sh
. tools/env.sh
lune run tools/rounding serpulo-27                 # how many roundings an update of a server has, by file. --by line for lines
lune run tools/rounding fight                      # any world of the bench, or `UNITS=401 lune run tools/rounding crowd`
lune run tools/rounding/ways                       # what one costs, in each way that Luau has
```

The counts are the same in each run. What a change saves is `bench/pair`'s and `tools/bases/pair`'s to say.

## What was found

Roundings in an update of one tick on a server (2026-12-25): the bench's `fight` 72,600, sector 27 92,100 (200 to 260 ticks after landing), a crowd of 401 units 201,800.

What one takes, interpreted, in ns:

| | ns |
|---|---|
| `Num.f32(x)` | 46 |
| `local f32 = Num.f32`, called | 41 |
| a local function with `vector.create(x, 0, 0).x`, which the compiler puts in place | 22 to 26 |
| **the same with `(x * vector.one).x`** | 12.6 |
| `buffer.writef32` and `readf32` | 24.5 |
| `string.pack` and `unpack` | 167 |
