// Rodustry: original file (GPL-3.0).
// The Java side of the parity harness (docs/PLAN.md, M2). tools/parity/run.sh copies this into upstream Mindustry's
// own tests module and runs it there, so it starts Mindustry headless the way Mindustry's tests do. It runs every
// scenario in RODUSTRY_SCENARIOS (parity/scenarios/*.json) in real Mindustry and writes each one's digest to
// RODUSTRY_OUT/<name>.json, which tools/parity compares with the Luau port's digest of the same scenario.
// parity/README.md has the format of a scenario and of a digest; tools/parity/lib.luau is the same run in the port.
//
// Mindustry isn't deterministic as it stands, so this holds still what isn't part of its rules:
// - The clock. run.sh compiles a copy of Arc's Time whose nanos() and millis() read Time.nanoClock, which stands still
//   within a frame and moves 1/60 s between them. So nothing depends on how fast this machine is.
// - The threads. The pathfinder's, the control pathfinder's and the fog's bodies run on this thread between frames, to
//   completion, each as often as its own update interval lets it (betweenFrames below). The physics and avoidance
//   processes need nothing: AsyncCore's begin() and end() wait for them.
// - Randomness. Mathf.rand and logic's own Rand are seeded for each scenario ("seed"), and lightning's seeds and entity
//   ids start at 0.
//
// Environment, for finding out why two digests differ:
// - RODUSTRY_REVERSE=1 runs the scenarios in reverse order, to show that none depends on another.
// - RODUSTRY_FIELDS=<file> also writes the plain fields of each block's building there: parity/fields.json.
// - RODUSTRY_TRACE=1 also writes <name>.rand.txt: each number drawn from Mathf.rand, by tick, and the code that drew it.
package rodustry;

import arc.*;
import arc.backend.headless.*;
import arc.files.*;
import arc.math.*;
import arc.math.geom.*;
import arc.mock.*;
import arc.struct.*;
import arc.util.*;
import arc.util.io.*;
import arc.util.pooling.*;
import arc.util.serialization.*;
import mindustry.*;
import mindustry.ai.*;
import mindustry.ai.types.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.ctype.*;
import mindustry.entities.*;
import mindustry.entities.bullet.*;
import mindustry.entities.units.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.game.Teams.*;
import mindustry.gen.*;
import mindustry.input.*;
import mindustry.io.*;
import mindustry.logic.LAccess;
import mindustry.logic.Senseable;
import mindustry.net.*;
import mindustry.type.*;
import mindustry.world.*;
import mindustry.world.blocks.environment.*;
import org.junit.jupiter.api.*;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.DataOutput;
import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.nio.file.Path;
import java.util.*;
import java.util.concurrent.*;
import java.util.function.*;
import java.util.zip.InflaterInputStream;

import static mindustry.Vars.*;

public class ParityRun{
    static final Map<String, Supplier<Object>> METRICS = new LinkedHashMap<>();

    static{
        METRICS.put("wave", () -> state.wave);
        METRICS.put("wavetime", () -> state.wavetime);
        METRICS.put("enemies", () -> state.enemies);
        METRICS.put("updateId", () -> state.updateId);
        METRICS.put("gameOver", () -> state.gameOver);
        // Each entity takes the next number as it's made: one made too many or too few shows here first.
        METRICS.put("lastId", () -> {
            try{
                return field(EntityGroup.class, "lastId").getInt(null);
            }catch(IllegalAccessException e){
                throw new RuntimeException(e);
            }
        });
        METRICS.put("refused", () -> ParityRun.refused);
        METRICS.put("time", () -> Time.time);
        METRICS.put("units", () -> Groups.unit.size());
        METRICS.put("buildings", () -> Groups.build.size());
        METRICS.put("bullets", () -> Groups.bullet.size());
        // The global random source's two seeds, in hex: equal only when both sides drew the same numbers in the same order.
        METRICS.put("rand", () -> String.format("%016x,%016x", Mathf.rand.getState(0), Mathf.rand.getState(1)));
        METRICS.put("cores", ParityRun::cores);
        METRICS.put("builds", ParityRun::builds);
        METRICS.put("unitList", ParityRun::unitList);
        METRICS.put("bulletList", ParityRun::bulletList);
        METRICS.put("statuses", ParityRun::statuses);
        METRICS.put("players", ParityRun::players);
        METRICS.put("fires", ParityRun::fires);
        METRICS.put("puddles", ParityRun::puddles);
        METRICS.put("weather", ParityRun::weather);
        METRICS.put("blocks", ParityRun::blocks);
        METRICS.put("game", ParityRun::game);
        METRICS.put("plans", ParityRun::plans);
        METRICS.put("campaign", ParityRun::campaign);
        METRICS.put("bases", ParityRun::bases);
        METRICS.put("objectives", ParityRun::objectives);
        METRICS.put("journey", ParityRun::journey);
        METRICS.put("trade", ParityRun::trade);
    }

    /** The clock, in frames. It starts well past 0, where upstream's "time of the last ..." fields do. */
    static long frame = 60L * 60 * 60 * 1000;
    /** How many ticks each frame of the scenario is: upstream's server takes up to maxDeltaServer at once. */
    static int step = 1;
    /** The scenario's: its one step, or those of its updates, over and over. */
    static int[] steps = {1};
    /** What the clock's next reading gives instead, once; see betweenFrames(). -1 for none. */
    static volatile long nextNanos = -1;
    /** The thread that nextNanos is for. Tasks on Vars.mainExecutor read the clock too, and may still be running. */
    static volatile Thread nextReader;

    /** The scenario's units, in the order it made them, which "unit" in an action counts from 0. */
    static final List<Unit> placed = new ArrayList<>();
    /** Who joined, by the "player" action. */
    static final List<Player> players = new ArrayList<>();
    /** What each of them, by when they joined, holds down and points at: what their game would send. */
    static final Map<Integer, Jval> held = new HashMap<>();
    /** Each game over of the scenario: the winning team and the update it came in. */
    static final List<Object> overs = new ArrayList<>();
    /** The calls so far that threw, by name. */
    static final List<Object> refused = new ArrayList<>();
    /** What a build's, unit's or bullet's record adds, by block name, unit type name or "bullet". */
    static final Map<String, List<String>> probes = new HashMap<>();

    /** The scenario running, and how many times its game was saved and loaded. */
    static String playing;
    static int reloads;

    /** The trace of the scenario running, or null. */
    static StringBuilder trace;

    /** Mathf.rand, when it is traced: every kind of draw goes through nextLong(). */
    static class TracedRand extends Rand{
        @Override
        public long nextLong(){
            if(trace != null){
                StackTraceElement[] stack = new Throwable().getStackTrace();
                trace.append(' ');
                int shown = 0;
                for(StackTraceElement e : stack){
                    if(e.getClassName().startsWith("arc.math.") || e.getClassName().startsWith("rodustry.ParityRun$Traced")) continue;
                    trace.append(' ').append(e.getFileName()).append(':').append(e.getLineNumber());
                    if(++shown == 4) break;
                }
                trace.append('\n');
            }
            return super.nextLong();
        }
    }

    static long lastInvalidCheck, lastPathfind, lastControlPathfind;

    @Test
    public void run() throws Throwable{
        String scenarios = System.getenv("RODUSTRY_SCENARIOS");
        String out = System.getenv("RODUSTRY_OUT");
        if(scenarios == null || out == null) throw new IllegalStateException("set RODUSTRY_SCENARIOS and RODUSTRY_OUT");

        Path outDir = Paths.get(out);
        java.nio.file.Files.createDirectories(outDir);
        List<Path> files = new ArrayList<>();
        try(var stream = java.nio.file.Files.list(Paths.get(scenarios))){
            stream.filter(p -> p.toString().endsWith(".json")).forEach(files::add);
        }
        Collections.sort(files);
        if("1".equals(System.getenv("RODUSTRY_REVERSE"))) Collections.reverse(files);
        if(files.isEmpty()) throw new IllegalStateException("no scenarios in " + scenarios);

        Time.nanoClock = () -> {
            if(Thread.currentThread() != nextReader) return now();
            long next = nextNanos;
            nextNanos = -1;
            return next != -1 ? next : now();
        };
        launch();
        if(System.getenv("RODUSTRY_FIELDS") != null) writeFields(Paths.get(System.getenv("RODUSTRY_FIELDS")));
        boolean tracing = "1".equals(System.getenv("RODUSTRY_TRACE"));
        if(tracing) Mathf.rand = new TracedRand();

        StringBuilder failures = new StringBuilder();
        for(Path file : files){
            String name = file.getFileName().toString().replaceAll("\\.json$", "");
            Jval scenario = Jval.read(new String(java.nio.file.Files.readAllBytes(file), StandardCharsets.UTF_8));
            try{
                if(tracing) trace = new StringBuilder();
                String digest = runScenario(name, scenario);
                if(tracing) java.nio.file.Files.write(outDir.resolve(name + ".rand.txt"), trace.toString().getBytes(StandardCharsets.UTF_8));
                java.nio.file.Files.write(outDir.resolve(name + ".json"), digest.getBytes(StandardCharsets.UTF_8));
            }catch(Throwable t){
                failures.append(name).append(": ").append(Strings.getStackTrace(t)).append('\n');
            }
        }
        if(failures.length() > 0){
            // Gradle keeps a test's output to itself; run.sh prints this.
            java.nio.file.Files.write(outDir.resolve("failures.txt"), failures.toString().getBytes(StandardCharsets.UTF_8));
            throw new RuntimeException(failures.toString());
        }
    }

    /** The plain fields that each block's building adds to Building's, by block: what a made-up world probes (fuzz.luau). */
    static void writeFields(Path file) throws Exception{
        List<String> lines = new ArrayList<>();
        for(Block block : content.blocks()){
            if(!block.hasBuilding()) continue;
            List<String> names = new ArrayList<>();
            for(Class<?> c = block.newBuilding().getClass(); c != Building.class; c = c.getSuperclass()){
                for(Field f : c.getDeclaredFields()){
                    Class<?> t = f.getType();
                    boolean plain = (t.isPrimitive() && t != char.class) || t.isEnum() || t == String.class || t == Team.class || t == Point2.class || t == Vec2.class ||
                        t == ItemStack.class || t == int[].class || t == float[].class || t == boolean[].class || t == IntSeq.class ||
                        t == FloatSeq.class || Content.class.isAssignableFrom(t) || Building.class.isAssignableFrom(t) || Unitc.class.isAssignableFrom(t);
                    if(plain && !f.isSynthetic() && !Modifier.isStatic(f.getModifiers())) names.add(quote(f.getName()));
                }
            }
            lines.add(quote(block.name) + ": [" + String.join(", ", names) + "]");
        }
        java.nio.file.Files.write(file, ("{\n" + String.join(",\n", lines) + "\n}\n").getBytes(StandardCharsets.UTF_8));
    }

