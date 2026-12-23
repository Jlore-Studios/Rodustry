// Rodustry: original file (GPL-3.0).
// What the saves lane (docs/lanes/saves.md) proves of worlds beyond a save's file, written to
// RODUSTRY_OUT/vectors/save-worlds.json:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsSavesWorlds.java tools/extract/VectorsSaves.java
//
// "worlds": NetworkIO.writeWorld and loadWorld on the worlds VectorsSaves.scene makes from a seed. Each row:
//   "sent": what a server sends a player: [the data patches, the rules, the rest], each as its size and SHA-256, and the
//     rules with their sets of content sorted, as Java's order is of identity hashes
//   "loaded": what a save of the loaded world has, as VectorsSaves.written gives it
//   "player": the player who loaded it, and the unit it has
//   "rest": how many tasks from before the load ran after it, what the two custom chunks read, of which one isn't sent, and
//     what is left of the player's past
//   "used": how many of the ids up to 2000 the client knows for used
//   "again": "sent" of the loaded world, by that player
// "edits": what MapEditor makes of a map's file, or of its picture, in a game that isn't headless: [what is edited, the size,
//   the tags, what the renderer is told, the player, the camera and the unit the player controls, the map createMap makes,
//   and "written" of the world]
// "servers": what a server says of itself: {the game's state: "headless", its name, "desc", "map", "total" and "port" (null
//   where the settings have none), "wave", "build", "type", "mode" (applied to new rules), "limit", "modeName", and
//   "players" in the game}, "bytes" up to the buffer's position, and "host", what a client reads of it: each of Host's fields
// "answers": [an answer that is damaged, in hex, what a client reads of it or throws]
// "cut": [seed, how many bytes of the world there are, what loading them throws]
package rodustry;

import arc.*;
import arc.files.*;
import arc.graphics.*;
import arc.math.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.editor.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.io.*;
import mindustry.logic.*;
import mindustry.maps.Map;
import mindustry.net.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

import static rodustry.VectorsSaves.*;

public class VectorsSavesWorlds{

