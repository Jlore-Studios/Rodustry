// Rodustry: original file (GPL-3.0).
// More of the world lane's test vectors (docs/LANES.md), written to RODUSTRY_OUT/vectors:
// - world-vars.json: every static field of Vars, by name: its value for a number, a text, a boolean, a color or a list of
//   those, a file's path in the data directory, and otherwise its type and whether init() makes it. And the codes in the game's
//   file of locales, in its order.
// - world-filters.json: small maps loaded through World's filter context, with every kind of filter.
// - world-shown.json: a building's name and cursor, for a player of its team, of another and of none, and
//   UI.formatTime.
// - world-launch.json: loadSettings with made-up files and settings, what the loggers print, show and write, and
//   ContentLoader.loadColors with a made-up image.
// - world-sectors.json: World.loadSector on presets and on generated sectors: the tiles, the buildings, the rules and
//   the sector's info it ends with. And which file a preset's generator takes for its map.
// Run it as Vectors.java is run:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsWorldMaps.java
package rodustry;

import arc.*;
import arc.Graphics.Cursor.*;
import arc.backend.headless.*;
import arc.files.*;
import arc.func.*;
import arc.graphics.*;
import arc.math.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.ctype.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.io.*;
import mindustry.maps.Map;
import mindustry.net.Net;
import mindustry.world.*;
import mindustry.world.blocks.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.Files;
import java.nio.file.*;
import java.util.StringJoiner;

import static mindustry.Vars.*;

public class VectorsWorldMaps{
    static String quote(Object text){
        return "\"" + text.toString().replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n").replace("\t", "\\t") + "\"";
    }

    @Test
    public void write() throws Throwable{
        Path dir = Paths.get(System.getenv("RODUSTRY_OUT"), "vectors");
        Files.createDirectories(dir);
        // Before anything sets one: what the class starts with.
        String fresh = vars();
        launch();
        StringBuilder codes = new StringBuilder("[");
        for(String code : Core.files.internal("locales").readString().split("\n")) codes.append(codes.length() == 1 ? "" : ",").append(quote(code));
        codes.append("]");
        Files.write(dir.resolve("world-vars.json"), ("{\"fresh\":" + fresh + ",\n\"init\":" + vars() + ",\n\"localeFile\":" + codes + "}\n").getBytes(StandardCharsets.UTF_8));
        Files.write(dir.resolve("world-filters.json"), filters().getBytes(StandardCharsets.UTF_8));
        Files.write(dir.resolve("world-shown.json"), shown().getBytes(StandardCharsets.UTF_8));
        Files.write(dir.resolve("world-sectors.json"), sectors().getBytes(StandardCharsets.UTF_8));
        Files.write(dir.resolve("world-launch.json"), ("{\"settings\":" + settings() + ",\n\"loggers\":" + loggers() + ",\n\"colors\":" + colors() + "}\n").getBytes(StandardCharsets.UTF_8));
    }

