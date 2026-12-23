// Rodustry: original file (GPL-3.0).
// The maps lane's test vectors (docs/LANES.md): what upstream's map filters and generators do to fixed inputs, over
// the real content of a headless game, written to RODUSTRY_OUT/vectors/<name>.json. The Luau specs under
// tests/core/maps check the port against them. Run it as docs/HANDOFF_PROMPT_PART1.md's Loop 3 runs Vectors.java.
//
// Floats are written as their bits, an unsigned int. A map is three strings, a character a tile in row order: the
// tile's floor, overlay and block, as the character's place in the file's palette from 'A' (48 codes on, skipping the
// quote and the backslash, which JSON escapes).
package rodustry;

import arc.*;
import arc.files.*;
import arc.math.*;
import arc.struct.*;
import mindustry.*;
import mindustry.ai.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.ctype.*;
import mindustry.game.*;
import mindustry.maps.filters.*;
import mindustry.maps.filters.GenerateFilter.*;
import mindustry.type.*;
import mindustry.world.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.*;

public class VectorsMaps{
    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        Path dir = Paths.get(out, "vectors");
        Files.createDirectories(dir);
        Throwable[] error = {null};
        boolean[] done = {false};
        ApplicationCore core = new ApplicationCore(){
            @Override
            public void setup(){
                try{
                    Core.settings.setDataDirectory(new Fi(Files.createTempDirectory("rodustry-maps").toFile()));
                    Vars.headless = true;
                    Vars.net = new mindustry.net.Net(null);
                    Vars.tree = new FileTree();
                    Vars.init();
                    Vars.world = new World();
                    Vars.content.createBaseContent();
                    add(Vars.logic = new Logic());
                    add(Vars.netServer = new NetServer());
                    Vars.content.init();
                    put(dir, "filters", filters());
                    put(dir, "generators", generators());
                    put(dir, "planets", planets());
                    put(dir, "filemaps", "{\"scripts\": " + scripts() + ",\n\"maps\": " + fileMaps() + ",\n\"named\": " + named() + ",\n\"real\": " + realMaps() + "}\n");
                }catch(Throwable t){
                    error[0] = t;
                }
                done[0] = true;
            }
        };
        new arc.backend.headless.HeadlessApplication(core, t -> error[0] = t);
        while(!done[0] && error[0] == null) Thread.sleep(10);
        if(error[0] != null) throw new Exception(error[0]);
    }

    static void put(Path dir, String name, String text) throws Exception{
        Files.write(dir.resolve(name + ".json"), text.getBytes(StandardCharsets.UTF_8));
    }

    static String bits(float f){
        return Long.toString(Float.floatToRawIntBits(f) & 0xffffffffL);
    }

    static String quote(String s){
        return "\"" + s + "\"";
    }

    static Block blockNamed(String name){
        Block block = Vars.content.getByName(ContentType.block, name);
        if(block == null) throw new IllegalArgumentException("no block " + name);
        return block;
    }

    /** The blocks a file's maps use, in the order they were first written. */
    static class Palette{
        final List<Block> blocks = new ArrayList<>();

        char code(Block b){
            int i = blocks.indexOf(b);
            if(i == -1){
                i = blocks.size();
                blocks.add(b);
            }
            char c = (char)('0' + i);
            if(c >= '\\') c++;
            return c;
        }

        String json(){
            StringJoiner j = new StringJoiner(", ", "[", "]");
            for(Block b : blocks) j.add(quote(b.name));
            return j.toString();
        }
    }

    static String layer(Palette p, Tiles tiles, java.util.function.Function<Tile, Block> of){
        StringBuilder b = new StringBuilder();
        for(int i = 0; i < tiles.width * tiles.height; i++) b.append(p.code(of.apply(tiles.geti(i))));
        return quote(b.toString());
    }

    static String layers(Palette p, Tiles tiles){
        return "\"floor\": " + layer(p, tiles, Tile::floor) + ", \"overlay\": " + layer(p, tiles, Tile::overlay)
            + ", \"block\": " + layer(p, tiles, Tile::block);
    }

    static String packed(Tiles tiles){
        StringJoiner j = new StringJoiner(", ", "[", "]");
        for(int i = 0; i < tiles.width * tiles.height; i++) j.add(quote(Long.toHexString(tiles.geti(i).getPackedData())));
        return j.toString();
    }

    // ---- filters

    static final String[] floors = {"stone", "sand-floor", "grass", "darksand", "shallow-water", "deep-water", "sand-water", "space", "ice"};
    static final String[] overlays = {"ore-copper", "ore-lead", "pebbles", "spawn", "ore-wall-beryllium"};
    static final String[] walls = {"stone-wall", "sand-wall", "boulder", "copper-wall", "spore-pine"};

    /** A patchy map: 3x3 patches of one floor, overlay and wall, a fifth of the tiles redrawn on their own. */
    static Tiles patchy(int width, int height, long seed, boolean data){
        Rand rand = new Rand(seed);
        String[][] patches = new String[(width / 3 + 1) * (height / 3 + 1)][];
        for(int i = 0; i < patches.length; i++) patches[i] = draw(rand);
        Tiles tiles = Vars.world.resize(width, height);
        for(int i = 0; i < width * height; i++){
            int x = i % width, y = i / width;
            String[] at = rand.chance(0.2) ? draw(rand) : patches[(x / 3) + (y / 3) * (width / 3 + 1)];
            Tile tile = new Tile(x, y, blockNamed(at[0]), blockNamed(at[1]), blockNamed(at[2]));
            if(data) tile.setPackedData(rand.nextLong());
            tiles.set(x, y, tile);
        }
        return tiles;
    }

    static String[] draw(Rand rand){
        return new String[]{
            floors[rand.random(floors.length - 1)],
            rand.chance(0.5) ? "air" : overlays[rand.random(overlays.length - 1)],
            rand.chance(0.5) ? "air" : walls[rand.random(walls.length - 1)]
        };
    }

    static GenerateFilter with(GenerateFilter f, int seed, Object... fields) throws Exception{
        f.seed = seed;
        for(int i = 0; i < fields.length; i += 2){
            Object v = fields[i + 1];
            f.getClass().getField((String)fields[i]).set(f, v instanceof String s ? blockNamed(s) : v);
        }
        return f;
    }

    /** A filter's public fields: name to [type, value]. */
    static String fields(GenerateFilter f) throws Exception{
        StringJoiner j = new StringJoiner(", ", "{", "}");
        for(Field field : f.getClass().getFields()){
            if(Modifier.isStatic(field.getModifiers())) continue;
            Object v = field.get(f);
            String text;
            if(v == null) text = "[\"null\"]";
            else if(v instanceof Float x) text = "[\"F\", " + bits(x) + "]";
            else if(v instanceof Integer || v instanceof Boolean) text = "[\"V\", " + v + "]";
            else if(v instanceof Block b) text = "[\"B\", " + quote(b.name) + "]";
            else if(v instanceof Seq<?> s && s.isEmpty()) text = "[\"empty\"]";
            else throw new IllegalStateException(field.getName());
            j.add(quote(field.getName()) + ": " + text);
        }
        return j.toString();
    }

    static Object read(Object o, String name) throws Exception{
        Field f = o.getClass().getDeclaredField(name);
        f.setAccessible(true);
        return f.get(o);
    }

    static String filterCase(Palette p, GenerateFilter f, int w, int h, long mapSeed, boolean withData) throws Exception{
        Vars.world.setGenerating(true);
        Tiles tiles = patchy(w, h, mapSeed, withData);
        String before = layers(p, tiles), data = packed(tiles);
        GenerateInput in = new GenerateInput();
        // the grid as it was, as World.loadMap and the editor's preview give their filters
        in.begin(w, h, tiles::getn);
        f.apply(tiles, in);
        String after = "{" + layers(p, tiles) + "}", dataAfter = packed(tiles);
        Vars.world.setGenerating(false);
        return "{\"filter\": " + quote(f.getClass().getSimpleName()) + ", \"fields\": " + fields(f) + ", \"w\": " + w
            + ", \"h\": " + h + ", " + before + (withData ? ", \"data\": " + data : "") + ", \"after\": " + after
            + (data.equals(dataAfter) ? "" : ", \"dataAfter\": " + dataAfter) + "}";
    }

    static float call(GenerateFilter f, String name, Class<?>[] types, Object... args) throws Exception{
        Class<?> c = f.getClass();
        while(true){
            try{
                Method m = c.getDeclaredMethod(name, types);
                m.setAccessible(true);
                return (float)m.invoke(f, args);
            }catch(NoSuchMethodException e){
                c = c.getSuperclass();
                if(c == null) throw e;
            }
        }
    }

    static String filters() throws Exception{
        Palette p = new Palette();
        StringJoiner cases = new StringJoiner(",\n", "[\n", "\n]");
        GenerateFilter[] list = {
            with(new BlendFilter(), 0),
            with(new BlendFilter(), 0, "radius", 3.9f, "block", "stone", "floor", "stone-wall"),
            with(new BlendFilter(), 0, "radius", 1f, "block", "ore-copper", "floor", "grass", "ignore", "stone"),
            with(new BlendFilter(), 0, "radius", 2f, "block", "sand-wall", "floor", "boulder", "ignore", "stone-wall"),
            with(new BlendFilter(), 0, "block", "air"),
            with(new ClearFilter(), 0),
            with(new ClearFilter(), 0, "target", "stone-wall"),
            with(new ClearFilter(), 0, "target", "ore-copper"),
            with(new ClearFilter(), 0, "target", "ore-copper", "replace", "ore-lead", "ignore", "grass"),
            with(new ClearFilter(), 0, "target", "stone-wall", "replace", "sand-wall", "ignore", "pebbles"),
            with(new ClearFilter(), 0, "target", "boulder", "replace", "ice", "ignore", "stone-wall"),
            with(new ClearFilter(), 0, "target", "grass", "replace", "deep-water"),
            with(new DistortFilter(), 0),
            with(new DistortFilter(), 912345678, "scl", 12.3f, "mag", 17.7f),
            with(new MedianFilter(), 0),
            with(new MedianFilter(), 0, "radius", 1.5f, "percentile", 0.9f),
            with(new MedianFilter(), 0, "radius", 3f, "percentile", 1f),
            with(new MedianFilter(), 0, "radius", 1f, "percentile", 0.1f),
            with(new OreMedianFilter(), 0),
            with(new OreMedianFilter(), 0, "radius", 1f, "percentile", 0.7f),
            with(new OreMedianFilter(), 0, "radius", 4.2f, "percentile", 1f),
            with(new MirrorFilter(), 0),
            with(new MirrorFilter(), 0, "angle", 90),
            with(new MirrorFilter(), 0, "angle", 0),
            with(new MirrorFilter(), 0, "angle", 135),
            with(new MirrorFilter(), 0, "angle", 180, "axisX", 0.25f, "axisY", 0.7f),
            with(new MirrorFilter(), 0, "angle", 300, "rotate", true),
            with(new MirrorFilter(), 0, "angle", 30, "axisX", 1.5f, "axisY", -1f),
            with(new NoiseFilter(), 0),
            with(new NoiseFilter(), 55, "scl", 7.7f, "threshold", 0.45f, "octaves", 2.5f, "falloff", 0.3f, "tilt", 1.3f, "target", "grass"),
            with(new NoiseFilter(), -9, "scl", 11f, "target", "sand-wall", "block", "boulder", "floor", "air"),
            with(new NoiseFilter(), 2147483647, "scl", 5f, "threshold", 0.6f, "block", "air", "floor", "ice", "tilt", -0.7f),
            with(new OreFilter(), 0, "threshold", 0.5f),
            with(new OreFilter(), 77, "scl", 6.1f, "threshold", 0.4f, "tilt", 0.9f, "ore", "ore-lead", "target", "stone"),
            with(new OreFilter(), 78, "scl", 6.1f, "threshold", 0.4f, "target", "pebbles", "ore", "ore-titanium"),
            with(new RiverNoiseFilter(), 0),
            with(new RiverNoiseFilter(), 13, "scl", 14.4f, "threshold", -0.2f, "threshold2", 0.3f, "octaves", 3.8f, "falloff", 0.7f, "target", "stone"),
            with(new RiverNoiseFilter(), 2147483647, "scl", 9f, "target", "stone-wall", "block", "spore-pine", "floor", "air"),
            with(new RiverNoiseFilter(), 5, "scl", 9f, "block", "air", "floor2", "air"),
            with(new ScatterFilter(), 3, "chance", 0.3f, "block", "boulder"),
            with(new ScatterFilter(), 4, "chance", 0.4f, "block", "ore-lead", "flooronto", "grass"),
            with(new ScatterFilter(), 2147483640, "chance", 0.5f, "floor", "ice", "flooronto", "stone"),
            with(new ScatterFilter(), 999999999, "chance", 0.25f, "floor", "darksand", "block", "sand-wall"),
            with(new TerrainFilter(), 0),
            with(new TerrainFilter(), 21, "scl", 8.8f, "threshold", 0.7f, "octaves", 4f, "falloff", 0.6f, "magnitude", 0.8f, "circleScl", 1.1f, "tilt", 0.4f, "floor", "grass", "block", "sand-wall"),
        };
        int n = 0;
        for(GenerateFilter f : list){
            // tile data takes the most room, and only MirrorFilter moves it
            boolean data = f instanceof MirrorFilter || n % 11 == 0;
            cases.add(filterCase(p, f, 24, 24, 100 + n, data));
            cases.add(filterCase(p, f, 27, 17, 500 + n, data));
            n++;
        }
        // one tile across: MirrorFilter's axis has nowhere to go
        for(int angle : new int[]{45, 90, 180}){
            cases.add(filterCase(p, with(new MirrorFilter(), 0, "angle", angle), 1, 9, 900 + angle, true));
            cases.add(filterCase(p, with(new MirrorFilter(), 0, "angle", angle, "axisX", 0.3f, "axisY", 0.8f), 2, 9, 901 + angle, true));
            cases.add(filterCase(p, with(new MirrorFilter(), 0, "angle", angle), 9, 1, 902 + angle, true));
        }

        // Every class: its defaults, its flags and its options, with what each setter leaves behind.
        StringJoiner classes = new StringJoiner(",\n", "[\n", "\n]");
        GenerateFilter[] all = {new BlendFilter(), new ClearFilter(), new CoreSpawnFilter(), new DistortFilter(),
            new EnemySpawnFilter(), new LogicFilter(), new MedianFilter(), new MirrorFilter(), new NoiseFilter(),
            new OreFilter(), new OreMedianFilter(), new RandomItemFilter(), new RiverNoiseFilter(), new ScatterFilter(),
            new SpawnPathFilter(), new TerrainFilter()};
        Block other = blockNamed("ice");
        for(GenerateFilter f : all){
            String defaults = fields(f);
            StringJoiner options = new StringJoiner(", ", "[", "]");
            for(FilterOption o : f.options()){
                String kind = o.getClass().getSimpleName();
                if(kind.isEmpty()){
                    options.add("{\"kind\": \"\"}");
                    continue;
                }
                StringBuilder b = new StringBuilder("{\"kind\": " + quote(kind) + ", \"name\": " + quote((String)read(o, "name")));
                if(kind.equals("SliderOption")){
                    b.append(", \"min\": ").append(bits((float)read(o, "min"))).append(", \"max\": ").append(bits((float)read(o, "max")))
                        .append(", \"step\": ").append(bits((float)read(o, "step"))).append(", \"value\": ")
                        .append(bits(((arc.func.Floatp)read(o, "getter")).get()));
                    ((arc.func.Floatc)read(o, "setter")).get(7.75f);
                }else if(kind.equals("BlockOption")){
                    b.append(", \"value\": ").append(quote(((arc.func.Prov<Block>)read(o, "supplier")).get().name));
                    // which of FilterOption's predicates it uses
                    for(Field field : FilterOption.class.getFields()){
                        if(Modifier.isStatic(field.getModifiers()) && field.get(null) == read(o, "filter")){
                            b.append(", \"filter\": ").append(quote(field.getName()));
                        }
                    }
                    ((arc.func.Cons<Block>)read(o, "consumer")).get(other);
                }else{
                    b.append(", \"value\": ").append(((arc.func.Boolp)read(o, "getter")).get());
                    ((arc.func.Boolc)read(o, "setter")).get(true);
                }
                options.add(b.append(", \"after\": ").append(fields(f)).append("}").toString());
            }
            classes.add("{\"filter\": " + quote(f.getClass().getSimpleName()) + ", \"fields\": " + defaults
                + ", \"simpleName\": " + quote(f.simpleName()) + ", \"icon\": " + (int)f.icon() + ", \"buffered\": "
                + f.isBuffered() + ", \"post\": " + f.isPost() + ", \"options\": " + options + "}");
        }

        // The block predicates, headless, over every block.
        StringJoiner predicates = new StringJoiner(", ", "{", "}");
        for(Field field : FilterOption.class.getFields()){
            if(!Modifier.isStatic(field.getModifiers())) continue;
            StringJoiner names = new StringJoiner(", ", "[", "]");
            for(Block b : Vars.content.blocks()){
                if(((arc.func.Boolf<Block>)field.get(null)).get(b)) names.add(quote(b.name));
            }
            predicates.add(quote(field.getName()) + ": " + names);
        }

        // The noise helpers on their own.
        StringJoiner noise = new StringJoiner(",\n", "[\n", "\n]");
        Rand rand = new Rand(4242);
        Class<?> F = float.class, I = int.class, G = GenerateInput.class;
        for(int i = 0; i < 60; i++){
            GenerateFilter f = new ClearFilter();
            f.seed = i % 7 == 0 ? Integer.MAX_VALUE - i : rand.random(999999999);
            GenerateInput in = new GenerateInput();
            in.x = rand.random(500);
            in.y = rand.random(500);
            float x = rand.range(300f), y = rand.range(300f), scl = rand.random(1f, 90f), mag = rand.random(0.1f, 30f);
            float falloff = rand.random(0.1f, 1f), octaves = rand.random(1f, 5f);
            int offset = rand.random(20), whole = rand.random(1, 5);
            StringJoiner b = new StringJoiner(", ", "{", "}");
            b.add("\"seed\": " + f.seed).add("\"ix\": " + in.x).add("\"iy\": " + in.y).add("\"x\": " + bits(x))
                .add("\"y\": " + bits(y)).add("\"scl\": " + bits(scl)).add("\"mag\": " + bits(mag))
                .add("\"falloff\": " + bits(falloff)).add("\"octaves\": " + bits(octaves)).add("\"offset\": " + offset)
                .add("\"whole\": " + whole);
            b.add("\"offsetNoise\": " + bits(call(f, "noise", new Class<?>[]{I, G, F, F}, offset, in, scl, mag)));
            b.add("\"inputNoise\": " + bits(call(f, "noise", new Class<?>[]{G, F, F}, in, scl, mag)));
            b.add("\"inputOctaves\": " + bits(call(f, "noise", new Class<?>[]{G, F, F, F, F}, in, scl, mag, octaves, falloff)));
            b.add("\"noise\": " + bits(call(f, "noise", new Class<?>[]{F, F, F, F, F, F}, x, y, scl, mag, octaves, falloff)));
            b.add("\"rnoise\": " + bits(call(f, "rnoise", new Class<?>[]{F, F, F, F}, x, y, scl, mag)));
            b.add("\"rnoiseOctaves\": " + bits(call(f, "rnoise", new Class<?>[]{F, F, I, F, F, F}, x, y, whole, scl, falloff, mag)));
            b.add("\"chance\": " + bits(call(f, "chance", new Class<?>[]{I, I}, in.x, in.y)));
            // MirrorFilter's own
            MirrorFilter m = new MirrorFilter();
            float axis = rand.random(-0.2f, 1.2f);
            b.add("\"axis\": " + bits(axis)).add("\"coord\": " + bits(call(m, "coord", new Class<?>[]{F, I}, axis, in.x)));
            arc.math.geom.Vec2 v = new arc.math.geom.Vec2(x, y);
            Method clip = MirrorFilter.class.getDeclaredMethod("clipHalfLine", arc.math.geom.Vec2.class, F, F, F, F);
            clip.setAccessible(true);
            clip.invoke(m, v, -scl, -mag, scl + 1f, mag + 2f);
            b.add("\"clipX\": " + bits(v.x)).add("\"clipY\": " + bits(v.y));
            noise.add(b.toString());
        }

        return "{\"cases\": " + cases + ",\n\"classes\": " + classes + ",\n\"predicates\": " + predicates
            + ",\n\"noise\": " + noise + ",\n\"paths\": " + spawnPaths(p) + ",\n\"post\": " + postFilters(p) + ",\n\"palette\": " + p.json() + "}\n";
    }

    /** The filters that draw from Mathf.rand: seeded, over a map with several cores, spawns and containers. */
    static String postFilters(Palette p) throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(int seed = 0; seed < 12; seed++){
            for(int kind = 0; kind < 3; kind++){
                Vars.state = new GameState();
                Vars.world.setGenerating(true);
                Tiles tiles = Vars.world.resize(20, 20);
                tiles.fill();
                Rand rand = new Rand(seed);
                StringJoiner placed = new StringJoiner(", ", "[", "]");
                for(int i = 0; i < 9; i++){
                    // one 6x6 cell each, so that nothing overlaps
                    int x = 2 + (i % 3) * 6, y = 2 + (i / 3) * 6;
                    String block = kind == 0 ? "core-shard" : kind == 2 ? (i == 4 ? "core-shard" : i % 2 == 0 ? "container" : "vault") : "spawn";
                    Team team = rand.chance(0.75) ? Team.sharded : Team.crux;
                    if(kind == 1) tiles.getn(x, y).setOverlay(blockNamed(block));
                    else tiles.getn(x, y).setBlock(blockNamed(block), team);
                    placed.add("[" + x + ", " + y + ", " + quote(block) + ", " + team.id + "]");
                }
                GenerateFilter f;
                if(kind == 0){
                    f = new CoreSpawnFilter();
                    ((CoreSpawnFilter)f).amount = seed % 4;
                }else if(kind == 1){
                    f = new EnemySpawnFilter();
                    ((EnemySpawnFilter)f).amount = seed;
                }else{
                    RandomItemFilter r = new RandomItemFilter();
                    r.chance = seed == 0 ? 1f : 0.55f;
                    r.drops = Seq.with(new ItemStack(Items.copper, 500), new ItemStack(Items.lead, 30), new ItemStack(Items.titanium, 4000));
                    f = r;
                }
                Mathf.rand.setSeed(seed * 31 + 5);
                f.apply(tiles, new GenerateInput());
                StringJoiner after = new StringJoiner(", ", "[", "]");
                for(int i = 0; i < 9; i++){
                    Tile tile = tiles.getn(2 + (i % 3) * 6, 2 + (i / 3) * 6);
                    if(kind == 0) after.add(quote(tile.block().name));
                    else if(kind == 1) after.add(quote(tile.overlay().name));
                    else after.add("[" + tile.build.items.get(Items.copper) + ", " + tile.build.items.get(Items.lead) + ", " + tile.build.items.get(Items.titanium) + "]");
                }
                Vars.world.setGenerating(false);
                out.add("{\"filter\": " + quote(f.getClass().getSimpleName()) + ", \"rand\": " + (seed * 31 + 5) + ", \"amount\": "
                    + (kind == 0 ? seed % 4 : seed) + ", \"chance\": " + bits(kind == 2 ? ((RandomItemFilter)f).chance : 0f)
                    + ", \"placed\": " + placed + ", \"after\": " + after + ", \"next\": " + Mathf.rand.nextInt(1000000) + "}");
            }
        }
        Vars.state = new GameState();
        return out.toString();
    }

    /** SpawnPathFilter over patchy maps with cores of three teams, the wave team's among them, and three spawns. */
    static String spawnPaths(Palette p) throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(int n = 0; n < 10; n++){
            Vars.state = new GameState();
            Vars.world.setGenerating(true);
            Tiles tiles = patchy(30, 24, 7000 + n, false);
            // patchy's own spawns are too many
            for(Tile tile : tiles) if(tile.overlay() == Blocks.spawn) tile.setOverlay(Blocks.air);
            Rand rand = new Rand(n);
            StringJoiner cores = new StringJoiner(", ", "[", "]");
            Team[] teams = {Team.sharded, Team.crux, n % 2 == 0 ? Team.green : Team.sharded};
            for(int i = 0; i < 3; i++){
                int x = 3 + i * 10 + rand.random(3), y = 2 + rand.random(18);
                tiles.getn(x, y).setBlock(Blocks.coreShard, teams[i]);
                cores.add("[" + x + ", " + y + ", " + teams[i].id + "]");
            }
            for(int i = 0; i < 3; i++) tiles.getn(rand.random(29), rand.random(23)).setOverlay(Blocks.spawn);
            String before = layers(p, tiles);
            SpawnPathFilter f = new SpawnPathFilter();
            if(n > 0) f.radius = n % 4;
            if(n % 3 == 1) f.block = Blocks.stoneWall;
            f.apply(tiles, new GenerateInput());
            out.add("{\"w\": 30, \"h\": 24, \"radius\": " + f.radius + ", \"wall\": " + quote(f.block.name) + ", \"cores\": " + cores
                + ", " + before + ", \"after\": {" + layers(p, tiles) + "}}");
            Vars.world.setGenerating(false);
        }
        Vars.state = new GameState();
        return out.toString();
    }

    // ---- generators

    /** BasicGenerator's passes, over noise of its own: the abstract noise is plain Simplex. */
    static class PassGenerator extends mindustry.maps.generators.BasicGenerator{
        int seed;

        @Override
        protected float noise(float x, float y, double octaves, double falloff, double scl, double mag){
            return arc.util.noise.Simplex.noise2d(seed, octaves, falloff, 1.0 / scl, x, y) * (float)mag;
        }

        void start(Tiles tiles, int seed){
            this.tiles = tiles;
            this.width = tiles.width;
            this.height = tiles.height;
            this.seed = seed;
            rand.setSeed(seed);
        }

        int next(){
            return rand.nextInt(1000000);
        }

        float noise4(float x, float y, double scl, double mag){
            return noise(x, y, scl, mag);
        }
    }

    static String arg(Object v){
        if(v instanceof Float f) return "[\"F\", " + bits(f) + "]";
        if(v instanceof Double d) return "[\"D\", " + quote(String.format("%016x", Double.doubleToRawLongBits(d))) + "]";
        if(v instanceof Integer i) return "[\"I\", " + i + "]";
        if(v instanceof String b) return "[\"B\", " + quote(b) + "]";
        if(v instanceof String[] list){
            StringJoiner j = new StringJoiner(", ", "[", "]");
            for(String b : list) j.add(quote(b));
            return "[\"L\", " + j + "]";
        }
        throw new IllegalArgumentException("" + v);
    }

    interface Pass{
        void run(PassGenerator g);
    }

    static final class PassCase{
        final String op;
        final Pass pass;
        final Object[] args;

        PassCase(String op, Pass pass, Object... args){
            this.op = op;
            this.pass = pass;
            this.args = args;
        }
    }

    static String passes(Palette p) throws Exception{
        List<PassCase> list = new ArrayList<>();
        list.add(new PassCase("median", g -> g.median(2), 2));
        list.add(new PassCase("median", g -> g.median(1, 0.9), 1, 0.9));
        list.add(new PassCase("median", g -> g.median(3, 0.6, Blocks.grass), 3, 0.6, "grass"));
        list.add(new PassCase("ores", g -> g.ores(Seq.with(Blocks.oreCopper, Blocks.oreLead, Blocks.oreTitanium)), (Object)new String[]{"ore-copper", "ore-lead", "ore-titanium"}));
        list.add(new PassCase("ore", g -> g.ore(Blocks.oreThorium, Blocks.stone, 4f, 0.5f), "ore-thorium", "stone", 4f, 0.5f));
        list.add(new PassCase("ore", g -> g.ore(Blocks.oreCopper, Blocks.grass, 5.3f, 0.2f), "ore-copper", "grass", 5.3f, 0.2f));
        list.add(new PassCase("oreAround", g -> g.oreAround(Blocks.oreLead, Blocks.stoneWall, 3, 12f, 0.45f), "ore-lead", "stone-wall", 3, 12f, 0.45f));
        list.add(new PassCase("oreAround", g -> g.oreAround(Blocks.oreTitanium, Blocks.sandWall, 1, 5f, 0.6f), "ore-titanium", "sand-wall", 1, 5f, 0.6f));
        list.add(new PassCase("wallOre", g -> g.wallOre(Blocks.stoneWall, Blocks.graphiticWall, 9f, 0.5f), "stone-wall", "graphitic-wall", 9f, 0.5f));
        list.add(new PassCase("wallOre", g -> g.wallOre(Blocks.sandWall, Blocks.wallOreBeryllium, 6f, 0.45f), "sand-wall", "ore-wall-beryllium", 6f, 0.45f));
        list.add(new PassCase("cliffs", g -> g.cliffs()));
        list.add(new PassCase("terrain", g -> g.terrain(Blocks.stoneWall, 20f, 0.95f, 0.6f), "stone-wall", 20f, 0.95f, 0.6f));
        list.add(new PassCase("terrain", g -> g.terrain(Blocks.iceWall, 7f, 0.4f, 1.3f), "ice-wall", 7f, 0.4f, 1.3f));
        list.add(new PassCase("noiseBlock", g -> g.noise(Blocks.ice, Blocks.iceWall, 3, 0.6f, 4f, 0.5f), "ice", "ice-wall", 3, 0.6f, 4f, 0.5f));
        list.add(new PassCase("overlay", g -> g.overlay(Blocks.stone, Blocks.pebbles, 0.5f, 2, 0.5f, 9f, 0.4f), "stone", "pebbles", 0.5f, 2, 0.5f, 9f, 0.4f));
        for(int i = 0; i < 6; i++) list.add(new PassCase("tech", g -> g.tech()));
        list.add(new PassCase("tech", g -> g.tech(Blocks.metalFloor, Blocks.metalFloor2, Blocks.scrapWall), "metal-floor", "metal-floor-2", "scrap-wall"));
        list.add(new PassCase("distort", g -> g.distort(10f, 12f), 10f, 12f));
        list.add(new PassCase("distort", g -> g.distort(4.4f, 3.3f), 4.4f, 3.3f));
        list.add(new PassCase("scatter", g -> g.scatter(Blocks.stone, Blocks.craters, 0.3f), "stone", "craters", 0.3f));
        list.add(new PassCase("scatter", g -> g.scatter(Blocks.stoneWall, Blocks.boulder, 0.6f), "stone-wall", "boulder", 0.6f));
        list.add(new PassCase("cells", g -> g.cells(4), 4));
        list.add(new PassCase("cells", g -> g.cells(1), 1));
        list.add(new PassCase("cells", g -> g.cells(2, 5, 7, 2), 2, 5, 7, 2));
        list.add(new PassCase("decoration", g -> g.decoration(0.5f), 0.5f));
        list.add(new PassCase("blend", g -> g.blend(Blocks.grass, Blocks.ice, 1.5f), "grass", "ice", 1.5f));
        list.add(new PassCase("blend", g -> g.blend(Blocks.stoneWall, Blocks.darksand, 3f), "stone-wall", "darksand", 3f));
        list.add(new PassCase("erase", g -> g.erase(10, 3, 6), 10, 3, 6));
        list.add(new PassCase("trimDark", g -> g.trimDark()));
        list.add(new PassCase("median", g -> g.median(2, 1.0), 2, 1.0));
        list.add(new PassCase("distort", g -> g.distort(7f, 25f), 7f, 25f));
        list.add(new PassCase("distort", g -> g.distort(9f, 30f), 9f, 30f));
        list.add(new PassCase("blend", g -> g.blend(Blocks.stone, Blocks.grass, 1f), "stone", "grass", 1f));
        list.add(new PassCase("blend", g -> g.blend(Blocks.grass, Blocks.stone, 2f), "grass", "stone", 2f));

        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        int n = 0;
        for(PassCase c : list){
            for(int size = 0; size < 2; size++){
                n++;
                Vars.state = new GameState();
                Vars.world.setGenerating(true);
                boolean tech = c.op.equals("tech");
                Tiles tiles = tech ? patchy(60 + n % 7, 60, 900 + n, false) : patchy(size == 0 ? 30 : 23, size == 0 ? 30 : 35, 900 + n, false);
                String before = layers(p, tiles);
                PassGenerator g = new PassGenerator();
                g.start(tiles, 7000 + n * 13);
                c.pass.run(g);
                StringJoiner args = new StringJoiner(", ", "[", "]");
                for(Object a : c.args) args.add(arg(a));
                String data = "";
                if(c.op.equals("cliffs")){
                    StringJoiner d = new StringJoiner(", ", "[", "]");
                    for(Tile t : tiles) d.add("" + t.data);
                    data = ", \"tileData\": " + d;
                }
                out.add("{\"op\": " + quote(c.op) + ", \"args\": " + args + ", \"seed\": " + (7000 + n * 13) + ", \"w\": " + tiles.width
                    + ", \"h\": " + tiles.height + ", " + before + ", \"after\": {" + layers(p, tiles) + "}" + data
                    + ", \"next\": " + g.next() + "}");
                Vars.world.setGenerating(false);
            }
        }
        return out.toString();
    }

    /**
     * tech() over maps one tile high and 200 sections long, for its noise's thresholds. One tile of ground in each
     * section is all the noise needs. Each is the seed, which sections it covered and the next random number.
     */
    static String techs(){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(int seed = 0; seed < 30; seed++){
            Vars.state = new GameState();
            Vars.world.setGenerating(true);
            Tiles tiles = Vars.world.resize(4000, 1);
            for(int i = 0; i < 4000; i++) tiles.seti(i, new Tile(i, 0, i % 20 == 0 ? Blocks.stone : Blocks.deepwater, Blocks.air, Blocks.air));
            PassGenerator g = new PassGenerator();
            g.start(tiles, seed);
            g.tech();
            StringBuilder covered = new StringBuilder();
            for(int i = 0; i < 4000; i += 20) covered.append(tiles.geti(i).floor() == Blocks.stone ? '0' : '1');
            out.add("[" + seed + ", " + quote(covered.toString()) + ", " + g.next() + "]");
            Vars.world.setGenerating(false);
        }
        return out.toString();
    }

    /** trimDark() over walls that carry their darkness, as a loaded map's do. */
    static String trims(Palette p){
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(int seed = 0; seed < 3; seed++){
            Vars.state = new GameState();
            Vars.world.setGenerating(true);
            Tiles tiles = patchy(18, 20, 300 + seed, false);
            Rand r = new Rand(seed);
            StringBuilder data = new StringBuilder();
            for(Tile t : tiles){
                t.data = (byte)(r.chance(0.8) ? 0 : r.random(1, 4));
                data.append((int)t.data);
            }
            String before = layers(p, tiles);
            PassGenerator g = new PassGenerator();
            g.start(tiles, seed);
            g.trimDark();
            out.add("{\"w\": 18, \"h\": 20, \"data\": " + quote(data.toString()) + ", " + before + ", \"after\": {" + layers(p, tiles) + "}}");
            Vars.world.setGenerating(false);
        }
        return out.toString();
    }

    /** The queries a generator makes of its tiles, and inverseFloodFill and removeWall, over one map. */
    static String queries(Palette p) throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(int seed = 0; seed < 4; seed++){
            Vars.state = new GameState();
            Vars.world.setGenerating(true);
            Tiles tiles = patchy(25, 21, 40 + seed, false);
            String before = layers(p, tiles);
            PassGenerator g = new PassGenerator();
            g.start(tiles, seed);
            StringBuilder wall = new StringBuilder(), air = new StringBuilder(), near = new StringBuilder();
            for(int i = 0; i < tiles.width * tiles.height; i++){
                int x = i % tiles.width, y = i / tiles.width;
                wall.append(g.nearWall(x, y) ? '1' : '0');
                air.append(g.nearAir(x, y) ? '1' : '0');
                near.append(g.near(x, y, 2, Blocks.stoneWall) ? '1' : '0');
            }
            g.removeWall(12, 9, 5, b -> b == Blocks.stoneWall || b == Blocks.boulder);
            String removed = "{" + layers(p, tiles) + "}";
            Tile start = null;
            for(Tile t : tiles) if(t.block() == Blocks.air && start == null && t.x > 3 + seed) start = t;
            g.inverseFloodFill(start);
            String filled = "{" + layers(p, tiles) + "}";
            g.brush(Seq.with(tiles.getn(2, 2), tiles.getn(3, 3), tiles.getn(24, 20)), 3);
            StringJoiner noise = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < 20; i++) noise.add(bits(g.noise4(i * 3.3f - 9f, i * 7.1f, 0.2 + i, 1 + i * 0.3)));
            out.add("{\"w\": 25, \"h\": 21, \"seed\": " + seed + ", " + before + ", \"nearWall\": " + quote(wall.toString())
                + ", \"nearAir\": " + quote(air.toString()) + ", \"near\": " + quote(near.toString()) + ", \"removed\": " + removed
                + ", \"start\": [" + start.x + ", " + start.y + "], \"filled\": " + filled + ", \"brushed\": {" + layers(p, tiles) + "}, \"noise\": " + noise + "}");
            Vars.world.setGenerating(false);
        }
        return out.toString();
    }

    /** A PlanetGenerator with nothing of its own but the names it makes public. */
    static class BarePlanetGenerator extends mindustry.maps.generators.PlanetGenerator{
        float at(Sector sector, float x, float y, double octaves, double falloff, double scl, double mag){
            this.sector = sector;
            return noise(x, y, octaves, falloff, scl, mag);
        }
    }

    static String planetGenerator() throws Exception{
        BarePlanetGenerator g = new BarePlanetGenerator();
        StringBuilder out = new StringBuilder("{");
        StringJoiner sizes = new StringJoiner(", ", "[", "]"), noise = new StringJoiner(", ", "[", "]");
        Rand rand = new Rand(8);
        for(Sector s : Planets.serpulo.sectors){
            sizes.add("" + g.getSectorSize(s));
            if(s.id % 6 == 0){
                float x = rand.range(400f), y = rand.range(400f);
                double scl = 1 + rand.random(80f), mag = rand.random(9f), falloff = rand.random(0.2f, 0.9f), octaves = rand.random(1, 6);
                noise.add("[" + s.id + ", " + bits(x) + ", " + bits(y) + ", " + octaves + ", " + bits((float)falloff) + ", " + bits((float)scl) + ", "
                    + bits((float)mag) + ", " + bits(g.at(s, x, y, octaves, (float)falloff, (float)scl, (float)mag)) + "]");
            }
        }
        out.append("\"sizes\": ").append(sizes).append(",\n\"noise\": ").append(noise);

        // weather by terrain: a map of one floor and a scattering of another
        StringJoiner weather = new StringJoiner(",\n", "[\n", "\n]");
        String[][] terrains = {{"snow", "stone"}, {"ice", "sand-floor"}, {"grass", "shallow-water"}, {"grass", "stone"}, {"sand-floor", "stone"},
            {"sand-floor", "deep-water"}, {"spore-moss", "stone"}, {"moss", "shallow-water"}, {"darksand-tainted-water", "stone"}, {"stone", "tar"},
            {"darksand", "deep-water"}, {"ice-snow", "spore-moss"}};
        int n = 0;
        // one floor's count comes to about 30 on the narrow maps, where it starts to matter
        int[] narrow = new int[42];
        Arrays.fill(narrow, 6);
        narrow[0] = 24;
        narrow[1] = 9;
        for(String[] t : terrains){
            for(int width : t == terrains[0] || t == terrains[4] ? narrow : new int[]{24, 9}){
                Vars.state = new GameState();
                Vars.world.setGenerating(true);
                Tiles tiles = Vars.world.resize(width, 12);
                Rand r = new Rand(n);
                StringBuilder second = new StringBuilder();
                for(int i = 0; i < width * 12; i++){
                    boolean two = r.chance(0.2);
                    second.append(two ? '1' : '0');
                    boolean wall = r.chance(0.1);
                    second.append(wall ? '1' : '0');
                    // a wall takes its darkness from its data, as a loaded map's does; nothing else does
                    int dark = r.chance(0.1) ? r.random(1, 4) : 0;
                    second.append(dark);
                    Tile tile = new Tile(i % width, i / width, blockNamed(t[two ? 1 : 0]), Blocks.air, wall ? Blocks.stoneWall : Blocks.air);
                    tile.data = (byte)dark;
                    tiles.seti(i, tile);
                }
                Vars.world.setGenerating(false);
                Rules rules = new Rules();
                rules.weather.add(new Weather.WeatherEntry(Weathers.snow));
                Mathf.rand.setSeed(n);
                g.addWeather(null, rules);
                StringJoiner entries = new StringJoiner(", ", "[", "]");
                for(var e : rules.weather){
                    entries.add("[" + quote(e.weather.name) + ", " + bits(e.minFrequency) + ", " + bits(e.maxFrequency) + ", " + bits(e.minDuration) + ", "
                        + bits(e.maxDuration) + ", " + bits(e.cooldown) + "]");
                }
                weather.add("{\"floors\": [" + quote(t[0]) + ", " + quote(t[1]) + "], \"w\": " + width + ", \"h\": 12, \"tiles\": " + quote(second.toString())
                    + ", \"rand\": " + n + ", \"weather\": " + entries + "}");
                n++;
            }
        }
        out.append(",\n\"weather\": ").append(weather);

        // where a launch comes from, with bases on some sectors and attacks on some of those
        var unsafeField = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        unsafeField.setAccessible(true);
        var unsafe = (sun.misc.Unsafe)unsafeField.get(null);
        var slot = (Saves.SaveSlot)unsafe.allocateInstance(Saves.SaveSlot.class);
        StringJoiner launches = new StringJoiner(",\n", "[\n", "\n]");
        Planet planet = Planets.serpulo;
        for(int round = 0; round < 8; round++){
            Vars.state = new GameState();
            Rand r = new Rand(round + 50);
            float chance = round == 0 ? 0f : round < 4 ? 0.04f : 0.35f;
            StringJoiner bases = new StringJoiner(", ", "[", "]");
            for(Sector s : planet.sectors){
                s.info = new SectorInfo();
                s.save = null;
                if(r.chance(chance)){
                    s.save = slot;
                    s.info.hasCore = r.chance(0.9);
                    s.info.waves = r.chance(0.3);
                    s.info.attack = r.chance(0.1);
                    s.info.items.add(Items.copper, r.random(2000));
                    s.info.items.add(Items.lead, r.random(2000));
                    bases.add("[" + s.id + ", " + s.info.hasCore + ", " + s.info.waves + ", " + s.info.attack + ", " + s.info.items.get(Items.copper) + ", "
                        + s.info.items.get(Items.lead) + "]");
                }
            }
            StringJoiner asked = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < 40; i++){
                Sector to = i < 12 ? r.chance(0.5) ? SectorPresets.windsweptIslands.sector : SectorPresets.frozenForest.sector : planet.sectors.random(r);
                Sector from = r.chance(0.3) ? null : r.chance(0.5) ? to.near().random(r) : planet.sectors.random(r);
                for(int loadout = 0; loadout < 2; loadout++){
                    boolean prev = planet.allowLaunchLoadout;
                    planet.allowLaunchLoadout = loadout == 1;
                    Sector found = to.preset != null && to.preset.generator.map == null && loadout == 0 ? null : g.findLaunchCandidate(to, from);
                    asked.add("[" + to.id + ", " + (from == null ? -1 : from.id) + ", " + (loadout == 1) + ", " + (found == null ? -1 : found.id) + ", " + g.allowLanding(to) + "]");
                    planet.allowLaunchLoadout = prev;
                }
            }
            launches.add("{\"bases\": " + bases + ", \"asked\": " + asked + "}");
        }
        for(Sector s : planet.sectors){
            s.info = new SectorInfo();
            s.save = null;
        }
        StringJoiner loadouts = new StringJoiner(", ", "{", "}");
        for(SectorPreset preset : Vars.content.sectors()){
            if(preset.planet != planet || preset.generator.map == null) continue;
            StringJoiner stacks = new StringJoiner(", ", "[", "]");
            for(ItemStack stack : preset.generator.map.rules().loadout) stacks.add("[" + quote(stack.item.name) + ", " + stack.amount + "]");
            loadouts.add(quote(preset.name) + ": " + stacks);
        }
        return out.append(",\n\"launches\": ").append(launches).append(",\n\"loadouts\": ").append(loadouts).append("}").toString();
    }

    /** BasicGenerator.pathfind over patchy maps: each path's tiles, by array index. */
    static String paths(Palette p) throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(int n = 0; n < 4; n++){
            Vars.state = new GameState();
            Vars.world.setGenerating(true);
            Tiles tiles = patchy(36, 30, 8000 + n, false);
            PassGenerator g = new PassGenerator();
            g.start(tiles, n);
            Rand rand = new Rand(n);
            StringJoiner found = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < 8; i++){
                int x1 = rand.random(35), y1 = rand.random(29), x2 = rand.random(35), y2 = rand.random(29);
                Seq<Tile> path = g.pathfind(x1, y1, x2, y2, tile -> (tile.solid() ? 70f : 0f) + (tile.floor().isLiquid ? 3.3f : 1f), Astar.manhattan);
                StringJoiner at = new StringJoiner(", ", "[", "]");
                for(Tile tile : path) at.add("" + tile.array());
                found.add("[" + x1 + ", " + y1 + ", " + x2 + ", " + y2 + ", " + at + "]");
            }
            out.add("{\"w\": 36, \"h\": 30, " + layers(p, tiles) + ", \"found\": " + found + "}");
            Vars.world.setGenerating(false);
        }
        return out.toString();
    }

    static String generators() throws Exception{
        Palette p = new Palette();
        return "{\"passes\": " + passes(p) + ",\n\"techs\": " + techs() + ",\n\"trims\": " + trims(p) + ",\n\"queries\": " + queries(p) + ",\n\"paths\": " + paths(p) + ",\n\"planet\": " + planetGenerator() + ",\n\"palette\": " + p.json() + "}\n";
    }

    // ---- the planets' generators

    static final mindustry.type.Planet[] planetList(){
        return new mindustry.type.Planet[]{Planets.serpulo, Planets.erekir, Planets.tantros, Planets.gier, Planets.notva, Planets.verilus};
    }

    static Field field(Object o, String name) throws Exception{
        for(Class<?> c = o.getClass(); c != null; c = c.getSuperclass()){
            try{
                Field f = c.getDeclaredField(name);
                f.setAccessible(true);
                return f;
            }catch(NoSuchFieldException e){
                // a superclass's
            }
        }
        throw new NoSuchFieldException(name);
    }

    /** The random generator BasicGenerator's passes use, whatever a subclass hides it with. */
    static Rand randOf(Object generator) throws Exception{
        Field f = mindustry.maps.generators.BasicGenerator.class.getDeclaredField("rand");
        f.setAccessible(true);
        return (Rand)f.get(generator);
    }

    static String colorBits(arc.graphics.Color c){
        return bits(c.r) + ", " + bits(c.g) + ", " + bits(c.b) + ", " + bits(c.a);
    }

    static float[] unit(Rand rand){
        arc.math.geom.Vec3 v = new arc.math.geom.Vec3().setToRandomDirection(rand);
        return new float[]{v.x, v.y, v.z};
    }

    /** What a globe's mesher answers at points all over it, and the tiles there. */
    static String globe(mindustry.type.Planet planet, int seed, int points) throws Exception{
        var g = (mindustry.maps.generators.PlanetGenerator)planet.generator;
        field(g, "seed").setInt(g, seed);
        // A headless game has no map colors, which are the icons', so each block gets one of its own for this.
        arc.graphics.Color[] colors = new arc.graphics.Color[Vars.content.blocks().size];
        for(Block block : Vars.content.blocks()){
            colors[block.id] = block.mapColor.cpy();
            block.mapColor.set((block.id * 2654435 & 0xffffff) << 8 | 0xff);
        }
        Rand rand = new Rand(planet.id * 77 + seed);
        randOf(g).setSeed(seed + 5);
        Method genTile = mindustry.maps.generators.PlanetGenerator.class.getDeclaredMethod("genTile", arc.math.geom.Vec3.class, TileGen.class);
        genTile.setAccessible(true);
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(int i = 0; i < points; i++){
            float[] at = unit(rand);
            // a third near Serpulo's megabase
            arc.math.geom.Vec3 v = new arc.math.geom.Vec3(at[0], at[1], at[2]);
            if(i % 3 == 0) v.scl(0.5f).add(0.9341721f, 0f, 0.3568221f).nor();
            // and a third of the many by the middle of a sector, which may have a base
            if(i % 3 == 1 && points == 300) v.scl(0.12f).add(planet.sectors.get(rand.random(planet.sectors.size - 1)).tile.v).nor();
            arc.graphics.Color color = new arc.graphics.Color(), glow = new arc.graphics.Color();
            g.getColor(v.cpy(), color);
            g.getEmissiveColor(v.cpy(), glow);
            TileGen tile = new TileGen();
            genTile.invoke(g, v.cpy(), tile);
            out.add("[" + bits(v.x) + ", " + bits(v.y) + ", " + bits(v.z) + ", " + bits(g.getHeight(v.cpy())) + ", " + colorBits(color) + ", " + colorBits(glow)
                + ", " + quote(tile.floor.name) + ", " + quote(tile.block.name) + ", " + quote(tile.overlay.name) + "]");
        }
        field(g, "seed").setInt(g, 0);
        for(Block block : Vars.content.blocks()) block.mapColor.set(colors[block.id]);
        return "{\"planet\": " + quote(planet.name) + ", \"seed\": " + seed + ", \"points\": " + out + ", \"next\": " + randOf(g).nextInt(1000000)
            + ", \"emissive\": " + g.isEmissive() + ", \"scl\": " + bits(g.getSizeScl()) + ", \"size\": " + g.getSectorSize(planet.sectors.get(planet.sectors.size / 2)) + "}";
    }

    /** A hash of each row's floors, overlays and blocks, by id. */
    static String rows(Tiles tiles){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(int y = 0; y < tiles.height; y++){
            int hash = 1;
            for(int x = 0; x < tiles.width; x++){
                Tile t = tiles.getn(x, y);
                hash = ((hash * 31 + t.floorID()) * 31 + t.overlayID()) * 31 + t.blockID();
            }
            out.add("" + hash);
        }
        return out.toString();
    }

    /** One sector generated up to its core: the launch loadout has none, so placing it stops the generator there. */
    static String sector(mindustry.type.Planet planet, int id, int size, int seedOffset) throws Exception{
        Vars.state = new GameState();
        Vars.world.setGenerating(true);
        Sector sector = planet.sectors.get(id);
        Vars.state.rules.sector = sector;
        Tiles tiles = Vars.world.resize(size, size);
        WorldParams params = new WorldParams();
        params.seedOffset = seedOffset;
        String stopped = "";
        try{
            planet.generator.generate(tiles, sector, params);
        }catch(IllegalArgumentException e){
            stopped = e.getMessage();
        }
        if(!stopped.equals("Loadout schematic has no core tile!")) throw new RuntimeException("the generator didn't get to its core: " + stopped);
        Vars.world.setGenerating(false);
        if(System.getenv("RODUSTRY_TILES") != null){
            StringBuilder names = new StringBuilder();
            for(Tile t : tiles) names.append(t.floor().name).append(' ').append(t.overlay().name).append(' ').append(t.block().name).append('\n');
            Files.write(Paths.get(System.getenv("RODUSTRY_TILES"), planet.name + "-" + id + "-" + size + "-" + seedOffset + ".txt"), names.toString().getBytes(StandardCharsets.UTF_8));
        }
        return "{\"planet\": " + quote(planet.name) + ", \"sector\": " + id + ", \"size\": " + size + ", \"seedOffset\": " + seedOffset
            + ", \"indirectPaths\": " + mindustry.maps.planet.SerpuloPlanetGenerator.indirectPaths + ", \"genLakes\": " + mindustry.maps.planet.SerpuloPlanetGenerator.genLakes
            + ", \"env\": " + Vars.state.rules.env + ", \"placeRangeCheck\": " + Vars.state.rules.placeRangeCheck
            + ", \"rows\": " + rows(tiles) + ", \"next\": " + randOf(planet.generator).nextInt(1000000) + "}";
    }

    static final String[] codes = {
        "setblock floor @grass 3 4 @derelict 0\nsetblock block @stone-wall 5 5 @derelict 0\nsetblock ore @ore-copper 6 5 @derelict 0",
        "set x 0\nset y 2\nsetblock floor @dacite x y @derelict 0\nsetblock block @air x y @derelict 0\nsetblock ore @ore-lead x y @derelict 0\nop add x x 1\njump 2 lessThan x @mapw\nset x 0\nop add y y 3\njump 2 lessThan y @maph",
        "getblock floor f 2 2\nsetblock floor f 9 9 @derelict 0\njump 4 equal f @stone\nsetblock block @boulder 1 1 @derelict 0\nwait 1\nsetblock block @boulder 4 4 @derelict 0",
        "this is no instruction\nsetblock block @boulder 2 1 @derelict 0",
        "",
    };

    /** LogicFilter's scripts on patchy maps. */
    static String scripts() throws Exception{
        Palette p = new Palette();
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < codes.length * 2; i++){
            String code = codes[i / 2];
            // a script that never waits would run to the limit
            boolean loop = i % 2 == 1 && code.contains("wait");
            Vars.state = new GameState();
            Vars.world.setGenerating(true);
            Tiles tiles = patchy(20 + i, 16, 400 + i, false);
            String before = layers(p, tiles);
            LogicFilter filter = new LogicFilter();
            filter.code = code;
            filter.loop = loop;
            filter.apply(tiles, new GenerateInput());
            out.add("{\"code\": " + quote(code).replace("\n", "\\n") + ", \"loop\": " + loop + ", \"w\": " + tiles.width + ", \"h\": 16, " + before + ", \"after\": {" + layers(p, tiles) + "}}");
            Vars.world.setGenerating(false);
        }
        return "{\"palette\": " + p.json() + ", \"cases\": " + out + "}";
    }

    static String buildings(Tiles tiles){
        StringJoiner builds = new StringJoiner(", ", "[", "]");
        for(Tile tile : tiles){
            mindustry.gen.Building b = tile.build;
            if(b == null || b.tile != tile) continue;
            java.io.ByteArrayOutputStream stream = new java.io.ByteArrayOutputStream();
            b.writeAll(new arc.util.io.Writes(new java.io.DataOutputStream(stream)));
            builds.add("[" + tile.x + ", " + tile.y + ", " + quote(b.block.name) + ", " + b.team.id + ", " + b.rotation + ", " + Arrays.hashCode(stream.toByteArray())
                + ", " + (b.items == null ? 0 : b.items.get(Items.copper)) + "]");
        }
        return builds.toString();
    }

    static String cores(){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(var core : Vars.state.rules.defaultTeam.cores()) out.add("" + core.pos());
        return out.toString();
    }

    /** FileMapGenerator on maps that SaveIO wrote: what the file holds once loaded, and what the generator makes of it. */
    static String fileMaps() throws Exception{
        Palette p = new Palette();
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        var universe = Vars.universe;
        Vars.universe = new Universe(){
            @Override
            public Schematic getLastLoadout(){
                return Vars.state.rules.sector.planet.generator.defaultLoadout;
            }

            @Override
            public ItemSeq getLaunchResources(){
                return new ItemSeq(ItemStack.list(Items.copper, 321, Items.lead, 45, Items.beryllium, 67));
            }
        };
        String[] presets = {"groundZero", "frozenForest", "onset", "craters", "saltFlats", "aegis"};
        for(int n = 0; n < 16; n++){
            SectorPreset preset = Vars.content.sector(presets[n % 3 == 2 && n > 6 ? 5 : n % 3]);
            Sector sector = preset.sector;
            boolean launch = preset.planet.allowLaunchLoadout, starting = preset.addStartingItems;
            if(n >= 9){
                preset.planet.allowLaunchLoadout = n % 2 == 0;
                preset.addStartingItems = n % 4 < 2;
            }
            int cores = n == 6 ? 0 : 1 + n % 3;
            Rand rand = new Rand(900 + n);
            Vars.state = new GameState();
            Vars.world.setGenerating(true);
            Tiles tiles = patchy(44 + n, 40, 700 + n, false);
            for(int x = 0; x < 44; x++) for(int y = 18; y < 40; y++) tiles.getn(x, y).setBlock(Blocks.air);
            for(int i = 0; i < 4; i++) tiles.getn(4 + i * 11, 3 + rand.random(6)).setOverlay(Blocks.spawn);
            for(int i = 0; i < cores; i++){
                Tile at = tiles.getn(6 + i * 13, 24 + rand.random(3));
                at.setBlock(i == 1 ? Blocks.coreFoundation : Blocks.coreShard, Team.sharded, 0);
                at.build.items.add(Items.copper, 100 + n);
            }
            tiles.getn(8, 34).setBlock(Blocks.coreShard, Team.crux, 0);
            tiles.getn(20, 35).setBlock(Blocks.container, Team.sharded, 0);
            tiles.getn(25, 35).setBlock(Blocks.router, Team.derelict, 0);
            Tile first = tiles.getn(6, 24);
            for(Tile tile : tiles) if(tile.build != null && tile.build.tile == tile && tile.block() instanceof mindustry.world.blocks.storage.CoreBlock && tile.team() == Team.sharded) first = tile;
            Vars.world.setGenerating(false);
            Vars.state.rules.loadout = ItemStack.list(Items.copper, 200 + n, Items.graphite, 7);
            arc.files.Fi file = new arc.files.Fi(Files.createTempFile("rodustry", ".msav").toFile());
            mindustry.io.SaveIO.write(file, new mindustry.io.SaveOptions());
            mindustry.maps.Map map = new mindustry.maps.Map(file, tiles.width, tiles.height, StringMap.of("build", "1"), true);
            WorldParams params = new WorldParams();
            if(!map.filters().isEmpty()) throw new RuntimeException("the map has filters, which are random");
            // where a core is, or where none is
            params.corePositionOverride = n % 5 < 2 ? 0 : n % 5 == 2 ? first.pos() : arc.math.geom.Point2.pack(33, 30);
            boolean without = n == 7 || n == 11;

            Vars.state = new GameState();
            mindustry.io.SaveIO.load(file, Vars.world.new FilterContext(map){
                @Override
                public void end(){
                    applyFilters();
                }
            });
            String loaded = layers(p, Vars.world.tiles), builds = buildings(Vars.world.tiles), had = cores();

            Vars.state = new GameState();
            Vars.state.rules.sector = without ? null : sector;
            var generator = new mindustry.maps.generators.FileMapGenerator(map, preset);
            Vars.world.setGenerating(true);
            String error = "";
            try{
                generator.generate(Vars.world.tiles, params);
            }catch(IllegalArgumentException | NullPointerException e){
                error = e instanceof IllegalArgumentException ? e.getMessage() : "null";
            }
            Vars.world.setGenerating(false);
            System.out.println("file map " + n + " " + preset.name + " " + params.corePositionOverride + " " + had + " " + cores() + " " + error);
            out.add("{\"preset\": " + quote(preset.name) + ", \"sector\": " + !without + ", \"launch\": " + preset.planet.allowLaunchLoadout + ", \"starting\": " + preset.addStartingItems
                + ", \"override\": " + params.corePositionOverride + ", \"copper\": " + (200 + n) + ", \"w\": " + tiles.width + ", \"h\": 40, " + loaded + ",\n\"loaded\": " + builds
                + ", \"cores\": " + had + ",\n\"error\": " + quote(error) + ", \"after\": {" + layers(p, Vars.world.tiles) + "}, \"builds\": " + buildings(Vars.world.tiles)
                + ", \"coresAfter\": " + cores() + ", \"kept\": " + (Vars.state.map == map) + ", \"sectorAfter\": " + (Vars.state.rules.sector == sector) + "}");
            preset.planet.allowLaunchLoadout = launch;
            preset.addStartingItems = starting;
            file.delete();
        }
        Vars.universe = universe;
        Vars.state = new GameState();
        return "{\"palette\": " + p.json() + ", \"cases\": " + out + "}";
    }

    /** The file that a preset's generator finds for a name, for a mod's preset too, and what it raises for no file. */
    static String named() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        String[][] asked = {{"groundZero", "groundZero", ""}, {"groundZero", "default/maze", ""}, {"groundZero", "onset", ""}, {"onset", "onset", ""}, {"onset", "serpulo/hidden/76", ""},
            {"groundZero", "tele-frozenForest", "tele"}, {"groundZero", "tele-default/triad", "tele"}, {"groundZero", "frozenForest", "tele"}, {"onset", "ab-nowhere", "ab"}, {"onset", "ab-lake", "ab"},
            {"groundZero", "both", ""}, {"onset", "both", ""}, {"onset", "ab-both", "ab"}};
        // Files in both places, as a mod or a data pack adds them.
        Vars.tree.addFile("maps/both.msav", Vars.tree.get("maps/default/triad.msav"));
        Vars.tree.addFile("maps/serpulo/both.msav", Vars.tree.get("maps/default/maze.msav"));
        for(String[] ask : asked){
            SectorPreset preset = Vars.content.sector(ask[0]);
            if(!ask[2].isEmpty()){
                var unsafeField = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
                unsafeField.setAccessible(true);
                var mod = (mindustry.mod.Mods.LoadedMod)((sun.misc.Unsafe)unsafeField.get(null)).allocateInstance(mindustry.mod.Mods.LoadedMod.class);
                Field name = mindustry.mod.Mods.LoadedMod.class.getField("name");
                name.setAccessible(true);
                name.set(mod, ask[2]);
                preset.minfo.mod = mod;
            }
            String found;
            try{
                var generator = new mindustry.maps.generators.FileMapGenerator(ask[1], preset);
                found = quote(generator.map.file.path()) + ", " + quote(generator.map.name()) + ", " + generator.map.width + ", " + generator.map.height + ", " + (generator.preset == preset);
            }catch(RuntimeException e){
                found = quote("raised") + ", " + quote(e.getClass().getName());
            }
            preset.minfo.mod = null;
            out.add("[" + quote(ask[0]) + ", " + quote(ask[1]) + ", " + quote(ask[2]) + ", " + found + "]");
        }
        return out.toString();
    }

    /** Presets' own maps, generated to land on: the map's file, its filters and the loadout. */
    static String realMaps() throws Exception{
        var universe = Vars.universe;
        Vars.universe = new Universe(){
            @Override
            public Schematic getLastLoadout(){
                return Vars.state.rules.sector.planet.generator.defaultLoadout;
            }

            @Override
            public ItemSeq getLaunchResources(){
                return new ItemSeq(ItemStack.list(Items.copper, 321, Items.lead, 45, Items.beryllium, 67));
            }
        };
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(String name : new String[]{"frozenForest", "groundZero", "onset", "lake", "fungalPass"}){
            SectorPreset preset = Vars.content.sector(name);
            Vars.state = new GameState();
            Vars.logic.reset();
            Vars.state.rules.sector = preset.sector;
            Mathf.rand.setSeed(name.length());
            Vars.world.setGenerating(true);
            int[] loads = {0};
            arc.func.Cons<mindustry.game.EventType.WorldLoadEvent> listener = e -> loads[0]++;
            arc.Events.on(mindustry.game.EventType.WorldLoadEvent.class, listener);
            preset.generator.generate(Vars.world.tiles, new WorldParams());
            arc.Events.remove(mindustry.game.EventType.WorldLoadEvent.class, listener);
            boolean generating = Vars.world.isGenerating();
            Vars.world.setGenerating(false);
            Tiles tiles = Vars.world.tiles;
            var rules = Vars.state.rules;
            System.out.println("real map " + name + " " + tiles.width + " " + tiles.height + " " + cores());
            out.add("{\"preset\": " + quote(name) + ", \"w\": " + tiles.width + ", \"h\": " + tiles.height + ", \"filters\": " + ((mindustry.maps.generators.FileMapGenerator)preset.generator).map.filters().size
                + ", \"loads\": " + loads[0] + ", \"generating\": " + generating + ", \"next\": " + Mathf.rand.nextInt(1000000)
                + ", \"rules\": [" + rules.winWave + ", " + rules.waves + ", " + bits(rules.waveSpacing) + ", " + rules.spawns.size + ", " + rules.attackMode + ", " + (rules.sector == preset.sector) + ", "
                + (Vars.state.map == ((mindustry.maps.generators.FileMapGenerator)preset.generator).map) + ", "
                + quote(rules.planet.name) + ", " + rules.env + ", " + rules.coreIncinerates + ", " + rules.fog + ", " + rules.showOtherTeamPings + "]"
                + ", \"cores\": " + cores() + ", \"rows\": " + rows(tiles) + ",\n\"builds\": " + buildings(tiles) + "}");
        }
        Vars.universe = universe;
        Vars.state = new GameState();
        Vars.logic.reset();
        return out.toString();
    }

    static String background(mindustry.graphics.g3d.PlanetParams p){
        if(p == null) return "[]";
        return "[" + quote(p.planet.name) + ", " + bits(p.zoom) + ", " + bits(p.camPos.x) + ", " + bits(p.camPos.y) + ", " + bits(p.camPos.z) + "]";
    }

    /** One sector generated to its end, with its core, the waves and, where it has one, the enemy's base. */
    static String whole(mindustry.type.Planet planet, int id, int size, float threat, boolean base) throws Exception{
        Sector sector = planet.sectors.get(id);
        float threatBefore = sector.threat;
        boolean baseBefore = sector.generateEnemyBase;
        SectorInfo infoBefore = sector.info;
        sector.threat = threat;
        sector.generateEnemyBase = base;
        sector.info = new SectorInfo();
        Vars.state = new GameState();
        Vars.state.rules.sector = sector;
        Vars.logic.reset();
        Vars.state.rules.sector = sector;
        Mathf.rand.setSeed(id * 7L + size);
        Vars.world.setGenerating(true);
        Tiles tiles = Vars.world.resize(size, size);
        // what the last world left
        Vars.spawner.getSpawns().clear();
        WorldParams params = new WorldParams();
        planet.generator.generate(tiles, sector, params);
        Vars.world.setGenerating(false);
        Vars.spawner.reset();
        planet.generator.postGenerate(tiles);
        var rules = Vars.state.rules;

        StringJoiner builds = new StringJoiner(", ", "[", "]");
        int buildings = 0;
        for(Tile tile : tiles){
            mindustry.gen.Building b = tile.build;
            if(b == null || b.tile != tile) continue;
            java.io.ByteArrayOutputStream stream = new java.io.ByteArrayOutputStream();
            b.writeAll(new arc.util.io.Writes(new java.io.DataOutputStream(stream)));
            builds.add("[" + tile.x + ", " + tile.y + ", " + quote(b.block.name) + ", " + b.team.id + ", " + b.rotation + ", " + Arrays.hashCode(stream.toByteArray()) + "]");
            buildings++;
        }
        StringJoiner spawns = new StringJoiner(", ", "[", "]");
        for(SpawnGroup g : rules.spawns){
            spawns.add("[" + quote(g.type.name) + ", " + g.begin + ", " + g.end + ", " + g.spacing + ", " + g.max + ", " + bits(g.unitScaling) + ", " + bits(g.shields) + ", "
                + bits(g.shieldScaling) + ", " + g.unitAmount + ", " + quote(g.effect == null ? "" : g.effect.name) + ", " + g.spawn + "]");
        }
        System.out.println("whole " + planet.name + " " + id + " base " + sector.hasEnemyBase() + " threat " + threat + " buildings " + buildings + " groups " + rules.spawns.size);
        String out = "{\"planet\": " + quote(planet.name) + ", \"sector\": " + id + ", \"size\": " + size + ", \"threat\": " + bits(threat) + ", \"base\": " + base
            + ", \"rows\": " + rows(tiles) + ", \"next\": " + randOf(planet.generator).nextInt(1000000) + ", \"nextStatic\": " + Mathf.rand.nextInt(1000000)
            + ",\n\"rules\": [" + rules.winWave + ", " + sector.info.winWave + ", " + rules.attackMode + ", " + sector.info.attack + ", " + bits(rules.waveSpacing) + ", "
            + rules.waves + ", " + rules.env + ", " + bits(rules.enemyCoreBuildRadius) + ", " + rules.hideSpawns + ", " + rules.placeRangeCheck + ", "
            + bits(rules.dragMultiplier) + ", " + rules.borderDarkness + "]"
            + ", \"background\": " + background(rules.planetBackground)
            + ",\n\"spawns\": " + spawns + ",\n\"builds\": " + builds + "}";
        sector.threat = threatBefore;
        sector.generateEnemyBase = baseBefore;
        sector.info = infoBefore;
        Vars.state = new GameState();
        return out;
    }

    /** BaseGenerator's walls by difficulty, the places it finds taken, and the ores it lays. */
    static String baseGenerator(Palette p) throws Exception{
        Class<?> c = mindustry.maps.generators.BaseGenerator.class;
        Method isTaken = c.getDeclaredMethod("isTaken", Block.class, int.class, int.class);
        Method set = c.getDeclaredMethod("set", Tile.class, Item.class);
        isTaken.setAccessible(true);
        set.setAccessible(true);

        StringJoiner walls = new StringJoiner(", ", "[", "]");
        for(var planet : new mindustry.type.Planet[]{Planets.serpulo, Planets.erekir}){
            Vars.state = new GameState();
            Vars.state.rules.planet = planet;
            for(int size = 1; size <= 2; size++){
                for(int i = 0; i <= 24; i++){
                    float difficulty = i / 20f;
                    walls.add("[" + quote(planet.name) + ", " + size + ", " + bits(difficulty) + ", "
                        + quote(mindustry.maps.generators.BaseGenerator.getDifficultyWall(size, difficulty).name) + "]");
                }
            }
        }

        // a player's core in the corner keeps parts 51 tiles away. Few walls, so that some places are free
        Vars.state = new GameState();
        Vars.world.setGenerating(true);
        Tiles tiles = patchy(100, 60, 61, false);
        Rand rand = new Rand(8);
        for(Tile tile : tiles) if(rand.chance(0.95)) tile.setBlock(rand.chance(0.3) ? Blocks.boulder : Blocks.air);
        tiles.getn(5, 7).setBlock(Blocks.coreShard, Team.sharded);
        Vars.state.teams.registerCore((mindustry.world.blocks.storage.CoreBlock.CoreBuild)tiles.getn(5, 7).build);
        String map = layers(p, tiles);
        StringJoiner taken = new StringJoiner(", ", "[", "]");
        for(Block block : new Block[]{Blocks.conveyor, Blocks.mechanicalDrill, Blocks.siliconSmelter, Blocks.laserDrill}){
            StringBuilder row = new StringBuilder();
            for(int i = 0; i < 6000; i++) row.append((boolean)isTaken.invoke(null, block, i % 100, i / 100) ? '1' : '0');
            taken.add("[" + quote(block.name) + ", " + quote(row.toString()) + "]");
        }

        // what a registry finds: an ore for copper, a floor for sand, neither for scrap
        var before = Vars.bases;
        Vars.bases = new BaseRegistry();
        Vars.bases.ores.put(Items.copper, (mindustry.world.blocks.environment.OreBlock)Blocks.oreCopper);
        Vars.bases.oreFloors.put(Items.copper, Blocks.grass.asFloor());
        Vars.bases.oreFloors.put(Items.sand, Blocks.sand.asFloor());
        Item[] items = {Items.copper, Items.sand, Items.scrap};
        for(int i = 0; i < 300; i++) set.invoke(null, tiles.getn(60 + i % 30, i / 30), items[i % 3]);
        Vars.bases = before;
        String after = "{" + layers(p, tiles) + "}";
        Vars.world.setGenerating(false);
        Vars.state = new GameState();
        return "{\"walls\": " + walls + ",\n\"w\": 100, \"h\": 60, " + map + ",\n\"taken\": " + taken + ",\n\"after\": " + after + "}";
    }

    static String planets() throws Exception{
        Palette palette = new Palette();
        StringJoiner globes = new StringJoiner(",\n", "[\n", "\n]");
        for(var planet : planetList()){
            globes.add(globe(planet, 0, 90));
            globes.add(globe(planet, 4, 60));
        }

        // Serpulo's lights: bases of both sides
        Rand rand = new Rand(31);
        var unsafeField = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        unsafeField.setAccessible(true);
        var slot = (Saves.SaveSlot)((sun.misc.Unsafe)unsafeField.get(null)).allocateInstance(Saves.SaveSlot.class);
        StringJoiner bases = new StringJoiner(", ", "[", "]");
        for(Sector s : Planets.serpulo.sectors){
            if(rand.chance(0.5)){
                s.save = slot;
                s.info.hasCore = rand.chance(0.9);
                s.info.waves = rand.chance(0.3);
                s.info.attack = rand.chance(0.2);
                s.info.lightCoverage = rand.random(90000f);
                s.info.bestCoreType = rand.chance(0.5) ? Blocks.coreFoundation : Blocks.coreShard;
                bases.add("[" + s.id + ", " + s.info.hasCore + ", " + s.info.waves + ", " + s.info.attack + ", " + bits(s.info.lightCoverage) + ", "
                    + quote(s.info.bestCoreType.name) + "]");
            }
        }
        String lit = globe(Planets.serpulo, 0, 300);
        StringJoiner asked = new StringJoiner(", ", "[", "]");
        for(int i = 0; i < 200; i++){
            Sector to = Planets.serpulo.sectors.random(rand);
            if(to.preset != null && to.preset.requireUnlock && !to.allowLaunchLoadout()) continue;
            Sector from = rand.chance(0.2) ? null : rand.chance(0.6) ? to.near().random(rand) : Planets.serpulo.sectors.random(rand);
            Sector found = Planets.serpulo.generator.findLaunchCandidate(to, from);
            asked.add("[" + to.id + ", " + (from == null ? -1 : from.id) + ", " + (found == null ? -1 : found.id) + ", " + Planets.serpulo.generator.allowLanding(to) + "]");
        }
        // what a sector that can't be landed on says, whether or not its preset has to be unlocked
        var bundle = Core.bundle;
        Core.bundle = arc.util.I18NBundle.createEmptyBundle();
        Core.bundle.getProperties().put("locked", "Locked");
        Core.bundle.getProperties().put("sector.shielded", "Shielded");
        Core.bundle.getProperties().put("sector.foundationrequired", " Foundation required");
        StringJoiner texts = new StringJoiner(", ", "[", "]");
        for(Sector s : Planets.serpulo.sectors){
            if(s.preset == null && s.id % 9 != 0) continue;
            for(int unlock = 0; unlock < (s.preset == null ? 1 : 2); unlock++){
                boolean required = s.preset != null && s.preset.requireUnlock;
                if(s.preset != null) s.preset.requireUnlock = unlock == 1;
                StringBuilder text = new StringBuilder();
                Planets.serpulo.generator.getLockedText(s, text);
                texts.add("[" + s.id + ", " + (unlock == 1) + ", " + quote(text.toString()) + "]");
                if(s.preset != null) s.preset.requireUnlock = required;
            }
        }
        Core.bundle = bundle;
        for(Sector s : Planets.serpulo.sectors){
            s.info = new SectorInfo();
            s.save = null;
        }

        var universe = Vars.universe;
        Vars.universe = new Universe(){
            @Override
            public Schematic getLastLoadout(){
                return new Schematic(new Seq<>(), new StringMap(), 0, 0);
            }
        };
        StringJoiner sectors = new StringJoiner(",\n", "[\n", "\n]");
        for(int id : new int[]{3, 27, 60, 91, 134, 170, 218, 240}) sectors.add(sector(Planets.serpulo, id, 110 + id % 9, 0));
        // flooded, so with water paths
        for(int id : new int[]{112, 256}) sectors.add(sector(Planets.serpulo, id, 112 + id % 9, 0));
        sectors.add(sector(Planets.serpulo, 45, 150, 3));
        mindustry.maps.planet.SerpuloPlanetGenerator.indirectPaths = true;
        sectors.add(sector(Planets.serpulo, 60, 120, 0));
        mindustry.maps.planet.SerpuloPlanetGenerator.indirectPaths = false;
        mindustry.maps.planet.SerpuloPlanetGenerator.genLakes = true;
        sectors.add(sector(Planets.serpulo, 134, 120, 0));
        mindustry.maps.planet.SerpuloPlanetGenerator.genLakes = false;
        for(int id : new int[]{10, 36, 88, 3, 55, 71}) sectors.add(sector(Planets.erekir, id, 110 + id % 9, 0));
        sectors.add(sector(Planets.erekir, 10, 160, 1));
        for(int id : new int[]{5, 60}) sectors.add(sector(Planets.tantros, id, 90 + id % 7, 0));
        for(var planet : new mindustry.type.Planet[]{Planets.gier, Planets.notva, Planets.verilus}) sectors.add(sector(planet, 0, 200, 0));

        // whole sectors, on the launch loadout of each planet, with something in its core
        Vars.universe = new Universe(){
            @Override
            public Schematic getLastLoadout(){
                return Vars.state.rules.sector.planet.generator.defaultLoadout;
            }

            @Override
            public ItemSeq getLaunchResources(){
                return new ItemSeq(ItemStack.list(Items.copper, 321, Items.lead, 45, Items.beryllium, 67));
            }
        };
        Vars.bases.load();
        StringJoiner wholes = new StringJoiner(",\n", "[\n", "\n]");
        wholes.add(whole(Planets.serpulo, 3, 130, 0.1f, false));
        wholes.add(whole(Planets.serpulo, 134, 140, 0.75f, false));
        wholes.add(whole(Planets.serpulo, 27, 150, 0.05f, true));
        wholes.add(whole(Planets.serpulo, 60, 160, 0.3f, true));
        wholes.add(whole(Planets.serpulo, 91, 150, 0.5f, true));
        wholes.add(whole(Planets.serpulo, 171, 170, 0.7f, true));
        wholes.add(whole(Planets.serpulo, 218, 150, 0.95f, true));
        wholes.add(whole(Planets.serpulo, 240, 200, 0.85f, true));
        wholes.add(whole(Planets.erekir, 36, 130, 0.4f, false));
        wholes.add(whole(Planets.erekir, 88, 120, 0.6f, false));
        wholes.add(whole(Planets.tantros, 5, 90, 0.2f, false));
        wholes.add(whole(Planets.gier, 0, 200, 0.2f, false));
        wholes.add(whole(Planets.verilus, 0, 220, 0.9f, false));
        Vars.universe = universe;

        // how the content sets the asteroids up
        StringJoiner setups = new StringJoiner(", ", "{", "}");
        for(var planet : new mindustry.type.Planet[]{Planets.gier, Planets.notva, Planets.verilus}){
            StringJoiner fields = new StringJoiner(", ", "{", "}");
            for(Field f : mindustry.maps.planet.AsteroidGenerator.class.getFields()){
                if(f.getDeclaringClass() != mindustry.maps.planet.AsteroidGenerator.class) continue;
                Object v = f.get(planet.generator);
                fields.add(quote(f.getName()) + ": " + arg(v));
            }
            setups.add(quote(planet.name) + ": " + fields);
        }
        return "{\"globes\": " + globes + ",\n\"bases\": " + bases + ",\n\"lit\": " + lit + ",\n\"asked\": " + asked + ",\n\"texts\": " + texts + ",\n\"sectors\": " + sectors + ",\n\"wholes\": " + wholes
            + ",\n\"asteroids\": " + setups + ",\n\"baseGenerator\": " + baseGenerator(palette) + ",\n\"palette\": " + palette.json() + "}\n";
    }
}
