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
import mindustry.gen.*;
import mindustry.net.*;
import mindustry.world.*;
import mindustry.world.blocks.environment.*;
import mindustry.world.meta.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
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
        final String[] floors;
        final int[] floor, wall;
        final java.util.List<Object[]> builds = new ArrayList<>(); // block name, x, y, team
        final java.util.List<Object[]> edits = new ArrayList<>(); // block name, x, y, team
        final java.util.List<int[]> spawns = new ArrayList<>();
        boolean coreCapture;

        W(String name, int w, int h, String... floors){
            this.name = name;
            this.w = w;
            this.h = h;
            this.floors = floors;
            floor = new int[w * h];
            wall = new int[w * h];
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
                if(wall[i] == 1) tile.setBlock(Blocks.stoneWall);
            }
            for(int[] s : spawns) tiles.getn(s[0], s[1]).setOverlay(Blocks.spawn);
            for(Object[] b : builds) put(b);
            world.endMapLoad();
            call(Vars.pathfinder, "stop", new Class<?>[0]);
            call(Vars.controlPath, "stop", new Class<?>[0]);
            runPosted();
        }

        void put(Object[] b){
            world.tile((int)b[1], (int)b[2]).setBlock(content.block((String)b[0]), Team.get((int)b[3]));
        }

        String json(){
            StringJoiner f = new StringJoiner(",", "[", "]");
            for(String s : floors) f.add(quote(s));
            StringJoiner s = new StringJoiner(",", "[", "]");
            for(int[] p : spawns) s.add(ints(p));
            return "\"name\":" + quote(name) + ",\"w\":" + w + ",\"h\":" + h + ",\"coreCapture\":" + coreCapture
                + ",\"floors\":" + f + ",\"floor\":" + ints(floor) + ",\"wall\":" + ints(wall) + ",\"spawns\":" + s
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
}