    static void launch() throws Throwable{
        boolean[] begins = {false};
        Throwable[] error = {null};

        ApplicationCore core = new ApplicationCore(){
            @Override
            public void setup(){
                try{
                    Core.settings.setDataDirectory(new Fi(Files.createTempDirectory("rodustry-vectors").toFile()));
                }catch(Exception e){
                    throw new RuntimeException(e);
                }
                headless = true;
                net = new Net(null);
                tree = new FileTree();
                Vars.init();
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

    // Vars

    static String value(Object x){
        if(x instanceof Float f) return "" + (double)(float)f;
        if(x instanceof Number || x instanceof Boolean) return x.toString();
        if(x instanceof String) return quote(x);
        if(x instanceof Color c) return quote("#" + c);
        if(x instanceof java.util.Locale l) return quote(l.toString());
        if(x instanceof ContentType t) return quote(t.name());
        return null;
    }

    static String vars() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(Field field : Vars.class.getDeclaredFields()){
            if(!Modifier.isStatic(field.getModifiers()) || !Modifier.isPublic(field.getModifiers())) continue;
            // where this machine has its Java
            if(field.getName().equals("javaPath")) continue;
            Object x = field.get(null);
            String is = value(x), kind = "value";
            if(is == null && x instanceof Object[] list && list.length > 0 && value(list[0]) != null){
                StringJoiner all = new StringJoiner(",", "[", "]");
                for(Object o : list) all.add(value(o));
                is = all.toString();
            }else if(is == null && x instanceof Fi fi){
                kind = "file";
                String root = Core.settings.getDataDirectory().absolutePath();
                is = quote(fi.absolutePath().startsWith(root) ? fi.absolutePath().substring(root.length()) : "outside");
            }else if(is == null){
                kind = x == null ? "null" : "object";
                is = quote(field.getType().getSimpleName());
            }
            out.add("[" + quote(field.getName()) + "," + quote(kind) + "," + is + "]");
        }
        return out.toString();
    }

    // Sectors

    /** A sector loaded as a game would. size: the generated world's, small to be quick, or 0 for the sector's own. */
    static String sector(mindustry.type.Sector sector, int size, WorldParams params, int seed){
        var planet = sector.planet;
        var generator = planet.generator;
        if(size > 0){
            planet.generator = switch(planet.name){
                case "serpulo" -> new mindustry.maps.planet.SerpuloPlanetGenerator(){ @Override public int getSectorSize(mindustry.type.Sector of){ return size; } };
                case "erekir" -> new mindustry.maps.planet.ErekirPlanetGenerator(){ @Override public int getSectorSize(mindustry.type.Sector of){ return size; } };
                default -> new mindustry.maps.planet.TantrosPlanetGenerator(){ @Override public int getSectorSize(mindustry.type.Sector of){ return size; } };
            };
        }
        String key = planet.name + "-s-" + sector.id + "-info";
        Core.settings.remove(key);
        sector.info = new SectorInfo();
        logic.reset();
        // which remembers the last loadout it is asked for
        universe = new Universe();
        Mathf.rand.setSeed(seed);
        int[] loads = {0};
        Cons<EventType.WorldLoadEvent> counts = e -> loads[0]++;
        Events.on(EventType.WorldLoadEvent.class, counts);
        world.loadSector(sector, params);
        Events.remove(EventType.WorldLoadEvent.class, counts);

        StringJoiner rows = new StringJoiner(",", "[", "]"), builds = new StringJoiner(",", "[", "]");
        for(int y = 0; y < world.height(); y++){
            int hash = 1;
            for(int x = 0; x < world.width(); x++){
                Tile t = world.tiles.getn(x, y);
                hash = ((hash * 31 + t.floorID()) * 31 + t.overlayID()) * 31 + t.blockID();
            }
            rows.add("" + hash);
        }
        for(Tile tile : world.tiles){
            Building b = tile.build;
            if(b == null || b.tile != tile) continue;
            java.io.ByteArrayOutputStream bytes = new java.io.ByteArrayOutputStream();
            b.writeAll(new arc.util.io.Writes(new java.io.DataOutputStream(bytes)));
            builds.add("[" + tile.x + "," + tile.y + "," + quote(b.block.name) + "," + b.team.id + "," + b.rotation + "," + java.util.Arrays.hashCode(bytes.toByteArray()) + "]");
        }
        String out = "{\"planet\":" + quote(planet.name) + ",\"sector\":" + sector.id + ",\"size\":" + size + ",\"saveInfo\":" + params.saveInfo + ",\"seedOffset\":" + params.seedOffset
            + ",\"core\":" + params.corePositionOverride + ",\"seed\":" + seed + ",\"base\":" + sector.generateEnemyBase + ",\"name\":" + quote(state.map.name()) + ",\"loads\":" + loads[0] + ",\"saved\":" + Core.settings.has(key)
            + ",\"next\":" + Mathf.rand.nextInt(1000000) + ",\"generating\":" + world.isGenerating() + ",\"cores\":" + state.rules.defaultTeam.cores().size
            + ",\n\"rules\":" + quote(JsonIO.write(state.rules)) + ",\n\"info\":" + quote(JsonIO.write(sector.info)) + ",\n\"rows\":" + rows + ",\n\"builds\":" + builds + "}";
        System.err.println("sector " + planet.name + " " + sector.id + " " + world.width() + " " + state.map.name() + " base " + sector.hasEnemyBase() + " waves " + state.rules.waves);
        planet.generator = generator;
        sector.info = new SectorInfo();
        Core.settings.remove(key);
        logic.reset();
        return out;
    }

    static WorldParams params(boolean saveInfo, int seedOffset, int core){
        WorldParams params = new WorldParams();
        params.saveInfo = saveInfo;
        params.seedOffset = seedOffset;
        params.corePositionOverride = core;
        return params;
    }

    /** Which file a preset's generator takes for its map's name, by which of the four it looks for are there. */
    static String names() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        String[] found = {"maps/serpulo/pack-one.msav", "maps/pack-one.msav", "maps/serpulo/one.msav", "maps/one.msav"};
        String[] real = {"groundZero", "frozenForest", "saltFlats", "ruinousShores"};
        Field mod = mindustry.mod.Mods.LoadedMod.class.getField("name");
        mod.setAccessible(true);
        for(boolean modded : new boolean[]{false, true}){
            for(int there = 0; there < 16; there++){
                tree = new FileTree();
                for(int i = 0; i < 4; i++){
                    if((there & (1 << i)) != 0) tree.addFile(found[i], Core.files.internal("maps/serpulo/" + real[i] + ".msav"));
                }
                var preset = blank(mindustry.type.SectorPreset.class);
                preset.minfo = new Content.ModContentInfo();
                preset.planet = Planets.serpulo;
                if(modded){
                    preset.minfo.mod = blank(mindustry.mod.Mods.LoadedMod.class);
                    mod.set(preset.minfo.mod, "pack");
                }
                String took;
                try{
                    var generator = new mindustry.maps.generators.FileMapGenerator("pack-one", preset);
                    took = generator.map.file.path() + " " + generator.map.width + " " + (generator.preset == preset);
                }catch(RuntimeException e){
                    took = e.getClass().getSimpleName();
                }
                out.add("[" + modded + "," + there + "," + quote(took) + "]");
            }
        }
        tree = new FileTree();
        return out.toString();
    }

    /** Sectors of a generator that lays each resource in the open, under a wall, in the dark at the edge, or beside it. */
    static String resources(){
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        String[] floors = {"sand-floor", "darksand", "deep-water", "tar", "molten-slag", "pooled-cryofluid"};
        String[] overlays = {"ore-copper", "ore-lead", "ore-titanium", "ore-scrap", "ore-wall-beryllium", "ore-wall-thorium"};
        var planet = Planets.serpulo;
        var before = planet.generator;
        for(int seed = 1; seed <= 40; seed++){
            Rand r = new Rand(seed);
            planet.generator = new mindustry.maps.planet.SerpuloPlanetGenerator(){
                @Override public int getSectorSize(mindustry.type.Sector of){ return 30; }
                @Override public void postGenerate(Tiles tiles){}
                @Override public void generate(Tiles tiles, mindustry.type.Sector sec, WorldParams params){
                    for(int y = 0; y < 30; y++){
                        for(int x = 0; x < 30; x++) tiles.set(x, y, new Tile(x, y, Blocks.stone, Blocks.air, Blocks.air));
                    }
                    state.rules.waves = r.random(1) == 1;
                    if(r.random(1) == 1){
                        state.rules.limitMapArea = true;
                        state.rules.limitX = 20;
                        state.rules.limitY = 20;
                        state.rules.limitWidth = state.rules.limitHeight = 6;
                    }
                    for(int i = 0; i < 12; i++){
                        int mode = r.random(5);
                        if(mode == 0) continue;
                        Tile tile = tiles.getn(3 + i * 2, mode == 3 ? 0 : mode == 4 ? r.random(1, 9) : 10);
                        if(i < 6) tile.setFloor(content.block(floors[i]).asFloor());
                        else tile.setOverlay(content.block(overlays[i - 6]));
                        if(mode == 2) tile.setBlock(Blocks.stoneWall);
                        if(mode == 5) tile.setBlock(Blocks.boulder);
                    }
                }
            };
            var sector = planet.sectors.get(3);
            sector.info = new SectorInfo();
            logic.reset();
            sector.info.waves = false;
            world.loadSector(sector, params(seed % 2 == 1, 0, 0));
            StringJoiner found = new StringJoiner(",", "[", "]");
            for(var c : sector.info.resources) found.add(quote(c.name));
            out.add("[" + found + "," + state.rules.limitMapArea + "," + sector.info.spawnPosition + "," + sector.info.waves + "]");
        }
        planet.generator = before;
        planet.sectors.get(3).info = new SectorInfo();
        logic.reset();
        return out.toString();
    }

    static String sectors() throws Exception{
        // as loadSettings does
        Core.settings.setJson(JsonIO.json);
        StringJoiner out = new StringJoiner(",\n", "{\"sectors\":[\n", "\n],\n\"names\":" + names() + ",\n\"resources\":" + resources() + "}\n");
        out.add(sector(SectorPresets.groundZero.sector, 0, params(true, 0, 0), 1));
        out.add(sector(SectorPresets.frozenForest.sector, 0, params(false, 0, arc.math.geom.Point2.pack(60, 60)), 2));
        out.add(sector(SectorPresets.onset.sector, 0, params(true, 0, 0), 3));
        out.add(sector(Planets.serpulo.sectors.get(202), 0, params(true, 0, 0), 4));
        out.add(sector(Planets.serpulo.sectors.get(3), 130, params(true, 0, 0), 5));
        out.add(sector(Planets.serpulo.sectors.get(134), 130, params(false, 7, 0), 6));
        // one with a generated base, whose parts are the game's own
        bases.load();
        var based = Planets.serpulo.sectors.find(x -> x.preset == null && x.id > 20);
        based.generateEnemyBase = true;
        out.add(sector(based, 150, params(true, 0, 0), 9));
        based.generateEnemyBase = false;
        out.add(sector(Planets.erekir.sectors.find(x -> x.preset == null && x.id > 40), 130, params(true, 0, 0), 7));
        out.add(sector(Planets.tantros.sectors.get(5), 90, params(true, 0, 0), 8));
        return out.toString();
    }

    // Filters

    static final String[] KINDS = {
        null,
        "[]",
        "[{class:Noise,scl:7,threshold:0.45,floor:sand-floor,block:sand-wall}]",
        "[{class:Scatter,chance:0.2,flooronto:stone,floor:grass,block:boulder}]",
        "[{class:Terrain,scl:9,threshold:0.6,circleScl:1.5,floor:dacite,block:dacite-wall}]",
        "[{class:Distort,scl:6,mag:4}]",
        "[{class:RiverNoise,scl:8,threshold:0.1,threshold2:0.05,floor:shallow-water,floor2:deep-water,block:sand-wall}]",
        "[{class:Ore,scl:5,threshold:0.5,ore:ore-lead}]",
        "[{class:OreMedian,radius:2,percentile:0.6}]",
        "[{class:Median,radius:2,percentile:0.4}]",
        "[{class:Blend,radius:2,block:stone,floor:ice,ignore:air}]",
        "[{class:Mirror,angle:90}]",
        "[{class:Mirror,angle:180,rotate:true}]",
        "[{class:Clear,target:stone,replace:sand-floor,ignore:air}]",
        "[{class:CoreSpawn,amount:1}]",
        "[{class:EnemySpawn,amount:1}]",
        "[{class:SpawnPath,radius:2,block:air}]",
        "[{class:Noise,scl:5,floor:moss},{class:Ore,scl:4,threshold:0.4},{class:Median,radius:1},{class:Mirror,angle:45}]",
    };

    static String filters(){
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]\n");
        Rand r = new Rand(51);
        String[] floors = {"stone", "stone", "grass", "sand-floor", "ice", "deep-water"};
        String[] walls = {"stone-wall", "sand-wall", "dune-wall", "boulder"};
        String[] ores = {"ore-copper", "ore-lead", "ore-coal"};
        for(int round = 0; round < 2; round++){
            for(String kind : KINDS){
                int w = 12 + r.random(7), h = 11 + r.random(7), seed = r.random(1, 1000000);
                short[] ids = new short[w * h * 3];
                for(int i = 0; i < w * h; i++){
                    ids[i * 3] = content.block(floors[r.random(floors.length - 1)]).id;
                    if(r.chance(0.2)) ids[i * 3 + 1] = content.block(ores[r.random(ores.length - 1)]).id;
                    if(r.chance(0.3)) ids[i * 3 + 2] = content.block(walls[r.random(walls.length - 1)]).id;
                }
                boolean spawns = kind != null && kind.contains("Spawn");
                int core = w * 3 + 3, second = w * (h - 4) + w - 4, spawn = w * 5 + w - 3;

                state.rules = new Rules();
                logic.reset();
                Mathf.rand.setSeed(seed);
                StringMap tags = new StringMap();
                if(kind != null) tags.put("genfilters", kind);
                Map map = new Map(tags);
                WorldContext context = world.filterContext(map);

                StringJoiner told = new StringJoiner(",", "[", "]");
                Cons<EventType.WorldLoadBeginEvent> begin = e -> told.add("\"begin " + context.isGenerating() + "\"");
                Cons<EventType.WorldLoadEndEvent> end = e -> told.add("\"end " + context.isGenerating() + " " + Mathf.rand.seed0 + "\"");
                Cons<EventType.WorldLoadEvent> load = e -> told.add("\"load " + context.isGenerating() + "\"");
                Events.on(EventType.WorldLoadBeginEvent.class, begin);
                Events.on(EventType.WorldLoadEndEvent.class, end);
                Events.on(EventType.WorldLoadEvent.class, load);
                context.begin();
                context.resize(w, h);
                for(int i = 0; i < w * h; i++) context.create(i % w, i / w, ids[i * 3], ids[i * 3 + 1], ids[i * 3 + 2]);
                if(spawns){
                    context.tile(core).setBlock(Blocks.coreShard, Team.sharded, 0);
                    context.tile(second).setBlock(Blocks.coreShard, Team.sharded, 0);
                    context.tile(spawn).setOverlay(Blocks.spawn);
                    context.tile(spawn + w).setOverlay(Blocks.spawn);
                }
                context.end();
                Events.remove(EventType.WorldLoadBeginEvent.class, begin);
                Events.remove(EventType.WorldLoadEndEvent.class, end);
                Events.remove(EventType.WorldLoadEvent.class, load);

                StringJoiner in = new StringJoiner(",", "[", "]"), after = new StringJoiner(",", "[", "]");
                for(short id : ids) in.add("" + id);
                for(Tile tile : world.tiles){
                    after.add("" + tile.floorID()).add("" + tile.overlayID()).add("" + tile.blockID()).add("" + tile.data);
                }
                out.add("{\"filters\":" + (kind == null ? "null" : quote(kind)) + ",\"w\":" + w + ",\"h\":" + h + ",\"seed\":" + seed +
                    ",\"spawns\":" + (spawns ? "[" + core + "," + second + "," + spawn + "," + (spawn + w) + "]" : "[]") + ",\"isMap\":" + context.isMap() +
                    ",\"in\":" + in + ",\"told\":" + told + ",\"out\":" + after + "}");
            }
        }
        return out.toString();
    }

