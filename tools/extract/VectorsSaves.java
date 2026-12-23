// Rodustry: original file (GPL-3.0).
// The saves lane's test vectors (docs/LANES.md): what upstream's save, map and schematic code writes and reads for fixed
// inputs, written to RODUSTRY_OUT/vectors/save-<name>.json. Run it as Vectors.java is run:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsSaves.java
//
// Bytes are hex, or their length and SHA-256 when there are many. A float is its bits, a long 16 hex digits.
package rodustry;

import arc.*;
import arc.assets.*;
import arc.backend.headless.*;
import arc.files.*;
import arc.graphics.Color;
import arc.math.*;
import arc.math.geom.*;
import arc.struct.*;
import arc.struct.Queue;
import arc.util.*;
import arc.util.io.*;
import mindustry.*;
import mindustry.ai.*;
import mindustry.content.*;
import mindustry.content.TechTree.*;
import mindustry.core.*;
import mindustry.ctype.*;
import mindustry.entities.*;
import mindustry.entities.abilities.*;
import mindustry.entities.units.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.io.*;
import mindustry.io.TypeIO.*;
import mindustry.io.versions.*;
import mindustry.logic.*;
import mindustry.maps.Map;
import mindustry.maps.Maps;
import mindustry.net.Administration.*;
import mindustry.net.Net;
import mindustry.net.Packets.*;
import mindustry.type.*;
import mindustry.ui.builder.*;
import mindustry.world.*;
import mindustry.world.meta.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.lang.reflect.*;
import java.nio.ByteBuffer;
import java.nio.charset.*;
import java.nio.file.*;
import java.security.*;
import java.util.*;
import java.util.zip.*;

