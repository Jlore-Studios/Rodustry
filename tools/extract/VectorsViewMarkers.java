// Rodustry: original file (GPL-3.0).
// The view lane's test vectors for markers that show a building's picture (docs/LANES.md): MapObjectives' TextureMarker
// and QuadMarker with a logic display's buffer or a canvas's texture, written to RODUSTRY_OUT/vectors/markerpictures.json
// for tests/core/game/MarkerPictures.spec.luau. And what CommandModeObjective makes of the units a player has selected.
//
// A scene is a list of steps, and what differs after each: which texture each marker shows, its region, the vertices of
// a quad, and how each building is: whether it is there, has its picture, and has something left to draw into it. The
// draws of a marker are written as VectorsSystems.Screen does, with a buffer's name by the display it is of.
package rodustry;

import arc.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.math.*;
import arc.math.geom.*;
import arc.struct.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.entities.units.*;
import mindustry.game.*;
import mindustry.game.MapObjectives.*;
import mindustry.gen.*;
import mindustry.input.*;
import mindustry.logic.*;
import mindustry.type.*;
import mindustry.world.blocks.logic.*;
import mindustry.world.blocks.logic.CanvasBlock.*;
import mindustry.world.blocks.logic.LogicDisplay.*;
import org.junit.jupiter.api.*;

import java.nio.file.Paths;
import java.util.*;

import static rodustry.VectorsView.*;

