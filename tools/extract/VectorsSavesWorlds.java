// Rodustry: original file (GPL-3.0).
// What the saves lane (docs/lanes/saves.md) proves of worlds beyond a save's file, written to
// RODUSTRY_OUT/vectors/save-worlds.json:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsSavesWorlds.java tools/extract/VectorsSaves.java
//
// "worlds": NetworkIO.writeWorld and loadWorld on the worlds VectorsSaves.scene makes from a seed. Each row:
//   "sent": what a server sends a player: [the data patches, the rules, the rest], each as its size and SHA-256, and the
//     rules with their sets of content sorted, as Java's order is of identity hashes
//   "loaded": what a save of the loaded world has, as VectorsSaves.written gives it, once it is no sector's (a sector
//     writes its info into the settings as it is saved)
//   "player": the player who loaded it, and the unit it has
//   "used": how many of the ids up to 2000 the client knows for used
//   "again": "sent" of the loaded world, by that player
// "edits": what MapEditor makes of a map's file, or of its picture, in a game that isn't headless: [what is edited, the size,
//   the tags, what the renderer is told, the player, the camera and the unit the player controls, the map createMap makes,
//   and "written" of the world]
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
        inGame(() -> save(dir, "worlds", "{\n\"worlds\": " + worlds().trim() + ",\n\"edits\": " + edits().trim() + ",\n\"cut\": " + cut().trim() + "\n}\n"));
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
        // a sector's world has the campaign's research with it
        if(seed % 5 == 1) Vars.state.rules.sector = Planets.serpulo.sectors.get(15);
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
        NetworkIO.loadWorld(new ByteArrayInputStream(world));
    }

    static String worlds() throws Exception{
        List<String> rows = new ArrayList<>();
        for(int seed = 0; seed < 24; seed++){
            byte[] world = sent(player(seed));
            StringJoiner row = new StringJoiner(", ", "{", "}");
            row.add("\"sent\": " + parts(world));
            load(seed, world);
            mindustry.type.Sector sector = Vars.state.rules.sector;
            Vars.state.rules.sector = null;
            row.add("\"loaded\": " + written());
            Vars.state.rules.sector = sector;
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