public class VectorsSaves{
    @Test
    public void write() throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        save(dir, "deflate", deflate());
        save(dir, "chunks", chunks());
        inGame(() -> {
            save(dir, "types", types());
            save(dir, "json", json());
            save(dir, "clients", clients());
            save(dir, "menus", menus());
            save(dir, "files", files());
            save(dir, "scenes", scenes());
            save(dir, "versions", versions());
            save(dir, "maps", maps());
            save(dir, "steps", steps());
            save(dir, "broken", broken());
            save(dir, "previews", previews());
            save(dir, "list", list());
            save(dir, "slots", slots());
        });
    }

    interface Body2{
        void run() throws Exception;
    }

    /** Runs body in a headless game with the content loaded, as upstream's own tests start one. */
    static void inGame(Body2 body) throws Throwable{
        boolean[] done = {false};
        Throwable[] error = {null};
        ApplicationCore core = new ApplicationCore(){
            @Override
            public void setup(){
                try{
                    Core.settings.setDataDirectory(new Fi(java.nio.file.Files.createTempDirectory("rodustry-saves").toFile()));
                    Vars.headless = true;
                    Vars.net = new Net(null);
                    Vars.tree = new FileTree();
                    Vars.init();
                    // The folders the game lists.
                    Vars.customMapDirectory = new Listed(Vars.customMapDirectory.file());
                    Vars.saveDirectory = new Listed(Vars.saveDirectory.file());
                    Vars.world = new World();
                    Vars.content.createBaseContent();
                    add(Vars.logic = new Logic());
                    add(Vars.netServer = new NetServer());
                    Vars.content.init();
                    body.run();
                }catch(Throwable t){
                    error[0] = t;
                }
                done[0] = true;
            }
        };
        new HeadlessApplication(core, t -> error[0] = t);
        while(!done[0] && error[0] == null) Thread.sleep(10);
        if(error[0] != null) throw error[0];
    }

    /** A file whose folder lists by name. A disk's own order isn't the same on every machine, and maps of one name keep it. */
    static class Listed extends Fi{
        Listed(java.io.File file){
            super(file);
        }

        @Override
        public Fi child(String name){
            return new Listed(super.child(name).file());
        }

        @Override
        public Fi[] list(){
            Fi[] files = super.list();
            java.util.Arrays.sort(files, java.util.Comparator.comparing(Fi::name));
            return files;
        }
    }

    static void save(java.nio.file.Path dir, String name, String text) throws Exception{
        java.nio.file.Files.write(dir.resolve("save-" + name + ".json"), text.getBytes(StandardCharsets.UTF_8));
    }

    static String hex(byte[] b){
        StringBuilder s = new StringBuilder(b.length * 2);
        for(byte x : b) s.append(String.format("%02x", x & 0xff));
        return s.toString();
    }

    static String quote(String s){
        StringBuilder b = new StringBuilder("\"");
        for(char c : s.toCharArray()){
            if(c == '"' || c == '\\') b.append('\\').append(c);
            else if(c < 32 || c > 126) b.append(String.format("\\u%04x", (int)c));
            else b.append(c);
        }
        return b.append('"').toString();
    }

    static String rows(List<String> rows){
        return "[\n" + String.join(",\n", rows) + "\n]\n";
    }

    // ---- save files

    /** Upstream's maps and its tests' old saves, by their path from upstream/mindustry. The tests' working folder is core/assets. */
    static Seq<String> filePaths(){
        Seq<String> paths = new Seq<>();
        for(String root : new String[]{"core/assets/maps", "tests/src/test/resources"}){
            new Fi("../../" + root).walk(f -> {
                if(f.extension().equals("msav")) paths.add(f.path().replace('\\', '/').substring("../../".length()));
            });
        }
        return paths.sort();
    }

    static String sha(byte[] b) throws Exception{
        return hex(java.security.MessageDigest.getInstance("SHA-256").digest(b));
    }

    static String digest(byte[] b) throws Exception{
        return "[" + b.length + ", " + quote(sha(b)) + "]";
    }

    /** The sets and maps by content, whose order is of the content's identity hashes, so another each run: their items sorted. */
    static String ordered(String json){
        java.util.regex.Matcher m = java.util.regex.Pattern.compile(
            "(blockLimits|bannedBlocks|bannedUnits|revealedBlocks|researched|placedBlockCount|destroyedBlockCount|coreItemCount):([\\[{](?:values:\\[)?)([^\\[\\]{}]*)[\\]}]").matcher(json);
        StringBuilder b = new StringBuilder();
        int last = 0;
        while(m.find()){
            String[] items = m.group(3).split(",");
            Arrays.sort(items);
            b.append(json, last, m.start(3)).append(String.join(",", items));
            last = m.end(3);
        }
        return b.append(json.substring(last)).toString();
    }

    /** What the current game writes: its save's regions, each as its size and SHA-256, but the meta's as its tags. */
    static byte[] writeSave(SaveOptions options){
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        SaveIO.write(out, options);
        return out.toByteArray();
    }

    /** What loading depends on besides the save: random numbers, and the next entity's ID, for a save from before they were kept. */
    static void begin(int seed) throws Exception{
        Mathf.rand.setSeed(seed);
        Field lastId = EntityGroup.class.getDeclaredField("lastId");
        lastId.setAccessible(true);
        lastId.setInt(null, 0);
    }

    /** An exception and its causes. The ones the JVM makes lose their message once thrown often enough, so they have none here. */
    static String causes(Throwable t){
        StringBuilder b = new StringBuilder();
        for(; t != null; t = t.getCause()){
            b.append(b.length() == 0 ? "" : " < ").append(t.getClass().getName());
            if(!(t instanceof NullPointerException || t instanceof IndexOutOfBoundsException || t instanceof ClassCastException)) b.append(": ").append(t.getMessage());
        }
        return b.toString();
    }

    static String written() throws Exception{
        byte[] save;
        try{
            save = writeSave(new SaveOptions());
        }catch(Throwable t){
            return quote(causes(t));
        }
        return regions(save);
    }

    static String regions(byte[] save) throws Exception{
        DataInputStream in = new DataInputStream(new ByteArrayInputStream(save));
        List<String> parts = new ArrayList<>();
        parts.add(Integer.toString(in.readInt()));
        parts.add(Integer.toString(in.readInt()));
        byte[] meta = new byte[in.readInt()];
        in.readFully(meta);
        DataInputStream tags = new DataInputStream(new ByteArrayInputStream(meta));
        List<String> pairs = new ArrayList<>();
        for(int n = tags.readShort(); n > 0; n--){
            String key = tags.readUTF(), value = ordered(tags.readUTF());
            if(key.equals("saved")) value = "";
            pairs.add(quote(key) + ", " + (value.length() <= 64 ? quote(value) : quote(sha(value.getBytes(StandardCharsets.UTF_8)))));
        }
        parts.add("[" + String.join(", ", pairs) + "]");
        while(in.available() > 0){
            byte[] region = new byte[in.readInt()];
            in.readFully(region);
            // A patch from before patches had names gets a random one.
            if(parts.size() == 3) region = new String(region, StandardCharsets.ISO_8859_1).replaceAll("patch-[0-9a-f-]{36}", "patch-").getBytes(StandardCharsets.ISO_8859_1);
            parts.add(digest(region));
        }
        return "[" + String.join(", ", parts) + "]";
    }



    /**
     * Each of upstream's maps and old saves: what its map and its meta say, what the game writes once it has loaded it,
     * and what loading that and writing it again gives if that isn't the same. Then what loading it as a map to play gives, filters
     * and all, for the ones that have filters of their own.
     */
    static String files() throws Exception{
        List<String> rows = new ArrayList<>();
        Field posted = HeadlessApplication.class.getDeclaredField("runnables");
        for(String path : filePaths()){
            Fi file = new Fi("../../" + path);
            Map map = MapIO.createMap(file, false);
            SaveMeta meta = SaveIO.getMeta(file);
            StringJoiner row = new StringJoiner(", ", "{", "}");
            row.add("\"path\": " + quote(path));
            row.add("\"map\": [" + map.version + ", " + map.build + ", " + map.width + ", " + map.height + ", " + quote(map.name()) + ", " + quote(map.author()) + ", " + map.tags.size + "]");
            row.add("\"meta\": [" + meta.version + ", " + meta.build + ", " + quote(Long.toString(meta.timestamp)) + ", " + meta.timePlayed + ", " + meta.wave + ", " + meta.mods.length + ", " + meta.isMap() + ", " + meta.tags.size + ", " + (meta.map == null) + "]");
            begin(rows.size());
            MapIO.loadMap(map);
            String written = written();
            row.add("\"written\": " + written);
            if(written.startsWith("[")){
                begin(rows.size());
                SaveIO.load(new ByteArrayInputStream(writeSave(new SaveOptions())), Vars.world.context);
                String again = written();
                if(!again.equals(written)) row.add("\"again\": " + again);
            }
            String filters = map.tags.get("genfilters", "");
            if(filters.contains("class")){
                String played;
                try{
                    begin(rows.size());
                    Vars.world.loadMap(map);
                    played = written();
                }catch(Throwable t){
                    played = quote(causes(t));
                }
                row.add("\"played\": " + played);
            }
            rows.add(row.toString());
            // What the game posted for its next frame, which never comes here, holds on to each world.
            posted.setAccessible(true);
            ((TaskQueue)posted.get(Core.app)).clear();
        }
        return rows(rows);
    }

    /** A world made from a seed: tests/core/io/SaveVersion.spec.luau makes the same. Returns how it is saved. */
    static SaveOptions scene(int seed) throws Exception{
        Rand r = new Rand(seed);
        Vars.logic.reset();
        begin(seed);
        int width = r.random(20, 50), height = r.random(20, 50);
        Block[] sceneBlocks = {Blocks.duo, Blocks.router, Blocks.mender, Blocks.battery, Blocks.container, Blocks.switchBlock, Blocks.coreShard, Blocks.solarPanel};
        UnitType[] sceneUnits = {UnitTypes.dagger, UnitTypes.flare, UnitTypes.mono, UnitTypes.mega, UnitTypes.nova, UnitTypes.risso, UnitTypes.toxopid, UnitTypes.elude, UnitTypes.alpha, UnitTypes.stell, UnitTypes.crawler};
        Block[] floors = {Blocks.stone, Blocks.water, Blocks.sand, Blocks.space};
        Block[] overlays = {Blocks.air, Blocks.oreCopper, Blocks.oreLead, Blocks.spawn};
        Block[] walls = {Blocks.air, Blocks.air, Blocks.air, Blocks.stoneWall, Blocks.boulder};

        Vars.state.rules.fog = seed % 2 == 0;
        Vars.state.rules.staticFog = seed % 4 != 0;
        Vars.state.rules.planet = seed % 3 == 0 ? Planets.erekir : Planets.serpulo;
        Vars.state.rules.waveSpacing = r.random(1, 9000);
        Vars.state.rules.tags.put("seed", "" + seed);
        Vars.state.rules.spawns = Vars.waves.get().copy();
        Vars.state.rules.objectives.add(new MapObjectives.ItemObjective(Items.lead, r.random(1, 90)), new MapObjectives.FlagObjective("flag", "text"));

        Vars.world.loadGenerator(width, height, tiles -> {
            Block floor = floors[0], overlay = overlays[0], wall = walls[0];
            for(int y = 0; y < height; y++){
                for(int x = 0; x < width; x++){
                    if(r.random(0, 9) == 0) floor = floors[r.random(0, floors.length - 1)];
                    if(r.random(0, 5) == 0) overlay = overlays[r.random(0, overlays.length - 1)];
                    if(r.random(0, 3) == 0) wall = walls[r.random(0, walls.length - 1)];
                    tiles.set(x, y, new Tile(x, y, floor, overlay, wall));
                }
            }
        });

        for(int i = 0; i < 25; i++){
            Block block = sceneBlocks[r.random(0, sceneBlocks.length - 1)];
            Tile tile = Vars.world.tile(r.random(4, width - 5), r.random(4, height - 5));
            tile.setBlock(block, Team.all[r.random(0, 3)], r.random(0, 3));
            tile.build.health = r.random(1, 40);
            if(tile.build.items != null) tile.build.items.add(Items.copper, r.random(1, 9));
        }
        for(int i = 0; i < 12; i++){
            Tile tile = Vars.world.tile(r.random(0, width - 1), r.random(0, height - 1));
            tile.data = (byte)r.random(-128, 127);
            tile.floorData = (byte)r.random(-128, 127);
            tile.overlayData = (byte)r.random(-128, 127);
            tile.extraData = r.nextInt();
        }

        Object[] configs = {null, 5, "text", new Point2(3, -4), Items.lead, UnitTypes.dagger, true, 2.5f, new int[]{1, 2}, Team.crux};
        for(int i = 0; i < 20; i++){
            Team.all[r.random(0, 4)].data().plans.addLast(new Teams.BlockPlan(r.random(0, width - 1), r.random(0, height - 1), (short)r.random(0, 3),
                sceneBlocks[r.random(0, sceneBlocks.length - 1)], configs[r.random(0, configs.length - 1)]));
        }

        for(int i = 0; i < 14; i++){
            Unit unit = sceneUnits[r.random(0, sceneUnits.length - 1)].create(Team.all[r.random(1, 4)]);
            unit.set(r.random(0, width * 8), r.random(0, height * 8));
            unit.rotation = r.random(0, 359);
            unit.health = r.random(1, 60);
            if(r.nextInt(2) == 0) unit.apply(StatusEffects.burning, r.random(20, 90));
            if(r.nextInt(2) == 0) unit.apply(StatusEffects.boss);
            if(r.nextInt(2) == 0) unit.addItem(Items.scrap, r.random(1, 5));
            if(r.nextInt(2) == 0) unit.flag = r.random(1, 1000);
            unit.add();
        }
        for(int i = 0; i < 5; i++) Fires.create(Vars.world.tile(r.random(0, width - 1), r.random(0, height - 1)));
        for(int i = 0; i < 5; i++) Puddles.deposit(Vars.world.tile(r.random(0, width - 1), r.random(0, height - 1)), Liquids.slag, r.random(1, 50));
        Weathers.rain.create(0.5f, r.random(100, 900));
        Weathers.sporestorm.create();

        Vars.state.wave = r.random(2, 99);
        Vars.state.wavetime = r.random(1, 9999) / 7f;
        Vars.state.tick = r.random(1, 999999) / 3d;
        Vars.state.stats.enemyUnitsDestroyed = r.random(1, 50);
        Vars.state.stats.placedBlockCount.put(Blocks.duo, 4);
        Vars.state.mapLocales.put("en", StringMap.of("greeting", "Hello, " + seed));
        for(int i = 0; i < 4; i++) Vars.state.markers.add(r.random(-5, 500), new MapObjectives.TextMarker("marker " + i, r.random(0, 99), r.random(0, 99)));

        SaveOptions options = new SaveOptions();
        if(r.nextInt(2) == 0) options.extraTags = StringMap.of("name", "scene", "wave", "overwritten", "author", "nobody");
        return options;
    }

    /** What worlds made from a seed are saved as, and saved as again once loaded. */
    static String scenes() throws Exception{
        List<String> rows = new ArrayList<>();
        for(int seed = 0; seed < 24; seed++){
            SaveOptions options = scene(seed);
            byte[] save = writeSave(options);
            begin(seed);
            SaveIO.load(new ByteArrayInputStream(save), Vars.world.context);
            rows.add("[" + regions(save) + ", " + regions(writeSave(options)) + "]");
        }
        return rows(rows);
    }

    /** Where each region's bytes are in a save: its length's place, then the next region's. */
    static int[] regionStarts(byte[] save){
        java.nio.ByteBuffer b = java.nio.ByteBuffer.wrap(save);
        int[] starts = new int[8];
        starts[0] = 8;
        for(int i = 0; i < 7; i++) starts[i + 1] = starts[i] + 4 + b.getInt(starts[i]);
        return starts;
    }

    /**
     * What a save with one thing wrong does: rows of a scene's seed, the change (cut the file, or set a byte), the region
     * and the place in it (its length's four bytes first), the new byte, and then what loading throws, or what the game
     * writes afterwards. Region -1 is what comes before the first. The meta, region 0, is left whole but for its length,
     * as its saved time is another every run.
     */
    static String broken() throws Exception{
        List<String> rows = new ArrayList<>();
        Rand r = new Rand(77);
        for(int i = 0; i < 160; i++){
            int seed = i % 24;
            byte[] save = writeSave(scene(seed));
            int[] starts = regionStarts(save);
            boolean cut = i % 4 == 0;
            int region = i % 10 == 9 ? -1 : r.random(1, 6);
            int from = region == -1 ? 0 : starts[region], to = region == -1 ? 8 : starts[region + 1];
            // Half of them near the region's start, where its sizes and types are.
            int at = Math.min(from + (r.nextInt(2) == 0 ? r.random(0, 12) : r.random(0, to - from - 1)), to - 1);
            int value = r.random(0, 255);
            if(cut) save = Arrays.copyOf(save, at);
            else save[at] = (byte)value;

            begin(seed);
            String result;
            try{
                SaveIO.load(new ByteArrayInputStream(save), Vars.world.context);
                result = written();
            }catch(Throwable t){
                result = quote(causes(t));
            }
            rows.add("[" + seed + ", " + cut + ", " + region + ", " + (at - from) + ", " + value + ", " + result + "]");
        }
        return rows(rows);
    }

    static final String[] OLD_BASES = {"tests/src/test/resources/77.msav", "core/assets/maps/default/triad.msav", "core/assets/maps/default/glacier.msav",
        "core/assets/maps/serpulo/frozenForest.msav", "core/assets/maps/serpulo/fungalPass.msav"};

    /** A save's bytes with another version, and with the regions given in place of its own (null keeps one). */
    static byte[] remade(byte[] save, int version, byte[]... regions) throws IOException{
        DataInputStream in = new DataInputStream(new ByteArrayInputStream(save));
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        DataOutputStream out = new DataOutputStream(bytes);
        out.writeInt(in.readInt());
        in.readInt();
        out.writeInt(version);
        for(int i = 0; in.available() > 0; i++){
            byte[] region = new byte[in.readInt()];
            in.readFully(region);
            if(i < regions.length && regions[i] != null) region = regions[i];
            out.writeInt(region.length);
            out.write(region);
        }
        return bytes.toByteArray();
    }

    static String loadedAs(int seed, byte[] save) throws Exception{
        begin(seed);
        try{
            SaveIO.load(new ByteArrayInputStream(save), Vars.world.context);
        }catch(Throwable t){
            return quote(causes(t));
        }
        return written();
    }

    static final String[] PATCHES = {"{\"name\":\"old\",\"block\":{\"duo\":{\"health\":777}},\"item\":{\"copper\":{\"cost\":3}}}", "{unit.dagger.speed: 2}", "{broken", "{block: {nope: {health: 1}}}"};

    /**
     * Saves of the versions no file is left of. First, some files read as if they were of every version, which some are and
     * others fail as: [file, version, what comes of it]. Then ones with a region of the old form, made here: [file or
     * scene, version, the region's place, its bytes, what comes of it].
     */
    static String versions() throws Exception{
        List<String> rows = new ArrayList<>();
        for(int i = 0; i < OLD_BASES.length; i++){
            byte[] save = new InflaterInputStream(new Fi("../../" + OLD_BASES[i]).read()).readAllBytes();
            for(int version = 1; version <= 13; version++){
                // Read as version 12, the older ones have a size that Java's memory is too small for, and so has the first, now and
                // then, as version 11.
                if(version == 12 && i < 4 || version == 11 && i == 0) continue;
                rows.add("[" + i + ", " + version + ", " + loadedAs(version, remade(save, version)) + "]");
            }
        }

        byte[] first = new InflaterInputStream(new Fi("../../" + OLD_BASES[0]).read()).readAllBytes();
        byte[] entities = bytes(out -> {
            out.writeInt(2);
            for(int team = 1; team <= 2; team++){
                out.writeInt(team);
                out.writeInt(3);
                for(int i = 0; i < 3; i++){
                    out.writeShort(10 + i);
                    out.writeShort(20 * team);
                    out.writeShort(i);
                    out.writeShort(Blocks.sorter.id - i);
                    out.writeInt(i * 7);
                }
            }
            // Two groups of old entities, skipped.
            out.writeByte(2);
            out.writeInt(1);
            out.writeShort(3);
            out.write(new byte[3]);
            out.writeInt(0);
        });
        rows.add("[0, 3, 3, " + quote(hex(entities)) + ", " + loadedAs(3, remade(first, 3, null, null, null, entities)) + "]");
        byte[] legacy = Arrays.copyOfRange(entities, entities.length - 14, entities.length);
        rows.add("[0, 2, 3, " + quote(hex(legacy)) + ", " + loadedAs(2, remade(first, 2, null, null, null, legacy)) + "]");

        for(int seed = 0; seed < 4; seed++){
            int from = seed;
            byte[] save = writeSave(scene(seed));
            byte[] patches = bytes(out -> {
                out.writeInt(1);
                out.writeInt(from + 1);
                for(int i = 0; i <= from; i++){
                    out.writeInt(PATCHES[i].length());
                    out.writeBytes(PATCHES[i]);
                }
                out.writeInt(from % 2);
                if(from % 2 == 1){
                    out.writeUTF("image.png");
                    out.writeShort(3);
                    out.writeShort(4);
                    out.writeInt(5);
                    out.write(new byte[]{1, 2, 3, 4, 5});
                }
            });
            rows.add("[\"scene " + seed + "\", 12, 1, " + quote(hex(patches)) + ", " + loadedAs(seed, remade(save, 12, null, patches)) + "]");

            // Version 11 had the content before the patches.
            byte[] simple = bytes(out -> {
                out.writeByte(from + 1);
                for(int i = 0; i <= from; i++){
                    out.writeInt(PATCHES[i].length());
                    out.writeBytes(PATCHES[i]);
                }
            });
            save = writeSave(scene(seed));
            int[] starts = regionStarts(save);
            byte[] content = Arrays.copyOfRange(save, starts[2] + 4, starts[3]);
            rows.add("[\"scene " + seed + "\", 11, 2, " + quote(hex(simple)) + ", " + loadedAs(seed, remade(save, 11, null, content, simple)) + "]");
        }
        Vars.logic.reset();
        return rows(rows);
    }

    static String image(arc.graphics.Pixmap pixmap) throws Exception{
        byte[] bytes = new byte[pixmap.width * pixmap.height * 4];
        for(int i = 0; i < bytes.length; i++) bytes[i] = pixmap.pixels.get(i);
        String result = pixmap.width + "x" + pixmap.height + " " + hex(MessageDigest.getInstance("SHA-256").digest(bytes));
        pixmap.dispose();
        return result;
    }

    static String teams(Map map){
        IntSeq teams = map.teams.iterator().toArray();
        teams.sort();
        return teams.toString(" ");
    }

    /**
     * For each file, its preview (or why there is none), spawns and teams. A tile asks the world for its place in it, so
     * every third file has a world of another size, too narrow or too wide. Every fifth also has the picture and the image of the loaded
     * world, and the blocks a world that image is read into has.
     */
    static String previews() throws Exception{
        List<String> rows = new ArrayList<>();
        ColorMapper.load();
        for(String path : filePaths()){
            int i = rows.size();
            Map map = MapIO.createMap(new Fi("../../" + path), false);
            Vars.logic.reset();
            Vars.world.resize(i % 3 != 2 ? map.width : i % 2 == 0 ? map.width - 7 : map.width + 7, map.height);
            String preview;
            try{
                preview = image(MapIO.generatePreview(map));
            }catch(Throwable t){
                preview = causes(t);
            }
            StringJoiner row = new StringJoiner(", ", "[", "]");
            row.add(quote(preview)).add(map.spawns + "").add(quote(teams(map)));
            if(i % 5 == 0){
                begin(i);
                MapIO.loadMap(map);
                row.add(quote(image(MapIO.generatePreview(Vars.world.tiles))));
                arc.graphics.Pixmap written = MapIO.writeImage(Vars.world.tiles);
                Vars.logic.reset();
                Vars.world.loadGenerator(written.width, written.height, tiles -> {
                    tiles.fill();
                    MapIO.readImage(written, tiles);
                });
                StringBuilder blocks = new StringBuilder();
                for(Tile tile : Vars.world.tiles) blocks.append(tile.floorID()).append(' ').append(tile.overlayID()).append(' ').append(tile.blockID()).append(',');
                row.add(quote(image(written))).add(shaOf(blocks.toString()));
            }
            rows.add(row.toString());
        }
        Vars.logic.reset();
        return rows(rows);
    }

    /** The maps, each its name, whether it is custom and its file's name. */
    static String listed(Seq<Map> maps){
        return maps.toString(", ", m -> m.plainName() + (m.custom ? "* " : " ") + m.file.name());
    }

    static String looked(Map map){
        return map == null ? "null" : map.plainName() + " " + map.spawns + " [" + teams(map) + "] " + (map.texture == null ? "none" : map.texture.width + "x" + map.texture.height);
    }

    /** What the game posted for its next frame. */
    static void frame() throws Exception{
        posted().run();
    }

    static TaskQueue posted() throws Exception{
        Field posted = HeadlessApplication.class.getDeclaredField("runnables");
        posted.setAccessible(true);
        return (TaskQueue)posted.get(Core.app);
    }

    /** What a client's list of saves (Saves) does: saving, playing, autosaving, pictures, importing, and which save is which sector's. */
    static String slots() throws Exception{
        List<String> rows = new ArrayList<>();
        arc.graphics.GL20 gl = Core.gl, gl20 = Core.gl20;
        AssetManager assets = Core.assets;
        arc.graphics.Camera camera = Core.camera;
        arc.scene.Scene ui = Core.scene;
        Player player = Vars.player;
        Core.gl = Core.gl20 = new arc.mock.MockGL20();
        Core.assets = new AssetManager(Fi::new);
        Core.camera = new arc.graphics.Camera();
        Vars.player = Player.create();
        Vars.control = control();
        // As a client's launcher does: a sector's information goes into the settings.
        Core.settings.setJson(JsonIO.json);
        Vars.renderer = made(Renderer.class);
        mindustry.graphics.MinimapRenderer minimap = made(mindustry.graphics.MinimapRenderer.class);
        set(Vars.renderer, "minimap", minimap);
        arc.graphics.Pixmap picture = new arc.graphics.Pixmap(5, 4);
        for(int i = 0; i < 20; i++) picture.set(i % 5, i / 5, i * 0x0c0a0801 + 255);
        set(minimap, "pixmap", picture);
        set(Vars.renderer, "blocks", made(StillBlocks.class));
        Fi folder = Vars.saveDirectory;
        for(Fi file : folder.list()) file.delete();
        for(Fi file : Vars.mapPreviewDirectory.list()) file.delete();
        frame();
        Saves saves = Vars.control.saves;
        float delta = Time.delta;
        Time.delta = 1f;
        try{
            client(rows, "none", () -> { saves.load(); return saves.getSaveSlots().size + " " + saves.getLastSector() + " " + saves.getCurrent() + " " + saves.getNextSlotFile().name(); });
            scene(1);
            client(rows, "added in the menu", () -> { Saves.SaveSlot slot = saves.addSave("first"); return slot(slot) + " " + (saves.getCurrent() == null); });
            step(rows, "its files", () -> names(folder) + " " + names(Vars.mapPreviewDirectory) + " " + image(new arc.graphics.Pixmap(Vars.mapPreviewDirectory.child("save_slot_0.png"))));
            scene(2);
            Vars.state.set(GameState.State.playing);
            client(rows, "added in a game", () -> slot(saves.addSave("second")) + " " + (saves.getCurrent() == saves.getSaveSlots().get(1)));
            Saves.SaveSlot first = saves.getSaveSlots().get(0), second = saves.getSaveSlots().get(1);
            client(rows, "played", () -> {
                saves.update();
                long before = saves.getTotalPlaytime();
                set(saves, "lastTimestamp", Time.millis() - 3725000L);
                saves.update();
                String playing = second.getPlayTime();
                saves.addSave("third");
                return before + " " + playing + " " + saves.getTotalPlaytime() / 1000 + " " + second.getPlayTime() + " " + saves.getCurrent().getName() + " " + saves.getCurrent().meta.timePlayed / 1000;
            });
            Core.scene = made(arc.scene.Scene.class);
            for(boolean dialog : new boolean[]{false, true}){
                client(rows, "paused, " + dialog, () -> {
                    Vars.state.set(GameState.State.paused);
                    set(Core.scene, "scrollFocus", dialog ? made(arc.scene.ui.Dialog.class) : null);
                    set(saves, "totalPlaytime", 0L);
                    set(saves, "lastTimestamp", Time.millis() - 9000L);
                    saves.update();
                    Vars.state.set(GameState.State.playing);
                    return "" + saves.getTotalPlaytime() / 1000;
                });
            }
            Core.settings.put("saveinterval", 1);
            posted().clear();
            client(rows, "autosaved", () -> {
                set(saves, "time", 0f);
                Vars.state.wave = 1234;
                for(int i = 0; i < 60; i++) saves.update();
                String before = saves.getCurrent().getWave() + " " + saves.isSaving();
                saves.update();
                return before + " " + saves.getCurrent().getWave() + " " + saves.isSaving();
            });
            client(rows, "after it", () -> { Thread.sleep(300); frame(); return "" + saves.isSaving(); });
            String[] cases = {"disabled", "over", "off", "none", "menu"};
            for(String now : cases){
                client(rows, "not autosaved, " + now, () -> {
                    Saves.SaveSlot slot = saves.getSaveSlots().peek();
                    set(saves, "current", slot);
                    Vars.state.set(GameState.State.playing);
                    Vars.state.wave = 77;
                    if(now.equals("disabled")) Vars.disableSave = true;
                    if(now.equals("over")) Vars.state.gameOver = true;
                    if(now.equals("off")) slot.setAutosave(false);
                    if(now.equals("none")) saves.resetSave();
                    if(now.equals("menu")) Vars.state.set(GameState.State.menu);
                    for(int i = 0; i < 130; i++) saves.update();
                    String result = slot.getWave() + " " + slot.isAutosave() + " " + (saves.getCurrent() == slot) + " " + (saves.getTotalPlaytime() == 0);
                    Vars.disableSave = false;
                    Vars.state.gameOver = false;
                    slot.setAutosave(true);
                    return result;
                });
            }
            client(rows, "renamed", () -> { first.setName("another"); return slot(first); });

            // What a client keeps of itself.
            scene(3);
            Vars.state.set(GameState.State.playing);
            Vars.player.set(123.5f, 67.25f);
            Vars.player.team(Team.crux);
            Vars.control.input.controlledType = UnitTypes.mega;
            Vars.control.input.controlGroups[2] = IntSeq.with(4, 5, 6);
            set(saves, "totalPlaytime", 61000L);
            client(rows, "a client's save", () -> { second.save(); return regions(inflated(second.file)) + " " + slot(second); });
            Fi out = Vars.dataDirectory.child("exported.msav");
            client(rows, "exported", () -> { first.exportFile(out); return "" + Arrays.equals(out.readBytes(), first.file.readBytes()); });
            client(rows, "exported with its assets", () -> { second.meta.tags.put("hasExternalAssets", "true"); second.exportFile(out); return regions(inflated(out)) + " " + second.hasExternalAssets(); });
            client(rows, "export of nothing", () -> { saves.new SaveSlot(folder.child("missing.msav")).exportFile(out); return "done"; });
            client(rows, "imported", () -> { Saves.SaveSlot slot = saves.importSave(out); return slot(slot) + " " + (saves.getCurrent() == slot) + " " + saves.getSaveSlots().size + " " + names(folder); });
            client(rows, "import of nothing", () -> saves.importSave(folder.child("missing.msav")).getName());
            Fi text = Vars.dataDirectory.child("text.msav");
            text.writeString("not a save");
            client(rows, "import of no save", () -> saves.importSave(text).getName());
            client(rows, "after imports", () -> saves.getSaveSlots().size + " " + names(folder) + " " + saves.getCurrent().getName());

            Vars.player.set(0f, 0f);
            Vars.player.team(Team.sharded);
            Vars.control.input.controlledType = null;
            Vars.control.input.controlGroups = new IntSeq[10];
            client(rows, "loaded", () -> {
                second.load();
                IntSeq[] groups = Vars.control.input.controlGroups;
                return slot(second) + " " + saves.getTotalPlaytime() + " " + Vars.player.x + " " + Vars.player.y + " " + Core.camera.position + " " + Vars.player.team().name + " " + Vars.control.input.controlledType.name + " " + groups[2] + " " + groups[1] + " " + Vars.world.width();
            });
            client(rows, "loaded and saved", () -> written());
            client(rows, "loaded nothing", () -> { saves.new SaveSlot(folder.child("missing.msav")).load(); return "done"; });
            client(rows, "in the menu", () -> { Vars.state.set(GameState.State.playing); set(saves, "current", second); Vars.state.set(GameState.State.menu); return saves.getTotalPlaytime() + " " + (saves.getCurrent() == null); });

            // Pictures.
            Fi seen = Vars.mapPreviewDirectory.child("save_slot_1.png");
            client(rows, "picture", () -> {
                boolean before = second.previewTexture() == null;
                Core.assets.finishLoading();
                arc.graphics.Texture texture = second.previewTexture();
                return before + " " + texture.width + "x" + texture.height;
            });
            client(rows, "saved again", () -> { second.save(); return "" + Core.assets.isLoaded(seen.path() + ".spreview"); });
            client(rows, "picture of a new save", () -> "" + (second.previewTexture() == null));
            Core.assets.finishLoading();
            client(rows, "picture again", () -> "" + (second.previewTexture() != null));
            client(rows, "no picture", () -> { seen.delete(); return "" + (second.previewTexture() == null); });
            client(rows, "broken picture", () -> {
                Fi broken = Vars.mapPreviewDirectory.child("save_slot_0.png");
                broken.writeString("not a picture");
                boolean before = first.previewTexture() == null;
                try{
                    Core.assets.finishLoading();
                }catch(Throwable t){
                    return before + " " + broken.exists() + " " + t.getClass().getName();
                }
                return before + " " + broken.exists();
            });

            Field format = Saves.class.getDeclaredField("dateFormat");
            format.setAccessible(true);
            ((java.text.DateFormat)format.get(null)).setTimeZone(TimeZone.getTimeZone("UTC"));
            // As Control names a new game's save.
            java.text.SimpleDateFormat named = new java.text.SimpleDateFormat("MMM dd h:mm", Locale.getDefault());
            named.setTimeZone(TimeZone.getTimeZone("UTC"));
            for(long at : new long[]{0, 951782400000L, 951868799999L, 1709210096000L, 1766440000000L, 1798761599000L, 4107542400000L, -1000L, 43200000L, 46799000L}){
                client(rows, "date " + at, () -> { first.meta.timestamp = at; return first.getDate() + " " + first.getTimestamp() + " " + named.format(new Date(at)); });
            }

            UI shown = (UI)unsafe().allocateInstance(ShownUI.class);
            Vars.ui = shown;
            Core.bundle = arc.util.I18NBundle.createEmptyBundle();
            for(String[] mods : new String[][]{{}, {"one:1.0", "two:2"}}){
                client(rows, "cautious " + mods.length, () -> {
                    first.meta.mods = mods;
                    ShownUI.shown = "";
                    first.cautiousLoad(() -> ShownUI.shown += "run");
                    return ShownUI.shown;
                });
            }
            Vars.ui = null;

            // Sectors.
            scene(4);
            Vars.state.set(GameState.State.playing);
            Sector zero = SectorPresets.groundZero.sector;
            zero.save = null;
            Vars.state.rules.sector = zero;
            client(rows, "sector saved", () -> {
                saves.saveSector(zero);
                return slot(zero.save) + " " + (saves.getLastSector() == zero.save) + " " + Core.settings.getString("last-sector-save") + " " + saves.getSaveSlots().size;
            });
            client(rows, "sector saved again", () -> { Saves.SaveSlot slot = zero.save; slot.setAutosave(false); saves.saveSector(zero); return (zero.save == slot) + " " + slot.isAutosave() + " " + saves.getSaveSlots().size + " " + names(folder); });
            client(rows, "sector captured", () -> {
                Vars.state.rules.waves = Vars.state.rules.attackMode = true;
                Logic.sectorCapture();
                Rules kept = zero.save.meta.rules;
                return zero.info.wasCaptured + " " + kept.waves + " " + kept.attackMode + " " + kept.disableWorldProcessors + " " + (saves.getCurrent() == zero.save);
            });
            client(rows, "sector played", () -> {
                zero.planet.stats().playtime = 0;
                set(saves, "lastTimestamp", Time.millis() - 5000L);
                saves.update();
                return "" + zero.planet.stats().playtime / 1000;
            });
            client(rows, "deleted", () -> { Fi file = first.file; first.delete(); return file.exists() + " " + saves.getSaveSlots().size + " " + (saves.getCurrent() == zero.save) + " " + names(folder); });
            client(rows, "deleted while played", () -> { set(saves, "current", second); second.delete(); return saves.getSaveSlots().size + " " + saves.getCurrent() + " " + names(folder); });
            client(rows, "all deleted", () -> { saves.deleteAll(); return saves.getSaveSlots().size + " " + names(folder); });

            // Loading: each a file, its sector, its preset's name (null for none, from before saves had one), and its build.
            for(Fi file : folder.list()) file.delete();
            Object[][] files = {
                {"sector-serpulo-170", 170, "groundZero", 158}, {"sector-serpulo-3", 3, null, 146}, {"sector-serpulo-213", 213, null, 146},
                {"sector-serpulo-165", 165, null, 146}, {"sector-serpulo-216", 216, "navalFortress", 146}, {"sector-serpulo-50", 50, "", 158},
                {"sector-serpulo-60", 60, "nothing", 158}, {"sector-serpulo-23", 21, "fungalPass", 158}, {"sector-serpulo-221", 21, "fungalPass", 158},
                {"sector-serpulo-245", 245, "", 150}, {"sector-serpulo-246", 246, "", 157}, {"sector-serpulo-242", 242, "", 146},
                {"sector-serpulo-95", 95, "fallenVessel", 158}, {"sector-erekir-10", 10, "onset", 158}, {"plain", -1, "", 158},
                {"sector-serpulo-1-backup", 1, "", 158}
            };
            for(Planet planet : new Planet[]{Planets.serpulo, Planets.erekir}){
                for(Sector sector : planet.sectors){
                    sector.save = null;
                    sector.info = new SectorInfo();
                    Core.settings.remove(planet.name + "-s-" + sector.id + "-info");
                }
            }
            Vars.logic.reset();
            for(Object[] file : files){
                scene(5);
                int id = (Integer)file[1];
                Vars.state.rules.sector = id == -1 ? null : (((String)file[0]).contains("erekir") ? Planets.erekir : Planets.serpulo).sectors.get(id);
                byte[] save = writeSave(new SaveOptions());
                try(OutputStream to = new DeflaterOutputStream(folder.child(file[0] + ".msav").write(false))){
                    to.write(tagged(save, "sectorPreset", (String)file[2], "build", "" + file[3]));
                }
            }
            for(Object[] file : files){
                int id = (Integer)file[1];
                if(id == -1) continue;
                Planet planet = ((String)file[0]).contains("erekir") ? Planets.erekir : Planets.serpulo;
                SectorInfo info = new SectorInfo();
                info.wave = 1000 + id;
                Core.settings.putJson(planet.name + "-s-" + id + "-info", info);
            }
            folder.child("text.msav").writeString("not a save");
            Vars.logic.reset();
            Core.settings.put("save-sector-serpulo-50-name", "mine");
            Core.settings.put("last-sector-save", "mine");
            Vars.hadSerpuloRemaps = false;
            Saves again = new Saves();
            Vars.control.saves = again;
            client(rows, "loaded all", () -> { again.load(); return again.getSaveSlots().size + " " + Vars.hadSerpuloRemaps + " " + again.getLastSector().file.name() + " " + names(folder); });
            Seq<Saves.SaveSlot> sorted = again.getSaveSlots().copy();
            sorted.sort(Structs.comparing(s -> s.file.name()));
            for(Saves.SaveSlot slot : sorted) client(rows, "slot " + slot.file.name(), () -> slot(slot));
            for(Planet planet : new Planet[]{Planets.serpulo, Planets.erekir}){
                for(Sector sector : planet.sectors){
                    String key = planet.name + "-s-" + sector.id + "-info";
                    if(sector.save == null && sector.info.wave == 1 && !Core.settings.has(key)) continue;
                    client(rows, "sector " + planet.name + " " + sector.id, () -> (sector.save == null ? "null" : sector.save.file.name()) + " " + sector.info.wave + " " + (Core.settings.has(key) ? Core.settings.getJson(key, SectorInfo.class, SectorInfo::new).wave : -1));
                }
            }
            client(rows, "loaded all again", () -> { again.load(); return again.getSaveSlots().size + " " + names(folder); });
        }finally{
            Time.delta = delta;
            Core.gl = gl;
            Core.gl20 = gl20;
            Core.assets = assets;
            Core.camera = camera;
            Core.scene = ui;
            Vars.player = player;
            Vars.control = null;
            Vars.renderer = null;
            Vars.ui = null;
        }
        Vars.logic.reset();
        return rows(rows);
    }

    /** A step of a client, which isn't headless. It ends once the pictures it began to write are written. */
    static void client(List<String> rows, String name, Step step){
        step(rows, name, () -> {
            Vars.headless = false;
            // Its own threads, which are done when they end. One that has a task and hasn't begun it isn't active yet.
            java.util.concurrent.ExecutorService main = Vars.mainExecutor;
            Vars.mainExecutor = java.util.concurrent.Executors.newCachedThreadPool();
            try{
                return step.get();
            }finally{
                Vars.mainExecutor.shutdown();
                if(!Vars.mainExecutor.awaitTermination(1, java.util.concurrent.TimeUnit.MINUTES)) throw new IllegalStateException(name + " doesn't end");
                Vars.mainExecutor = main;
                Vars.headless = true;
            }
        });
    }

    /** The blocks' renderer, which has nothing to draw. */
    static class StillBlocks extends mindustry.graphics.BlockRenderer{
        @Override
        public void recacheBuilding(mindustry.graphics.BuildingCacheLayer layer, Tile tile){}

        @Override
        public void updateShadow(Building build){}
    }

    /** The user interface, which only says what it is asked to show. */
    static class ShownUI extends UI{
        static String shown = "";

        @Override
        public void showConfirm(String title, String text, Runnable confirmed){
            shown += title + " " + text + " ";
            confirmed.run();
        }
    }

    static String slot(Saves.SaveSlot slot){
        return String.join("|", slot.file.name(), slot.getName(), "" + slot.meta.version, "" + slot.getBuild(), "" + slot.getWave(), slot.mode().name(), "" + slot.getMods().length,
            slot.getSector() == null ? "null" : slot.getSector().planet.name + " " + slot.getSector().id, "" + slot.isSector(), "" + slot.isHidden(), "" + slot.isAutosave(), "" + slot.isBeingPlayed(),
            "" + slot.hasExternalAssets(), slot.getMap() == null ? "null" : slot.getMap().plainName());
    }

    static byte[] inflated(Fi file) throws IOException{
        return new InflaterInputStream(file.read()).readAllBytes();
    }

    /** A save's bytes with other tags in its meta: each a name and a value, or null to leave it out. */
    static byte[] tagged(byte[] save, String... tags) throws IOException{
        DataInputStream in = new DataInputStream(new ByteArrayInputStream(save));
        in.readInt();
        int version = in.readInt();
        in.readInt();
        LinkedHashMap<String, String> values = new LinkedHashMap<>();
        for(int n = in.readShort(); n > 0; n--) values.put(in.readUTF(), in.readUTF());
        for(int i = 0; i < tags.length; i += 2){
            if(tags[i + 1] == null) values.remove(tags[i]);
            else values.put(tags[i], tags[i + 1]);
        }
        ByteArrayOutputStream meta = new ByteArrayOutputStream();
        DataOutputStream out = new DataOutputStream(meta);
        out.writeShort(values.size());
        for(java.util.Map.Entry<String, String> tag : values.entrySet()){
            out.writeUTF(tag.getKey());
            out.writeUTF(tag.getValue());
        }
        return remade(save, version, meta.toByteArray());
    }

    static sun.misc.Unsafe unsafe() throws Exception{
        Field field = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        field.setAccessible(true);
        return (sun.misc.Unsafe)field.get(null);
    }

    /** One of a class, whose constructor doesn't run. */
    @SuppressWarnings("unchecked")
    static <T> T made(Class<T> type) throws Exception{
        return (T)unsafe().allocateInstance(type);
    }

    static void set(Object of, String name, Object value) throws Exception{
        Field field = of.getClass().getDeclaredField(name);
        field.setAccessible(true);
        field.set(of, value);
    }

    /** A client's Control with what a save asks of it, the saves and the control groups: its constructor needs a whole client. */
    static Control control() throws Exception{
        Control control = made(Control.class);
        control.saves = new Saves();
        control.input = made(mindustry.input.DesktopInput.class);
        control.input.controlGroups = new IntSeq[10];
        return control;
    }

    /** Waits for the thread that writes a map's picture and then its cache. */
    static void pictured(Map map) throws Exception{
        for(int i = 0; i < 500 && !(map.previewFile().exists() && map.cacheFile().exists()); i++) Thread.sleep(10);
        Thread.sleep(100);
    }

    /** Maps' list: loading, finding, saving, importing and removing maps, the next one to play, and previews. */
    static String list() throws Exception{
        List<String> rows = new ArrayList<>();
        Maps maps = Vars.maps;
        Fi custom = Vars.customMapDirectory;
        custom.mkdirs();
        frame();
        maps.all().clear();
        step(rows, "loaded", () -> { maps.load(); return listed(maps.all()); });
        step(rows, "internal", () -> { Map map = maps.loadInternalMap("serpulo/frozenForest"); return map.name() + " " + map.width + " " + maps.all().size; });
        step(rows, "internal missing", () -> maps.loadInternalMap("nope").name());
        String[] saved = {"Mine", "Mine", "a/b:c", "a/b?c", "", "CON", "Labyrinth map"};
        for(int i = 0; i < saved.length; i++){
            int seed = i;
            step(rows, "saved " + i, () -> {
                scene(seed);
                StringMap tags = StringMap.of("name", saved[seed]);
                Map map = maps.saveMap(tags);
                return map.name() + " " + map.file.name() + " " + map.width + "x" + map.height + " " + (map.tags == tags) + " " + maps.all().size + " " + names(custom);
            });
        }
        step(rows, "saved without a name", () -> maps.saveMap(new StringMap()).name());
        custom.child("broken.msav").writeString("not a map");
        custom.child("folder").child("copy.MSAV").writeBytes(custom.child("Mine.msav").readBytes());
        custom.child("other.txt").writeString("no map");
        step(rows, "reloaded", () -> { maps.reload(); return listed(maps.all()); });
        step(rows, "kinds", () -> listed(maps.customMaps()) + " " + maps.defaultMaps().size + " " + maps.moddedMaps().size);
        step(rows, "by name", () -> looked(maps.byName("Mine")) + " " + looked(maps.byName("nothing")));

        for(Gamemode mode : Gamemode.values()){
            for(Maps.ShuffleMode shuffle : Maps.ShuffleMode.values()){
                step(rows, "next " + mode.name() + " " + shuffle.name(), () -> {
                    Mathf.rand.setSeed(mode.ordinal() * 4 + shuffle.ordinal());
                    maps.setShuffleMode(shuffle);
                    StringJoiner next = new StringJoiner(", ");
                    Map map = null;
                    for(int i = 0; i < 6; i++){
                        map = maps.getNextMap(mode, map);
                        next.add(map == null ? "null" : map.file.name());
                    }
                    return maps.getShuffleMode() + " " + next;
                });
            }
        }
        step(rows, "next overridden", () -> {
            maps.setMapProvider((mode, previous) -> previous == null ? maps.all().peek() : null);
            maps.setNextMapOverride(maps.byName("Mine"));
            return looked(maps.getNextMap(Gamemode.pvp, null)) + ", " + looked(maps.getNextMap(Gamemode.pvp, null)) + ", " + looked(maps.getNextMap(Gamemode.pvp, maps.all().first()));
        });
        maps.setMapProvider(null);

        // What needs a client: textures, and the assets.
        Vars.logic.reset();
        arc.graphics.GL20 gl = Core.gl, gl20 = Core.gl20;
        AssetManager assets = Core.assets;
        Core.gl = Core.gl20 = new arc.mock.MockGL20();
        try{
            Fi from = Vars.saveDirectory.child("import.msav");
            from.writeBytes(new Fi("../../core/assets/maps/serpulo/frozenForest.msav").readBytes());
            step(rows, "imported", () -> { Vars.world.resize(200, 200); Map map = maps.importMap(from); pictured(map); return looked(map) + " " + names(custom) + " " + names(Vars.mapPreviewDirectory); });
            step(rows, "imported again", () -> { Vars.world.resize(200, 200); Map map = maps.importMap(from); pictured(map); return map.file.name() + " " + maps.all().size; });
            // It has a map's tags, and no content to make a preview of.
            byte[] damaged = remade(new InflaterInputStream(from.read()).readAllBytes(), 11, null, new byte[]{1, 0});
            try(OutputStream out = new DeflaterOutputStream(from.write(false))){
                out.write(damaged);
            }
            step(rows, "import failed", () -> maps.importMap(from).file.name());
            step(rows, "import broken", () -> maps.importMap(custom.child("broken.msav")).file.name());
            step(rows, "after imports", () -> maps.all().size + " " + names(custom));
            step(rows, "removed", () -> { Map map = maps.byName("Mine"); maps.removeMap(map); return maps.all().size + " " + names(custom); });

            // A client's save of a map has its picture.
            Core.assets = new AssetManager(Fi::new);
            Core.assets.loadRun("contentcreate", Content.class, () -> {});
            Core.assets.setLoader(arc.graphics.Texture.class, ".msav", new mindustry.maps.MapPreviewLoader(){
                @Override public Fi resolve(String fileName){ return new Fi(fileName); }
            });
            Vars.control = control();
            step(rows, "saved by a client", () -> {
                scene(4);
                Vars.headless = false;
                try{
                    Map map = maps.saveMap(StringMap.of("name", "Seen"));
                    pictured(map);
                    return looked(map) + " " + hex(map.cacheFile().readBytes()) + " " + image(new arc.graphics.Pixmap(map.previewFile()));
                }finally{
                    Vars.headless = true;
                }
            });

            // Previews of four maps: one that has a picture, one whose picture is broken, one whose cache is, and one with none.
            Seq<Map> four = Seq.with(maps.byName("Seen"), maps.byName("CON"), maps.byName("a/b:c"), maps.byName("a/b?c"));
            step(rows, "previews loaded", () -> {
                posted().clear();
                maps.all().set(four);
                Fi seen = maps.byName("Seen").previewFile();
                for(int i = 1; i <= 2; i++) four.get(i).previewFile().writeBytes(i == 1 ? new byte[]{1, 2, 3} : seen.readBytes());
                four.get(1).cacheFile().writeBytes(maps.byName("Seen").cacheFile().readBytes());
                four.get(2).cacheFile().writeBytes(new byte[]{0, 0});
                for(Map map : four){ map.texture = null; map.teams.clear(); map.spawns = 0; }
                maps.loadPreviews();
                Core.assets.finishLoading();
                return four.toString(", ", VectorsSaves::looked);
            });
            step(rows, "previews made", () -> {
                Vars.world.resize(64, 64);
                Method create = Maps.class.getDeclaredMethod("createAllPreviews");
                create.setAccessible(true);
                frame();
                create.invoke(maps);
                frame();
                frame();
                return four.toString(", ", VectorsSaves::looked);
            });
        }finally{
            Core.gl = gl;
            Core.gl20 = gl20;
            Core.assets = assets;
            Vars.control = null;
        }
        Vars.logic.reset();
        return rows(rows);
    }

    static String shaOf(String s) throws Exception{
        return quote(sha(ordered(s).getBytes(StandardCharsets.UTF_8)));
    }

    /** What Map says of a map: its names without colors, its rules, applied to a mode too, its filters, and its files. */
    static String mapRow(Map map) throws Exception{
        // The default filters have random seeds of their own: only their names.
        String filters = map.tags.get("genfilters", "").isEmpty() ? quote(map.filters().toString(",", f -> f.simpleName())) : shaOf(JsonIO.write(map.filters()));
        return "[" + quote(map.plainName()) + ", " + quote(map.plainAuthor()) + ", " + shaOf(map.plainDescription()) + ", " + shaOf(JsonIO.write(map.rules())) + ", "
            + shaOf(JsonIO.write(map.applyRules(Gamemode.attack))) + ", " + filters + ", " + quote(map.extraTags().toString()) + ", "
            + quote(map.previewFile().name()) + ", " + quote(map.cacheFile().name()) + ", " + quote(String.valueOf(map.getSteamID())) + ", " + quote(map.steamTitle()) + "]";
    }

    /** Tags of made-up maps, each a key and a value in turn. The spec has the same. */
    static final String[][] MAP_TAGS = {
        {}, {"name", "  "}, {"name", "[red]A[] map", "author", "[#ff0000aa]me", "description", "[[x] [nope] y"}, {"rules", "{broken"}, {"rules", "{planet:nope}"},
        {"rules", "{env:67}"}, {"rules", "{attackMode:true,spawns:[{type:flare}]}"}, {"build", "82"}, {"build", "82", "genfilters", "[{class:scatter}]"},
        {"build", "83", "genfilters", "[]"}, {"build", "x"}, {"steamid", "123"}, {"rules", "{teams:{1:{ai:true}},pvp:true}"},
    };

    /** Map on every bundled map and on tags of every kind, and the order its compareTo sorts them all in. */
    static String maps() throws Exception{
        List<String> rows = new ArrayList<>();
        Seq<Map> all = new Seq<>();
        for(String path : filePaths()) all.add(MapIO.createMap(new Fi("../../" + path), false));
        for(String[] tags : MAP_TAGS) all.add(new Map(StringMap.of((Object[])tags)));
        Rand r = new Rand(5);
        for(Map map : all){
            map.workshop = r.nextInt(5) == 0;
            rows.add(mapRow(map));
        }
        Seq<Map> sorted = all.copy();
        sorted.sort();
        rows.add("[" + sorted.toString(", ", m -> Integer.toString(all.indexOf(m, true))) + "]");
        return rows(rows);
    }

    interface Step{
        String get() throws Exception;
    }

    static void step(List<String> rows, String name, Step step){
        String result;
        try{
            result = step.get();
        }catch(Throwable t){
            t.printStackTrace();
            result = causes(t);
        }
        rows.add("[" + quote(name) + ", " + quote(result.replace(Vars.dataDirectory.path(), "data")) + "]");
    }

    static String names(Fi folder){
        Seq<String> names = Seq.with(folder.list()).map(f -> f.name());
        names.sort();
        return names.toString(",");
    }

    /** Saves by file: their names, their backups, and what a broken one and a missing one do. The spec takes the same steps. */
    static String steps() throws Exception{
        List<String> rows = new ArrayList<>();
        Fi folder = Vars.saveDirectory;
        folder.mkdirs();
        Fi file = SaveIO.fileFor(3);
        step(rows, "names", () -> file.name() + " " + SaveIO.backupFileFor(file).name());
        step(rows, "missing", () -> SaveIO.isSaveValid(file) + "");
        step(rows, "missing meta", () -> SaveIO.getMeta(file).wave + "");
        SaveOptions options = scene(1);
        Vars.state.wave = 11;
        step(rows, "saved", () -> { SaveIO.save(file, options); return names(folder); });
        step(rows, "valid", () -> SaveIO.isSaveValid(file) + "");
        Vars.state.wave = 12;
        step(rows, "saved again", () -> { SaveIO.save(file); return names(folder); });
        step(rows, "metas", () -> SaveIO.getMeta(file).wave + " " + SaveIO.getMeta(SaveIO.backupFileFor(file)).wave);
        step(rows, "loaded", () -> { SaveIO.load("3"); return Vars.state.wave + ""; });
        file.writeString("not a save");
        step(rows, "broken valid", () -> SaveIO.isSaveValid(file) + "");
        step(rows, "broken meta", () -> SaveIO.getMeta(file).wave + "");
        step(rows, "broken loaded", () -> { SaveIO.load(file); return Vars.state.wave + ""; });
        SaveIO.backupFileFor(file).delete();
        step(rows, "no backup valid", () -> SaveIO.isSaveValid(file) + "");
        step(rows, "no backup loaded", () -> { SaveIO.load(file); return Vars.state.wave + ""; });
        step(rows, "missing loaded", () -> { SaveIO.load("nope"); return Vars.state.wave + ""; });
        step(rows, "image", () -> MapIO.isImage(file) + "");
        file.writeBytes(new byte[]{(byte)137, 80, 78, 71, 13, 10, 26, 10, 0});
        step(rows, "png", () -> MapIO.isImage(file) + "");

        // A map of the scene, written and played.
        Fi mapFile = folder.child("scene.msav");
        scene(3);
        step(rows, "map written", () -> {
            MapIO.writeMap(mapFile, new Map(mapFile, 9, 9, StringMap.of("name", "The scene", "author", "me", "wave", "3"), true));
            Map map = MapIO.createMap(mapFile, true);
            return map.name() + " " + map.author() + " " + map.width + "x" + map.height + " " + map.custom + " " + map.version + " " + map.tags.get("wave") + " " + map;
        });
        step(rows, "map played", () -> { Vars.world.loadMap(MapIO.createMap(mapFile, true)); return Vars.state.map.name() + " " + Vars.world.isInvalidMap(); });
        Vars.logic.reset();
        Vars.world.loadGenerator(20, 20, tiles -> tiles.fill());
        MapIO.writeMap(mapFile, new Map(StringMap.of("name", "Empty")));
        step(rows, "no cores", () -> { Vars.world.loadMap(MapIO.createMap(mapFile, true)); return Vars.state.map.name(); });
        step(rows, "no cores after", () -> Vars.state.map.name() + " " + Vars.world.isInvalidMap() + " " + Vars.world.isGenerating());
        Map map = MapIO.createMap(mapFile, true);
        mapFile.writeString("not a map");
        step(rows, "broken map", () -> { Vars.world.loadMap(map); return Vars.state.map.name() + " " + Vars.world.isInvalidMap(); });
        step(rows, "broken map read", () -> MapIO.createMap(mapFile, true).name());
        return rows(rows);
    }

    // ---- deflate

    /**
     * Java's Deflater at every level, for data the spec makes again from its recipe (tests/core/java/Zlib.spec.luau's
     * `recipe`), so that only the size and SHA-256 of what Java wrote are kept. The recipes reach what the samples in
     * zlib.json don't: several blocks, matches across the 32K the window drops, code lengths cut to their limits.
     */
    static String deflate() throws Exception{
        List<String> rows = new ArrayList<>();
        Object[][] recipes = {
            {"skew", 60000, 2}, {"skew", 200000, 4}, {"words", 150000, 40}, {"words", 300000, 900}, {"far", 180000, 32000},
            {"far", 180000, 32506}, {"far", 180000, 32507}, {"far", 140000, 32768}, {"far", 60000, 4096},
            {"far", 60000, 4097}, {"runs", 250000, 700}, {"runs", 100000, 3}, {"fib", 30000, 20}, {"fib", 90000, 24},
            {"mixed", 220000, 50}, {"skew", 16383, 3}, {"skew", 16384, 3}, {"noise", 16383, 0}, {"noise", 16384, 0},
            {"noise", 100000, 0}, {"skew", 2, 2}, {"skew", 3, 2}, {"skew", 4, 2}, {"skew", 262, 2}, {"skew", 700, 60},
        };
        for(int i = 0; i < recipes.length; i++){
            String kind = (String)recipes[i][0];
            int length = (int)recipes[i][1], param = (int)recipes[i][2];
            byte[] data = recipe(kind, length, param, 1000 + i);
            StringJoiner levels = new StringJoiner(", ", "[", "]");
            for(int level = 1; level <= 9; level++){
                Deflater d = new Deflater(level);
                d.setInput(data);
                d.finish();
                ByteArrayOutputStream out = new ByteArrayOutputStream();
                byte[] chunk = new byte[4096];
                while(!d.finished()) out.write(chunk, 0, d.deflate(chunk));
                d.end();
                levels.add("[" + out.size() + ", \"" + hex(Streams.sha256(out.toByteArray())) + "\"]");
            }
            rows.add("{\"kind\": \"" + kind + "\", \"length\": " + length + ", \"param\": " + param + ", \"seed\": " + (1000 + i)
                + ", \"sha256\": \"" + hex(Streams.sha256(data)) + "\", \"levels\": " + levels + "}");
        }
        return rows(rows);
    }

    static byte[] recipe(String kind, int length, int param, long seed){
        Rand r = new Rand(seed);
        byte[] b = new byte[length];
        int i = 0;
        switch(kind){
            case "noise" -> {
                while(i < length) b[i++] = (byte)r.nextInt(256);
            }
            //small numbers far more often than large ones
            case "skew" -> {
                while(i < length){
                    int v = 0;
                    while(v < 255 && r.nextInt(param) != 0) v++;
                    b[i++] = (byte)v;
                }
            }
            //words from a dictionary of param
            case "words" -> {
                byte[][] words = new byte[param][];
                for(int w = 0; w < param; w++){
                    words[w] = new byte[2 + r.nextInt(12)];
                    for(int k = 0; k < words[w].length; k++) words[w][k] = (byte)(97 + r.nextInt(26));
                }
                while(i < length){
                    byte[] word = words[r.nextInt(1 + r.nextInt(param))];
                    for(int k = 0; k < word.length && i < length; k++) b[i++] = word[k];
                    if(i < length) b[i++] = 32;
                }
            }
            //noise, with copies of what is param back
            case "far" -> {
                while(i < length){
                    int n = 3 + r.nextInt(40);
                    boolean copy = i >= param && r.nextInt(3) != 0;
                    for(int k = 0; k < n && i < length; k++, i++) b[i] = copy ? b[i - param] : (byte)r.nextInt(256);
                }
            }
            //runs of one byte, to param long
            case "runs" -> {
                while(i < length){
                    int n = 1 + r.nextInt(param);
                    byte v = (byte)r.nextInt(12);
                    for(int k = 0; k < n && i < length; k++) b[i++] = v;
                }
            }
            //param symbols, each about 1.6 times as frequent as the last: the deepest trees
            case "fib" -> {
                while(i < length){
                    int v = 0;
                    while(v < param - 1 && r.nextInt(1000) >= 382) v++;
                    b[i++] = (byte)(v * 7);
                }
            }
            //stretches of each of noise, runs and skewed bytes
            case "mixed" -> {
                while(i < length){
                    int n = 1000 + r.nextInt(30000), what = r.nextInt(3);
                    byte v = (byte)r.nextInt(256);
                    for(int k = 0; k < n && i < length; k++){
                        if(what == 1 && r.nextInt(param) == 0) v = (byte)r.nextInt(256);
                        b[i++] = what == 0 ? (byte)r.nextInt(256) : what == 1 ? v : (byte)(r.nextInt(16) * r.nextInt(16));
                    }
                }
            }
            default -> throw new IllegalArgumentException(kind);
        }
        return b;
    }

    // ---- chunks

    interface Body{
        void run(SaveVersion ver, DataOutputStream out) throws IOException;
    }

    interface ReadBody{
        Object run(SaveVersion ver, DataInputStream in, CounterInputStream counter) throws IOException;
    }

    /** An exception and its causes, each its simple class name and message. */
    static String errors(Throwable t){
        StringJoiner j = new StringJoiner(", ", "[", "]");
        for(; t != null; t = t.getCause()) j.add(quote(t.getClass().getSimpleName() + (t.getMessage() == null ? "" : ": " + t.getMessage())));
        return j.toString();
    }

    static List<String> chunkRows = new ArrayList<>();

    static byte[] written(String name, Body body){
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        String error = "null";
        try{
            body.run(new Save13(), new DataOutputStream(bytes));
        }catch(Throwable t){
            error = errors(t);
        }
        chunkRows.add("{\"name\": " + quote(name) + ", \"hex\": \"" + hex(bytes.toByteArray()) + "\", \"error\": " + error + "}");
        return bytes.toByteArray();
    }

    static void read(String name, byte[] bytes, ReadBody body){
        CounterInputStream counter = new CounterInputStream(new ByteArrayInputStream(bytes));
        String error = "null", got = "null";
        try{
            Object result = body.run(new Save13(), new DataInputStream(counter), counter);
            got = quote(String.valueOf(result));
        }catch(Throwable t){
            error = errors(t);
        }
        chunkRows.add("{\"name\": " + quote(name) + ", \"input\": \"" + hex(bytes) + "\", \"got\": " + got + ", \"count\": " + counter.count
            + ", \"error\": " + error + "}");
    }

    /** SaveFileReader's regions, chunks and string maps. tests/core/io/SaveFileReader.spec.luau has each by its name. */
    static String chunks() throws Exception{
        byte[] region = written("region", (v, out) -> v.writeRegion("meta", out, o -> {
            o.writeInt(77);
            o.writeUTF("hello");
        }));
        byte[] nested = written("nested", (v, out) -> {
            v.writeRegion("a", out, o -> {
                o.writeByte(1);
                v.writeChunk(o, w -> w.str("inner"));
                v.writeChunk(o, w -> w.f(1.5f));
                o.writeByte(2);
            });
            v.writeChunk(out, w -> w.b(9));
        });
        written("three deep", (v, out) -> v.writeChunk(out, a -> {
            a.i(1);
            v.writeChunk(a.output, b -> {
                b.i(2);
                v.writeChunk(b.output, c -> c.i(3));
                b.i(4);
            });
            a.i(5);
        }));
        written("write fails", (v, out) -> v.writeRegion("map", out, o -> {
            o.writeInt(1);
            throw new IOException("no tile");
        }));
        written("write fails nested", (v, out) -> v.writeRegion("map", out, o -> v.writeRegion("in", o, p -> {
            throw new IllegalStateException();
        })));
        written("after a failure", (v, out) -> v.writeChunk(out, w -> w.i(6)));

        StringMap map = new StringMap();
        String[] keys = {"name", "author", "rules", "width", "height", "wave", "description", "steamid", "build", "saved", "", "k\u00e9y"};
        for(int i = 0; i < keys.length; i++) map.put(keys[i], i % 4 == 3 ? "" : "value " + i);
        byte[] strings = written("string map", (v, out) -> v.writeStringMap(out, map));
        written("empty map", (v, out) -> v.writeStringMap(out, new StringMap()));

        read("region", region, (v, in, c) -> {
            String[] s = {""};
            v.readRegion("meta", in, c, i -> s[0] = i.readInt() + i.readUTF());
            return s[0];
        });
        read("region read short", region, (v, in, c) -> {
            v.readRegion("meta", in, c, i -> i.readInt());
            return null;
        });
        read("region cut", Arrays.copyOf(region, region.length - 3), (v, in, c) -> {
            v.readRegion("meta", in, c, i -> {
                i.readInt();
                i.readUTF();
            });
            return null;
        });
        read("no region", new byte[0], (v, in, c) -> {
            v.readRegion("content", in, c, i -> {});
            return null;
        });
        read("nested", nested, (v, in, c) -> {
            StringBuilder s = new StringBuilder();
            v.readRegion("a", in, c, i -> {
                s.append(i.readByte());
                s.append(v.readChunkReads(i, (r, len) -> s.append(r.str()).append(len)));
                v.skipChunk(i);
                s.append(i.readByte());
            });
            s.append(v.readChunk(in, (i, len) -> s.append(i.readByte()).append(len)));
            return s;
        });
        byte[] two = written("two regions", (v, out) -> {
            out.writeByte(3);
            v.writeRegion("a", out, o -> o.writeShort(4));
            v.writeRegion("b", out, o -> o.writeLong(5));
        });
        read("two regions", two, (v, in, c) -> {
            StringBuilder s = new StringBuilder();
            s.append(in.readByte());
            v.readRegion("a", in, c, i -> s.append(i.readShort()));
            v.readRegion("b", in, c, i -> s.append(i.readInt()).append(i.readInt()));
            return s;
        });
        read("skip too far", new byte[]{0, 0, 0, 9, 1, 2, 3}, (v, in, c) -> {
            v.skipChunk(in);
            return null;
        });
        read("short chunks", new byte[]{0, 2, 5, 6, 0, 3, 7, 8, 9, (byte)0xff, (byte)0xff, 1}, (v, in, c) -> {
            StringBuilder s = new StringBuilder();
            s.append(v.readLegacyShortChunk(in, (r, len) -> s.append(r.b()).append(r.b()).append(len)));
            v.skipLegacyShortChunk(in);
            s.append(c.count);
            v.skipLegacyShortChunk(in);
            return s;
        });
        read("string map", strings, (v, in, c) -> v.readStringMap(in));
        read("string map cut", Arrays.copyOf(strings, 20), (v, in, c) -> v.readStringMap(in));
        return rows(chunkRows);
    }

    // ---- TypeIO

    static String list(Iterable<?> items){
        StringJoiner j = new StringJoiner(", ", "[", "]");
        for(Object o : items) j.add(value(o));
        return j.toString();
    }

    static String bits(float... f){
        StringJoiner j = new StringJoiner(", ");
        for(float x : f) j.add("" + Float.floatToIntBits(x));
        return j.toString();
    }

    static String ints(int... n){
        StringJoiner j = new StringJoiner(", ", "[", "]");
        for(int x : n) j.add("" + x);
        return j.toString();
    }

    /** Bytes as hex, a long run of zeros at the end as "*" and how many: "0e00009c40*40000". */
    static String packed(byte[] b){
        int end = b.length;
        while(end > 0 && b[end - 1] == 0) end--;
        return b.length - end < 64 ? hex(b) : hex(Arrays.copyOf(b, end)) + "*" + (b.length - end);
    }

    static int id(Content c){
        return c == null ? -1 : c.id;
    }

    /** A value as JSON: its type, then what it holds. tests/core/io/TypeIO.spec.luau has the same types. */
    static String value(Object o){
        if(o == null) return "[\"null\"]";
        if(o.getClass().isArray() && Array.getLength(o) >= 200){
            int length = Array.getLength(o);
            Object blank = Array.newInstance(o.getClass().getComponentType(), length);
            //a long array of nothing but zeros, falses or nulls: its type and length
            if(Arrays.deepEquals(new Object[]{o}, new Object[]{blank})) return "[\"blank\", \"" + o.getClass().getSimpleName() + "\", " + length + "]";
        }
        if(o instanceof Integer i) return "[\"int\", " + i + "]";
        if(o instanceof Long l) return String.format("[\"long\", \"%016x\"]", l);
        if(o instanceof Float f) return "[\"float\", " + bits(f) + "]";
        if(o instanceof Double d) return String.format("[\"double\", \"%016x\"]", Double.doubleToLongBits(d));
        if(o instanceof String s) return "[\"string\", " + quote(s) + "]";
        if(o instanceof Boolean b) return "[\"bool\", " + b + "]";
        if(o instanceof Content c) return "[\"content\", " + c.getContentType().ordinal() + ", " + c.id + "]";
        if(o instanceof IntSeq s) return "[\"IntSeq\", " + ints(s.toArray()) + "]";
        if(o instanceof Point2 p) return "[\"Point2\", " + p.x + ", " + p.y + "]";
        if(o instanceof TechNode n) return "[\"TechNode\", " + n.content.getContentType().ordinal() + ", " + n.content.id + "]";
        if(o instanceof Building b) return "[\"Building\", " + b.pos() + "]";
        if(o instanceof BuildingBox b) return "[\"BuildingBox\", " + b.pos + "]";
        if(o instanceof UnitBox b) return "[\"UnitBox\", " + b.id + "]";
        if(o instanceof BlockUnitc u) return "[\"BlockUnit\", " + u.tile().pos() + "]";
        if(o instanceof Unit u) return "[\"Unit\", " + u.id + "]";
        if(o instanceof Bullet) return "[\"Bullet\"]";
        if(o instanceof LAccess l) return "[\"LAccess\", " + l.ordinal() + "]";
        if(o instanceof Vec2 v) return "[\"Vec2\", " + bits(v.x, v.y) + "]";
        if(o instanceof Team t) return "[\"Team\", " + t.id + "]";
        if(o instanceof Tile t) return "[\"Tile\", " + t.pos() + "]";
        if(o instanceof Color c) return "[\"Color\", " + bits(c.r, c.g, c.b, c.a) + "]";
        if(o instanceof Effect e) return "[\"Effect\", " + e.id + "]";
        if(o instanceof BuildPlan p) return "[\"BuildPlan\", " + p.x + ", " + p.y + ", " + p.rotation + ", " + id(p.block) + ", " + p.breaking + ", " + value(p.config) + "]";
        if(o instanceof StatusEntry s) return "[\"StatusEntry\", " + s.effect.id + ", " + bits(s.time, s.damageMultiplier, s.healthMultiplier,
            s.speedMultiplier, s.reloadMultiplier, s.buildSpeedMultiplier, s.dragMultiplier, s.armorOverride) + "]";
        if(o instanceof ItemStack s) return "[\"ItemStack\", " + id(s.item) + ", " + s.amount + "]";
        if(o instanceof LiquidStack s) return "[\"LiquidStack\", " + id(s.liquid) + ", " + bits(s.amount) + "]";
        if(o instanceof WeaponMount m) return "[\"WeaponMount\", " + bits(m.aimX, m.aimY) + ", " + m.shoot + ", " + m.rotate + "]";
        if(o instanceof Ability a) return "[\"Ability\", " + bits(a.data) + "]";
        if(o instanceof ClientBuildPlans s) return "[\"ClientBuildPlans\", " + list(s) + "]";
        if(o instanceof Seq<?> s) return "[\"Seq\", " + list(s) + "]";
        if(o instanceof Queue<?> q){
            StringJoiner j = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < q.size; i++) j.add(value(q.get(i)));
            return "[\"Queue\", " + j + "]";
        }
        if(o instanceof KickReason k) return "[\"KickReason\", " + k.ordinal() + "]";
        if(o instanceof AdminAction a) return "[\"AdminAction\", " + a.ordinal() + "]";
        if(o instanceof LMarkerControl c) return "[\"LMarkerControl\", " + c.ordinal() + "]";
        if(o instanceof TraceInfo t) return "[\"TraceInfo\", " + list(Arrays.asList(t.ip, t.uuid, t.locale, t.modded, t.mobile, t.timesJoined, t.timesKicked, t.ips, t.names)) + "]";
        if(o instanceof MenuResult m){
            StringJoiner j = new StringJoiner(", ", "[", "]");
            for(var e : m.values) j.add("[" + quote(e.key) + ", " + value(e.value) + "]");
            return String.format("[\"MenuResult\", \"%016x\", ", m.token) + value(m.result) + ", " + j + "]";
        }
        //a node is what it writes, and its text
        if(o instanceof UiBuilder.NodeBuilder<?> n){
            ByteArrayOutputStream bytes = new ByteArrayOutputStream();
            n.write(new Writes(new DataOutputStream(bytes)));
            return "[\"NodeBuilder\", \"" + hex(bytes.toByteArray()) + "\", " + quote(n.toString()) + "]";
        }
        if(o instanceof byte[] b) return "[\"byte[]\", \"" + hex(b) + "\"]";
        if(o instanceof int[] a) return "[\"int[]\", " + ints(a) + "]";
        if(o instanceof short[] a){
            int[] n = new int[a.length];
            for(int i = 0; i < n.length; i++) n[i] = a[i];
            return "[\"short[]\", " + ints(n) + "]";
        }
        if(o instanceof boolean[] a) return "[\"boolean[]\", " + Arrays.toString(a) + "]";
        if(o instanceof Object[] a) return "[\"" + o.getClass().getSimpleName() + "\", " + list(Arrays.asList(a)) + "]";
        throw new IllegalArgumentException(o.getClass().getName());
    }

    static String error(Throwable t){
        if(t instanceof InvocationTargetException) t = t.getCause();
        //Reads and Writes wrap an IOException, which the port raises itself
        if(t.getClass() == RuntimeException.class && t.getCause() instanceof IOException) t = t.getCause();
        //a NullPointerException's message names Java's variables, and an unknown type's its class
        boolean named = t.getMessage() != null && !(t instanceof NullPointerException) && !t.getMessage().startsWith("Unknown object type: class");
        return quote(t.getClass().getSimpleName() + (named ? ": " + t.getMessage() : ""));
    }

    static List<String> typeRows = new ArrayList<>();

    static Method method(String name, Class<?> first, int count){
        Method found = null;
        for(Method m : TypeIO.class.getDeclaredMethods()){
            if(m.getName().equals(name) && m.getParameterCount() == count && m.getParameterTypes()[0] == first
                //writeObject(Writes, double) is asked for as writeObjectDouble
                && !(name.equals("writeObject") && m.getParameterTypes()[1] == double.class)){
                found = m;
            }
        }
        if(found == null) throw new IllegalArgumentException(name);
        found.setAccessible(true);
        return found;
    }

    static String args(Object[] args){
        return list(Arrays.asList(args));
    }

    /** Calls a write method: a row with its bytes, or its error. Returns the bytes. */
    static byte[] put(String name, Object... args){
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        String error = "null";
        try{
            Writes write = new Writes(new DataOutputStream(bytes));
            if(name.equals("writeObjectDouble")){
                TypeIO.writeObject(write, (double)(Double)args[0]);
            }else{
                Object[] all = new Object[args.length + 1];
                all[0] = write;
                System.arraycopy(args, 0, all, 1, args.length);
                method(name, Writes.class, all.length).invoke(null, all);
            }
        }catch(Throwable t){
            error = error(t);
        }
        typeRows.add("{\"write\": \"" + name + "\", \"args\": " + args(args) + ", \"hex\": \"" + packed(bytes.toByteArray()) + "\", \"error\": " + error + "}");
        return bytes.toByteArray();
    }

    /** Calls a read method on bytes: a row with its result and how many bytes it left, or its error. */
    static void get(String name, byte[] bytes, Object... args){
        ByteArrayInputStream in = new ByteArrayInputStream(bytes);
        String error = "null", got = "null", given = args(args);
        try{
            Object[] all = new Object[args.length + 1];
            all[0] = new Reads(new DataInputStream(in));
            System.arraycopy(args, 0, all, 1, args.length);
            got = value(method(name, Reads.class, all.length).invoke(null, all));
        }catch(Throwable t){
            error = error(t);
        }
        typeRows.add("{\"read\": \"" + name + "\", \"input\": \"" + packed(bytes) + "\", \"args\": " + given + ", \"got\": " + got + ", \"left\": "
            + in.available() + ", \"error\": " + error + "}");
    }

    static void both(String type, Object... args){
        get("read" + type, put("write" + type, args));
    }

    /** readObject(read, box, null, safe, allowArrays). */
    static void getObject(byte[] bytes, boolean box, boolean safe, boolean arrays){
        get("readObject", bytes, box, null, safe, arrays);
    }

    static void object(Object o){
        byte[] b = put("writeObject", o);
        if(b.length > 0) getObject(b, true, true, true);
    }

    /** writeString(ByteBuffer, String) into a buffer of so many bytes, and what it left there. */
    static byte[] putBuffer(int capacity, String text){
        ByteBuffer buffer = ByteBuffer.allocate(capacity);
        String error = "null";
        try{
            TypeIO.writeString(buffer, text);
        }catch(Throwable t){
            error = error(t);
        }
        typeRows.add("{\"write\": \"writeStringByteBuffer\", \"capacity\": " + capacity + ", \"args\": [" + value(text) + "], \"hex\": \"" + packed(buffer.array())
            + "\", \"left\": " + buffer.remaining() + ", \"error\": " + error + "}");
        return buffer.array();
    }

    static void getBuffer(byte[] bytes){
        ByteBuffer buffer = ByteBuffer.wrap(bytes);
        String error = "null", got = "null";
        try{
            got = value(TypeIO.readString(buffer));
        }catch(Throwable t){
            error = error(t);
        }
        typeRows.add("{\"read\": \"readStringByteBuffer\", \"input\": \"" + packed(bytes) + "\", \"args\": [], \"got\": " + got + ", \"left\": " + buffer.remaining()
            + ", \"error\": " + error + "}");
    }

    static MenuResult menu(long token, String result, Object... values){
        MenuResult m = new MenuResult(result);
        m.token = token;
        for(int i = 0; i < values.length; i += 2) m.values.put((String)values[i], values[i + 1]);
        return m;
    }

    /** A string, as the piece it repeats and how often. */
    record Text(String piece, int count){
        String text(){ return piece.repeat(count); }
        String json(){ return quote(piece) + ", " + count; }
    }

    static Text text(String piece, int count){
        return new Text(piece, count);
    }

    /**
     * readMenuResult at its limits: all of a menu's chars used up before a name, before a value, and a few short. A map's
     * own order would hide which comes last, so the bytes are made here. A row has the result, each name and its value (a
     * string, or none for a number), then how many values were read and how many bytes were left, or the error.
     */
    static String menus() throws Exception{
        List<String> rows = new ArrayList<>();
        String acute = "\u00e9";
        Text[][] lasts = {{text("", 0), null}, {text("", 0), text("", 0)}, {text("z", 1), text("", 0)}, {text("z", 1), text("z", 1)}, {text("z", 2), null},
            {text(acute, 1), text(acute, 1)}, {text("z", 20), null}, {text("z", 21), null}, {text("z", 1), text("z", 19)}, {text("z", 1), text("z", 20)},
            {text(acute, 10), null, text("", 0), null}, {text(acute, 10), null, text("0", 10), null}, {text(acute, 10), null, text("0", 11), null}};
        for(String fill : new String[]{"v", acute}){
            int most = fill.equals("v") ? 1000 : 500;
            for(Text result : new Text[]{null, text(fill, 200)}){
                for(int rest : new int[]{0, 1, 2, 20}){
                    for(Text[] last : lasts){
                        int left = MenuResult.maxTotalStringLen - (result == null ? 0 : result.count) - rest;
                        List<Text> values = new ArrayList<>();
                        for(int i = 0; left > most + 2; i++){
                            values.add(text("" + i, 1));
                            values.add(text(fill, most - 2));
                            left -= most - 2 + ("" + i).length();
                        }
                        while(left > 0){
                            values.add(text(fill, Math.min(left, most)));
                            values.add(null);
                            left -= Math.min(left, most);
                        }
                        values.addAll(Arrays.asList(last));
                        rows.add(menuRow(result, values));
                    }
                }
            }
        }
        return rows(rows);
    }

    static String menuRow(Text result, List<Text> values) throws Exception{
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        Writes write = new Writes(new DataOutputStream(bytes));
        write.l(3);
        TypeIO.writeString(write, result == null ? null : result.text());
        write.s(values.size() / 2);
        StringJoiner given = new StringJoiner(", ", "[", "]");
        for(int i = 0; i < values.size(); i += 2){
            Text name = values.get(i), value = values.get(i + 1);
            write.str(name.text());
            write.b(value == null ? 0 : 2);
            if(value == null) write.f(1f);
            else write.str(value.text());
            given.add("[" + name.json() + (value == null ? "" : ", " + value.json()) + "]");
        }
        ByteArrayInputStream in = new ByteArrayInputStream(bytes.toByteArray());
        String out;
        try{
            MenuResult got = TypeIO.readMenuResult(new Reads(new DataInputStream(in)));
            out = "\"count\": " + got.values.size;
        }catch(Throwable t){
            out = "\"error\": " + error(t);
        }
        return "{\"result\": [" + (result == null ? "" : result.json()) + "], \"values\": " + given + ", " + out + ", \"left\": " + in.available() + "}";
    }

    /** What a client makes of snapshots of units: the ones it has, new ones, and ones it was told are gone. */
    static String clients() throws Exception{
        List<String> rows = new ArrayList<>();
        NetClient before = Vars.netClient;
        Vars.netClient = new NetClient();
        //without a player, a unit nobody controls counts as the player's own
        Player player = Vars.player;
        Vars.player = Player.create();
        Groups.clear();
        Rand r = new Rand(99);
        UnitType[] kinds = {UnitTypes.dagger, UnitTypes.flare, UnitTypes.nova, UnitTypes.crawler, UnitTypes.risso, UnitTypes.mono, UnitTypes.quad, UnitTypes.atrax};
        for(int i = 0; i < 48; i++){
            Unit unit = kinds[i % kinds.length].create(Team.all[1 + r.random(4)]);
            unit.set(r.random(150f), r.random(150f));
            unit.rotation = r.random(360f);
            unit.health = r.random(100f);
            unit.shield = r.random(10f);
            ByteArrayOutputStream bytes = new ByteArrayOutputStream();
            TypeIO.writeUnitContainer(new Writes(new DataOutputStream(bytes)), new mindustry.entities.Units.UnitSyncContainer(unit));
            int id = unit.id;
            //0: never seen, 1: gone, 2: seen, then gone, 3: seen twice
            int kind = i % 4;
            if(kind == 1) Vars.netClient.addRemovedEntity(id);
            StringJoiner seen = new StringJoiner(", ", "[", "]");
            for(int k = 0; k < 3; k++){
                TypeIO.readUnitContainer(new Reads(new DataInputStream(new ByteArrayInputStream(bytes.toByteArray()))));
                Unit there = Groups.unit.getByID(id);
                seen.add("[" + (there == null ? "false" : bits(there.x, there.y, there.rotation, there.health, there.shield) + ", " + there.type.id + ", " + there.team.id)
                    + ", " + Groups.unit.size() + ", " + Vars.netClient.isEntityUsed(id) + "]");
                if(kind == 2 && there != null) there.remove();
            }
            rows.add("{\"kind\": " + kind + ", \"id\": " + id + ", \"input\": \"" + hex(bytes.toByteArray()) + "\", \"seen\": " + seen + "}");
        }
        Groups.clear();
        Vars.netClient = before;
        Vars.player = player;
        return rows(rows);
    }

    static byte[] unhex(String h){
        byte[] b = new byte[h.length() / 2];
        for(int i = 0; i < b.length; i++) b[i] = (byte)Integer.parseInt(h.substring(2 * i, 2 * i + 2), 16);
        return b;
    }

    static Point2[] points(int n){
        Point2[] p = new Point2[n];
        for(int i = 0; i < n; i++) p[i] = new Point2(i * 7 - 300, 40 - i);
        return p;
    }

    static Object randomObject(Rand r, int depth){
        switch(r.random(0, depth > 0 ? 20 : 11)){
            case 0: return null;
            case 1: return r.nextInt();
            case 2: return r.nextLong();
            case 3: return r.random(-1000f, 1000f);
            case 4: return r.nextDouble() * 1e9;
            case 5: return r.nextInt(2) == 0;
            case 6: return "s" + r.nextInt(100000) + (r.nextInt(3) == 0 ? "\u00e9\u4e2d\ud83d\ude00" : "");
            case 7: return Vars.content.items().get(r.nextInt(Vars.content.items().size));
            case 8: return new Point2(r.random(-40000, 40000), r.random(-5, 5));
            case 9: return new Vec2(r.random(-50f, 50f), r.random(1e7f));
            case 10: return Team.all[r.nextInt(256)];
            case 11: return LAccess.all[r.nextInt(LAccess.all.length)];
            case 12: return points(r.nextInt(5));
            case 13:{
                int[] a = new int[r.nextInt(5)];
                for(int i = 0; i < a.length; i++) a[i] = r.nextInt();
                return a;
            }
            case 14:{
                boolean[] a = new boolean[r.nextInt(5)];
                for(int i = 0; i < a.length; i++) a[i] = r.nextInt(2) == 0;
                return a;
            }
            case 15:{
                byte[] a = new byte[r.nextInt(9)];
                r.nextBytes(a);
                return a;
            }
            case 16:{
                Vec2[] a = new Vec2[r.nextInt(4)];
                for(int i = 0; i < a.length; i++) a[i] = new Vec2(i, r.random(9f));
                return a;
            }
            case 17:{
                IntSeq a = new IntSeq();
                for(int i = r.nextInt(5); i > 0; i--) a.add(r.nextInt());
                return a;
            }
            default:{
                Object[] a = new Object[r.nextInt(6)];
                for(int i = 0; i < a.length; i++) a[i] = randomObject(r, r.nextInt(8) == 0 ? depth - 1 : 0);
                return a;
            }
        }
    }

    static StatusEntry status(StatusEffect effect, float... f){
        StatusEntry s = new StatusEntry().set(effect, f[0]);
        if(f.length > 1){
            s.damageMultiplier = f[1];
            s.healthMultiplier = f[2];
            s.speedMultiplier = f[3];
            s.reloadMultiplier = f[4];
            s.buildSpeedMultiplier = f[5];
            s.dragMultiplier = f[6];
            s.armorOverride = f[7];
        }
        return s;
    }

    static WeaponMount[] mounts(int n){
        WeaponMount[] m = new WeaponMount[n];
        for(int i = 0; i < n; i++){
            m[i] = new WeaponMount(UnitTypes.dagger.weapons.first());
            m[i].aimX = i * 1.1f;
            m[i].aimY = -i;
            m[i].shoot = i % 2 == 1;
            m[i].rotate = i % 4 > 1;
        }
        return m;
    }

    static Ability[] abilities(float... data){
        Ability[] a = new Ability[data.length];
        for(int i = 0; i < data.length; i++){
            a[i] = new EmptyDataAbility();
            a[i].data = data[i];
        }
        return a;
    }

    static BuildPlan plan(int x, int y, int rotation, Block block, Object config){
        return new BuildPlan(x, y, rotation, block, config);
    }

    @SafeVarargs
    static <T> Queue<T> queue(T... items){
        Queue<T> q = new Queue<>();
        for(T t : items) q.add(t);
        return q;
    }

    /** TypeIO's methods, on a world of 20 by 20 tiles of air with a battery at 5, 6. */
    static String types() throws Exception{
        Vars.world.resize(20, 20);
        Vars.world.tiles.fill();
        Vars.world.tile(5, 6).setBlock(Blocks.battery, Team.sharded, 0);
        Building battery = Vars.world.build(5, 6);
        Unit dagger = UnitTypes.dagger.create(Team.sharded);
        BlockUnitUnit blockUnit = BlockUnitUnit.create();
        blockUnit.tile(battery);
        String text = "\u00e9\u4e2d\ud83d\ude00\u0000z";

        //writeObject and readObject
        Object[] objects = {null, 0, 5, -1, Integer.MAX_VALUE, Integer.MIN_VALUE, 5L, -1L, Long.MIN_VALUE, 1L << 40, 0f, -0f, 2f, 0.1f, Float.NaN,
            Float.POSITIVE_INFINITY, 0.0, -0.0, 3.0, 0.1, 1e300, Double.NaN, "", "plain", text, "x".repeat(1200), "x".repeat(1201), Items.copper,
            Liquids.water, Blocks.battery, UnitTypes.dagger, StatusEffects.burning, UnitCommand(), UnitStance(), new IntSeq(), IntSeq.with(1, -2, 3),
            new Point2(3, -4), new Point2(100000, -100000), points(0), points(3), points(255), points(256), Blocks.conveyor.techNode, true, false,
            battery, new BuildingBox(battery.pos()), new BuildingBox(-1), LAccess.totalItems, LAccess.config, LAccess.all[LAccess.all.length - 1],
            new byte[0], new byte[]{1, -1, 127, -128}, new byte[40000], new byte[40001], new boolean[0], new boolean[]{true, false, true},
            new boolean[1000], new boolean[1001], dagger, new UnitBox(77), new Vec2[0], new Vec2[]{new Vec2(1, 2), new Vec2(-0f, 0.1f)}, new Vec2(1.5f, -2),
            Team.sharded, Team.all[255], new int[0], new int[]{7, -7}, new int[1000], new int[1001], new Object[0], new Object[]{1, null, "a", 2f, null},
            new Object[]{new int[]{1}, 5}, new Object[]{new Object[]{1}}, new Object[]{null}, new Object[1001], new String[]{"a", null}, new Seq<>(), Bullet.create()};
        for(Object o : objects) object(o);
        put("writeObjectDouble", 2.0);
        put("writeObjectDouble", 0.1);
        object(new Color(1f, 0f, 0f, 1f));

        //what a read allows
        for(Object o : new Object[]{new int[201], new boolean[200], new boolean[201], new Object[201], new Vec2[0], IntSeq.with(new int[201]), "x".repeat(1300),
            new Point2[0], new byte[3], new Object[]{1}, 5}){
            byte[] b = put("writeObject", o);
            getObject(b, false, false, true);
            getObject(b, false, true, true);
            getObject(b, false, true, false);
        }
        getObject(put("writeObject", battery), false, false, true);
        getObject(put("writeObject", new BuildingBox(Point2.pack(1, 1))), false, false, true);
        getObject(put("writeObject", new BuildingBox(Point2.pack(30, 1))), false, false, true);
        for(String h : new String[]{"0f07", "0f", "170001", "17ffff", "18", "ff", "", "0563000100", "05ff0001", "05007fff", "0500ffff", "0963000100", "09007fff",
            "0d7fff", "0dffff", "0effffffff", "0e00009c41", "0e00000003aabb", "10ffffffff", "12ffff", "06ffff", "0603e9", "15ffff", "16ffffffff", "16000003e9",
            "160000000206000100000005", "16000000021500010000000501", "1600000002160000000001", "14ff", "0400", "0405000161", "08ff"}){
            getObject(unhex(h), true, true, true);
        }
        Rand r = new Rand(20261223);
        for(int i = 0; i < 250; i++) object(randomObject(r, 2));

        //the rest, by type
        put("writeMounts", (Object)mounts(5));
        byte[] five = put("writeMounts", (Object)mounts(5));
        get("readMounts", five, (Object)mounts(5));
        get("readMounts", five, (Object)mounts(3));
        get("readMounts", put("writeMounts", (Object)mounts(2)), (Object)mounts(4));
        get("readMounts", five);
        byte[] three = put("writeAbilities", (Object)abilities(1f, -2.5f, 0.1f));
        get("readAbilities", three, (Object)abilities(0f, 0f, 0f));
        get("readAbilities", three, (Object)abilities(9f));
        get("readAbilities", three);
        get("readAbilities", unhex("ff"), (Object)abilities());
        put("writeUnit", (Object)null);
        put("writeUnit", dagger);
        put("writeUnit", blockUnit);
        get("readUnit", unhex("0000000005"));
        get("readUnit", unhex("0300000005"));
        get("readUnit", put("writeUnit", blockUnit));
        both("Command", (Object)null);
        both("Command", UnitCommand());
        both("Stance", (Object)null);
        both("Stance", UnitStance());
        get("readStance", unhex("fe"));
        get("readCommand", unhex("fe"));
        put("writePosEntity", (Object)null);
        put("writePosEntity", dagger);
        put("writeEntity", (Object)null);
        put("writeEntity", dagger);
        both("Building", (Object)null);
        both("Building", battery);
        both("Tile", (Object)null);
        both("Tile", Vars.world.tile(19, 3));
        both("Block", (Object)null);
        both("Block", Blocks.battery);
        get("readBlock", unhex("7fff"));

        BuildPlan remove = new BuildPlan(5, 6);
        BuildPlan[] plans = {plan(1, 2, 3, Blocks.conveyor, null), plan(19, 19, 0, Blocks.battery, points(2)), remove, plan(3, 3, 1, Blocks.sorter, Items.lead),
            plan(40, 40, 1, Blocks.sorter, Items.lead), plan(4, 4, 2, Blocks.message, "hi")};
        for(BuildPlan p : plans) both("Plan", p);
        //the config is read past when the plan says it has none
        get("readPlan", unhex("0000010002" + "0001" + "02" + "00" + "0100000005"));
        get("readPlan", unhex("0200010002" + "0001" + "02" + "02" + "0100000005"));
        both("Plans", (Object)plans);
        both("Plans", (Object)null);
        both("Plans", (Object)new BuildPlan[0]);
        get("readPlans", unhex("fffe"));
        both("PlansQueueNet", (Object)null);
        both("PlansQueueNet", queue(plans));
        get("readPlansQueue", put("writePlansQueueNet", queue(plans)));
        get("readPlansQueue", unhex("ffffffff"));
        get("readPlansQueueNet", unhex("00000015"));
        BuildPlan[] many = new BuildPlan[30];
        for(int i = 0; i < many.length; i++) many[i] = plan(i % 20, 1, 0, Blocks.router, null);
        both("PlansQueueNet", queue(many));
        both("PlansQueueNet", queue(plan(1, 1, 0, Blocks.message, "\u00e9".repeat(250)), plan(1, 2, 0, Blocks.message, "\u00e9".repeat(250)),
            plan(1, 3, 0, Blocks.message, "abc"), plan(1, 4, 0, Blocks.message, "abc")));
        both("PlansQueueNet", queue(plan(1, 1, 0, Blocks.canvas, new byte[501]), plan(1, 2, 0, Blocks.router, null)));
        ClientBuildPlans client = new ClientBuildPlans();
        client.add(plan(1, 2, 3, Blocks.conveyor, 5));
        client.add(plan(1, 2, 3, Blocks.battery, points(2)));
        client.add(plan(300, 2, 0, Blocks.sorter, Items.lead));
        client.add(plan(3, 2, 1, Blocks.illuminator, 7L));
        client.add(plan(3, 2, 1, Blocks.battery, 1.5f));
        client.add(plan(3, 2, 1, Blocks.battery, 1.5));
        client.add(plan(3, 2, 1, Blocks.battery, true));
        client.add(plan(3, 2, 1, Blocks.battery, "text"));
        both("ClientPlans", client);
        both("ClientPlans", (Object)null);
        ClientBuildPlans breaking = new ClientBuildPlans();
        breaking.add(remove);
        put("writeClientPlans", breaking);
        get("readClientPlans", unhex("03e9"));
        get("readClientPlans", unhex("0001000100027fff"));
        get("readClientPlans", unhex("0001000100020001" + "04"));

        both("VecNullable", (Object)null);
        both("VecNullable", new Vec2(1.25f, -3));
        get("readVecNullable", unhex("7fc000003f800000"));
        both("Vec2", (Object)null);
        both("Vec2", new Vec2(1.25f, 0.1f));
        get("readVec2", unhex("3f80000040000000"), new Vec2(9, 9));
        both("Status", status(StatusEffects.burning, 60.5f));
        both("Status", status(StatusEffects.burning, 60.5f, 2, 2, 2, 2, 2, 2, 2));
        both("Status", status(StatusEffects.dynamic, 1f));
        both("Status", status(StatusEffects.dynamic, 1f, 2, 1.1f, 0.3f, 0, 5, 6, 0));
        both("Status", status(StatusEffects.dynamic, 1f, 1, 1.1f, 1, 0.7f, 1, 6, -1));
        both("Status", status(StatusEffects.dynamic, 1f, 1, 1, 1, 1, 1, 1, 12));
        both("Items", new ItemStack(Items.titanium, 1234567));
        both("Items", new ItemStack(null, -5));
        get("readItems", unhex("000300000009"), new ItemStack(Items.lead, 1));
        both("ItemStacks", (Object)ItemStack.with(Items.copper, 5, Items.lead, 6));
        both("ItemStacks", (Object)new ItemStack[0]);
        get("readItemStacks", unhex("ffff"));
        both("LiquidStacks", (Object)new LiquidStack[]{new LiquidStack(Liquids.oil, 0.1f), new LiquidStack(null, 2f)});
        both("Team", (Object)null);
        both("Team", Team.all[200]);
        both("UnitType", UnitTypes.flare);
        both("Effect", Fx.explosion);
        both("Color", new Color(0.2f, 0.4f, 1f, 0.5f));
        get("readColor", unhex("11223344"), new Color());
        both("IntSeq", IntSeq.with(4, 5, -6));
        both("IntSeq", new IntSeq());
        get("readIntSeq", unhex("ffffffff"));
        both("Content", Liquids.oil);
        both("Content", SectorPresets.groundZero);
        both("Liquid", (Object)null);
        both("Liquid", Liquids.slag);
        both("BulletType", Bullets.fireball);
        both("Item", (Object)null);
        both("Item", Items.sand);
        both("Weather", (Object)null);
        both("Weather", Weathers.rain);
        both("String", (Object)null);
        both("String", text);
        both("Bytes", (Object)new byte[]{1, 2, -3});
        get("readBytes", unhex("ffff"));
        both("Ints", (Object)new int[]{1, -2, 1 << 30});
        both("Shorts", (Object)new short[]{1, -2, 32767, -32768});
        String[] names = new String[14];
        for(int i = 0; i < names.length; i++) names[i] = i == 3 ? null : "n" + i;
        both("Strings", (Object)names);
        get("readStrings", put("writeStrings", names, 12));
        put("writeStrings", names, 300);
        both("Strings", (Object)new String[]{"a", null});
        both("Strings", (Object)new String[0]);
        both("StringArray", (Object)new String[][]{{"a", "b"}, {}, {null, text}});

        //what packets hold
        for(KickReason k : KickReason.values()) both("Kick", k);
        for(AdminAction a : AdminAction.values()) both("Action", a);
        for(LMarkerControl c : LMarkerControl.values()) both("MarkerControl", c);
        for(String name : new String[]{"readKick", "readAction", "readMarkerControl"}){
            for(String h : new String[]{"05", "10", "1a", "7f", "80", "ff", ""}) get(name, unhex(h));
        }
        both("TraceInfo", new TraceInfo("127.0.0.1", "uuid==", "en", true, false, 5, -6, new String[]{"127.0.0.1", null}, new String[]{text, "a"}));
        both("TraceInfo", new TraceInfo(null, null, null, false, true, 1 << 30, 0, names, names));
        both("TraceInfo", new TraceInfo("", "", "", true, true, 0, 0, new String[0], new String[0]));
        //only a byte of 1 is true
        get("readTraceInfo", unhex("000000" + "0201" + "0000000100000002" + "0000"));
        get("readTraceInfo", unhex("000000" + "0102" + "0000000100000002" + "0100" + "0101000161"));

        //menus
        both("MenuResult", menu(0, null));
        both("MenuResult", menu(-2, "ok", "slider", 0.1f, "check", true, "off", false, "text", text, "", "", "nan", Float.NaN));
        both("MenuResult", menu(1L << 40 | 7, text.substring(0, 2), text, text, "zero", -0f));
        both("MenuResult", menu(1, "", "a", ""));
        put("writeMenuResult", menu(1, "x", "point", new Point2(1, 2)));
        both("MenuResult", menu(5, "x".repeat(500)));
        both("MenuResult", menu(5, "x".repeat(501)));
        for(int count : new int[]{500, 501}){
            Object[] values = new Object[count * 2];
            for(int i = 0; i < count; i++){
                values[2 * i] = "k" + i;
                values[2 * i + 1] = i % 2 == 0 ? (Object)(i * 0.5f) : (Object)(i % 3 == 0);
            }
            both("MenuResult", menu(9, "many", values));
        }
        //the most a string holds; menus() has how many chars are left for the ones after it
        both("MenuResult", menu(5, "r", "a", "v".repeat(1000)));
        both("MenuResult", menu(5, "r", "a", "v".repeat(1001)));
        both("MenuResult", menu(5, "r", "k".repeat(1000), 1f));
        both("MenuResult", menu(5, "r", "k".repeat(1001), 1f));
        for(String h : new String[]{"000000000000000000" + "01f5", "000000000000000000" + "ffff", "000000000000000000" + "0001" + "000161" + "03",
            "000000000000000000" + "0001" + "000161" + "ff", "000000000000000000" + "0002" + "000161" + "003f800000" + "000161" + "0100", "000000000000000005" + "000161" + "0000",
            "00000000000000000", "000000000000000000" + "0001" + "000161" + "0105"}){
            if(h.length() % 2 == 0) get("readMenuResult", unhex(h));
        }
        both("UiBuilder", UiBuilder.table().margin(4f).background("button").add(UiBuilder.label(text).wrap().color(Color.red)).row()
            .add(UiBuilder.slider(0f, 10f, 0.1f).id("s")).add(UiBuilder.check("c").checked(true).id("c")).add(UiBuilder.button("ok").clicked("ok").disabled(false)));
        both("UiBuilder", UiBuilder.pane().add(UiBuilder.table().add(UiBuilder.imageButton("icon")).add(UiBuilder.space())).grow());
        both("UiBuilder", UiBuilder.label(""));
        for(String h : new String[]{"ff0000", "000001", "000001ff", "0000010005", ""}) get("readUiBuilder", unhex(h));

        //a string in a ByteBuffer
        for(String s : new String[]{null, "", "plain", text, "x".repeat(300)}){
            getBuffer(putBuffer(400, s));
            for(int capacity : new int[]{0, 1, 2, 3, 6, 7, 8}) putBuffer(capacity, s);
        }
        for(String h : new String[]{"", "00", "0000", "000161", "00016162", "000261", "fffe", "8000", "ffff61", "0002c328", "01006162"}) getBuffer(unhex(h));
        return rows(typeRows);
    }

    static UnitCommand UnitCommand(){
        return UnitCommand.mineCommand;
    }

    static UnitStance UnitStance(){
        return UnitStance.patrol;
    }

    // ---- json

    static List<String> jsonRows;

    /** The simple name of an exception and of each of its causes. */
    static String thrown(Throwable t){
        StringBuilder b = new StringBuilder();
        for(; t != null; t = t.getCause()) b.append(b.length() == 0 ? "" : " < ").append(t.getClass().getSimpleName());
        return b.toString();
    }

    interface JsonBody{
        String get() throws Exception;
    }

    static void jsonRow(String kind, String type, String in, JsonBody body){
        String out, err;
        try{
            out = quote(body.get());
            err = "null";
        }catch(Throwable t){
            out = "null";
            err = quote(thrown(t));
        }
        jsonRows.add("[" + quote(kind) + ", " + quote(type) + ", " + (in == null ? "null" : quote(in)) + ", " + out + ", " + err + "]");
    }

    static String written(Object o){
        return o == null ? "null" : JsonIO.write(o);
    }

    /** What reading the text as the class gives, written again; in UBJSON too, and read back from that. */
    static void jsonRead(Class<?> type, String in){
        jsonRow("read", type.getName(), in, () -> written(JsonIO.read(type, in)));
        Object value;
        try{
            value = JsonIO.read(type, in);
        }catch(Throwable t){
            return;
        }
        if(value == null) return;
        jsonRow("bytes", type.getName(), in, () -> {
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            JsonIO.writeBytes(value, null, new DataOutputStream(out));
            return hex(out.toByteArray());
        });
        jsonRow("unbytes", type.getName(), in, () -> {
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            JsonIO.writeBytes(value, null, new DataOutputStream(out));
            return written(JsonIO.readBytes(type, null, new DataInputStream(new ByteArrayInputStream(out.toByteArray()))));
        });
    }

    static float jsonFloat(Rand r){
        switch(r.random(0, 5)){
            case 0: return r.random(-5, 5);
            case 1: return r.random(0, 40) / 4f;
            case 2: return r.random(1f);
            case 3: return r.random(-1e9f, 1e9f);
            case 4: return r.random(1e-6f);
            default: return r.random(100f);
        }
    }

    /** Sets some of an object's own fields of the simple types to random values. */
    static <T> T randomFields(Rand r, T object, float chance) throws Exception{
        String[] strings = {"", "a b", "null", "true", "12", "it's: [red]{x}", "caf\u00e9 \u2603", "tab\tline\n\"q\" \\\\ //", "{a:1}", " lead"};
        for(java.lang.reflect.Field f : object.getClass().getFields()){
            if(java.lang.reflect.Modifier.isStatic(f.getModifiers()) || java.lang.reflect.Modifier.isFinal(f.getModifiers()) || !r.chance(chance)) continue;
            Class<?> t = f.getType();
            if(t == boolean.class) f.setBoolean(object, r.nextInt(2) == 0);
            else if(t == int.class) f.setInt(object, r.nextInt(4) == 0 ? r.random(-1000000000, 1000000000) : r.random(-9, 300));
            else if(t == float.class) f.setFloat(object, jsonFloat(r));
            else if(t == String.class) f.set(object, strings[r.random(0, strings.length - 1)]);
            else if(t == Color.class) f.set(object, new Color(r.random(1f), r.random(1f), r.random(1f), r.random(1f)));
            else if(t == Team.class) f.set(object, Team.all[r.random(0, 255)]);
            else if(t == byte.class) f.setByte(object, (byte)r.random(-128, 127));
            else if(t == String[].class) f.set(object, r.nextInt(3) == 0 ? new String[0] : new String[]{strings[r.random(0, strings.length - 1)], "flag"});
            else if(t == Vec2.class) f.set(object, new Vec2(jsonFloat(r), jsonFloat(r)));
            else if(t == Point2.class) f.set(object, new Point2(r.random(-9, 500), r.random(0, 500)));
            else if(t == Point2[].class) f.set(object, new Point2[]{new Point2(r.random(0, 500), 2), new Point2()});
            else if(t == Item.class) f.set(object, Items.lead);
            else if(t == Block.class) f.set(object, Vars.content.blocks().get(r.random(0, 300)));
            else if(t == UnitType.class) f.set(object, UnitTypes.mace);
            else if(t == UnlockableContent.class) f.set(object, r.nextInt(3) == 0 ? null : r.nextInt(2) == 0 ? Blocks.duo : Liquids.slag);
            else if(t == float[].class) for(int i = 0; i < ((float[])f.get(object)).length; i++) if(r.chance(0.3f)) ((float[])f.get(object))[i] = jsonFloat(r);
            else if(t == MapObjectives.ObjectiveMarker[].class) f.set(object, new MapObjectives.ObjectiveMarker[]{randomMarker(r), randomMarker(r)});
        }
        return object;
    }

    static MapObjectives.ObjectiveMarker randomMarker(Rand r) throws Exception{
        MapObjectives.ObjectiveMarker m = randomFields(r, MapObjectives.allMarkerTypes.get(r.random(0, MapObjectives.allMarkerTypes.size - 1)).get(), 0.5f);
        if(r.chance(0.5f)) m.setTexture(r.nextInt(2) == 0 ? "sprite" : Blocks.router);
        return m;
    }

    static MapObjectives randomObjectives(Rand r) throws Exception{
        MapObjectives all = new MapObjectives();
        for(int i = r.random(1, 5); i > 0; i--){
            var o = randomFields(r, MapObjectives.allObjectiveTypes.get(r.random(0, MapObjectives.allObjectiveTypes.size - 1)).get(), 0.5f);
            if(all.all.any() && r.nextInt(2) == 0) o.parents.add(all.all.get(r.random(0, all.all.size - 1)));
            all.all.add(o);
        }
        return all;
    }

    static byte[] bytes(DataBody body) throws IOException{
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        body.run(new DataOutputStream(out));
        return out.toByteArray();
    }

    interface DataBody{
        void run(DataOutputStream out) throws IOException;
    }

    /** Markers read from JSON, written as a save writes them and read back: the bytes, and each marker's place in the lists. */
    static void markersRow(String in){
        jsonRow("markers", "", in, () -> {
            MapMarkers markers = new MapMarkers();
            int id = 0;
            for(Object m : JsonIO.read(MapObjectives.ObjectiveMarker[].class, in)) markers.add((id++ * 7919) % 100 - 20, (MapObjectives.ObjectiveMarker)m);
            byte[] b = bytes(markers::write);
            MapMarkers back = new MapMarkers();
            back.read(new DataInputStream(new ByteArrayInputStream(b)));
            StringBuilder s = new StringBuilder(hex(b));
            for(var list : new Seq[]{back.worldMarkers, back.mapMarkers, back.lightMarkers}){
                s.append(" /");
                for(Object o : list){
                    var m = (MapObjectives.ObjectiveMarker)o;
                    s.append(" ").append(m.world).append(",").append(m.minimap).append(",").append(m.light);
                }
            }
            return s.toString();
        });
    }

    static SpawnGroup randomGroup(Rand r) throws Exception{
        Seq<UnitType> units = Vars.content.units().select(u -> !u.internal);
        SpawnGroup g = randomFields(r, new SpawnGroup(units.get(r.random(0, units.size - 1))), 0.4f);
        if(r.chance(0.3f)) g.effect = Vars.content.statusEffects().get(r.random(0, Vars.content.statusEffects().size - 1));
        if(r.chance(0.3f)) g.items = new ItemStack(Vars.content.item(r.random(0, 15)), r.random(0, 50));
        if(r.chance(0.3f)) g.payloads = Seq.with(units.get(r.random(0, 9)), units.get(r.random(0, 9)));
        if(!r.chance(0.3f)) g.team = null;
        return g;
    }

    /** Content hashes by identity, so a set of it iterates in an order of its own each run: no set here holds two. */
    static Rules randomRules(Rand r) throws Exception{
        Rules rules = randomFields(r, new Rules(), r.random(0.6f));
        Seq<Block> blocks = Vars.content.blocks();
        if(r.chance(0.5f)) for(int i = r.random(1, 4); i > 0; i--) rules.spawns.add(randomGroup(r));
        if(r.chance(0.3f)) rules.loadout = ItemStack.list(Items.lead, 5, Items.titanium, r.random(0, 4000));
        if(r.chance(0.2f)) rules.loadout.clear();
        if(r.chance(0.3f)) rules.weather.add(randomFields(r, new Weather.WeatherEntry(), 0.7f));
        if(r.chance(0.3f)) rules.blockLimits.put(blocks.get(r.random(0, blocks.size - 1)), r.random(1, 30));
        if(r.chance(0.3f)) rules.bannedBlocks.add(blocks.get(r.random(0, blocks.size - 1)));
        if(r.chance(0.3f)) rules.bannedUnits.add(UnitTypes.flare);
        if(r.chance(0.3f)) rules.revealedBlocks.add(Blocks.duo);
        if(r.chance(0.3f)) rules.researched.add(r.chance(0.5f) ? Items.coal : Blocks.router);
        if(r.chance(0.3f)) rules.objectiveFlags.addAll("one", "two words", "3", "null");
        if(r.chance(0.3f)) rules.tags.put("key " + r.random(9), "va,lue");
        if(r.chance(0.3f)) rules.planet = Planets.erekir;
        if(r.chance(0.3f)) rules.attributes.set(Attribute.heat, jsonFloat(r));
        if(r.chance(0.2f)) rules.ambientMusic = Seq.with(new mindustry.audio.MusicContainer("game1"), new mindustry.audio.MusicContainer(""));
        if(r.chance(0.2f)) rules.darkMusic = new Seq<>();
        for(int i = r.random(0, 3); i > 0; i--) randomFields(r, rules.teams.get(Team.all[r.random(0, 8)]), 0.4f);
        return rules;
    }

    static String json() throws Exception{
        jsonRows = new ArrayList<>();
        Rand r = new Rand(20261223);

        jsonRead(Rules.class, "{}");
        for(int i = 0; i < 30; i++) jsonRead(Rules.class, JsonIO.write(randomRules(r)));
        for(int i = 0; i < 40; i++) jsonRead(SpawnGroup.class, JsonIO.write(randomGroup(r)));
        for(String s : new String[]{
            "{waves:true,waveTimer:false,spawns:[{type:chaos-array,end:10,scaling:2,effect:8},{type:nothing},{type:block},{effect:none},{type:flare,effect:boss,payloads:[dagger,nope,mace],team:3},{type:io.anuke.flare}]}",
            "{loadout:[{item:copper,amount:3},{item:nope,amount:4},{item:null,amount:5}]}",
            "{teams:{2:{infiniteResources:true},0:{ai:true}}}", "{teams:{x:{}}}", "{teams:{300:{}}}",
            "{bannedBlocks:[router]}", "{bannedBlocks:{values:[duo]}}", "{bannedBlocks:[nope]}", "{blockLimits:{duo:5}}", "{blockLimits:{duo:5.9}}",
            "{unknownField:3,another:{a:[1,2]},waves:true}", "{waves:maybe}", "{winWave:abc}", "{winWave:3.7}", "{winWave:\"12\"}", "{winWave:null}",
            "{dragMultiplier:\"0.5\"}", "{dragMultiplier:NaN}", "{env:-1}", "{ambientLight:ff00ff}", "{ambientLight:{r:1,g:0.5}}", "{ambientLight:zz}",
            "{planet:erekir}", "{planet:nope}", "{planet:null}", "{defaultTeam:5}", "{defaultTeam:900}", "{waveTeam:crux}", "{sector:serpulo-15}",
            "{sector:erekir-10}", "{attributes:{heat:1.5,water:2}}", "{attributes:{nope:1}}", "{tags:{a:b,c:3}}", "{ambientMusic:[a,{x:1}]}",
            "{weather:[{weather:rain,minFrequency:1.5,always:true},{weather:nope}]}", "{researched:[nope,duo]}", "[]", "3", "", "{waves:",
            "{waveSpacing:9223372036854775807}", "{waveSpacing:-9223372036854775808}", "{waveSpacing:9.3E18}", "{waveSpacing:1e20}", "{waveSpacing:16777217}", "{waveSpacing:Infinity}", "{waveSpacing:-0.0}",
            "{objectives:null}", "{objectives:[]}", "{objectives:[{class:item,item:copper}]}"
        }) jsonRead(Rules.class, s);
        String[] names = {"copper", "water", "duo", "dagger", "serpulo", "erekir", "rain", "groundZero", "ground-zero", "nope", "null", "\"\"", "3", "slag", "heat", "\"serpulo-20\"", "\"nope-1\"", "{}", "[]", "\"conveyor\"", "\"dart-mech-pad\"", "\"turbine-generator\"", "true"};
        Class<?>[] types = {Item.class, Liquid.class, Block.class, UnitType.class, Planet.class, Weather.class, SectorPreset.class, UnlockableContent.class, Attribute.class, Team.class, Color.class,
            mindustry.audio.MusicContainer.class, Sector.class};
        for(Class<?> t : types) for(String n : names) jsonRead(t, n);
        for(String s : new String[]{"{item:lead,amount:3}", "{item:lead}", "{amount:3}", "{item:nope,amount:2.5}"}) jsonRead(ItemStack.class, s);
        for(String s : new String[]{"[a,b]", "[]", "null", "[1,true,null]", "a"}) jsonRead(String[].class, s);
        for(String s : new String[]{"[]", "[0,5,-3,127]"}){
            for(var type : new Class<?>[]{byte[].class, short[].class, int[].class, long[].class, float[].class, double[].class}) jsonRead(type, s);
        }
        jsonRead(short[].class, "[300,-32768]");
        jsonRead(long[].class, "[4294967296,-1099511627776,9007199254740991]");
        jsonRead(float[].class, "[0.1,1e20,-2.5]");
        jsonRead(double[].class, "[0.1,1e20,-2.5,3000000000]");
        for(String s : new String[]{"{}", "{wavesLasted:3,buildingsBuilt:7}"}) jsonRead(GameStats.class, s);

        for(var filter : mindustry.maps.Maps.allFilterTypes){
            var f = filter.get();
            jsonRow("tag", f.getClass().getName(), null, () -> JsonIO.json.getTag(f.getClass()));
            var list = Seq.with(f, randomFields(r, filter.get(), 0.8f));
            jsonRead(Seq.class, JsonIO.write(list));
        }
        jsonRow("filters", "", null, () -> JsonIO.write(Vars.maps.readFilters(null)));
        for(String s : new String[]{"", "[]", "[{class:Noise,scl:3}]", "[{class:mindustry.maps.filters.OreFilter,ore:ore-lead,seed:4}]", "[{class:Nope}]", "[{", "{class:io.anuke.mindustry.Nope}"}){
            jsonRow("filters", "", s, () -> JsonIO.write(Vars.maps.readFilters(s)));
        }
        jsonRow("waves", "", null, () -> Vars.maps.writeWaves(null) + Vars.maps.readWaves(null));
        jsonRow("waves", "", "[]", () -> Vars.maps.writeWaves(Vars.maps.readWaves("[]")));
        for(int i = 0; i < 10; i++){
            Seq<SpawnGroup> groups = new Seq<>();
            for(int j = r.random(1, 5); j > 0; j--) groups.add(randomGroup(r));
            String s = Vars.maps.writeWaves(groups);
            jsonRow("waves", "", s, () -> Vars.maps.writeWaves(Vars.maps.readWaves(s)));
        }
        for(String s : new String[]{"{a:1,b:[1,2,{c:d}]}", "[]", "{\"a b\":\"c\"}"}) jsonRow("print", "", s, () -> JsonIO.print(s));
        for(int i = 0; i < 12; i++){
            String s = JsonIO.write(randomRules(r));
            jsonRow("copy", "", s, () -> JsonIO.write(JsonIO.read(Rules.class, s).copy()));
            jsonRow("base", "", s, () -> {
                Rules base = new Rules();
                base.waves = base.fog = true;
                base.winWave = 77;
                return JsonIO.write(JsonIO.read(base, s));
            });
            jsonRow("into", "", s, () -> JsonIO.write(JsonIO.copy(JsonIO.read(Rules.class, s), new Rules())));
            jsonRow("packet", "", s, () -> {
                ByteArrayOutputStream out = new ByteArrayOutputStream();
                TypeIO.writeRules(new Writes(new DataOutputStream(out)), JsonIO.read(Rules.class, s));
                Rules back = TypeIO.readRules(new Reads(new DataInputStream(new ByteArrayInputStream(out.toByteArray()))));
                return hex(out.toByteArray()).substring(0, 40) + JsonIO.write(back);
            });
        }
        for(var prov : MapObjectives.allObjectiveTypes) jsonRow("tag", prov.get().getClass().getName(), null, () -> JsonIO.json.getTag(prov.get().getClass()));
        for(var prov : MapObjectives.allMarkerTypes) jsonRow("tag", prov.get().getClass().getName(), null, () -> JsonIO.json.getTag(prov.get().getClass()));
        for(int i = 0; i < 40; i++) jsonRead(MapObjectives.class, JsonIO.write(randomObjectives(r)));
        for(int i = 0; i < 40; i++) jsonRead(MapObjectives.ObjectiveMarker.class, JsonIO.json.toJson(randomMarker(r), MapObjectives.ObjectiveMarker.class));
        for(String s : new String[]{
            "[{class:Item,item:copper,parents:[]},{class:Timer,parents:[0,1,2,5,-1],editorPos:65538}]", "[{class:item}]", "[{class:Item}]", "[{parents:[]}]", "[{class:Nope,parents:[]}]", "{}",
            "[{class:mindustry.game.MapObjectives$FlagObjective,flag:a,parents:[]}]", "[{class:Flag,flag:a,markers:[{class:Minimap,world:true,minimap:false},{class:point,light:3}],parents:[]}]", "[{class:FlagObjective,parents:[]}]"
        }) jsonRead(MapObjectives.class, s);
        for(int i = 0; i < 15; i++){
            String objectives = JsonIO.write(randomObjectives(r));
            jsonRow("objectives", "", objectives, () -> {
                byte[] b = bytes(out -> TypeIO.writeObjectives(new Writes(out), JsonIO.read(MapObjectives.class, objectives)));
                return hex(b).substring(0, 16) + JsonIO.write(TypeIO.readObjectives(new Reads(new DataInputStream(new ByteArrayInputStream(b)))));
            });
            MapObjectives.ObjectiveMarker[] markers = new MapObjectives.ObjectiveMarker[r.random(1, 6)];
            for(int j = 0; j < markers.length; j++) markers[j] = randomMarker(r);
            String marker = JsonIO.json.toJson(markers[0], MapObjectives.ObjectiveMarker.class);
            jsonRow("marker", "", marker, () -> {
                byte[] b = bytes(out -> TypeIO.writeObjectiveMarker(new Writes(out), JsonIO.read(MapObjectives.ObjectiveMarker.class, marker)));
                return hex(b).substring(0, 16) + JsonIO.json.toJson(TypeIO.readObjectiveMarker(new Reads(new DataInputStream(new ByteArrayInputStream(b)))), MapObjectives.ObjectiveMarker.class);
            });
            markersRow(JsonIO.json.toJson(markers, MapObjectives.ObjectiveMarker[].class));
        }
        markersRow("[]");
        return rows(jsonRows);
    }
}