public class VectorsViewMarkers{
    static final Rand rand = new Rand(61);
    /** Where a building can be, and which. The last two are one display of two tiles. */
    static final String[] names = {"logic-display", "canvas", "router", "tile-logic-display", "tile-logic-display"};
    static final int[][] spots = {{5, 5}, {10, 5}, {15, 5}, {20, 5}, {21, 5}};
    static final String[] textures = {"wide", "nothing", "asset"};

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        VectorsView.setup();
        withContent(() -> save(dir, "markerpictures", "{\"scenes\": " + scenes() + ",\n\"commands\": " + commands() + "}\n"));
    }

    static String scenes() throws Exception{
        Gl.reset();
        Core.gl = Core.gl20 = VectorsSystems.displayGl();
        Core.graphics = new arc.mock.MockGraphics();
        for(String name : new String[]{"tile-logic-display-back", "logic-display", "canvas"}) Core.atlas.addRegion(name, new VectorsView.Tex(name, 32, 32), 0, 0, 32, 32);
        for(int i = 0; i < 47; i++) Core.atlas.addRegion("tile-logic-display-" + i, new VectorsView.Tex("tile-logic-display-" + i, 32, 32), 0, 0, 32, 32);
        for(String name : names) Vars.content.block(name).load();
        TextureRegion icon = Items.lead.fullIcon;
        Items.lead.fullIcon = Core.atlas.find("half");
        Texture asset = new VectorsView.Tex("asset", 20, 10);
        Core.assets = new arc.assets.AssetManager(name -> null){
            @Override
            public synchronized boolean isLoaded(String fileName, Class type){
                return fileName.equals("asset");
            }

            @Override
            @SuppressWarnings("unchecked")
            public synchronized <T> T get(String fileName, Class<T> type){
                return (T)asset;
            }
        };
        Vars.player = null;
        Vars.renderer.drawDisplays = true;
        Vars.headless = false;
        StringJoiner all = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 60; i++) all.add(scene());
        new VectorsSystems.Site(""); // Disposes of the last scene's pictures while there is a Gl.
        Vars.headless = true;
        Items.lead.fullIcon = icon;
        return all.toString();
    }

    static Building at(int i){
        return Vars.world.build(spots[i][0], spots[i][1]);
    }

    /** A canvas has no update, so the game never adds one, and a marker shows none. Some are added here all the same. */
    static String place(VectorsSystems.Site site, int i){
        // A client has the renderer cache a building's picture, and there is none here.
        Vars.headless = true;
        site.place(names[i], spots[i][0], spots[i][1]);
        Vars.headless = false;
        for(int n = 3; n < 5; n++) if(at(n) != null) VectorsSystems.orderProximity(at(n));
        boolean add = i == 1 && rand.chance(0.6);
        if(add) at(i).add();
        return "[\"place\", " + i + ", " + add + "]";
    }

    static Object texture(int which){
        return which < names.length ? at(which) : which - names.length < textures.length ? textures[which - names.length] : Items.lead;
    }

    static String nameOf(Texture texture){
        if(texture == null || texture instanceof VectorsView.Tex) return "\"" + texture + "\"";
        for(int i = 0; i < names.length; i++) if(pictures[i] == texture) return "\"picture " + i + "\"";
        return "\"former\"";
    }

    /** The picture that each building has or had. */
    static final Texture[] pictures = new Texture[names.length];

    static void note(){
        for(int i = 0; i < names.length; i++){
            Building b = at(i);
            if(b instanceof LogicDisplayBuild d && d.buffer != null) pictures[i] = d.buffer.getTexture();
            if(b instanceof CanvasBuild c && c.texture != null) pictures[i] = c.texture;
        }
    }

    static String scene() throws Exception{
        Groups.clear();
        Events.fire(new EventType.ResetEvent());
        VectorsSystems.Site site = new VectorsSystems.Site("");
        VectorsSystems.shown.clear();
        Arrays.fill(pictures, null);
        SpriteBatch batch = new SpriteBatch(0){
            @Override
            protected void discard(){
            }

            @Override
            protected void drawSuper(Texture texture, float[] vertices, int offset, int count){
                drawn(texture, vertices, offset);
            }

            @Override
            protected void drawSuper(TextureRegion region, float x, float y, float originX, float originY, float width, float height, float rotation){
                float[] corners = new float[24];
                constructVertices(corners, 0, region, x, y, originX, originY, width, height, rotation);
                drawn(region.texture, corners, 0);
            }

            void drawn(Texture texture, float[] v, int offset){
                if(!marking) return;
                note();
                StringJoiner s = new StringJoiner(", ", "[", "]").add(nameOf(texture)).add(f(z));
                for(int i = 0; i < 24; i++) s.add(i % 6 == 2 || i % 6 == 5 ? bits(v[offset + i]) : f(v[offset + i]));
                draws.add(s.toString());
            }
        };
        Core.batch = batch;
        Draw.reset();

        TextureMarker sprite = rand.chance(0.5) ? new TextureMarker("white", rand.random(100f), rand.random(100f)) : new TextureMarker("white", 3f, 4f, rand.random(1f, 50f), rand.random(1f, 50f));
        QuadMarker quad = new QuadMarker();
        StringJoiner steps = new StringJoiner(",\n", "[", "]");
        last.clear();
        draws.clear();
        String first = "[\"new\", " + f(sprite.pos.x) + ", " + f(sprite.pos.y) + ", " + f(sprite.width) + ", " + f(sprite.height) + "]";
        steps.add("{\"do\": " + first + ", " + after(sprite, quad) + "}");
        for(int i = 0; i < 20; i++){
            draws.clear();
            // Most of the buildings are there from the start.
            steps.add("{\"do\": " + (i < 4 && rand.chance(0.7) ? place(site, i == 3 ? rand.random(3, 4) : i) : step(site, sprite, quad)) + ", " + after(sprite, quad) + "}");
        }
        return steps.toString();
    }

    static final List<String> draws = new ArrayList<>();
    static boolean marking;

    static String step(VectorsSystems.Site site, TextureMarker sprite, QuadMarker quad) throws Exception{
        while(true){
            // The canvas more often than the rest.
            int which = rand.chance(0.3) ? 1 : rand.random(names.length - 1);
            Building b = at(which);
            switch(rand.random(10)){
                case 0, 1, 2 -> {
                    int shows = rand.chance(0.75) ? which : names.length + rand.random(textures.length);
                    if(texture(shows) == null) continue;
                    boolean square = rand.chance(0.5);
                    (square ? quad : sprite).setTexture(texture(shows));
                    return "[\"set\", " + square + ", " + shows + "]";
                }
                case 3, 4, 5 -> {
                    float scale = rand.chance(0.5) ? 1f : rand.random(0.5f, 2f);
                    marking = true;
                    sprite.draw(scale);
                    quad.draw(scale);
                    marking = false;
                    Draw.reset();
                    return "[\"draw\", " + f(scale) + "]";
                }
                case 6 -> {
                    if(!(b instanceof LogicDisplayBuild d)) continue;
                    LongSeq commands = new LongSeq();
                    StringJoiner text = new StringJoiner(" ", "\"", "\"");
                    for(int c = rand.random(1, 4); c > 0; c--){
                        long command = DisplayCmd.get(LogicDisplay.commandRect, rand.random(30), rand.random(30), rand.random(30), rand.random(30), 0, 0);
                        commands.add(command);
                        text.add(String.format("%016x", command));
                    }
                    d.draw(commands);
                    return "[\"commands\", " + which + ", " + text + "]";
                }
                case 7 -> {
                    if(b == null) continue;
                    Vars.headless = true;
                    site.remove(spots[which][0], spots[which][1]);
                    Vars.headless = false;
                    for(int n = 3; n < 5; n++) if(at(n) != null) VectorsSystems.orderProximity(at(n));
                    return "[\"remove\", " + which + "]";
                }
                case 8 -> {
                    if(b != null) continue;
                    return place(site, which);
                }
                case 9 -> {
                    if(!(b instanceof CanvasBuild c)) continue;
                    if(!c.isAdded()){
                        c.add();
                        return "[\"add\", " + which + "]";
                    }
                    int pixel = rand.random(143), color = rand.random(7);
                    c.setPixel(pixel, color);
                    return "[\"pixel\", " + which + ", " + pixel + ", " + color + "]";
                }
                case 10 -> {
                    if(!(b instanceof LogicDisplayBuild)) continue;
                    b.updateTile();
                    return "[\"update\", " + which + "]";
                }
            }
        }
    }

    static String region(TextureRegion r){
        return r == null ? "null" : "[" + nameOf(r.texture) + ", " + f(r.u) + ", " + f(r.v) + ", " + f(r.u2) + ", " + f(r.v2) + ", " + r.width + ", " + r.height + "]";
    }

    static String after(TextureMarker sprite, QuadMarker quad) throws Exception{
        note();
        StringJoiner corners = new StringJoiner(", ", "[", "]");
        for(int i = 0; i < 4; i++) corners.add(f(quad.vertices[i * 6 + 3])).add(f(quad.vertices[i * 6 + 4]));
        StringJoiner builds = new StringJoiner(", ", "[", "]");
        for(int i = 0; i < names.length; i++){
            Building b = at(i);
            builds.add(b == null ? "null" : b instanceof LogicDisplayBuild d ? "[" + (d.buffer != null) + ", " + d.commands.size + ", " + (d.rootDisplay == d) + "]"
                : b instanceof CanvasBuild c ? "[" + (c.texture != null) + ", " + field(CanvasBuild.class, "invalidated").getBoolean(c) + "]" : "[]");
        }
        LinkedHashMap<String, String> all = new LinkedHashMap<>();
        all.put("sprite", region((TextureRegion)field(TextureMarker.class, "fetchedRegion").get(sprite)));
        all.put("quad", region((TextureRegion)field(QuadMarker.class, "fetchedRegion").get(quad)));
        all.put("corners", corners.toString());
        all.put("values", "[" + (sprite.texture.value instanceof String s ? "\"" + s + "\"" : "null") + ", " + (quad.texture.value instanceof String s ? "\"" + s + "\"" : "null") + "]");
        all.put("builds", builds.toString());
        StringJoiner out = new StringJoiner(", ");
        all.forEach((name, value) -> { if(!value.equals(last.put(name, value))) out.add("\"" + name + "\": " + value); });
        return out.add("\"draws\": " + draws).toString();
    }

    /** What there was after the last step: only what differs is written. */
    static final Map<String, String> last = new HashMap<>();

    // CommandModeObjective.

    static String commands() throws Exception{
        new VectorsSystems.Site("");
        Vars.control = (Control)unsafe(Control.class);
        Vars.control.input = (InputHandler)unsafe(DesktopInput.class);
        CommandModeObjective objective = new CommandModeObjective();
        StringJoiner all = new StringJoiner(", ", "[", "]");
        String[] kinds = {"dagger", "mono", "flare", "alpha"};
        for(int i = 0; i < 40; i++){
            Seq<Unit> selected = new Seq<>();
            StringJoiner units = new StringJoiner(", ", "[", "]");
            for(int n = rand.random(0, 3); n > 0; n--){
                String kind = kinds[rand.random(kinds.length - 1)];
                Unit unit = Vars.content.unit(kind).create(Team.sharded);
                // By its type's default, or a mind that takes no commands, or one that does.
                int mind = rand.random(2);
                if(mind == 1) unit.controller(new AIController());
                if(mind == 2) unit.controller(new mindustry.ai.types.CommandAI());
                boolean sent = unit.isCommandable() && rand.chance(0.3);
                if(sent) unit.command().commandPosition(new Vec2(50f, 60f));
                selected.add(unit);
                units.add("[\"" + kind + "\", " + mind + ", " + sent + "]");
            }
            field(InputHandler.class, "selectedUnits").set(Vars.control.input, selected);
            Vars.headless = false;
            boolean done = objective.update();
            Vars.headless = true;
            all.add("[" + units + ", " + done + ", " + objective.update() + "]");
        }
        return all.toString();
    }
}
