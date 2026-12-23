// Rodustry: original file (GPL-3.0).
// The arc lane's vectors for mindustry.ui.dialogs: each case makes dialogs and takes steps with them in a scene of their
// own, and after each step the scene's whole tree is written down, with what it draws. Written to
// RODUSTRY_OUT/vectors/dialogs.json for tests/core/ui/dialogs/ (tests/dialogs.luau replays it). VectorsUiStyles makes the
// fonts and the atlas, and VectorsUiScreens writes the tree:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java \
//     tools/extract/VectorsArcDialogs.java
//
// A step is [name, number, tree, drawn, told, state]. In a tree, 0 is an element, with all in it, as it was at the same place
// the step before. Every case has the steps VectorsUiScreens' have, and those of steps(). The state is the game's, then the
// numbers of the elements that have the keyboard's and the scroll wheel's focus. What a step posts to the application runs
// at the step's end, and a quad of two colors tells its second. What is logged is told
// too.
package rodustry;

import arc.*;
import arc.files.*;
import arc.func.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.input.*;
import arc.input.KeyBind.*;
import arc.math.*;
import arc.math.geom.*;
import arc.mock.*;
import arc.scene.*;
import arc.scene.event.*;
import arc.scene.style.*;
import arc.scene.ui.*;
import arc.scene.ui.layout.*;
import arc.struct.*;
import arc.util.*;
import arc.util.serialization.*;
import mindustry.*;
import mindustry.core.*;
import mindustry.core.GameState.*;
import mindustry.ctype.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.gen.*;
import mindustry.input.*;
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
    static final boolean[] typing = {false}, online = {false}, opens = {false};
    static int width, height;
    static final int PAUSED = State.paused.ordinal(), PLAYING = State.playing.ordinal(), MENU = State.menu.ordinal();

    static final String[] BUNDLE = {"back", "bac", "link.wiki.title", "A wiki", "link.wiki.description", "abc abc cab bca abc cab bca abc cab bca abc bca cab", "credits.text", "abc\ncab bca",
        "keybind.title", "abc", "keybind.move_x.name", "Cab Bca", "keybind.boost.name", "aMb", "category.general.name", "bcab", "keybind.press", "a key", "keybind.press.axis", "a key or two"};

    /** The interface, of which only what a dialog tells the player is there. */
    static class Told extends UI{
        @Override public void showInfo(String info){ told.append("info ").append(info).append(' '); }
        @Override public void showErrorMessage(String text){ told.append("error ").append(text).append(' '); }
    }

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
        c.ops.put("opens", v -> opens[0] = v > 0);
        c.ops.put("run", v -> { for(int i = 0; i < v; i++) Time.update(); });
        c.ops.put("timer", v -> {
            try{
                Method update = arc.util.Timer.class.getDeclaredMethod("update", long.class, long.class);
                update.setAccessible(true);
                update.invoke(arc.util.Timer.instance(), Long.MAX_VALUE / 4, 0L);
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        });
        c.ops.put("kept", v -> {
            Seq<String> keys = new Seq<>();
            for(String key : Core.settings.keys()) keys.add(key);
            for(String key : keys.sort()) told.append(key).append('=').append(Core.settings.get(key, null)).append(' ');
        });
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
    static Fi folder;

    /** The nth element of a class in the last tree. */
    static <T extends Element> T nth(Class<T> type, int n){
        for(int i = 0; i < VectorsUiScreens.count; i++) if(type.isInstance(order[i]) && n-- == 0) return type.cast(order[i]);
        throw new IllegalArgumentException(type.getSimpleName());
    }

    static void type(int n, String text){
        TextField field = nth(TextField.class, n);
        field.setText(text);
        field.change();
        told.append(field.getText()).append(' ').append(field.isValid()).append(' ');
    }

    /** A tree without what is as it was. */
    static Jval changed(Jval was, Jval now){
        if(now.toString().equals(was.toString())) return Jval.valueOf(0);
        Jval.JsonArray had = was.has("children") ? was.get("children").asArray() : null, has = now.has("children") ? now.get("children").asArray() : null;
        if(had == null || has == null || had.size != has.size) return now;
        Jval.JsonArray children = new Jval.JsonArray();
        for(int i = 0; i < has.size; i++) children.add(changed(had.get(i), has.get(i)));
        Jval out = Jval.newObject();
        for(var e : now.asObject()) out.add(e.key, e.key.equals("children") ? Jval.newArray() : e.value);
        out.get("children").asArray().addAll(children);
        return out;
    }

    static String play(Play c) throws Exception{
        width = 800;
        height = 600;
        typing[0] = online[0] = opens[0] = false;
        Core.settings.clear();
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
        Jval last = Jval.valueOf("");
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
            Jval now = Jval.read(tree(Core.scene.root));
            String state = Vars.state.getState() + " " + focus(Core.scene.getKeyboardFocus()) + " " + focus(Core.scene.getScrollFocus());
            out.add("[" + str(name) + ", " + str(bits(n)) + ", " + (last.isObject() ? changed(last, now) : now).toString() + ", " + str(drawn.toString()) + ", " + str(told.toString()) + ", " + str(state) + "]");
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

    static String word(){
        String from = "abcABCzZ09_ .[\u00e9\u00c9\u00b5\u00ff\u0178\u00df\u0131\u0130\u03c3\u03c2\u03a3\u0436\u0416\u212a\u4e2d\uff21";
        StringBuilder b = new StringBuilder();
        for(int i = r.nextInt(5); i > 0; i--) b.append(from.charAt(r.nextInt(r.nextBoolean() ? 8 : from.length())));
        return b.toString();
    }

    static Play text(){
        Play c = new Play();
        c.build = () -> dialogs = new Dialog[]{new FullTextDialog()};
        String[] texts = {"abc", "a b c abc cab bca a b c abc cab bca a b c abc cab bca abc cab", "@back"};
        c.ops.put("text", v -> ((FullTextDialog)dialogs[0]).show(texts[(int)v], texts[((int)v + 1) % 3]));
        c.steps = new Object[]{"state", PLAYING, "text", 0, "act", 0.5, "draw", 0, "text", 1, "act", 0.1, "draw", 0, "hide", 0, "act", 0.6, "act", 0.1, "text", 2, "act", 0.1};
        return c;
    }

    static Play color(){
        Play c = new Play();
        c.build = () -> dialogs = new Dialog[]{new ColorPicker()};
        Color[] colors = {Color.valueOf("ffa108"), Color.valueOf("2cabfe80"), Color.valueOf("404040"), Color.valueOf("00000000")};
        String[] texts = {"ff0000", "", "00ff0040", "12345", "zz", "336699ff", "#abcdef", "abcdefff"};
        Cons<Color> cons = to -> told.append(to).append(' ');
        c.ops.put("pick", v -> ((ColorPicker)dialogs[0]).show(colors[(int)v], cons));
        c.ops.put("opaque", v -> ((ColorPicker)dialogs[0]).show(colors[(int)v], false, cons));
        c.ops.put("type", v -> type(0, texts[(int)v]));
        String[] names = {"hue", "saturation", "value", "alpha"};
        for(int i = 0; i < 4; i++){
            int n = i;
            c.ops.put(names[i], v -> told.append(nth(Slider.class, n).setValue(v)).append(' '));
        }
        c.steps = new Object[]{"pick", 0, "act", 0.5, "act", 0.1, "draw", 0, "hue", 200.5, "act", 0.1, "saturation", 0.25, "value", 0.5, "alpha", 0.75, "act", 0.1, "draw", 0, "alpha", 1, "hue", 360, "type", 0, "act", 0.1, "draw", 0,
            "type", 1, "type", 2, "type", 3, "act", 0.1, "type", 4, "type", 5, "type", 6, "type", 7, "act", 0.1, "height", 1200, "act", 0.1, "draw", 0, "alpha", 0.5, "draw", 0, "height", 600, "type", 6, "draw", 0, "click", 30, "act", 0.1, "key", KeyCode.escape.ordinal(), "act", 0.6, "act", 0.1,
            "opaque", 1, "act", 0.5, "act", 0.1, "draw", 0, "type", 2, "value", 0, "saturation", 1, "act", 0.1, "draw", 0, "click", 26, "act", 0.6, "act", 0.1, "pick", 2, "act", 0.1, "pick", 3, "act", 0.1, "draw", 0};
        return c;
    }

    static Play palette(){
        Play c = new Play();
        c.build = () -> dialogs = new Dialog[]{new PaletteDialog()};
        c.ops.put("pick", v -> ((PaletteDialog)dialogs[0]).show(to -> told.append(to).append(' ')));
        c.steps = new Object[]{"pick", 0, "act", 0.5, "act", 0.1, "draw", 0, "click", 10, "act", 0.1, "act", 0.5, "pick", 0, "act", 0.5, "key", KeyCode.escape.ordinal(), "act", 0.5, "act", 0.1};
        return c;
    }

    static Play icons(){
        Play c = new Play();
        c.build = () -> {
            Vars.defaultContentIcons[0] = ContentType.liquid;
            Vars.defaultContentIcons[1] = ContentType.status;
            for(int i = 2; i < 5; i++) Vars.defaultContentIcons[i] = ContentType.error;
            dialogs = new Dialog[]{new IconSelectDialog(), new IconSelectDialog(false)};
        };
        c.ops.put("pick", v -> ((IconSelectDialog)dialogs[(int)v]).show((Intc)i -> told.append(i).append(' ')));
        c.steps = new Object[]{"show", 0, "act", 0.5, "act", 0.1, "draw", 0, "click", 7, "act", 0.6, "act", 0.1, "pick", 0, "act", 0.1, "click", 9, "act", 0.6, "act", 0.1, "pick", 0, "click", 80, "click", 95, "click", 7, "act", 0.6, "act", 0.1, "width", 500, "pick", 1, "act", 0.5, "act", 0.1, "draw", 0, "width", 40, "draw", 0, "act", 0.1, "draw", 0, "width", 2000, "draw", 0, "act", 0.1, "draw", 0,
            "click", 74, "key", KeyCode.back.ordinal(), "act", 0.6, "act", 0.1, "pick", 0, "act", 0.1, "click", 105, "act", 0.6, "act", 0.1};
        return c;
    }

    static Play language(){
        Play c = new Play();
        c.build = () -> {
            Core.settings.defaults("locale", "default");
            Vars.locales = new Locale[]{new Locale("in", "ID"), new Locale("pt", "BR"), new Locale("pt", "PT"), new Locale("en"), new Locale("xx"), new Locale("router")};
            dialogs = new Dialog[]{new LanguageDialog()};
        };
        Locale[] locales = {Locale.ENGLISH, new Locale("pt", "PT"), new Locale("pt"), new Locale("en", "GB"), new Locale("zh", "CN"), new Locale("in", "ID")};
        c.ops.put("default", v -> Locale.setDefault(locales[(int)v]));
        c.ops.put("forget", v -> Core.settings.remove("locale"));
        c.ops.put("locale", v -> told.append(((LanguageDialog)dialogs[0]).getLocale()).append(' ').append(Vars.player.locale).append(' '));
        c.steps = new Object[]{"show", 0, "act", 0.5, "kept", 0, "act", 0.1, "draw", 0, "click", 14, "kept", 0, "locale", 0, "act", 0.1, "click", 10, "click", 8, "locale", 0, "act", 0.1, "click", 18, "locale", 0, "act", 0.1, "act", 0.1,
            "default", 1, "forget", 0, "locale", 0, "kept", 0, "locale", 0, "default", 2, "forget", 0, "locale", 0, "locale", 0, "default", 3, "forget", 0, "locale", 0, "locale", 0, "default", 4, "forget", 0, "locale", 0, "kept", 0, "locale", 0,
            "default", 5, "forget", 0, "locale", 0, "locale", 0, "act", 0.1, "default", 0, "height", 400, "draw", 0, "act", 0.1, "draw", 0, "hide", 0, "act", 0.6, "act", 0.1};
        return c;
    }

    static Play about(){
        Play c = new Play();
        Files files = Core.files;
        String[] people = {"abc\ncab cab cab cab cab cab\n\nbca\naa\n\n", "", "a\nb\nc\ncc"};
        int[] read = {0};
        c.build = () -> {
            Core.files = new MockFiles(){
                @Override public Fi get(String name, FileType type){
                    return new Fi(name, type){
                        @Override public String readString(String charset){
                            told.append(name).append(' ').append(type).append(' ').append(charset).append(' ');
                            return people[read[0]];
                        }
                    };
                }
            };
            Events.run(Trigger.openWiki, () -> told.append("wiki "));
            dialogs = new Dialog[]{new AboutDialog()};
        };
        c.ops.put("people", v -> read[0] = (int)v);
        c.ops.put("ios", v -> Vars.ios = v > 0);
        c.ops.put("steam", v -> Vars.steam = v > 0);
        c.ops.put("done", v -> Core.files = files);
        c.ops.put("button", v -> nth(TextButton.class, (int)v).fireClick());
        c.ops.put("credits", v -> ((AboutDialog)dialogs[0]).showCredits());
        c.ops.put("link", v -> nth(ImageButton.class, (int)v).fireClick());
        c.steps = new Object[]{"credits", 0, "act", 0.5, "key", KeyCode.escape.ordinal(), "act", 0.6, "act", 0.1, "show", 0, "act", 0.1, "act", 0.5, "draw", 0, "run", 1, "link", 3, "opens", 1, "link", 3, "link", 0, "opens", 0, "link", 11,
            "button", 1, "act", 0.5, "draw", 0, "key", KeyCode.escape.ordinal(), "act", 0.6, "act", 0.1, "ios", 1, "width", 500, "act", 0.1, "ios", 0, "steam", 1, "height", 400, "act", 0.1, "steam", 0, "hide", 0, "act", 0.6, "act", 0.1,
            "people", 1, "show", 0, "run", 1, "credits", 0, "act", 0.1, "key", KeyCode.escape.ordinal(), "act", 0.6, "act", 0.1, "hide", 0, "act", 0.6, "act", 0.1, "people", 2, "show", 0, "run", 2, "credits", 0, "act", 0.1, "done", 0};
        return c;
    }

    static Play keys(){
        Play c = new Play();
        c.build = () -> {
            KeyBind.all.set(Seq.with(Binding.moveX, Binding.boost, Binding.rotate, Binding.menu, Binding.chat, Binding.select));
            KeyBind.resetAll();
            dialogs = new Dialog[]{new KeybindDialog()};
        };
        String[] texts = {"", "M", "ab b", "xx", "c", "."};
        c.ops.put("type", v -> type(0, texts[(int)v]));
        c.ops.put("button", v -> nth(TextButton.class, (int)v).fireClick());
        c.ops.put("touch", v -> {
            told.append(Core.scene.touchDown((int)v, 300, 0, KeyCode.mouseMiddle)).append(' ');
            told.append(Core.scene.touchUp((int)v, 300, 0, KeyCode.mouseMiddle)).append(' ');
        });
        c.ops.put("press", v -> {
            Element button = nth(TextButton.class, (int)v);
            Vec2 at = Core.scene.stageToScreenCoordinates(button.localToStageCoordinates(new Vec2(button.getWidth() / 2f, button.getHeight() / 2f)));
            told.append(Core.scene.touchDown((int)at.x, (int)at.y, 0, KeyCode.mouseLeft)).append(' ');
            told.append(Core.scene.touchUp((int)at.x, (int)at.y, 0, KeyCode.mouseLeft)).append(' ');
        });
        c.ops.put("scroll", v -> told.append(Core.scene.scrolled(0, v)).append(' '));
        int escape = KeyCode.escape.ordinal(), back = KeyCode.back.ordinal(), a = KeyCode.a.ordinal(), z = KeyCode.z.ordinal();
        c.steps = new Object[]{"show", 0, "act", 0.5, "act", 0.1, "draw", 0,
            // one key, by the keyboard
            "button", 2, "act", 0.5, "act", 0.1, "draw", 0, "timer", 0, "scroll", 1, "key", z, "act", 0.6, "act", 0.1, "act", 0.1, "kept", 0, "draw", 0,
            // two keys, then one axis by the wheel, then a mouse's button
            "button", 0, "timer", 0, "act", 0.5, "key", a, "act", 0.1, "timer", 0, "act", 0.6, "key", z, "act", 0.6, "act", 0.1, "kept", 0,
            "button", 0, "timer", 0, "act", 0.5, "scroll", 1, "act", 0.6, "act", 0.1, "kept", 0, "button", 4, "act", 0.5, "touch", 100, "act", 0.1, "touch", 200, "act", 0.6, "act", 0.1, "kept", 0,
            "button", 2, "act", 0.5, "touch", 100, "act", 0.6, "act", 0.1, "kept", 0,
            // the default again, unset, and all of them
            "button", 3, "kept", 0, "act", 0.1, "button", 3, "button", 6, "act", 0.5, "button", 14, "kept", 0, "act", 0.6, "act", 0.1, "act", 0.1,
            "type", 1, "act", 0.1, "act", 0.1, "type", 2, "act", 0.1, "type", 3, "act", 0.1, "type", 4, "act", 0.1, "type", 5, "act", 0.1, "type", 0, "act", 0.1, "button", 11, "kept", 0, "act", 0.1, "act", 0.1,
            "button", 2, "act", 0.5, "press", 13, "act", 0.6, "act", 0.1, "kept", 0, "button", 2, "act", 0.5, "press", 14, "act", 0.6, "act", 0.1, "kept", 0, "type", 1, "act", 0.1, "act", 0.1, "act", 0.1, "key", a, "key", back, "act", 0.6, "act", 0.1, "show", 0, "act", 0.1};
        return c;
    }

    static Play files() throws Exception{
        Play c = new Play();
        // the names a dialog shows are its files' paths, so the folder has a fixed one
        Fi root = new Fi("/tmp/abcFM");
        if(root.exists()) throw new IllegalStateException(root + " exists");
        folder = root;
        for(String name : new String[]{"b/cab.x", "b/M/a.x", "b/M/.a", "b/b.x", "b/B2.x", "b/C.x", "b/a b.x", "b/[c].x", "b/bc.c", "b/.b.x", "b/cab abc cab abc cab abc cab abc cab abc cab abc cab abc cab abc.x", "b/x/F/c.x", "a/a.x", "M/c.c"}) root.child(name).writeString("a");
        Files files = Core.files;
        c.build = () -> {
            Core.files = new MockFiles(){
                @Override public String getExternalStoragePath(){ return "/tmp/abcFM/b"; }
            };
            Boolf<Fi> filter = file -> file.extEquals("x");
            dialogs = new Dialog[]{
                new FileChooserDialog("abc", filter, true, file -> told.append("opens ").append(file).append(' ')),
                new FileChooserDialog("cab", filter, false, file -> told.append("saves ").append(file).append(' ')),
                new FileChooserDialog("cab", filter, false, null)};
        };
        String[] texts = {"", "a.x", "  ", " c", "a b.x", "M", "none"};
        c.ops.put("name", v -> type(0, texts[(int)v]));
        c.ops.put("file", v -> nth(TextButton.class, (int)v).fireClick());
        c.ops.put("go", v -> nth(ImageButton.class, (int)v).fireClick());
        c.ops.put("last", v -> told.append(FileChooserDialog.getLastDirectory()).append(' '));
        c.ops.put("else", v -> FileChooserDialog.setLastDirectory(root.child("a")));
        c.ops.put("gone", v -> FileChooserDialog.setLastDirectory(root.child("none")));
        c.ops.put("done", v -> {
            Core.files = files;
            root.deleteDirectory();
        });
        int enter = KeyCode.enter.ordinal();
        c.steps = new Object[]{"show", 0, "act", 0.5, "act", 0.1, "act", 0.1, "draw", 0, "file", 3, "act", 0.1, "file", 4, "kept", 0, "act", 0.1, "file", 1, "act", 0.1, "act", 0.1, "file", 1, "act", 0.1, "kept", 0,
            // up, back and forward, and somewhere else from the middle
            "file", 0, "act", 0.1, "kept", 0, "go", 1, "act", 0.1, "go", 1, "go", 1, "go", 1, "act", 0.1, "go", 2, "act", 0.1, "go", 3, "act", 0.1, "kept", 0, "go", 2, "go", 2, "act", 0.1, "go", 0, "act", 0.1, "kept", 0, "file", 1, "act", 0.1, "go", 0, "act", 0.1, "kept", 0, "go", 1, "go", 1, "go", 1, "act", 0.1,
            "width", 500, "act", 0.1, "act", 0.1, "file", 5, "act", 0.1, "draw", 0, "key", enter, "act", 0.6, "act", 0.1,
            "last", 0, "else", 0, "last", 0, "gone", 0, "last", 0, "show", 1, "act", 0.5, "act", 0.1, "draw", 0, "key", enter, "name", 1, "act", 0.1, "name", 2, "act", 0.1, "name", 3, "file", 5, "act", 0.1, "file", 1, "act", 0.1, "file", 1, "act", 0.1, "file", 0, "act", 0.1, "name", 4, "act", 0.1, "draw", 0, "key", enter, "act", 0.6, "act", 0.1,
            "show", 2, "act", 0.5, "name", 1, "key", enter, "act", 0.6, "act", 0.1, "show", 0, "act", 0.1, "key", KeyCode.escape.ordinal(), "act", 0.6, "act", 0.1, "done", 0};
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
        arc.util.Timer.instance().stop();
        Core.app = new MockApplication(){
            @Override public void post(Runnable run){ posted.add(run); }
            @Override public boolean openURI(String uri){
                told.append("opens ").append(uri).append(' ');
                return opens[0];
            }
            @Override public void setClipboardText(String text){ told.append("copies ").append(text).append(' '); }
        };
        Field unsafe = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        unsafe.setAccessible(true);
        Vars.ui = (UI)((sun.misc.Unsafe)unsafe.get(null)).allocateInstance(Told.class);
        Vars.player = Player.create();
        Vars.player.color.set(Vars.playerColors[5]);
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
        Core.batch = new Recorder(){
            @Override protected void draw(Texture texture, float[] v, int offset, int count){
                super.draw(texture, v, offset, count);
                if(count == 24 && v[offset + 2] != v[offset + 14]) told.append(bits(v[offset + 14])).append(' ');
            }
        };
        Core.camera = new Camera();
        Core.bundle = I18NBundle.createEmptyBundle();
        Core.bundle.setProperties(ObjectMap.of((Object[])BUNDLE));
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
        // a hex, which a text field keeps only the characters of that its font has
        for(char ch : "0123456789def".toCharArray()) Fonts.def.getData().setGlyph(ch, Fonts.def.getData().getGlyph('a'));
        Tex.load();
        Icon.load();
        Styles.load();
        for(Class<?> from : new Class<?>[]{Fonts.class, Tex.class, Icon.class, Styles.class})
            for(Field f : from.getFields()) if(!(f.get(null) instanceof ObjectMap)) names.put(f.get(null), from.getSimpleName() + "." + f.getName());

        // what a player picks icons from: liquids, some of which are locked, and status effects, some of which are hidden
        for(Liquid liquid : Vars.content.liquids()){
            liquid.uiIcon = atlas.find("liquid-" + liquid.name);
            Fonts.registerIcon(liquid.name, liquid.name, 0xf000 + liquid.id, liquid.uiIcon);
            if(liquid.id % 3 == 0) liquid.alwaysUnlocked = true;
        }
        for(StatusEffect effect : Vars.content.statusEffects()){
            effect.uiIcon = atlas.find("status-" + effect.name);
            effect.localizedName = effect.id % 4 == 0 ? "abc" : effect.name;
        }

        Log.logger = (level, text) -> told.append(level).append(' ').append(text).append(' ');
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
            cases.add("\"text\": " + play(text()));
            cases.add("\"color\": " + play(color()));
            cases.add("\"palette\": " + play(palette()));
            cases.add("\"icons\": " + play(icons()));
            cases.add("\"language\": " + play(language()));
            cases.add("\"about\": " + play(about()));
            cases.add("\"keys\": " + play(keys()));
            cases.add("\"files\": " + play(files()));
        }finally{
            Sounds.uiBack = back;
            if(folder != null) folder.deleteDirectory();
        }
        out.add("\"cases\": " + cases);
        StringJoiner bundle = new StringJoiner(", ", "{", "}");
        for(int i = 0; i < BUNDLE.length; i += 2) bundle.add(str(BUNDLE[i]) + ": " + str(BUNDLE[i + 1]));
        out.add("\"bundle\": " + bundle);
        StringJoiner orders = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 400; i++){
            String a = word(), b = r.nextInt(4) == 0 ? a.toUpperCase(Locale.ROOT) : a.substring(0, r.nextInt(a.length() + 1)) + word();
            orders.add("[" + str(a) + ", " + str(b) + ", " + String.CASE_INSENSITIVE_ORDER.compare(a, b) + "]");
        }
        out.add("\"orders\": " + orders);
        out.add("\"small\": " + str(small)).add("\"large\": " + str(large)).add("\"regions\": " + atlas.made);
        return out.toString();
    }
}
