// Rodustry: original file (GPL-3.0).
// Test vectors for the pathfinding lane (docs/LANES.md): what upstream's ai/ package answers on small worlds, written to
// RODUSTRY_OUT/vectors/path*.json. The specs under tests/core/ai check the port against them. Run it with
// RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsPathfinding.java.
//
// Everything upstream's pathfinding threads do is done here on this thread, a pass at a time (pass()), since a thread's
// timing would make the output differ from run to run. Floats are written as their bits.
package rodustry;

import arc.*;
import arc.backend.headless.*;
import arc.files.*;
import arc.func.*;
import arc.math.*;
import arc.math.geom.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.ai.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.game.EventType.*;
import mindustry.game.*;
import mindustry.game.Teams.*;
import mindustry.gen.*;
import mindustry.net.*;
import mindustry.type.*;
import mindustry.world.*;
import mindustry.world.blocks.environment.*;
import mindustry.world.blocks.storage.CoreBlock.*;
import mindustry.world.meta.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.lang.reflect.Array;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

import static mindustry.Vars.*;

public class VectorsPathfinding{

    @Test
    public void write() throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        write(dir, "pathfindqueue", queue());
        write(dir, "pathcosts", costs());
        launch();
        write(dir, "pathfinder", pathfinder());
        write(dir, "pathindexer", indexer());
        write(dir, "pathspawner", spawner());
        write(dir, "pathcontrol", control());
        write(dir, "pathgroups", groups());
        write(dir, "pathbases", bases());
    }

    static void write(java.nio.file.Path dir, String name, String text) throws Exception{
        java.nio.file.Files.write(dir.resolve(name + ".json"), text.getBytes(StandardCharsets.UTF_8));
    }

    /** Starts Mindustry headless, as ParityRun does, then stops its loop so this thread steps it. */
    static void launch() throws Throwable{
        boolean[] begins = {false};
        Throwable[] error = {null};
        ApplicationCore core = new ApplicationCore(){
            @Override
            public void setup(){
                try{
                    Core.settings.setDataDirectory(new Fi(java.nio.file.Files.createTempDirectory("rodustry-path").toFile()));
                }catch(Exception e){
                    throw new RuntimeException(e);
                }
                headless = true;
                net = new Net(null);
                tree = new FileTree();
                Vars.init();
                world = new World();
                content.createBaseContent();
                add(logic = new Logic());
                add(netServer = new NetServer());
                content.init();
            }

            @Override
            public void init(){
                super.init();
                begins[0] = true;
                Thread.currentThread().interrupt();
            }
        };
        new HeadlessApplication(core, t -> {
            if(!begins[0]) error[0] = t;
        });
        while(!begins[0]){
            if(error[0] != null) throw error[0];
            Thread.sleep(10);
        }
        Thread.sleep(100);
    }

    // Reflection into upstream's private and package-private members.

    static Field field(Class<?> type, String name) throws Exception{
        Field f = type.getDeclaredField(name);
        f.setAccessible(true);
        return f;
    }

    static Object get(Object owner, String name) throws Exception{
        Class<?> type = owner.getClass();
        while(type != null){
            try{
                return field(type, name).get(owner);
            }catch(NoSuchFieldException e){
                type = type.getSuperclass();
            }
        }
        throw new NoSuchFieldException(name);
    }

    static Object call(Object owner, String name, Class<?>[] types, Object... args) throws Exception{
        Method m = owner.getClass().getDeclaredMethod(name, types);
        m.setAccessible(true);
        return m.invoke(owner, args);
    }

    /**
     * Stops upstream's own threads, and waits for their end. They hear of it only as they sleep: one that is in the middle of a pass, or that starts late,
     * would go on beside pass(), in the same fields.
     */
    static void stopThreads() throws Exception{
        for(Object finder : new Object[]{Vars.pathfinder, Vars.controlPath}){
            Thread thread = (Thread)get(finder, "thread");
            call(finder, "stop", new Class<?>[0]);
            if(thread == null) continue;
            thread.join(60000);
            if(thread.isAlive()) throw new IllegalStateException(thread.getName() + " didn't stop");
        }
    }

    /** The tasks upstream posted to the main thread. */
    static void runPosted() throws Exception{
        ((TaskQueue)get(Core.app, "runnables")).run();
    }

    /** One pass of the Pathfinder thread's loop, with no time limit. */
    static void pass() throws Exception{
        ((TaskQueue)get(pathfinder, "queue")).run();
        @SuppressWarnings("unchecked")
        Seq<Pathfinder.Flowfield> list = (Seq<Pathfinder.Flowfield>)get(pathfinder, "threadList");
        for(Pathfinder.Flowfield data : list){
            Field dirty = field(Pathfinder.Flowfield.class, "dirty");
            if(dirty.getBoolean(data) && ((IntQueue)get(data, "frontier")).size == 0){
                call(pathfinder, "updateTargets", new Class<?>[]{Pathfinder.Flowfield.class}, data);
                dirty.setBoolean(data, false);
            }
            call(pathfinder, "updateFrontier", new Class<?>[]{Pathfinder.Flowfield.class, long.class}, data, -1L);
        }
        runPosted();
    }

    // JSON.

    static String ints(int[] a, int n){
        StringBuilder out = new StringBuilder("[");
        for(int i = 0; i < n; i++){
            if(i > 0) out.append(',');
            out.append(a[i]);
        }
        return out.append(']').toString();
    }

    static String ints(int[] a){
        return ints(a, a.length);
    }

    static String quote(String s){
        return "\"" + s + "\"";
    }

    static long bits(float f){
        return Float.floatToRawIntBits(f) & 0xffffffffL;
    }

    // PathfindQueue: a random run of adds, polls, peeks and clears, with the arrays after each.

    static String queue(){
        StringJoiner cases = new StringJoiner(",\n", "[\n", "\n]\n");
        for(int c = 0; c < 6; c++){
            Rand rand = new Rand(100 + c);
            int capacity = new int[]{12, 1, 0, 64, 12, 3}[c];
            PathfindQueue q = c == 0 ? new PathfindQueue() : new PathfindQueue(capacity);
            StringJoiner ops = new StringJoiner(",\n", "[\n", "\n]");
            int count = c == 3 || c == 4 ? 260 : 90;
            for(int i = 0; i < count; i++){
                int kind = rand.random(99);
                String op;
                if(kind < (c == 3 || c == 4 ? 75 : 55)){
                    int e = rand.random(-1000, 1000);
                    // Few distinct weights, so many tie; some fractional, one in a while infinite.
                    float w = kind == 0 ? Float.POSITIVE_INFINITY : kind < 20 ? rand.random(0, 5) : rand.random(-3f, 9f);
                    boolean added = q.add(e, w);
                    op = "[\"add\"," + e + "," + bits(w) + "," + added + "]";
                }else if(kind < 92){
                    op = "[\"poll\"," + q.poll() + "]";
                }else if(kind < 99 || c == 3){
                    op = "[\"peek\"," + q.peek() + "," + q.empty() + "]";
                }else{
                    q.clear();
                    op = "[\"clear\"]";
                }
                long[] w = new long[q.size];
                for(int j = 0; j < q.size; j++) w[j] = bits(q.weights[j]);
                ops.add("{\"op\":" + op + ",\"length\":" + q.queue.length + ",\"queue\":" + ints(q.queue, q.size)
                    + ",\"weights\":" + Arrays.toString(w).replace(" ", "") + "}");
            }
            cases.add("{\"capacity\":" + (c == 0 ? "null" : "" + capacity) + ",\"ops\":" + ops + "}");
        }
        return cases.toString();
    }

    // The cost functions of both pathfinders on random packed tiles, and PathTile's packing.

    static String costs(){
        Rand rand = new Rand(7);
        StringJoiner tiles = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 700; i++){
            boolean[] b = new boolean[12];
            // The first rows are single flags, so each flag's own cost shows.
            for(int j = 0; j < b.length; j++) b[j] = i < 12 ? i == j : i < 24 ? i - 12 != j : rand.chance(i % 3 == 0 ? 0.25 : 0.5);
            int health = i < 24 ? 0 : i % 4 == 0 ? 0 : rand.random(0, 255);
            int team = i < 24 ? 0 : new int[]{0, 1, 2, 255, 6}[rand.random(4)];
            int tile = PathTile.get(health, team, b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11]);
            StringJoiner args = new StringJoiner(",", "[", "]");
            args.add("" + health).add("" + team);
            for(boolean v : b) args.add("" + v);
            StringJoiner out = new StringJoiner(",", "[", "]");
            for(int t : new int[]{1, 2, 255}){
                StringJoiner flow = new StringJoiner(",", "[", "]"), control = new StringJoiner(",", "[", "]");
                Pathfinder.costTypes.each(c -> flow.add("" + c.getCost(t, tile)));
                ControlPathfinder.costTypes.each(c -> control.add("" + c.getCost(t, tile)));
                out.add("{\"team\":" + t + ",\"flow\":" + flow + ",\"control\":" + control + "}");
            }
            tiles.add("{\"args\":" + args + ",\"tile\":" + tile + ",\"costs\":" + out + "}");
        }
        return tiles + "\n";
    }

    // Worlds.

    static final class W{
        final String name;
        final int w, h;
        String[] floors;
        final int[] floor, wall;
        final java.util.List<Object[]> builds = new ArrayList<>(); // block name, x, y, team
        final java.util.List<Object[]> edits = new ArrayList<>(); // block name, x, y, team
        final java.util.List<int[]> spawns = new ArrayList<>();
        boolean coreCapture;
        // The overlays laid on the floor, by name, each on some tiles (0 is none); and the block walls are made of.
        String[] overlays = {"air"};
        int[] overlay;
        String wallBlock = "stone-wall";

        W(String name, int w, int h, String... floors){
            this.name = name;
            this.w = w;
            this.h = h;
            this.floors = floors;
            floor = new int[w * h];
            wall = new int[w * h];
            overlay = new int[w * h];
        }

        W build(String block, int x, int y, int team){
            builds.add(new Object[]{block, x, y, team});
            return this;
        }

        W edit(String block, int x, int y, int team){
            edits.add(new Object[]{block, x, y, team});
            return this;
        }

        W spawn(int x, int y){
            spawns.add(new int[]{x, y});
            return this;
        }

        /** Blobs of each floor after the first, and of walls. */
        W noise(long seed, int blobs, int walls){
            Rand rand = new Rand(seed);
            for(int i = 0; i < blobs; i++) blob(rand, floor, 1 + rand.random(floors.length - 2));
            for(int i = 0; i < walls; i++) blob(rand, wall, 1);
            return this;
        }

        /** Blobs of each overlay after the first. */
        W ores(long seed, int blobs, String... overlays){
            this.overlays = overlays;
            Rand rand = new Rand(seed);
            for(int i = 0; i < blobs; i++) blob(rand, overlay, 1 + rand.random(overlays.length - 2));
            return this;
        }

        void blob(Rand rand, int[] out, int value){
            int cx = rand.random(w - 1), cy = rand.random(h - 1), r = rand.random(1, 4);
            for(int x = cx - r; x <= cx + r; x++){
                for(int y = cy - r; y <= cy + r; y++){
                    if(x >= 0 && y >= 0 && x < w && y < h && Mathf.within(x, y, cx, cy, r + 0.3f)) out[x + y * w] = value;
                }
            }
        }

        void load() throws Exception{
            logic.reset();
            Rules rules = new Rules();
            rules.waves = true;
            rules.coreCapture = coreCapture;
            rules.canGameOver = false;
            state.rules = rules;
            Tiles tiles = world.resize(w, h);
            world.beginMapLoad();
            tiles.fill();
            for(int i = 0; i < w * h; i++){
                Tile tile = tiles.geti(i);
                tile.setFloor((Floor)content.block(floors[floor[i]]));
                if(overlay[i] != 0) tile.setOverlay(content.block(overlays[overlay[i]]));
                if(wall[i] == 1) tile.setBlock(content.block(wallBlock));
            }
            for(int[] s : spawns) tiles.getn(s[0], s[1]).setOverlay(Blocks.spawn);
            for(Object[] b : builds) put(b);
            world.endMapLoad();
            stopThreads();
            runPosted();
        }

        void put(Object[] b){
            world.tile((int)b[1], (int)b[2]).setBlock(content.block((String)b[0]), Team.get((int)b[3]));
        }

        String json(){
            StringJoiner f = new StringJoiner(",", "[", "]");
            for(String s : floors) f.add(quote(s));
            StringJoiner o = new StringJoiner(",", "[", "]");
            for(String s : overlays) o.add(quote(s));
            StringJoiner s = new StringJoiner(",", "[", "]");
            for(int[] p : spawns) s.add(ints(p));
            return "\"name\":" + quote(name) + ",\"w\":" + w + ",\"h\":" + h + ",\"coreCapture\":" + coreCapture
                + ",\"floors\":" + f + ",\"floor\":" + ints(floor) + ",\"wall\":" + ints(wall) + ",\"wallBlock\":" + quote(wallBlock)
                + (overlays.length == 1 ? "" : ",\"overlays\":" + o + ",\"overlay\":" + ints(overlay)) + ",\"spawns\":" + s
                + ",\"builds\":" + placed(builds) + ",\"edits\":" + placed(edits);
        }

        static String placed(java.util.List<Object[]> list){
            StringJoiner out = new StringJoiner(",", "[", "]");
            for(Object[] b : list) out.add("[" + quote((String)b[0]) + "," + b[1] + "," + b[2] + "," + b[3] + "]");
            return out.toString();
        }
    }

    static java.util.List<W> worlds(){
        java.util.List<W> out = new ArrayList<>();
        W ground = new W("ground", 34, 26, "stone", "deep-water", "shallow-water", "magmarock", "slag", "tar")
            .noise(11, 9, 14)
            .spawn(30, 22)
            .build("core-shard", 4, 4, 1).build("copper-wall", 9, 4, 1).build("copper-wall", 9, 5, 1)
            .build("titanium-wall-large", 9, 8, 1).build("conveyor", 12, 4, 1).build("door", 13, 6, 1)
            .build("shielded-wall", 14, 9, 1).build("thorium-wall", 15, 9, 2).build("copper-wall", 20, 9, 0)
            .build("core-foundation", 27, 14, 2).build("container", 6, 10, 1).build("vault", 9, 14, 1)
            .build("blast-door", 17, 5, 1)
            .edit("copper-wall", 10, 5, 1).edit("air", 9, 4, 0).edit("thorium-wall-large", 16, 12, 1)
            .edit("air", 9, 8, 0).edit("copper-wall", 20, 9, 2)
            .edit("blast-door", 6, 7, 1);
        out.add(ground);
        out.add(new W("water", 28, 28, "deep-water", "stone", "shallow-water", "sand-water", "deep-tainted-water")
            .noise(23, 22, 6)
            .spawn(24, 3)
            .build("core-shard", 5, 20, 1).build("copper-wall", 10, 18, 1).build("titanium-wall", 12, 18, 2)
            .edit("copper-wall", 11, 17, 1).edit("air", 10, 18, 0));
        W capture = new W("capture", 17, 30, "sand-floor", "space", "molten-slag", "deep-water")
            .noise(5, 8, 8)
            .build("core-shard", 8, 4, 1).build("core-shard", 8, 25, 0).build("copper-wall", 8, 12, 0)
            .build("scrap-wall-huge", 4, 16, 0).build("battery", 12, 20, 1)
            .edit("scrap-wall", 5, 13, 2);
        capture.coreCapture = true;
        out.add(capture);
        return out;
    }

    static final int[][] FIELDS = {{2, 0}, {2, 1}, {2, 2}, {2, 3}, {2, 4}, {2, 5}, {1, 0}};

    /** The packed tiles, and every field in FIELDS: its targets, search, weights and where each tile's unit goes. */
    static String snapshot() throws Exception{
        StringJoiner fields = new StringJoiner(",\n", "[\n", "\n]");
        for(int[] f : FIELDS){
            Pathfinder.Flowfield field = pathfinder.getField(Team.get(f[0]), f[1], Pathfinder.fieldCore);
            pass();
            int n = world.width() * world.height();
            int[] wide = new int[n], narrow = new int[n];
            for(int i = 0; i < n; i++){
                wide[i] = pathfinder.getTargetTile(world.tiles.geti(i), field, true).array();
                narrow[i] = pathfinder.getTargetTile(world.tiles.geti(i), field, false).array();
            }
            IntSeq targets = (IntSeq)get(field, "targets");
            fields.add("{\"team\":" + f[0] + ",\"cost\":" + f[1] + ",\"targets\":" + ints(targets.items, targets.size)
                + ",\"search\":" + get(field, "search") + ",\"weights\":" + ints(field.completeWeights)
                + ",\"wide\":" + ints(wide) + ",\"narrow\":" + ints(narrow) + "}");
        }
        return "{\"tiles\":" + ints((int[])get(pathfinder, "tiles")) + ",\"fields\":" + fields + "}";
    }

    static String pathfinder() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]\n");
        for(W w : worlds()){
            w.load();
            StringJoiner preloaded = new StringJoiner(",", "[", "]");
            Pathfinder.Flowfield[][][] cache = (Pathfinder.Flowfield[][][])get(pathfinder, "cache");
            for(int t = 0; t < 256; t++){
                for(int c = 0; c < 8; c++){
                    if(cache[t][c][0] != null) preloaded.add("[" + t + "," + c + "," + cache[t][c][0].hasCompleteWeights() + "]");
                }
            }
            StringJoiner snaps = new StringJoiner(",\n", "[\n", "\n]");
            snaps.add(snapshot());
            StringJoiner astar = new StringJoiner(",\n", "[\n", "\n]");
            astar(astar, w);
            for(Object[] e : w.edits){
                w.put(e);
                // A refresh is due, whatever the clock says.
                field(Pathfinder.class, "lastRefreshTime").setLong(pathfinder, 0);
                Events.fire(Trigger.afterGameUpdate);
                // The first pass marks the fields dirty and updates them.
                pass();
                snaps.add(snapshot());
            }
            out.add("{" + w.json() + ",\"preloaded\":" + preloaded + ",\"enemies\":" + enemies()
                + ",\"snapshots\":" + snaps + ",\"astar\":" + astar + "}");
        }
        return out.toString();
    }

    /** Where the enemy cores of each team in FIELDS are, in the order the indexer gives them (after the edits). */
    static String enemies(){
        StringJoiner out = new StringJoiner(",", "[", "]");
        for(int team : new int[]{1, 2}){
            IntSeq list = new IntSeq();
            for(Building b : indexer.getEnemy(Team.get(team), BlockFlag.core)) list.add(b.tile.array());
            out.add("{\"team\":" + team + ",\"cores\":" + ints(list.items, list.size) + "}");
        }
        return out.toString();
    }

    /** Astar between random tiles, with costs that differ from tile to tile and a cost that needs both tiles. */
    static void astar(StringJoiner out, W w){
        Rand rand = new Rand(w.w * 31L + w.h);
        for(int i = 0; i < 24; i++){
            Tile from = world.tiles.geti(rand.random(w.w * w.h - 1)), to = world.tiles.geti(rand.random(w.w * w.h - 1));
            int kind = i % 4;
            Astar.TileHeuristic th = kind == 3 ? new Astar.TileHeuristic(){
                @Override
                public float cost(Tile tile){
                    return 1f;
                }

                @Override
                public float cost(Tile a, Tile b){
                    return a.floor() == b.floor() ? 0.3f : 2.7f;
                }
            } : t -> kind == 0 ? 1f : kind == 1 ? (t.x * 7 + t.y * 13) % 11 / 3f : (t.solid() ? 70f : 0f) + 1.1f;
            Seq<Tile> path = kind == 2 ? Astar.pathfind(from.x, from.y, to.x, to.y, th, (x1, y1, x2, y2) -> 0f, t -> true)
                : Astar.pathfind(from, to, th, t -> !t.solid());
            IntSeq ids = new IntSeq();
            path.each(t -> ids.add(t.array()));
            out.add("{\"from\":" + from.array() + ",\"to\":" + to.array() + ",\"kind\":" + kind + ",\"path\":" + ints(ids.items, ids.size) + "}");
        }
    }

    // BlockIndexer: what it holds and what it answers, as a world loads and after each edit.

    static W indexed(){
        W w = new W("indexed", 47, 43, "stone", "sand-floor", "darksand", "deep-water").noise(31, 12, 16)
            .ores(77, 26, "air", "ore-copper", "ore-lead", "ore-titanium", "ore-wall-beryllium", "ore-wall-thorium")
            .build("core-shard", 5, 6, 1).build("duo", 9, 6, 1).build("ripple", 12, 7, 1).build("hail", 9, 9, 1)
            .build("wave", 13, 11, 1).build("copper-wall", 8, 12, 1).build("copper-wall", 9, 12, 1)
            .build("copper-wall", 10, 12, 1).build("titanium-wall-large", 11, 14, 1).build("silicon-smelter", 5, 16, 1)
            .build("mender", 7, 9, 1).build("container", 14, 16, 1).build("thorium-reactor", 18, 18, 1)
            .build("world-processor", 10, 10, 1).build("shock-mine", 12, 12, 1).build("battery", 15, 12, 1)
            .build("core-foundation", 38, 33, 2).build("duo", 33, 33, 2).build("lancer", 34, 36, 2)
            .build("salvo", 30, 30, 2).build("mechanical-drill", 28, 27, 2).build("thorium-wall", 22, 22, 2)
            .build("copper-wall", 20, 24, 2).build("scrap-wall", 22, 14, 0).build("scrap-wall-huge", 26, 12, 0)
            .build("vault", 41, 8, 0).build("duo", 24, 20, 6).build("core-shard", 40, 21, 6);
        // Enough turrets for their tree to split.
        for(int i = 0; i < 9; i++) w.build(i % 3 == 0 ? "hail" : "duo", 2 + i * 5, i % 2 == 0 ? 2 : 40, 1);
        // Vents: a whole 3x3 one, and one with a corner missing.
        w.floors = new String[]{"stone", "sand-floor", "darksand", "deep-water", "yellow-stone-vent", "ice"};
        for(int x = 0; x < 3; x++){
            for(int y = 0; y < 3; y++){
                w.floor[20 + x + (36 + y) * w.w] = 4;
                if(x + y > 0) w.floor[26 + x + (37 + y) * w.w] = 4;
                w.wall[20 + x + (36 + y) * w.w] = w.wall[26 + x + (37 + y) * w.w] = 0;
            }
        }
        // A floor that only lies under a wall.
        w.floor[30 + 3 * w.w] = 5;
        w.wall[30 + 3 * w.w] = 1;
        return w;
    }

    static final Object[][] INDEX_OPS = {
        {"damage", 9, 6, 50f}, {"damage", 8, 12, 11.5f}, {"damage", 38, 33, 100f}, {"damage", 9, 12, 79.9995f},
        {"block", "air", 9, 12, 0}, {"block", "air", 9, 6, 0}, {"damage", 8, 12, 80f}, {"team", 33, 33, 1},
        {"block", "titanium-wall-large", 9, 12, 1}, {"block", "stone-wall", 21, 5, 0}, {"block", "stone-wall", 22, 5, 0},
        {"block", "graphitic-wall", 23, 5, 0}, {"block", "air", 21, 5, 0}, {"overlay", "ore-scrap", 25, 5},
        {"block", "duo", 25, 5, 2}, {"block", "air", 25, 5, 0}, {"block", "salvo", 11, 7, 1}, {"damage", 11, 7, 1f},
        {"team", 11, 7, 2}, {"floor", "yellow-stone-vent", 26, 37}, {"floor", "stone", 20, 36}, {"block", "air", 40, 21, 0},
        {"floor", "basalt", 27, 38}, {"team", 22, 14, 6}, {"block", "core-shard", 24, 32, 1}, {"block", "air", 38, 33, 0},
        // A vent's center goes, and comes back.
        {"floor", "yellow-stone-vent", 20, 36}, {"floor", "stone", 21, 37}, {"floor", "yellow-stone-vent", 21, 37},
        // The only scrap goes, then two as far from a point as each other come.
        {"block", "duo", 25, 5, 2}, {"overlay", "ore-scrap", 10, 25}, {"block", "air", 10, 25, 0},
        {"overlay", "ore-scrap", 30, 25}, {"block", "air", 30, 25, 0},
        // A building heals without telling the indexer.
        {"heal", 34, 36, 7f}, {"damage", 34, 36, 8f}, {"heal", 34, 36, 9999f},
    };

    static void apply(Object[] op){
        switch((String)op[0]){
            case "damage" -> {
                Building b = world.build((int)op[1], (int)op[2]);
                b.health = (float)op[3];
                indexer.notifyHealthChanged(b);
            }
            case "heal" -> world.build((int)op[1], (int)op[2]).health = (float)op[3];
            case "block" -> world.tile((int)op[2], (int)op[3]).setBlock(content.block((String)op[1]), Team.get((int)op[4]));
            case "team" -> world.build((int)op[1], (int)op[2]).changeTeam(Team.get((int)op[3]));
            case "floor" -> world.tile((int)op[2], (int)op[3]).setFloor((Floor)content.block((String)op[1]));
            case "overlay" -> world.tile((int)op[2], (int)op[3]).setOverlay(content.block((String)op[1]));
        }
    }

    static String opJson(Object[] op){
        StringJoiner out = new StringJoiner(",", "[", "]");
        for(Object o : op) out.add(o instanceof String s ? quote(s) : "" + o);
        return out.toString();
    }

    static String builds(Iterable<Building> list){
        StringJoiner out = new StringJoiner(",", "[", "]");
        for(Building b : list) out.add("" + b.tile.array());
        return out.toString();
    }

    static String build(Building b){
        return b == null ? "-1" : "" + b.tile.array();
    }

    static String tile(Tile t){
        return t == null ? "-1" : "" + t.array();
    }

    static String quadrants(IntSeq[][][] ores){
        StringJoiner out = new StringJoiner(",", "[", "]");
        for(int id = 0; id < ores.length; id++){
            if(ores[id] == null) continue;
            for(int x = 0; x < ores[id].length; x++){
                for(int y = 0; y < ores[id][x].length; y++){
                    IntSeq list = ores[id][x][y];
                    if(list != null) out.add("[" + id + "," + x + "," + y + "," + ints(list.items, list.size) + "]");
                }
            }
        }
        return out.toString();
    }

    static final int[] TEAMS = {0, 1, 2, 6};

    @SuppressWarnings("unchecked")
    static String indexed(long seed) throws Exception{
        StringBuilder out = new StringBuilder("{");
        StringJoiner present = new StringJoiner(",", "[", "]"), counts = new StringJoiner(",", "[", "]");
        for(Item item : indexer.getAllPresentOres()) present.add("" + item.id);
        ObjectIntMap<Item> ores = (ObjectIntMap<Item>)get(indexer, "allOres"), walls = (ObjectIntMap<Item>)get(indexer, "allWallOres");
        for(Item item : content.items()) counts.add("[" + ores.get(item) + "," + walls.get(item) + "]");
        out.append("\"present\":").append(present).append(",\"counts\":").append(counts);
        out.append(",\"ores\":").append(quadrants((IntSeq[][][])get(indexer, "ores")));
        out.append(",\"wallOres\":").append(quadrants((IntSeq[][][])get(indexer, "wallOres")));
        StringJoiner active = new StringJoiner(",", "[", "]");
        for(Team team : (Seq<Team>)get(indexer, "activeTeams")) active.add("" + team.id);
        out.append(",\"active\":").append(active);
        StringJoiner blocks = new StringJoiner(",", "[", "]");
        for(Block b : content.blocks()) if(indexer.isBlockPresent(b)) blocks.add("" + b.id);
        out.append(",\"blocks\":").append(blocks);
        StringJoiner vents = new StringJoiner(",", "[", "]");
        for(Tile t : indexer.getFlaggedFloors(BlockFlag.steamVent)) vents.add("" + t.array());
        out.append(",\"vents\":").append(vents);

        StringJoiner teams = new StringJoiner(",\n", "[", "]");
        for(int id : TEAMS){
            Teams.TeamData data = Team.get(id).data();
            StringJoiner flags = new StringJoiner(",", "[", "]"), types = new StringJoiner(",", "[", "]"), at = new StringJoiner(",", "[", "]");
            for(BlockFlag flag : BlockFlag.all){
                Seq<Building> list = indexer.getFlagged(Team.get(id), flag);
                if(list.any()) flags.add("[" + flag.ordinal() + "," + builds(list) + "]");
            }
            for(Block block : content.blocks()){
                Seq<Building> list = data.buildingTypes.get(block);
                if(list != null && list.any()) types.add("[" + quote(block.name) + "," + builds(list) + "]");
            }
            for(Building b : data.buildings) at.add("[" + b.indexerBuildIndex + "," + b.indexerBuildTypeIndex + "]");
            // The order a search of the whole tree gives shows how it is split.
            Seq<Building> tree = new Seq<>(), turrets = new Seq<>();
            if(data.buildingTree != null) data.buildingTree.intersect(-50, -50, 900, 900, tree);
            if(data.turretTree != null) data.turretTree.intersect(-50, -50, 900, 900, turrets);
            teams.add("{\"id\":" + id + ",\"unitCap\":" + data.unitCap + ",\"buildings\":" + builds(data.buildings) + ",\"at\":" + at
                + ",\"flags\":" + flags + ",\"types\":" + types + ",\"tree\":" + builds(tree) + ",\"turrets\":" + builds(turrets)
                + ",\"damaged\":" + builds(indexer.getDamaged(Team.get(id)).copy()) + "}");
        }
        out.append(",\"teams\":").append(teams);

        Rand rand = new Rand(seed);
        StringJoiner queries = new StringJoiner(",\n", "[", "]");
        Item[] items = {Items.copper, Items.lead, Items.sand, Items.titanium, Items.beryllium, Items.thorium, Items.graphite, Items.scrap};
        for(int i = 0; i < 44; i++){
            int kind = i % 11;
            int id = TEAMS[rand.random(TEAMS.length - 1)];
            Team team = Team.get(id);
            int x = rand.random(0, world.width() * 8), y = rand.random(0, world.height() * 8), range = rand.random(4, 200);
            int size = rand.random(1, 4), flag = rand.random(BlockFlag.all.length - 1);
            Item item = items[rand.random(items.length - 1)];
            boolean yes = rand.chance(0.5);
            Boolf<Building> pred = b -> b.block.size != size;
            Seq<Building> found = new Seq<>();
            String result = switch(kind){
                case 0 -> indexer.eachBlock(team, x, y, range, pred, found::add) + "," + builds(found);
                case 1 -> indexer.eachBlock(null, x, y, range, pred, found::add) + "," + builds(found);
                case 2 -> indexer.eachBlock(team, new Rect(x, y, range, range / 2), pred, found::add) + "," + builds(found);
                case 3 -> {
                    indexer.allBuildings(x, y, range, found::add);
                    yield builds(found);
                }
                case 4 -> build(indexer.findTile(team, x, y, range, pred, yes)) + "," + build(indexer.findTile(team, x, y, range, pred, yes, team))
                    + "," + build(indexer.findTile(team, x, y, range, pred));
                case 5 -> build(indexer.findEnemyTile(team, x, y, range, pred));
                case 6 -> build(indexer.findEnemyTile(team, x, y, range, b -> b.block.size, pred, yes ? Team.get(2) : null));
                case 7 -> tile(indexer.findClosestOre(x, y, item));
                case 8 -> tile(indexer.findClosestWallOre(x, y, item));
                case 9 -> build(indexer.findClosestFlag(x, y, team, BlockFlag.all[flag]));
                default -> {
                    if(team.data().turretTree != null) team.data().turretTree.intersect(x, y, 1, 1, found);
                    yield builds(found);
                }
            };
            queries.add("{\"kind\":" + kind + ",\"team\":" + id + ",\"x\":" + x + ",\"y\":" + y + ",\"range\":" + range + ",\"size\":" + size
                + ",\"flag\":" + flag + ",\"item\":" + item.id + ",\"yes\":" + yes + ",\"result\":[" + result + "]}");
        }
        out.append(",\"queries\":").append(queries);
        // Fixed searches: a mine only its own side can target, the nearest wall ores to a corner, and two ores as far away.
        out.append(",\"mine\":[");
        for(int id : new int[]{0, 1, 2}){
            out.append(id > 0 ? "," : "").append(build(indexer.findEnemyTile(Team.get(2), 96, 96, 3, b -> 1f, b -> true, id == 0 ? null : Team.get(id))));
        }
        out.append("],\"corner\":[").append(tile(indexer.findClosestWallOre(0, 0, Items.beryllium))).append(",")
            .append(tile(indexer.findClosestWallOre(0, 0, Items.thorium))).append("],\"scrap\":").append(tile(indexer.findClosestOre(160, 200, Items.scrap)));

        // Without and with the teams that are present, whose order getEnemy follows.
        StringJoiner enemies = new StringJoiner(",", "[", "]");
        for(int pass = 0; pass < 2; pass++){
            state.teams.present.clear();
            if(pass == 1) for(int id : new int[]{6, 1, 0, 2}) state.teams.present.add(Team.get(id).data());
            for(int id : TEAMS){
                for(BlockFlag flag : new BlockFlag[]{BlockFlag.core, BlockFlag.turret, BlockFlag.storage}){
                    enemies.add("[" + pass + "," + id + "," + flag.ordinal() + "," + builds(indexer.getEnemy(Team.get(id), flag)) + "]");
                }
            }
        }
        state.teams.present.clear();
        return out.append(",\"enemies\":").append(enemies).append("}").toString();
    }

    static String indexer() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]\n");
        for(boolean capture : new boolean[]{false, true}){
            W w = indexed();
            w.coreCapture = capture;
            w.load();
            StringJoiner snaps = new StringJoiner(",\n", "[\n", "\n]"), ops = new StringJoiner(",", "[", "]");
            snaps.add(indexed(1));
            java.util.List<Object[]> todo = new ArrayList<>(Arrays.asList(INDEX_OPS).subList(0, capture ? 3 : INDEX_OPS.length));
            if(!capture){
                // The nearest walls with ore go, which stay in the index. Then a wall with ore on a floor without any.
                for(Item item : new Item[]{Items.beryllium, Items.thorium}){
                    Tile ore = indexer.findClosestWallOre(0, 0, item);
                    todo.add(new Object[]{"block", "air", (int)ore.x, (int)ore.y, 0});
                }
                Tile bare = null;
                for(Tile t : world.tiles) if(bare == null && t.block() == Blocks.air && t.drop() == null) bare = t;
                todo.add(new Object[]{"block", "graphitic-wall", (int)bare.x, (int)bare.y, 0});
            }
            // The second world only differs in who is an enemy.
            for(int i = 0; i < todo.size(); i++){
                apply(todo.get(i));
                ops.add(opJson(todo.get(i)));
                snaps.add(indexed(i + 2));
            }
            // A world that loads twice indexes the same.
            if(!capture){
                Events.fire(new WorldLoadEvent());
                snaps.add(indexed(99));
            }
            out.add("{" + w.json() + ",\"ops\":" + ops + ",\"snapshots\":" + snaps + "}");
        }
        return out.toString();
    }

    // WaveSpawner: where waves come from, and what each spawns.

    static String spawns() throws Exception{
        StringBuilder out = new StringBuilder("{\"spawns\":[");
        for(int i = 0; i < spawner.getSpawns().size; i++) out.append(i > 0 ? "," : "").append(spawner.getSpawns().get(i).array());
        out.append("],\"first\":").append(tile(spawner.getFirstSpawn()));
        out.append(",\"ground\":").append(spawner.countGroundSpawns()).append(",\"flyers\":").append(spawner.countFlyerSpawns());
        out.append(",\"count\":").append(spawner.countSpawns());
        StringJoiner tiles = new StringJoiner(",", "[", "]");
        spawner.eachGroundSpawn((x, y) -> tiles.add("[" + x + "," + y + "]"));
        out.append(",\"tiles\":").append(tiles);

        // Every filter: all, each spawn, each core, and a tile that is neither.
        IntSeq filters = IntSeq.with(-1, Point2.pack(1, 1));
        spawner.getSpawns().each(t -> filters.add(t.pos()));
        for(CoreBuild core : state.rules.waveTeam.cores()) filters.add(core.pos());
        StringJoiner each = new StringJoiner(",", "[", "]");
        Class<?> consumer = Class.forName("mindustry.ai.WaveSpawner$SpawnConsumer");
        for(int i = 0; i < filters.size; i++){
            StringJoiner ground = new StringJoiner(",", "[", "]"), air = new StringJoiner(",", "[", "]");
            Object cons = Proxy.newProxyInstance(consumer.getClassLoader(), new Class<?>[]{consumer}, (p, m, args) -> {
                ground.add("[" + bits((float)args[0]) + "," + bits((float)args[1]) + "," + args[2] + "]");
                return null;
            });
            call(spawner, "eachGroundSpawn", new Class<?>[]{int.class, consumer}, filters.get(i), cons);
            Floatc2 flyer = (x, y) -> air.add("[" + bits(x) + "," + bits(y) + "]");
            call(spawner, "eachFlyerSpawn", new Class<?>[]{int.class, Floatc2.class}, filters.get(i), flyer);
            each.add("{\"filter\":" + filters.get(i) + ",\"ground\":" + ground + ",\"air\":" + air + "}");
        }
        return out.append(",\"each\":").append(each).append("}").toString();
    }

    /** A group that records the units it is asked for. */
    static class Recorder extends SpawnGroup{
        final StringJoiner out;

        Recorder(StringJoiner out, UnitType type){
            super(type);
            this.out = out;
        }

        @Override
        public Unit createUnit(Team team, float x, float y, float rotation, int wave, Cons<Unit> cons){
            out.add("[" + quote(type.name) + "," + team.id + "," + bits(x) + "," + bits(y) + "," + bits(rotation) + "," + wave + "]");
            return null;
        }
    }

    static String wave(W w, int wave, Difficulty difficulty){
        StringJoiner units = new StringJoiner(",", "[", "]");
        Recorder ground = new Recorder(units, UnitTypes.dagger), boss = new Recorder(units, UnitTypes.fortress),
            air = new Recorder(units, UnitTypes.flare), one = new Recorder(units, UnitTypes.crawler), other = new Recorder(units, UnitTypes.mace);
        ground.unitScaling = 2f;
        ground.unitAmount = 3;
        boss.effect = StatusEffects.boss;
        boss.begin = 2;
        air.unitScaling = 1f;
        air.spacing = 2;
        one.spawn = Point2.pack(w.spawns.get(0)[0], w.spawns.get(0)[1]);
        other.team = Team.green;
        other.end = 3;
        state.rules.spawns = Seq.with(ground, new Recorder(units, null), boss, air, one, other);
        state.wave = wave;
        if(difficulty != null){
            state.rules.sector = Planets.serpulo.sectors.first();
            Planets.serpulo.campaignRules.difficulty = difficulty;
        }
        Mathf.rand.setSeed(wave);
        spawner.spawnEnemies();
        state.rules.sector = null;
        Time.clear();
        return "{\"wave\":" + wave + ",\"difficulty\":" + (difficulty == null ? "null" : quote(difficulty.name())) + ",\"units\":" + units + "}";
    }

    static final String[] planned = {"router", "duo", "conveyor", "mechanical-drill", "core-shard", "silicon-smelter", "conveyor",
        "combustion-generator", "power-node", "ground-factory", "copper-wall", "pneumatic-drill", "salvo", "mender", "duo", "container"};

    static String spawner() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]\n");
        for(int i = 0; i < 4; i++){
            W w = i == 3 ? new W("no player", 24, 24, "stone").spawn(12, 3).build("core-shard", 12, 12, 2)
                : i == 2 ? new W("sealed", 21, 80, "stone").spawn(18, 77).build("core-shard", 10, 5, 1).build("core-shard", 10, 74, 2)
                : (i == 0 ? new W("two spawns", 40, 31, "stone", "sand-floor").noise(3, 6, 5).spawn(33, 25).spawn(4, 27)
                    .build("core-shard", 8, 5, 1).build("core-shard", 30, 6, 2)
                : new W("walled in", 36, 44, "stone", "sand-floor").noise(9, 6, 4).spawn(18, 40)
                    .build("core-shard", 5, 5, 1).build("core-foundation", 28, 34, 2).build("core-shard", 6, 36, 2)
                    .build("scrap-wall-gigantic", 22, 28, 0).build("scrap-wall-gigantic", 18, 24, 0).build("scrap-wall-huge", 25, 29, 0));
            // Farther than a core's units can be pushed.
            if(i == 2) Arrays.fill(w.wall, 9 * w.w, 71 * w.w, 1);
            w.load();
            StringJoiner cases = new StringJoiner(",\n", "[\n", "\n]");
            for(int j = 0; j < 8; j++){
                state.rules.attackMode = (j & 1) != 0;
                state.rules.airUseSpawns = (j & 2) != 0;
                state.rules.wavesSpawnAtCores = (j & 4) == 0;
                cases.add("{\"attackMode\":" + state.rules.attackMode + ",\"airUseSpawns\":" + state.rules.airUseSpawns
                    + ",\"wavesSpawnAtCores\":" + state.rules.wavesSpawnAtCores + ",\"result\":" + spawns() + "}");
            }
            state.rules.attackMode = true;
            state.rules.airUseSpawns = false;
            state.rules.wavesSpawnAtCores = true;
            // The shockwaves would destroy the player's core, and then no ground unit comes from the wave team's.
            state.rules.dropZoneRadius = 4f;
            StringJoiner waves = new StringJoiner(",\n", "[\n", "\n]");
            for(int wave : new int[]{1, 2, 3, 4, 7}) waves.add(wave(w, wave, null));
            for(Difficulty d : Difficulty.values()) waves.add(wave(w, 7, d));
            state.rules.spawns = new Seq<>();
            // A core that sends its units somewhere, then overlays that change.
            state.rules.waveTeam.core().commandPos = new Vec2(100.5f, 60.25f);
            String command = spawns();
            StringJoiner overlays = new StringJoiner(",\n", "[\n", "\n]");
            for(Object[] op : new Object[][]{{"overlay", "spawn", 12, 20}, {"overlay", "air", w.spawns.get(0)[0], w.spawns.get(0)[1]}, {"overlay", "ore-copper", 12, 20}}){
                apply(op);
                overlays.add("{\"op\":" + opJson(op) + ",\"result\":" + spawns() + "}");
            }
            // A team whose AI builds its plans has them sorted as the world loads, if it has a core.
            for(Team team : new Team[]{Team.sharded, Team.crux, Team.green}){
                state.rules.teams.get(team).prebuildAi = true;
                int at = 0;
                for(String name : planned) state.teams.get(team).plans.add(new BlockPlan(at++, 3, (short)0, content.block(name), null));
            }
            Events.fire(new WorldLoadEvent());
            stopThreads();
            runPosted();
            StringJoiner plans = new StringJoiner(",", "[", "]");
            for(Team team : new Team[]{Team.sharded, Team.crux, Team.green}){
                IntSeq order = new IntSeq();
                for(BlockPlan plan : state.teams.get(team).plans) order.add(plan.x);
                plans.add(ints(order.items, order.size));
            }
            // What shockwaves of the radius a game has, and of a small one, leave standing.
            StringJoiner shocks = new StringJoiner(",", "[", "]");
            for(float radius : new float[]{52.5f, new Rules().dropZoneRadius}){
                state.rules.dropZoneRadius = radius;
                spawner.doShockwave(100.5f, 90.25f);
                StringJoiner left = new StringJoiner(",", "[", "]");
                for(Tile tile : world.tiles){
                    if(tile.build != null && tile.isCenter()) left.add("[" + tile.x + "," + tile.y + "," + tile.team().id + "," + tile.build.health + "]");
                }
                shocks.add("{\"radius\":" + radius + ",\"left\":" + left + "}");
            }
            Time.clear();
            out.add("{" + w.json() + ",\"cases\":" + cases + ",\"waves\":" + waves + ",\"command\":" + command + ",\"overlayOps\":" + overlays
                + ",\"plans\":" + plans + ",\"shocks\":" + shocks + "}");
        }
        return out.toString();
    }

    // ControlPathfinder: its clusters, its raycasts, and units that follow it over a world that changes.

    static Object at(Object array, int i){
        return array == null ? null : Array.get(array, i);
    }

    /** Every cluster there is: the portals of each side, and what each connects to as [side, portal, cost]. */
    static String clusters() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[", "]");
        Object all = get(controlPath, "clusters");
        for(int team = 0; team < 256; team++){
            Object dim1 = at(all, team);
            if(dim1 == null) continue;
            for(int cost = 0; cost < 4; cost++){
                Object dim2 = at(dim1, cost);
                if(dim2 == null) continue;
                for(int i = 0; i < Array.getLength(dim2); i++){
                    Object cluster = at(dim2, i);
                    if(cluster == null) continue;
                    StringJoiner sides = new StringJoiner(",", "[", "]"), edges = new StringJoiner(",", "[", "]");
                    IntSeq[] portals = (IntSeq[])get(cluster, "portals");
                    LongSeq[][] connections = (LongSeq[][])get(cluster, "portalConnections");
                    for(int d = 0; d < 4; d++){
                        sides.add(portals[d] == null ? "-1" : ints(portals[d].items, portals[d].size));
                        if(connections[d] == null) continue;
                        for(int j = 0; j < connections[d].length; j++){
                            LongSeq list = connections[d][j];
                            if(list == null) continue;
                            StringJoiner to = new StringJoiner(",", "[", "]");
                            for(int k = 0; k < list.size; k++){
                                to.add(IntraEdge.dir(list.items[k]) + "," + IntraEdge.portal(list.items[k]) + "," + (long)IntraEdge.cost(list.items[k]));
                            }
                            edges.add("[" + d + "," + j + "," + to + "]");
                        }
                    }
                    out.add("[" + team + "," + cost + "," + i + "," + sides + "," + edges + "]");
                }
            }
        }
        return out.toString();
    }

    static boolean settled() throws Exception{
        if(((TaskQueue)get(controlPath, "queue")).size() > 0) return false;
        for(LongMap.Entry<?> field : (LongMap<?>)get(controlPath, "fields")){
            if(!((IntQueue)get(field.value, "frontier")).isEmpty()) return false;
        }
        return true;
    }

    /** One pass of upstream's own loop: its sleep ends at once, and the loop with it. Again if a field hit the time limit. */
    static void controlPass() throws Exception{
        int tries = 0;
        do{
            Thread.currentThread().interrupt();
            controlPath.run();
            if(Thread.interrupted()) throw new IllegalStateException("the pass didn't reach its end");
            if(tries++ > 1000) throw new IllegalStateException("a field never finishes");
        }while(!settled());
        runPosted();
    }

    /** Upstream's loop on a thread of its own until it has looked for invalid paths, and queued them to calculate again. */
    static void controlCheck() throws Exception{
        long start = System.nanoTime();
        Thread thread = new Thread(controlPath);
        thread.setDaemon(true);
        thread.start();
        // The first look comes 2 seconds in.
        do{
            Thread.sleep(1);
            // What the look queues runs in the next pass, after a sleep of 33 ms.
        }while(System.nanoTime() - start < 2_400_000_000L && (System.nanoTime() - start < 1_900_000_000L || ((TaskQueue)get(controlPath, "queue")).size() == 0));
        thread.interrupt();
        thread.join();
        runPosted();
        if(((ObjectSet<?>)get(controlPath, "invalidRequests")).size > 0) throw new IllegalStateException("invalid paths are left");
    }

    static final class Walker{
        final Unit unit;
        final String type;
        final int team;
        final float speed;
        final float startX, startY;
        final Vec2 dest = new Vec2(), main = new Vec2();
        boolean active = true;

        Walker(UnitType type, int team, float speed, int x, int y, float destX, float destY, float mainX, float mainY){
            this.type = type.name;
            this.team = team;
            this.speed = speed;
            unit = type.create(Team.get(team));
            unit.set(startX = x * 8, startY = y * 8);
            unit.add();
            dest.set(destX, destY);
            main.set(mainX, mainY);
        }

        String json(){
            unit.hitboxTile(Tmp.r1);
            return "{\"type\":" + quote(type) + ",\"team\":" + team + ",\"speed\":" + bits(speed) + ",\"x\":" + bits(startX) + ",\"y\":" + bits(startY)
                + ",\"dest\":[" + bits(dest.x) + "," + bits(dest.y) + "," + bits(main.x) + "," + bits(main.y) + "],\"hitSize\":" + bits(unit.hitSize)
                + ",\"box\":" + bits(Tmp.r1.height) + ",\"cost\":" + unit.type.pathCostId + ",\"canDrown\":" + unit.type.canDrown + "}";
        }
    }

    /** The requests of the walkers, and every field with its clusters' weights. */
    static String paths(java.util.List<Walker> walkers) throws Exception{
        StringJoiner requests = new StringJoiner(",", "[", "]"), fields = new StringJoiner(",\n", "[", "]");
        ObjectMap<?, ?> map = (ObjectMap<?, ?>)get(controlPath, "unitRequests");
        for(Walker w : walkers){
            Object request = ((ObjectMap)map).get(w.unit);
            if(request == null){
                requests.add("-1");
                continue;
            }
            IntSeq path = (IntSeq)get(request, "resultPath");
            requests.add("[" + get(request, "destination") + "," + get(request, "notFound") + "," + (get(request, "oldCache") != null) + ","
                + ints(path.items, path.size) + "]");
        }
        TreeMap<Long, String> sorted = new TreeMap<>();
        for(LongMap.Entry<?> entry : (LongMap<?>)get(controlPath, "fields")){
            TreeMap<Integer, String> parts = new TreeMap<>();
            for(IntMap.Entry<?> part : (IntMap<?>)get(entry.value, "fields")) parts.put(part.key, "[" + part.key + "," + ints((int[])part.value) + "]");
            sorted.put(entry.key, "[" + FieldIndex.pos(entry.key) + "," + FieldIndex.costId(entry.key) + "," + FieldIndex.team(entry.key) + ",["
                + String.join(",", parts.values()) + "]]");
        }
        sorted.values().forEach(fields::add);
        return "{\"requests\":" + requests + ",\"fields\":" + fields + ",\"list\":" + ((Seq<?>)get(controlPath, "fieldList")).size
            + ",\"threadRequests\":" + ((Seq<?>)get(controlPath, "threadPathRequests")).size + "}";
    }

    static String control() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]\n");
        for(int n = 0; n < 4; n++){
            W w = n == 0 ? new W("ground", 65, 51, "stone", "deep-water", "shallow-water", "magmarock", "slag", "tar").noise(19, 14, 30)
                    .build("core-shard", 5, 5, 1).build("copper-wall", 14, 20, 1).build("titanium-wall-large", 20, 21, 1).build("door-large", 30, 10, 1)
                    .build("thorium-wall-large", 36, 24, 2).build("scrap-wall-huge", 42, 12, 0).build("core-foundation", 55, 42, 2)
                : n == 1 ? new W("water", 50, 44, "deep-water", "stone", "shallow-water", "sand-water", "tar").noise(41, 26, 9)
                    .build("core-shard", 6, 36, 1).build("core-shard", 42, 6, 2)
                : n == 2 ? new W("limited", 40, 36, "stone", "deep-water").noise(8, 3, 12).build("core-shard", 8, 8, 1).build("core-shard", 30, 28, 2)
                : new W("river", 62, 50, "stone", "deep-water", "slag", "sand-water").noise(23, 0, 11).build("core-shard", 5, 5, 1).build("core-shard", 55, 30, 2);
            if(n == 3){
                // A river a unit can drown in but cross, pools of slag with walls in them, a wall to go around inside one
                // cluster, and a corner to stand in.
                for(int x = 0; x < w.w; x++) for(int y = 26; y < 28; y++){
                    w.floor[x + y * w.w] = 1;
                    w.wall[x + y * w.w] = 0;
                }
                for(int x = 13; x < 23; x++) for(int y = 3; y < 10; y++){
                    w.floor[x + y * w.w] = 2;
                    w.wall[x + y * w.w] = 0;
                }
                for(int x = 38; x < 46; x++) for(int y = 34; y < 40; y++) w.floor[x + y * w.w] = 2;
                for(int[] p : new int[][]{{17, 6}, {17, 7}, {20, 4}, {44, 12}, {44, 13}, {43, 13}, {42, 13}, {40, 36}, {41, 36}, {43, 38}, {39, 30}, {40, 31}, {42, 31}}) w.wall[p[0] + p[1] * w.w] = 1;
                for(int y = 13; y < 22; y++) for(int x = 25; x < 34; x++) w.wall[x + y * w.w] = x == 29 && y > 13 && y < 21 ? 1 : 0;
            }
            if(n == 0){
                // A line of the enemy's walls to break through, and a yard nothing can enter.
                for(int y = 0; y < 51; y++) if(y % 17 != 9) w.build("copper-wall", 47, y, 2);
                for(int i = 0; i < 7; i++) for(int[] p : new int[][]{{54 + i, 4}, {54 + i, 10}, {54, 4 + i}, {60, 4 + i}}) w.wall[p[0] + p[1] * w.w] = 1;
            }
            // Where the walkers start and go is clear.
            for(int x = 0; x < w.w; x++) for(int y = 0; y < w.h; y++){
                if((x < 12 && y < 12) || (n == 1 && x > 36 && y > 30)) w.floor[x + y * w.w] = w.wall[x + y * w.w] = 0;
            }
            w.load();
            field(ControlPathfinder.class, "invalidated").setBoolean(controlPath, false);
            state.set(GameState.State.playing);
            if(n == 2){
                state.rules.limitMapArea = true;
                state.rules.limitX = 3;
                state.rules.limitY = 2;
                state.rules.limitWidth = 30;
                state.rules.limitHeight = 31;
            }
            Method create = ControlPathfinder.class.getDeclaredMethod("getCreateCluster", int.class, int.class, int.class);
            create.setAccessible(true);
            int count = Mathf.ceil(w.w / 12f) * Mathf.ceil(w.h / 12f);
            for(int cost = 0; cost < 4; cost++) for(int team = 1; team <= 2; team++) for(int i = 0; i < count; i++) create.invoke(controlPath, team, cost, i);
            String clusters = clusters();

            Rand rand = new Rand(5 + n);
            StringJoiner rays = new StringJoiner(",", "[", "]");
            Unit[] eyes = {UnitTypes.dagger.create(Team.sharded), UnitTypes.elude.create(Team.crux), UnitTypes.atrax.create(Team.sharded), UnitTypes.risso.create(Team.crux)};
            for(int i = 0; i < 160; i++){
                Unit eye = eyes[i % 4];
                int x1 = rand.random(-1, w.w), y1 = rand.random(-1, w.h), x2 = x1 + rand.random(-9, 9), y2 = y1 + rand.random(-9, 9);
                rays.add("[" + eye.team.id + "," + eye.type.pathCostId + "," + x1 + "," + y1 + "," + x2 + "," + y2 + ","
                    + ControlPathfinder.isNearObstacle(eye, x1, y1, x2, y2) + "," + ControlPathfinder.raycastFastAvoid(eye.team.id, eye.type.pathCost, x1, y1, x2, y2) + "]");
            }

            java.util.List<Walker> walkers = new ArrayList<>();
            if(n == 0){
                for(int i = 0; i < 4; i++) walkers.add(new Walker(UnitTypes.dagger, 1, 3.7f, 8 + i, 9, 440 + i * 9, 350 - i * 7, 440, 350));
                walkers.add(new Walker(UnitTypes.fortress, 1, 2.6f, 9, 10, 300, 330, 300, 330));
                walkers.add(new Walker(UnitTypes.scepter, 2, 2.9f, 55, 37, 60, 60, 60, 60));
                walkers.add(new Walker(UnitTypes.atrax, 1, 4.1f, 2, 10, 500, 60, 500, 60));
                walkers.add(new Walker(UnitTypes.elude, 1, 5.3f, 10, 2, 250, 390, 250, 390));
                walkers.add(new Walker(UnitTypes.dagger, 1, 3f, 10, 10, 57 * 8, 7 * 8, 57 * 8, 7 * 8));
                walkers.add(new Walker(UnitTypes.dagger, 2, 3f, 52, 38, 900, 70, 900, 70));
                walkers.add(new Walker(UnitTypes.mace, 2, 4.4f, 52, 40, 70, 380, 70, 380));
            }else if(n == 1){
                walkers.add(new Walker(UnitTypes.risso, 1, 5.1f, 8, 8, 44 * 8, 38 * 8, 44 * 8, 38 * 8));
                walkers.add(new Walker(UnitTypes.bryde, 1, 3.3f, 4, 6, 43 * 8, 36 * 8, 44 * 8, 38 * 8));
                walkers.add(new Walker(UnitTypes.risso, 2, 4.7f, 40, 40, 5 * 8 + 3, 5 * 8 - 2, 5 * 8 + 3, 5 * 8 - 2));
                walkers.add(new Walker(UnitTypes.dagger, 1, 3.9f, 6, 32, 41 * 8, 9 * 8, 41 * 8, 9 * 8));
                walkers.add(new Walker(UnitTypes.elude, 2, 5.9f, 41, 10, 6 * 8, 32 * 8, 6 * 8, 32 * 8));
            }else if(n == 3){
                walkers.add(new Walker(UnitTypes.dagger, 1, 3.7f, 8, 9, 50 * 8, 44 * 8, 50 * 8, 44 * 8));
                walkers.add(new Walker(UnitTypes.dagger, 1, 3.1f, 10, 9, 52 * 8 + 3, 43 * 8, 50 * 8, 44 * 8));
                walkers.add(new Walker(UnitTypes.dagger, 1, 2.3f, 30, 26, 12 * 8, 44 * 8, 12 * 8, 44 * 8));
                walkers.add(new Walker(UnitTypes.fortress, 1, 3.6f, 16, 7, 43 * 8 + 2, 12 * 8 + 1, 43 * 8 + 2, 12 * 8 + 1));
                walkers.add(new Walker(UnitTypes.dagger, 1, 0.9f, 27, 17, 31 * 8, 17 * 8, 31 * 8, 17 * 8));
                walkers.add(new Walker(UnitTypes.atrax, 1, 3f, 4, 40, 56 * 8, 6 * 8, 56 * 8, 6 * 8));
                walkers.add(new Walker(UnitTypes.elude, 2, 4.3f, 58, 46, 4 * 8, 30 * 8, 4 * 8, 30 * 8));
                walkers.add(new Walker(UnitTypes.mace, 1, 1.7f, 18, 6, 15 * 8, 20 * 8, 15 * 8, 20 * 8));
                walkers.add(new Walker(UnitTypes.dagger, 1, 0.35f, 38, 32, 43 * 8, 33 * 8, 43 * 8, 33 * 8));
                walkers.add(new Walker(UnitTypes.dagger, 2, 2.9f, 56, 22, 20 * 8, 47 * 8, 20 * 8, 47 * 8));
                walkers.add(new Walker(UnitTypes.scepter, 1, 1.3f, 41, 37, 38 * 8, 35 * 8, 38 * 8, 35 * 8));
                walkers.add(new Walker(UnitTypes.nova, 2, 2.1f, 34, 27, 40 * 8, 5 * 8, 40 * 8, 5 * 8));
                // Not the fortress's tile: a look gives a field it takes away to every request for the same tile, any team's, in
                // the order of a set that hashes by identity.
                walkers.add(new Walker(UnitTypes.scepter, 2, 1.1f, 40, 11, 42 * 8 + 1, 12 * 8 + 3, 42 * 8 + 1, 12 * 8 + 3));
            }else{
                walkers.add(new Walker(UnitTypes.dagger, 1, 3.9f, 6, 11, 30 * 8, 24 * 8, 30 * 8, 24 * 8));
                walkers.add(new Walker(UnitTypes.dagger, 2, 3.9f, 28, 24, 1 * 8, 9 * 8, 1 * 8, 9 * 8));
                walkers.add(new Walker(UnitTypes.dagger, 1, 3.9f, 8, 5, 37 * 8, 24 * 8, 37 * 8, 24 * 8));
                walkers.add(new Walker(UnitTypes.atrax, 1, 3.9f, 1, 1, 28 * 8, 8 * 8, 28 * 8, 8 * 8));
            }
            StringJoiner units = new StringJoiner(",\n", "[\n", "\n]");
            for(Walker walker : walkers) units.add(walker.json());

            // What happens before a tick: blocks, a new destination (walker, dest, main), a walker that stops asking, one
            // that dies, or the look for invalid paths.
            Object[][] events = n == 0 ? new Object[][]{
                {20, "dest", 0, 443f, 344f, 443f, 344f}, {24, "dest", 4, 420f, 250f, 420f, 250f}, {30, "block", "copper-wall", 26, 25, 1},
                {31, "block", "thorium-wall-large", 23, 23, 1}, {32, "block", "air", 47, 9, 0}, {34, "block", "scrap-wall-huge", 33, 30, 0},
                {35, "block", "air", 57, 4, 0}, {40, "check"}, {44, "stop", 3}, {46, "die", 6}, {60, "dest", 7, 90f, 300f, 90f, 300f},
                {90, "dest", 1, 446f, 343f, 446f, 343f}, {96, "block", "copper-wall", 47, 9, 2}, {98, "block", "titanium-wall", 47, 26, 2}, {100, "check"}}
                : n == 1 ? new Object[][]{{16, "block", "copper-wall", 22, 20, 1}, {18, "block", "thorium-wall-large", 30, 26, 1}, {20, "check"}, {60, "stop", 2}}
                : n == 3 ? new Object[][]{{9, "block", "copper-wall", 24, 18, 1}, {13, "block", "titanium-wall", 30, 35, 1},
                    {13, "block", "copper-wall", 35, 30, 1}, {14, "block", "copper-wall", 40, 32, 1}, {15, "look"}, {18, "block", "copper-wall", 41, 33, 1},
                    {30, "dest", 0, 80f, 370f, 80f, 370f}, {31, "dest", 0, 440f, 60f, 440f, 60f}, {32, "dest", 0, 60f, 280f, 60f, 280f},
                    {25, "block", "copper-wall", 52, 24, 1}, {36, "dest", 5, 90f, 90f, 90f, 90f}, {37, "dest", 5, 470f, 380f, 470f, 380f}, {41, "block", "scrap-wall-huge", 22, 33, 0}, {43, "look"},
                    {52, "stop", 9}, {53, "block", "titanium-wall-large", 34, 40, 2}, {55, "die", 6}, {71, "check"}, {80, "dest", 1, 300f, 20f, 300f, 20f}, {81, "dest", 1, 90f, 370f, 90f, 370f}}
                : new Object[][]{{12, "block", "scrap-wall-huge", 20, 18, 0}, {14, "check"}, {30, "dest", 0, 5 * 8f, 30 * 8f, 5 * 8f, 30 * 8f}};
            if(n == 3){
                // New destinations while the paths to the last ones are still new.
                Seq<Object[]> more = Seq.with(events);
                Rand places = new Rand(77);
                for(int t = 57; t < 129; t += places.random(1, 3)){
                    int who = new int[]{0, 5, 1, 11}[places.random(3)];
                    float x = places.random(8, 480), y = places.random(8, 390);
                    more.add(new Object[]{t, "dest", who, x, y, x, y});
                }
                events = more.toArray(Object[].class);
            }
            StringJoiner eventJson = new StringJoiner(",", "[", "]");
            StringJoiner ticks = new StringJoiner(",\n", "[\n", "\n]"), snaps = new StringJoiner(",\n", "[\n", "\n]");
            StringJoiner counts = new StringJoiner(",", "[", "]");
            IdentityHashMap<Object, Integer> made = new IdentityHashMap<>();
            state.updateId = 100;
            int total = n == 0 ? 170 : n == 3 ? 130 : 110;
            for(int tick = 0; tick < total; tick++){
                boolean checked = false;
                for(Object[] event : events){
                    if((int)event[0] != tick) continue;
                    StringJoiner json = new StringJoiner(",", "[", "]");
                    for(Object o : event) json.add(o instanceof String str ? quote(str) : o instanceof Float f ? "" + bits(f) : "" + o);
                    eventJson.add(json.toString());
                    switch((String)event[1]){
                        case "block" -> apply(Arrays.copyOfRange(event, 1, event.length));
                        case "dest" -> {
                            walkers.get((int)event[2]).dest.set((float)event[3], (float)event[4]);
                            walkers.get((int)event[2]).main.set((float)event[5], (float)event[6]);
                        }
                        case "stop" -> walkers.get((int)event[2]).active = false;
                        case "die" -> {
                            walkers.get((int)event[2]).active = false;
                            walkers.get((int)event[2]).unit.remove();
                        }
                        case "check" -> {
                            controlCheck();
                            controlPass();
                            checked = true;
                        }
                        case "look" -> {
                            controlCheck();
                            checked = true;
                        }
                    }
                }
                if(checked) snaps.add(paths(walkers));
                state.updateId++;
                Events.fire(Trigger.update);
                Time.update();
                ObjectMap<?, ?> requests = (ObjectMap<?, ?>)get(controlPath, "unitRequests");
                StringJoiner results = new StringJoiner(",", "[", "]");
                for(Walker walker : walkers){
                    if(!walker.active) continue;
                    // The clock runs with the ticks.
                    Object request = ((ObjectMap)requests).get(walker.unit);
                    if(request != null) field(request.getClass(), "lastRecomputeTime").setLong(request, Time.millis() - (tick - made.get(request)) * 1000L / 60);
                    ControlPathfinder.PathfindResult r = walker.dest.equals(walker.main) ? controlPath.getPathPosition(walker.unit, walker.dest)
                        : controlPath.getPathPosition(walker.unit, walker.dest, walker.main);
                    results.add((r.move ? 1 : r.unreachable ? 2 : 0) + "," + bits(r.dest.x) + "," + bits(r.dest.y) + "," + tile(r.next));
                    if(r.move){
                        Tmp.v5.set(r.dest).sub(walker.unit.x, walker.unit.y).limit(walker.speed);
                        walker.unit.set(walker.unit.x + Tmp.v5.x, walker.unit.y + Tmp.v5.y);
                    }
                    request = ((ObjectMap)requests).get(walker.unit);
                    if(request != null && !made.containsKey(request)) made.put(request, tick);
                }
                ticks.add(results.toString());
                if(tick % 2 == 0) controlPass();
                // The requests, the fields in both lists, the clusters they are in, and the paths a change broke.
                int parts = 0;
                for(LongMap.Entry<?> entry : (LongMap<?>)get(controlPath, "fields")) parts += ((IntMap<?>)get(entry.value, "fields")).size;
                counts.add("[" + requests.size + "," + ((Seq<?>)get(controlPath, "threadPathRequests")).size + "," + ((Seq<?>)get(controlPath, "fieldList")).size + ","
                    + ((LongMap<?>)get(controlPath, "fields")).size + "," + parts + "," + ((ObjectSet<?>)get(controlPath, "invalidRequests")).size + "]");
                if(tick == 10 || tick == 58 || tick == total - 1) snaps.add(paths(walkers));
            }
            for(Walker walker : walkers) if(walker.unit.isAdded()) walker.unit.remove();
            state.set(GameState.State.menu);
            out.add("{" + w.json() + ",\"limited\":" + (n == 2) + ",\"clusters\":" + clusters + ",\"rays\":" + rays + ",\"units\":" + units
                + ",\"events\":" + eventJson + ",\"ticks\":" + ticks + ",\"counts\":" + counts + ",\"snapshots\":" + snaps + ",\"clustersAfter\":" + clusters() + "}");
        }
        return out.toString();
    }

    // UnitGroup: the formation of groups of units about a destination.

    static String floats(float[] a){
        StringJoiner out = new StringJoiner(",", "[", "]");
        for(float f : a) out.add("" + bits(f));
        return out.toString();
    }

    static String groups() throws Exception{
        W w = new W("groups", 60, 50, "stone", "deep-water").noise(3, 5, 20).build("core-shard", 5, 5, 1).build("core-shard", 50, 40, 2);
        w.load();
        Rand rand = new Rand(12);
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        UnitType[] types = {UnitTypes.dagger, UnitTypes.fortress, UnitTypes.mace, UnitTypes.scepter, UnitTypes.crawler};
        int[] sizes = {1, 2, 5, 12, 30, 70, 9, 130, 36, 3, 4, 560, 40, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 37, 38, 39, 41, 42, 43, 44, 45, 46, 47, 48, 50, 52, 54, 56, 58, 60};
        // How far apart they start, for each of them.
        float[] spread = {6, 6, 6, 6, 6, 6, 6, 6, 3, 60000, 20, 0.7f, 5000, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9,
            2, 2.2f, 2.4f, 2.6f, 2.8f, 3, 3.2f, 3.4f, 3.6f, 3.8f, 4, 4.2f, 4.4f, 4.6f, 4.8f, 5, 5.2f};
        for(int i = 0; i < sizes.length; i++){
            UnitGroup group = new UnitGroup();
            int layer = i == 6 ? mindustry.async.PhysicsProcess.layerFlying : mindustry.async.PhysicsProcess.layerGround;
            StringJoiner units = new StringJoiner(",", "[", "]");
            for(int j = 0; j < sizes[i]; j++){
                UnitType type = types[i == 5 ? 0 : rand.random(types.length - 1)];
                Unit unit = type.create(Team.sharded);
                // Some on the same spot.
                if(j > 0 && rand.chance(0.05)) unit.set(group.units.peek());
                else unit.set(rand.random(20f, 20f + sizes[i] * spread[i]), rand.random(30f, 60f + sizes[i] * spread[i] / 3f));
                unit.controller(new mindustry.ai.types.CommandAI());
                group.units.add(unit);
                units.add("[" + quote(type.name) + "," + bits(unit.x) + "," + bits(unit.y) + "," + bits(unit.hitSize) + "," + type.pathCostId + "]");
            }
            Vec2 dest = new Vec2(rand.random(60f, 400f), rand.random(60f, 330f));
            group.calculateFormation(dest, layer);
            while(!group.valid) Thread.sleep(1);
            StringJoiner index = new StringJoiner(",", "[", "]");
            for(Unit unit : group.units) index.add("" + unit.command().groupIndex);
            String positions = floats(group.positions);
            Vec2 other = new Vec2(rand.random(60f, 400f), rand.random(60f, 330f));
            for(int j = 0; j < sizes[i]; j++) group.updateRaycast(j, other);
            out.add("{\"layer\":" + layer + ",\"dest\":[" + bits(dest.x) + "," + bits(dest.y) + "],\"units\":" + units + ",\"index\":" + index
                + ",\"original\":" + floats(group.originalPositions) + ",\"positions\":" + positions + ",\"other\":[" + bits(other.x) + "," + bits(other.y)
                + "],\"again\":" + floats(group.positions) + "}");
        }
        return "{" + w.json() + ",\"groups\":" + out + "}\n";
    }

    // BaseRegistry: every base part there is, as Schematics reads it, and how the registry sorts them. BaseBuilderAI: the
    // way it finds and the parts it plans, tick by tick.

    static String point(Point2 p){
        return p.x + "," + p.y;
    }

    /** What a config is: content's name, "" for none, or for anything else "@", what it is and its value. */
    static String configName(Object config){
        return quote(config instanceof mindustry.ctype.MappableContent c ? c.name
            : config == null ? ""
            : config instanceof Point2 p ? "@point " + point(p)
            : config instanceof Point2[] ps ? "@points " + String.join(";", Seq.with(ps).map(VectorsPathfinding::point))
            : config instanceof Boolean || config instanceof Integer ? "@value " + config
            : config instanceof byte[] b ? "@bytes " + Base64.getEncoder().encodeToString(b)
            : fail(config));
    }

    static String fail(Object config){
        throw new RuntimeException("a config of " + config.getClass());
    }

    /** A schematic without its configs, so two of the same part look the same. */
    static String signature(Schematic schem){
        StringBuilder out = new StringBuilder(schem.width + "," + schem.height);
        for(Schematic.Stile t : schem.tiles){
            if(t.block.buildVisibility == BuildVisibility.sandboxOnly) continue;
            out.append(";").append(t.block.name).append(",").append(t.x).append(",").append(t.y).append(",").append(t.rotation);
        }
        return out.toString();
    }

    static String order(Seq<BaseRegistry.BasePart> parts, ObjectMap<String, Integer> index){
        StringJoiner out = new StringJoiner(",", "[", "]");
        for(BaseRegistry.BasePart p : parts){
            out.add("[" + index.get(signature(p.schematic)) + "," + bits(p.tier) + "," + p.centerX + "," + p.centerY + "," + configName(p.required) + ","
                + quote(p.core == null ? "" : p.core.name) + "," + p.schematic.tiles.size + "]");
        }
        return out.toString();
    }

    static String bases() throws Exception{
        String[] names = Core.files.internal("basepartnames").readString().split("\n");
        Seq<Block> palette = new Seq<>();
        ObjectMap<String, Integer> index = new ObjectMap<>();
        StringJoiner parts = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < names.length; i++){
            Schematic schem = Schematics.read(Core.files.internal("baseparts/" + names[i]));
            String signature = signature(schem);
            if(!index.containsKey(signature)) index.put(signature, i);
            StringJoiner tiles = new StringJoiner(",", "[", "]");
            for(Schematic.Stile t : schem.tiles){
                palette.addUnique(t.block);
                tiles.add(palette.indexOf(t.block) + "," + t.x + "," + t.y + "," + t.rotation + "," + configName(t.config));
            }
            parts.add("{\"name\":" + quote(names[i]) + ",\"data\":" + quote(Base64.getEncoder().encodeToString(Core.files.internal("baseparts/" + names[i]).readBytes())) + ",\"w\":" + schem.width + ",\"h\":" + schem.height + ",\"same\":" + index.get(signature) + ",\"tiles\":" + tiles + "}");
        }
        bases.load();
        StringJoiner blocks = new StringJoiner(",", "[", "]"), required = new StringJoiner(",\n", "[\n", "\n]"), ores = new StringJoiner(",", "[", "]"), floors = new StringJoiner(",", "[", "]"), again = new StringJoiner(",", "[", "]");
        for(Block b : palette) blocks.add(quote(b.name));
        for(Item item : content.items()){
            required.add("[" + quote(item.name) + "," + order(bases.forResource(item), index) + "]");
            if(bases.ores.containsKey(item)) ores.add("[" + quote(item.name) + "," + quote(bases.ores.get(item).name) + "]");
            if(bases.oreFloors.containsKey(item)) floors.add("[" + quote(item.name) + "," + quote(bases.oreFloors.get(item).name) + "]");
        }
        for(Liquid liquid : content.liquids()) required.add("[" + quote(liquid.name) + "," + order(bases.forResource(liquid), index) + "]");
        // Loading again finds the ores taken, so it takes them for floors.
        bases.load();
        for(Item item : content.items()) if(bases.oreFloors.containsKey(item)) again.add("[" + quote(item.name) + "," + quote(bases.oreFloors.get(item).name) + "]");
        var bundle = Core.bundle;
        Core.bundle = I18NBundle.createBundle(new Fi(System.getProperty("user.dir")).parent().child("assets/bundles/bundle"), Locale.ENGLISH);
        StringJoiner stances = new StringJoiner(",", "[", "]");
        stances.add(quote(Core.bundle.get("stance.mine")));
        for(ItemUnitStance stance : ItemUnitStance.all()) stances.add(quote(stance.item.name)).add(quote(stance.item.localizedName)).add(quote(stance.localized()));
        Core.bundle = bundle;
        return "{\"stances\":" + stances + ",\"blocks\":" + blocks + ",\"files\":" + parts + ",\"cores\":" + order(bases.cores, index) + ",\"parts\":" + order(bases.parts, index)
            + ",\"required\":" + required + ",\"ores\":" + ores + ",\"oreFloors\":" + floors + ",\"again\":" + again + ",\"worlds\":" + builders() + "}\n";
    }

    static String builders() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        String[] ores = {"air", "ore-copper", "ore-lead", "ore-scrap", "ore-titanium", "ore-coal", "ore-thorium"};
        for(int n = 0; n < 6; n++){
            W w = n == 0 ? new W("base", 130, 110, "stone", "sand-floor", "deep-water").noise(31, 60, 25).ores(5, 260, ores).spawn(8, 100).build("core-shard", 12, 10, 1).build("core-foundation", 100, 70, 2)
                    .build("core-shard", 60, 90, 2)
                // The wave team has no core, so it builds about its spawns.
                : n == 1 ? new W("spawns", 140, 100, "stone", "sand-floor").noise(32, 60, 30).ores(6, 330, ores).spawn(5, 5).spawn(134, 6).build("core-shard", 70, 92, 1)
                // No way from the spawn to the player's core.
                : n == 2 ? new W("sealed", 60, 50, "stone").ores(7, 60, ores).spawn(6, 6).build("core-shard", 50, 8, 1).build("core-shard", 48, 42, 2)
                // The default team's enemies come from the spawn, where the way starts: it never ends, and is given up.
                : n == 3 ? new W("endless", 30, 26, "stone").ores(8, 20, ores).spawn(6, 20).build("core-shard", 22, 6, 1)
                // Neither a core nor the waves.
                : n == 4 ? new W("nowhere", 30, 26, "stone").ores(8, 20, ores).spawn(6, 20).build("core-shard", 22, 6, 1)
                // Room for any part. Payload blocks look for buildings about their place in the part, not in the world.
                : new W("open", 100, 90, "stone").build("core-shard", 94, 84, 1).build("copper-wall", 1, 1, 2).build("copper-wall", 12, 14, 2);
            if(n == 2) for(int x = 0; x < w.w; x++) w.wall[x + 25 * w.w] = w.wall[x + 26 * w.w] = 1;
            if(n == 2) for(int y = 0; y < 27; y++) w.wall[25 + y * w.w] = w.wall[26 + y * w.w] = 1;
            w.load();
            state.set(GameState.State.playing);
            Team team = n == 3 ? Team.sharded : n == 4 ? Team.green : Team.crux;
            // No ground spawns count without a wave to come.
            Seq<SpawnGroup> groups = Seq.with(new SpawnGroup(UnitTypes.dagger));
            state.rules.spawns = n == 2 ? new Seq<>() : groups;
            state.rules.teams.get(team).aiCoreSpawn = false;
            state.rules.teams.get(team).buildAiTier = n == 0 ? 0.75f : 1f;
            Teams.TeamData data = state.teams.get(team);
            BaseBuilderAI ai = new BaseBuilderAI(data);
            // The endless world's builder waits for its own field.
            if(n != 3) pathfinder.getField(team, Pathfinder.costGround, Pathfinder.fieldCore);
            pass();
            Mathf.rand.setSeed(40 + n);
            StringJoiner ticks = new StringJoiner(",", "[", "]"), finds = new StringJoiner(",\n", "[\n", "\n]");
            String core = null;
            int found = 0, held = -1;
            for(int tick = 0; tick < (n == 0 ? 700 : n < 3 ? 300 : n < 5 ? 60 : 1); tick++){
                // The way is looked for again three minutes on, by when a wall is across it.
                Time.delta = tick == 198 ? 7300f : tick == 204 ? 3500f : 1f;
                if(tick == 10) state.rules.spawns = groups;
                if(n == 0 && tick == 190) for(int x = 0; x < 32; x++) if(world.tile(x, 55).build == null) world.tile(x, 55).setBlock(Blocks.stoneWall);
                if(tick == 192){
                    field(Pathfinder.class, "lastRefreshTime").setLong(pathfinder, 0);
                    Events.fire(Trigger.afterGameUpdate);
                }
                // A part that isn't built stays planned a while, which keeps the next from being planned.
                if(tick == held) data.plans.clear();
                Time.update();
                ai.update();
                if(core == null){
                    StringJoiner items = new StringJoiner(",", "[", "]");
                    if(data.hasCore()) for(Item item : content.items()) items.add("" + data.core().items.get(item));
                    core = items.toString();
                }
                if(tick % 2 == 0) pass();
                ticks.add("[" + get(ai, "calculating") + "," + get(ai, "calcCount") + "," + get(ai, "totalCalcs") + "," + ((IntSet)get(ai, "path")).size + ","
                    + ((IntSet)get(ai, "calcPath")).size + "," + get(ai, "foundPath") + "]");
                if(!data.plans.isEmpty() && tick >= held){
                    StringJoiner plans = new StringJoiner(",", "[", "]");
                    // Every other part is built, for the next ones to fit around.
                    boolean build = found++ % 2 == 0;
                    for(BlockPlan plan : data.plans){
                        plans.add(quote(plan.block.name) + "," + plan.x + "," + plan.y + "," + plan.rotation + "," + configName(plan.config));
                        if(build) world.tile(plan.x, plan.y).setBlock(plan.block, team, plan.rotation);
                    }
                    if(build) data.plans.clear();
                    else held = tick + 40;
                    finds.add("[" + tick + "," + build + "," + plans + "]");
                    Mathf.rand.setSeed(1000 + tick);
                }
            }
            Time.delta = 1f;
            int rand = Mathf.rand.nextInt();
            data.plans.clear();
            int[] way = ((IntSet)get(ai, "path")).iterator().toArray().toArray();
            Arrays.sort(way);
            StringJoiner tries = new StringJoiner(",", "[", "]");
            if(n == 0 || n == 5){
                Seq<BaseRegistry.BasePart> all = new Seq<>();
                all.addAll(bases.cores).addAll(bases.parts);
                for(Item item : content.items()) all.addAll(bases.forResource(item));
                for(Liquid liquid : content.liquids()) all.addAll(bases.forResource(liquid));
                for(int i = 0; i < (n == 0 ? 2500 : 700); i++){
                    Mathf.rand.setSeed(5000 + i);
                    BaseRegistry.BasePart part = all.get(i % 5 == 0 ? Mathf.random(all.size - 1) : bases.cores.size + Mathf.random(all.size - 1 - bases.cores.size));
                    int at = n == 0 ? way[Mathf.random(way.length - 1)] : Point2.pack(24, 24);
                    int spread = n == 0 ? 8 : 14;
                    int x = i % 2 == 0 ? Mathf.random(w.w - 1) : Point2.x(at) + Mathf.random(-spread, spread), y = i % 2 == 0 ? Mathf.random(w.h - 1) : Point2.y(at) + Mathf.random(-spread, spread);
                    boolean placed = (boolean)call(ai, "tryPlace", new Class<?>[]{BaseRegistry.BasePart.class, int.class, int.class}, part, x, y);
                    tries.add(placed ? "" + data.plans.size : "0");
                    if(placed) tries.add("" + data.plans.first().x).add("" + data.plans.first().y);
                    data.plans.clear();
                }
            }
            // Parts of one block, for what no real part shows: a payload block's neighbours, and centers of any kind.
            StringJoiner made = new StringJoiner(",", "[", "]");
            if(n == 5){
                Rand gen = new Rand(77);
                Block[] kinds = {Blocks.payloadConveyor, Blocks.payloadRouter, Blocks.groundFactory, Blocks.additiveReconstructor, Blocks.duo};
                for(int i = 0; i < 500; i++){
                    int kind = i % kinds.length, w2 = gen.random(1, 16), h2 = gen.random(1, 16), sx = gen.random(0, 15), sy = gen.random(0, 15), rot = gen.random(0, 3);
                    Schematic schem = new Schematic(Seq.with(new Schematic.Stile(kinds[kind], sx, sy, null, (byte)rot)), new StringMap(), w2, h2);
                    BaseRegistry.BasePart part = new BaseRegistry.BasePart(schem);
                    part.centerX = gen.random(-4, 18);
                    part.centerY = gen.random(-4, 18);
                    Mathf.rand.setSeed(9000 + i);
                    boolean placed = (boolean)call(ai, "tryPlace", new Class<?>[]{BaseRegistry.BasePart.class, int.class, int.class}, part, 32, 32);
                    made.add(kind + "," + w2 + "," + h2 + "," + sx + "," + sy + "," + rot + "," + part.centerX + "," + part.centerY + ","
                        + (placed ? data.plans.first().x + "," + data.plans.first().y + "," + data.plans.first().rotation : "false,0,0"));
                    data.plans.clear();
                }
            }
            // The units its cores make: when, and where. Making one draws random numbers before its core is picked.
            Block madeAt = data.hasCore() ? data.core().block : Blocks.coreShard;
            Mathf.rand.setSeed(60 + n);
            ((mindustry.world.blocks.storage.CoreBlock)madeAt).unitType.create(team);
            Rand after = new Rand(60 + n);
            int draws = 0;
            while(after.getState(0) != Mathf.rand.getState(0) || after.getState(1) != Mathf.rand.getState(1)){
                after.nextLong();
                if(++draws > 1000) throw new IllegalStateException("too many draws");
            }
            StringJoiner units = new StringJoiner(",", "[", "]");
            state.rules.teams.get(team).aiCoreSpawn = true;
            for(int tick = 0; tick < new int[]{1460, 20, 1100, 5, 5, 1}[n]; tick++){
                // The editor's cores make none.
                state.rules.editor = n == 2 && tick < 10;
                Time.update();
                ai.update();
                data.plans.clear();
                Groups.unit.each(u -> u.team == team, u -> {
                    units.add("[" + quote(u.type.name) + "," + bits(u.x) + "," + bits(u.y) + "]");
                    // Counted, but out of the way.
                    Groups.unit.remove(u);
                });
                units.add("" + data.countType(UnitTypes.alpha));
            }
            state.set(GameState.State.menu);
            out.add("{" + w.json() + ",\"tier\":" + state.rules.teams.get(team).buildAiTier + ",\"core\":" + core + ",\"ticks\":" + ticks + ",\"finds\":" + finds + ",\"rand\":" + rand + ",\"way\":" + ints(way) + ",\"tries\":" + tries + ",\"made\":" + made + ",\"draws\":" + draws + ",\"units\":" + units + "}");
        }
        return out.toString();
    }
}
