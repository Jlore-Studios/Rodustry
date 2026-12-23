// Rodustry: original file (GPL-3.0).
// The defense lane's vectors for the editor's dialogs. Each case is one of VectorsUiScreens', whose host this uses, and
// writes the scene's whole tree. Written to RODUSTRY_OUT/vectors/editor-dialogs.json for
// tests/core/editor/EditorDialogs.spec.luau, which plays them with tests/dialogs.luau. Run it with:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java \
//     tools/extract/VectorsUiScreens.java tools/extract/VectorsEditorDialogs.java
//
// The steps that all these cases have besides the harness's: press, the button of that number in the scene; type, into
// the field of that number over 100, the case's text of the number that's left; and size, which makes the screen that wide.
package rodustry;

import arc.*;
import arc.files.*;
import arc.func.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.mock.*;
import arc.scene.*;
import arc.scene.style.*;
import arc.scene.ui.*;
import arc.struct.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.ctype.*;
import mindustry.editor.*;
import mindustry.game.EventType.*;
import mindustry.gen.*;
import mindustry.maps.*;
import mindustry.type.*;
import mindustry.ui.*;
import mindustry.ui.dialogs.*;
import mindustry.world.*;
import org.junit.jupiter.api.*;

import java.nio.charset.*;
import java.util.*;

import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;

public class VectorsEditorDialogs{
    static int width = 800;
    static StringBuilder told;

    static <T> T unmade(Class<T> type){
        try{
            var unsafe = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
            unsafe.setAccessible(true);
            return (T)((sun.misc.Unsafe)unsafe.get(null)).allocateInstance(type);
        }catch(Exception e){
            throw new RuntimeException(e);
        }
    }

    /** The nth element of a class in the scene. */
    static <T extends Element> T nth(Class<T> type, int n){
        Seq<T> found = new Seq<>();
        Core.scene.root.forEach(e -> { if(type.isInstance(e)) found.add((T)e); });
        return found.get(n);
    }

    static Case dialog(String... typed){
        Case c = new Case();
        c.whole = true;
        told = c.told;
        c.ops.put("press", v -> nth(Button.class, (int)v).fireClick());
        c.ops.put("type", v -> {
            TextField field = nth(TextField.class, (int)v / 100);
            field.setProgrammaticChangeEvents(true);
            field.setText(typed[(int)v % 100]);
            told.append(field.isValid()).append(' ');
        });
        c.ops.put("size", v -> {
            width = (int)v;
            Core.scene.resize(width, 600);
            Events.fire(new ResizeEvent());
        });
        return c;
    }

    static class SomeMaps extends Maps{
        static Seq<mindustry.maps.Map> some = new Seq<>();
        @Override public Seq<mindustry.maps.Map> all(){ return some; }
    }

    /** An interface that says what it's asked for, and does it at once. */
    static class SomeUI extends UI{
        @Override public void loadAnd(Runnable call){
            told.append("loading ");
            call.run();
        }
    }

    static class SomeWorld extends World{
        @Override public void loadSector(Sector sector, WorldParams params){
            told.append(sector.planet.name).append(' ').append(sector.id).append(' ').append(params.seedOffset).append(' ').append(params.saveInfo).append(' ').append(sector.preset == null).append(' ');
        }
    }

    static class SomeLogic extends Logic{
        @Override public void reset(){ told.append("reset "); }
    }

    static class SomeEditor extends MapEditor{
        @Override public void clearOp(){ told.append("clear "); }
        @Override public void updateRenderer(){ told.append("renderer "); }
        @Override public void load(Runnable run){
            told.append("load ");
            run.run();
        }
    }

    static Case base(){
        Case c = dialog();
        BaseDialog[] d = {null};
        class Paused extends BaseDialog{
            Paused(){
                super("a title");
                cont.add("abc");
                addCloseButton();
                shouldPause = true;
                onResize(() -> told.append("resized "));
            }
            void overlay(){ makeButtonOverlay(); }
        }
        c.build = root -> d[0] = new Paused();
        c.ops.put("show", v -> d[0].show());
        c.ops.put("hide", v -> d[0].hide());
        c.ops.put("overlay", v -> ((Paused)d[0]).overlay());
        c.ops.put("color", v -> d[0].setTitleColor(new Color(v, 0.5f, 0.25f, 1f)));
        c.ops.put("state", v -> Vars.state.set(GameState.State.values()[(int)v]));
        c.ops.put("tell", v -> told.append(Vars.state.getState()).append(' '));
        c.ops.put("close", v -> d[0].addCloseButton(v));
        c.steps = new Object[]{"size", 700, "state", 2, "show", 0, "tell", 0, "act", 0.1, "draw", 0, "act", 0.5, "size", 900, "act", 0.1, "color", 0.75, "draw", 0, "press", 0, "tell", 0, "act", 0.5, "tell", 0,
            "size", 800, "state", 1, "show", 0, "tell", 0, "hide", 0, "tell", 0, "act", 1, "state", 0, "overlay", 0, "close", 100, "show", 0, "tell", 0, "act", 0.5, "draw", 0, "hide", 0, "tell", 0, "act", 1};
        return c;
    }