    /**
     * Makes a static set of buildings iterate in the order they were added. Upstream's iterates by identity hash, which
     * is arbitrary: the order of a building's proximity, and so who gets its items first, differs from run to run.
     */
    static void inOrder(Class<?> type, String name){
        try{
            // Its own initializer first, or it would overwrite this. Reflection alone can't set a static final field.
            Class.forName(type.getName(), true, type.getClassLoader());
            Class<?> unsafeType = Class.forName("sun.misc.Unsafe");
            Field instance = unsafeType.getDeclaredField("theUnsafe");
            instance.setAccessible(true);
            Object unsafe = instance.get(null);
            Field field = type.getDeclaredField(name);
            Object base = unsafeType.getMethod("staticFieldBase", Field.class).invoke(unsafe, field);
            long offset = (long)unsafeType.getMethod("staticFieldOffset", Field.class).invoke(unsafe, field);
            unsafeType.getMethod("putObjectVolatile", Object.class, long.class, Object.class).invoke(unsafe, base, offset, new OrderedSet<Building>());
            field.setAccessible(true);
            if(!(field.get(null) instanceof OrderedSet)) throw new RuntimeException("still upstream's set");
        }catch(ReflectiveOperationException e){
            throw new RuntimeException(type + "." + name, e);
        }
    }

    /**
     * Makes what an assembler holds iterate by the contents' types and ids. Upstream's iterates by identity hash, so what
     * it saves differs from run to run.
     */
    static void inOrder(PayloadSeq held){
        try{
            Field field = field(PayloadSeq.class, "payloads");
            @SuppressWarnings("unchecked")
            ObjectIntMap<UnlockableContent> upstreams = (ObjectIntMap<UnlockableContent>)field.get(held);
            if(upstreams.getClass() != ObjectIntMap.class) return;
            ObjectIntMap<UnlockableContent> map = new ObjectIntMap<>(){
                @Override
                public Entries<UnlockableContent> entries(){
                    Seq<Entry<UnlockableContent>> all = new Entries<>(this).toArray();
                    all.sort(Structs.comps(Structs.comparingInt(e -> e.key.getContentType().ordinal()), Structs.comparingInt(e -> e.key.id)));
                    return new Entries<>(this){
                        int at = 0;

                        @Override
                        public boolean hasNext(){
                            return at < all.size;
                        }

                        @Override
                        public Entry<UnlockableContent> next(){
                            return all.get(at++);
                        }
                    };
                }
            };
            map.putAll(upstreams);
            field.set(held, map);
        }catch(ReflectiveOperationException e){
            throw new RuntimeException(e);
        }
    }

