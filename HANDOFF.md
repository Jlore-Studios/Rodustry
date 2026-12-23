# Handoff

Where the port stands. Every session reads this first and updates it before it stops.

## Done

- M0 bootstrap: the license and notices, the upstream pin (Mindustry v160.8, Arc 7445105cd2), the toolchain
  (`rokit.toml`, `tools/install-tools.sh`), the Lune test runner, the purity, header, upstream and API specs, CI
  (`.github/workflows/ci.yml`), and the demo place (`demo.project.json`).

- M1 license audit: `LICENSES.md`. Code: Mindustry GPL-3.0, Arc Apache-2.0 (some Arc files carry their own notices,
  which derived files keep). Sprites, maps and translations: usable under GPL-3.0. **Sounds and music: unclear**
  (third-party freesound.org and OpenGameArt material, no per-file terms, no composer credits), so they stay out of
  every manifest until a person settles them. The main UI font and some icon glyphs are third-party too, but the Roblox
  UI doesn't need them.

- M2 (tracker, extractor, parity harness):
  - The tracker: `tools/tracker`, `port/status.json` and `PORT_STATUS.md`.
    - It lists 1,232 upstream files: Mindustry's code and its tests, and Arc's code and its tests.
    - Statuses: todo, partial, ported, tested, replaced, skip. It reads upstream's file list through `git ls-files`,
      so build output can't leak in.
    - It checks that each translation sits at the path upstream's file maps to (CLAUDE.md, rule 3), and that a
      partial port's header says so.
  - The content extractor: `tools/extract` writes `data/upstream/content`, 16 MB, as constructed and after init.
    - Effects and the tech trees are in files of their own.
    - Hash-ordered collections are sorted. Lambdas lose their addresses, and clock-seeded `Rand`s lose their state.
    - It runs twice and fails unless both runs match byte for byte. The `content` job regenerates the dump and fails
      on a stale one.
  - The parity harness: `tools/parity`, `parity/` (its README has the format) and `tools/upstream-test.sh`.
    - One scenario, `wave-countdown` (an empty map, 600 ticks, waves 1 to 5), agrees with real Mindustry.
    - Java's digests are committed in `parity/expected/`. The `test` job checks the port against them, and the
      `parity` job regenerates them from Java and fails if they changed.
  - First translations, enough for the countdown:
    - Ported and tested: Arc's `Events` and `Time` (upstream's `timers`, `manyTimers` and `longTimers` tests pass).
    - Partial: `Vars`, `GameState`, `Rules`, `EventType`, `Logic`, `ApplicationTests`. Each errors on what it lacks
      rather than diverging.
    - Helpers in `src/core/java`: `Num` (f32, idiv, imod, int32) and `JavaEnum`.

