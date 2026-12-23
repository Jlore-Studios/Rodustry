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
import mindustry.content.*;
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
    static Application.ApplicationType kind = Application.ApplicationType.headless;
    static String clipboard;
    static final int PAUSED = State.paused.ordinal(), PLAYING = State.playing.ordinal(), MENU = State.menu.ordinal();

    static final String[] BUNDLE = {"back", "bac", "link.wiki.title", "A wiki", "link.wiki.description", "abc abc cab bca abc cab bca abc cab bca abc bca cab", "credits.text", "abc\ncab bca",
        "keybind.title", "abc", "keybind.move_x.name", "Cab Bca", "keybind.boost.name", "aMb", "category.general.name", "bcab", "keybind.press", "a key", "keybind.press.axis", "a key or two",
        "setting.hints.name.windows", "aMb", "setting.hints.name", "cab", "setting.hints.description", "abc cab", "setting.sfxvol.description", "bca", "setting.seconds", "{0} abc", "setting.fpscap.none", "cab", "setting.fpscap.text", "{0} cab",
        "settings.planetselect", "abc {0}", "settings.clearplanetresearch.confirm", "a {0}", "settings.clearplanetcampaignsaves.confirm", "b {0}", "settings.data", "bcab"};

    /** The interface, of which only what a dialog tells the player is there. */
    static class Told extends UI{
        @Override public void showInfo(String info){ told.append("info ").append(info).append(' '); }
        @Override public void showErrorMessage(String text){ told.append("error ").append(text).append(' '); }
        @Override public void showException(Throwable e){ told.append("exception ").append(e.getClass().getSimpleName()).append(' ').append(e.getMessage()).append(' '); }
        @Override public void showConfirm(String title, String text, Runnable run){
            told.append("confirm ").append(title).append(' ').append(text).append(' ');
            confirmed = run;
        }
        @Override public void loadAnd(Runnable run){
            told.append("loads ");
            run.run();
        }
    }

    static Runnable confirmed;

    static class ToldLanguage extends LanguageDialog{
        @Override public Dialog show(){ told.append("language "); return this; }
    }

    static class ToldControls extends KeybindDialog{
        @Override public Dialog show(){ told.append("controls "); return this; }
    }

    static class ToldConsole extends mindustry.ui.fragments.ConsoleFragment{
        @Override public void close(){ told.append("closes "); }
    }

    static class ToldControl extends Control{
        @Override public void setInput(InputHandler on){ told.append("input ").append(on.getClass().getSimpleName()).append(' '); }
    }

    static class ToldRenderer extends Renderer{
        @Override public void toggleBloom(boolean on){ told.append("bloom ").append(on).append(' '); }
    }

    static class ToldSaves extends Saves{
        Seq<SaveSlot> slots;
        @Override public void deleteAll(){ told.append("deletes all "); }
        @Override public void resetSave(){ told.append("resets "); }
        @Override public Seq<SaveSlot> getSaveSlots(){ return slots; }

        SaveSlot slot(Sector sector, String name){
            return new SaveSlot(null){
                @Override public boolean isSector(){ return sector != null; }
                @Override public Sector getSector(){ return sector; }
                @Override public void delete(){
                    told.append("deletes ").append(name).append(' ');
                    slots.remove(this);
                }
            };
        }
    }

    /** One of a class, without its constructor. */
    @SuppressWarnings("unchecked")
    static <T> T blank(Class<T> type){
        try{
            Field unsafe = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
            unsafe.setAccessible(true);
            return (T)((sun.misc.Unsafe)unsafe.get(null)).allocateInstance(type);
        }catch(Exception e){
            throw new RuntimeException(e);
        }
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
        StringBuilder has = new StringBuilder(type.getSimpleName());
        for(int i = 0; i < VectorsUiScreens.count; i++) if(order[i] instanceof TextButton b) has.append(", ").append(b.getText());
        throw new IllegalArgumentException(has.toString());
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
            try{
                switch(name){
                    case "act" -> Core.scene.act(n);
                    case "draw" -> Core.scene.draw();
                    case "click" -> order[(int)n].fireClick();
                    case "hover" -> pointer(order[(int)n], InputEvent.InputEventType.enter);
                    case "leave" -> pointer(order[(int)n], InputEvent.InputEventType.exit);
                    default -> c.ops.getThrow(name, () -> new IllegalArgumentException(name)).get(n);
                }
            }catch(RuntimeException e){
                throw new RuntimeException("step " + i / 2 + ", " + name + " " + n + " " + told, e);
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

    static FileChooser.FileChooserParams chooser(boolean open, String... extensions){
        FileChooser.FileChooserParams params = new FileChooser.FileChooserParams().open(open).extensions(extensions).title("abc");
        params.handler = file -> told.append("chooses ").append(file).append(' ');
        return params;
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
                new FileChooserDialog("cab", filter, false, null),
                // the game's own choosers
                FileChooser.createFallbackFileChooser(chooser(false, "c", "x"))};
        };
        String[] texts = {"", "a.x", "  ", " c", "a b.x", "M", "none"};
        c.ops.put("name", v -> type(0, texts[(int)v]));
        c.ops.put("file", v -> nth(TextButton.class, (int)v).fireClick());
        c.ops.put("go", v -> nth(ImageButton.class, (int)v).fireClick());
        c.ops.put("ask", v -> FileChooser.showFallbackFileChooser(chooser(true, "x", "c")));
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
            "show", 2, "act", 0.5, "name", 1, "key", enter, "act", 0.6, "act", 0.1, "show", 0, "act", 0.1, "key", KeyCode.escape.ordinal(), "act", 0.6, "act", 0.1,
            "last", 0, "ask", 0, "act", 0.5, "act", 0.1, "file", 6, "act", 0.1, "key", enter, "act", 0.6, "act", 0.1, "show", 3, "act", 0.5, "act", 0.1, "name", 4, "act", 0.1, "key", enter, "act", 0.6, "act", 0.1, "done", 0};
        return c;
    }

    static String hex(byte[] bytes){
        StringBuilder b = new StringBuilder();
        for(byte x : bytes) b.append(String.format("%02x", x & 0xff));
        return b.toString();
    }

    static Play settings() throws Exception{
        Play c = new Play();
        Fi root = new Fi("/tmp/abcFM");
        if(root.exists()) throw new IllegalStateException(root + " exists");
        folder = root;
        FileChooser.FileChooserParams[] asked = {null};
        String[] built = {null};
        ToldSaves saves = blank(ToldSaves.class);
        Planet serpulo = Planets.serpulo, erekir = Planets.erekir;
        c.build = () -> {
            told.setLength(0);
            root.child("maps/a.msav").writeString("a");
            root.child("saves/1.msav").writeString("b");
            root.child("saves/sub/2.msav").writeString("c");
            root.child("mods/m.zip").writeString("d");
            root.child("cache/c.png").writeString("e");
            root.child("tmp/t").writeString("f");
            root.child("previews/p").writeString("g");
            Core.settings = new Settings();
            Core.settings.setDataDirectory(root);
            Core.settings.load();
            Vars.dataDirectory = root;
            Vars.customMapDirectory = root.child("maps");
            Vars.saveDirectory = root.child("saves");
            Vars.modDirectory = root.child("mods");
            Vars.schematicDirectory = root.child("schematics");
            Vars.assetCacheDirectory = root.child("cache");
            Vars.tmpDirectory = root.child("tmp");
            Vars.mapPreviewDirectory = root.child("previews");
            Core.files = new MockFiles(){
                @Override public Fi get(String name, FileType type){ return root.child("local/" + name); }
            };
            Log.logger = (level, text) -> told.append(level).append(' ').append(text.split("\n")[0]).append(' ');
            Vars.ui.language = blank(ToldLanguage.class);
            Vars.ui.controls = blank(ToldControls.class);
            Vars.ui.settings = null;
            Vars.ui.consolefrag = null;
            Vars.renderer = blank(ToldRenderer.class);
            Vars.control = blank(ToldControl.class);
            Vars.control.saves = saves;
            Vars.universe = new Universe(){
                @Override public void clearLoadoutInfo(){ told.append("loadout "); }
            };
            Vars.platform = new Platform(){
                @Override public void updateLobby(){ told.append("lobby "); }
                @Override public void beginForceLandscape(){ told.append("landscape "); }
                @Override public void endForceLandscape(){ told.append("portrait "); }
                @Override public void showFileChooser(FileChooser.FileChooserParams params){
                    told.append("asks ").append(params.open).append(' ').append(params.fileName).append(' ').append(String.join(",", params.extensions)).append(' ');
                    asked[0] = params;
                }
            };
            for(Planet planet : Vars.content.planets()) planet.localizedName = planet.name;
            for(Texture tex : Core.atlas.getTextures()) tex.setFilter(Texture.TextureFilter.nearest, Texture.TextureFilter.nearest);
            Events.run(Trigger.enablePixelation, () -> told.append("pixels "));
            // a phone's, another's, then a computer's, whose defaults stay
            dialogs = new Dialog[3];
            Vars.mobile = true;
            Core.settings.put("landscape", true);
            dialogs[1] = new SettingsMenuDialog();
            Vars.ios = true;
            Core.settings.put("fpscap", 245);
            dialogs[2] = new SettingsMenuDialog();
            Vars.mobile = Vars.ios = false;
            Vars.steam = OS.isWindows = OS.isMac = true;
            Core.settings.put("fullscreen", true);
            dialogs[0] = new SettingsMenuDialog();
            Vars.steam = OS.isWindows = OS.isMac = false;
            SettingsMenuDialog dialog = (SettingsMenuDialog)dialogs[0];
            dialog.addCategory("abc", "liquid-water", t -> {
                t.checkPref("a", true);
                t.textPref("b", "cab");
                t.textPref("c", "a", v -> told.append("c ").append(v).append(' '));
                t.areaTextPref("ab", "abc\nbca");
                t.areaTextPref("bc", "b", v -> told.append("bc ").append(v).append(' '));
                told.append(t.sliderPref("ca", 3, 1, 9, 2, i -> i + "a", v -> told.append("ca ").append(v).append(' ')).title).append(' ');
                t.sliderPref("cb", 5, 1, 9, i -> i + "b");
                told.append(t.getSettings().size).append(' ');
            });
            dialog.addCategory("bca", (String)null, t -> t.pref(new SettingsMenuDialog.SettingsTable.Setting("hints"){
                @Override public void add(SettingsMenuDialog.SettingsTable table){
                    addDesc(table.add(title).get());
                    table.row();
                }
            }));
            dialog.addCategory("cab", Icon.play, t -> {});
            dialog.addCategory("ccc", t -> {});
            told.append(dialog.getCategories().size).append(' ');
            built[0] = told.toString();
        };
        c.ops.put("built", v -> told.append(built[0]));
        int[] slider = {0};
        c.ops.put("button", v -> {
            int count = 0;
            for(int i = 0; i < VectorsUiScreens.count; i++) if(order[i] instanceof TextButton) count++;
            nth(TextButton.class, v < 0 ? count + (int)v : (int)v).fireClick();
        });
        // a check box of the settings is a button of no subclass
        c.ops.put("check", v -> {
            int n = (int)v;
            for(int i = 0; i < VectorsUiScreens.count; i++) if(order[i].getClass() == Button.class && n-- == 0){
                ((Button)order[i]).fireClick();
                return;
            }
            throw new IllegalArgumentException("check box");
        });
        c.ops.put("slider", v -> slider[0] = (int)v);
        c.ops.put("slide", v -> told.append(nth(Slider.class, slider[0]).setValue(v)).append(' '));
        String[] texts = {"", "bca", "a\nb"};
        c.ops.put("text", v -> type(0, texts[(int)v]));
        c.ops.put("text2", v -> type(1, texts[(int)v]));
        c.ops.put("area", v -> type(3, texts[(int)v]));
        c.ops.put("made", v -> {
            Vars.ui.settings = (SettingsMenuDialog)dialogs[0];
            Vars.ui.consolefrag = blank(ToldConsole.class);
        });
        c.ops.put("mobile", v -> Vars.mobile = v > 0);
        c.ops.put("ios", v -> Vars.ios = v > 0);
        // whether the keyboard is what a phone's texts are typed with
        c.ops.put("typed", v -> told.append(Core.input.useKeyboard()).append(' '));
        // a list of servers from before, and one that was fetched. What it asks for fails at once, and says nothing then.
        c.ops.put("serve", v -> {
            Arrays.fill(Vars.serverJsonURLs, "none");
            Mathf.rand.setSeed(7); // it shuffles them
            Vars.fetchedServers = true;
            Vars.serverCacheFile = root.child("server_list.json");
            Vars.serverCacheFile.writeString("[{\"name\": \"abc\", \"address\": [\"a\", \"b\"]}, {\"name\": \"ca\", \"address\": \"c\"}]");
            Vars.defaultServers.add(new mindustry.net.ServerGroup("bca", new String[]{"a"}));
        });
        c.ops.put("servers", v -> {
            told.append(Vars.loadedServerCache).append(' ');
            for(var list : List.of(Vars.defaultServers, Vars.cachedServers)) for(var group : list) told.append(group.name).append(' ').append(String.join(",", group.addresses)).append(' ');
        });
        c.ops.put("unserve", v -> {
            Vars.defaultServers.clear();
            Vars.cachedServers.clear();
            Vars.loadedServerCache = false; // fetchedServers stays, for a request that fails late
        });
        // a phone's dialog, once it was set to use the keyboard
        c.ops.put("phone", v -> dialogs[1] = new SettingsMenuDialog());
        c.ops.put("filters", v -> { for(Texture tex : Core.atlas.getTextures()) told.append(tex.getMinFilter()).append(' ').append(tex.getMagFilter()).append(' '); });
        c.ops.put("yes", v -> confirmed.run());
        c.ops.put("choose", v -> {
            Fi[] files = {root.child("out/a.zip"), root.child("out/b.txt"), root.child("out/c.zip"), new Fi("/tmp/abcFM/out/none.zip"){
                @Override public void copyTo(Fi to){ throw new RuntimeException("it is too short"); }
            }, new Fi("/tmp/abcFM/out/none.zip"){
                @Override public void copyTo(Fi to){ throw new RuntimeException("no"); }
            }};
            asked[0].handleChooseResult(files[(int)v]);
        });
        c.ops.put("folder", v -> {
            Seq<String> paths = new Seq<>();
            // a backup is named for when it was made
            root.walk(f -> paths.add(f.path().replaceAll("backups/\\d+", "backups/n") + "=" + (f.extEquals("zip") ? "" : hex(f.readBytes()))));
            told.append(paths.sort().toString("\n")).append(' ');
        });
        c.ops.put("zip", v -> {
            Seq<String> entries = new Seq<>();
            try(java.util.zip.ZipFile zip = new java.util.zip.ZipFile("/tmp/abcFM/out/a.zip")){
                for(var e : Collections.list(zip.entries())) entries.add(e.getName() + "=" + hex(zip.getInputStream(e).readAllBytes()));
            }catch(Exception e){
                throw new RuntimeException(e);
            }
            told.append(entries.sort().toString("\n")).append(' ');
        });
        c.ops.put("save", v -> Core.settings.forceSave());
        c.ops.put("empty", v -> {
            try(var zip = new java.util.zip.ZipOutputStream(root.child("out/c.zip").write(false))){
                zip.putNextEntry(new java.util.zip.ZipEntry("a"));
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        });
        c.ops.put("forget", v -> root.child("settings.bin").delete());
        c.ops.put("crash", v -> root.child(v == 0 ? "last_log.txt" : "crashes/a.txt").writeString("abc"));
        c.ops.put("keep", v -> {
            Core.settings.put("abuuid", "a");
            Core.settings.put("usid-b", "b");
            Core.settings.put("unlocks", "c");
        });
        c.ops.put("keys", v -> {
            Seq<String> keys = new Seq<>();
            for(String key : Core.settings.keys()) keys.add(key);
            for(String key : keys.sort()) told.append(key).append('=').append(Core.settings.get(key, null) instanceof byte[] b ? hex(b) : Core.settings.get(key, null)).append(' ');
        });
        c.ops.put("research", v -> {
            for(var node : TechTree.all){
                if(node.content != Blocks.conveyor && node.content != Blocks.turbineCondenser) continue;
                for(ItemStack stack : node.finishedRequirements) stack.amount = 5;
                node.save();
            }
            Items.titanium.databaseTabs.add(serpulo);
            Items.beryllium.databaseTabs.add(erekir);
            Items.titanium.quietUnlock();
            Items.beryllium.quietUnlock();
        });
        c.ops.put("sectors", v -> {
            Sector a = serpulo.sectors.get(3), b = erekir.sectors.get(1);
            if(v > 0){
                saves.slots = Seq.with(saves.slot(a, "a"), saves.slot(b, "b"), saves.slot(null, "c"), saves.slot(serpulo.sectors.get(5), "d"), saves.slot(erekir.sectors.get(6), "e"));
                a.save = saves.slots.get(0);
                b.save = saves.slots.get(1);
                a.info.name = b.info.name = "abc";
            }
            told.append(a.save != null).append(b.save != null).append(a.info.name).append(b.info.name).append(saves.slots.size).append(' ');
        });
        int escape = KeyCode.escape.ordinal(), back = KeyCode.back.ordinal();
        // the menu's buttons are 0 to 11, the data's from 12, a planet's from 22 and the planets from 26; -1 is the last, back
        c.steps = new Object[]{"built", 0, "kept", 0, "filters", 0, "state", PLAYING, "show", 0, "act", 0.5, "act", 0.1, "draw", 0, "button", 3, "button", 4,
            // the game's
            "button", 0, "act", 0.1, "draw", 0, "slider", 0, "slide", 300, "slider", 1, "slide", 7, "check", 0, "check", 3, "check", 4, "act", 0.1, "kept", 0, "button", -2, "act", 0.1, "kept", 0, "button", -1, "act", 0.1,
            // the graphics', before the game has its settings' dialog and after
            "button", 1, "act", 0.1, "draw", 0, "slider", 7, "slide", 50, "made", 0, "slide", 55, "slider", 10, "slide", 125, "slider", 11, "slide", 275, "slider", 0, "slide", 7, "slider", 1, "slide", 125, "kept", 0, "slide", 100, "slider", 2, "slide", 3, "slider", 3, "slide", 5, "slider", 4, "slide", 9,
            "slider", 5, "slide", 245, "ios", 1, "slide", 200, "slide", 245, "ios", 0, "check", 0, "check", 1, "check", 21, "check", 21, "check", 22, "check", 23, "filters", 0, "check", 23, "filters", 0, "check", 26, "act", 0.1, "kept", 0, "width", 500, "act", 0.1, "act", 0.1, "draw", 0, "key", escape, "act", 0.1,
            // the sound's, the developers' and the added ones
            "button", 2, "act", 0.1, "draw", 0, "key", back, "act", 0.1, "button", 6, "act", 0.1, "check", 0, "check", 0, "act", 0.1, "button", -1, "act", 0.1, "button", 7, "act", 0.1, "act", 0.1, "draw", 0, "text", 1, "text2", 1, "area", 2, "act", 0.1, "text", 0, "slider", 0, "slide", 7, "slider", 1, "slide", 9, "check", 0, "draw", 0, "width", 800, "act", 0.1, "button", -2, "act", 0.1, "kept", 0,
            "button", -1, "act", 0.1, "button", 8, "act", 0.1, "button", -2, "act", 0.1, "button", -1, "act", 0.1, "button", 9, "act", 0.1, "button", -1, "button", 10, "act", 0.1, "button", -1, "act", 0.1,
            // the data's
            "button", 5, "act", 0.5, "act", 0.1, "draw", 0, "button", 17, "choose", 2, "forget", 0, "button", 17, "choose", 2, "save", 0, "button", 17, "choose", 0, "zip", 0, "folder", 0, "button", 20, "crash", 0, "button", 20, "choose", 1, "crash", 1, "button", 20, "choose", 1, "folder", 0,
            "button", 19, "button", 18, "yes", 0, "choose", 3, "choose", 4, "choose", 1, "empty", 0, "choose", 2, "folder", 0, "keep", 0, "kept", 0, "choose", 0, "folder", 0, "kept", 0,
            "sectors", 1, "research", 0, "keep", 0, "keys", 0, "button", 14, "yes", 0, "button", 16, "yes", 0, "sectors", 0, "sectors", 1, "keys", 0, "button", 15, "yes", 0, "keys", 0,
            // one planet's
            "research", 0, "keep", 0, "button", 13, "act", 0.5, "act", 0.1, "draw", 0, "button", 23, "yes", 0, "keys", 0, "button", 24, "yes", 0, "sectors", 0, "sectors", 1, "button", 22, "act", 0.5, "act", 0.1, "draw", 0, "button", 27, "act", 0.6, "act", 0.1, "act", 0.1,
            "research", 0, "keep", 0, "button", 23, "yes", 0, "keys", 0, "button", 24, "yes", 0, "sectors", 0, "keys", 0, "button", 22, "act", 0.1, "key", escape, "act", 0.6, "act", 0.1, "key", escape, "act", 0.6, "act", 0.1, "sectors", 1, "button", 16, "yes", 0, "button", 15, "yes", 0, "button", 12, "yes", 0, "folder", 0, "kept", 0,
            "key", escape, "act", 0.6, "act", 0.1, "key", escape, "act", 0.6, "act", 0.1,
            // a phone's
            "mobile", 1, "show", 1, "act", 0.5, "act", 0.1, "button", 0, "act", 0.1,
            // its inputs, and the servers of the community
            "check", 1, "typed", 0, "check", 1, "typed", 0, "serve", 0, "servers", 0, "check", 2, "servers", 0, "check", 2, "servers", 0, "check", 2, "servers", 0, "unserve", 0, "check", 1, "typed", 0,
            "key", escape, "button", 1, "act", 0.1, "check", 0, "check", 0, "kept", 0, "hide", 1, "act", 0.6, "act", 0.1, "show", 1, "act", 0.1, "hide", 1, "act", 0.6, "act", 0.1, "ios", 1, "show", 2, "act", 0.1, "button", 1, "act", 0.1, "button", -1, "act", 0.1, "button", 5, "act", 0.1, "key", escape, "button", 4, "act", 0.1, "ios", 0, "phone", 0, "typed", 0, "mobile", 0};
        return c;
    }

    /** What a class of cases adds to its file: "name": [steps]. */
    interface Adder{ void add(StringJoiner to) throws Exception; }

    @Test
    public void write() throws Exception{
        write("dialogs.json", BUNDLE, VectorsArcDialogs::cases, VectorsArcDialogs::orders);
    }

    static void write(String file, String[] texts, Adder cases, Adder more) throws Exception{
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
                    java.nio.file.Files.write(dir.resolve(file), json(texts, cases, more).getBytes(StandardCharsets.UTF_8));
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

    static String json(String[] texts, Adder made, Adder more) throws Exception{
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
            @Override public boolean openFolder(String file){
                told.append("folder ").append(file).append(' ');
                return true;
            }
            @Override public void exit(){ told.append("exits "); }
            @Override public Application.ApplicationType getType(){ return kind; }
            @Override public String getClipboardText(){ return clipboard; }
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
            @Override public void setVSync(boolean on){ told.append("vsync ").append(on).append(' '); }
            @Override public boolean setFullscreen(boolean on){
                told.append("fullscreen ").append(on).append(' ');
                return true;
            }
            @Override public void setPreferredFPS(int fps){ told.append("fps ").append(fps).append(' '); }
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
        Core.bundle.setProperties(ObjectMap.of((Object[])texts));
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
        Settings settings = Core.settings;
        try{
            made.add(cases);
        }finally{
            Sounds.uiBack = back;
            // the application's next update saves the settings, and a case's would make its folder again
            Core.settings = settings;
            if(folder != null) folder.deleteDirectory();
        }
        out.add("\"cases\": " + cases);
        StringJoiner bundle = new StringJoiner(", ", "{", "}");
        for(int i = 0; i < texts.length; i += 2) bundle.add(str(texts[i]) + ": " + str(texts[i + 1]));
        out.add("\"bundle\": " + bundle);
        more.add(out);
        out.add("\"small\": " + str(small)).add("\"large\": " + str(large)).add("\"regions\": " + atlas.made);
        return out.toString();
    }

    static void cases(StringJoiner cases) throws Exception{
        cases.add("\"base\": " + play(base()));
        cases.add("\"text\": " + play(text()));
        cases.add("\"color\": " + play(color()));
        cases.add("\"palette\": " + play(palette()));
        cases.add("\"icons\": " + play(icons()));
        cases.add("\"language\": " + play(language()));
        cases.add("\"about\": " + play(about()));
        cases.add("\"keys\": " + play(keys()));
        cases.add("\"files\": " + play(files()));
        cases.add("\"settings\": " + play(settings()));
    }

    static void orders(StringJoiner out){
        StringJoiner orders = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 400; i++){
            String a = word(), b = r.nextInt(4) == 0 ? a.toUpperCase(Locale.ROOT) : a.substring(0, r.nextInt(a.length() + 1)) + word();
            orders.add("[" + str(a) + ", " + str(b) + ", " + String.CASE_INSENSITIVE_ORDER.compare(a, b) + "]");
        }
        out.add("\"orders\": " + orders);
    }
}
