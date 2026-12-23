// Rodustry: original file (GPL-3.0).
// More of the world lane's test vectors (docs/LANES.md), written to RODUSTRY_OUT/vectors:
// - world-vars.json: every static field of Vars, by name: its value for a number, a text, a boolean, a color or a list of
//   those, a file's path in the data directory, and otherwise its type and whether init() makes it.
// - world-filters.json: small maps loaded through World's filter context, with every kind of filter.
// - world-shown.json: a building's name and cursor, for a player of its team, of another and of none, and
//   UI.formatTime.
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
        return "\"" + text.toString().replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n") + "\"";
    }

    @Test
    public void write() throws Throwable{
        Path dir = Paths.get(System.getenv("RODUSTRY_OUT"), "vectors");
        Files.createDirectories(dir);
        // Before anything sets one: what the class starts with.
        String fresh = vars();
        launch();
        Files.write(dir.resolve("world-vars.json"), ("{\"fresh\":" + fresh + ",\n\"init\":" + vars() + "}\n").getBytes(StandardCharsets.UTF_8));
        Files.write(dir.resolve("world-filters.json"), filters().getBytes(StandardCharsets.UTF_8));
        Files.write(dir.resolve("world-shown.json"), shown().getBytes(StandardCharsets.UTF_8));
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
}