    // What a building shows

    static String cursor(Building b){
        return ((SystemCursor)b.getCursor()).name();
    }

    static String shown(){
        StringJoiner out = new StringJoiner(",\n", "{\"buildings\":[\n", "\n],\n"), times = new StringJoiner(",", "\"times\":[", "]}\n");
        for(float ticks : new float[]{0, 59, 59.99f, 60, 599, 600, 3599, 3600, 3660, 35999, 36000, 215999, 216000, 219600, 252000, 2159999, 2160000, 9e8f, 3e11f, -60, -3600, -600, -215999, 12345.678f}){
            times.add("[" + (double)ticks + "," + quote(UI.formatTime(ticks)) + "]");
        }
        I18NBundle before = Core.bundle;
        Core.bundle = I18NBundle.createEmptyBundle();
        Core.bundle.getProperties().put("block.derelict", "Derelict");
        Core.bundle.getProperties().put("block.constructing", "{0} [under construction]");
        String emoji = Team.crux.emoji;
        Team.crux.emoji = "(crux)";
        state.rules = new Rules();
        logic.reset();
        world.resize(8, 8);
        world.tiles.fill();
        Vars.player = Player.create();
        for(Block block : new Block[]{Blocks.router, Blocks.sorter, Blocks.copperWall}){
            for(Team team : new Team[]{Team.sharded, Team.crux, Team.green, Team.derelict}){
                for(Team viewer : new Team[]{Team.sharded, Team.crux, Team.derelict}){
                    Vars.player.team(viewer);
                    Tile tile = world.tile(3, 3);
                    tile.setBlock(block, team, 0);
                    String name = tile.build.getDisplayName(), cursor = cursor(tile.build), tileName = block.getDisplayName(tile);
                    tile.setBlock(ConstructBlock.get(1), team, 0);
                    ((ConstructBlock.ConstructBuild)tile.build).current = block;
                    out.add("[" + quote(block.name) + "," + team.id + "," + viewer.id + "," + quote(name) + "," + quote(tileName) + "," + quote(cursor) +
                        "," + quote(tile.build.getDisplayName()) + "," + quote(cursor(tile.build)) + "]");
                }
            }
        }
        Vars.player = null;
        Team.crux.emoji = emoji;
        Core.bundle = before;
        return out.toString() + times;
    }

