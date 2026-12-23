// Rodustry: original file (GPL-3.0).
// The liquids lane's test vectors for schematics (docs/LANES.md), written to RODUSTRY_OUT/vectors/liquids-schematics.json:
// what upstream writes, reads, turns, plans, takes from a world and places in one, and what its list of files does.
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsLiquidsSchematics.java tools/extract/VectorsLiquids.java
//
// A config is [kind, what it holds...], and null is null. A schematic is [width, height, tags, labels, tiles], its tags
// in the map's order and each tile [block, x, y, rotation, config].
package rodustry;

import arc.*;
import arc.files.*;
import arc.math.*;
import arc.math.geom.*;
import arc.struct.*;
import arc.util.serialization.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.ctype.*;
import mindustry.entities.units.*;
import mindustry.game.*;
import mindustry.game.Schematic.*;
import mindustry.gen.*;
import mindustry.type.*;
import mindustry.world.*;
import mindustry.world.blocks.*;
import mindustry.world.blocks.logic.*;
import mindustry.world.blocks.storage.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.nio.charset.*;
import java.nio.file.Paths;
import java.util.*;

public class VectorsLiquidsSchematics{
    static final Rand rand = new Rand(VectorsLiquids.seed + 5);

    /** Blocks of every size, with each kind of config a building keeps. */
    static final String[] pool = {"conveyor", "junction", "router", "sorter", "inverted-sorter", "bridge-conveyor", "mass-driver", "item-source",
        "liquid-source", "unloader", "conduit", "bridge-conduit", "power-node", "power-node-large", "battery", "combustion-generator", "solar-panel",
        "silicon-smelter", "mender", "overdrive-projector", "thermal-generator", "vault", "illuminator", "switch", "message", "copper-wall-large", "thorium-wall-large",
        "mechanical-drill", "laser-drill", "ground-factory", "additive-reconstructor", "micro-processor", "diode", "thorium-reactor", "liquid-tank",
        "impact-reactor", "duo", "hail"};

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        VectorsLiquids.headless(() ->
            java.nio.file.Files.write(dir.resolve("liquids-schematics.json"), all().getBytes(StandardCharsets.UTF_8)));
    }

    static String all() throws Exception{
        Vars.schematics = new Schematics();
        Seq<Schematic> made = new Seq<>();
        List<String> parts = new ArrayList<>();
        // The files first: the blocks they unlock stay so, for the plans of a campaign.
        String files = files();
        parts.add("\"loadouts\": " + loadouts());
        parts.add("\"written\": " + written(made));
        parts.add("\"rotated\": " + rotated(made));
        parts.add("\"plans\": " + plans(made));
        parts.add("\"streams\": " + streams());
        parts.add("\"created\": " + created());
        parts.add("\"placed\": " + placed(made));
        parts.add("\"files\": " + files);
        return "{\n" + String.join(",\n", parts) + "\n}\n";
    }

    static String row(Object... values){
        StringJoiner join = new StringJoiner(", ", "[", "]");
        for(Object v : values) join.add(String.valueOf(v));
        return join.toString();
    }

    static String rows(List<String> rows){
        return "[\n" + String.join(",\n", rows) + "\n]";
    }

    static String text(String s){
        StringBuilder out = new StringBuilder("\"");
        for(char c : s.toCharArray()){
            if(c == '"' || c == '\\') out.append('\\').append(c);
            else if(c < 32 || c > 126) out.append(String.format("\\u%04x", (int)c));
            else out.append(c);
        }
        return out.append('"').toString();
    }

    static String base64(byte[] bytes){
        return text(new String(Base64Coder.encode(bytes)));
    }

    static String config(Object c){
        if(c == null) return "null";
        if(c instanceof MappableContent m) return row("\"content\"", text(m.getContentType().name()), text(m.name));
        if(c instanceof Point2 p) return row("\"point\"", p.x, p.y);
        if(c instanceof Point2[] a){
            StringJoiner join = new StringJoiner(", ", "[\"points\"", "]");
            for(Point2 p : a) join.add((join.length() > 10 ? "" : ", ") + p.x).add("" + p.y);
            return join.toString();
        }
        if(c instanceof Integer i) return row("\"int\"", i);
        if(c instanceof Boolean b) return row("\"bool\"", b);
        if(c instanceof Float f) return row("\"float\"", Float.floatToRawIntBits(f));
        if(c instanceof String s) return row("\"string\"", text(s));
        if(c instanceof byte[] b) return row("\"bytes\"", base64(b));
        throw new IllegalArgumentException(c.getClass().getName());
    }

    static String labels(Schematic s){
        StringJoiner join = new StringJoiner(", ", "[", "]");
        for(String label : s.labels) join.add(text(label));
        return join.toString();
    }

    static String schematic(Schematic s){
        StringJoiner tags = new StringJoiner(", ", "[", "]"), tiles = new StringJoiner(", ", "[", "]");
        for(var e : s.tags) tags.add(row(text(e.key), text(e.value)));
        for(Stile t : s.tiles) tiles.add(row(t.block == null ? "null" : text(t.block.name), t.x, t.y, t.rotation, config(t.config)));
        return row(s.width, s.height, tags, labels(s), tiles);
    }

    static Block block(String name){
        return Vars.content.block(name);
    }

    static byte[] processor(){
        Seq<LogicBlock.LogicLink> links = new Seq<>();
        for(int i = rand.random(0, 3); i > 0; i--) links.add(new LogicBlock.LogicLink(rand.random(-9, 9), rand.random(-9, 9), "cell" + i, true));
        return LogicBlock.compress("set x " + rand.random(0, 999) + "\nend\n", links);
    }

    /** A config for this block: mostly one it takes, sometimes any. */
    static Object someConfig(Block block, boolean any){
        if(block instanceof LogicBlock) return rand.chance(0.2) ? null : processor();
        if(any && rand.chance(0.3)){
            switch(rand.random(0, 7)){
                case 0: return rand.random(-100000, 100000);
                case 1: return rand.chance(0.5);
                case 2: return rand.random(-40, 40) / 7f;
                case 3: return "a \"text\" \u00e9\n" + rand.random(0, 99);
                case 4: return Vars.content.units().random(rand);
                case 5: return Vars.content.blocks().random(rand);
                case 6: return new Point2(rand.random(-300, 300), rand.random(-300, 300));
                default: return new Point2[0];
            }
        }
        switch(block.name){
            case "sorter": case "inverted-sorter": case "item-source": case "unloader":
                return rand.chance(0.2) ? null : Vars.content.items().random(rand);
            case "liquid-source": return Vars.content.liquids().random(rand);
            case "bridge-conveyor": case "bridge-conduit": case "mass-driver":
                return rand.chance(0.2) ? null : rand.chance(0.5) ? new Point2(rand.random(-3, 3), 0) : new Point2(0, rand.random(-3, 3));
            case "power-node": case "power-node-large":
                Point2[] points = new Point2[rand.random(0, 4)];
                for(int i = 0; i < points.length; i++) points[i] = new Point2(rand.random(-8, 8), rand.random(-8, 8));
                return points;
            case "illuminator": return rand.random(-100000, 100000);
            case "switch": return rand.chance(0.5);
            case "message": return "note " + rand.random(0, 99);
            case "ground-factory": return rand.chance(0.3) ? null : UnitTypes.dagger;
            default: return null;
        }
    }

    static Schematic some(int n){
        Seq<Stile> tiles = new Seq<>();
        int width = n % 7 == 0 ? rand.random(1, 128) : rand.random(1, 16), height = n % 7 == 1 ? rand.random(1, 128) : rand.random(1, 16);
        if(n % 3 == 0) tiles.add(new Stile(rand.chance(0.6) ? Blocks.coreShard : Blocks.coreFoundation, width / 2, height / 2, null, (byte)0));
        for(int i = n == 5 ? 0 : rand.random(1, 14); i > 0; i--){
            Block b = block(pool[rand.random(pool.length - 1)]);
            tiles.add(new Stile(b, rand.random(0, width - 1), rand.random(0, height - 1), someConfig(b, true), (byte)rand.random(0, 3)));
        }
        StringMap tags = new StringMap();
        if(n % 4 != 0) tags.put("name", "scheme " + rand.random(0, 50));
        if(n % 3 == 1) tags.put("description", "\u00e9t\u00e9 \"" + n + "\"\n\u4e2d");
        if(n % 5 == 0) tags.put("steamid", "" + rand.random(1, 99999));
        Schematic s = new Schematic(tiles, tags, width, height);
        for(int i = rand.random(0, 3); i > 0; i--) s.labels.add(rand.chance(0.5) ? "tag \"" + i + "\"" : "logic" + i);
        return s;
    }

    static String loadouts() throws Exception{
        List<String> out = new ArrayList<>();
        for(Schematic s : new Schematic[]{Loadouts.basicShard, Loadouts.basicFoundation, Loadouts.basicNucleus, Loadouts.basicBastion}){
            String before = schematic(s);
            out.add(row(before, text(Vars.schematics.writeBase64(s))));
        }
        return rows(out);
    }

    static String written(Seq<Schematic> made) throws Exception{
        List<String> out = new ArrayList<>();
        for(int n = 0; n < 60; n++){
            Schematic s = some(n);
            String before = schematic(s);
            StringJoiner needs = new StringJoiner(", ", "[", "]");
            for(ItemStack stack : s.requirements()) needs.add(row(text(stack.item.name), stack.amount));
            String about = row(Float.floatToRawIntBits(s.powerProduction()), Float.floatToRawIntBits(s.powerConsumption()), needs,
                s.hasCore() ? text(s.findCore().name) : "null", text(s.name()), text(s.description()), s.getSteamID() == null ? "null" : text(s.getSteamID()));
            String base = Vars.schematics.writeBase64(s);
            Schematic read = Schematics.readBase64((n % 2 == 0 ? " \n" : "") + base + (n % 3 == 0 ? "\t\n " : ""));
            out.add(row(before, about, text(base), schematic(read)));
            made.add(read);
        }
        return rows(out);
    }

    static String rotated(Seq<Schematic> made){
        List<String> out = new ArrayList<>();
        for(int n = 0; n < 150; n++){
            int i = rand.random(made.size - 1), times = rand.random(-5, 5);
            Schematic turned = Schematics.rotate(made.get(i), times);
            // A turned one turns again, without a copy.
            int more = rand.chance(0.3) ? rand.random(-3, 3) : 0;
            out.add(row(i, times, more, schematic(Schematics.rotate(turned, more))));
        }
        return rows(out);
    }

    static String plans(Seq<Schematic> made){
        List<String> out = new ArrayList<>();
        Schematic hidden = new Schematic(new Seq<>(), new StringMap(), 5, 4);
        for(String name : new String[]{"build1", "core-shard", "conveyor", "scrap-walls", "spawn", "deconstruct2", "item-source", "legacy-mech-pad", "diode", "stone", "scrap-wall", "command-center", "interplanetary-accelerator"}){
            if(block(name) != null) hidden.tiles.add(new Stile(block(name), hidden.tiles.size % 5, hidden.tiles.size / 5, null, (byte)0));
        }
        for(int n = 0; n < 90; n++){
            int i = n < 6 ? -1 : rand.random(made.size - 1), x = rand.random(-20, 200), y = rand.random(-20, 200);
            boolean check = n % 2 == 0, campaign = n % 3 == 0;
            Vars.state.rules.sector = campaign ? SectorPresets.groundZero.sector : null;
            StringJoiner join = new StringJoiner(", ", "[", "]");
            for(BuildPlan p : Vars.schematics.toPlans(i < 0 ? hidden : made.get(i), x, y, check)) join.add(row(text(p.block.name), p.x, p.y, p.rotation, config(p.config)));
            out.add(row(i < 0 ? schematic(hidden) : i, x, y, check, campaign, join));
        }
        Vars.state.rules.sector = null;
        return rows(out);
    }

    interface Body{
        void write(DataOutputStream stream) throws IOException;
    }

    static byte[] stream(String header, int version, Body body) throws IOException{
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        bytes.write(header.getBytes(StandardCharsets.US_ASCII));
        bytes.write(version);
        try(DataOutputStream stream = new DataOutputStream(new java.util.zip.DeflaterOutputStream(bytes))){
            body.write(stream);
        }
        return bytes.toByteArray();
    }

    static void head(DataOutputStream stream, int width, int height, String... tags) throws IOException{
        stream.writeShort(width);
        stream.writeShort(height);
        stream.writeByte(tags.length / 2);
        for(String tag : tags) stream.writeUTF(tag);
    }

    static void legacy(DataOutputStream stream, int position, int config, boolean old) throws IOException{
        stream.writeInt(position);
        if(old) stream.writeInt(config);
        else{
            stream.writeByte(1);
            stream.writeInt(config);
        }
        stream.writeByte(rand.random(0, 3));
    }

    /** Texts that upstream's own write doesn't make: version 0, names since changed, labels and maps gone wrong, and errors. */
    static String streams() throws IOException{
        List<byte[]> all = new ArrayList<>();
        String[] names = {"sorter", "unloader", "item-source", "liquid-source", "mass-driver", "bridge-conveyor", "phase-conveyor", "bridge-conduit",
            "illuminator", "conveyor", "inverted-sorter", "mass-conveyor", "turbine-generator", "dagger-factory", "no-such-block", "air", "command-center", "rock"};
        for(int version = 0; version < 2; version++){
            boolean old = version == 0;
            for(int n = 0; n < 6; n++){
                all.add(stream("msch", version, stream -> {
                    head(stream, rand.random(1, 128), rand.random(1, 128), "name", "old", "other", "tag");
                    stream.writeByte(names.length);
                    for(String name : names) stream.writeUTF(name);
                    stream.writeInt(names.length);
                    for(int i = 0; i < names.length; i++){
                        stream.writeByte(i);
                        boolean point = i >= 4 && i <= 7;
                        legacy(stream, Point2.pack(rand.random(0, 60), rand.random(0, 60)), point ? Point2.pack(rand.random(0, 60), rand.random(0, 60)) : rand.random(-1, 12), old);
                    }
                }));
            }
        }
        // An id that another version of the game gave to something else, and one it had that is gone.
        String map = "{0:{lead:0,gone:1,copper:5},4:{water:3}}";
        for(int id = 0; id < 7; id++){
            int item = id;
            all.add(stream("msch", 1, stream -> {
                head(stream, 3, 3, "contentMap", map);
                stream.writeByte(1);
                stream.writeUTF("sorter");
                stream.writeInt(1);
                stream.writeByte(0);
                stream.writeInt(0);
                stream.writeByte(5);
                stream.writeByte(item == 6 ? 4 : 0);
                stream.writeShort(item == 6 ? 3 : item);
                stream.writeByte(0);
            }));
        }
        for(String labels : new String[]{"[a,b c,\"d\"]", "[", "{a:1}", "", "[1,2.5,true]", "word", "[[a]]", "null"}){
            all.add(stream("msch", 1, stream -> {
                head(stream, 3, 3, "labels", labels);
                stream.writeByte(0);
                stream.writeInt(0);
            }));
        }
        Body empty = stream -> {
            head(stream, 3, 3);
            stream.writeByte(0);
            stream.writeInt(0);
        };
        all.add(stream("msch", 2, empty));
        all.add(stream("msch", 255, empty));
        all.add(stream("mscx", 1, empty));
        all.add(stream("", 1, empty));
        all.add(new byte[0]);
        for(int[] size : new int[][]{{128, 128}, {129, 1}, {1, 129}, {-1, -1}}){
            all.add(stream("msch", 1, stream -> {
                head(stream, size[0], size[1]);
                stream.writeByte(0);
                stream.writeInt(0);
            }));
        }
        for(int total : new int[]{128 * 128, 128 * 128 + 1, 1, -1}){
            all.add(stream("msch", 1, stream -> {
                head(stream, 3, 3);
                stream.writeByte(1);
                stream.writeUTF("air");
                stream.writeInt(total);
                if(total > 1) for(int i = 0; i < 128 * 128; i++) stream.write(new byte[]{0, 0, 0, 0, 0, 0, 0});
            }));
        }
        // A building, which is looked up as it is read: there is none.
        all.add(stream("msch", 1, stream -> {
            head(stream, 3, 3);
            stream.writeByte(1);
            stream.writeUTF("router");
            stream.writeInt(1);
            stream.writeByte(0);
            stream.writeInt(0);
            stream.writeByte(12);
            stream.writeInt(0);
            stream.writeByte(0);
        }));
        // More blocks than a signed byte counts, and more tags.
        all.add(stream("msch", 1, stream -> {
            String[] tags = new String[400];
            for(int i = 0; i < tags.length; i++) tags[i] = "t" + i;
            head(stream, 3, 3, tags);
            stream.writeByte(130);
            for(int i = 0; i < 130; i++) stream.writeUTF("router");
            stream.writeInt(2);
            stream.write(new byte[]{127, 0, 0, 0, 0, 0, 0});
            stream.write(new byte[]{(byte)128, 0, 0, 0, 0, 0, 0});
        }));

        List<String> out = new ArrayList<>();
        for(byte[] bytes : all){
            String result;
            try{
                result = schematic(Schematics.read(new ByteArrayInputStream(bytes)));
            }catch(Exception e){
                result = text(e.getClass().getSimpleName() + (e.getMessage() == null ? "" : ": " + e.getMessage()));
            }
            Fi file = Fi.tempFile("schematic");
            file.writeBytes(bytes);
            out.add(row(base64(bytes), Schematics.isSchematic(file), result));
            file.delete();
        }
        return rows(out);
    }

    // ---- worlds ----

    static final int size = 40;

    static void world(){
        Groups.clear();
        Vars.state.teams = new Teams();
        // As in a map's making, so that no tile tells the indexer of itself.
        Vars.world.setGenerating(true);
        Vars.world.resize(size, size);
        for(int i = 0; i < size * size; i++) Vars.world.tiles.seti(i, new Tile(i % size, i / size, Blocks.stone, Blocks.air, Blocks.air));
    }

    static boolean free(Block block, int x, int y){
        Tile tile = Vars.world.tile(x, y);
        boolean[] free = {true};
        int count = tile.getLinkedTilesAs(block, new Seq<>()).size;
        for(Tile other : tile.getLinkedTilesAs(block, new Seq<>())) if(other.block() != Blocks.air) free[0] = false;
        return free[0] && count == block.size * block.size;
    }

    /** Puts buildings, walls and boulders in the world, and says which. */
    static String fill(int count){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(int i = 0; i < count; i++){
            int x = rand.random(0, size - 1), y = rand.random(0, size - 1), rotation = rand.random(0, 3);
            double kind = rand.random(0f, 1f);
            Block b = kind < 0.05 ? Blocks.coreShard : kind < 0.12 ? Blocks.stoneWall : kind < 0.2 ? Blocks.boulder : block(pool[rand.random(pool.length - 1)]);
            if(!free(b, x, y)) continue;
            Object config = someConfig(b, false);
            boolean visible = !rand.chance(0.1), building = b.hasBuilding() && kind > 0.85, down = rand.chance(0.5);
            Tile tile = Vars.world.tile(x, y);
            if(building){
                tile.setBlock(ConstructBlock.get(b.size), Team.sharded, rotation);
                var cons = (ConstructBlock.ConstructBuild)tile.build;
                if(down) cons.setDeconstruct(b);
                else cons.setConstruct(Blocks.air, b);
                cons.lastConfig = config;
            }else{
                tile.setBlock(b, Team.sharded, rotation);
                if(tile.build != null) tile.build.configureAny(config);
            }
            if(tile.build != null) tile.build.wasVisible = visible;
            out.add(row(text(b.name), x, y, rotation, config(config), visible, building ? down ? 2 : 1 : 0));
        }
        return out.toString();
    }

    static String created(){
        List<String> out = new ArrayList<>();
        for(int n = 0; n < 30; n++){
            world();
            String fill = fill(n == 0 ? 0 : rand.random(5, 160));
            List<String> taken = new ArrayList<>();
            for(int i = 0; i < 4; i++){
                if(i == 3) Vars.maxSchematicSize = 12;
                int x = rand.random(-3, size + 2), y = rand.random(-3, size + 2);
                int x2 = i == 0 ? x : rand.random(-3, size + 2), y2 = i == 0 ? y : rand.random(-3, size + 2);
                taken.add(row(x, y, x2, y2, Vars.maxSchematicSize, schematic(Vars.schematics.create(x, y, x2, y2))));
                Vars.maxSchematicSize = 64;
            }
            out.add(row(fill, "[" + String.join(", ", taken) + "]"));
        }
        return rows(out);
    }

    static String placed(Seq<Schematic> made){
        List<String> out = new ArrayList<>();
        for(int n = 0; n < 60; n++){
            world();
            String fill = fill(rand.random(0, 60));
            int i = rand.random(made.size - 1), x = rand.random(0, size), y = rand.random(0, size), way = n % 4;
            Schematic s = made.get(i);
            // Any config, as a file may hold, isn't one every block takes.
            Team team = rand.chance(0.5) ? Team.sharded : Team.crux;
            String error = "null";
            try{
                if(way == 0) Schematics.place(s, x, y, team);
                else if(way == 1) Schematics.place(s, x, y, team, false);
                else if(way == 2) Schematics.placeLoadout(s, x, y, team);
                else Schematics.placeLoadout(s, x, y, team, false);
            }catch(IllegalArgumentException e){
                error = text(e.getMessage());
            }
            StringJoiner tiles = new StringJoiner(", ", "[", "]");
            for(Tile tile : Vars.world.tiles){
                if(tile.block() == Blocks.air || (tile.build != null && tile.build.tile != tile)) continue;
                tiles.add(row(text(tile.block().name), tile.x, tile.y, tile.build == null ? -1 : tile.build.rotation, tile.team().id, tile.build == null ? "null" : config(tile.build.config())));
            }
            out.add(row(fill, i, x, y, way, team.id, error, tiles, Vars.state.teams.cores(team).size));
        }
        Groups.clear();
        return rows(out);
    }

    // ---- files ----

    static String listed(){
        List<String> names = new ArrayList<>(), files = new ArrayList<>(), cores = new ArrayList<>();
        for(Schematic s : Vars.schematics.all()){
            names.add(text(s.name()));
            files.add(text((s.file == null ? "null" : s.file.name()) + " " + s.name() + " " + s.width + "x" + s.height + " " + s.tiles.size));
        }
        for(Block core : new Block[]{Blocks.coreShard, Blocks.coreFoundation, Blocks.coreNucleus, Blocks.coreBastion}){
            for(Schematic s : Vars.schematics.getLoadouts((CoreBlock)core)){
                cores.add(text(core.name + " " + (s.file == null ? "null" : s.file.name()) + " " + (s == Vars.schematics.getDefaultLoadout((CoreBlock)core)) + " " + Vars.schematics.isDefaultLoadout(s)));
            }
        }
        Collections.sort(files);
        Collections.sort(cores);
        StringJoiner disk = new StringJoiner(", ", "[", "]");
        List<String> found = new ArrayList<>();
        for(Fi file : Vars.schematicDirectory.list()) found.add(text(file.name()));
        Collections.sort(found);
        for(String name : found) disk.add(name);
        return row(names, files, cores, disk);
    }

    /** Each step of a list of schematics' life, and how it stands after each. */
    static String files() throws Exception{
        Vars.schematicDirectory.mkdirs();
        String[] unlocked = {"conveyor", "junction", "router", "sorter", "core-foundation", "duo", "mender", "power-node"};
        for(String name : unlocked) block(name).quietUnlock();
        String[] names = {"plain", "a/b:c", "", "plain", "B", "x*y\\", "con", "a  b."};
        List<String> steps = new ArrayList<>();
        Vars.schematics.load();
        steps.add(row("\"load\"", listed()));
        for(int n = 0; n < 60; n++){
            Seq<Schematic> all = Vars.schematics.all();
            Seq<Schematic> sorted = all.select(s -> s.file != null).sort(Comparator.comparing((Schematic s) -> s.file.name()));
            double way = rand.random(0f, 1f);
            if(n % 20 != 19 && (way < 0.45 || sorted.isEmpty())){
                Schematic s = loadout();
                if(rand.chance(0.9)) s.tags.put("name", names[rand.random(names.length - 1)]);
                String before = schematic(s);
                Vars.schematics.add(s);
                steps.add(row("\"add\"", before, listed()));
            }else if(n % 20 != 19 && way < 0.6){
                Schematic s = sorted.random(rand);
                String file = s.file.name();
                Vars.schematics.remove(s);
                steps.add(row("\"remove\"", text(file), listed()));
            }else if(n % 20 != 19 && way < 0.75){
                Schematic s = sorted.random(rand), other = loadout();
                String before = schematic(other);
                other.tags.put("extra", "1");
                Vars.schematics.overwrite(s, other);
                steps.add(row("\"overwrite\"", text(s.file.name()), before, schematic(other), listed()));
            }else if(n % 20 != 19 && way < 0.9){
                Schematic s = sorted.random(rand);
                String name = names[rand.random(names.length - 1)] + n;
                s.tags.put("name", name);
                s.save();
                steps.add(row("\"save\"", text(s.file.name()), text(name), listed()));
            }else if(n % 20 != 19){
                Schematic s = sorted.random(rand);
                s.addSteamID("77");
                steps.add(row("\"steam\"", text(s.file.name()), text(s.steamTitle() + s.steamDescription() + s.steamTag() + s.extraTags().size), listed()));
            }else{
                // A file that isn't a schematic, one that is and has no name, and one in a folder of its own.
                Vars.schematicDirectory.child("bad.msch").writeString("nonsense");
                Vars.schematicDirectory.child("other.txt").writeString("nonsense");
                Vars.schematicDirectory.child("4242").child("inner.MSCH").writeBytes(Base64Coder.decode("bXNjaAF4nGNgYWBhZmDJS8xNZWBNSk3MK2bgTkktTi7KLCjJzM9jYGBgy0lMSs0pZmCKjmVk4E/OL0rVTcsvzUtJhMozghCQAACx6RHB"));
                Vars.schematicDirectory.child("4243").child("inner.msch").writeBytes(Base64Coder.decode("bXNjaAF4nGNgYWBhZmDJS8xNZWBNSk3MK2bgTkktTi7KLCjJzM9jYGBgy0lMSs0pZmCKjmVk4E/OL0rVTcsvzUtJhMozghCQAACx6RHB"));
                Vars.schematics.loadSync();
                steps.add(row("\"files\"", listed()));
            }
        }
        Vars.schematics.loadSync();
        steps.add(row("\"load\"", listed()));
        StringJoiner join = new StringJoiner(", ", "[", "]");
        for(String name : unlocked) join.add(text(name));
        String out = row(join, rows(steps));
        Vars.schematics = new Schematics();
        return out;
    }

    /** One that may be a core's loadout: small enough or not, with no core, one or two, and blocks unlocked or not. */
    static Schematic loadout(){
        Seq<Stile> tiles = new Seq<>();
        int width = rand.random(8, 16), height = rand.random(8, 16);
        Block core = rand.chance(0.7) ? Blocks.coreShard : Blocks.coreFoundation;
        for(int i = rand.chance(0.15) ? 0 : rand.chance(0.15) ? 2 : 1; i > 0; i--) tiles.add(new Stile(core, 4, 4, null, (byte)0));
        String[] use = {"conveyor", "junction", "router", "sorter", "duo", "mender"};
        for(int i = rand.random(0, 4); i > 0; i--) tiles.add(new Stile(block(use[rand.random(use.length - 1)]), rand.random(0, 7), 0, null, (byte)0));
        if(rand.chance(0.15)) tiles.add(new Stile(Blocks.thoriumReactor, 1, 1, null, (byte)0));
        if(rand.chance(0.15)) tiles.add(new Stile(Blocks.itemSource, 1, 1, null, (byte)0));
        return new Schematic(tiles, new StringMap(), width, height);
    }
}