    static Case resize(){
        Case c = dialog("", "49", "50", "800", "801", "123", "-7", "ab", "0", "-", "99999");
        MapResizeDialog[] d = {null};
        c.build = root -> d[0] = new MapResizeDialog((w, h, x, y) -> told.append(w).append(' ').append(h).append(' ').append(x).append(' ').append(y).append(' '));
        c.ops.put("world", v -> Vars.world.tiles = new mindustry.world.Tiles((int)v, (int)v + 13));
        c.ops.put("show", v -> d[0].show());
        Seq<Object> steps = Seq.with("world", 61, "show", 0, "act", 0.5, "draw", 0);
        for(int field = 0; field < 4; field++) for(int t = 0; t < 11; t++) steps.addAll("type", field * 100 + t);
        steps.addAll("act", 0.1, "draw", 0, "press", 1, "act", 1, "world", 97, "show", 0, "act", 0.1, "press", 0, "act", 1);
        c.steps = steps.toArray(Object.class);
        return c;
    }

    static Case load(){
        Case c = dialog();
        MapLoadDialog[] d = {null};
        c.build = root -> d[0] = new MapLoadDialog(map -> told.append(map.name()).append(' '));
        c.ops.put("maps", v -> {
            SomeMaps.some.clear();
            for(int i = 0; i < v; i++){
                mindustry.maps.Map map = new mindustry.maps.Map(StringMap.of("name", "map abc ".repeat(i % 3 + 1) + i));
                map.texture = Core.atlas.find("error").texture;
                SomeMaps.some.add(map);
            }
        });
        c.ops.put("show", v -> d[0].show());
        c.steps = new Object[]{"show", 0, "act", 0.5, "draw", 0, "press", 1, "press", 0, "act", 1, "maps", 5, "show", 0, "act", 0.5, "draw", 0, "press", 1, "press", 3, "act", 0.1, "draw", 0, "press", 4, "act", 0.1,
            "size", 1000, "act", 0.1, "size", 300, "act", 0.1, "size", 800, "act", 0.1, "press", 4, "act", 0.1, "press", 6, "act", 0.1, "act", 1, "show", 0, "act", 0.1, "press", 6, "act", 0.1, "press", 5, "act", 1};
        return c;
    }

    static Case banned(ContentType type, boolean many){
        Case c = dialog("", "Ab", "  b   c  ", "-", "zz");
        BannedContentDialog<UnlockableContent>[] d = new BannedContentDialog[]{null};
        ObjectSet<UnlockableContent> set = new ObjectSet<>();
        c.build = root -> d[0] = new BannedContentDialog<>("@bannedblocks", type, u -> u.id % (many ? 17 : 9) == 3);
        c.ops.put("show", v -> d[0].show(set));
        c.ops.put("tell", v -> { for(var u : set.toSeq().sort()) told.append(u.name).append(' '); });
        // a wide screen has room for the category's buttons; the content's come after the close button and those
        int first = type == ContentType.block ? 1 + Category.all.length : 1;
        c.steps = new Object[]{"show", 0, "act", 0.5, "draw", 0, "press", first + 2, "act", 0.1, "tell", 0, "press", first + 3, "act", 0.1, "tell", 0, "draw", 0, "type", 1, "act", 0.1, "type", 2, "act", 0.1, "type", 3, "act", 0.1, "type", 4, "act", 0.1, "press", 0, "act", 0.1,
            "press", 3, "act", 0.1, "press", 1, "act", 0.1, "tell", 0, "size", 1300, "act", 0.1, "size", 500, "act", 0.1, "draw", 0, "press", 3, "act", 0.1, "press", first, "act", 0.1, "tell", 0, "size", 800, "act", 0.1};
        return c;
    }