    // A launch

    // Files whose internal and local paths are in one folder each.
    static class Rooted extends arc.mock.MockFiles{
        final Path root;

        Rooted(Path root){
            this.root = root;
        }

        @Override
        public Fi get(String name, arc.Files.FileType type){
            return type == arc.Files.FileType.absolute ? new Fi(name) : new Fi(root.resolve(type.name()).resolve(name).toFile());
        }
    }

    static class App extends arc.mock.MockApplication{
        final boolean android;
        int posts;

        App(boolean android){
            this.android = android;
        }

        @Override
        public ApplicationType getType(){
            return android ? ApplicationType.android : ApplicationType.desktop;
        }

        @Override
        public void post(Runnable run){
            posts++;
        }
    }

    static class Frag extends mindustry.ui.fragments.ConsoleFragment{
        StringJoiner told;

        @Override
        public void addMessage(String message){
            told.add(quote(message));
        }
    }

    // One made without its constructor, which needs fonts.
    static <T> T blank(Class<T> type) throws Exception{
        Field field = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        field.setAccessible(true);
        return type.cast(((sun.misc.Unsafe)field.get(null)).allocateInstance(type));
    }

    static final String[][] FILES = {
        {"internal/bundles/bundle.properties", "a = Hello  [red]World[]\nb = base {0}\nc = only base\nglobal = overwritten\n"},
        {"internal/bundles/bundle_fr.properties", "a = Bonjour\nb = fran\u00e7ais {0}\n"},
        {"internal/bundles/bundle_pt_BR.properties", "a = Ol\u00e1\n"},
        {"internal/bundles/bundle_pt.properties", "a = Pt\nb = pt {0}\n"},
        {"internal/bundles/bundle_router.properties", "a = two  words[red]!\\tand\\u00a0more[]\nb = y\nc = z\n"},
        // Only where there is an outside bundle.
        {"local/bundle_en.properties", "b = outside in English\n"},
        {"local/bundle_fr.properties", "b = outside in French\n"},
        {"internal/bundles/global.properties", "global = everywhere\nfooter = \u00a9 all\n"},
    };

