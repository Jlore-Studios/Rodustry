// Rodustry: original file (GPL-3.0).
// The arc lane's vectors for mindustry.ui.dialogs: each case makes dialogs and takes steps with them in a scene of their
// own, and after each step the scene's whole tree is written down, with what it draws. Written to
// RODUSTRY_OUT/vectors/dialogs.json for tests/core/ui/dialogs/ (tests/dialogs.luau replays it). VectorsUiStyles makes the
// fonts and the atlas, and VectorsUiScreens writes the tree:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java \
//     tools/extract/VectorsArcDialogs.java
//
// A step is [name, number, tree, drawn, told, state]. The tree is 0 where it is the step before's. Every case has the
// steps VectorsUiScreens' have, and those of steps(). The state is the game's, then the numbers of the elements that have
// the keyboard's and the scroll wheel's focus. What a step posts to the application runs at the step's end.
package rodustry;

import arc.*;
import arc.files.*;
import arc.func.*;
import arc.graphics.*;
import arc.input.*;
import arc.math.*;
import arc.mock.*;
import arc.scene.*;
import arc.scene.event.*;
import arc.scene.style.*;
import arc.scene.ui.*;
import arc.scene.ui.layout.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.core.*;
import mindustry.core.GameState.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.gen.*;
import mindustry.type.*;
import mindustry.ui.*;
import mindustry.ui.dialogs.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.charset.*;
import java.util.*;

import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;

public class VectorsArcDialogs{
    static final StringBuilder told = new StringBuilder();
    static final Seq<Runnable> posted = new Seq<>();
    static final boolean[] typing = {false}, online = {false};
    static int width, height;
    static final int PAUSED = State.paused.ordinal(), PLAYING = State.playing.ordinal(), MENU = State.menu.ordinal();

    static class Play{
        final ObjectMap<String, Floatc> ops = new ObjectMap<>();
        Runnable build;
        Object[] steps;
    }

    static String focus(Element e){
        if(e == null) return "-";
        for(int i = 0; i < VectorsUiScreens.count; i++) if(order[i] == e) return "" + i;
        return "?";
    }

    /** The steps every case has besides VectorsUiScreens'. */
    static void steps(Play c){
        c.ops.put("key", v -> {
            KeyCode key = KeyCode.all[(int)v];
            told.append(Core.scene.keyDown(key)).append(' ');
            Core.scene.keyUp(key);
        });
        c.ops.put("width", v -> resize((int)v, height));
        c.ops.put("height", v -> resize(width, (int)v));
        c.ops.put("state", v -> Vars.state.set(State.values()[(int)v]));
        c.ops.put("typing", v -> typing[0] = v > 0);
        c.ops.put("online", v -> online[0] = v > 0);
        c.ops.put("show", v -> dialogs[(int)v].show());
        c.ops.put("hide", v -> dialogs[(int)v].hide());
    }

    static void resize(int w, int h){
        width = w;
        height = h;
        Core.scene.resize(w, h);
        Events.fire(new ResizeEvent());
    }

    static Dialog[] dialogs;

    static String play(Play c) throws Exception{
        width = 800;
        height = 600;
        typing[0] = online[0] = false;
        posted.clear();
        Vars.state = new GameState();
        Core.scene = new Scene();
        Tex.loadStyles();
        Core.scene.resize(width, height);
        steps(c);
        c.build.run();
        VectorsUiScreens.count = 0;
        tree(Core.scene.root);
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        String last = "";
        for(int i = 0; i < c.steps.length; i += 2){
            String name = (String)c.steps[i];
            float n = ((Number)c.steps[i + 1]).floatValue();
            drawn = new StringJoiner(";");
            told.setLength(0);
            switch(name){
                case "act" -> Core.scene.act(n);
                case "draw" -> Core.scene.draw();
                case "click" -> order[(int)n].fireClick();
                case "hover" -> pointer(order[(int)n], InputEvent.InputEventType.enter);
                case "leave" -> pointer(order[(int)n], InputEvent.InputEventType.exit);
                default -> c.ops.getThrow(name, () -> new IllegalArgumentException(name)).get(n);
            }
            while(posted.size > 0) posted.remove(0).run();
            VectorsUiScreens.count = 0;
            String now = tree(Core.scene.root);
            String state = Vars.state.getState() + " " + focus(Core.scene.getKeyboardFocus()) + " " + focus(Core.scene.getScrollFocus());
            out.add("[" + str(name) + ", " + str(bits(n)) + ", " + (now.equals(last) ? "0" : now) + ", " + str(drawn.toString()) + ", " + str(told.toString()) + ", " + str(state) + "]");
            last = now;
        }
        return out.toString();
    }