- M3 (foundations), in progress. Both of its "done when" items pass:
  - The exact `Rand`, on Java's long as 32-bit halves (`src/core/java/Long.luau`), matches every value Arc's Rand
    gives for eleven seeds.
    - The vectors are in `data/upstream/vectors/rand.json`, from `tools/extract/Vectors.java`.
  - zlib (`src/core/java/Zlib.luau`) inflates everything Java's Deflater wrote at levels 0, 1, 6 and 9
    (`data/upstream/vectors/zlib.json`).
    - What it deflates inflates back under both it and Lune's own zlib. Its deflate uses fixed Huffman codes, and
      stores what doesn't compress.
  - `tools/json.luau` reads JSON numbers exactly, where Lune's serde can be an ulp off. The tracker gained `set`.
  - Arc's math matches Java bit for bit, NaN, the infinities and -0 included. Each class replays the calls Java
    answered (`data/upstream/vectors/*.json`, from `Calls` in `tools/extract/Vectors.java`, through
    `tests/calls.luau`):
    - `Mathf`: its sine table, its constants, and 10,270 calls.
    - `Vec2`: 7,155 calls with Vec2s, other Positions and numbers.
    - `Position`'s and `Vector`'s default methods, and `Mathf.arrive`.
    - `Angles`: 6,000-odd calls, with every point it hands its consumers. `mouseAngle` is "Not yet ported": it reads
      `Core.camera` and `Core.input`, which the pure core doesn't have.
    - Arc's `MathfTest` and `Vector2Test` are ported (`tests/upstream/arc/math/`).
    - A mutation check proved the vectors catch a missing `f32` (Vec2.len, Angles.moveToward). Keep each class's
      inputs irregular (random floats), or a float step that happens to be exact hides a missing rounding.
  - Arc's math rounds every float step (`Num.f32`). CLAUDE.md (rule 3) and docs/PLAN.md say so, and CLAUDE.md now
    covers overloads by class (one method that dispatches as it runs), functional interfaces (Luau functions),
    interface defaults (copied into the class), and modules that use each other (a lazy require inside the method).
  - `Num` gained `toInt` (Java's `(int)`), `min` and `max` (Java's NaN and -0 rules), `floatToIntBits`,
    `floatToString` (Java 19+'s shortest form) and `parseFloat`. `Long` gained `fromDouble` and `compare`. No int
    helper returns -0 any more.
  - `src/core/java/Obj.luau`: Java's `equals`, `hashCode`, `toString` and `compareTo` on any value, checked against
    JDK 21's values. Identity hashes count up from the first hash, so they are the same from run to run.
  - `Seq`, all of it.
    - 30 scripts of random operations Arc's Seq ran, ordered and unordered (`data/upstream/vectors/seq.json`), replay
      op by op: every result, every error, and the items after each op.
    - It keeps Java's capacity, because Java's `removeRange` leaves items behind that `setSize` brings back until
      the array grows. Callback loops re-read `size` as Java's do.
    - CLAUDE.md (rule 3) now says how overloads by an object's or a function's type are named (`removeBoolf`,
      `removeInt`), that `Obj` gives Java's equality, and how an Iterable iterates.
  - Sorting and selecting, translated line by line: `Sort`, `TimSort` and `ComparableTimSort` (`src/core/arc/struct/`),
    and `Select` and `QuickSelect` (`src/core/arc/util/`).
    - 384 sorts that Arc's Sort ran in order (`sort.json`) replay comparison by comparison: the count and a hash of
      every compare call, the order left, and the 10 that throw "violates its general contract" on an inconsistent
      comparator. 192 `selectRankedIndex` calls (`select.json`) do the same.
    - A mutation check showed each vector set catches a changed constant or test in its algorithm. The "ladder"
      pattern exists to pin mergeCollapse's `<=`.
  - `Structs` (`src/core/arc/util/`), with a hand spec. Seq now sorts and selects, and has `iterator()`.
  - CLAUDE.md (rule 3) says arrays are Luau arrays with Java's indices, and that varargs parameters take an array.
  - `IntSeq` and `FloatSeq`, and Seq's `mapInt` and `mapFloat`. Their `items` is as long as Java's array, every slot
    set, so `#items` is Java's `items.length`. 24 scripts each (`intseq.json`, `floatseq.json`) replay op by op with
    the whole backing array, past size too, compared after each op. FloatSeq rounds every value it stores or takes
    to a float. `Num.imul` is Java's `int * int`, exact past 2^53.
  - `ObjectSet` and `ObjectMap`, with Java's linear probing, Fibonacci placement (`ObjectSet.fibonacci`, Java's
    `(int)(hash * 0x9E3779B97F4A7C15L >>> shift)`) and backward-shift removal, on `Obj.hashCode` and `Obj.equals`.
    24 scripts each (`objectset.json`, `objectmap.json`) on different capacities and load factors, with colliding
    string keys, ints and floats, hold every result, the threshold and the whole key (and value) table after each op
    to Java's, so they iterate in Java's order. Their iterators are Java's pairs that error when nested.
  - `ObjectIntMap` and `ObjectFloatMap`, the same way (`objectintmap.json`, `objectfloatmap.json`), their values in a
    table of 0s that keeps a removed key's value, as Java's array does. Seq's `asMap`, `groupBy`, `groupByCount`,
    `asSet` and `distinct` use them, checked against Arc's output.
  - `OrderedSet` and `OrderedMap`, subclasses whose metatable is ObjectSet's or ObjectMap's (`Super.add(self, key)`
    is Java's `super.add(key)`), replayed the same way (`orderedset.json`, `orderedmap.json`) with the order Seq and
    its capacity after each op, Java's inconsistent states included (an `add(key, index)` past the end, a
    `clear(-1)`). Java picks `addAll(OrderedSet)` and `putAll(OrderedMap)` by the argument's static type, so they are
    `addAllOrderedSet` and `putAllOrderedMap`; OrderedMap's `keys` field is `keysField`. `Seq.insert` now grows a
    full array before a negative index throws, as Java's does.
  - `IntSet` and `IntMap`, key 0 outside the table (`hasZeroValue`, `zeroValue`), replayed from `intset.json` and
    `intmap.json` (int keys with 0 and the extremes; null values), every table compared after each op.
  - `IntIntMap` and `IntFloatMap` the same way (`intintmap.json`, `intfloatmap.json`): values that wrap or round,
    a removed key's value left in its slot, and `clear()` leaving the values and `zeroValue`, as Java's do.
    FloatSeq gains `instanceOf`.
  - `Bits`, each long word as two unsigned 32-bit halves, replayed from `bits.json` (two Bits per script, words at
    their edges, negative indices, Java's out-of-bounds reads in `set(from, to)` and `hashCode`), and Arc's
    `BitsTest` under `tests/upstream/arc/utils/`. `and` and `or` are `andBits` and `orBits` (CLAUDE.md, rule 3).
  - `Queue`, replayed from `queue.json` (capacities from 0, nil items, the iterators' hand-out), and Arc's
    `QueueTest`. `shrink()` on a full queue leaves tail at `values.length`, which Java never wraps: the port throws
    where Java's arrays and `System.arraycopy` do, and `toString`, which loops forever in Java there, errors.
  - `EnumSet` (Arc's: an array and an int mask; `of(...)` and `ofArray`), tested by hand.
  - `Strings`, partial: its number parsers (`parseInt`, `parseLong`, `parseDouble`, `parseFloat`, the `canParse`
    checks), replayed from `strings.json` (6,286 calls), reading text as Java's UTF-16 chars. They need
    `src/core/java/Character.luau` (Java's `Character.digit`, its Unicode digit table held to `character.json`) and
    `Long.div` and `Long.rem` (Java's long `/` and `%`). `StringMap` on top of them, tested by hand.
  - `LongSeq`, each long two halves in a flat `items` (as in Bits; `#items // 2` is Java's `items.length`), every
    long argument `hi, lo` and every long result returned as `hi, lo`, replayed from `longseq.json` with longs that
    carry and wrap. `Long.toDecimal` is Java's `Long.toString`. IntSeq, FloatSeq and LongSeq now throw where Java's
    `resize` does after a failed pop leaves size at -1 (`arraycopy: length -1 is negative`), instead of swapping the
    array.
  - `ShortSeq`, `ByteSeq` and `BoolSeq`, IntSeq's translation narrowed (`Num.int16` and `Num.int8` are Java's
    `(short)` and `(byte)` casts) or with booleans, each replayed from its own scripts (`shortseq.json`,
    `byteseq.json`, `boolseq.json`). ShortSeq's `add(int)` is `addInt`; its `lastIndexOf` takes a char, ByteSeq's a
    byte.
  - `LongMap`, IntMap's translation with each key two halves in a flat `keyTable` and placed as Java's
    `place(long)` places it, replayed from `longmap.json` (keys that share a half, the extremes), and `GridMap` on top
    of it (`(x, y)` is the key `x, y` as unsigned halves). `GridBits` over Bits. An entry's long key is
    `keyHi`/`keyLo`; GridBits' private `width` and `height` are `widthField` and `heightField`.
  - `IntQueue` and `LongQueue`, Queue's translation over an int array and over a flat array of long halves, replayed
    from `intqueue.json` and `longqueue.json` (head, tail and the backing array after every op). They keep Java's
    wedged states: `shrink()` on a full queue leaves tail at `values.length`, and `toString` there errors
    `OutOfMemoryError` where Java's loops until it runs out. LongQueue's `new(array)` takes flat halves.
  - `PQueue` and `BinaryHeap` (with its `Node`), replayed from `pqueue.json` (four comparators, Astar's all-equal
    one among them, and both of growToSize's ratios) and `binaryheap.json` (min and max heaps over values with
    repeats, both zeros, the float extremes, the infinities and NaN). PQueue's public field `size` is `sizeField`,
    beside its `size()`. BinaryHeap keeps Java's NullPointerExceptions where down() takes a missing right child.
  - `SnapshotSeq` and `DelayedRemovalSeq`, the first subclasses of Seq (metatable Seq, Seq's `__iter` and
    `__tostring` copied), replayed from `snapshotseq.json` (what each array `begin()` handed out holds after every
    op) and `delayedremovalseq.json` (nested `begin()`s, the noted indices and the clear mark). Java's `end()` is
    `end_()`: a keyword method with no parameter takes a trailing underscore (CLAUDE.md, rule 3). Each override
    catches only the forms of a merged overload that Java overrides (`set(index, value)`, `pop()` but not
    `pop(constructor)` on an empty Seq, SnapshotSeq's `removeAll(seq)`).
  - `ArrayMap`, replayed from `arraymap.json` (ordered and unordered, null keys and values, indices from -1 past
    size, so Java's array and arraycopy exceptions show, and the wedged size of -1 a `removeIndex(-1)` leaves). Its
    public arrays `keys` and `values` are `keysField` and `valuesField`, beside `keys()` and `values()`. Seq's
    `new(ordered, array, start, count)` and `addAll(array, start, count)` now throw on a negative count, as Java's
    do, instead of shrinking the Seq.
  - `Point2`, replayed from `point2.json` through `Calls` (a new type, `Q`, is a Point2 as `[x, y]`), its ints at both
    ends of the int and short ranges. Java's statics `x(pos)` and `y(pos)` keep their names beside the fields.
  - `Rect`, `Circle` and `Shape2D`, with Arc's `RectangleTest` and `Shape2DTest`, replayed from `rect.json` and
    `circle.json` through `Calls` (new types: `B` a Rect, `C` a Circle, `W` a Vec2[]; `on` records any class's
    instance method). The rectangles have -0, the float limits, a NaN of another payload and edges that meet exactly.
    `rect.json` also holds `fromString` on each rectangle's `toString` and on malformed strings, null where Java
    throws. Overloads by class tell a Rect (a width), a Circle (a radius) and a Vec2 apart by their fields, so a
    subclass passes. Shape2D has no default methods, so its module is a type.
  - `Interp`, replayed from `interp.json`: every named Interp (found by reflection) and each class over a range of
    its constructor's arguments. An Interp is a function, as rule 3 says of a functional interface: `interp.apply(a)`
    is `interp(a)`, the default `apply(start, end, a)` is `Interp.apply(interp, start, end, a)`, and each class's
    `new()` returns a closure. Java's `Math.cbrt` is a Newton-refined `^ (1/3)`.
  - `Geometry`, replayed from `geometry.json`. A call that throws in Java is recorded by `Calls.attempt` as
    `"error": "<exception class>"`, and `tests/calls.luau` expects the port to error there too. New types: `K`, an
    int[]; `V` now takes null. Its public arrays `d4`, `d8`, `d4x` and the rest are `d4Field` and the like, beside
    the methods `d4(i)` and kin. Its callbacks' arguments are recorded as calls of their own (`raycastPoints`,
    `iterateLinePoints`), and pixelCircle runs under four checkers, one of which, at index -0.75, divides by zero as
    Java's does. Mutation survivors judged equivalent: `i % 4` for `Mathf.mod` (a positive divisor), the default
    checker's `<=` (no exact tie), regPoly's angle rounding (Mathf's sine table absorbs it), raycast's `sy` when
    the rows are equal, overlap's clamp, its radius swap, and the halving in quadrilateralCentroid.
  - The noise (`arc/util/noise`): `Noise` (Perlin), `Simplex`, `Ridged` and its `VectorTable`, with Arc's
    `NoiseTest` (a timing loop; Math.random is a seeded Rand). Replayed from `noise.json`, package-private helpers
    included (Vectors.java calls them by reflection), Noise under its starting seed, reseeded and seeded back. Their
    doubles match Java's bit for bit, cos and sin included. Noise seeds its tables from `java.util.Random`, now
    `src/core/java/JavaRandom.luau` (the purity scan bans the name `Random`). Java's `Math.pow` is Luau's `^`, which
    can be an ulp off HotSpot's x86 intrinsic (Java allows it; C's pow was the exact one in both cases found), so
    pow results are a new vector type, `E`, held to an ulp. VoronoiNoise is skip `unused-arc`. Mutation survivors
    judged equivalent: Noise's copy of the slot past the last one read, `fmod` and its fix-up against a floored `%`,
    nnoise's exact halving; Simplex's 2D tie (the middle corner's kernel is zero on the diagonal) and `t <= 0` at an
    exact 0; Ridged's high bits (only the low 16 reach the table: the shift kind, the seed mask), its never-negative
    weight and the corner at exactly 0.
  - `Pool` and `Pools` (`arc/util/pooling`), with Arc's `PoolTest` (it only logs memory). Pool's abstract
    `newObject` is the constructor's first argument. `instanceof Poolable` can't be read off an object's methods, so a
    class that implements Poolable sets `Class[Pool.Poolable] = true`. Pools keys its pools by class table, an
    object's `getmetatable`.
  - `Scaled` (an interface: its default methods take self; the Interp overloads are `foutInterp` and `finInterp`),
    `WindowedMean` (its field `mean` is `meanField`), replayed from scripts with its fields after each step, and
    `Bresenham2`, whose static and instance `line` are one function that tells them apart by the first argument.
    Mutation survivors judged equivalent: rawMean's bound (lastValue and addedValues agree until the window fills),
    Bresenham's `abs` at MIN_VALUE (a line 2^31 long), the step sign on an axis that never moves, and the diagonal
    swap.
  - `Mat`, `Affine2` and `Vec3`, with Arc's `Vector3Test`. Vec3's statics `len`, `len2`, `dst`, `dst2` and `dot` share their
    names with instance methods: called with numbers, each is the static one. `Affine2` too: setToProduct writes its
    fields in turn as Java does, so a product with the receiver on either side matches (the vectors record both). New vector types:
    `T` a Vec3 and `X` an Affine2. A string vector writes control characters as `\u` escapes (Mat's `toString` has
    newlines). `Vec2.interpolate` called its Interp as an object; an Interp is a function, so it is now called as one.
    Mutation survivors judged equivalent: a commuted product in `inv`'s cross terms, a commuted sum in Affine2's, `det == 0` against NaN, the
    sign of dst's deltas, `2 * v`, the boundaries where `nor`, `setLength2` and `clamp` scale by exactly 1, `0.9995`
    (no float equals it), `fromString`'s comma searches (both fail on the same strings), and `setToRandomDirection`'s
    unrounded angle (it moves the sine table's index about once in a thousand draws).
  - `Polygon` and `Intersector`, with Arc's `IntersectorTest` (it holds only a helper, no tests). Polygon's `dirty`
    flag is `dirtyField`, as `dirty()` is a method. A new vector type, `G`, a Polygon by its private fields, lives in
    `tests/polygons.luau` for both specs. Intersector's overloads dispatch by type and arity (a Seq or a float[], a
    Polygon, a Vec3 or a Vec2 or floats, a Circle by its `radius`). What Java fills in (an intersection, a
    displacement, an overlap Rect or Polygon, an mtv) the vectors record under a spec wrapper's name:
    `intersectLinesPoint`, `intersectSegmentsPoint`, `intersectSegmentCircleDisplaceVector`, `intersectRectanglesRect`,
    `intersectPolygonsOverlap` and `overlapConvexPolygonsMtv`. `intersectorBounds` in Vectors.java records the
    boundaries a random point never hits: points on edges with their float neighbours, a circle exactly at a segment's
    squared distance (read back from Intersector's `tmp2`), touching shapes, -0 rectangles, and segments found by
    search where `u == l` exactly. Mutation survivors judged equivalent: Polygon's `math.min` for its ternary and its
    `maxY <=` tie; Intersector's `u <= 0` (only -0 differs, and a squared distance can't see it), `rectW / 2` (exact),
    the `>=` where both branches pick the same point, the redundant `f32` before FloatSeq.add (which rounds), the
    unrounded `i * 360 / sides` (rounded again with the rotation), and in `overlapConvexPolygons` the `elseif`, the
    `min1 <= min2` clause the other covers, the containment and `mins <= maxs` ties (both add 0 or the same value),
    and `math.huge` for Float.MAX_VALUE (no finite overlap reaches either).
  - `QuadTree` and `IntQuadTree`. `intersect(Boolf)` is `intersectBoolf`; the Cons and Seq overloads are one
    `intersect`, and `intersect(rect, out)` takes a Rect first. A subclass overrides `hitbox` and `newChild` (Mindustry's
    quadtrees do), and IntQuadTree's provider is a function. Their vectors (`quadtree.json`) are scripts: random inserts,
    removes, moves, fills, clears and queries after a fixed warm-up (unsplit order, objects that stick out of the tree,
    a cluster down to the 10-unit floor), each step's tree shape compared with Java's (`tests/quadtrees.luau`), plus
    `getFittingChild` (protected, by reflection) over boxes on, beside and across the midlines. The one survivor,
    `remove(obj, false)`, is equivalent: a QuadTree object has no `equals`.
  - `Bezier` and `Path`, with Arc's `BezierTest` (its six parameter cases as a loop). Bezier works on Vec2s and Vec3s;
    `set`'s forms are one method (an array, a Seq or three vectors). A new vector type, `U`, a Vec3[]. Survivors judged
    equivalent: where a factor of 2 sits (doubling a float is exact).
  - Point3 and FloatCounter go with SpriteBatch (skip `gl-rendering`) and PerformanceCounter(s) (skip `unused-arc`).
  - Thirteen Arc math classes nothing in Mindustry or Arc's core uses (only Arc's extensions, out of scope) are
    skip `unused-arc`: the springs, splines, triangulators, Polyline, Ellipse, BoundingBox, ConvexHull and the rest.
  - `Integer` (`src/core/java/`): Java's int operators that bit32 doesn't give as Java does (`shl`, `shr`, `ushr`
    take the count mod 32; `band`, `bor`, `bxor`, `bnot` return signed ints) and the Integer statics upstream calls
    (`parseInt` and `valueOf` with Java's NumberFormatException messages and Unicode digits, `toString` with a radix,
    `toHexString`, `compare`, `numberOfLeadingZeros`, the constants). `Long.numberOfLeadingZeros`. Vectors in
    `integer.json`. New code uses these for Java's int bit operators instead of raw bit32. parseInt drops Java's
    `limit / radix` pre-check, which a double can't need (its mutant survives, equivalent).
  - Arc's functional interfaces (`arc/func`, 27 files) are replaced by `src/core/arc/func/Functions.luau`, which names
    each as a Luau function type. None has a default method.
  - Small `arc/util` classes: `Pack` (every method; overload renames in its header), `Interval` (game-tick timers; its
    `time` parameter is `ticks`, since the purity scan bans `time`), `Align`, `Disposable`, `Eachable`. Vectors in
    `util.json`, with float edges where `packUv` and Interval's float rounding show. `Nullable` is skip `annotation`, a
    new reason. `Timekeeper` and `Ratekeeper` read the wall clock and only the network code uses them: they wait for
    the net milestone. Equivalent survivors: Pack's `>>` vs `>>>` where a mask or a narrowing cast drops the bits
    that differ.
  - `SkinGenerator` is skip `unused-arc` (a hand-run code generator). `PixmapTest` stays todo: it tests Pixmap, which
    Mindustry's maps, schematics and editor use, so it is ported with Pixmap (its `normals` test reads files on
    Anuke's machine).
  - Java's byte streams over Luau buffers (`src/core/java`, original files): `InputStream`, `OutputStream` and their
    Filter, ByteArray, Data, Inflater and Deflater forms, and `JavaString` (a Java String's UTF-16 chars to and from a
    Luau string). Big-endian, modified UTF-8 with Java's 65535-byte limit and exact messages, float and double bits as
    Java keeps them; a Java `byte[]` is a buffer. Arc's `Reads`, `Writes`, `CounterInputStream`,
    `ReusableByteIn/OutStream` and `FastDeflaterOutputStream` are tested; `Streams` is partial (`copyString` needs a
    charset decoder; the ByteBuffer copies wait for a caller). Vectors in `io.json`, replayed by `tests/io.luau`.
    `ByteBufferInput/Output` (only ArcNetProvider's sockets use them), `CRC` and `LittleEndianInputStream` are skip
    `unused-arc`. Known differences: `InflaterInputStream` inflates the whole stream on its first read (an error comes
    then, and a stream cut inside its checksum errors before giving out data, where Java gives the data first); Reads
    and Writes raise IOExceptions unwrapped; CounterInputStream's count isn't wrapped to 32 bits.
  - `Jval` (`arc/util/serialization`), Arc's Hjson reader and JSON/Hjson writer, with Arc's `JvalTest` (its
    `parseLongRules` compares with JsonReader, which isn't ported: Vectors.java records JsonReader's output in
    `jval.json`). The parser reads text as Java's UTF-16 units, so offsets, columns and error positions match. A number
    keeps its Java box (`numberType`: int, long as hi/lo, float, double), which decides how it's written, converted and
    compared. Java's parsers behind `asInt` and the rest (with Unicode digits, hex floats, suffixes and one rounding)
    are private to the module. Renames: `valueOf` (float), `valueOfInt`, `valueOfLong(hi, lo)`, `valueOfDouble`,
    `valueOfString`, `valueOfBool`; `addInt`/`addLong`/`addDouble`, `putInt`/`putLong`/`putDouble`; `Jtype.nil_`;
    `read(bytes)` takes a buffer. Java's `add((Jval)null)` has no Luau form. Vectors: `jval.json`, `jvalvalues.json`,
    `doubletostring.json`. `Num.doubleToString` is new (Java 19+'s shortest digits), and `Num.floatToString` was wrong
    at 2^-96, 2^87 and 2^90 and is fixed. `SerializationException` stays todo until JsonReader needs it.

- `Color` and `Colors` (tested), the rest of `Strings` (partial: lowercasing a capital sigma, which Java does by its
  place in a word, errors "not yet ported", so `matches` and `biasedLevenshtein` error on one) and Arc's `StringsTest`
  (Java's own parsers as stand-ins). Strings reads a string as Java's UTF-16 chars: a lone surrogate is held as WTF-8,
  and text that isn't UTF-8 is read one char a byte. Bytes follow Java's `getBytes`/`new String(UTF_8)`, checked
  against 1267 undeflate vectors. The char overloads are `countChar`/`replaceChar`. New shared pieces: `Throwable.luau`
  (a Throwable/StackTraceElement stand-in with Java's `printStackTrace` text), Java 21's case tables in `Character`, and
  `Num.floatToRawIntBits`/`intBitsToFloat`. `deflate`'s bytes differ from Java's (valid zlib that round-trips); `count`
  and `replace` with an empty find error where Java loops forever.

- `Log` (handlers and formatters are functions; it prints through `print`), `ColorCodes` (the ANSI codes always on),
  `ArcRuntimeException` (on the Throwable stand-in) and `Tmp` (partial: `tr1` and `tr2`, TextureRegions, error), each
  with a hand spec.

- M4 (content and world), in progress. Slice 1, the content pipeline:
  - The content dump names each entry's holder field (`$field`, `Items.copper`) and each anonymous class's superclass
    and overridden methods (`$extends`, `$overrides`), and tags a double (`$double`). `lune run tools/content generate`
    writes it as Luau data modules, `src/core/content/data/<type>.luau` (7.3 MB, loaded on first use), with exact
    floats; `tests/ContentData.spec.luau` holds them current.
  - The content base classes: `ContentType`, `Content`, `MappableContent`, `UnlockableContent` (no bundle, settings,
    stats or icons) and `ContentLoader` (no mods, data patches or rendering). A class's Java constructor is its
    `construct(self, ...)`, run on an instance that already has its final class; `Class.new` makes and constructs.
    `Vars.content` is the loader. `SaveFileReader`'s renamed-content maps (getByName's fallback for blocks).
  - `src/core/content/ContentData.luau` builds the base content from the data: `createBaseContent` loads each type in
    upstream's order (ids match upstream's, checked), then sets every value, resolving `$ref`, `$effect`, `$tech` and
    `$same`. A ported class (`Item`, `Liquid`, the MODULES registry) constructs itself; any other is a stand-in that has
    its id, name and values, is skipped by init, and has no methods. The holders `Items`, `Liquids`, `StatusEffects`
    and `Fx` get their fields as upstream's do. A whole build takes about 0.5 s.
  - The content check, `tools/content/parity.luau` (`lune run tools/content parity`, and `tests/ContentParity.spec`):
    the port's content after init against `data/upstream/content/initialized`, field by field.
    `port/content-pending.json` lists what may still differ (a type, a type's field, an entry, an entry's field); a
    stale string fails, so it only shrinks. Items and liquids match but for `shownPlanets` and `databaseTabs`
    (Planets' init) and neoplasm (a CellLiquid).
  - The dump names an enum constant's class (`$of`), writes a shared static instance by its field (`$static`:
    `BuildVisibility.shown`, `CacheLayer.normal`) and a Class value as `$javaclass`, and gives a color's floats where
    its text would round them. ContentData's MODULES registry (Java class name to Luau module) resolves all of these
    for what is ported, and keeps the marker for what isn't.
  - Slice 2, the first content classes:
    - `Team` (partial: `items()`, `rules()`, `data()` and what reads them error until ItemModule, TeamRules and Teams
      are ported), `Pal`, `LAccess` and `Senseable`, and Rules' `defaultTeam` and `waveTeam`. Team's static block draws
      the 249 placeholder teams from `Mathf.rand` seeded 8, as Java's does, then puts `Mathf.rand` back where Java
      reseeds it from an unseeded Rand. `team.json` holds Java's Pal colors and all 256 teams, checked bit for bit.
    - `StatusEffect` (partial: `update`, `applied`'s apply effect, `setStats` and `createIcons` error) and
      `StatusEntry` (`set(effect, duration)`: `time` is a banned name). ContentData refills a ported object's
      ObjectMap in place (`transitions`). `StatusEffects.load()` gives burning, freezing, slow, fast, wet, melting and
      tarred upstream's init blocks; the reactions with tarred error at `Fx.burning` (Effect). Every status effect
      matches.
    - `Weather` (with `WeatherEntry`), `ParticleWeather`, `RainWeather`, `MagneticStorm`, `SolarFlare` and `Weathers`;
      `UnitCommand`, `UnitStance` and `ItemUnitStance`. ContentData makes each item's stance from its item
      (`ItemUnitStance.ByName`). Weather entities (WeatherState), drawing, units, the AI controllers, the bundle and
      icons error; attrs and sound aren't made. Weather, unitCommand and unitStance match but for
      `weather/rain.splashes` (Open problems). ContentData reads a Bits' long words into its 32-bit halves
      (`longHalves`), and the content check compares a Bits by its words.
    - Slice 3, blocks and items: `Block` (partial: data, init and the data-only methods) and `content/Blocks`,
      the meta classes (`Attribute`, `BlockFlag`, `BlockGroup`, `BuildVisibility`, `Env`), `Attributes`,
      `CacheLayer`, `BuildingCacheLayer`, `Layer`, `Category`, `TargetPriority`, a `UI` stand-in, the environment
      blocks (26 classes), `ItemStack` and `BlockModule`; `Vars.tilesize`, the Rules ban and environment fields,
      `ContentLoader.blocks`/`block`, and the MODULES lines they need. The content check still lists the whole
      `block` type pending (partial rendering, sounds and consumers).
    - Arc's JSON layer, queue step 2: `SerializationException`, `Base64Coder`, `BaseJsonReader`, `BaseJsonWriter`,
      `JsonWriter` (with `OutputType`), `JsonValue`, `JsonReader` (Ragel's machine, replaying the recorded rules
      text byte-for-byte through `toJson`), `UBJsonReader`, `UBJsonWriter`, and a partial `Json` (settings, tags,
      serializers, value-level reads and writes; field reflection waits for the component decision).
    - Slice 4, the liquid and item-count storage: `LiquidModule` (ItemModule's translation over floats, amounts
      rounded on store, `currentField` beside `current()`), `LiquidStack` (ItemStack's translation with float
      amounts; the dump's 20 block liquid outputs held to Java's initialized ones through the content check, and a
      MODULES line) and a partial `ItemSeq` (every count path and the Json pair, marked
      `ItemSeq[Json.JsonSerializable]`; `toString` errors until JsonIO). ItemModule's `has` now answers a real
      ItemSeq by `get`, and BuildingComp's create, writeBase and readBase make, write and read the item and liquid
      modules (readBase's legacy flag is back; power still errors). Hand specs hold the floats and the save bytes
      exact, as ItemModule's does. Mutation survivor judged equivalent: ItemModule.has without its ItemSeq branch
      iterates the seq's stacks, which answers the same for any ItemSeq made in the same content state (upstream's
      get loop would only differ on a seq shorter than the content, which has to be shrunk by hand).
    - Slice 5, power storage and networks: `PowerModule` (status, links and its birth graph; a NaN or infinite
      saved status reads back 0, and upstream's read(Reads) override ignores BlockModule's legacy flag),
      `PowerGraph` in full (the producers/consumers/batteries split, battery charge and use, coverage
      distribution, the diode energyDelta, merge/reflow/remove; every float step rounds with `Num.f32`), and
      `PowerGraphUpdaterComp` with the `PowerGraphUpdater` assembly (`create()` is `new()`: pooling and groups
      are M9). Its proof is upstream's own `PowerTests` scenarios — both tables and
      `directConsumptionStopsWithNoPower`, at the fixture's delta of 0.5 — over fake buildings holding real
      modules, since the fixture's fake tiles and blocks (PowerGenerator, Battery) aren't ported; the upstream
      power test files stay `todo` for them. With it came the consumer base the graph reads: `Consume` (the
      builders named for their fields are `optionalBool`, `updateBool` and `updateBuilding`), a partial
      `ConsumePower` and `ConsumePowerDynamic` (their `display` waits for Stats), `ConsumePowerCondition`, and
      Block's `consumePower*`/`consume`, `isConsumePower` and full `reinitializeConsumers`. MODULES gained the
      three power consumers (a dumped one's lambda is marker-held, so its `requestedPower` errors rather than
      guessing). BuildingComp's create/init/add and writeBase/readBase power branches are live, with `pos`,
      `delta`, `edelta`, `getPowerProduction`, `conductsTo`, `getPowerConnections` and `updatePowerGraph`/
      `powerGraphRemoved`/`onProximityAdded`/`onProximityRemoved` assembled into Building beside TeamComp's
      `cheating`; the links walk in the last two errors until World. Five mutants (the coverage and
      satisfaction ratios swapped, the battery-use ratio swapped, usage stored unrounded, and chargeBatteries'
      zero-capacity guard dropped — the last needed a new charge-at-full case) all fail their spec.
    - Upstream's power test class itself, ported on 2026-12-18: `PowerTests` (`ported`) and `PowerTestFixture`
      (`partial`) at `tests/upstream/mindustry/power/`, each test under its Java name. The scenario tables moved
      there from `PowerGraph.spec.luau`, which keeps its own graph and consumer tests and now builds its fakes
      through the fixture. The fixture's factories live in `PowerTestFixture.luau` (the tracker entry's `also`),
      because a spec's returned table is its tests; `PowerTestFixture.spec.luau` proves them (delta 0.5,
      `productionEfficiency` gating a generator build's output). The fixture stays partial: fake buildings over
      real `PowerModule`s and `ConsumePower`s stand in for real tiles until `PowerGenerator`, `Battery` and
      `PowerBlock` are ported, and its `initializeDependencies` sets only the delta provider (scoped by
      `atDelta`, since Lune specs share one process). Three mutants (the fixture's delta at 1, its production
      without `productionEfficiency`, `PowerGraph`'s coverage ratio swapped) all fail their spec.
      `DirectConsumerTests` and `ConsumeGeneratorTests` stay `todo`: the first needs `GenericCrafter` building
      updates, the second `ConsumeGenerator` (M7).
    - Slice 6, the weapons and `UnitType.init`, on 2026-12-18: the `ShootPattern` family (8 classes; a handler is a
      function `(x, y, rotation, delayTicks, mover?)`, and `Mover` a function type), a partial `Weapon` (data, `dps`,
      `flip`, `copy`, `init`; its protected `shoot`/`bullet` are `shootUnit`/`bulletUnit` beside the fields) and the
      five `type/weapons` classes (partial: data, the instance initializers, `RepairBeamWeapon.dps`/`init`). On top
      of them `UnitType.init` now runs upstream's data wiring: a dumped weapon is a plain table, so init (and
      `estimateDps`, which a spawned unit's estimate can reach first) gives each weapon and pattern its ported
      class without running its constructor (`asClass`; `BuildWeapon`'s makes a `BulletType` the dump already
      carries). What needs the example unit stays skipped under `unit` in `port/content-pending.json`, as
      `Planet.init` skips its sectors: `allowLegStep`, the water preset, `initPathType`, `sample`, the payload
      commands and `Ability.init` (only `SuppressionFieldAbility` overrides it). An effect an init makes joins
      ContentData's effects after Fx's (`registerCreatedEffect`; `finish` clears the last build's), so the 70 tread
      effects take upstream's ids - but `dummy` is a stand-in (its anonymous class overrides `drawBody`), so the
      scathe missiles' tread effects land one early, the last two effects are missing, and
      `effect:mindustry.entities.Effect` stays pending. The proof is the content check:
      `bullet.cachedDps` and the three `bullet#…healPercent` strings left the pending list (271 mismatches pending
      became 106), since `UnitType.estimateDps` now caches each weapon bullet's DPS and `RepairBeamWeapon.init`
      writes `healPercent`. Five mutants (Weapon.dps' shots for its reload, ShootAlternate's sign, the mirrored
      copy's reload doubling, ShootSpread's centering, init's `aimDst` branches swapped) all fail their spec; the
      `aimDst` one survives the content check, which skips a whole-type pending, and the hand spec kills it.
    - Slice 7, `CellLiquid` (partial) on 2026-12-18: its data (the two cell colors, `cells`, the spread numbers
      rounded with `Num.f32`), `react` (the whole amount back, only for `spreadTarget`) and `update`'s two
      early-outs (`rules.fire` off, no `spreadTarget`); the spread itself errors until `Puddles` and the
      Puddle entity land, and `drawPuddle` errors as Liquid's does. Rules gained `fire` (upstream's default
      true, in upstream's place) because `update` reads it. Registered in ContentData's MODULES, so neoplasm
      is built as a CellLiquid and `liquid/neoplasm` left `port/content-pending.json` (106 mismatches pending
      became 105): every liquid now matches. Seven mutants (an unrounded `spreadDamage`, `cells` at 5,
      `spreadConversion` at 1.3, an uncopied `colorFrom`, react's identity flipped, update's fire check
      flipped, `Rules.fire` defaulting false) all fail their spec.
    - Slice 8, `PlanetGrid`, `Sector` and the planet sectors, on 2026-12-18: `PlanetGrid` in full (the cache,
      the icosahedron subdivision; the three `pos` overloads one dispatching method), `Plane` from Arc's g3d
      extension (the tracker grew that scope: 1,232 files became 1,245, the other twelve todo), a partial
      `Sector` (the rect, neighbours, the base/threat queries, item counts; settings, saves, icons, the bundle
      and the played game's storage error) with its `SectorRect`, `SectorDifficulty`, and a partial `SectorInfo`
      (the stat handlers and import walks; `write`, `prepare` and `update` error as the live game). Planet's
      sectorSize constructor builds grid and sectors, and `Planet.init` now gives a dumped planet its grid
      (sized from the sector count; a lone sector takes `Ptile.empty`) and its sectors their class in place,
      recomputes every plane and rect, and runs `updateBaseCoverage` (`loadInfo` skipped with fresh settings,
      `generateSector` being PlanetGenerator's empty, un-overridden default). `SectorPreset.init` first
      resolves its sector and shieldSectors to the planet's own, so `shieldTarget` lands on the shared sector.
      Proof: `plane.json` (every Plane call through `Calls`, a new type `Y`) and `planetgrid.json` (sizes 0 to
      3, every tile, corner and edge by vector and by id) replay bit for bit, and the content check holds all
      459 base sectors' planes, rects, infos, presets, shield targets and threats to Java's - `planet.sectors`,
      `sector.sector` and `sector.shieldSectors` left `port/content-pending.json` (105 mismatches pending
      became 3). ContentParity.spec's mechanism tests now use rain's splashes as their example mismatch. Eight
      mutants (Plane.set's cross sign, project's dropped `f32`, the subdivision slot order, tileCount, both of
      updateBaseCoverage's weights, makeRect's 0.98, updateStats' negative fold) all fail their spec.
    - Slice 9, the abilities (`entities/abilities`, 17 files), on 2026-12-18: `Ability` (partial: the data,
      `copy` and the empty hooks; the stats and bundle methods error, and `display(Table)` is `displayTable`
      beside the `display` field) and its 16 subclasses as data classes in the weapons slice's pattern
      (constructors and defaults exact, sounds nil; unit behavior, drawing and stats error until M9).
      `EmptyDataAbility` is tested whole, as upstream's empty subclass. What needs no unported system is
      live: `RegenAbility.update` and `ArmorPlateAbility.update`'s warmup, the shields' `scaledMax` and
      `created`, ForceField's `checkRadius`, and `SuppressionFieldAbility.init` with update's timer up to
      `Damage`. Those needed Rules' unit multipliers (`unitHealth` and its five siblings, over the TeamRule
      fields already there; the methods are module functions taking the rules, as `isBanned` is). The
      abilities are in ContentData's MODULES, and `UnitType.init` gives each dumped ability its class beside
      the weapons (`convertAbilities`; a `$lambda` the dump can only mark, Suppression's `particleInterp`,
      takes a fresh instance's function) and now calls every ability's `init`. The proof is the content
      check's own compare over just the units' `abilities` (which `unit` pending whole would skip): every
      built unit's abilities match Java's initialized dump field by field, disrupt's inactive fields hidden
      by their init included, so `unit`'s remaining mismatches are no longer ability ones, though the type
      stays pending for M9's entities. Eight mutants (Regen's percent divisor, ArmorPlate's warmup rate,
      the `unitHealth` floor, Suppression's init condition, EnergyField's layer sign, ShieldArc's
      `reflectTime`, ForceField's scaledMax product, and `convertAbilities` dropped) all fail their spec.
    - Slice 10, the liquid consumers, `BaseTurret`/`BuildTurret` and `dummy`, on 2026-12-18:
      `ConsumeLiquidBase` and `ConsumeCoolant` (tested whole) and `ConsumeLiquid` and `ConsumeLiquidFilter`
      (partial: `build` and `display` wait for the UI tables and Stats; `update` is `updateBuilding`, as
      Consume's is). On top of them Block's `consumeLiquid` and `consumeCoolant` are live, and Block's init
      first puts each dumped consumer back in its class in place (`convertConsumers`, as UnitType's init
      does its weapons; in place keeps the dump's one object shared between `consPower` and the builder),
      errors on a block whose consumers aren't all ported, sizes `liquidCapacity` from the liquid
      consumers' rates, applies every consumer, and gives a `ConsumeLiquid` its liquid bar in `setBars`;
      `afterPatch` converts and applies the same way. `BaseTurret` (partial: the data, init's coolant
      lookup, fog and overlap radii; its building, `drawPlace`, stats and activation bar error) converts
      consumers before Block's init, since the coolant lookup reads them first, and marks its coolant a
      booster. `BuildTurret` (partial: the data and init up to the unit type) runs that init for
      build-tower in a content build, so its dumped power and nitrogen consumers are theirs again, applied,
      with Java's liquid capacity and bar. The unit type its init then makes upstream
      (`turret-unit-build-tower`, the 70th unit, whose constructor is BlockUnitUnit's create) still errors
      not yet ported with the units (M9), and `afterPatch` errors while there is no unit type to sync:
      `ContentLoader.spec` holds the post-init counts to the constructed dump's 69 units, so registering
      the 70th waits until that spec checks the constructed counts before init (see Open problems).
      ContentData now builds an anonymous class that only overrides drawing as its superclass
      (`DRAW_ONLY`: `drawBody`), so UnitTypes' `dummy` is a real `UnitType`, its tread effect took Java's
      slot, and no unit is a stand-in any more: `unit` is compared by the content check instead of skipped
      whole, its remaining mismatches pending under `unit` for M9's entities. The content check also
      compares every Java array without its trailing nulls now (not just `targetFlags`), each value still
      at its own index, so `weather/rain.splashes` left `port/content-pending.json`, `effect:` narrowed to
      `effect#427` (the missing turret tread effect), and the pending list is `block`, `effect#427`,
      `unit` (1,279 entries compared, 329 mismatches pending, most of them the newly compared units).
      ContentParity.spec's mechanism tests now use corvus's `allowLegStep` as their example mismatch.
    - Slice 11, the walls and doors (`blocks/defense`, 5 files), on 2026-12-18: `Wall` (partial: the data
      and init's draw flags; its building, autotile load, icons and stats error), `ShieldWall` (its init
      draws dynamically again), `Door` (the boolean config registered under `Block.BOOLEAN`, Java's
      Boolean.class, new beside `Block.VOID`; the handler errors until the buildings, `getPlanRegion`
      picks the open region), `AutoDoor` (the static ground check; its server remote errors on a tile)
      and `Thruster`. A wall with requirements needs `Block.postInit`'s planet auto-assign, so
      `UnlockableContent.isOnPlanet` is ported on a new `Planets` holder (the planets' values are data,
      as Blocks' are; `ContentLoader.planets`/`planet` came with it), and `Block.spec`'s and
      `Item.spec`'s not-yet-ported assertions for those paths became the behavior. The proof is the
      content check's own compare over just these classes (which `block` pending whole would skip): all
      29 wall, door and thruster blocks match Java's initialized dump field by field, shownPlanets
      included (thruster's comes from postInit, so the spec compares it with the dump directly, the
      check's tree-based list being empty for it). `block` stays pending for the unported classes.
      Eight mutants (Wall's build cost and flash condition, ShieldWall's cooldown and draw flag, Door's
      plan region, AutoDoor's drawDisabled, postInit's landable test, isOnPlanet's empty clause - the
      last needed a new no-planets case) all fail their spec.
    - Slice 12, the item and liquid-list consumers (`world/consumers`, 13 files), on 2026-12-18:
      `ConsumeItems`, `ConsumeItemFilter`, `ConsumeItemList`, `ConsumeItemDynamic`, `ConsumeItemEfficiency`
      and its four property subclasses (partial: `build` and `display` wait for the UI tables and Stats),
      `ConsumeItemExplode` tested whole (its spark goes through `Effect.at`, which errors until M9), and
      `ConsumeLiquids`, `ConsumeLiquidsDynamic` and `ConsumeLiquidFlammable` (partial the same way). Rules
      gained `reactorExplosions` (upstream's default true, in upstream's place) because the explode
      consumer reads it. On top of them Block's `consumeItem`, `consumeItems` and `consumeLiquids` are live,
      init sizes `liquidCapacity` from a `ConsumeLiquids`' stacks and `setBars` gives it a bar per stack,
      `getDependencies` names a non-optional `ConsumeItems`' items, and the thirteen are in ContentData's
      MODULES (graphite-press's dumped `ConsumeItems` is adopted through a Block init in the spec). Only
      the payload consumers remain in that package. The content check is unchanged (329 mismatches
      pending): no ported block class carries these consumers yet, so the proof is hand specs over real
      `ItemModule`s and `LiquidModule`s (themselves vector-proved), as slice 10's was. Ten mutants (the
      trigger round's tie, the filter dropped, the least-met efficiency as a max, the capacity rate, the
      rule check, its default, the list's default multiplier, the optional skip, the flammable `new()`
      amount, and the dynamic efficiency reading the scale upstream's doesn't) all fail their spec.
    - Slice 13, the payload consumers and their storage (`world/consumers`, 3 files, and `type`, 2 files), on
      2026-12-18: `PayloadStack` (tested whole; a bare one is one router, as Java's field initializers leave
      it) and `PayloadSeq` (tested whole; an ObjectIntMap of counts, its `total` field `totalField` beside
      `total()`, the save pair in both formats - the negated size is the new one, an unknown id reads back
      held by nobody), then `ConsumePayloads`, `ConsumePayloadFilter` (its fitting cache is the blocks then
      the units; Java's `Seq.add(Seq)` is `addAll` here) and `ConsumePayloadDynamic` (partial: `build` waits
      for the UI tables; `display` is upstream's empty override, the other two's wait for Stats). The three
      read `build:getPayloads()`, so `BuildingComp` gained its nil default, assembled into `Building` beside
      `edelta`; a building that holds payloads overrides it (UnitAssembler, PayloadAmmoTurret, both still
      todo). All five are in ContentData's MODULES. `world/consumers` has nothing todo now. The content check
      is unchanged (329 mismatches pending): no ported block class carries these consumers yet, and the
      constructed dump carries none to adopt (the assemblers gain theirs past construction), so the proof is
      hand specs over a real `PayloadSeq` (its ObjectIntMap vector-proved), the save bytes built byte by byte
      in the spec rather than through Writes. Eight mutants (the size's negation, the type ordinal's `+ 1`,
      contains' `>=`, removeAll's total sign, the stack's default amount, the trigger round's tie, the
      fitting order swapped, the dynamic loop's bound) all fail their spec.
    - Slice 14, the rest of the defense blocks (`blocks/defense`, 9 files, and `content/UnitTypes`, 1 file), on
      2026-12-18: `MendProjector`, `OverdriveProjector` and `RegenProjector` (partial: the data; the buildings,
      drawPlace, the bars' contents and stats error, Regen's drawer waits for world/draw, and its statics
      `taken`/`mendMap`/`lastUpdateFrame` are module fields, the long two halves), `ForceProjector` and `BaseShield`
      (partial: the data, both inits' clip radii and Force's shield bar slot; its boolean `consumeCoolant` field
      keeps its name beside Block's builder, its constructor makes the coolant consumer with
      `consume(...):boost():updateBool(false)`, and the static bullet, unit and shield consumers error until the
      buildings), `Radar` (its icons pair is live), `ShockMine` and `ShockwaveTower`, and `TargetDummy` (partial:
      the data, the dps bar slot with the health bar removed, and the live int-array config handler under
      `Block.INT_ARRAY`, int[].class, new beside `Block.BOOLEAN`; its `unitType` reads a new `UnitTypes` holder,
      the unit types' values as data, as `Blocks`' and `Planets`' are, so `UnitTypes.dummy` is the content's
      dummy). A dumped `ConsumeCoolant`'s filter is the dump's marker for its constructor's lambda, which its
      `apply` calls in Block's init, so `Block.convertConsumers` now reinstalls that lambda over the adopted
      instance (`ConsumeCoolant.installFilter`, port-only, the consumer form of how `UnitType.init` hands
      Suppression's marked `particleInterp` a fresh value): force-projector is the first ported block to run one,
      and the turrets' dumped coolants will take the same path. `blocks/defense` outside the turrets has nothing
      todo now. The content check is unchanged (329 mismatches pending, `block` whole), so the proof is the
      check's own compare over just these classes: all 12 blocks from mender to target-dummy match Java's
      initialized dump field by field, shownPlanets included. Eight mutants (Force init's +3, BaseShield's radius,
      the dummy's armor cap, Regen's unrounded per-frame heal, the coolant's update flag, Mend's shared phase
      color copied instead, the filter reinstall dropped, Radar's icons swapped) all fail their spec.
    - Slice 15, the turrets (`blocks/defense/turrets`, 11 files, and `entities/UnitSorts`, 1 file), on
      2026-12-18: `ReloadTurret` and `Turret` (partial: the data, init's fix-ups (shootY, elevation, the
      reload fallbacks, trackingRange raised past Block's init) and `limitRange(bullet, margin)`; the
      building with its AmmoEntry, the DrawTurret drawer (nil in a hand-made turret, as RegenProjector's
      is), drawing and stats error, and the heat bar is a stored slot), then `PowerTurret`, `ItemTurret`,
      `LiquidTurret`, `ContinuousTurret` (shootType starts as Bullets.placeholder), `ContinuousLiquidTurret`,
      `LaserTurret` (init falls back to any liquid consumer as coolant), `PayloadAmmoTurret` (no base block
      uses it), `PointDefenseTurret` and `TractorBeamTurret` (their icons are live over nil regions, as
      Radar's are). Each fed turret's `ammo` takes its pairs as one array; the filter consumer its init
      adds is upstream's anonymous subclass as one instance carrying its overrides (ItemTurret's
      efficiency over the held ammo, LiquidTurret's empty `updateBuilding`, ContinuousLiquidTurret's
      multiplier off the current bullet, PayloadAmmoTurret's efficiency over the held payloads, and every
      one's empty display), and init first puts a dumped ammoTypes back in its map (`adoptAmmoTypes`,
      port-only, as Block.init does its maps). `UnitSorts` is tested whole (the Sortf scorers as
      functions; the static field is `groupedField` beside `grouped(dstWeight)`, and Turret's unitSort is
      its closest). `blocks/defense` has nothing todo now. The content check is unchanged (329 mismatches
      pending, `block` whole), so the proof is the check's own compare over just these classes: all 28
      turret blocks, duo to parallax, match Java's initialized dump field by field, shownPlanets included;
      duo's init-added item filter is its last consumer and knows copper from coal. ContentData.spec's
      stand-in examples moved to the conveyor and the combustion generator, as sublimate and duo are real
      classes now (its float-marker case is a turret's shootY, held in the compare). Nine mutants
      (limitRange's +10, trackingRange's max as a min, ItemTurret's default margin, the continuous
      multiplier unflipped, strongest's sign, the tractor clip's extra tile, the laser coolant fallback
      dropped, PayloadAmmoTurret's default margin, the item filter's `>=` as a `>`) all fail their spec.
    - Slice 16, the power blocks (`blocks/power`, 16 files), on 2026-12-18: `PowerBlock` and
      `PowerDistributor` tested whole (flags only), then `PowerGenerator` (partial: the data, the
      displayed production and the stored power bar; `generationType` nil until Stats, the drawer nil
      as every block's is), `ConsumeGenerator` (init converts consumers first, finds its item and
      liquid filters, hands an efficiency filter the block's own `itemDurationMultipliers`, and lights
      at `baseLightRadius * size`), `HeaterGenerator`, `SolarGenerator`, `ThermalGenerator` (init's
      light clip past Block's), `ImpactReactor` (`statWarmup` live, held to JDK 21's float bits;
      setBars' `stats.timePeriod` written when a dumped stats table is there), `NuclearReactor`,
      `VariableReactor` (its MultiEffect `explodeEffect` nil until Effect's subclasses), `Battery`,
      `PowerNode` (init's clip, `planConfigClipSize`, the balance bar makers BeamNode shares; its link
      handlers under new `Block.INTEGER` and `Block.POINT2_ARRAY` error until the buildings),
      `LongPowerNode`, `BeamNode`, `PowerDiode` (its `bar` fraction live) and `LightBlock` (the int
      color config and `minimapColor` live). Buildings, drawing and stats error throughout. The first
      ported blocks to carry the property filter consumers exposed a gap slice 14 fixed only for
      coolant: a dumped `ConsumeItemFlammable`'s (and kin's) filter is the dump's $lambda marker, which
      `apply` then called as a table, so all seven fixed-lambda consumers gained ConsumeCoolant's
      `installFilter` (ConsumeItemList's also re-maps its dumped multipliers) and Block's
      `convertConsumers` reinstalls by that name. `blocks/power` has nothing todo now. The content check
      is unchanged (329 mismatches pending, `block` whole), so the proof is the check's own compare over
      just these classes: all 24 power blocks, power-node to illuminator, match Java's initialized dump
      field by field, shownPlanets included, a battery's `drawer` set aside (upstream makes its DrawMulti
      in init, past the constructed dump; world/draw isn't ported); the combustion generator's filter is
      its reinstalled flammable consumer and knows coal from copper. Ten mutants (statWarmup's divisor,
      the thermal display division, the plan clip factor, both light radii, the diode ratio swapped, the
      beam clip range, the unstable speed, the filter reinstall dropped, the cooldown time) all fail
      their spec.
    - Slice 17, the distribution blocks (`blocks/distribution`, 20 files, and `blocks`, 3 files), on
      2026-12-18: `Conveyor` and `ArmoredConveyor`, `StackConveyor`, the ducts (`Duct`, `DuctJunction`,
      `DuctRouter`, `OverflowDuct`, `StackRouter`), `Junction`, `Router`, `OverflowGate`, `Sorter`,
      `DirectionalUnloader`, the bridges (`ItemBridge`, `BufferedItemBridge`, `DirectionBridge`,
      `DuctBridge`, `DirectionLiquidBridge`) and `MassDriver` (partial throughout: the data, the inits
      that wire the bridge and junction replacements and the clip radii, the live config handlers (an
      item config keyed by the Item module, a point2 one packed relative to the building), the
      positionsValid and minimapColor reads, and `MassDriver.DriverState`/`DriverBulletData`;
      buildings, drawing, stats, Placement and Edges error), with `Autotiler` (partial: SliceMode, the
      holder and the pure defaults live, the blends overloads `blendsBuildPlan`/`blendsInt` and the
      Edges and region paths error), `ControlBlock` tested whole, and `RotBlock` and `ChainedBuilding`
      as ported type-only interfaces. `MassDriver.bullet` stays nil in a hand-made driver, as a
      turret's drawer does (Open problems). `blocks/distribution` has nothing todo now. ContentData's
      stand-in examples moved to the mechanical drill, as the conveyor is a real class now. The
      content check's map compare now matches keys by comparing them, since a sorter's dumped Item
      class key decodes to the Item module, which no key text spells. The content check is unchanged
      (329 mismatches pending, `block` whole), so the proof is the check's own compare over just
      these classes: all 24 distribution blocks, conveyor to reinforced-bridge-conduit, match Java's
      initialized dump field by field, shownPlanets included; conveyor's replacements after init are
      the junction and the bridge conveyor. Ten mutants (positionsValid's `<=`, transformCase's first
      case, the direction clip's half tile, DuctJunction's capacity, conveyor init's DuctBridge
      clause, minDistribute, the plan-line bound, the buffered bridge powered, the armored conveyor
      clause, the sorter's minimap check - the last needed a new no-sortItem case) all fail their spec.
    - Slice 18, the liquid blocks (`blocks/liquid`, 6 files), on 2026-12-18: `LiquidBlock` (partial: the
      data and icons; `drawTiledFrames` errors on the fluid frames), `Conduit` (partial: the data with
      `timerFlow` after Block's timers, init's junction and bridge replacements, and blends; `load`, the
      plan drawing and icons error, and it copies Autotiler's defaults as Conveyor does), `ArmoredConduit`
      (never leaks, blends head-on), `LiquidRouter` (the router, container and tank at their capacities),
      `LiquidJunction` (its `setBars` drops the liquid bar Block's adds; `setStats` errors as Block's does)
      and `LiquidBridge` (ItemBridge for liquids, `Env.any`). Buildings error throughout. `blocks/liquid`
      has nothing todo now. The content check is unchanged (329 mismatches pending, `block` whole), so the
      proof is the check's own compare over just these classes: all 14 liquid blocks, conduit to
      reinforced-liquid-tank, match Java's initialized dump field by field, shownPlanets included;
      conduit's replacements after init are the liquid junction and the bridge conduit, and the reinforced
      conduit keeps the reinforced ones its values set. Nine mutants (LiquidBlock's underwater env,
      timerFlow's slot, hpad's divisor, the junction guard flipped, blends without `hasLiquids`, the
      armored leaks flag, the junction removing the health bar instead, the bridge's env, the router's
      overdrive) all fail their spec. One survivor: ArmoredConduit's `instanceof LiquidJunction` clause
      is unreachable until Edges lands, because `lookingAt` errors before it in every case that reaches it.
    - Slice 19, the production and heat blocks (`blocks/production`, 13 files, and `blocks/heat`, 4 files), on
      2026-12-18: `GenericCrafter` (partial: the data, init's output wiring both ways, afterPatch and the
      liquid-output bar slots; the building, drawer and stats error, and `rotatedOutput` errors on the world),
      `AttributeCrafter` (canPlaceOn over a tile's floors and the efficiency/yield bar slots live) and
      `HeatCrafter`, then the drills: `Drill` (getDrillTime with hardness and multipliers, canMine and countOre
      whole over a tile's ported methods, init adopting a dumped oreCount, drillMultipliers and blockedItems),
      `BeamDrill` (its clip past its range in init; canPlaceOn errors on the world) and `BurstDrill` (its
      speedCurve is Interp's pow2In function), the pumps (`Pump` over LiquidBlock with canPump and canPlaceOn's
      one-liquid rule, `SolidPump` with its attribute sum past `0.00001`, `Fracker` requiring groundOil),
      `Separator` (init finds its ConsumeItems), `Incinerator` and `ItemIncinerator` (data only), `WallCrafter`
      (timerUse after Block's timer, init's hasLiquidBooster; getEfficiency errors on the world), and heat:
      `HeatBlock` and `HeatConsumer` as ported type-only interfaces, `HeatConductor` and `HeatProducer` (the
      heat bar slots; their HeatBlock buildings error). Buildings error throughout. `SingleBlockProducer`
      stays todo: its superclass is the payloads' BlockProducer, so it waits for that family. ContentData's
      and ConsumeItems' spec stand-in examples moved to the vault and the additive reconstructor, as the
      mechanical drill and graphite-press are real classes now. `blocks/heat` has nothing todo now, and
      `blocks/production` only SingleBlockProducer. The content check is unchanged (329 mismatches pending,
      `block` whole), so the proof is the check's own compare over just these classes: all 54 production and
      heat blocks, graphite-press to heat-source, match Java's initialized dump field by field, shownPlanets
      included; a press's outputItems is its outputItem and impact-drill's blocked list is thorium with
      beryllium at 2. Ten mutants (the hardness multiplier, the beam clip's +2, countOre's priority compare,
      SolidPump's threshold as `>=` (which needed a new exact-threshold case), AttributeCrafter's `>=`, the
      crafter's outputLiquid write-back, the burst curve, the heat requirement, timerUse's slot, the pump's
      mixed-liquid guard) all fail their spec.
    - Slice 20, the storage blocks (`blocks/storage`, 3 files), on 2026-12-20: `StorageBlock` (partial: the
      data and `outputsItems`; `incinerateEffect` rolls its 0.3 chance, then errors on Edges), `CoreBlock`
      (partial: the data with `unitType` as UnitTypes.alpha and `landZoomInterp` as Interp's pow3 function,
      init's light and fog radii, postInit's shown-planet sync to the spawn unit, `canBreak`, `canReplace`
      and `canPlaceOn` whole over a tile's ported methods, and the capacity bar slot; CoreBuild, playerSpawn
      past its guard, the core-upgrade place hooks, drawPlace and stats error) and `Unloader` (partial: the
      data, the live Item config over sortItem, init's static `allItems` cache as a module field, and
      setBars' items-bar removal). Rules gained `coreBuildAndConfig` and `buildCostMultiplier` (upstream's
      defaults, in upstream's places) because the core's reads need them. A core is the first ported block
      with a unitCapModifier, so Block's setBars still stops at its maxUnits stat (Stats unported): a content
      core's init is passed over there with its radii already set, and its `barMap` and `stats` are set aside
      in the spec's compare until Stats land, as a battery's drawer was; the capacity bar past that step is
      held on a hand-made core instead. `blocks/storage` has nothing todo now. ContentData.spec's stand-in
      examples moved to the launch pad, as the vault is a real class now. The content check is unchanged
      (329 mismatches pending, `block` whole), so the proof is the check's own compare over just these
      classes: all 11 storage blocks, core-shard to unloader, match Java's initialized dump field by field
      but for a core's barMap and stats above, shownPlanets included; core-shard's lightRadius is 90 and its
      fogRadius 46 after init. Eight mutants (the light factor, the fog padding, canReplace's `>=` (which
      needed a new equal-size case), canPlaceOn's `>` (the same), postInit's sync dropped, the burn chance
      at 0.9, the unloader removing the health bar instead, the rule's default (which needed a new defaults
      case)) all fail their spec.
    - Slice 21, the payload blocks (`blocks/payloads`, 14 files, and production's `SingleBlockProducer`), on
      2026-12-21: `Payload` (partial: the interface defaults and the write/read statics; a unit payload out of a
      stream errors on EntityMapping), `BuildPayload` and `UnitPayload` (partial: the reads and header bytes over
      the carried building or unit; place, update, dump and drawing error), `PayloadBlock` (partial: the data and
      the blends alignment read whole; pushOutput past its threshold on Groups), then the blocks as partial data
      classes: `PayloadConveyor` and `PayloadRouter` (the sort config live), `BlockProducer` (its
      ConsumeItemDynamic live over a fake building's recipe: cached per recipe, amounts ceiled by the build cost
      multiplier; in a content build the dumped consumer only regains its class, so its items stay the dump's
      marker, as ConsumeItemDynamic's header says), `Constructor` (the config live; canProduce and canSort end at
      environmentBuildable, which errors for the planets), `PayloadDeconstructor`, `PayloadLoader` (init live:
      convertConsumers first, then the plain power consumer's usage becomes the dynamic one's base, base plus 40
      while battery charging), `PayloadUnloader`, `PayloadMassDriver` (its DriverState-shaped
      PayloadDriverState, PayloadMassDriverData, the Point2 and int link configs, init's clip; the
      transferEffect stays nil in a hand-made driver, as MassDriver's bullet does, and the dump's effect #355
      fills a content build's), `PayloadSource` (the block and unit configs live) and `PayloadVoid`.
      `SingleBlockProducer` (partial: its result, the router by default) finishes `blocks/production`. Rules
      gained `unitPayloadUpdate` (upstream's default, in upstream's place) for BuildPayload's update guard, and
      `Vars.emptyTile` arrived as BuildPayload's first-use off-map tile (upstream's content-init event creates it
      at Short.MAX_VALUE - 20; here Tile needs the content's air first). The content check learned a renamed
      field (parity's RENAMED): ConsumePowerDynamic's usage lambda, which the port keeps as usageFunc beside the
      hidden superclass `usage@mindustry.world.consumers.ConsumePower`. Buildings, drawing and stats error
      throughout, and getPlanConfigs can only run once every block class lands (it asks stand-ins for
      isVisible). `blocks/payloads` has nothing todo now. The content check is unchanged (329 mismatches
      pending, `block` whole), so the proof is the check's own compare over just these classes: all 14 payload
      blocks, payload-conveyor to payload-void, match Java's initialized dump field by field, shownPlanets
      included; payload-loader's consPower after init is its dynamic consumer with basePowerUse 2. Nine mutants
      (fits' `<=`, blends' slack `<=`, the consumer's ceil as a floor, the conveyor clip factor, the loader's
      charging draw without its base, BuildPayload's type byte, canProduce's maximum `<=` (which needed a new
      size-2 case), pushOutput's threshold, the mass driver's relative pack sign) all fail their spec.
    - Slice 22, the sandbox blocks (`blocks/sandbox`, 6 files), on 2026-12-21: `ItemSource` (partial: the
      data, the live Item config (a removed item configures as none), outputsItems outright and setBars'
      items-bar removal; setStats, icons and drawPlanConfig error), `ItemVoid` (partial: the data;
      acceptsItems with no items of its own, its building's flow counts being a fake module),
      `LiquidSource` (partial: the data, the live Liquid config the same way, icons and setBars'
      liquid-bar removal; drawPlanConfig errors), `LiquidVoid` (partial: the data and the bar removal),
      `PowerSource` (partial: PowerNode's data with a hundred links and its own powerProduction, the
      class's 10000 against the content source's million a second) and `PowerVoid` (partial:
      PowerBlock's data with an unbuffered Float.MAX_VALUE power consumer and no status light; setStats
      errors). Both liquid sandbox blocks extend Block, not LiquidBlock, as upstream's do, and the
      buildings error throughout. `blocks/sandbox` has nothing todo now. The content check is unchanged
      (329 mismatches pending, `block` whole), so the proof is the check's own compare over just these
      classes: all 6 sandbox blocks, item-source to power-void, match Java's initialized dump field by
      field, shownPlanets included; power-source's powerProduction after init is its Blocks value, a
      million a second. Nine mutants (itemsPerSecond, both removed bar names, the removed-config check
      dropped, the liquid capacity, the icons order, maxNodes, the void's usage, acceptsItems) all fail
      their spec.
    - Slice 23, the legacy blocks (`blocks/legacy`, 4 files), on 2026-12-21: `LegacyBlock` (partial: the
      data - out of the editor and the icons - and `removeSelf`, live over the tile, whose remove and
      setBlock error until Vars.world lands), `LegacyCommandCenter` and `LegacyMechPad` (partial: the
      data), and `LegacyUnitFactory` (partial: the data, `replacement` reading Blocks.air at
      construction as upstream's field initializer does, and a `removeSelf` that puts the replacement
      in its place with the old building's rotation, or 0 with no building). The buildings error
      throughout: each subclass's inner Build comes with the buildings, and with it the saved bytes
      those builds only discard (the command center's zero byte, the pad's three floats, the
      factory's build time). `blocks/legacy` has nothing todo now. The content check is unchanged
      (329 mismatches pending, `block` whole), so the proof is the check's own compare over just these
      classes: all 5 legacy blocks, legacy-mech-pad to command-center, match Java's initialized dump
      field by field, shownPlanets included (the two factory variants and the command center are
      anonymous subclasses that only set fields upstream, so they are their superclass here, with the
      air and ground factories as their replacements). Eight mutants (inEditor and generateIcons
      staying true, the base removeSelf dropped, the center's update, the pad's hasPower, the
      factory's solid, its replacement default, and its rotation's sign) all fail their spec.
    - Slice 24, the unit blocks (`blocks/units`, 9 files), on 2026-12-21: `UnitBlock` (partial: the
      data), `UnitFactory` (partial: `UnitPlan` and the plans Seq, the Integer, UnitType and
      UnitCommand configs live over a fake build, the ConsumeItemDynamic clamped to the last plan,
      and initCapacities: twice the largest stack per item, the consumers scaled by the rules'
      unit cost, called the `Rules.unitCost(rules, team)` way, as `Rules.isBanned` is),
      `Reconstructor` (partial: the upgrades pairs, the command config, and capacities read off its
      ConsumeItems, its dumped consumers converted first as PayloadLoader's are), `RepairTower`
      (partial: the heal and ring data, Pal.heal and its half-alpha copy) and `RepairTurret`
      (partial: the data and timers, and init whole: the optional coolant consumer, the power drawn
      only with a target, and the clip past its radius), then `UnitAssembler` (partial:
      `AssemblerUnitPlan` and `YeetData`, getRect whole over Geometry, init's three dynamic
      consumers, and capacities with the plans' liquids through liquidFilter; canPlaceOn errors on
      the world), `UnitAssemblerModule` (partial: the data and tier; getLink errors on the world),
      `UnitCargoLoader` (partial: the manifold and build time, outputsItems outright, the units bar
      slot; canPlaceOn past Block's errors on Units) and `UnitCargoUnloadPoint` (partial: the data
      and the item config, assigned as given with no removed check, unlike ItemSource's). The
      buildings, drawing and stats error throughout. The content check's map compare now matches
      exact keys first (a ported module, or the decode's marker of the same class) before loose
      ones: an unported $javaclass key (Integer, void) compares as any table, so a factory's four
      config keys paired by table-ness and compared the wrong handlers. ConsumeItems.spec's
      adoption case takes the additive reconstructor's dumped consumer between createBaseContent
      and init now, as Reconstructor's own initCapacities adopts it. `blocks/units` has nothing
      todo now. The content check is unchanged (329 mismatches pending, `block` whole), so the
      proof is the check's own compare over just these classes: all 23 unit blocks, unit-cargo-loader
      to unit-repair-tower, match Java's initialized dump field by field, shownPlanets included;
      ground-factory's itemCapacity is 60 after init, the additive reconstructor's 80, and the tank
      assembler's clipSize 264 over its area. Ten mutants (each family's capacity factor, the
      factory's config bound, whose `>=` needed a new plan-count case, the dynamic clamp, the
      assembler rect's halving, the turret's clip without its tile and its timers swapped, the
      tower's glow alpha, and the unload point's stale time) all fail their spec.
    - Slice 25, the campaign blocks (`blocks/campaign`, 3 files, and `blocks/LaunchAnimator`), on
      2026-12-21: `LaunchPad` (partial: the data, outputsItems outright, icons over the nil
      preview region, and the items and progress bar slots; its building and the LaunchPayload
      component error until the buildings and M9's entities), `LandingPad` (partial: the data,
      the reset statics `waiting` and `lastUpdateId` as long halves wired to ResetEvent in the
      static block's place, the item config live past its accessible check up to
      GameState.getPlanet, and init whole: upstream's anonymous ConsumeLiquid as one instance
      carrying its whole-amount efficiency, unupdated; landingPadLanded errors on a tile), and
      `Accelerator` (partial: the data with launchBlock as Blocks.coreNucleus and one pow4In
      function in both zoom interp fields, init sizing capacities and itemCapacity from the
      launch block's requirements and consuming them, the capacity check copying capacities
      out, and the power-buffer bar slot only over a positive requirement). `LaunchAnimator`
      is tested whole but for its music: drawLaunchGlobalZ is upstream's empty default and
      landMusic is nil, as CoreBlock's is. The buildings, drawing and stats error throughout.
      ContentData.spec's stand-in examples moved to the message block, as the launch pad is a
      real class now. `blocks/campaign` has nothing todo now. The content check is unchanged
      (329 mismatches pending, `block` whole), so the proof is the check's own compare over
      just these classes: all 4 campaign blocks, launch-pad to interplanetary-accelerator,
      match Java's initialized dump field by field, shownPlanets included; the accelerator's
      itemCapacity after init is 25000, core-nucleus' bill, and the landing pad's consumer
      takes 1500 water, unupdated. Eight mutants (the capacities index and sum, ringRadPow,
      the efficiency's `>=`, the unupdated flag, the reset's low half, lightSteps, and the
      launch pad's outputsItems) all fail their spec.
    - Slice 26, the logic blocks (`blocks/logic`, 7 files), on 2026-12-21: `LogicBlock` (partial: the data,
      accessible with its playtesting term read off GameState as the field it will be, checkForceDark,
      getLinkName whole, LogicLink with its copy and trySet over a fake executor, and compress/pointConfig
      whole over the Java byte streams, Zlib's bytes differing from Java's Deflater as Strings' do; the code
      config calls readCompressed on its holder and the link config errors past accessibility),
      `MemoryBlock` (partial: the data, accessible, and sense answering the capacity, the rest Block's
      logic error), `MessageBlock` (partial: the data and the text config live - trimmed, newlines kept
      while the counter is at or under maxNewlines, so 25 of them, the building's StringBuilder a plain
      string until the buildings land), `SwitchBlock` (partial: the data and the Boolean config writing
      enabled), `LogicDisplay` (partial: the data, the command constants, GraphicsType, unpackSign, the
      displays list its reset clears, and init's clip with Draw.scl written as its headless 1, which the
      dump's clips confirm; DisplayCmd, the generated struct, waits for M11's executor),
      `TileableLogicDisplay` (partial: the data and MergeBuffer, its displays hiding its parent's as
      Java's does; linkDisplays errors on the buildings) and `CanvasBlock` (partial: the data, the signed
      palette and setPaletteFromString, getByte whole over a buffer, the byte config copying only at the
      building's length, and init adopting the dumped colorToIndex the way Drill adopts its maps before
      it refills it and counts the bits per pixel with log2Int). Block gained the STRING, BYTE_ARRAY and
      CHARACTER config keys beside BOOLEAN and INTEGER. The buildings, stats and drawing error throughout,
      and makePixmap waits for Pixmap. ContentData.spec's stand-in examples moved to a construct block
      (build1), as the message block is a real class now. `blocks/logic` has nothing todo now; of
      `world/blocks` only ConstructBlock, UnitTetherBlock, ExplosionShield, ItemSelection and TileBitmask
      are still todo. The content check is unchanged (329 mismatches pending, `block` whole), so the proof
      is the check's own compare over just these classes: all 17 logic blocks, message to world-switch,
      match Java's initialized dump field by field, shownPlanets included; canvas' bitsPerPixel after init
      is 3 and large-canvas' 4, and logic-display's clipSize 80. Nine mutants (the newline cap's `<=`,
      unpackSign's mask, the display clip without its max, the palette shift, getByte's word shift, the
      capacity sense, the tag length's `<`, the link name's numeric suffix, and compress' short order) all
      fail their spec.
    - Slice 27, the root blocks (`world/blocks`, 5 files), on 2026-12-20: `ConstructBlock` (partial: the
      data under the name its size gives it, `get` over the registry its constructor fills (Vars gained
      `maxBlockSize`, Java's 16), and `isHidden` outright; `new` tells upstream's size from ContentData's
      name as it runs, since the dump names the class itself as every construct block's `subclass`. The
      @Remote finishes guard a nil tile, then error on the world, `constructed` on Call, the sound pitch
      (`shouldPlay`, `calcPitch`, `playRepairSound` past its headless check) on Time.millis, the wall
      clock Time leaves out, and ConstructBuild comes with the buildings), `TileBitmask` (partial: the
      256-entry autotile table; `load` and `loadVariants` error on Core.atlas), `ItemSelection` (partial:
      the eight buildTable forms are one function erroring until the scene tables), and `UnitTetherBlock`
      and `ExplosionShield` as ported type-only interfaces, as RotBlock is. `world/blocks` has nothing
      todo now, and ConstructBlock was the last unported content class, so no entry of any type is a
      stand-in any more: the content check compares `block` instead of skipping it whole (1,726 entries
      compared, 349 mismatches pending, 20 of them blocks'), ContentData.spec's stand-in cases moved to
      that and to a dumped consumer's held $lambda, and ContentParity.spec's mechanism tests take a
      battery's drawer as their block mismatch. The proof is the check's own compare over just
      ConstructBlock (all 16 construct blocks, build1 to build16, match Java's initialized dump field by
      field, shownPlanets included, each one's subclass the ConstructBlock module and `get(size)` itself)
      and `tilebitmask.json`, Java's table replayed entry by entry. Eight mutants (the health, the
      construct and get bounds, isHidden, sync, the name pattern's `+`, TileBitmask's first entry and
      maxBlockSize) all fail their spec.
    - Slice 28, the stats meta (`world/meta`, 7 files), on 2026-12-20: `StatCat` and `Stat` (partial:
      `localized` needs Core.bundle; each registers in its `all` Seq for its id, and StatCat's `function`
      category is read with brackets, a Luau keyword), `StatUnit` (partial the same way; its icon units carry
      Iconc's glyphs by code point), `BlockStatus` tested whole, `StatValue` ported as a type (a value is a
      function), `Stats` (partial: `statInfo`; the one dispatching `add`, `toMap` sorting both levels by id
      when dirty) and `StatValues` (partial: every factory returns a display function that errors on the UI,
      `fixValue` live). On top of them `UnlockableContent` holds a real `stats` (computeStats/checkStats and
      afterPatch's reset live), `Block.setStats` and setBars' maxUnits stat and `CoreBlock.setStats` run, so a
      content core's init now completes: the six cores' `stats` and `barMap` and cliff's `size` (the check's
      RENAMED maps it to cliffSize, at the top level and through an anonymous subclass's `$extends`) left the
      block mismatches (349 pending became 336, blocks' 20 became 7: two battery drawers, build-tower's
      unitType, four shownPlanets). Proof: `stats.json` (every category, stat, unit and status by name, id and
      color, fixValue over float bits, and a Stats add/remove/replace script held by dirty flag and sorted
      shape) and the content check. Six mutants (compareTo reversed, toMap's sort dropped, a category name,
      the active color, add's dirty, fixValue's places) all fail their spec; two survive as unobservable in
      the pure layer (addPercent's scale and the maxUnits sign live inside display closures whose only reader
      is the unported UI). The per-block `setStats` overrides and the consumers' `display` still error
      "(Stats)" by name: they are the next wiring on top of this.
    - Slice 29, the consumers' display (`world/consumers`, 11 files, and LandingPad's anonymous consumer),
      on 2026-12-20: every `display(stats)` that errored "(Stats)" is translated on top of slice 28's Stats -
      the input-or-booster entries (ConsumeItems, both item filters and the efficiency one, ConsumeLiquid,
      ConsumeLiquids, both liquid filters and the flammable one, ConsumePayloadFilter), ConsumePayloads' one
      entry a stack (its display value errors on the UI when called, as a StatValue does), and the power pair
      (a buffer's capacity, a positive usage, a dynamic consumer's displayed usage when it isn't 0, -0's
      nothing included). LandingPad's anonymous ConsumeLiquid shows its whole amount, not a rate. Four files
      whose only gap was this display (ConsumePower, ConsumePowerDynamic, ConsumeItemEfficiency,
      ConsumeLiquidFlammable) and the four item property filters behind ConsumeItemEfficiency are tested
      whole now; the rest stay partial on build (the UI tables). Block.setStats' consumer loop runs now.
      Proof: `stats.json`'s displays (25 cases from Vectors.java's stats(), each consumer on a fresh Stats
      held by the map's shape, the stacks' contents null as display only captures them), replayed by
      ConsumeDisplay.spec over a shared shape helper (tests/statshape.luau). Seven mutants (usage's `>`, the
      buffered branch, the dynamic `~=`, two booster swaps, the capacity stat, the payload stat) all fail
      their spec; two survive as unobservable on both sides (ConsumeItems' timePeriod boundary and every
      `amount * 60` live inside StatValues closures Java can't read back either). The per-block `setStats`
      overrides are the next wiring on top of Stats.
    - Slice 30, the distribution blocks' `setStats` (`blocks/distribution`, 12 files, and
      `blocks/liquid/LiquidJunction`), on 2026-12-21: every override that errored "(Stats)" in those
      families is translated on top of slice 28's Stats - the itemsMoved lines (a conveyor's and a
      junction's displayedSpeed, `60f / speed` for the ducts and bridges, the router's times its
      capacity, the stack conveyor's rounded rate, an item bridge's only past a zero transportTime),
      Junction's second, per-side itemCapacity value and MassDriver's reload value as StatValue
      functions that error on the UI when called (with its range and receiveRate lines), the
      directional unloader's speed line, and the two removals (DuctJunction drops Block's
      itemCapacity, LiquidJunction its liquidCapacity). BufferedItemBridge's super is
      ItemBridge.setStats, so a moving buffered bridge carries itemsMoved twice, as Java's does.
      ArmoredConveyor and StackRouter inherit Conveyor's and DuctRouter's. A hand-made
      DirectionalUnloader still stops in Block.setStats' bundle line (it holds items with no
      capacity). All thirteen stay partial on their buildings. Proof: `stats.json`'s blockstats
      (14 cases from Vectors.java's stats(), each block allocated without its constructor - which
      would register content - with what Block.setStats reads set the same way on both sides),
      replayed by DistributionBlocks.spec and LiquidBlocks.spec over the shape helper; the content
      check is unchanged (336 mismatches pending). Eight mutants (both removals' targets, the
      bridge's `~=`, the buffered super call, Junction's second value's stat, the unloader's and
      the conveyor's stat, a doubled receiveRate) all fail their spec; the numeric one (a duct's
      `60f` halved) survives as unobservable on both sides, inside a StatValues closure as in
      slices 28 and 29. The other families' `setStats` overrides are the next wiring on top of Stats.
    - Slice 31, the production and heat blocks' `setStats` (`blocks/production`, 11 files, and
      `blocks/heat/HeatProducer`), on 2026-12-21: every override that errored "(Stats)" in those
      families is translated on top of slice 28's Stats - GenericCrafter's period and productionTime
      clause with its item and liquid outputs, AttributeCrafter's tiles-or-affinities line (the long
      form past a positive outputScale), HeatCrafter's heat input and max efficiency, HeatProducer's
      heat output past GenericCrafter's, Separator's weighted output value (a StatValue function that
      errors on the UI when called, its sum taken first), the pumps' output lines (SolidPump removes
      Pump's and puts its result liquid back, with its attribute line; Fracker sets its period to the
      item use time first), and the drills' and WallCrafter's tier, speed and booster lines (BurstDrill
      past Drill's, BeamDrill replacing the booster; each drillables filter runs only inside that
      value's display, so it errors on the UI when called, as Junction's value does). A booster line
      beside a boosting consumer reads StatUnit.timesSpeed's bundle text, so it errors there until
      Core.bundle lands, as Block.setStats' instant line does. All twelve stay partial on their
      buildings. Proof: `stats.json`'s blockstats (15 cases past slice 30's, from Vectors.java's
      stats(); blockStatCase now sets the protected consumeBuilder findConsumer reads), replayed by
      ProductionBlocks.spec over the shape helper, with the productionTime clause's two sides, the
      periods and both booster bundle errors held by hand; LiquidBlocks.spec finds its case by name
      now that the list grew. The content check is unchanged (336 mismatches pending). Nine mutants
      (SolidPump's removal target, the tiles/affinities swap, the productionTime clause as an `and`,
      HeatProducer's stat, Drill's booster condition, Fracker's period, BurstDrill's super call,
      Pump's stat, WallCrafter's tiles stat) all fail their spec; the numeric one (a drillSpeed's
      `60f` halved) survives as unobservable on both sides, inside a StatValues closure as in slices
      28 to 30. The power family's `setStats` overrides are the next wiring on top of Stats.
    - Slice 32, the power blocks' `setStats` (`blocks/power`, 10 files), on 2026-12-21: every override
      that errored "(Stats)" in that family is translated on top of slice 28's Stats - PowerGenerator's
      generation line (generationType is Stat.basePowerGeneration now, no longer nil), SolarGenerator's
      remove-and-re-add of it, ConsumeGenerator's period, productionTime and output-liquid lines with
      HeaterGenerator's heat output on top, ThermalGenerator's tiles line with the generation entry
      removed and re-added scaled, the reactors' figure values (NuclearReactor's meltdownTime and
      ImpactReactor's warmupTime as StatValue functions that error on the UI when called, Impact's
      warmup figures computed off consPower first as upstream's are), VariableReactor's heat input, and
      the nodes' range and connections lines (LongPowerNode inherits PowerNode's, as Java's does).
      NuclearReactor's Erekir heat line sits behind its heat and UI guard and errors "(UI)" past it:
      Vars gained `ui`, nil in the pure core as upstream's is headless, so the guard keeps the line out
      here as it does in Java's vectors. All ten stay partial on their buildings. Proof: `stats.json`'s
      blockstats (13 cases past slice 31's, from Vectors.java's stats(); each generator case sets
      generationType back, an allocated one's being null), replayed by PowerBlocks.spec over the shape
      helper, with the three periods, both figure values, the productionTime gate's empty side and the
      heat line's guard (past it, and cold beside it) held by hand. The content check is unchanged (336
      mismatches pending). Twelve mutants (the super call, both removals and re-adds' stats, the tiles
      stat, a period, both gates, the meltdown and heat stats, the UI guard flipped, both nodes' stats)
      all fail their spec; the numeric one (a thermal generation's `60f` halved) survives as
      unobservable on both sides, inside a StatValues closure as in slices 28 to 31. The defense
      family's and the turrets' `setStats` overrides are the next wiring on top of Stats.
    - Slice 33, the defense blocks' and turrets' `setStats` (`blocks/defense`, 9 files, and
      `blocks/defense/turrets`, 12 files), on 2026-12-21: every override that errored "(Stats)" in
      those families is translated on top of slice 28's Stats - Wall's deflect and lightning lines
      and ShieldWall's shield health past Wall's, ShockMine's damage value and ShockwaveTower's
      damage, range and reload lines, the projectors' periods, repair, range and shield lines with
      their item-booster replacements (Mend's, Regen's and Force's read their unit's bundle text
      there, so they error beside a consumer until Core.bundle lands, and Force's second booster
      value errors on the UI when called, as Junction's does; Overdrive's needs `hasBoost`),
      BuildTurret's build speed past BaseTurret's range and activation lines, and the turret chain
      (ReloadTurret's coolant booster replacement, Turret's inaccuracy, reload, targeting, ammo-use
      and heat lines, the fed turrets' ammo entries with ItemTurret's and PayloadAmmoTurret's
      itemCapacity removed, ContinuousTurret's reload and inaccuracy removed,
      ContinuousLiquidTurret's liquid use mirrored onto each bullet, LaserTurret's booster swapped
      for its coolant input (its chain runs ReloadTurret's booster first, as Java's does),
      PointDefenseTurret's reload and damage, and TractorBeamTurret's targeting and damage lines,
      its status line formatting through the bundle so it errors there). Ten files' now-unused
      `notPorted` helpers went with their stubs. All 21 stay partial on their buildings. Proof:
      `stats.json`'s blockstats (27 cases past slice 32's, from Vectors.java's stats()), replayed by
      Wall.spec, DefenseBlocks.spec, BuildTurret.spec and Turrets.spec over the shape helper, with
      the four projector periods, ShockMine's damage value, the booster bundle errors, the liquid
      mirroring and the status line's chance gate held by hand; the content check is unchanged (336
      mismatches pending). Eighteen mutants (the deflect, activation, coolant, ammo-use and
      max-heat conditions, Force's period gate, Overdrive's boost gate, Regen's period field, the
      tractor's chance gate, four stat swaps, three removal targets, the mirroring, and the build
      speed's stat) all fail their spec; the numeric one (a shockwave reload's `60f` halved)
      survives as unobservable on both sides, inside a StatValues closure as in slices 28 to 32.
      The unit blocks' `setStats` overrides are the next wiring on top of Stats.
    - Slice 34, the unit blocks' `setStats` (`blocks/units`, 6 files), on 2026-12-21: every override
      that errored "(Stats)" in that family is translated on top of slice 28's Stats - RepairTower's
      and RepairTurret's range and repair-speed lines (the turret's coolant booster replacement
      reads Core.bundle's "bar.strength" text, so it errors there while coolant is accepted, its
      removal of a boosting consumer's entry already done), UnitAssemblerModule's module tier,
      Reconstructor's period and production time with its upgrades output value, and UnitFactory's
      itemCapacity removal and UnitAssembler's output value (each output value a StatValue function
      that errors on the UI when called, as Separator's does). All six stay partial on their
      buildings. Proof: `stats.json`'s blockstats (6 cases past slice 33's, from Vectors.java's
      stats(); the cooled turret is no case, since its bundle text is read in setStats itself),
      replayed by UnitBlocks.spec over the shape helper, with the reconstructor's period, the three
      output values and the cooled turret's booster removal and bundle error held by hand; the
      content check is unchanged (336 mismatches pending). Nine mutants (the factory's removal
      target, the reconstructor's period and production stat, the tower's range stat and its super
      call, the turret's coolant gate and booster removal, the assembler's output stat, the module's
      tier stat) all fail their spec; the numeric one (a heal amount's `60f` halved) survives as
      unobservable on both sides, inside a StatValues closure as in slices 28 to 33. The payload
      blocks' `setStats` overrides are the next wiring on top of Stats.
    - Slice 35, the payload, campaign, logic and sandbox blocks' and the Unloader's `setStats`
      (`blocks/payloads`, 3 files; `blocks/campaign`, 2 files; `blocks/logic`, 3 files;
      `blocks/sandbox`, 2 files; and `blocks/storage/Unloader`), on 2026-12-21: every remaining
      block override that errored "(Stats)" is translated on top of slice 28's Stats -
      Constructor's output range and build-speed percent past BlockProducer's, the payload
      capacities as squared StatValues (PayloadConveyor's limit, and PayloadMassDriver's size
      with its reload and shoot-range lines), the pads' launch and cooldown seconds,
      LogicBlock's link range and instructions behind its privileged gate, MemoryBlock's
      capacity, LogicDisplay's size text (a tileable display inherits it, as Java's does),
      ItemSource's output rate, PowerVoid's power-use removal past PowerBlock's, and the
      Unloader's speed. Four files' now-unused `notPorted` helpers went with their stubs
      (Constructor, MemoryBlock, LogicDisplay and PowerVoid). PowerVoid's only gap was this
      override (upstream's class is its constructor and this method, on PowerBlock's building),
      so it is tested whole now; the other ten stay partial on their buildings. No block
      override errors "(Stats)" now: the remaining ones are the content types' (Item, Liquid,
      StatusEffect, UnitType and the weapons'). Proof: `stats.json`'s blockstats (13 cases past
      slice 34's, from Vectors.java's stats(); blockStatCase takes the block's consumers now, so
      a powered PowerVoid's case lands Block's powerUse entry first and the removal shows, and a
      privileged LogicBlock case holds the gate's closed side), replayed by PayloadBlocks.spec,
      CampaignBlocks.spec, LogicBlocks.spec, SandboxBlocks.spec and StorageBlocks.spec over the
      shape helper, with the two squared capacity values and the tileable display's inherited
      shape held by hand; the content check is unchanged (336 mismatches pending). Fourteen
      mutants (ten stat swaps, the privileged gate flipped, a super call dropped, and the
      void's removal dropped and retargeted) all fail their spec; the numeric one (a payload
      driver's reload `60f` halved) survives as unobservable on both sides, inside a StatValues
      closure as in slices 28 to 34. That finishes the per-block `setStats` wiring on top of
      Stats; the world and the save formats are next in this item.
    - Slice 36, the small world files (`world`, 8 files), on 2026-12-21: `Edges` (tested whole: the angle-sorted
      edge and inside-edge rings for every size and the pixel polygons, built at load as upstream's static block
      builds them; the three getFacingEdge forms one dispatching function over Vars.world), `ItemBuffer` and
      `DirectionalItemBuffer` (tested whole: the TimeItem, BufferItem and BufferItemLegacy packings as flat
      32-bit halves as in LongSeq, the generated structs' unmasked sign-extended time shift included; Java's
      wedged states kept - an overflowing accept leaves index moved, ItemBuffer's read clamps it to length - 1
      and the directional read doesn't), `CachedTile` (tested whole: Tile's subclass with a silent preChanged
      and a changeBuild that wires the item, liquid and power modules), `TileGen`, `WorldParams` and
      `WorldContext`'s defaults (its end() is World's context's finish), and `ColorMapper` (the last block wins
      a shared map color, opaque black is air). Edges landed in its callers in the same change: Block's
      getEdges and getInsideEdges, Autotiler's lookingAt and the facing-edge clause of blendsArmored in
      Autotiler, ArmoredConveyor and Duct (Java calls getFacingEdge twice there; it only reads the grid, so
      once answers for both), and StorageBlock.incinerateEffect whole over the facing edges (the burn errors
      with Effect's at until M9); Block's, DistributionBlocks', LiquidBlocks' and StorageBlocks' specs assert
      the real answers over a fake world of real tiles where they asserted the stub's error. Proof:
      `edges.json` and `buffers.json` from Vectors.java's edges() and buffers() (the rings and polygons by
      float bits, the packings over the short and float edges, scripts snapshot by snapshot, ColorMapper over
      four blocks in a bare loader, two sharing a color and one black); the content check is unchanged (336
      mismatches pending). Thirteen mutants (the ring's bot, the size bound, the polygon index, the facing
      clamp, poll's `>=`, the read clamp, the item shift, the sign extension, the power module, the black
      override, TileGen's floor, saveInfo's default): twelve fail their spec; one survives as equivalent (a
      wider mask in the legacy time's high part, which intBitsToFloat's 32-bit mask drops as Java's `(int)`
      cast does). Of `world` outside its packages only Build is still todo.
    - Slice 37, the crafter and generator drawers (`world/draw`, 21 files, and Arc's `Blending`), on
      2026-12-21: `DrawBlock` (partial: the empty hooks, icons with finalIcons up to the atlas, and
      expectCrafter; drawPlan is `drawPlanBlock` beside the drawPlan field, and port-only `adopt` gives a
      dumped drawer its class) and the 20 subclasses a content block's drawer uses - DrawMulti and
      DrawLiquidTile tested (the one's delegation order, the other's pad filling), the rest partial data
      classes whose draw errors on rendering and whose load errors at the atlas past
      its live guards (DrawFlame's and DrawPlasma's emitLight, DrawLiquidRegion's hasLiquids fault,
      DrawLiquidOutputs' no-output returns). `Blending` is partial the same way (its factors as Gl's values,
      apply on Gl). Block's init and afterPatch adopt a dumped drawer, and ContentData fills a
      constructor-made drawer only from a dump of its own class, so a DrawMulti is never filled into a
      DrawDefault; an adopted Interp object (a PowIn by its power) stays the dump's table for the content
      check, where a hand-made one holds the function. Battery's checkDrawDefault installs its DrawMulti
      (upstream's anonymous DrawPower as one instance holding the battery's own colors), and GenericCrafter,
      PowerGenerator, Pump, Separator, HeatConductor and RegenProjector delegate load, icons and
      drawPlanRegion to theirs, with HeatProducer's, HeaterGenerator's and ImpactReactor's constructor
      combos real. Both batteries' drawers match the initialized dump now (334 mismatches pending, blocks' 7
      became 5), ContentParity.spec's mechanism tests take build-tower's unitType as their block mismatch,
      and PowerBlocks' compare no longer sets a drawer aside. The remaining 15 draw files (DrawTurret and
      the part-based and particle drawers) wait with DrawPart. Proof: `drawers.json` from Vectors.java's
      drawers() (40 constructor cases by field, floats by their bits, a PowIn by its samples) and the content
      check. Nine mutants (DrawRegion's layer, DrawPower's suffix, the liquid tile's pad bound, the heat
      region's constructor dispatch, Blending.additive's dst, DrawMulti's first drawer skipped, ContentData's
      drawer class guard dropped, Block's adoption dropped, a battery's light colors swapped) all fail
      their spec.
    - Slice 38, `Build` (`world`, 1 file), on 2026-12-21: `Build` (partial: validPlace and its
      IgnoreUnits form, checkNoUnitOverlap up to Units, validBreak, contactsGround/Shallows and
      getEnemyOverlap up to the indexer whole; beginBreak and beginPlace translated in upstream's order,
      erroring at the world writes they reach - Tile.setBlock, the ConstructBlock finishes, Tile.remove,
      Effect.at, the rotate sound, fogControl in the derelict-repair branch). What it reads went live in
      the same change: Rules' placement fields (derelictRepair, enemyCoreBuildRadius with buildRadius,
      polygonCoreProtection, placeRangeCheck, allowEnvironmentDeconstruct, staticFog, the factory delay
      pair and planet, nil for the first Rules as upstream's is), GameState.getPlanet, Team.rules()/items()
      and factory activation, Teams' closest-enemy-core and build-radius queries, Block's
      environmentBuildable and isOverPlacementLimit (the payload blocks' canProduce/canSort now answer),
      World's getDarkness whole (border, limited area and a sector's circle term) and checkMapArea,
      EventType's three build events, TeamComp's closest-core readers, and Vars' nil fogControl/indexer.
      `world` outside its packages has nothing todo now. Proof: `build.json` from Vectors.java's build()
      (the whole game booted headless like ContentDump, 14 cases and 84 queries written out with their
      setups and replayed in rebuilt worlds, getDarkness by float bits with placements on its exact-3
      boundary) and hand specs for the named errors, the events and beginPlace/beginBreak's order. The
      content check is unchanged (334 mismatches pending). Fourteen mutants (both darkness `>= 3` checks,
      the multiblock offset, the env-deconstruct clause, the polygon team compare, the shallows center
      tile, edgeBlend, the sector step, the build-radius tile margin, the placement limit's `>=`, the
      400 radius and quickRotate's mod): thirteen fail their spec; one is equivalent (getDarkness'
      `circleDst >= 0` for `> 0`: `max(0, dark)` never moves a non-negative dark).
    - Slice 39, the turret and particle drawers with the DrawParts (`world/draw`, 15 files, and
      `entities/part`, 7 files), on 2026-12-21: `DrawPart` (tested whole: the fields, `PartParams`,
      `PartMove` and `PartProgress` as Luau functions with their combinators - `addPartProgress`,
      `mulPartProgress` and `curveInterp` beside the float forms; `sin`'s two arities are one with an
      optional offset), its six subclasses as partial data classes (`RegionPart` with live
      `getOutlines`, `EffectSpawnerPart` stopping at Effect past its live paused check and holding
      `Fx.sparkShoot`), and the 15 drawers slice 37 left: `DrawTurret` (its ammo parts copied out of
      their Seqs, outlines and icons live, `drawTurret` and `drawHeat` whole over absent regions),
      `DrawBlockParts` (fills `DrawPart.params` and runs its parts, so each part's own draw errors),
      and the bubble, cell, circle, frame, glow, weave, particle, piston, pulse, shape, side-region
      and spike drawers with their warmup guards live where upstream returns. Turret holds a real
      `DrawTurret` now and delegates load, icons, the plan and outlines to it; `DrawBlock.adopt`
      gives a dumped drawer's parts (and their children, moves and child params) their classes
      through `DrawPart.adopt`, so a content turret's barrels are RegionParts. `world/draw` and
      `entities/part` have nothing todo now. Proof: `drawers.json` past slice 37's cases (81 in all
      from Vectors.java's drawers(): the new constructors by field, a Seq by its items' classes, a
      PartProgress by its samples on three probes - the combinators two deep, sin and absin held by
      hand against Mathf - and a lambda Interp by its samples, its class name carrying an address;
      an Effect field is recorded by type, Fx being unloaded in the harness, and the spec pins
      `Fx.sparkShoot`) and the content check (unchanged, 334 mismatches pending: adoption changes
      no field). Fourteen mutants (inv's `1 -`, getClamp's clamp, set's side reset, the blending
      constructor's outline, the shadow layer's half step, a glow constructor's dispatch, the block
      parts' inverted reload, the ammo pairs' step, both warmup guards' bounds, delay's divisor,
      adoption dropped, sustain's min, the spawner's effect) all fail their spec.
    - Slice 40, two small content accessors, on 2026-12-21: `ContentLoader.statusEffects()` (upstream's
      `getBy(ContentType.status)`, beside `items()` and `liquids()`) and `UnlockableContent`'s emoji trio
      (`emoji()` is "", `emojiChar()` 0 and `hasEmoji()` false, as Fonts' never-loaded icon maps answer
      headless). A started wiring of the content types' own `setStats` (Item, Liquid, StatusEffect and
      UnitType) was taken back out whole: their specs still hold each to error "(Stats)", UnitType's was
      only its header and requires, and slices 28 to 35 landed each block family's setStats with its
      stats vectors and spec updates in the same change, which that wiring still needs.
    - Slice 41, the content types' own `setStats` (`type`, 4 files, and `type/weapons`, 2 files), on
      2026-12-21: the wiring slice 40 took back out, landed the slices 28 to 35 way. `Item`'s and
      `Liquid`'s percents, `StatusEffect`'s multipliers, damage, interval, sorted opposites and
      affinities (its reaction and transition-damage lines format Stat.damage's bundle text, so they
      error there, as a drill's booster line does; its reactive lookup reads slice 40's
      `ContentLoader.statusEffects()` through a lazy Vars), and `UnitType`'s list (the range line is
      Java's String overload, its StatUnit a format argument; the leg-splash value and the drillables
      filter run only inside their displays, as a drill's do; the Payloadc line reads `sample`
      through UnitType's `isA`, so it stays closed until M9's example unit). `Weapon.addStats`' gates
      are live in upstream's order (each row errors on the UI table, and past both the ammo display
      does), with `PointDefenseWeapon`'s bundle line before them and `RepairBeamWeapon`'s row. No
      `setStats` or `addStats` errors "(Stats)" now. Proof: `stats.json`'s contentstats (16 cases
      past slice 35's, from Vectors.java's stats(): each type allocated with what setStats reads set,
      over an empty loader the reactive lookup and the requirement scan read; the full unit's
      `firstRequirements` set back by reflection, its sample a plain unit, so the Payloadc line's
      closed side shows), replayed by Item.spec, Liquid.spec, StatusEffect.spec and UnitType.spec over
      the shape helper, with both bundle errors and their already-added entries held by hand; the
      content check is unchanged (334 mismatches pending). Twelve mutants (two stat swaps, the
      damage and reactive `>`s, the interval and leg-splash `and`s, a multiplier gate, the flying
      gate, the mineTier bound, the abilities display, both weapon gates) all fail their spec; the
      numeric one (a crush damage's `* 5f` halved) survives as unobservable on both sides, inside a
      StatValues closure as in slices 28 to 35, and the Payloadc line's open side is unreachable
      until M9, as its header notes.
## Next

`docs/HANDOFF_PROMPT_PART1.md` is the prompt to start each new session with: setup, the validation loops, how to run
subagents, and this queue. `main` holds all the work: pull request #1 merged
`claude/steady-alnilam-wip` and `fix/test-job-upstream` into it on 2026-12-17 (21c2fae). Start new work from `main`.

1. Reconcile `port/wip/`. Done on 2026-12-12: three worktree subagents reconciled the patches slice by slice
   (ItemStack and BlockModule; Block and the meta classes; the environment blocks), each reviewed, merged with
   Loop 2 green, and the patches deleted. Review caught one agent error: `BlockFlag.extinguisher` is real
   (upstream line 22) and was restored after the agent dropped it as hallucinated.
2. Arc's JSON layer: `JsonValue`, `JsonReader`, `JsonWriter`, `Json`, `UBJson`, `Base64Coder` and
   `SerializationException`. Saves and map metadata read through it. Done on 2026-12-12 (single session, no
   subagents): everything is ported and tested except `Json`, which is partial (settings, tags, serializers,
   value-level reads and writes are exact; field reflection waits for the M3/M4 component decision).
3. The Building base and the entity component model. Done on 2026-12-12: `docs/ENTITY_COMPONENTS.md` records
   the decision (comp files become mixin modules 1:1, entity classes become assembly modules with flattened merged
   methods, I/O field lists come from the committed upstream revision files via a Lune extraction tool, per-type
   unit classes with identical comp sets share one module). No porting yet; step 4 builds on it.
4. M4, the rest: port the content classes, shrinking `port/content-pending.json`. That means `Planet` (its init gives
   items and liquids their `shownPlanets`), `BulletType` and its kin, `UnitType`, `SectorPreset`, `TechTree`,
   `Effect`, `Teams` and `ItemModule`. Then the world (`World`, `Tile`, buffer-backed `Tiles`) and the map and save
   formats (`MapIO`, `SaveIO`, every `SaveVersion`). M4 is done when the content check passes with nothing pending,
   every built-in map loads, and a save then load round-trips. In progress 2026-12-12: three worktree subagents for
   content classes, world/tiles, and the entity-I/O tool plus the `Building` base; entity and world slices reviewed
   and merged (tracker grew an `also` field for entity assemblies, `docs/ENTITY_COMPONENTS.md` records the rule);
   the content-classes slice is still running. Done since: `LiquidModule`, `LiquidStack` and a partial `ItemSeq`
   (M4 slice 4 above), with BuildingComp's item and liquid branches live, then `PowerModule` with `PowerGraph`,
   the power consumers and BuildingComp's power branches (M4 slice 5 above), then upstream's `PowerTests` and
   `PowerTestFixture` at their upstream test paths (above), then the weapons and `UnitType.init` (M4 slice 6
   above), which cleared the bullet pending fields and most of the tread effects, then `CellLiquid` (M4 slice 7
   above), which cleared `liquid/neoplasm`, then `PlanetGrid`, `Sector`, `SectorInfo` and `Plane` (M4 slice 8
   above), which cleared `planet.sectors`, `sector.sector` and `sector.shieldSectors`, then the abilities
   (M4 slice 9 above), which cleared the ability fields under `unit` and gave `UnitType.init` real abilities,
   then the liquid consumers with `BaseTurret`/`BuildTurret` and `dummy` as a UnitType (M4 slice 10 above),
   which cleared `weather/rain.splashes`, narrowed the effect pending to `effect#427` and made `unit`
   compared instead of skipped, then the walls and doors with `Block.postInit`'s planet auto-assign and
   the `Planets` holder (M4 slice 11 above), which made all 29 wall blocks compare clean under `block`,
   then the item and liquid-list consumers with Block's `consumeItem(s)`/`consumeLiquids` builders (M4
   slice 12 above), then the payload consumers with `PayloadStack`/`PayloadSeq` and BuildingComp's
   `getPayloads` (M4 slice 13 above), which finishes `world/consumers`, then the rest of the defense blocks
   with a `UnitTypes` holder and the dumped-coolant filter reinstall (M4 slice 14 above), which finishes
   `blocks/defense` outside the turrets, then the turrets with `UnitSorts` (M4 slice 15 above), which
   finishes `blocks/defense`, then the power blocks with the dumped-filter reinstall generalized to every
   fixed-lambda consumer (M4 slice 16 above), which finishes `blocks/power`, then the distribution
   blocks with Autotiler and the building interfaces (M4 slice 17 above), which finishes
   `blocks/distribution`, then the liquid blocks (M4 slice 18 above), which finishes `blocks/liquid`,
   then the production and heat blocks (M4 slice 19 above), which finishes `blocks/heat` and
   `blocks/production` but for `SingleBlockProducer`, whose BlockProducer superclass waits for the payloads,
   then the storage blocks with Rules' core fields (M4 slice 20 above), which finishes `blocks/storage`,
   then the payload blocks with Rules' payload rule and Vars' empty tile (M4 slice 21 above), which
   finishes `blocks/payloads` and, with SingleBlockProducer, `blocks/production`, then the sandbox
   blocks (M4 slice 22 above), which finishes `blocks/sandbox`, then the legacy blocks (M4 slice 23 above), which finishes `blocks/legacy`,
   then the unit blocks (M4 slice 24 above), which finishes `blocks/units`, then the campaign blocks
   with LaunchAnimator (M4 slice 25 above), which finishes `blocks/campaign`, then the logic blocks
   (M4 slice 26 above), which finishes `blocks/logic`, then the root blocks (M4 slice 27 above),
   which finishes `world/blocks` and leaves no content entry of any type a stand-in, then the stats
   meta with Block's and CoreBlock's setStats and cliff's RENAMED size (M4 slice 28 above), then the
   consumers' display on those Stats (M4 slice 29 above), then the distribution blocks' and
   LiquidJunction's setStats on those Stats (M4 slice 30 above), then the production and heat
   blocks' setStats on those Stats (M4 slice 31 above), then the power blocks' setStats on those Stats
   (M4 slice 32 above), then the defense blocks' and turrets' setStats on those Stats
   (M4 slice 33 above), then the unit blocks' setStats on those Stats (M4 slice 34 above), then
   the payload, campaign, logic and sandbox blocks' and the Unloader's setStats on those Stats
   (M4 slice 35 above), which finishes the per-block setStats wiring (the content types' own
   setStats - Item, Liquid, StatusEffect, UnitType and the weapons' - still error "(Stats)"), then
   the small world files with Edges wired into its callers (M4 slice 36 above), which finishes
   `world` outside its packages but for Build, then the crafter and generator drawers with their
   owners wired (M4 slice 37 above), which clears both batteries' drawers, then Build with the
   rules fields, team queries, darkness and placement checks it reads (M4 slice 38 above), which
   finishes `world` outside its packages, then the turret and particle drawers with the DrawParts
   (M4 slice 39 above), which finishes `world/draw` and `entities/part`, then two small content
   accessors, `ContentLoader.statusEffects()` and UnlockableContent's empty-map emoji (M4 slice 40
   above), then the content types' own setStats with the weapons' addStats gates (M4 slice 41
   above), which finishes the Stats wiring slices 28 to 35 began.
   Next in this item: what keeps `block` in port/content-pending.json, now that the type is compared:
   its 5 mismatches are build-tower's unitType (BuildTurret's unmade turret unit, M9, with
   `effect#427`'s tread effect) and four shownPlanets the check's tree substitute doesn't give
   (their family specs hold them to the dump directly); `unit` is M9's entities. Then the rest of
   the world (Tile's and World's paths through a loaded Vars.world) and the save formats.
   (The families named here before slice 35 - payloads, campaign, logic, sandbox and storage's
   Unloader - are done, slice 35 above.)
5. M3's loose ends:
   - `SerializationException` stays todo until something throws it.
   - Zlib.deflate needs dynamic Huffman codes. Java's output is about 20% smaller on map-like data, which matters
     for saves under DataStore's 4 MB limit.
   - The open problems below.
6. M5 to M17 in `docs/PLAN.md` order.

Last check on 2026-12-21, in the working tree (uncommitted, for the driver to commit): `rodustry-gate` passed
(format, lint, lint-roblox, types, types-roblox, tracker, test, content, build), with 1,393 tests passing in
227 specs. 256 of 1,245 upstream files are settled (tested 163, ported 39, replaced 27, skipped 27, partial 309,
to do 680). The tracker grew Arc's g3d extension in slice 8, so the total is 1,245 files, not 1,232.

The CI fix: `EntityIO.spec` replays upstream's revision files and `classids.properties`, but the `test` job never
fetched `upstream/`, so both of its cases failed in CI (1,036 passed, 2 failed at 50a1b53). The job now restores
the tracker job's upstream cache and runs `tools/fetch-upstream.sh`.

## Required checks

`main`'s branch protection should require these CI jobs: `format`, `lint`, `types`, `test`, `build`, `tracker`,
`content` and `parity`. M17 adds `bench`; add it to the protection once it exists.

## For the person

- The repository is public. Protect `main` with the required checks above, and allow auto-merge.
- Bring the work branch into `main` with a pull request from `fix/test-job-upstream` (52 commits ahead, 0 behind).
- The `v0.1.0` tag was made on 50a1b53, on the work branch, while 944 files were still to do. Part 1's done rule
  (nothing todo or partial, every check green) wasn't met, and the tagged commit's `test` check was red. Decide
  whether it stays as a pre-release or moves once Part 1 is done.

## Open problems

- `Simplex.spec` fails by 1 ulp in `rawTiled` on ARM Macs (macOS libm vs Linux libm): 8 calls differ in the last
  place. It passes on Linux CI and failed the same way on a clean `main` checkout, so it is environmental and
  pre-existing, not a regression. Sessions on Apple silicon ignore this one failure.
- `Num.parseFloat` rounds twice and doesn't read hex floats. Jval's private `parseFloating` is exact: move it to
  `src/core/java` and make `Num.parseFloat` use it.
- `PropertiesUtils` (bundles, Version, Mods, CrashHandler) needs a Reader stand-in, and its `store` with a date reads
  the clock: port it without the date.
- `Obj.utf16` goes through `utf8.codes`, which rejects the 3-byte form of a lone surrogate that `tools/json.luau`
  writes; `JavaString` reads that form. Make `Obj.utf16` use `JavaString`'s decoder.
- Sounds and music terms (LICENSES.md, What follows): a person asks Anuke, or decides to replace them. This blocks
  nothing until Part 3 ships assets.
- A Java array of nulls (`new TextureRegion[12]`, rain's `splashes`) decodes to an empty Luau table. Rendering state;
  fix it when the pipeline needs arrays of nulls. (The content check no longer needs the length: slice 10
  compares arrays without their trailing nulls.)
- `BuildTurret.init` making its turret unit (upstream's 70th unit, `effect#427`'s tread effect) waits for a
  decision together with the units (M9): `ContentLoader.spec` still holds the post-init unit count to the
  constructed dump's 69, so that spec has to check the constructed counts before init (and the turret unit
  after it) in the same change that creates the unit. Until then init errors not yet ported there.
- A color upstream shares between fields (`noiseColor = color`) comes back from the dump as two Color objects.
- `StatusEffect.update` draws its random visual effect, and so uses `Mathf.rand`, only when the game isn't headless.
  When Unit is ported, decide how Rodustry treats `Vars.headless` so the simulation stays deterministic.
- A content constructor that makes other content in a field initializer (MassDriver's `new MassDriverBolt()`,
  which registers as a bullet) duplicates it in a ContentData build: the dump carries the bolt as its own
  bullet entry, so constructing it again registers an orphan 203rd bullet. `MassDriver.bullet` therefore
  stays nil in a hand-made driver until ContentData gains a registerCreated-style path for bullets (the
  effects one is `registerCreatedEffect`); a content build's reference resolves to the dump's bolt.