    @Test
    public void write() throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        inGame(() -> {
            // as the game gives its settings, which know blocks then
            Core.settings.setJson(JsonIO.json);
            Vars.assetCacheDirectory = new Fi(java.nio.file.Files.createTempDirectory("rodustry-worlds").toFile());
            Vars.assetCache = new mindustry.mod.DataAssetCache();
            save(dir, "worlds", "{\n\"worlds\": " + worlds().trim() + ",\n\"edits\": " + edits().trim() + ",\n\"cut\": " + cut().trim() + ",\n\"servers\": " + servers().trim() + ",\n\"answers\": " + answers().trim() + "\n}\n");
        });
    }

    static byte[] sent(Player player){
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        NetworkIO.writeWorld(player, bytes);
        return bytes.toByteArray();
    }

    static String parts(byte[] world) throws Exception{
        ByteArrayOutputStream patches = new ByteArrayOutputStream();
        SaveIO.getSaveWriter().writeDataPatches(new DataOutputStream(patches), false);
        DataInputStream in = new DataInputStream(new ByteArrayInputStream(world));
        byte[] first = new byte[patches.size()];
        in.readFully(first);
        String rules = ordered(in.readUTF());
        byte[] rest = new byte[in.available()];
        in.readFully(rest);
        return "[" + digest(first) + ", " + digest(rules.getBytes(StandardCharsets.UTF_8)) + ", " + digest(rest) + "]";
    }

    /** A scene, with a player in it for whom the world is written. */
    static Player player(int seed) throws Exception{
        scene(seed);
        // a sector's world has the campaign's research with it, and only that
        if(seed % 5 == 1){
            Vars.state.rules.sector = Planets.serpulo.sectors.get(15);
            Vars.state.rules.researched.add(Blocks.stone);
        }
        // an asset that is kept by its hash is sent as that
        if(seed % 6 == 2){
            mindustry.mod.data.BundleAsset bundle = new mindustry.mod.data.BundleAsset();
            bundle.setPath("bundle.properties");
            bundle.updateData(("world = " + seed + "\n").getBytes(StandardCharsets.UTF_8));
            Vars.state.data.getAllAssets().add(bundle);
        }
        GlobalVars.rand.setState(seed * 1234567890123L, ~seed);
        Player player = Player.create();
        player.name = "Player \u00e9 " + seed;
        player.color.set(seed / 31f, 0.5f, 0.25f, 1f);
        player.admin = seed % 3 == 0;
        player.team(Team.all[1 + seed % 4]);
        player.mouseX = seed * 1.7f;
        player.shooting = seed % 2 == 1;
        player.add();
        if(seed % 4 < 2) player.unit(Groups.unit.index(seed % Groups.unit.size()));
        return player;
    }

    static void load(int seed, byte[] world) throws Exception{
        begin(seed);
        Vars.netClient = new NetClient();
        Vars.player = Player.create();
        Vars.player.textFadeTime = 1f;
        Vars.player.lastPreviewPlanGroup = 5;
        NetworkIO.loadWorld(new ByteArrayInputStream(world));
    }

    static int ran, sentChunk, localChunk;

    static SaveFileReader.CustomChunk chunk(boolean net){
        return new SaveFileReader.CustomChunk(){
            @Override
            public void write(DataOutput stream) throws IOException{
                stream.writeInt(net ? Vars.state.wave : -1);
            }

            @Override
            public void read(DataInput stream) throws IOException{
                if(net) sentChunk = stream.readInt();
                else localChunk = stream.readInt();
            }

            @Override
            public boolean writeNet(){
                return net;
            }
        };
    }

    static String worlds() throws Exception{
        java.lang.reflect.Field chunks = SaveVersion.class.getDeclaredField("customChunks");
        chunks.setAccessible(true);
        SaveVersion.addCustomChunk("rodustry-sent", chunk(true));
        SaveVersion.addCustomChunk("rodustry-local", chunk(false));
        try{
            return loaded();
        }finally{
            ((arc.struct.OrderedMap<?, ?>)chunks.get(null)).clear();
        }
    }

    static String loaded() throws Exception{
        List<String> rows = new ArrayList<>();
        for(int seed = 0; seed < 24; seed++){
            byte[] world = sent(player(seed));
            StringJoiner row = new StringJoiner(", ", "{", "}");
            row.add("\"sent\": " + parts(world));
            ran = sentChunk = localChunk = 0;
            arc.util.Time.run(0f, () -> ran++);
            load(seed, world);
            arc.util.Time.update();
            row.add("\"rest\": " + quote(ran + " " + sentChunk + " " + localChunk + " " + Float.floatToIntBits(Vars.player.textFadeTime) + " " + Vars.player.lastPreviewPlanGroup));
            row.add("\"loaded\": " + written());
            Player p = Vars.player;
            row.add("\"player\": " + quote(p.id + " " + p.name + " " + p.color + " " + p.admin + " " + p.team().id + " " + p.shooting + " " + Float.floatToIntBits(p.mouseX) + " " + (p.unit() == null ? "none" : p.unit().id + " " + p.unit().type) + " " + p.isAdded()));
            int used = 0;
            for(int i = 0; i < 2000; i++) if(Vars.netClient.isEntityUsed(i)) used++;
            row.add("\"used\": " + used);
            row.add("\"again\": " + parts(sent(p)));
            rows.add(row.toString());
            Vars.netClient = null;
            Vars.player = null;
        }
        return rows(rows);
    }

    static String cut() throws Exception{
        List<String> rows = new ArrayList<>();
        Rand r = new Rand(41);
        for(int i = 0; i < 40; i++){
            int seed = i % 24;
            byte[] world = sent(player(seed));
            int length = i % 2 == 0 ? r.random(0, 3000) : r.random(0, world.length - 1);
            String thrown;
            try{
                load(seed, Arrays.copyOf(world, Math.min(length, world.length)));
                thrown = "null";
            }catch(Throwable t){
                thrown = quote(causes(t));
            }
            rows.add("[" + seed + ", " + Math.min(length, world.length) + ", " + thrown + "]");
            Vars.netClient = null;
            Vars.player = null;
        }
        return rows(rows);
    }

    static final String[] WORDS = {"", "Server", "a", "\u00e9t\u00e9 [accent]caf\u00e9[]", "\u6d4b\u8bd5\u670d\u52a1\u5668", "\ud83d\ude00!", "off", "0123456789"};
    static final List<byte[]> answered = new ArrayList<>();

    static String words(Rand r){
        StringBuilder out = new StringBuilder();
        for(int i = r.random(0, 3) == 0 ? 14 : r.random(0, 3); i >= 0; i--) out.append(WORDS[r.random(WORDS.length - 1)]);
        return out.toString();
    }

    static String host(Host h){
        return "[" + h.ping + ", " + quote(h.name) + ", " + quote(h.address) + ", " + h.port + ", " + quote(h.mapname) + ", " + h.wave + ", " + h.players + ", " + h.version + ", " + quote(h.versionType) + ", "
            + quote(h.mode.name()) + ", " + h.playerLimit + ", " + quote(h.description) + ", " + (h.modeName == null ? "null" : quote(h.modeName)) + "]";
    }

    static String read(byte[] bytes){
        try{
            return host(NetworkIO.readServerData(bytes.length, "10.0.0.1", java.nio.ByteBuffer.wrap(bytes)));
        }catch(Throwable t){
            return quote(causes(t));
        }
    }

    static String servers() throws Exception{
        List<String> rows = new ArrayList<>();
        Rand r = new Rand(43);
        boolean headless = Vars.headless;
        int build = Version.build;
        String type = Version.type;
        for(int i = 0; i < 40; i++){
            begin(i);
            Groups.clear();
            Vars.netServer = bare(NetServer.class);
            setFinal(Vars.netServer, NetServer.class, "admins", new Administration());
            String name = words(r), desc = i % 4 == 1 ? "off" : words(r), map = words(r), mode = i % 2 == 0 ? null : words(r);
            Integer total = r.chance(0.5) ? r.random(-3, 70000) : null, port = r.chance(0.5) ? r.random(0, 70000) : null;
            int players = r.random(0, 3), limit = r.random(0, 100000), wave = r.random(0, 100000);
            Version.build = i % 5 == 0 ? -1 : r.random(0, 200);
            Version.type = i % 7 == 0 ? words(r) + "official official official official" : "official";
            Gamemode rules = Gamemode.all[i % 5];
            Vars.state.rules = new Rules();
            rules.apply(Vars.state.rules);
            Vars.state.rules.modeName = mode;
            Vars.state.map = new Map(arc.struct.StringMap.of("name", map));
            Vars.state.wave = wave;
            Administration.Config.serverName.set(name);
            Administration.Config.desc.set(desc);
            Vars.netServer.admins.setPlayerLimit(limit);
            if(total == null) Core.settings.remove("totalPlayers");
            else Core.settings.put("totalPlayers", total);
            if(port == null) Core.settings.remove("port");
            else Core.settings.put("port", port);
            for(int p = 0; p < players; p++){
                Player player = Player.create();
                player.name = p + name;
                player.add();
                Vars.player = player;
            }
            if(players == 0) (Vars.player = Player.create()).name = name;
            String shown = Vars.player.name;
            Vars.headless = i % 3 != 0;
            java.nio.ByteBuffer buffer = NetworkIO.writeServerData();
            boolean silent = Vars.headless;
            Vars.headless = true;
            byte[] bytes = Arrays.copyOf(buffer.array(), buffer.position());
            answered.add(bytes);
            rows.add("{\"headless\": " + silent + ", \"name\": " + quote(name) + ", \"desc\": " + quote(desc) + ", \"map\": " + quote(map) + ", \"total\": " + total + ", \"port\": " + port
                + ", \"wave\": " + wave + ", \"build\": " + Version.build + ", \"type\": " + quote(Version.type) + ", \"mode\": " + quote(rules.name()) + ", \"limit\": " + limit
                + ", \"modeName\": " + (mode == null ? "null" : quote(mode)) + ", \"players\": " + players + ", \"player\": " + quote(shown) + ", \"capacity\": " + buffer.capacity()
                + ",\n\"bytes\": \"" + hex(bytes) + "\", \"host\": " + read(bytes) + "}");
            Groups.clear();
            Vars.netServer = null;
            Vars.player = null;
        }
        Vars.headless = headless;
        Version.build = build;
        Version.type = type;
        return rows(rows);
    }

    static String answers(){
        List<String> rows = new ArrayList<>();
        Rand r = new Rand(44);
        for(int i = 0; i < 160; i++){
            byte[] bytes = answered.get(i % answered.size()).clone();
            if(i % 4 == 0) bytes = Arrays.copyOf(bytes, r.random(0, bytes.length));
            else for(int k = r.random(0, 3); k >= 0; k--) bytes[r.random(0, bytes.length - 1)] = (byte)r.random(0, 255);
            // the game mode, after the strings before it
            if(i % 4 == 1){
                bytes = answered.get(i % answered.size()).clone();
                int at = (bytes[0] & 0xff) + 1;
                at += (bytes[at] & 0xff) + 1 + 12;
                at += (bytes[at] & 0xff) + 1;
                bytes[at] = (byte)r.random(-6, 8);
                if(i % 8 == 1) bytes[bytes.length - 1] = bytes[bytes.length - 2] = 0;
            }
            rows.add("[\"" + hex(bytes) + "\", " + read(bytes) + "]");
        }
        return rows(rows);
    }

    @SuppressWarnings("unchecked")
    static <T> T bare(Class<T> type) throws Exception{
        java.lang.reflect.Field f = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        f.setAccessible(true);
        return (T)((sun.misc.Unsafe)f.get(null)).allocateInstance(type);
    }

    // How often the renderer is told of a tile of the floor, of a shadow and of the minimap.
    static int floors, shadows, minimaps;

    static class Floor extends mindustry.graphics.FloorRenderer{
        @Override public void recacheTile(int x, int y){ floors++; }
    }

    static class Small extends mindustry.graphics.MinimapRenderer{
        @Override public void update(mindustry.world.Tile tile){ minimaps++; }
    }

    static class Quiet extends mindustry.audio.SoundControl{
        @Override public void addAmbientSource(mindustry.audio.AmbientSource source){}
    }

    static class Drawing extends mindustry.graphics.BlockRenderer{
        @Override public void updateShadowTile(mindustry.world.Tile tile){ shadows++; }
    }

    static void setFinal(Object of, Class<?> type, String name, Object value) throws Exception{
        java.lang.reflect.Field f = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        f.setAccessible(true);
        var unsafe = (sun.misc.Unsafe)f.get(null);
        unsafe.putObject(of, unsafe.objectFieldOffset(type.getDeclaredField(name)), value);
    }

    static final String[] EDITED = {"core/assets/maps/default/maze.msav", "core/assets/maps/default/triad.msav", "tests/src/test/resources/77.msav", "core/assets/maps/default/glacier.msav"};

    static String edits() throws Exception{
        List<String> rows = new ArrayList<>();
        Fi folder = new Fi(java.nio.file.Files.createTempDirectory("rodustry-edits").toFile());
        Core.camera = new arc.graphics.Camera();
        Vars.control = bare(Control.class);
        Vars.control.input = bare(mindustry.input.DesktopInput.class);
        Vars.control.sound = bare(Quiet.class);
        Vars.netClient = new NetClient();
        Drawing drawing = bare(Drawing.class);
        setFinal(drawing, mindustry.graphics.BlockRenderer.class, "floor", bare(Floor.class));
        Vars.renderer = bare(Renderer.class);
        setFinal(Vars.renderer, Renderer.class, "blocks", drawing);
        setFinal(Vars.renderer, Renderer.class, "minimap", bare(Small.class));
        try{
        for(int i = 0; i < EDITED.length; i++){
            StringBuilder told = new StringBuilder();
            MapEditor editor = Vars.editor = new MapEditor();
            editor.renderer = new EditorRenderer(){
                @Override public void resize(int width, int height){ told.append(width).append("x").append(height).append(" ").append(editor.isLoading()).append(" "); }
            };
            begin(i);
            floors = shadows = minimaps = 0;
            Vars.player = Player.create();
            Vars.control.input.controlGroups = new arc.struct.IntSeq[10];
            Vars.control.input.controlledType = UnitTypes.dagger;
            Vars.logic.reset();
            // a map of the workshop's is in a folder named for it, in the game's
            Vars.steam = i != 1;
            Fi file = folder.child(i == 0 ? "1127400/98765/map.msav" : i == 1 ? "1127400/4/map.msav" : "c/d/map.msav");
            new Fi("../../" + EDITED[i]).copyTo(file);
            Map map = MapIO.createMap(file, false);
            Vars.headless = false;
            editor.brushSize = 9;
            editor.drawBlock = Blocks.duo;
            try{
                editor.beginEdit(map);
            }finally{
                Vars.headless = true;
            }
            rows.add(edited(editor, EDITED[i], told));
            told.setLength(0);
            Pixmap picture = MapIO.writeImage(Vars.world.tiles);
            // colors that are no block's
            picture.set(1, 1, 0x12345678);
            Vars.headless = i % 2 == 0;
            try{
                editor.beginEdit(picture);
            }finally{
                Vars.headless = true;
            }
            rows.add(edited(editor, "its picture", told));
        }
        }finally{
            folder.deleteDirectory();
        }
        Vars.steam = false;
        Vars.renderer = null;
        Vars.control = null;
        Vars.player = null;
        Vars.netClient = null;
        return rows(rows);
    }

    static String edited(MapEditor editor, String name, StringBuilder told) throws Exception{
        List<String> tags = new ArrayList<>();
        for(var e : editor.tags) tags.add(e.key + "=" + ordered(e.value));
        Collections.sort(tags);
        Map map = editor.createMap(new Fi("new.msav"));
        String made = map.file.path() + " " + map.width + " " + map.height + " " + map.custom + " " + map.tags.equals(editor.tags) + " " + (map.tags == editor.tags) + " " + map.version;
        boolean all = true;
        for(var tile : Vars.world.tiles) all &= tile instanceof EditorTile;
        return "[" + quote(name) + ", " + quote(editor.width() + "x" + editor.height() + " " + editor.brushSize + " " + editor.drawBlock + " " + editor.isLoading() + " " + all) + ", " + quote(sha(String.join("\n", tags).getBytes(StandardCharsets.UTF_8))) + ", " + quote(editor.tags.get("steamid", "none"))
            + ", " + quote(told + "" + floors + " " + shadows + " " + minimaps) + ", " + quote(Vars.player.x + " " + Vars.player.y + " " + Vars.player.team().id + " " + Core.camera.position + " " + Vars.control.input.controlledType) + ", " + quote(made) + ", " + written() + "]";
    }
}