    /** Starts Mindustry headless, as upstream's ApplicationTests does, then stops its loop so this thread steps it. */
    static void launch() throws Throwable{
        boolean[] begins = {false};
        Throwable[] error = {null};

        ApplicationCore core = new ApplicationCore(){
            @Override
            public void setup(){
                try{
                    Core.settings.setDataDirectory(new Fi(java.nio.file.Files.createTempDirectory("rodustry-parity").toFile()));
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
                // As ServerLauncher does. A team whose rules let it build its bases takes them from these.
                bases.load();
                inOrder(Building.class, "tmpTiles");
                inOrder(Tile.class, "tileSet");
                Events.on(GameOverEvent.class, e -> overs.add(e.winner.name + " at " + state.updateId));
            }

            @Override
            public void init(){
                super.init();
                begins[0] = true;
                // Ends the headless loop at its next sleep, so it never updates the game on its own thread.
                Thread.currentThread().interrupt();
            }
        };

        Application app = new HeadlessApplication(core, t -> {
            if(!begins[0]) error[0] = t;
        });

        while(!begins[0]){
            if(error[0] != null) throw error[0];
            Thread.sleep(10);
        }
        // Wait for the loop thread to reach its sleep and stop.
        app.getMainThread().join();

        // Each frame is 1/60 s, or as many as the scenario's step, which Logic adds to state.tick.
        Core.graphics = new MockGraphics(){
            @Override
            public float getDeltaTime(){
                return step / 60f;
            }
        };
    }

    static long now(){
        return frame * 1_000_000_000L / 60L;
    }

    static String runScenario(String name, Jval scenario) throws Exception{
        Jval map = scenario.get("map");
        int ticks = scenario.getInt("ticks", 0);
        int sample = scenario.getInt("sample", 0);
        boolean travels = map == null && scenario.get("sector") != null;
        if(map == null && !travels || ticks <= 0 || sample <= 0) throw new IllegalArgumentException(name + ": needs map or sector, ticks and sample");
        Jval length = scenario.get("step");
        steps = length != null && length.isArray() ? new int[length.asArray().size] : new int[]{scenario.getInt("step", 1)};
        if(length != null && length.isArray()) for(int i = 0; i < steps.length; i++) steps[i] = length.asArray().get(i).asInt();
        for(int one : steps) if(one < 1 || one > maxDeltaServer) throw new IllegalArgumentException(name + ": a step of " + one);
        step = steps[0];
        List<String> metrics = new ArrayList<>();
        for(Jval m : scenario.get("metrics").asArray()){
            if(!METRICS.containsKey(m.asString())) throw new IllegalArgumentException(name + ": unknown metric " + m.asString());
            metrics.add(m.asString());
        }

        playing = name;
        reloads = 0;
        logic.reset();
        // What was posted for a next frame that never came.
        runPosted();
        // A pooled entity draws its random fields when it's made and when it's freed, so none carries over, nor waits to
        // be freed.
        Groups.updatePooling();
        ((ObjectMap<?, ?>)field(Pools.class, "typePools").get(null)).clear();
        // Each scenario starts at game time 0, whatever ran before it in this JVM, and an hour of clock after it, so no
        // interval upstream measures in real time carries over. The hour starts on a whole minute, since where a player's
        // unit is between two snapshots goes by milliseconds, which three frames in a row round each their own way.
        Time.setInternalTime(scenario.getInt("clock", 0));
        Time.setDeltaProvider(() -> step);
        frame = (frame / (60 * 60) + 1 + 60) * 60 * 60;
        field(EntityGroup.class, "lastId").setInt(null, 0);
        Mathf.rand.setSeed(scenario.getInt("seed", 1));
        // Two more sources of random numbers outlive a world: lightning's counter and logic's "rand".
        field(Lightning.class, "lastSeed").setInt(null, 0);
        mindustry.logic.GlobalVars.rand.setSeed(scenario.getInt("seed", 1));
        // What regen projectors had yet to mend, by position, and how far the maps they and Damage go through have grown:
        // with a table that has, the order is another one.
        ((IntFloatMap)field(mindustry.world.blocks.defense.RegenProjector.class, "mendMap").get(null)).clear(51);
        field(mindustry.world.blocks.defense.RegenProjector.class, "lastUpdateFrame").setLong(null, -1);
        // The furthest that a node reached, of all that were ever built: how far a new block looks for nodes to link to.
        field(mindustry.world.blocks.power.PowerNode.class, "maxRange").setFloat(null, 0f);
        ((IntFloatMap)field(Damage.class, "damages").get(null)).clear(51);
        placed.clear();
        players.clear();
        held.clear();
        overs.clear();
        refused.clear();
        probes.clear();
        Jval probe = scenario.get("probe");
        if(probe != null){
            for(var entry : probe.asObject()){
                List<String> paths = new ArrayList<>();
                for(Jval path : entry.value.asArray()) paths.add(path.asString());
                probes.put(entry.key, paths);
            }
        }

        Rules rules = new Rules();
        setRules(rules, scenario.get("rules"));
        state.rules = rules;
        if(scenario.get("sector") != null) setSector(rules, scenario.get("sector"));

        if(travels){
            beginJourney();
            travel(null, sector(scenario.get("sector")));
        }else{
            if(map.get("file") != null){
                loadFile(scenario, map);
            }else{
                loadMap(name, scenario, map);
            }
            stopThreads();
        }

        // Configs and contents, now that every building is there to be linked to.
        if(scenario.get("blocks") != null){
            for(Jval b : scenario.get("blocks").asArray()) eachPlace(b, (x, y) -> fill(b, x, y));
        }

        if(!travels) logic.play();

        // After play(), which empties the cores to put the loadout in.
        if(scenario.get("cores") != null){
            for(Jval c : scenario.get("cores").asArray()){
                var core = team(c).core();
                core.items.clear();
                addItems(core, c.get("items"));
            }
        }
        if(scenario.get("units") != null){
            for(Jval u : scenario.get("units").asArray()) spawnUnit(u);
        }

        Map<Integer, List<Jval>> actions = new HashMap<>();
        if(scenario.get("actions") != null){
            for(Jval a : scenario.get("actions").asArray()){
                int tick = a.getInt("tick", 0);
                if(tick < 1 || tick > ticks) throw new IllegalArgumentException("an action at tick " + tick);
                actions.computeIfAbsent(tick, t -> new ArrayList<>()).add(a);
            }
        }

        StringBuilder out = new StringBuilder();
        out.append("{\"scenario\": ").append(quote(name)).append(", \"samples\": [\n");
        sample(out, 0, metrics);
        for(int tick = 1; tick <= ticks; tick++){
            if(trace != null) trace.append("tick ").append(tick).append('\n');
            for(Jval action : actions.getOrDefault(tick, List.of())) act(action);
            for(int i = 0; i < players.size(); i++) if(tick % 4 == 0 && held.get(i) != null) snapshot(players.get(i), held.get(i));
            step = steps[(tick - 1) % steps.length];
            step();
            if(tick % sample == 0){
                out.append(",\n");
                sample(out, tick, metrics);
            }
        }
        out.append("\n]}\n");
        stopThreads();
        return out.toString();
    }

    //region the frame

    /** One frame, as the dedicated server's loop runs it (HeadlessApplication.mainLoop, ServerLauncher.init). */
    static void step() throws Exception{
        frame += step;
        runPosted();
        Time.updateGlobal();
        asyncCore.begin();
        logic.update();
        asyncCore.end();
        betweenFrames();
    }

    /** Core.app.post()'s tasks, which the application runs at the start of the next frame. */
    static void runPosted() throws Exception{
        ((TaskQueue)field(HeadlessApplication.class, "runnables").get(Core.app)).run();
    }

    /** Ends the threads a world load starts, before the game plays, so their bodies run only in betweenFrames(). */
    static void stopThreads() throws Exception{
        for(Object owner : new Object[]{pathfinder, controlPath}){
            // The field stays set: the pathfinders start a thread only where there is none.
            Thread thread = (Thread)field(owner.getClass(), "thread").get(owner);
            if(thread != null && thread.isAlive()){
                thread.interrupt();
                thread.join();
            }
        }
        // FogControl.update() starts its threads where there are none, and wakes them when there's work. These never
        // start, so waking them does nothing.
        field(FogControl.class, "staticFogThread").set(fogControl, new Thread());
        field(FogControl.class, "dynamicFogThread").set(fogControl, new Thread());
        waysInOrder();
        // Each world load makes new physics, whose worlds part units on the same spot by a Rand without a seed. The port's
        // is the layer's number.
        Object process = null;
        for(Object p : asyncCore.processes) if(p instanceof mindustry.async.PhysicsProcess) process = p;
        Object[] layers = (Object[])field(mindustry.async.PhysicsProcess.class, "physics").get(process);
        if(layers != null){
            for(int i = 0; i < layers.length; i++) ((Rand)field(layers[i].getClass(), "rand").get(layers[i])).setSeed(i);
        }
        lastPathfind = lastControlPathfind = Long.MIN_VALUE;
        // As run() starts it: its first check is a second later than its others.
        lastInvalidCheck = now() + 1_000_000_000L;
    }

    /** Whose number is the higher asked the control pathfinder for its way later. */
    static final Map<Object, Integer> asked = new IdentityHashMap<>();

    /** A set of the control pathfinder's requests for a way that goes by when they were asked, not by identity hash. */
    static class AskedSet extends ObjectSet<Object>{
        @Override
        protected int place(Object request){
            return (int)(asked.getOrDefault(request, 0) * 0x9E3779B97F4A7C15L >>> shift);
        }
    }

    /**
     * Makes the ways that a change of the map cuts off be worked out again in the order they were first asked for.
     * Upstream's sets iterate by identity hash, so whose way comes first, and what is there to go by meanwhile, differs
     * from run to run.
     */
    static void waysInOrder() throws Exception{
        asked.clear();
        field(ControlPathfinder.class, "invalidRequests").set(controlPath, new AskedSet());
        field(ControlPathfinder.class, "requestsToRecalculate").set(controlPath, new AskedSet());
        field(ControlPathfinder.class, "unitRequests").set(controlPath, new ObjectMap<Unit, Object>(){
            @Override
            public Object put(Unit unit, Object request){
                asked.put(request, asked.size() + 1);
                return super.put(unit, request);
            }

            @Override
            protected int place(Unit unit){
                return (int)(unit.id * 0x9E3779B97F4A7C15L >>> shift);
            }
        });
    }

    /**
     * One turn of each of upstream's threads. A pathfinder's run() works, sleeps its update interval and works again; an
     * interrupted thread's sleep throws at once, and run() returns there. So one call on an interrupted thread is one
     * turn. Pathfinder's interval is 16 ms, less than a frame: a turn each frame. ControlPathfinder's is 33 ms: a turn
     * every second frame.
     */
    static void betweenFrames() throws Exception{
        if(now() - lastPathfind >= 16_000_000L || lastPathfind == Long.MIN_VALUE){
            lastPathfind = now();
            Thread.currentThread().interrupt();
            pathfinder.run();
            Thread.interrupted();
        }
        if(now() - lastControlPathfind >= 33_000_000L || lastControlPathfind == Long.MIN_VALUE){
            lastControlPathfind = now();
            // run() keeps the time of its last check for invalid paths (one a second) in a local that starts as the
            // clock's first reading plus a second. Reading the kept time less a second puts it back.
            nextReader = Thread.currentThread();
            nextNanos = lastInvalidCheck - 1_000_000_000L;
            Thread.currentThread().interrupt();
            controlPath.run();
            Thread.interrupted();
            nextNanos = -1;
            if(Time.nanosToMillis(now()) - Time.nanosToMillis(lastInvalidCheck) > 1000) lastInvalidCheck = now();
        }
        if(field(FogControl.class, "fog").get(fogControl) != null){
            if(((LongSeq)field(FogControl.class, "staticEvents").get(fogControl)).size > 0){
                method(FogControl.class, "updateStatic").invoke(fogControl);
            }
            if(((LongSeq)field(FogControl.class, "dynamicEvents").get(fogControl)).size > 0){
                method(FogControl.class, "updateDynamic", Bits.class).invoke(fogControl, new Bits(256));
            }
        }
    }

    //endregion
    //region the world

    interface Place{
        void get(int x, int y) throws Exception;
    }

    /** Calls `place` for each origin of a placement: "x" and "y", or every step from there to "x2" and "y2". */
    static void eachPlace(Jval p, Place place) throws Exception{
        int x = p.getInt("x", 0), y = p.getInt("y", 0);
        int x2 = p.getInt("x2", x), y2 = p.getInt("y2", y);
        int step = p.get("block") != null && !p.getString("block").equals("air") ? block(p.getString("block")).size : 1;
        for(int ty = y; ty <= y2; ty += step){
            for(int tx = x; tx <= x2; tx += step){
                place.get(tx, ty);
            }
        }
    }

    static void loadMap(String name, Jval scenario, Jval map) throws Exception{
        Tiles tiles = world.resize(map.getInt("width", 0), map.getInt("height", 0));
        world.beginMapLoad();
        tiles.fill();
        Floor floor = block(map.getString("floor", "stone")).asFloor();
        for(Tile tile : tiles){
            tile.setFloor(floor);
        }
        if(map.get("tiles") != null){
            for(Jval t : map.get("tiles").asArray()) setTile(t);
        }
        if(scenario.get("blocks") != null){
            for(Jval b : scenario.get("blocks").asArray()) eachPlace(b, (x, y) -> put(b, x, y));
        }
        world.endMapLoad();
    }

    /** One of Mindustry's own maps, as the server's "host" command loads it. The scenario's rules go over the map's. */
    static void loadFile(Jval scenario, Jval map) throws Exception{
        Fi file = Core.files.internal("maps/" + map.getString("file") + ".msav");
        mindustry.maps.Map loaded = MapIO.createMap(file, false);
        Gamemode mode = Gamemode.valueOf(map.getString("mode", "survival"));
        world.loadMap(loaded, loaded.applyRules(mode));
        state.rules = loaded.applyRules(mode);
        setRules(state.rules, scenario.get("rules"));
        Events.fire(new RulesLoadEvent(state.rules));
    }

    /** Saves the game and loads the save, as the server's "save" and "load" commands do, and goes on. */
    static void reload() throws Exception{
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        SaveIO.write(new FastDeflaterOutputStream(bytes), new SaveOptions());
        if("1".equals(System.getenv("RODUSTRY_SAVES"))){
            java.nio.file.Files.write(Paths.get(System.getenv("RODUSTRY_OUT"), playing + "." + ++reloads + ".msav"), bytes.toByteArray());
        }
        SaveIO.load(new InflaterInputStream(new ByteArrayInputStream(bytes.toByteArray())), world.context);
        state.rules.sector = null;
        state.set(GameState.State.playing);
        stopThreads();
    }

    /** A tile's floor, overlay and block, of no team. */
    static void setTile(Jval t) throws Exception{
        eachPlace(t, (x, y) -> {
            Tile tile = tile(x, y);
            if(t.get("floor") != null) tile.setFloor(block(t.getString("floor")).asFloor());
            if(t.get("overlay") != null) tile.setOverlay(block(t.getString("overlay")));
            if(t.get("block") != null) tile.setBlock(block(t.getString("block")));
        });
    }

    static void put(Jval b, int x, int y){
        tile(x, y).setBlock(block(b.getString("block")), team(b), b.getInt("rotation", 0));
    }

    /** The rest of a placement: its config, then what it holds, then fields set outright. */
    static void fill(Jval b, int x, int y) throws Exception{
        Building build = tile(x, y).build;
        if(b.get("config") != null) build.configured(null, value(b.get("config")));
        contents(build, b);
    }

    static void contents(Building build, Jval b) throws Exception{
        addItems(build, b.get("items"));
        if(b.get("liquids") != null){
            for(var e : b.get("liquids").asObject()) build.liquids.add(named(ContentType.liquid, e.key), e.value.asFloat());
        }
        if(b.get("ammo") != null){
            // As a conveyor or a unit would hand it over, one item at a time.
            if(b.get("ammo").isArray()){
                // [item, amount] each, where the order matters.
                for(var e : b.get("ammo").asArray()){
                    for(int i = 0; i < e.asArray().get(1).asInt(); i++) build.handleItem(build, named(ContentType.item, e.asArray().get(0).asString()));
                }
            }else{
                for(var e : b.get("ammo").asObject()){
                    for(int i = 0; i < e.value.asInt(); i++) build.handleItem(build, named(ContentType.item, e.key));
                }
            }
        }
        if(b.get("power") != null) build.power.status = b.get("power").asFloat();
        if(b.get("health") != null) build.health = b.get("health").asFloat();
        setFields(build, b.get("set"));
    }

    static void addItems(Building build, Jval items){
        if(items == null) return;
        for(var e : items.asObject()) build.items.add(named(ContentType.item, e.key), e.value.asInt());
    }

    static void spawnUnit(Jval u) throws Exception{
        UnitType type = unitType(u.getString("type"));
        Unit unit = type.spawn(team(u), u.getFloat("x", 0) * tilesize, u.getFloat("y", 0) * tilesize, u.getFloat("rotation", 0));
        placed.add(unit);
        order(unit, u);
    }

    /** What a unit is given or told: at its spawn, or later by the "unit" action. */
    static void order(Unit unit, Jval u) throws Exception{
        if(u.get("health") != null) unit.health = u.get("health").asFloat();
        if(u.get("shield") != null) unit.shield = u.get("shield").asFloat();
        if(u.get("items") != null){
            for(var e : u.get("items").asObject()) unit.addItem(named(ContentType.item, e.key), e.value.asInt());
        }
        if(u.get("status") != null){
            for(var e : u.get("status").asObject()) unit.apply(named(ContentType.status, e.key), e.value.asFloat());
        }
        if(u.get("payload") != null){
            for(Jval p : u.get("payload").asArray()){
                Object v = value(p);
                if(v instanceof UnitType t) ((Payloadc)unit).pickup(t.create(unit.team));
                else ((Payloadc)unit).addPayload(new mindustry.world.blocks.payloads.BuildPayload((Block)v, unit.team));
            }
        }
        if(u.get("plans") != null) plans(unit, u.get("plans"));
        if(u.get("mine") != null){
            unit.mineTile = tile(u.get("mine").asArray().get(0).asInt(), u.get("mine").asArray().get(1).asInt());
        }
        if(u.get("ai") != null){
            unit.controller((UnitController)Class.forName("mindustry.ai.types." + u.getString("ai")).getConstructor().newInstance());
        }
        if(u.get("command") != null || u.get("stance") != null || u.get("moveTo") != null || u.get("attack") != null){
            CommandAI ai = (CommandAI)unit.controller();
            if(u.get("command") != null){
                ai.command(named(ContentType.unitCommand, u.getString("command")));
            }
            if(u.get("stance") != null){
                for(Jval s : u.get("stance").asArray()){
                    ai.setStance(named(ContentType.unitStance, s.asString()));
                }
            }
            if(u.get("moveTo") != null) ai.commandPosition(point(u.get("moveTo")));
            if(u.get("attack") != null){
                Object target = value(u.get("attack"));
                ai.commandTarget(target instanceof Integer i ? placed.get(i) : (Teamc)target);
            }
        }
        setFields(unit, u.get("set"));
        // Where a player's unit is told to be, it goes back from, unless that is the last its client said.
        if(u.getBool("snap", false)) unit.snapInterpolation();
    }

    static void plans(Unit unit, Jval list) throws Exception{
        for(Jval p : list.asArray()){
            BuildPlan plan = p.getBool("breaking", false) ?
                new BuildPlan(p.getInt("x", 0), p.getInt("y", 0)) :
                new BuildPlan(p.getInt("x", 0), p.getInt("y", 0), p.getInt("rotation", 0), block(p.getString("block")));
            if(p.get("config") != null) plan.config = value(p.get("config"));
            unit.addBuild(plan);
        }
    }

    /** Runs what it is given at once, on the thread that asks. */
    static final ExecutorService inline = new AbstractExecutorService(){
        @Override public void execute(Runnable task){ task.run(); }
        @Override public void shutdown(){}
        @Override public List<Runnable> shutdownNow(){ return List.of(); }
        @Override public boolean isShutdown(){ return false; }
        @Override public boolean isTerminated(){ return false; }
        @Override public boolean awaitTermination(long timeout, TimeUnit unit){ return true; }
    };

    /**
     * What a player tells several units at once, by InputHandler's remote methods. Upstream works a formation out on
     * mainExecutor and its units go without until it is there, which depends on the machine. Here it is there at once.
     */
    static void orderUnits(Jval a){
        ExecutorService threads = mainExecutor;
        mainExecutor = inline;
        try{
            giveOrders(a);
        }finally{
            mainExecutor = threads;
        }
    }

    static void giveOrders(Jval a){
        Player player = Player.create();
        player.team(team(a));
        var list = a.get("units").asArray();
        int[] ids = new int[list.size];
        for(int i = 0; i < ids.length; i++) ids[i] = placed.get(list.get(i).asInt()).id;
        if(a.get("command") != null) InputHandler.setUnitCommand(player, ids, named(ContentType.unitCommand, a.getString("command")));
        if(a.get("stance") != null){
            for(Jval s : a.get("stance").asArray()){
                InputHandler.setUnitStance(player, ids, named(ContentType.unitStance, s.asString()), !a.getBool("off", false));
            }
        }
        boolean queue = a.getBool("queue", false);
        if(a.get("moveTo") != null) InputHandler.commandUnits(player, ids, null, null, point(a.get("moveTo")), queue, true);
        if(a.get("attack") != null){
            Object target = value(a.get("attack"));
            Unit unit = target instanceof Integer i ? placed.get(i) : null;
            InputHandler.commandUnits(player, ids, unit != null ? null : (Building)target, unit, null, queue, true);
        }
    }

    /**
     * The "player" action: who joins ("player" absent) or one that has, by when it joined. "unit" is the unit it takes;
     * without one, its core gives it one, as the game does.
     */
    static void player(Jval a) throws Exception{
        Player player;
        if(a.get("player") == null){
            player = Player.create();
            player.name = "player" + players.size();
            player.team(team(a));
            player.add();
            players.add(player);
        }else{
            player = players.get(a.getInt("player", 0));
        }
        if(a.get("unit") != null) player.unit(placed.get(a.getInt("unit", 0)));
        if(a.get("boosting") != null) player.boosting = a.getBool("boosting", false);
        if(a.get("plans") != null) plans(player.unit(), a.get("plans"));
        if(a.get("hold") != null) held.put(players.indexOf(player), a.get("hold"));
        if(a.getBool("leave", false)){
            held.remove(players.indexOf(player));
            player.remove();
        }
    }

    /** A connection to nobody: what the server would send goes nowhere. */
    static class NoConnection extends mindustry.net.NetConnection{
        NoConnection(){ super("nobody"); }
        @Override public void send(Object object, boolean reliable){}
        @Override public void close(){}
    }

    /**
     * What the player's game sends every four frames (NetClient.sync), by NetServer's own method for it: "to" is where the
     * player steers, "aim" where they point, "shoot", "boost" and "build" what they hold down, "mine" the tile they mine.
     */
    static void snapshot(Player player, Jval h) throws Exception{
        if(player.con == null) player.con = new NoConnection();
        boolean dead = player.dead();
        Unit unit = dead ? null : player.unit();
        float x = dead ? player.x : unit.x, y = dead ? player.y : unit.y;
        Vec2 way = new Vec2(), vel = new Vec2();
        if(!dead && h.get("to") != null){
            way.set(point(h.get("to"))).sub(x, y);
            vel.set(way).limit(unit.speed());
            way.limit(unit.speed() * 4f);
        }
        Vec2 aim = h.get("aim") != null ? point(h.get("aim")) : new Vec2(x, y);
        float rotation = dead ? 0f : h.get("aim") != null ? unit.angleTo(aim) : vel.isZero() ? unit.rotation : vel.angle();
        float baseRotation = unit instanceof Mechc m ? vel.isZero() ? m.baseRotation() : vel.angle() : 0f;
        arc.struct.Queue<BuildPlan> plans = null;
        if(unit != null && player.isBuilder()){
            plans = new arc.struct.Queue<>();
            for(BuildPlan plan : unit.plans) plans.addLast(plan);
        }
        Jval mine = h.get("mine");
        NetServer.clientSnapshot(player, player.con.lastReceivedClientSnapshot + 1, dead ? -1 : unit.id, dead,
            x + way.x, y + way.y, aim.x, aim.y, rotation, baseRotation, vel.x, vel.y,
            mine == null ? null : tile(mine.asArray().get(0).asInt(), mine.asArray().get(1).asInt()),
            h.getBool("boost", false), h.getBool("shoot", false), false, h.getBool("build", true), null, 0, plans, 0, 0, 0, 0);
    }

    /** One of a scenario's "actions", before its tick's update. */
    static void act(Jval a) throws Exception{
        String kind = a.getString("do", "");
        // A made-up world's: what it was for may be gone by now.
        if(a.getBool("ifThere", false) && tile(a.getInt("x", 0), a.getInt("y", 0)).build == null) return;
        switch(kind){
            case "place" -> {
                eachPlace(a, (x, y) -> put(a, x, y));
                eachPlace(a, (x, y) -> fill(a, x, y));
            }
            case "remove" -> eachPlace(a, (x, y) -> tile(x, y).remove());
            case "tile" -> setTile(a);
            case "config" -> build(a).configured(null, a.get("config") == null ? null : value(a.get("config")));
            case "build" -> contents(build(a), a);
            case "damage" -> build(a).damage(a.getFloat("amount", 0));
            case "kill" -> build(a).kill();
            case "rotate" -> {
                Building b = build(a);
                b.rotation = a.getInt("rotation", 0);
                b.updateProximity();
            }
            case "control" -> {
                // As a processor does.
                LAccess what = LAccess.valueOf(a.getString("what"));
                float p2 = a.getFloat("p2", 0), p3 = a.getFloat("p3", 0), p4 = a.getFloat("p4", 0);
                if(a.get("p1").isNumber()) build(a).control(what, a.get("p1").asFloat(), p2, p3, p4);
                else build(a).control(what, value(a.get("p1")), p2, p3, p4);
            }
            case "prop" -> {
                if(a.get("what").isObject()){
                    build(a).setProp((UnlockableContent)value(a.get("what")), a.get("value").asDouble());
                    return;
                }
                LAccess what = LAccess.valueOf(a.getString("what"));
                if(a.get("value").isNumber()) build(a).setProp(what, a.get("value").asFloat());
                else build(a).setProp(what, value(a.get("value")));
            }
            case "tap" -> {
                // With what stands there chosen, a player taps another building, or the one itself.
                if(a.get("on") == null) build(a).tapped();
                else if(value(a.get("on")) instanceof Building on) build(a).onConfigureBuildTapped(on);
            }
            case "aim" -> {
                // As a client's snapshot does.
                Player player = players.get(a.getInt("player", 0));
                player.shooting = a.getBool("shoot", false);
                if(!player.dead()){
                    player.unit().aim(a.getFloat("x", 0) * tilesize, a.getFloat("y", 0) * tilesize);
                    player.unit().isShooting = player.shooting;
                }
            }
            case "call" -> call(a);
            case "spawn" -> spawnUnit(a);
            case "unit" -> order(placed.get(a.getInt("unit", 0)), a);
            case "order" -> orderUnits(a);
            case "player" -> player(a);
            case "damageUnit" -> placed.get(a.getInt("unit", 0)).damage(a.getFloat("amount", 0));
            case "killUnit" -> placed.get(a.getInt("unit", 0)).kill();
            case "rules" -> setRules(state.rules, a.get("rules"));
            case "runWave" -> logic.runWave();
            case "wave" -> state.wave = a.getInt("wave", 1);
            case "countdown" -> state.wavetime = a.getFloat("ticks", 0);
            case "sectorDamage" -> mindustry.maps.SectorDamage.apply(a.getFloat("amount", 0));
            case "killUnits" -> {
                Team team = team(a);
                for(Unit unit : Groups.unit.copy(new Seq<>())) if(unit.team == team) unit.kill();
            }
            case "bullet" -> content.bullet(a.getInt("bullet", 0)).create(null, team(a), a.getFloat("x", 0) * tilesize,
                a.getFloat("y", 0) * tilesize, a.getFloat("rotation", 0));
            case "areaDamage" -> Damage.damage(a.get("team") == null ? null : team(a), a.getFloat("x", 0) * tilesize,
                a.getFloat("y", 0) * tilesize, a.getFloat("radius", 0) * tilesize, a.getFloat("amount", 0), a.getBool("complete", false));
            case "lightning" -> Lightning.create(team(a), arc.graphics.Color.white, a.getFloat("amount", 0),
                a.getFloat("x", 0) * tilesize, a.getFloat("y", 0) * tilesize, a.getFloat("rotation", 0), a.getInt("length", 10));
            case "explosion" -> Damage.dynamicExplosion(a.getFloat("x", 0) * tilesize, a.getFloat("y", 0) * tilesize,
                a.getFloat("flammability", 0), a.getFloat("explosiveness", 0), a.getFloat("power", 0),
                a.getFloat("radius", 0) * tilesize, true);
            case "fire" -> Fires.create(tile(a.getInt("x", 0), a.getInt("y", 0)));
            case "puddle" -> Puddles.deposit(tile(a.getInt("x", 0), a.getInt("y", 0)), named(ContentType.liquid, a.getString("liquid")), a.getFloat("amount", 0));
            case "weather" -> ParityRun.<Weather>named(ContentType.weather, a.getString("weather"))
                .create(a.getFloat("intensity", 1), a.getFloat("duration", 600));
            case "travel" -> travel(null, sector(a));
            case "launch" -> launch(sector(a), a.get("resources"));
            case "destination" -> destination(sector(a));
            case "save" -> saves.saveSector(state.rules.sector);
            case "unlock" -> {
                for(Jval c : a.get("content").asArray()) ((UnlockableContent)value(c)).unlock();
            }
            case "turn" -> universe.runTurn();
            case "reload" -> reload();
            default -> throw new IllegalArgumentException("unknown action \"" + kind + "\"");
        }
    }

    /** One of InputHandler's static methods, by its name: what a player asks for, or what the server does with it. */
    static void call(Jval a) throws Exception{
        String name = a.getString("name");
        Seq<Method> methods = Seq.with(InputHandler.class.getDeclaredMethods());
        // what world processors call: setMapArea
        methods.addAll(mindustry.logic.LExecutor.class.getDeclaredMethods());
        for(Method method : methods){
            if(!method.getName().equals(name) || !Modifier.isStatic(method.getModifiers())) continue;
            Class<?>[] types = method.getParameterTypes();
            Object[] args = new Object[types.length];
            var given = a.get("args").asArray();
            for(int i = 0; i < types.length; i++){
                Jval v = given.get(i);
                args[i] = types[i] == float.class ? (Object)v.asFloat() : value(v);
            }
            try{
                method.invoke(null, args);
            }catch(InvocationTargetException e){
                // A server logs what a player's packet does wrong, and goes on.
                refused.add(name);
            }
            return;
        }
        throw new IllegalArgumentException("InputHandler has no " + name);
    }

    static Tile tile(int x, int y){
        Tile tile = world.tile(x, y);
        if(tile == null) throw new IllegalArgumentException("no tile at " + x + "," + y);
        return tile;
    }

    static Building build(Jval a){
        Building build = tile(a.getInt("x", 0), a.getInt("y", 0)).build;
        if(build == null) throw new IllegalArgumentException("no building at " + a.getInt("x", 0) + "," + a.getInt("y", 0));
        return build;
    }

    /** The content of that name; upstream's lookups give null for one that isn't there, which most calls take. */
    @SuppressWarnings("unchecked")
    static <T extends Content> T named(ContentType type, String name){
        Content found = content.getByName(type, name);
        if(found == null) throw new IllegalArgumentException("no " + type + " " + name);
        return (T)found;
    }

    static Block block(String name){
        return named(ContentType.block, name);
    }

    static UnitType unitType(String name){
        return named(ContentType.unit, name);
    }

    static Team team(Jval p){
        return team(p.getString("team", "sharded"));
    }

    static Team team(String name){
        for(Team team : Team.all) if(team.name.equals(name)) return team;
        throw new IllegalArgumentException("no team " + name);
    }

    /** A position in tiles, as world units. */
    static Vec2 point(Jval p){
        return new Vec2(p.asArray().get(0).asFloat() * tilesize, p.asArray().get(1).asFloat() * tilesize);
    }

    /** A config or a field's value: a plain one as it is, or an object naming what it is. */
    static Object value(Jval v){
        if(v.isNull()) return null;
        if(v.isBoolean()) return v.asBool();
        if(v.isString()) return v.asString();
        if(v.isNumber()) return v.asInt();
        var e = v.asObject().iterator().next();
        return switch(e.key){
            case "item" -> named(ContentType.item, e.value.asString());
            case "liquid" -> named(ContentType.liquid, e.value.asString());
            case "block" -> block(e.value.asString());
            case "unit" -> unitType(e.value.asString());
            case "command" -> named(ContentType.unitCommand, e.value.asString());
            case "status" -> named(ContentType.status, e.value.asString());
            case "team" -> team(e.value.asString());
            case "planet" -> named(ContentType.planet, e.value.asString());
            case "sector" -> named(ContentType.sector, e.value.asString());
            case "code" -> mindustry.world.blocks.logic.LogicBlock.compress(e.value.asString(), new Seq<>());
            case "float" -> e.value.asFloat();
            // A number for each item: SectorInfo's importRateCache.
            case "rates" -> {
                float[] rates = new float[content.items().size];
                for(var rate : e.value.asObject()) rates[((Item)named(ContentType.item, rate.key)).id] = rate.value.asFloat();
                yield rates;
            }
            case "build" -> tile(e.value.asArray().get(0).asInt(), e.value.asArray().get(1).asInt()).build;
            case "tile" -> tile(e.value.asArray().get(0).asInt(), e.value.asArray().get(1).asInt());
            case "vec" -> point(e.value);
            case "placed" -> placed.get(e.value.asInt());
            case "player" -> players.get(e.value.asInt());
            // Whom a player who takes a turret over controls.
            case "unitOf" -> tile(e.value.asArray().get(0).asInt(), e.value.asArray().get(1).asInt()).build
                instanceof mindustry.world.blocks.ControlBlock c && c.canControl() ? c.unit() : null;
            case "playerUnit" -> players.get(e.value.asInt()).unit();
            case "stance" -> named(ContentType.unitStance, e.value.asString());
            case "ids" -> {
                int[] ids = new int[e.value.asArray().size];
                for(int i = 0; i < ids.length; i++) ids[i] = placed.get(e.value.asArray().get(i).asInt()).id;
                yield ids;
            }
            case "positions" -> {
                int[] ints = new int[e.value.asArray().size];
                for(int i = 0; i < ints.length; i++){
                    var p = e.value.asArray().get(i).asArray();
                    ints[i] = Point2.pack(p.get(0).asInt(), p.get(1).asInt());
                }
                yield ints;
            }
            case "point" -> new Point2(e.value.asArray().get(0).asInt(), e.value.asArray().get(1).asInt());
            case "pos" -> Point2.pack(e.value.asArray().get(0).asInt(), e.value.asArray().get(1).asInt());
            case "ints" -> {
                int[] ints = new int[e.value.asArray().size];
                for(int i = 0; i < ints.length; i++) ints[i] = e.value.asArray().get(i).asInt();
                yield ints;
            }
            case "bytes" -> {
                byte[] bytes = new byte[e.value.asArray().size];
                for(int i = 0; i < bytes.length; i++) bytes[i] = (byte)e.value.asArray().get(i).asInt();
                yield bytes;
            }
            case "points" -> {
                Point2[] points = new Point2[e.value.asArray().size];
                for(int i = 0; i < points.length; i++){
                    var p = e.value.asArray().get(i).asArray();
                    points[i] = new Point2(p.get(0).asInt(), p.get(1).asInt());
                }
                yield points;
            }
            default -> throw new IllegalArgumentException("unknown kind of value \"" + e.key + "\"");
        };
    }

    //endregion
    //region rules and fields

    /** Makes the game a sector's, in a campaign that begins with it: what Control.playSector and Universe start from. */
    static void setSector(Rules rules, Jval values) throws Exception{
        Sector sector = sector(values);
        Planet planet = sector.planet;
        lockAll();
        for(Sector other : planet.sectors) other.info = new SectorInfo();
        field(Planet.class, "campaignStats").set(planet, new CampaignStats());
        planet.campaignRules = new CampaignRules();
        planet.applyDefaultRules(planet.campaignRules);
        if(values.get("difficulty") != null) planet.campaignRules.difficulty = Difficulty.valueOf(values.getString("difficulty"));
        setFields(planet.campaignRules, values.get("rules"));
        setFields(sector.info, values.get("info"));
        for(String name : new String[]{"seconds", "turn"}) field(Universe.class, name).setInt(universe, 0);
        for(String name : new String[]{"secondCounter", "turnCounter"}) field(Universe.class, name).setFloat(universe, 0f);
        rules.sector = sector;
        planet.applyRules(rules);
    }

    /** A sector by its preset, or by its planet and its id. */
    static Sector sector(Jval values){
        if(values.get("preset") != null) return ParityRun.<SectorPreset>named(ContentType.sector, values.getString("preset")).sector;
        return ParityRun.<Planet>named(ContentType.planet, values.getString("planet")).sectors.get(values.getInt("id", 0));
    }

    //endregion
    //region a campaign from sector to sector

    /** The saves of the campaign, which a server has none of. */
    static Saves saves;

    /** A campaign nobody has played yet. */
    static void beginJourney() throws Exception{
        if(saves == null){
            // Saves wants to load pictures of its slots.
            Core.assets = new arc.assets.AssetManager();
            // As Vars.loadSettings does: a sector's info names content.
            Core.settings.setJson(mindustry.io.JsonIO.json);
            saves = new Saves();
        }
        saves.resetSave();
        Core.settings.clear();
        saves.getSaveSlots().clear();
        for(Planet planet : content.planets()){
            for(Sector sector : planet.sectors) sector.save = null;
        }
        lockAll();
        universe.clearLoadoutInfo();
    }

    /** Takes back what an earlier scenario unlocked: of a block that is taken down, a campaign gives back what is unlocked. */
    static void lockAll(){
        for(ContentType type : ContentType.all){
            for(Content c : content.getBy(type)) if(c instanceof UnlockableContent u) u.clearUnlock();
        }
    }

    /**
     * Control.playSector's steps, but for the screens: a new game where the sector has no save, or else its save. What a
     * sector that was lost goes through is Control's alone, and errors here.
     */
    static void travel(Sector from, Sector to) throws Exception{
        if(saves.getCurrent() != null && state.isGame()){
            saves.getCurrent().save();
            saves.resetSave();
        }
        if(to.preset != null) to.preset.quietUnlock();
        to.planet.setLastSector(to);
        if(to.save == null || !to.info.hasCore && (to.planet.clearSectorOnLose || to.planet.campaignRules.clearSectorOnLose)){
            logic.reset();
            world.loadSector(to);
            state.rules.sector = to;
            to.info.origin = from;
            to.info.destination = from;
            to.info.attempts++;
            Events.fire(new RulesLoadEvent(state.rules));
            logic.play();
            saves.saveSector(to);
            Events.fire(new SectorLaunchEvent(to));
            Events.fire(Trigger.newGame);
        }else{
            if(!to.info.hasCore) throw new IllegalArgumentException("sector " + to.id + " was lost");
            logic.reset();
            to.save.load(world.makeSectorContext(to));
            state.rules.sector = to;
            state.rules.cloudColor = to.planet.landCloudColor;
            Events.fire(new RulesLoadEvent(state.rules, true));
        }
        state.set(GameState.State.playing);
        stopThreads();
    }

    /** PlanetDialog.launch's: the loadout and what it takes along come out of the sector that is played. */
    static void launch(Sector to, Jval resources) throws Exception{
        Sector from = state.rules.sector;
        ItemSeq along = new ItemSeq();
        if(resources != null){
            for(var e : resources.asObject()) along.add(named(ContentType.item, e.key), e.value.asInt());
        }
        universe.updateLaunchResources(along);
        Schematic loadout = universe.getLastLoadout();
        from.removeItems(loadout.requirements());
        from.removeItems(universe.getLaunchResources());
        Events.fire(new SectorLaunchLoadoutEvent(to, from, loadout));
        travel(from, to);
    }

    /** What a launch pad's configuration does with the sector that is picked. */
    static void destination(Sector to){
        Sector previous = state.rules.sector.info.destination;
        state.rules.sector.info.destination = to;
        if(previous != null) previous.info.refreshImportRates(state.getPlanet());
    }

    //endregion
    //region rules and fields

    static void setRules(Rules rules, Jval values) throws Exception{
        if(values == null) return;
        for(var e : values.asObject()){
            switch(e.key){
                case "teams" -> {
                    for(var t : e.value.asObject()) setFields(rules.teams.get(team(t.key)), t.value);
                }
                case "spawns" -> {
                    if(e.value.isString()){
                        if(!e.value.asString().equals("default")) throw new IllegalArgumentException("spawns: " + e.value);
                        rules.spawns = waves.get();
                        break;
                    }
                    if(e.value.isObject()){
                        rules.spawns = Waves.generate(e.value.getFloat("difficulty", 0), new Rand(e.value.getInt("seed", 1)),
                            e.value.getBool("attack", false), e.value.getBool("airOnly", false), e.value.getBool("naval", false));
                        break;
                    }
                    rules.spawns = new Seq<>();
                    for(Jval s : e.value.asArray()){
                        SpawnGroup group = new SpawnGroup(unitType(s.getString("type")));
                        setFields(group, s, "type");
                        rules.spawns.add(group);
                    }
                }
                case "weather" -> {
                    rules.weather = new Seq<>();
                    for(Jval w : e.value.asArray()){
                        Weather.WeatherEntry entry = new Weather.WeatherEntry();
                        entry.weather = named(ContentType.weather, w.getString("weather"));
                        setFields(entry, w, "weather");
                        rules.weather.add(entry);
                    }
                }
                case "loadout" -> {
                    rules.loadout = new Seq<>();
                    for(var i : e.value.asObject()) rules.loadout.add(new ItemStack(named(ContentType.item, i.key), i.value.asInt()));
                }
                case "bannedBlocks" -> {
                    for(Jval name : e.value.asArray()) rules.bannedBlocks.add(block(name.asString()));
                }
                case "bannedUnits" -> {
                    for(Jval name : e.value.asArray()) rules.bannedUnits.add(unitType(name.asString()));
                }
                case "blockLimits" -> {
                    for(var i : e.value.asObject()) rules.blockLimits.put(block(i.key), i.value.asInt());
                }
                default -> setField(rules, e.key, e.value);
            }
        }
    }

    static void setFields(Object target, Jval values, String... skip) throws Exception{
        if(values == null) return;
        for(var e : values.asObject()){
            if(!Arrays.asList(skip).contains(e.key)) setField(target, e.key, e.value);
        }
    }

    static void setField(Object target, String key, Jval value) throws Exception{
        Field field = field(target.getClass(), key);
        Class<?> type = field.getType();
        if(type == boolean.class) field.setBoolean(target, value.asBool());
        else if(type == int.class) field.setInt(target, value.asInt());
        else if(type == float.class) field.setFloat(target, value.asFloat());
        else field.set(target, value(value));
    }

    static Field field(Class<?> type, String name){
        for(Class<?> c = type; c != null; c = c.getSuperclass()){
            try{
                Field field = c.getDeclaredField(name);
                field.setAccessible(true);
                return field;
            }catch(NoSuchFieldException ignored){
            }
        }
        throw new IllegalArgumentException(type.getName() + " has no field " + name);
    }

    static Method method(Class<?> type, String name, Class<?>... args){
        for(Class<?> c = type; c != null; c = c.getSuperclass()){
            try{
                Method method = c.getDeclaredMethod(name, args);
                method.setAccessible(true);
                return method;
            }catch(NoSuchMethodException ignored){
            }
        }
        // A default method of an interface.
        try{
            return type.getMethod(name, args);
        }catch(NoSuchMethodException e){
            throw new IllegalArgumentException(type.getName() + " has no method " + name);
        }
    }

    //endregion
    //region the digest

    static void sample(StringBuilder out, int tick, List<String> metrics){
        out.append("{\"tick\": ").append(tick);
        for(String metric : metrics){
            out.append(", ").append(quote(metric)).append(": ");
            Object value = METRICS.get(metric).get();
            if(value instanceof List<?> records){
                // A record to a line, so a changed digest's diff can be read.
                out.append('[');
                for(int i = 0; i < records.size(); i++){
                    out.append(i == 0 ? "\n  " : ",\n  ");
                    json(out, records.get(i));
                }
                out.append(']');
            }else{
                json(out, value);
            }
        }
        out.append('}');
    }

    /** Each team's core items, by team name: what its cores share. */
    static Object cores(){
        Map<String, Object> teams = new TreeMap<>();
        for(TeamData data : state.teams.getActive()){
            if(data.hasCore()) teams.put(data.team.name, items(data.core()));
        }
        return teams;
    }

    static Map<String, Object> items(Building build){
        Map<String, Object> items = new LinkedHashMap<>();
        build.items.each((item, amount) -> {
            if(amount != 0) items.put(item.name, amount);
        });
        return items;
    }

    /** Every building, by the position of its center tile: its state, then the scenario's probes of its block. */
    static Object builds(){
        List<Building> builds = new ArrayList<>();
        // From the tiles, row by row: Groups.build leaves out the blocks that don't update (a wall, a sorter).
        for(Tile tile : world.tiles){
            if(tile.build != null && tile.build.tile == tile) builds.add(tile.build);
        }
        List<Object> out = new ArrayList<>();
        for(Building build : builds){
            Map<String, Object> r = new LinkedHashMap<>();
            r.put("at", at(build.tile));
            r.put("block", build.block.name);
            r.put("team", build.team.name);
            r.put("rotation", build.rotation);
            r.put("health", build.health);
            r.put("efficiency", build.efficiency);
            if(build.items != null) r.put("items", items(build));
            if(build.liquids != null){
                Map<String, Object> liquids = new LinkedHashMap<>();
                for(Liquid liquid : content.liquids()){
                    if(build.liquids.get(liquid) != 0) liquids.put(liquid.name, build.liquids.get(liquid));
                }
                r.put("liquids", liquids);
            }
            if(build.power != null) r.put("power", build.power.status);
            probe(r, build.block.name, build);
            out.add(r);
        }
        return out;
    }

    /** Every unit, in the unit group's order. */
    static Object unitList(){
        List<Object> out = new ArrayList<>();
        for(Unit unit : Groups.unit){
            Map<String, Object> r = new LinkedHashMap<>();
            r.put("type", unit.type.name);
            r.put("team", unit.team.name);
            r.put("x", unit.x);
            r.put("y", unit.y);
            r.put("rotation", unit.rotation);
            r.put("health", unit.health);
            r.put("shield", unit.shield);
            r.put("elevation", unit.elevation);
            r.put("ai", ai(unit));
            if(unit.stack.amount > 0) r.put("stack", Map.of(unit.stack.item.name, unit.stack.amount));
            probe(r, unit.type.name, unit);
            out.add(r);
        }
        return out;
    }

    /** The class that drives the unit, and the one a command gave it: "CommandAI/MinerAI". */
    static String ai(Unit unit){
        UnitController controller = unit.controller();
        String name = controller.getClass().getSimpleName();
        if(controller instanceof CommandAI){
            try{
                Object commanded = field(CommandAI.class, "commandController").get(controller);
                if(commanded != null) name += "/" + commanded.getClass().getSimpleName();
            }catch(IllegalAccessException e){
                throw new RuntimeException(e);
            }
        }
        return name;
    }

    /** Every bullet, in the bullet group's order. */
    static Object bulletList(){
        List<Object> out = new ArrayList<>();
        for(Bullet bullet : Groups.bullet){
            Map<String, Object> r = new LinkedHashMap<>();
            r.put("type", (int)bullet.type.id);
            r.put("team", bullet.team.name);
            r.put("x", bullet.x);
            r.put("y", bullet.y);
            r.put("rotation", bullet.rotation());
            r.put("time", bullet.time);
            r.put("damage", bullet.damage);
            probe(r, "bullet", bullet);
            out.add(r);
        }
        return out;
    }

    /** Each unit's status effects, in the unit group's order: each in the order it has them, and how long it lasts. */
    static Object statuses(){
        List<Object> out = new ArrayList<>();
        for(Unit unit : Groups.unit){
            List<Object> effects = new ArrayList<>();
            try{
                for(Object entry : (Seq<?>)field(unit.getClass(), "statuses").get(unit)){
                    effects.add(List.of(((StatusEntry)entry).effect.name, ((StatusEntry)entry).time));
                }
            }catch(IllegalAccessException e){
                throw new RuntimeException(e);
            }
            out.add(effects);
        }
        return out;
    }

    static Object players(){
        List<Object> out = new ArrayList<>();
        for(Player player : players){
            Map<String, Object> r = new LinkedHashMap<>();
            r.put("x", player.x);
            r.put("y", player.y);
            r.put("dead", player.dead());
            Unit unit = player.unit();
            if(unit != null){
                r.put("unit", unit.type.name);
                r.put("rotation", unit.rotation);
                r.put("shooting", unit.isShooting());
                r.put("docked", unit.dockedType == null ? null : unit.dockedType.name);
                r.put("core", unit.spawnedByCore);
                if(unit instanceof BlockUnitc b) r.put("turret", at(b.tile().tile));
            }
            out.add(r);
        }
        return out;
    }

    static Object fires(){
        List<Object> out = new ArrayList<>();
        for(Entityc e : Groups.all){
            if(e instanceof Fire fire){
                Map<String, Object> r = new LinkedHashMap<>();
                r.put("at", at(fire.tile));
                r.put("time", fire.time);
                r.put("lifetime", fire.lifetime);
                probe(r, "fire", fire);
                out.add(r);
            }
        }
        return out;
    }

    static Object puddles(){
        List<Object> out = new ArrayList<>();
        for(Entityc e : Groups.all){
            if(e instanceof Puddle puddle){
                Map<String, Object> r = new LinkedHashMap<>();
                r.put("at", at(puddle.tile));
                r.put("liquid", puddle.liquid.name);
                r.put("amount", puddle.amount);
                probe(r, "puddle", puddle);
                out.add(r);
            }
        }
        return out;
    }

    static Object weather(){
        List<Object> out = new ArrayList<>();
        for(WeatherState w : Groups.weather){
            Map<String, Object> r = new LinkedHashMap<>();
            r.put("weather", w.weather.name);
            r.put("intensity", w.intensity);
            r.put("opacity", w.opacity);
            r.put("life", w.life);
            r.put("effectTimer", w.effectTimer);
            r.put("windX", w.windVector.x);
            r.put("windY", w.windVector.y);
            out.add(r);
        }
        return out;
    }

    static Map<String, Object> counts(ObjectIntMap<Block> map){
        Map<String, Object> out = new TreeMap<>();
        for(Block block : content.blocks()) if(map.get(block) != 0) out.put(block.name, map.get(block));
        return out;
    }

    /** How the game stands: who won and when, the rules a win or a loss changes, its stats and its weather entries. */
    static Object game(){
        Map<String, Object> r = new LinkedHashMap<>();
        r.put("over", new ArrayList<>(overs));
        r.put("tick", state.tick);
        r.put("waves", state.rules.waves);
        r.put("attackMode", state.rules.attackMode);
        r.put("enemyUnitsDestroyed", state.stats.enemyUnitsDestroyed);
        r.put("buildingsBuilt", state.stats.buildingsBuilt);
        r.put("buildingsDeconstructed", state.stats.buildingsDeconstructed);
        r.put("buildingsDestroyed", state.stats.buildingsDestroyed);
        r.put("unitsCreated", state.stats.unitsCreated);
        r.put("placedBlockCount", counts(state.stats.placedBlockCount));
        r.put("destroyedBlockCount", counts(state.stats.destroyedBlockCount));
        List<Object> cooldowns = new ArrayList<>();
        for(Weather.WeatherEntry entry : state.rules.weather) cooldowns.add(entry.cooldown);
        r.put("weatherCooldowns", cooldowns);
        return r;
    }

    /** What each team has in all: for a map whose buildings are too many to list. */
    static Object bases(){
        Map<Team, Base> all = new HashMap<>();
        for(Tile tile : world.tiles){
            Building build = tile.build;
            if(build == null || build.tile != tile) continue;
            Base base = all.computeIfAbsent(build.team, t -> new Base());
            base.buildings++;
            base.health += build.health;
            base.efficiency += build.efficiency;
            if(build.power != null) base.power += build.power.status;
            if(build.items != null){
                build.items.each((item, amount) -> {
                    if(amount != 0) base.items.merge(item.name, (long)amount, Long::sum);
                });
            }
            if(build.liquids != null){
                for(Liquid liquid : content.liquids()){
                    double amount = build.liquids.get(liquid);
                    if(amount != 0) base.liquids.merge(liquid.name, amount, Double::sum);
                }
            }
        }
        Map<String, Object> out = new TreeMap<>();
        for(var entry : all.entrySet()){
            Base base = entry.getValue();
            Map<String, Object> r = new LinkedHashMap<>();
            r.put("buildings", base.buildings);
            r.put("health", base.health);
            r.put("efficiency", base.efficiency);
            r.put("power", base.power);
            r.put("items", base.items);
            r.put("liquids", base.liquids);
            out.put(entry.getKey().name, r);
        }
        return out;
    }

    /** A team's totals, for bases(). */
    static class Base{
        int buildings;
        double health, efficiency, power;
        Map<String, Long> items = new TreeMap<>();
        Map<String, Double> liquids = new TreeMap<>();
    }

    /** The map's objectives: for each whether it is completed, and the flags that are set. */
    static Object objectives(){
        Map<String, Object> r = new LinkedHashMap<>();
        List<Object> completed = new ArrayList<>();
        for(MapObjectives.MapObjective objective : state.rules.objectives) completed.add(objective.isCompleted());
        r.put("completed", completed);
        List<String> flags = new ArrayList<>();
        for(String flag : state.rules.objectiveFlags) flags.add(flag);
        Collections.sort(flags);
        r.put("flags", flags);
        return r;
    }

    static Map<String, Object> unitCounts(ObjectIntMap<UnitType> map){
        Map<String, Object> out = new TreeMap<>();
        for(UnitType type : content.units()) if(map.get(type) != 0) out.put(type.name, map.get(type));
        return out;
    }

    /** The campaign's side: the sector's info, the planet's stats, and the rules the campaign sets. */
    static Object campaign(){
        Map<String, Object> r = new LinkedHashMap<>();
        SectorInfo info = state.rules.sector.info;
        r.put("captured", info.wasCaptured);
        r.put("infoWinWave", info.winWave);
        r.put("seconds", universe.seconds());
        CampaignStats stats = state.getPlanet().stats();
        r.put("enemyUnitsDestroyed", unitCounts(stats.enemyUnitsDestroyed));
        r.put("unitsDestroyed", unitCounts(stats.unitsDestroyed));
        r.put("unitsProduced", unitCounts(stats.unitsProduced));
        r.put("enemyBuildingsDestroyed", counts(stats.enemyBuildingsDestroyed));
        r.put("buildingsDestroyed", counts(stats.buildingsDestroyed));
        r.put("buildingsBuilt", counts(stats.buildingsBuilt));
        r.put("buildingsDeconstructed", counts(stats.buildingsDeconstructed));
        r.put("sectorsLost", stats.sectorsLost);
        r.put("sectorsCaptured", stats.sectorsCaptured);
        r.put("wavesLasted", stats.wavesLasted);
        Rules rules = state.rules;
        r.put("winWave", rules.winWave);
        r.put("coreIncinerates", rules.coreIncinerates);
        r.put("canGameOver", rules.canGameOver);
        r.put("infiniteResources", rules.infiniteResources);
        r.put("allowEditRules", rules.allowEditRules);
        r.put("allowEditWorldProcessors", rules.allowEditWorldProcessors);
        r.put("worldProcessorPlayerLink", rules.worldProcessorPlayerLink);
        r.put("disableWorldProcessors", rules.disableWorldProcessors);
        r.put("fog", rules.fog);
        r.put("lighting", rules.lighting);
        r.put("ambientLight", rules.ambientLight.a);
        r.put("objectiveTimerMultiplier", rules.objectiveTimerMultiplier);
        Rules.TeamRule enemy = rules.teams.get(rules.waveTeam);
        r.put("enemy", new ArrayList<>(List.of(enemy.infiniteResources, enemy.fillItems, enemy.rtsAi, enemy.rtsMaxSquad, enemy.buildSpeedMultiplier,
            enemy.unitFactoryActivationDelay, enemy.blockHealthMultiplier, enemy.unitHealthMultiplier, enemy.unitCostMultiplier, enemy.unitBuildSpeedMultiplier)));
        Map<String, Object> floors = new TreeMap<>();
        for(Tile tile : world.tiles) floors.merge(tile.floor().name, 1, (a, b) -> (Integer)a + (Integer)b);
        r.put("floors", floors);
        return r;
    }

    /** A campaign's sectors that have a save, what is unlocked, and the sector's own map: its objectives and its tiles. */
    static Object journey(){
        Map<String, Object> r = new LinkedHashMap<>();
        Sector now = state.rules.sector;
        r.put("sector", now.id);
        r.put("mapSize", List.of(world.width(), world.height()));
        int hash = 0;
        for(Tile tile : world.tiles) hash = ((hash * 31 + tile.floorID()) * 31 + tile.overlayID()) * 31 + tile.blockID();
        r.put("tiles", Integer.toHexString(hash));
        List<Object> objectives = new ArrayList<>();
        for(var o : state.rules.objectives.all) objectives.add(o.typeName() + (o.isCompleted() ? " done" : o.qualified() ? " now" : ""));
        r.put("objectives", objectives);
        r.put("flags", new ArrayList<>(new TreeSet<>(Arrays.asList(state.rules.objectiveFlags.toSeq().toArray(String.class)))));
        List<Object> unlocked = new ArrayList<>();
        for(ContentType type : ContentType.all){
            for(Content c : content.getBy(type)) if(c instanceof UnlockableContent u && u.unlocked()) unlocked.add(type.name() + " " + u.name);
        }
        r.put("unlocked", unlocked);
        Map<String, Object> sectors = new LinkedHashMap<>();
        for(Sector s : now.planet.sectors){
            if(s.save == null) continue;
            SectorInfo info = s.info;
            Map<String, Object> o = new LinkedHashMap<>();
            o.put("base", s.hasBase());
            o.put("captured", s.isCaptured());
            o.put("wasCaptured", info.wasCaptured);
            o.put("core", info.hasCore ? info.bestCoreType : null);
            o.put("attack", info.attack);
            o.put("waves", info.waves);
            o.put("wave", info.wave);
            o.put("winWave", info.winWave);
            o.put("waveSpacing", info.waveSpacing);
            o.put("spawns", info.hasSpawns);
            o.put("attempts", info.attempts);
            o.put("origin", info.origin == null ? null : info.origin.id);
            o.put("destination", info.destination == null ? null : info.destination.id);
            o.put("spawn", Point2.x(info.spawnPosition) + "," + Point2.y(info.spawnPosition));
            o.put("preset", info.lastPresetName);
            o.put("size", List.of(info.lastWidth, info.lastHeight));
            o.put("minutes", info.minutesCaptured);
            o.put("capacity", info.storageCapacity);
            Map<String, Object> items = new TreeMap<>(), made = new TreeMap<>();
            info.items.each((item, amount) -> { if(amount != 0) items.put(item.name, amount); });
            info.production.each((item, stat) -> { if(stat.mean != 0f) made.put(item.name, stat.mean); });
            o.put("items", items);
            o.put("production", made);
            o.put("saveWave", s.save.getWave());
            sectors.put("" + s.id, o);
        }
        r.put("sectors", sectors);
        return r;
    }

    /** What a campaign's sectors with a save launch, where to, and what comes in, each second. */
    static Object trade(){
        Map<String, Object> sectors = new LinkedHashMap<>();
        for(Sector s : state.getPlanet().sectors){
            if(s.save == null) continue;
            Map<String, Object> o = new LinkedHashMap<>(), exports = new TreeMap<>(), imports = new TreeMap<>(), rates = new TreeMap<>();
            s.info.export.each((item, stat) -> { if(stat.mean != 0f) exports.put(item.name, stat.mean); });
            s.info.imports.each((item, stat) -> { if(stat.mean != 0f) imports.put(item.name, stat.mean); });
            if(s.info.importRateCache != null){
                for(Item item : content.items()) if(s.info.importRateCache[item.id] != 0f) rates.put(item.name, s.info.importRateCache[item.id]);
            }
            o.put("destination", s.info.destination == null ? null : s.info.destination.id);
            o.put("exports", exports);
            o.put("imports", imports);
            o.put("rates", rates);
            sectors.put("" + s.id, o);
        }
        return sectors;
    }

    /** What each team has queued to be rebuilt, in order. */
    static Object plans(){
        Map<String, Object> teams = new TreeMap<>();
        for(Team team : Team.all){
            TeamData data = state.teams.getOrNull(team);
            if(data == null || data.plans.isEmpty()) continue;
            List<Object> out = new ArrayList<>();
            for(BlockPlan plan : data.plans) out.add(plan.block.name + " " + plan.x + "," + plan.y + " " + plan.rotation);
            teams.put(team.name, out);
        }
        return teams;
    }

    /** Every tile that holds a block without a building (a boulder, a wall), by position. */
    static Object blocks(){
        Map<String, Object> out = new LinkedHashMap<>();
        for(Tile tile : world.tiles){
            if(tile.build == null && tile.block() != Blocks.air) out.put(at(tile), tile.block().name);
        }
        return out;
    }

    /**
     * Adds the scenario's probes for `key` to a record. A probe is a path of fields and methods without parameters:
     * "progress", "warmup()", "power.graph.getSatisfaction()". Its value is null where the path meets a null.
     */
    static void probe(Map<String, Object> record, String key, Object target){
        for(String path : probes.getOrDefault(key, List.of())){
            if(path.equals("senses")){
                record.put(path, senses((Senseable)target));
                continue;
            }
            if(path.equals("saved")){
                record.put(path, saved(target));
                continue;
            }
            Object value = target;
            for(String part : path.split("\\.")){
                if(value == null) break;
                try{
                    value = part.endsWith("()") ?
                        method(value.getClass(), part.substring(0, part.length() - 2)).invoke(value) :
                        field(value.getClass(), part).get(value);
                }catch(ReflectiveOperationException e){
                    throw new RuntimeException("probe " + path + " of " + key, e);
                }
            }
            record.put(path, value);
        }
    }

    /** What a building or a unit writes to a save: its floats as they are, and the bytes of all that is between them in hexadecimal. */
    static List<Object> saved(Object target){
        List<Object> out = new ArrayList<>();
        StringBuilder bytes = new StringBuilder();
        Writes writes = new Writes(new DataOutput(){
            void number(Object value){
                if(bytes.length() > 0) out.add(bytes.toString());
                bytes.setLength(0);
                out.add(value);
            }
            void bits(long value, int count){
                for(int i = count - 1; i >= 0; i--) bytes.append(String.format("%02x", (value >>> (i * 8)) & 0xff));
            }
            @Override public void write(int b){ bits(b, 1); }
            @Override public void write(byte[] b){ write(b, 0, b.length); }
            @Override public void write(byte[] b, int off, int len){ for(int i = 0; i < len; i++) bits(b[off + i], 1); }
            @Override public void writeBoolean(boolean v){ bits(v ? 1 : 0, 1); }
            @Override public void writeByte(int v){ bits(v, 1); }
            @Override public void writeShort(int v){ bits(v, 2); }
            @Override public void writeChar(int v){ bits(v, 2); }
            @Override public void writeInt(int v){ bits(v, 4); }
            @Override public void writeLong(long v){ bits(v, 8); }
            @Override public void writeFloat(float v){ number(v); }
            @Override public void writeDouble(double v){ number(v); }
            @Override public void writeBytes(String s){ throw new UnsupportedOperationException(); }
            @Override public void writeChars(String s){ throw new UnsupportedOperationException(); }
            @Override public void writeUTF(String s){
                byte[] text = s.getBytes(StandardCharsets.UTF_8);
                bits(text.length, 2);
                write(text);
            }
        });
        if(target instanceof mindustry.world.blocks.units.UnitAssembler.UnitAssemblerBuild build) inOrder(build.blocks);
        if(target instanceof Building build) build.writeAll(writes);
        else ((Unit)target).write(writes);
        if(bytes.length() > 0) out.add(bytes.toString());
        return out;
    }

    /** All that a processor's sensor reads of it, by name, but for its id. What it can't sense, or none of, is left out. */
    static Map<String, Object> senses(Senseable target){
        Map<String, Object> out = new LinkedHashMap<>();
        for(LAccess what : LAccess.senseable){
            if(what == LAccess.id) continue;
            Object object = target.senseObject(what);
            if(object == Senseable.noSensed){
                double number = target.sense(what);
                if(!Double.isNaN(number)) out.put(what.name(), number);
            }else if(object != null){
                out.put(what.name(), object);
            }
        }
        // Of the blocks and the units only what it holds: there are hundreds.
        List<Content> kinds = new ArrayList<>();
        for(Item item : content.items()) kinds.add(item);
        for(Liquid liquid : content.liquids()) kinds.add(liquid);
        if(target.senseObject(LAccess.payloadType) instanceof UnlockableContent held) kinds.add(held);
        for(Content c : kinds){
            double number = target.sense(c);
            if(number != 0 && !Double.isNaN(number)) out.put(((MappableContent)c).name, number);
        }
        return out;
    }

    static String at(Tile tile){
        return tile.x + "," + tile.y;
    }

    static void json(StringBuilder out, Object v){
        if(v == null || v instanceof Boolean || v instanceof Integer || v instanceof Long || v instanceof Short || v instanceof Byte){
            out.append(v);
        }else if(v instanceof Float f){
            // Not numbers in JSON.
            if(f.isNaN() || f.isInfinite()) out.append(quote(f.toString()));
            // Float.toString is the shortest text that reads back to the same 32-bit value.
            else out.append(f);
        }else if(v instanceof Double d){
            if(d.isNaN() || d.isInfinite()) out.append(quote(d.toString()));
            else out.append(d);
        }else if(v instanceof String s){
            out.append(quote(s));
        }else if(v instanceof Map<?, ?> map){
            out.append('{');
            boolean first = true;
            for(var e : map.entrySet()){
                if(!first) out.append(", ");
                first = false;
                out.append(quote((String)e.getKey())).append(": ");
                json(out, e.getValue());
            }
            out.append('}');
        }else if(v instanceof Building b){
            out.append(quote(b.block.name + "@" + at(b.tile)));
        }else if(v instanceof Tile t){
            out.append(quote(at(t)));
        }else if(v instanceof Unit u){
            out.append(quote(u.type.name));
        }else if(v instanceof MappableContent c){
            out.append(quote(c.name));
        }else if(v instanceof Content c){
            out.append(c.id);
        }else if(v instanceof Team t){
            out.append(quote(t.name));
        }else if(v instanceof Enum<?> e){
            out.append(quote(e.name()));
        }else if(v instanceof Point2 p){
            list(out, List.of(p.x, p.y));
        }else if(v instanceof ItemStack s){
            list(out, Arrays.asList(s.item, s.amount));
        }else if(v instanceof Position p){
            list(out, List.of(p.getX(), p.getY()));
        }else if(v instanceof IntSeq s){
            json(out, s.toArray());
        }else if(v instanceof FloatSeq s){
            json(out, s.toArray());
        }else if(v instanceof Iterable<?> i){
            list(out, i);
        }else if(v.getClass().isArray()){
            List<Object> values = new ArrayList<>();
            for(int i = 0; i < Array.getLength(v); i++) values.add(Array.get(v, i));
            list(out, values);
        }else{
            // An object a digest has no form for (a payload, a controller): that there is one, and its class to read.
            Class<?> type = v.getClass();
            while(type.isAnonymousClass()) type = type.getSuperclass();
            out.append("{\"class\": ").append(quote(type.getSimpleName())).append('}');
        }
    }

    static void list(StringBuilder out, Iterable<?> values){
        out.append('[');
        boolean first = true;
        for(Object value : values){
            if(!first) out.append(", ");
            first = false;
            json(out, value);
        }
        out.append(']');
    }

    static String quote(String s){
        return "\"" + s.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n") + "\"";
    }

    //endregion
}
