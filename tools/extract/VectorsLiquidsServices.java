// Rodustry: original file (GPL-3.0).
// The liquids lane's test vectors for the core's small modules (docs/LANES.md), written to
// RODUSTRY_OUT/vectors/liquids-services.json: what upstream's Version, PerfCounter, FileTree, Universe's loadouts and
// mindustry.service do, step by step. tests/core/service/Service.spec.luau and tests/core/core/{Version,PerfCounter,FileTree}.spec.luau
// make the same steps.
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsLiquidsServices.java tools/extract/VectorsLiquidsSchematics.java tools/extract/VectorsLiquids.java
//
// A step is [what is done, its arguments...], and a float is its bits. The events a service listens to are fired at its
// listeners alone, so that nothing else in the game answers them.
package rodustry;

import arc.*;
import arc.assets.*;
import arc.assets.loaders.*;
import arc.audio.*;
import arc.files.*;
import arc.func.*;
import arc.graphics.*;
import arc.math.*;
import arc.mock.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.core.GameState.*;
import mindustry.ctype.*;
import mindustry.entities.bullet.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.game.SectorInfo.*;
import mindustry.gen.*;
import mindustry.net.*;
import mindustry.service.*;
import mindustry.type.*;
import mindustry.world.*;
import mindustry.world.blocks.power.*;
import mindustry.world.blocks.storage.*;
import mindustry.world.blocks.storage.CoreBlock.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.Paths;
import java.util.*;

import static rodustry.VectorsLiquidsSchematics.*;