    static String settings() throws Exception{
        StringJoiner files = new StringJoiner(",\n", "{\"files\":[\n", "],\n"), out = new StringJoiner(",\n", "\"cases\":[\n", "]}");
        for(String[] file : FILES) files.add("[" + quote(file[0]) + "," + quote(file[1]) + "]");
        // locale setting, uiscale setting, the machine's locale, external bundle, headless, steam, android, loadLocales
        Object[][] cases = {
            {null, null, "en", null, true, false, false, true},
            {null, null, "fr", null, true, false, false, true},
            {"fr", 5, "en", null, true, false, false, true},
            {"pt_BR", 150, "en", null, true, false, true, true},
            {"pt", 10, "fr", null, true, true, false, true},
            {"de", 25, "fr", null, true, false, false, true},
            {"de", 24, "en", null, true, false, false, true},
            {"router", 200, "en", null, true, false, false, true},
            {"default", 100, "fr", "a = outside\n", true, false, false, true},
            {"fr", 75, "en", "a = outside\n", false, true, false, true},
            {"fr", 75, "en", null, false, false, false, true},
            {"fr", 5, "en", null, false, false, true, false},
        };
        Settings settings = Core.settings;
        arc.Files filesBefore = Core.files;
        Application app = Core.app;
        I18NBundle bundle = Core.bundle;
        java.util.Locale machine = java.util.Locale.getDefault();
        Log.LogHandler logger = Log.logger;
        for(Object[] c : cases){
            Path root = Files.createTempDirectory("rodustry-launch");
            for(String[] file : FILES) if(c[3] != null || !file[0].startsWith("local")) put(root, file[0], file[1]);
            if(c[3] != null) put(root, "local/bundle.properties", (String)c[3]);
            Core.files = new Rooted(root);
            App made = new App((boolean)c[6]);
            Core.app = made;
            Path data = root.resolve((boolean)c[5] ? "local/saves" : "data");
            Core.settings = new Settings();
            Core.settings.setDataDirectory(new Fi(data.toFile()));
            Core.settings.load();
            if(c[0] != null) Core.settings.put("locale", c[0]);
            if(c[1] != null) Core.settings.put("uiscale", c[1]);
            Core.settings.put("keybind-default-keyboard-select-key", 40 + out.length() % 20);
            Core.settings.forceSave();

            Core.settings = new Settings();
            Core.settings.setDataDirectory(new Fi(root.resolve("data").toFile()));
            java.util.Locale.setDefault(new java.util.Locale((String)c[2]));
            Core.bundle = null;
            headless = (boolean)c[4];
            steam = (boolean)c[5];
            loadLocales = (boolean)c[7];
            StringJoiner logged = new StringJoiner(",", "[", "]");
            Log.logger = (level, text) -> logged.add(quote(level + " " + text));
            Vars.loadSettings();

            StringJoiner texts = new StringJoiner(",", "{", "}");
            if(Core.bundle != null){
                for(String key : new String[]{"a", "b", "c", "global", "footer", "none"}) texts.add(quote(key) + ":" + quote(Core.bundle.get(key)));
            }
            out.add("{\"locale\":" + (c[0] == null ? "null" : quote(c[0])) + ",\"uiscale\":" + c[1] + ",\"machine\":" + quote(c[2]) +
                ",\"external\":" + (c[3] == null ? "null" : quote(c[3])) + ",\"headless\":" + c[4] + ",\"steam\":" + c[5] + ",\"key\":" + (40 + out.length() % 20) + ",\"isAndroid\":" + c[6] + ",\"loadLocales\":" + c[7] +
                ",\n\"after\":{\"app\":" + quote(Core.settings.getAppName()) + ",\"data\":" + quote(root.relativize(Core.settings.getDataDirectory().file().toPath())) +
                ",\"android\":" + Vars.android + ",\"locale\":" + quote(Core.settings.getString("locale")) + ",\"blocksync\":" + Core.settings.getBool("blocksync") +
                ",\"key\":" + mindustry.input.Binding.select.value.key.ordinal() + ",\"uiscale\":" + Core.settings.getInt("uiscale") + ",\"scl\":" + (double)arc.scene.ui.layout.Scl.scl() + ",\"machine\":" + quote(java.util.Locale.getDefault()) +
                ",\"bundle\":" + (Core.bundle == null ? "null" : quote(Core.bundle.getLocale())) + ",\"texts\":" + texts + ",\"posts\":" + made.posts + ",\"logged\":" + logged + "}}");
        }
        mindustry.input.Binding.select.resetToDefault();
        arc.scene.ui.layout.Scl.setProduct(1f);
        Core.settings = settings;
        Core.files = filesBefore;
        Core.app = app;
        Core.bundle = bundle;
        java.util.Locale.setDefault(machine);
        Log.logger = logger;
        headless = true;
        steam = Vars.android = false;
        loadLocales = true;
        return files.toString() + out;
    }