    static Case sector(){
        Case c = dialog("", "0", "1", "17", "-1", "271", "272", "99999", "ab", "15", "-8");
        SectorGenerateDialog[] d = {null};
        for(Planet planet : Vars.content.planets()) planet.localizedName = planet.name;
        c.build = root -> {
            Vars.world = new SomeWorld();
            Vars.logic = unmade(SomeLogic.class);
            Vars.editor = new SomeEditor();
            d[0] = new SectorGenerateDialog();
        };
        c.ops.put("show", v -> d[0].show());
        c.ops.put("tell", v -> {
            told.append(Vars.editor.tags.get("genfilters")).append(' ').append(Vars.state.rules.sector == null).append(' ');
            for(int i : new int[]{0, 15, 17}) told.append(Planets.serpulo.sectors.get(i).preset).append(' ');
        });
        Seq<Object> steps = Seq.with("show", 0, "act", 0.5, "draw", 0);
        for(int t = 0; t < 11; t++) steps.addAll("type", t);
        steps.addAll("act", 0.1);
        for(int t = 0; t < 11; t++) steps.addAll("type", 100 + t);
        steps.addAll("act", 0.1, "draw", 0, "press", 0, "act", 0.5, "draw", 0, "press", 4, "act", 0.5, "act", 0.1, "type", 5, "press", 0, "act", 0.1, "press", 3, "act", 0.5, "act", 0.1, "press", 2, "press", 0, "press", 4, "act", 0.5, "act", 0.1, "type", 3, "type", 101, "act", 0.1, "draw", 0, "press", 2, "tell", 0, "act", 1, "show", 0, "act", 0.1);
        c.steps = steps.toArray(Object.class);
        return c;
    }

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = java.nio.file.Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        Throwable[] error = {null};
        boolean[] done = {false};
        new arc.backend.headless.HeadlessApplication(new ApplicationCore(){
            @Override public void setup(){
                try{
                    Core.settings.setDataDirectory(new Fi(java.nio.file.Files.createTempDirectory("rodustry-dialogs").toFile()));
                    Vars.headless = true;
                    Vars.net = new mindustry.net.Net(null);
                    Vars.tree = new FileTree();
                    Vars.init();
                    Vars.world = new World();
                    Vars.content.createBaseContent();
                    java.nio.file.Files.write(dir.resolve("editor-dialogs.json"), dialogs().getBytes(StandardCharsets.UTF_8));
                }catch(Throwable e){
                    error[0] = e;
                }
                done[0] = true;
            }
        }, e -> error[0] = e);
        while(!done[0] && error[0] == null) Thread.sleep(10);
        if(error[0] != null) throw new RuntimeException(error[0]);
    }

    /** Sets the host up. Gives its fonts' text, as the file has it. */
    static String host() throws Exception{
        String host = VectorsUiScreens.json(); // sets the fonts, the atlas and the styles, and ends in them
        // the fonts are the harness's, with a few letters: a field drops what its font can't show
        for(Font font : new Font[]{Fonts.def, Fonts.outline}){
            var data = font.getData();
            for(char ch = '!'; ch <= '~'; ch++) if("abcxMFE".indexOf(ch) == -1) data.setGlyph(ch, data.getGlyph(ch % 2 == 0 ? 'b' : 'a'));
        }
        Core.graphics = new MockGraphics(){
            @Override public int getWidth(){ return width; }
            @Override public int getHeight(){ return 600; }
            @Override public int getBackBufferWidth(){ return width; }
            @Override public int getBackBufferHeight(){ return 600; }
        };
        Vars.state = new GameState();
        Vars.editor = new MapEditor();
        Vars.maps = unmade(SomeMaps.class);
        Vars.ui = unmade(SomeUI.class);
        return host.substring(host.lastIndexOf("\"small\": "), host.lastIndexOf("\"regions\": "));
    }

    static String dialogs() throws Exception{
        String fonts = host();
        for(ContentType type : new ContentType[]{ContentType.block, ContentType.unit})
            for(Content content : Vars.content.getBy(type)) if(content instanceof UnlockableContent u && (u.id % 17 == 3 || u.id % 9 == 3)){
                u.uiIcon = Core.atlas.find(u.name);
                u.localizedName = u.name;
            }
        StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}");
        cases.add("\"base\": " + play(base()));
        cases.add("\"resize\": " + play(resize()));
        cases.add("\"load\": " + play(load()));
        cases.add("\"blocks\": " + play(banned(ContentType.block, true)));
        cases.add("\"units\": " + play(banned(ContentType.unit, false)));
        cases.add("\"sector\": " + play(sector()));
        return "{\n\"cases\": " + cases + ",\n" + fonts + "\"regions\": " + ((Atlas)Core.atlas).regions() + "\n}\n";
    }
}