public class VectorsLiquidsServices{
    static final Rand rand = new Rand(VectorsLiquids.seed + 6);

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        List<String> parts = new ArrayList<>();
        parts.add("\"version\": " + version());
        parts.add("\"compared\": " + compared());
        parts.add("\"perf\": " + perf());
        VectorsLiquids.headless(() -> {
            parts.add("\"tree\": " + tree());
            parts.add("\"launch\": " + launch());
            parts.add("\"enums\": " + enums());
            parts.add("\"stats\": " + stats());
            parts.add("\"lives\": " + lives());
        });
        java.nio.file.Files.write(dir.resolve("liquids-services.json"), ("{\n" + String.join(",\n", parts) + "\n}\n").getBytes(StandardCharsets.UTF_8));
    }

    static int bits(float f){
        return Float.floatToIntBits(f);
    }

    static <T> T pick(T... of){
        return of[rand.random(of.length - 1)];
    }

    static Object get(Object on, Class<?> type, String name) throws Exception{
        Field field = type.getDeclaredField(name);
        field.setAccessible(true);
        return field.get(on);
    }

    static void set(Object on, Class<?> type, String name, Object value) throws Exception{
        Field field = type.getDeclaredField(name);
        field.setAccessible(true);
        field.set(on, value);
    }

    // ---- Version ----

    /** What init makes of a file's text, or the exception it ends in. */
    static String version() throws Exception{
        String[] numbers = {"4", "8", "x", "-3", null}, types = {"official", "bleeding-edge", "custom", null}, modifiers = {"release", "alpha", "steam", "steam-beta", null},
            builds = {"160", "160.8", "160.", ".8", ".", "160.x", "x.8", "160.8.1", "custom", "-1", "-5", "0", "+7", "+7.+2", "2147483648", "1.2147483648", "", "-2.3", null},
            hashes = {"abc123", "unknown", null}, dates = {"May 1", null};
        List<String> out = new ArrayList<>();
        File file = new File("version.properties");
        // Upstream's build leaves one of its own in the folder the tests run in: it is put back.
        byte[] own = file.exists() ? java.nio.file.Files.readAllBytes(file.toPath()) : null;
        try{
            for(int n = 0; n < 120; n++){
                String build = n < builds.length ? builds[n] : pick(builds);
                String number = rand.chance(0.6) ? "8" : pick(numbers), type = rand.chance(0.5) ? "official" : pick(types), modifier = rand.chance(0.6) ? "release" : pick(modifiers),
                    hash = pick(hashes), date = pick(dates);
                String[][] rows = {{"type", type}, {"number", number}, {"modifier", modifier}, {"commitHash", hash}, {"buildDate", date}, {"build", build}};
                StringBuilder text = new StringBuilder("#a comment\n");
                for(String[] row : rows) if(row[1] != null) text.append(row[0]).append(pick("=", " = ")).append(row[1]).append('\n');
                java.nio.file.Files.write(file.toPath(), text.toString().getBytes(StandardCharsets.UTF_8));
                Version.type = Version.modifier = Version.commitHash = Version.buildDate = "unknown";
                Version.number = Version.build = Version.revision = 0;
                Version.isSteam = false;
                Version.enabled = n != 40;
                String error = "null";
                PrintStream err = System.err;
                System.setErr(new PrintStream(new ByteArrayOutputStream()));
                try{
                    Version.init();
                }catch(RuntimeException e){
                    error = text(e.getClass().getSimpleName());
                }finally{
                    System.setErr(err);
                }
                String combined = Version.type == null ? "null" : text(Version.combined());
                out.add(row(text(text.toString()), Version.enabled, error, name(Version.type), Version.number, name(Version.modifier), name(Version.commitHash), name(Version.buildDate),
                    Version.isSteam, Version.build, Version.revision, text(Version.buildString()), combined));
            }
        }finally{
            if(own == null) file.delete();
            else java.nio.file.Files.write(file.toPath(), own);
            Version.enabled = true;
        }
        return rows(out);
    }

    static String name(String s){
        return s == null ? "null" : text(s);
    }

    static String compared(){
        String[] texts = {null, "", "120", "120.1", "120.", ".1", "x", "120.x", "x.3", "-1", "0", "121.0", "119.9", "120.1.5", " 120"};
        List<String> out = new ArrayList<>();
        for(String text : texts){
            for(int build : new int[]{-1, 0, 1, 119, 120, 121}){
                for(int revision : new int[]{0, 1, 2}){
                    Version.build = build;
                    Version.revision = revision;
                    if(Version.isAtLeast(text) != Version.isAtLeast(build, revision, text)) throw new IllegalStateException();
                    out.add(row(name(text), build, revision, Version.isAtLeast(text)));
                }
            }
        }
        return rows(out);
    }

    // ---- PerfCounter ----

    /** arc.util.Time as PerfCounter uses it, with a clock that a test moves. */
    static final String clock = "package arc.util;\npublic class Time{\npublic static final long nanosPerMilli = 1000000;\npublic static long now, date;\n"
        + "public static long nanos(){ return now; }\npublic static long millis(){ return date; }\n"
        + "public static long timeSinceNanos(long prev){ return now - prev; }\npublic static long timeSinceMillis(long prev){ return date - prev; }\n}\n";

    static String perf() throws Exception{
        java.nio.file.Path work = java.nio.file.Files.createTempDirectory("perf");
        java.nio.file.Path source = work.resolve("Time.java");
        java.nio.file.Files.write(source, clock.getBytes(StandardCharsets.UTF_8));
        if(javax.tools.ToolProvider.getSystemJavaCompiler().run(null, null, null, "-d", work.toString(), source.toString()) != 0) throw new IllegalStateException("the clock doesn't compile");
        byte[] time = java.nio.file.Files.readAllBytes(work.resolve("arc/util/Time.class"));
        new Fi(work.toFile()).deleteDirectory();
        ClassLoader loader = new ClassLoader(VectorsLiquidsServices.class.getClassLoader()){
            @Override protected Class<?> loadClass(String name, boolean resolve) throws ClassNotFoundException{
                if(!name.equals("arc.util.Time") && !name.startsWith("mindustry.core.PerfCounter")) return super.loadClass(name, resolve);
                synchronized(getClassLoadingLock(name)){
                    Class<?> c = findLoadedClass(name);
                    if(c != null) return c;
                    try(InputStream in = getParent().getResourceAsStream(name.replace('.', '/') + ".class")){
                        byte[] data = name.equals("arc.util.Time") ? time : in.readAllBytes();
                        return defineClass(name, data, 0, data.length);
                    }catch(IOException e){
                        throw new ClassNotFoundException(name, e);
                    }
                }
            }
        };
        Class<?> type = Class.forName("mindustry.core.PerfCounter", true, loader), times = Class.forName("arc.util.Time", true, loader);
        Object[] all = (Object[])type.getField("all").get(null), shown = (Object[])type.getField("displayedCounters").get(null);
        StringJoiner names = new StringJoiner(", ", "[", "]"), displayed = new StringJoiner(", ", "[", "]");
        for(Object c : all) names.add(text(((Enum<?>)c).name()));
        for(Object c : shown) displayed.add(text(((Enum<?>)c).name()));

        long[] frame = {0};
        Graphics graphics = Core.graphics;
        Core.graphics = new MockGraphics(){
            @Override public long getFrameId(){
                return frame[0];
            }
        };
        long now = 1_000_000_000L, date = 1_700_000_000_000L;
        List<String> steps = new ArrayList<>();
        try{
            for(int n = 0; n < 1000; n++){
                // One counter is filled past its window; the others get a little.
                int i = rand.chance(0.8) ? 3 : rand.random(all.length - 1);
                Object c = all[i];
                long passed = rand.chance(0.2) ? 0 : rand.random(0, 40_000_000);
                now += passed;
                date += passed / 1_000_000;
                times.getField("now").set(null, now);
                times.getField("date").set(null, date);
                if(rand.chance(0.3)) frame[0]++;
                String op = pick("add", "begin", "begin", "end", "end", "endSubtract", "checkUpdate", "beginPart", "beginPart", "endPart", "endPart", "finishParts");
                long arg = op.equals("add") || op.equals("endSubtract") ? rand.random(-1000, 50_000_000) : 0;
                if(op.equals("add")) type.getMethod("add", long.class).invoke(c, arg);
                else if(op.equals("endSubtract")) type.getMethod("end", long.class).invoke(c, arg);
                else type.getMethod(op).invoke(c);
                steps.add(row(passed, frame[0], i, text(op), arg, bits((float)type.getMethod("valueMs").invoke(c)), type.getMethod("latestValueNs").invoke(c),
                    bits((float)type.getMethod("rawValueMs").invoke(c)), type.getMethod("rawValueNs").invoke(c)));
            }
        }finally{
            Core.graphics = graphics;
        }
        return "{\"names\": " + names + ", \"displayed\": " + displayed + ", \"steps\": " + rows(steps) + "}";
    }

    // ---- FileTree ----

    /** What a tree gives for a path, as the files under a folder are added to it, and what it asks the assets to load. */
    static String tree() throws Exception{
        Fi root = new Fi(java.nio.file.Files.createTempDirectory("rodustry-tree").toFile());
        String[] made = {"a.ogg", "b.mp3", "c.ogg", "c.mp3"};
        for(String name : made) root.child(name).writeString(name);
        Files files = Core.files;
        AssetManager assets = Core.assets;
        FileTree before = Vars.tree;
        List<String> warned = new ArrayList<>(), steps = new ArrayList<>();
        Log.LogHandler logger = Log.logger;
        Log.logger = (level, text) -> warned.add(level + " " + Log.removeColors(text));
        FileTree tree = Vars.tree = new FileTree();
        Map<Object, Integer> known = new IdentityHashMap<>();
        String[] paths = {"sounds/a.ogg", "sounds/b.mp3", "/sounds/c.mp3", "sounds\\d.ogg", "music/a.ogg", "music\\b.mp3", "/music/c.ogg", "music/x/d.ogg", "sprites/a.png", "/sprites/a.png"};
        try{
            for(int n = 0; n < 400; n++){
                if(n == 0 || n == 200) Core.assets = new AssetManager(tree);
                Vars.headless = rand.chance(0.1);
                Core.files = rand.chance(0.7) ? files : null;
                String op = n == 200 ? "clear" : pick("add", "get", "get", "resolve", "safe", "path", "sound", "sound", "music", "music");
                String arg = pick(paths), file = "", result;
                Object asked = null;
                warned.clear();
                int queued = Core.assets.getQueuedAssets();
                try{
                    switch(op){
                        case "clear": tree.clear(); result = "none"; break;
                        case "add": file = pick(made[0], made[1], made[2], made[3], "missing"); tree.addFile(arg, root.child(file)); result = "none"; break;
                        case "path": arg = pick("sounds/", "music/", "") + pick("a", "b", "c", "d", "x/d"); result = String.valueOf(FileTree.getAudioPath(arg)); break;
                        case "sound": case "music":
                            arg = pick("a", "b", "c", "d", "x/d");
                            asked = op.equals("sound") ? tree.loadSound(arg) : tree.loadMusic(arg);
                            boolean none = asked == Sounds.none;
                            boolean isNew = !known.containsKey(asked);
                            if(isNew && !none) known.put(asked, known.size());
                            result = none ? "none" : (isNew ? "new " : "old ") + known.get(asked);
                            break;
                        default:
                            Fi f = op.equals("get") ? tree.get(arg) : op.equals("resolve") ? tree.resolve(arg) : tree.get(arg, true);
                            result = f.parent().equals(root) ? "made " + f.name() : f.type() + " " + f.path();
                    }
                }catch(NullPointerException e){
                    result = "NullPointerException";
                }
                StringJoiner said = new StringJoiner(", ", "[", "]");
                for(String w : warned) said.add(text(w));
                String queue = "null";
                if(Core.assets.getQueuedAssets() > queued){
                    Seq<AssetDescriptor> list = (Seq<AssetDescriptor>)get(Core.assets, AssetManager.class, "loadQueue");
                    AssetDescriptor d = list.peek();
                    Object into = d.params instanceof SoundLoader.SoundParameter p ? p.sound : ((MusicLoader.MusicParameter)d.params).music;
                    queue = row(text(d.fileName), text(d.type.getSimpleName()), into == asked, d.errored != null);
                }
                steps.add(row(text(op), text(arg), text(file), Vars.headless, Core.files == null, text(result), said, queue));
            }
        }finally{
            Core.files = files;
            Core.assets = assets;
            Vars.tree = before;
            Vars.headless = true;
            Log.logger = logger;
            root.deleteDirectory();
        }
        return rows(steps);
    }

    // ---- the loadouts ----

    static Block block(String name){
        return Vars.content.block(name);
    }

    static String who(Schematic s){
        return s == null ? "null" : text((s.file == null ? "-" : s.file.nameWithoutExtension()) + " " + s.width + "x" + s.height + " " + s.tiles.size + " " + s.tiles.first().block.name + " " + s.tiles.first().rotation);
    }

    /** What a universe remembers to launch, and what launching places. */
    static String launch() throws Exception{
        Vars.universe = new Universe();
        Core.settings.setJson(mindustry.io.JsonIO.json);
        Block[] cores = {Blocks.coreShard, Blocks.coreFoundation, Blocks.coreNucleus, Blocks.coreBastion};
        Schematics before = Vars.schematics;
        List<String> steps = new ArrayList<>();
        for(int n = 0; n < 120; n++){
            if(n % 40 == 0){
                Vars.universe.clearLoadoutInfo();
                Vars.schematicDirectory.deleteDirectory();
                Vars.schematicDirectory.mkdirs();
                Vars.schematics = new Schematics();
                Vars.schematics.load();
                for(int i = 0; i < 3; i++){
                    Schematic s = new Schematic(Seq.with(new Schematic.Stile(cores[i % 2], 2, 2, null, (byte)i), new Schematic.Stile(Blocks.router, 5, 5, null, (byte)0)), StringMap.of("name", "mine " + i), 8, 8);
                    Vars.schematics.add(s);
                }
            }
            CoreBlock core = (CoreBlock)pick(cores);
            String op = pick("alone", "update", "loadout", "last", "resources", "place", "place"), arg = "null", result = "null";
            Sector sector = rand.chance(0.5) ? null : rand.chance(0.5) ? SectorPresets.groundZero.sector : SectorPresets.onset.sector;
            Vars.state.rules.sector = sector;
            boolean none = n == 7;
            Schematics has = Vars.schematics;
            if(none) Vars.schematics = null;
            if(none) op = "loadout";
            switch(op){
                case "alone": Vars.universe.updateLoadout(core); break;
                case "update":
                    Seq<Schematic> all = Vars.schematics.getLoadouts(core);
                    int i = rand.random(all.size - 1);
                    arg = who(all.get(i));
                    Vars.universe.updateLoadout(core, all.get(i));
                    break;
                case "loadout": result = who(Vars.universe.getLoadout(core)); break;
                case "last":
                    if(rand.chance(0.3)){
                        Vars.universe.clearLoadoutInfo();
                        arg = text("clear");
                    }
                    result = who(Vars.universe.getLastLoadout());
                    break;
                case "resources":
                    ItemSeq items = new ItemSeq();
                    StringJoiner list = new StringJoiner(", ", "[", "]");
                    for(int k = rand.random(0, 4); k > 0; k--){
                        Item item = Vars.content.items().random(rand);
                        int amount = rand.random(1, 6000);
                        items.add(item, amount);
                        list.add(row(item.id, amount));
                    }
                    arg = list.toString();
                    Vars.universe.updateLaunchResources(items);
                    break;
                default:
                    world();
                    int x = rand.random(-2, size + 1), y = rand.random(-2, size + 1);
                    arg = row(x, y);
                    try{
                        Schematics.placeLaunchLoadout(x, y);
                        Tile tile = Vars.world.tile(x, y);
                        StringJoiner held = new StringJoiner(", ", "[", "]");
                        tile.build.items.each((item, amount) -> held.add(row(item.id, amount)));
                        result = row(text(tile.build.block.name), tile.build.team.id, held);
                    }catch(RuntimeException e){
                        result = text(e.getClass().getSimpleName());
                    }
            }
            Vars.schematics = has;
            steps.add(row(text(op), text(core.name), sector == null ? "null" : text(sector.preset.name), none, arg, result, text(Core.settings.getString("lastloadout-" + core.name, "none"))));
        }
        Vars.schematics = before;
        Vars.universe = null;
        Vars.state.rules.sector = null;
        Groups.clear();
        return rows(steps);
    }

    // ---- the service ----

    static String enums() throws Exception{
        StringJoiner stats = new StringJoiner(", ", "[", "]"), achievements = new StringJoiner(", ", "[", "]");
        for(SStat s : SStat.all) stats.add(text(s.name()));
        for(Achievement a : Achievement.all) achievements.add(row(text(a.name()), a.stat() == null ? "null" : text(a.stat().name()), get(a, Achievement.class, "statGoal")));
        return row(stats, achievements);
    }

    /** A service that keeps what it is told, and writes down each call. */
    static class Recorder extends GameService{
        final List<String> calls = new ArrayList<>();
        final TreeSet<String> achieved = new TreeSet<>();
        final TreeMap<String, Integer> stats = new TreeMap<>();

        @Override public void completeAchievement(String name){
            calls.add("complete " + name);
            achieved.add(name);
        }

        @Override public void clearAchievement(String name){
            calls.add("clear " + name);
            achieved.remove(name);
        }

        @Override public boolean isAchieved(String name){
            return achieved.contains(name);
        }

        @Override public int getStat(String name, int def){
            return stats.getOrDefault(name, def);
        }

        @Override public void setStat(String name, int amount){
            calls.add("set " + name + " " + amount);
            stats.put(name, amount);
        }

        @Override public void storeStats(){
            calls.add("store");
        }

        String said(){
            StringJoiner out = new StringJoiner(", ", "[", "]");
            for(String c : calls) out.add(text(c));
            calls.clear();
            return out.toString();
        }

        /** As if nothing had been achieved: the enums keep that too. */
        void forget() throws Exception{
            achieved.clear();
            for(Achievement a : Achievement.all) set(a, Achievement.class, "completed", false);
        }

        void forgetStats() throws Exception{
            stats.clear();
            for(SStat s : SStat.all) set(s, SStat.class, "pending", 0);
        }
    }

    static String stats() throws Exception{
        GameService before = Vars.service;
        Recorder service = new Recorder();
        Vars.service = service;
        List<String> steps = new ArrayList<>();
        SStat[] few = {SStat.unitsDestroyed, SStat.schematicsCreated, SStat.bouldersDeconstructed, SStat.mapsMade, SStat.totalCampaignItems};
        for(int n = 0; n < 900; n++){
            if(n % 150 == 0){
                service.forget();
                service.forgetStats();
            }
            boolean onStat = rand.chance(0.65);
            String op, name, result = "null";
            int amount = 0;
            if(onStat){
                SStat s = pick(few);
                name = s.name();
                op = pick("add", "add", "add", "one", "max", "set", "get", "flush", "flushAll");
                amount = pick(0, 1, 5, 19, 100, 999, 1000, 100_000, 10_000_000, Integer.MAX_VALUE, -5);
                switch(op){
                    case "add": s.add(amount); break;
                    case "one": s.add(); break;
                    case "max": s.max(amount); break;
                    case "set": s.set(amount); break;
                    case "get": result = "" + s.get(); break;
                    case "flush": s.flush(); break;
                    default: SStat.flushAll();
                }
            }else{
                Achievement a = pick(Achievement.kill1kEnemies, Achievement.kill100kEnemies, Achievement.make10maps, Achievement.create20Schematics, Achievement.openConsole, Achievement.drown, Achievement.have10mItems);
                name = a.name();
                op = pick("complete", "uncomplete", "uncomplete", "checkCompletion", "isAchieved", "outside");
                switch(op){
                    case "complete": a.complete(); break;
                    case "uncomplete": a.uncomplete(); break;
                    case "checkCompletion": a.checkCompletion(); break;
                    case "isAchieved": result = "" + a.isAchieved(); break;
                    default: service.achieved.add(name);
                }
            }
            steps.add(row(n % 150 == 0, text(op), text(name), amount, result, service.said()));
        }
        service.forget();
        service.forgetStats();
        Vars.service = before;
        return rows(steps);
    }

    static String sector(Sector s){
        return s == null ? "null" : row(text(s.planet.name), s.id);
    }

    static Saves saves;

    /** Gives a sector a save, and its info what the service reads. */
    static String makeSector(Sector s) throws Exception{
        boolean save = rand.chance(0.8), waves = rand.chance(0.3), attack = rand.chance(0.2), core = rand.chance(0.85);
        s.save = save ? saves.new SaveSlot(null) : null;
        s.info = new SectorInfo();
        s.info.waves = waves;
        s.info.attack = attack;
        s.info.hasCore = core;
        StringJoiner made = new StringJoiner(", ", "[", "]"), items = new StringJoiner(", ", "[", "]");
        for(int i = rand.random(0, 3); i > 0; i--){
            Item item = Vars.content.items().random(rand);
            ExportStat stat = new ExportStat();
            stat.mean = rand.chance(0.05) ? 1e9f : rand.random(-5f, 40f);
            s.info.production.put(item, stat);
            made.add(row(item.id, bits(stat.mean)));
        }
        for(int i = rand.random(0, 3); i > 0; i--){
            Item item = Vars.content.items().random(rand);
            int amount = rand.random(0, 9000);
            s.info.items.set(item, amount);
            items.add(row(item.id, amount));
        }
        return row("\"sector\"", sector(s), save, waves, attack, core, made, items);
    }

    static Seq<Sector> touched = new Seq<>();

    static void clearSectors(){
        for(Sector s : touched){
            s.save = null;
            s.info = new SectorInfo();
        }
        touched.clear();
    }

    static Unit unit(UnitType type, Team team, float x, float y, float elevation, boolean add){
        Unit u = type.create(team);
        u.set(x, y);
        u.elevation = elevation;
        if(add) u.add();
        return u;
    }

    static final String[] unitNames = {"elude", "nova", "poly", "dagger", "omura", "reign", "toxopid", "eclipse", "oct", "corvus", "flare", "mega", "alpha", "conquer"};

    static UnitType unitType(){
        return Vars.content.unit(pick(unitNames));
    }

    static Team team(){
        return rand.chance(0.65) ? Team.sharded : rand.chance(0.8) ? Team.crux : Team.derelict;
    }

    static final String[] buildNames = {"router", "router", "router", "foreshadow", "conveyor", "titanium-conveyor", "ground-factory", "ground-factory", "mender", "mend-projector", "overdrive-projector", "water-extractor", "water-extractor", "cultivator", "cultivator", "duo", "scatter",
        "core-nucleus", "core-nucleus", "phase-wall", "copper-wall", "meltdown", "spectre", "foreshadow", "neoplasia-reactor", "battery", "vent-condenser", "duct", "silicon-smelter"};

    static ObjectMap<Object, Seq<Cons<?>>> serviceEvents;

    /** Fires an event at the service's listeners. */
    static void fire(Object event) throws Exception{
        Object before = get(null, Events.class, "events");
        // The map is final: its contents are swapped.
        ObjectMap<Object, Seq<Cons<?>>> map = (ObjectMap<Object, Seq<Cons<?>>>)before, kept = new ObjectMap<>(map);
        map.clear();
        map.putAll(serviceEvents);
        try{
            if(event instanceof Trigger t) Events.fire(t);
            else Events.fire(event);
        }finally{
            map.clear();
            map.putAll(kept);
        }
    }

    static Sector somewhere(){
        return pick(SectorPresets.groundZero.sector, SectorPresets.groundZero.sector, SectorPresets.frozenForest.sector, SectorPresets.planetaryTerminal.sector, SectorPresets.origin.sector, SectorPresets.onset.sector,
            Planets.serpulo.sectors.get(263), Planets.serpulo.sectors.get(20), Planets.erekir.sectors.get(3));
    }

    /** The lives of some services: what each does as it is made, then as things happen in worlds. */
    static String lives() throws Exception{
        Application app = Core.app;
        Core.app = new MockApplication();
        Graphics graphics = Core.graphics;
        long[] frame = {0};
        Core.graphics = new MockGraphics(){
            @Override public long getFrameId(){
                return frame[0];
            }
        };
        GameService before = Vars.service;
        mindustry.net.Net net = Vars.net;
        boolean[] role = {false, false};
        Vars.net = new mindustry.net.Net(null){
            @Override public boolean client(){
                return role[0];
            }
            @Override public boolean server(){
                return role[1];
            }
        };
        arc.util.I18NBundle bundle = Core.bundle;
        AssetManager assets = Core.assets;
        Core.assets = new AssetManager();
        saves = new Saves();
        Core.assets = assets;
        Vars.schematics = new Schematics();
        Vars.player = Player.create();
        Seq<UnlockableContent> unlocked = new Seq<>();
        List<String> out = new ArrayList<>();
        for(int life = 0; life < 14; life++){
            Recorder service = new Recorder();
            service.forget();
            service.forgetStats();
            Vars.service = service;
            Vars.state.rules = new Rules();
            Vars.state.rules.disableUnitCap = true;
            Vars.state.gameOver = false;
            set(Vars.state, GameState.class, "state", State.menu);

            // ---- what it finds as it is made
            List<String> made = new ArrayList<>();
            for(String name : new String[]{"units-built", "blocks-built"}) Core.settings.remove(name);
            for(UnlockableContent c : new UnlockableContent[]{Items.thorium, Items.titanium, Blocks.router, Blocks.microProcessor}){
                if(rand.chance(0.4)){
                    c.quietUnlock();
                    unlocked.add(c);
                    made.add(row("\"unlock\"", text(c.getContentType().name()), text(c.name)));
                }
            }
            if(life == 5){
                for(TechTree.TechNode node : TechTree.all){
                    node.content.quietUnlock();
                    unlocked.add(node.content);
                }
                made.add(row("\"unlock all\""));
            }
            for(Sector s : new Sector[]{SectorPresets.origin.sector, SectorPresets.planetaryTerminal.sector}){
                if(rand.chance(0.5)){
                    made.add(makeSector(s));
                    touched.add(s);
                }
            }
            if(life == 3 || life == 4){
                for(Sector s : Planets.serpulo.sectors){
                    s.save = saves.new SaveSlot(null);
                    s.info = new SectorInfo();
                    s.info.waves = false;
                    s.info.hasCore = true;
                    touched.add(s);
                }
                made.add(row("\"hold all\""));
            }
            if(rand.chance(0.5) || life == 6 || life == 7){
                ObjectSet<String> blocks = new ObjectSet<>(), units = ObjectSet.with("dagger", "nova");
                Planet all = life == 6 ? Planets.serpulo : life == 7 ? Planets.erekir : null;
                StringJoiner had = new StringJoiner(", ", "[", "]");
                for(Block b : Vars.content.blocks()){
                    if(all != null ? b.isOnPlanet(all) : b == Blocks.meltdown || b == Blocks.spectre || rand.chance(0.02)){
                        // All but the last of them, which is built below.
                        if(all != null && b == Blocks.router) continue;
                        if(all != null && b == Blocks.duct) continue;
                        blocks.add(b.name);
                        had.add(text(b.name));
                    }
                }
                Core.settings.putJson("units-built", String.class, units);
                Core.settings.putJson("blocks-built", String.class, blocks);
                made.add(row("\"built\"", had, "[\"dagger\", \"nova\"]"));
            }
            // Stats that are one short of a goal.
            for(Achievement a : Achievement.all){
                if(a.stat() == null || rand.chance(0.4)) continue;
                int short1 = (int)get(a, Achievement.class, "statGoal") - 1;
                service.stats.put(a.stat().name(), short1);
                made.add(row("\"stat\"", text(a.stat().name()), short1));
            }
            boolean ok = life == 2;
            if(ok){
                Core.bundle = arc.util.I18NBundle.createEmptyBundle();
                Core.bundle.setProperties(ObjectMap.of("ok", ""));
            }
            Vars.clientLoaded = life % 2 == 0;

            ObjectMap<Object, Seq<Cons<?>>> map = (ObjectMap<Object, Seq<Cons<?>>>)get(null, Events.class, "events"), kept = new ObjectMap<>(map);
            map.clear();
            service.init();
            String first = service.said();
            if(!Vars.clientLoaded) Events.fire(new ClientLoadEvent());
            serviceEvents = new ObjectMap<>(map);
            map.clear();
            map.putAll(kept);
            arc.util.Timer.instance().clear();
            Core.bundle = bundle;
            String then = service.said();
            Method check = GameService.class.getDeclaredMethod("checkUpdate");
            check.setAccessible(true);
            StringJoiner sets = new StringJoiner(", ", "[", "]");
            for(String field : new String[]{"allTransportSerpulo", "allTransportErekir", "allSerpuloBlocks", "allErekirBlocks"}){
                StringJoiner names = new StringJoiner(", ", "[", "]");
                for(Block b : (Block[])get(service, GameService.class, field)) names.add(text(b.name));
                sets.add(life == 0 ? names.toString() : "null");
            }

            // ---- what happens
            List<String> steps = new ArrayList<>();
            for(int n = 0; n < 130; n++){
                if(n % 26 == 0){
                    // A new world, with water and vents on some of it.
                    Groups.clear();
                    int wx = rand.random(4, size - 16);
                    loaded(wx);
                    steps.add(row("\"world\"", wx));
                }
                boolean forget = rand.chance(0.7);
                if(forget){
                    service.forget();
                    steps.add(row("\"forget\""));
                }

                // The game as it stands.
                Sector sector = rand.chance(0.15) ? null : somewhere();
                Rules rules = Vars.state.rules;
                rules.sector = sector;
                rules.attackMode = rand.chance(0.4);
                rules.waves = rand.chance(0.4);
                rules.pvp = rand.chance(0.5);
                rules.enemyCoreBuildRadius = rand.random(20f, 200f);
                Vars.state.wave = rand.random(1, 14);
                Vars.state.stats = new GameStats();
                Vars.state.stats.buildingsBuilt = rand.chance(0.7) ? 0 : 3;
                Vars.state.stats.buildingsDestroyed = rand.chance(0.6) ? 0 : 2;
                Vars.state.gameOver = rand.chance(0.15);
                set(Vars.state, GameState.class, "state", rand.chance(0.85) ? State.playing : State.menu);
                role[0] = role[1] = false;
                Team mine = rand.chance(0.85) ? Team.sharded : Team.crux;
                Vars.player.unit(null);
                Vars.player.team(mine);
                String set = row("\"state\"", sector(sector), rules.attackMode, rules.waves, rules.pvp, bits(rules.enemyCoreBuildRadius), Vars.state.wave, Vars.state.stats.buildingsBuilt,
                    Vars.state.stats.buildingsDestroyed, Vars.state.gameOver, Vars.state.isGame(), mine.id);
                steps.add(set);

                happen(service, steps, frame, role, check);

                StringJoiner pending = new StringJoiner(", ", "[", "]");
                for(SStat s : SStat.all){
                    int p = (int)get(s, SStat.class, "pending");
                    if(p != 0) pending.add(row(text(s.name()), p));
                }
                String last = steps.remove(steps.size() - 1);
                steps.add(row("\"do\"", last, service.said(), pending, ((ObjectSet<?>)get(service, GameService.class, "blocksBuilt")).size, ((ObjectSet<?>)get(service, GameService.class, "unitsBuilt")).size));
            }
            List<String> built = new ArrayList<>();
            for(String name : new String[]{"units-built", "blocks-built"}){
                List<String> names = new ArrayList<>();
                for(Object s : Core.settings.getJson(name, ObjectSet.class, String.class, ObjectSet::new)) names.add(text((String)s));
                Collections.sort(names);
                built.add(names.toString());
            }
            out.add("{\"made\": " + rows(made) + ", \"ok\": " + ok + ", \"loaded\": " + Vars.clientLoaded + ", \"first\": " + first + ", \"then\": " + then + ", \"sets\": " + sets
                + ", \"steps\": " + rows(steps) + ", \"built\": " + built + "}");
            clearSectors();
            for(UnlockableContent c : unlocked) c.clearUnlock();
            unlocked.clear();
            service.forget();
            service.forgetStats();
        }
        Core.app = app;
        Core.graphics = graphics;
        Vars.service = before;
        Vars.net = net;
        Vars.clientLoaded = false;
        Groups.clear();
        return rows(out);
    }

    /** A world whose map is loaded, so that it registers what is placed: stone, with strips of water, mud and moss from x on. */
    static void loaded(int x){
        Vars.state.rules.sector = null;
        Vars.state.teams = new Teams();
        Vars.world.beginMapLoad();
        Tiles tiles = Vars.world.resize(size, size);
        for(int i = 0; i < size * size; i++){
            int at = (i % size - x) / 4;
            Block floor = i % size < x ? Blocks.stone : at == 0 ? Blocks.deepwater : at == 1 ? Blocks.mud : at == 2 ? Blocks.moss : Blocks.stone;
            tiles.seti(i, new Tile(i % size, i / size, floor, Blocks.air, Blocks.air));
        }
        Vars.world.endMapLoad();
    }

    static Building placed(List<String> steps, String name, int x, int y, int rotation, Team team){
        Tile tile = Vars.world.tile(x, y);
        tile.setBlock(block(name), team, rotation);
        steps.add(row("\"place\"", text(name), x, y, rotation, team.id));
        return tile.build;
    }

    /** What shot a bullet: a unit, a building, or nothing. */
    static Object owner(StringJoiner as){
        int kind = rand.random(0, 3);
        if(kind == 0){
            as.add("null");
            return null;
        }
        Team team = team();
        if(kind == 1){
            UnitType type = rand.chance(0.6) ? UnitTypes.flare : unitType();
            as.add(row("\"unit\"", text(type.name), team.id));
            return type.create(team);
        }
        String name = pick("duo", "duo", "duo", "duo", "phase-wall", "copper-wall", "scatter", "router");
        as.add(row("\"building\"", text(name), team.id));
        return block(name).newBuilding().create(block(name), team);
    }

    static Bullet bullet(StringJoiner as){
        boolean bolt = rand.chance(0.3);
        Team team = team();
        as.add("" + bolt).add("" + team.id);
        Bullet b = Bullet.create();
        b.type = bolt ? new MassDriverBolt() : Bullets.placeholder;
        b.team = team;
        b.owner = (Entityc)owner(as);
        return b;
    }

    static final Trigger[] triggers = {Trigger.openConsole, Trigger.unitCommandAttack, Trigger.unitCommandBoost, Trigger.openWiki, Trigger.importMod, Trigger.exclusionDeath, Trigger.impactPower, Trigger.flameAmmo,
        Trigger.turretCool, Trigger.suicideBomb, Trigger.blastGenerator, Trigger.forceProjectorBreak, Trigger.neoplasmReact, Trigger.shockwaveTowerUse, Trigger.enablePixelation, Trigger.thoriumReactorOverheat,
        Trigger.shock, Trigger.blastFreeze, Trigger.acceleratorUse};

    static int turn = 0, trigger = 0;

    /** One thing that happens: its step is the last one added. */
    static void happen(Recorder service, List<String> steps, long[] frame, boolean[] role, Method check) throws Exception{
        String[] kinds = {"trigger", "UnitDestroy", "Turn", "update", "newGame", "BuildingBulletDestroy", "BlockBuildEnd", "BlockBuildEnd", "BlockBuildEnd", "circle", "boulder", "SectorLaunchLoadout", "UnitCreate", "SaveLoad",
            "UnitControl", "SchematicCreate", "BlockDestroy", "MapMake", "MapPublish", "Unlock", "UnitDrown", "GeneratorPressureExplode", "UnitBulletDestroy", "LaunchItem", "Pickup", "PayloadDrop", "SectorLaunch", "Wave",
            "PlayerJoin", "Research", "Win", "ClientPreConnect", "SectorCapture", "SectorCapture", "ClientChat", "check", "check", "check", "transports"};
        // Each in turn, so that none is missed.
        String kind = kinds[turn++ % kinds.length];
        StringJoiner args = new StringJoiner(", ", "[", "]");
        args.add(text(kind));
        Player player = Vars.player;
        Rules rules = Vars.state.rules;
        switch(kind){
            case "trigger": {
                Trigger t = triggers[trigger++ % triggers.length];
                args.add(text(t.name()));
                fire(t);
                break;
            }
            case "UnitDestroy": {
                UnitType type = unitType();
                Team team = team();
                boolean boss = rand.chance(0.5);
                Unit u = type.create(team);
                if(boss) u.apply(StatusEffects.boss);
                args.add(text(type.name)).add("" + team.id).add("" + boss);
                fire(new UnitDestroyEvent(u));
                break;
            }
            case "Turn": {
                for(int i = 0; i < 4; i++){
                    Sector s = somewhere();
                    touched.add(s);
                    steps.add(makeSector(s));
                }
                fire(new TurnEvent());
                break;
            }
            case "update": case "SaveLoad": {
                Groups.unit.clear();
                for(int i = rand.random(1, 6); i > 0; i--){
                    UnitType type = kind.equals("update") && rand.chance(0.7) ? pick(UnitTypes.elude, UnitTypes.nova) : unitType();
                    Team team = team();
                    float x = rand.random(0f, size * 8f), y = rand.random(0f, size * 8f), elevation = pick(0f, 0.2f, 0.25f, 1f);
                    boolean playing = kind.equals("update") && i == 1 && rand.chance(0.7);
                    Unit u = unit(type, team, x, y, elevation, true);
                    if(playing) player.unit(u);
                    u.elevation = elevation;
                    u.team = team;
                    steps.add(row("\"unit\"", text(type.name), team.id, bits(x), bits(y), bits(elevation), playing));
                }
                Vars.state.teams.updateTeamStats();
                steps.add(row("\"team stats\""));
                frame[0] = pick(0L, 20L, 7L, 40L);
                args.add("" + frame[0]);
                fire(kind.equals("update") ? Trigger.update : new SaveLoadEvent(false));
                player.unit(null);
                Groups.unit.clear();
                break;
            }
            case "newGame": {
                if(rand.chance(0.8)){
                    Building core = placed(steps, "core-nucleus", 10, 10, 0, Team.sharded);
                    int amount = pick(0, 4000, 5000, 9000);
                    core.items.set(Items.copper, amount);
                    core.items.set(Items.lead, 5000);
                    steps.add(row("\"items\"", 10, 10, "[" + row(Items.copper.id, amount) + ", " + row(Items.lead.id, 5000) + "]"));
                }
                fire(Trigger.newGame);
                break;
            }
            case "BuildingBulletDestroy": {
                String name = rand.chance(0.75) ? "scatter" : "duo";
                Team team = rand.chance(0.75) ? Team.crux : Team.sharded;
                args.add(text(name)).add("" + team.id);
                Building b = block(name).newBuilding().create(block(name), team);
                fire(new BuildingBulletDestroyEvent(b, bullet(args)));
                break;
            }
            case "circle": case "transports": case "BlockBuildEnd": {
                int x = rand.random(4, size - 6), y = rand.random(4, size - 6);
                if(kind.equals("circle")){
                    // Four belts in a ring, or nearly.
                    int[][] ring = {{0, 0, 0}, {1, 0, 1}, {1, 1, 2}, {0, 1, 3}};
                    for(int[] at : ring){
                        if(rand.chance(0.05)) continue;
                        placed(steps, pick("conveyor", "conveyor", "titanium-conveyor", rand.chance(0.1) ? "router" : "conveyor"), x + at[0], y + at[1], rand.chance(0.07) ? at[2] + 1 : at[2], Team.sharded);
                    }
                    if(Vars.world.build(x, y) == null) placed(steps, "conveyor", x, y, 0, Team.sharded);
                }else if(kind.equals("transports")){
                    boolean erekir = rules.sector != null && rules.sector.planet == Planets.erekir;
                    Block[] all = (Block[])get(service, GameService.class, erekir ? "allTransportErekir" : "allTransportSerpulo");
                    int missing = rand.chance(0.6) ? -1 : rand.random(all.length - 1), i = 0;
                    for(Block b : all){
                        int at = i++;
                        if(at == missing) continue;
                        placed(steps, b.name, 4 + (at % 6) * 5, 4 + (at / 6) * 5, 0, Team.sharded);
                    }
                    x = 4;
                    y = 4;
                    if(Vars.world.build(x, y) == null) placed(steps, "conveyor", x, y, 0, Team.sharded);
                }else{
                    String name = pick(buildNames);
                    placed(steps, name, x, y, rand.random(0, 3), Team.sharded);
                    if(name.equals("router") && rand.chance(0.6)) placed(steps, "router", x + 1, y, 0, Team.sharded);
                }
                boolean built = rand.chance(0.92), breaking = rand.chance(0.08);
                Team by = rand.chance(0.9) ? Team.sharded : Team.crux;
                args.add("" + x).add("" + y).add("" + built).add("" + by.id).add("" + breaking);
                fire(new BlockBuildEndEvent(Vars.world.tile(x, y), built ? UnitTypes.alpha.create(by) : null, by, breaking, null));
                break;
            }
            case "boulder": {
                String name = pick("boulder", "snow-boulder", "router", "stone-wall");
                int x = rand.random(4, size - 6), y = rand.random(4, size - 6);
                placed(steps, name, x, y, 0, name.equals("router") ? Team.sharded : Team.derelict);
                boolean built = rand.chance(0.9), local = rand.chance(0.8), breaking = rand.chance(0.85);
                Unit u = built ? UnitTypes.alpha.create(Team.crux) : null;
                if(built && local) player.unit(u);
                args.add("" + x).add("" + y).add("" + built).add("" + local).add("" + breaking);
                fire(new BlockBuildEndEvent(Vars.world.tile(x, y), u, Team.crux, breaking, null));
                break;
            }
            case "SectorLaunchLoadout": {
                Sector s = somewhere();
                boolean own = rand.chance(0.5);
                args.add(sector(s)).add("" + own);
                Schematic loadout = own ? new Schematic(Seq.with(new Schematic.Stile(Blocks.coreShard, 0, 0, null, (byte)0)), new StringMap(), 3, 3) : Vars.schematics.getDefaultLoadout((CoreBlock)Blocks.coreShard);
                fire(new SectorLaunchLoadoutEvent(s, s, loadout));
                break;
            }
            case "UnitCreate": {
                UnitType type = unitType();
                Team team = team();
                args.add(text(type.name)).add("" + team.id);
                fire(new UnitCreateEvent(type.create(team), null));
                break;
            }
            case "UnitControl": {
                String name = pick("router", "duo", "scatter", "none");
                args.add(text(name));
                Unit u;
                if(name.equals("none")) u = UnitTypes.dagger.create(Team.sharded);
                else u = ((mindustry.world.blocks.ControlBlock)block(name).newBuilding().create(block(name), Team.sharded)).unit();
                fire(new UnitControlEvent(player, u));
                break;
            }
            case "SchematicCreate": fire(new SchematicCreateEvent(null)); break;
            case "MapMake": fire(new MapMakeEvent()); break;
            case "MapPublish": fire(new MapPublishEvent()); break;
            case "BlockDestroy": {
                int x = rand.random(4, size - 6), y = rand.random(4, size - 6);
                placed(steps, "router", x, y, 0, team());
                args.add("" + x).add("" + y);
                fire(new BlockDestroyEvent(Vars.world.tile(x, y)));
                break;
            }
            case "Unlock": case "Research": {
                UnlockableContent c = pick(Items.thorium, Items.titanium, Blocks.router, Blocks.duo);
                args.add(text(c.getContentType().name())).add(text(c.name));
                fire(kind.equals("Unlock") ? new UnlockEvent(c) : new ResearchEvent(c));
                break;
            }
            case "UnitDrown": {
                boolean playing = rand.chance(0.6);
                Unit u = UnitTypes.dagger.create(Team.sharded);
                if(playing) player.unit(u);
                args.add("" + playing);
                fire(new UnitDrownEvent(u));
                break;
            }
            case "GeneratorPressureExplode": {
                String name = rand.chance(0.6) ? "neoplasia-reactor" : "flux-reactor";
                args.add(text(name));
                fire(new GeneratorPressureExplodeEvent(block(name).newBuilding().create(block(name), Team.sharded)));
                break;
            }
            case "UnitBulletDestroy": {
                UnitType type = rand.chance(0.6) ? UnitTypes.eclipse : unitType();
                args.add(text(type.name));
                Bullet b = bullet(args);
                fire(new UnitBulletDestroyEvent(type.create(Team.crux), b));
                break;
            }
            case "LaunchItem": {
                int amount = rand.random(1, 70000);
                args.add("" + amount);
                fire(new LaunchItemEvent(new ItemStack(Items.copper, amount)));
                break;
            }
            case "Pickup": case "PayloadDrop": {
                boolean playing = rand.chance(0.7), carries = rand.chance(0.85);
                Team team = rand.chance(0.8) ? Team.sharded : Team.crux;
                if(kind.equals("PayloadDrop") && rand.chance(0.8)) placed(steps, "core-shard", 20, 20, 0, rand.chance(0.8) ? Team.crux : Team.sharded);
                float x = rand.random(0f, size * 8f), y = rand.random(0f, size * 8f);
                UnitType type = unitType();
                Unit carrier = UnitTypes.oct.create(team), u = carries ? unit(type, team, x, y, 0f, false) : null;
                if(playing) player.unit(carrier);
                args.add("" + playing).add("" + carries).add("" + team.id).add(text(type.name)).add("" + bits(x)).add("" + bits(y));
                fire(kind.equals("Pickup") ? new PickupEvent(carrier, u) : new PayloadDropEvent(carrier, u));
                break;
            }
            case "SectorLaunch": fire(new SectorLaunchEvent(somewhere())); break;
            case "Wave": fire(new WaveEvent()); break;
            case "Win": fire(new WinEvent()); break;
            case "PlayerJoin": {
                role[1] = rand.chance(0.7);
                int players = pick(0, 1, 9, 10, 12);
                Groups.player.clear();
                for(int i = 0; i < players; i++) Groups.player.add(Player.create());
                args.add("" + role[1]).add("" + players);
                fire(new PlayerJoin(player));
                Groups.player.clear();
                break;
            }
            case "ClientPreConnect": {
                String address = pick("steam:123", "192.168.0.1", "example.com", "1192.1", null);
                args.add(name(address));
                Host host = address == null ? null : new Host(0, "a", address, "m", 0, 0, 0, "official", Gamemode.survival, 0, "", null);
                fire(new ClientPreConnectEvent(host));
                break;
            }
            case "SectorCapture": {
                role[0] = rand.chance(0.25);
                Sector s = rules.sector != null && rand.chance(0.5) ? rules.sector : somewhere();
                args.add(sector(s)).add("" + role[0]);
                fire(new SectorCaptureEvent(s, true));
                break;
            }
            case "ClientChat": {
                String message = rand.chance(0.6) ? "hi " + Iconc.alphaaaa + "!" : "alphaaaa";
                args.add(text(message));
                fire(new ClientChatEvent(message));
                break;
            }
            default: {
                // The check every two seconds.
                Groups.unit.clear();
                int polys = pick(0, 9, 10, 11), others = rand.random(0, 100);
                if(rand.chance(0.3)) others = 100 - polys;
                Team team = rand.chance(0.85) ? Team.sharded : Team.crux;
                for(int i = 0; i < polys + others; i++) unit(i < polys ? UnitTypes.poly : UnitTypes.dagger, team, 8f, 8f, 0f, true);
                steps.add(row("\"units\"", polys, others, team.id));
                if(rand.chance(0.7)){
                    Building core = placed(steps, "core-shard", 10, 10, 0, Team.sharded);
                    Planet planet = Vars.state.getPlanet();
                    int full = rand.random(0, 3), capacity = core.block.itemCapacity;
                    StringJoiner list = new StringJoiner(", ", "[", "]");
                    for(Item item : Vars.content.items()){
                        int amount = full == 0 ? rand.random(0, capacity) : full == 1 && item == Items.titanium ? capacity - 1 : full == 2 && planet != null && !item.isOnPlanet(planet) ? 0 : capacity;
                        core.items.set(item, amount);
                        list.add(row(item.id, amount));
                    }
                    steps.add(row("\"items\"", 10, 10, list));
                }
                if(rand.chance(0.8)){
                    int count = rand.random(1, 3), samples = pick(60, 60, 60, 59, 75);
                    Team owner = rand.chance(0.85) ? Team.sharded : Team.crux;
                    float each = pick(-200f, -166.6f, -170f, 0f, 1666f, 1667f, 2500f), charge = pick(0f, 0.5f, 1f);
                    Building b = null;
                    for(int i = 0; i < count; i++) b = placed(steps, "battery-large", 20 + i * 3, 20, 0, owner);
                    for(int i = 1; i < count; i++){
                        PowerGraph other = Vars.world.build(20 + i * 3, 20).power.graph;
                        if(other != Vars.world.build(20, 20).power.graph) Vars.world.build(20, 20).power.graph.addGraph(other);
                    }
                    PowerGraph graph = Vars.world.build(20, 20).power.graph;
                    float capacity = rand.chance(0.5) ? 400_000f : 334_000f, old = ((mindustry.world.consumers.ConsumePower)b.block.consPower).capacity;
                    for(int i = 0; i < count; i++) Vars.world.build(20 + i * 3, 20).power.status = charge;
                    WindowedMean mean = (WindowedMean)get(graph, PowerGraph.class, "powerBalance");
                    for(int i = 0; i < samples; i++) mean.add(each);
                    set(b.block.consPower, mindustry.world.consumers.ConsumePower.class, "capacity", capacity);
                    steps.add(row("\"graph\"", count, samples, bits(each), bits(charge), bits(capacity)));
                    check.invoke(service);
                    set(b.block.consPower, mindustry.world.consumers.ConsumePower.class, "capacity", old);
                }else{
                    check.invoke(service);
                }
                Groups.unit.clear();
            }
        }
        steps.add(args.toString());
    }
}