    static Play base(){
        Play c = new Play();
        Runnable[] overlay = {null};
        c.build = () -> dialogs = new Dialog[]{
            new BaseDialog("abc"){{
                shouldPause = true;
                cont.add("cab");
                addCloseButton();
                onResize(() -> told.append("resized "));
            }},
            new BaseDialog("@back", Styles.fullDialog){{
                Table inner = new Table();
                for(int i = 0; i < 10; i++) inner.add("a b c").pad(30f).row();
                cont.pane(inner).growX();
                addCloseButton(130f);
                buttons.button("abc", () -> told.append("abc "));
                overlay[0] = this::makeButtonOverlay;
                onResize(() -> told.append("again "));
            }},
            new BaseDialog("ccc"){{
                addCloseListener();
            }}};
        c.ops.put("overlay", v -> overlay[0].run());
        c.ops.put("red", v -> ((BaseDialog)dialogs[(int)v]).setTitleColor(Color.scarlet));
        int escape = KeyCode.escape.ordinal(), back = KeyCode.back.ordinal(), a = KeyCode.a.ordinal();
        c.steps = new Object[]{
            // paused while open, and running again after
            "state", PLAYING, "show", 0, "act", 0.1, "draw", 0, "act", 0.5, "draw", 0, "width", 500, "act", 0.1, "draw", 0, "typing", 1, "height", 400, "typing", 0, "act", 0.1, "click", 8, "act", 0.1, "draw", 0, "act", 0.5, "act", 0.1,
            // it was paused already
            "state", PAUSED, "show", 0, "act", 0.5, "key", a, "key", escape, "act", 0.5, "act", 0.1,
            // paused, then someone set it going
            "state", PLAYING, "show", 0, "state", PLAYING, "hide", 0, "act", 0.6, "act", 0.1,
            // in no game, and online
            "state", MENU, "show", 0, "act", 0.5, "hide", 0, "act", 0.6, "act", 0.1, "state", PLAYING, "online", 1, "show", 0, "hide", 0, "act", 0.6, "act", 0.1, "online", 0,
            // online once it's open
            "show", 0, "online", 1, "hide", 0, "act", 0.6, "act", 0.1, "online", 0, "state", PLAYING,
            // one over another: only the first pauses, and only the one on top hears a resize
            "show", 0, "act", 0.5, "show", 1, "act", 0.1, "draw", 0, "act", 0.5, "draw", 0, "width", 900, "act", 0.1, "red", 1, "draw", 0, "overlay", 0, "act", 0.1, "draw", 0, "height", 300, "act", 0.1, "act", 0.1, "draw", 0, "red", 0,
            "key", back, "act", 0.2, "width", 700, "act", 0.5, "act", 0.1, "width", 800, "act", 0.1, "show", 2, "act", 0.5, "draw", 0, "key", escape, "key", escape, "act", 0.6, "act", 0.1, "hide", 2, "hide", 0, "hide", 0, "act", 0.6, "act", 0.1, "width", 600, "draw", 0,
            // one that doesn't pause
            "state", PLAYING, "show", 2, "act", 0.5, "hide", 2, "act", 0.6, "act", 0.1};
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
                Application app = Core.app;
                try{
                    Core.settings.setDataDirectory(new Fi(java.nio.file.Files.createTempDirectory("rodustry-dialogs").toFile()));
                    Vars.headless = true;
                    Vars.net = new mindustry.net.Net(null){
                        @Override public boolean active(){ return online[0]; }
                    };
                    Vars.tree = new FileTree();
                    Vars.init();
                    Vars.world = new World();
                    Vars.content.createBaseContent();
                    java.nio.file.Files.write(dir.resolve("dialogs.json"), json().getBytes(StandardCharsets.UTF_8));
                }catch(Throwable e){
                    error[0] = e;
                }finally{
                    Core.app = app;
                }
                done[0] = true;
            }
        }, e -> error[0] = e);
        while(!done[0] && error[0] == null) Thread.sleep(10);
        if(error[0] != null) throw new RuntimeException(error[0]);
    }

    static String json() throws Exception{
        r = new java.util.Random(61);
        names.clear();
        Core.app = new MockApplication(){
            @Override public void post(Runnable run){ posted.add(run); }
        };
        Core.graphics = new MockGraphics(){
            @Override public int getWidth(){ return width; }
            @Override public int getHeight(){ return height; }
            @Override public int getBackBufferWidth(){ return width; }
            @Override public int getBackBufferHeight(){ return height; }
        };
        Core.input = new MockInput(){
            @Override public boolean isShowingTextInput(){ return typing[0]; }
        };
        Core.gl = Core.gl20 = new MockGL20();
        Core.batch = new Recorder();
        Core.camera = new Camera();
        Core.bundle = I18NBundle.createEmptyBundle();
        Core.bundle.setProperties(ObjectMap.of("back", "bac"));
        Scl.setProduct(1.25f);
        Time.delta = 1.5f;
        Atlas atlas = new Atlas();
        Core.atlas = atlas;
        String small = fontFile(23, false), large = fontFile(30, true);
        Fonts.def = font(small, 0);
        Fonts.outline = font(small, 0);
        Fonts.icon = font(large, 2);
        Fonts.iconLarge = font(large, 2);
        Fonts.tech = font(large, 0);
        Fonts.logic = font(small, 0);
        Fonts.monospace = font(small, 0);
        Tex.load();
        Icon.load();
        Styles.load();
        for(Class<?> from : new Class<?>[]{Fonts.class, Tex.class, Icon.class, Styles.class})
            for(Field f : from.getFields()) if(!(f.get(null) instanceof ObjectMap)) names.put(f.get(null), from.getSimpleName() + "." + f.getName());

        arc.audio.Sound back = Sounds.uiBack;
        Sounds.uiBack = new arc.audio.Sound(){
            @Override public int play(){
                told.append("uiBack ");
                return -1;
            }
        };
        StringJoiner out = new StringJoiner(",\n", "{\n", "\n}\n");
        StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}");
        try{
            cases.add("\"base\": " + play(base()));
        }finally{
            Sounds.uiBack = back;
        }
        out.add("\"cases\": " + cases);
        out.add("\"small\": " + str(small)).add("\"large\": " + str(large)).add("\"regions\": " + atlas.regions());
        return out.toString();
    }
}