    static void put(Path root, String name, String text) throws Exception{
        Files.createDirectories(root.resolve(name).getParent());
        Files.write(root.resolve(name), text.getBytes(StandardCharsets.UTF_8));
    }

    static String loggers() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        Log.LogHandler logger = Log.logger;
        Settings settings = Core.settings;
        java.io.PrintStream print = System.out;
        boolean colors = Log.useColors;
        for(int i = 0; i < 4; i++){
            Path root = Files.createTempDirectory("rodustry-log");
            Core.settings = new Settings();
            Core.settings.setDataDirectory(new Fi(root.resolve("deep/data").toFile()));
            headless = i == 0;
            Log.useColors = i != 2;
            Log.level = Log.LogLevel.debug;
            loadedLogger = loadedFileLogger = false;
            Vars.ui = null;
            java.io.ByteArrayOutputStream printed = new java.io.ByteArrayOutputStream();
            System.setOut(new java.io.PrintStream(printed, true, "UTF-8"));
            StringJoiner shown = new StringJoiner(",", "[", "]");
            Vars.loadLogger();
            Vars.loadLogger();
            if(i != 3) Vars.loadFileLogger();
            else Vars.loadFileLogger(new Fi(root.resolve("other/log.txt").toFile()));
            Vars.loadFileLogger();
            say("early");
            if(i != 0){
                Frag frag = blank(Frag.class);
                frag.told = shown;
                Vars.ui = blank(UI.class);
                Vars.ui.consolefrag = frag;
                Events.fire(new EventType.ClientLoadEvent());
                say("late");
            }
            System.setOut(print);
            Path file = root.resolve(i == 3 ? "other/log.txt" : "deep/data/last_log.txt");
            out.add("{\"headless\":" + headless + ",\"colors\":" + Log.useColors + ",\"other\":" + (i == 3) + ",\"app\":" + quote(Core.settings.getAppName()) +
                ",\"printed\":" + quote(escaped(printed.toString("UTF-8"))) + ",\n\"shown\":" + escaped(shown.toString()) +
                ",\n\"file\":" + quote(escaped(new String(Files.readAllBytes(file), StandardCharsets.UTF_8))) + "}");
            Events.clear();
        }
        Log.logger = logger;
        Log.useColors = colors;
        Log.level = Log.LogLevel.info;
        Core.settings = settings;
        Vars.ui = null;
        headless = true;
        loadedLogger = loadedFileLogger = false;
        return out.toString();
    }

    static void say(String when){
        Log.debug("@ @", when, 1);
        Log.info("&lgcolored&fr @ [accent]markup[]", when);
        Log.warn("&ly" + when + " &unknown");
        Log.err("two\nlines, " + when);
        Log.log(Log.LogLevel.info, "\u001B[31mraw code\u001B[0m " + when);
        Log.logger.log(Log.LogLevel.info, "&lgunformatted&fr " + when);
    }

    // A code's escape character, which JSON can't hold as it is.
    static String escaped(String text){
        return text.replace("\u001B", "<ESC>");
    }

    static String colors() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        Rand r = new Rand(77);
        arc.Files before = Core.files;
        for(int width : new int[]{40, content.blocks().size + 9}){
            Pixmap image = new Pixmap(width, 2);
            StringJoiner in = new StringJoiner(",", "[", "]"), after = new StringJoiner(",", "[", "]"), found = new StringJoiner(",", "[", "]");
            int[] all = new int[width];
            for(int x = 0; x < width; x++){
                int rgb = r.random(1, 0xffffff) << 8, kind = r.random(5);
                int color = kind == 0 ? 0 : kind == 1 ? 255 : rgb | (kind == 2 ? 127 : kind == 3 ? 128 : kind == 4 ? r.random(1, 254) : 255);
                all[x] = color;
                image.set(x, 0, color);
                image.set(x, 1, 0xff00ffff);
                in.add("" + color);
            }
            Path root = Files.createTempDirectory("rodustry-colors");
            Core.files = new Rooted(root);
            Core.files.internal("sprites").mkdirs();
            Core.files.internal("sprites/block_colors.png").writePng(image);
            content.loadColors();
            for(Block block : content.blocks()) after.add("[" + block.mapColor.rgba() + "," + block.squareSprite + "," + block.hasColor + "]");
            for(int color : all) found.add(quote(ColorMapper.get(color | 255).name));
            out.add("{\"image\":" + in + ",\n\"blocks\":" + after + ",\n\"found\":" + found + "}");
        }
        Core.files = before;
        return out.toString();
    }
}
