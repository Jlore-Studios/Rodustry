// Rodustry: original file (GPL-3.0).
// The ui lane's vectors for what the game says to the player: UI's boxes, toasts and popups, Menus, the trees a server's
// menus are made of (UiTreeBuilder), and the loading and fade in fragments. Written to RODUSTRY_OUT/vectors/uimenus.json for
// tests/core/ui/Menus.spec.luau, in the format of VectorsUiScreens.java, which plays the cases:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java \
//     tools/extract/VectorsUiMenus.java
//
// Steps of every case here: "tap" clicks an element by its number modulo how many there are, "focus" gives it the
// keyboard, "key" presses a key by its ordinal, "type" types a char, "state" sets the game's state by its ordinal,
// "role" makes the game offline (0), a server (1) or a client (2), "mobile", "hud" and "info" say whether it's a phone,
// whether the interface is shown and whether the core's items are, and "do" is the case's own, by number.
package rodustry;

import arc.*;
import arc.assets.*;
import arc.assets.loaders.*;
import arc.func.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.input.*;
import arc.math.geom.*;
import arc.mock.*;
import arc.scene.*;
import arc.scene.event.*;
import arc.scene.ui.*;
import arc.scene.ui.layout.*;
import arc.scene.utils.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.core.*;
import mindustry.core.GameState.*;
import mindustry.game.EventType.*;
import mindustry.gen.*;
import mindustry.ui.*;
import mindustry.ui.builder.*;
import mindustry.ui.fragments.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.util.*;

import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;

public class VectorsUiMenus{
    static StringBuilder told = new StringBuilder();
    static int role;

    static void tell(Object... what){
        for(Object w : what) told.append(w).append(' ');
    }

    /** What an argument of a packet or of a method is. */
    static String shown(Object v){
        if(v instanceof MenuResult m) return (m.token >> 32) + ":" + (int)m.token + m.values + m.result;
        return v instanceof Float f ? bits(f) : v instanceof Player ? "me" : String.valueOf(v);
    }

    static class Network extends mindustry.net.Net{
        Network(){ super(null); }
        @Override public boolean active(){ return role != 0; }
        @Override public boolean server(){ return role == 1; }
        @Override public boolean client(){ return role == 2; }
        @Override public void send(Object packet, boolean reliable){
            String name = packet.getClass().getSimpleName().replace("CallPacket", "");
            TreeMap<String, String> has = new TreeMap<>();
            try{
                for(Field f : packet.getClass().getFields())
                    if(!Modifier.isStatic(f.getModifiers()) && f.get(packet) != null) has.put(f.getName(), shown(f.get(packet)));
            }catch(IllegalAccessException e){
                throw new RuntimeException(e);
            }
            tell("send", Character.toLowerCase(name.charAt(0)) + name.substring(1), has, reliable);
        }
    }

    static Throwable error(Throwable e){
        for(Throwable t = e; t != null; t = t.getCause()) t.setStackTrace(new StackTraceElement[0]);
        return e;
    }

    /** A case over the whole scene, with a game to be in. */
    static Case stage(Cons<Table> build, Floatc act, Object... steps){
        Case c = new Case();
        c.whole = true;
        told = c.told;
        Table info = new Table();
        c.build = root -> {
            role = 0;
            Vars.mobile = false;
            Vars.state = new GameState();
            Vars.net = new Network();
            Vars.player = Player.create();
            root.add(info).size(30f, 41f).get().name = "coreinfo";
            Core.assets = new AssetManager(){
                @Override public synchronized <T> AssetDescriptor<T> load(String file, Class<T> type, AssetLoaderParameters<T> parameter){
                    return new AssetDescriptor<>(file, type, parameter);
                }
            };
            Vars.ui = new UI(){
                @Override public void showLabel(String text, int id, float duration, float x, float y, int flags){
                    if(text == null) super.showLabel(text, id, duration, x, y, flags);
                    tell("label", text, id, shown(duration), shown(x), shown(y), flags);
                }
            };
            Vars.ui.loadfrag = new LoadingFragment(){
                @Override public void hide(){ tell("hide"); }
            };
            Vars.ui.hudfrag = new HudFragment(){
                @Override public void setHudText(String text){ tell("setHudText", text); }
                @Override public void toggleHudText(boolean shown){ tell("toggleHudText", shown); }
                @Override public void showToast(arc.scene.style.Drawable icon, String text){
                    try{
                        tell("showToast", named(icon), text);
                    }catch(Exception e){
                        throw new RuntimeException(e);
                    }
                }
            };
            Core.input = new MockInput(){
                @Override public void getTextInput(TextInput i){
                    tell("getTextInput", i.title, i.message, i.text, i.numeric, i.maxLength, i.allowEmpty, i.multiline);
                    i.accepted.get("typed");
                    i.canceled.run();
                }
            };
            build.get(root);
        };
        c.ops.put("tap", n -> order[(int)n % count].fireClick());
        c.ops.put("focus", n -> tell(Core.scene.setKeyboardFocus(order[(int)n % count])));
        c.ops.put("key", n -> {
            tell(Core.scene.keyDown(KeyCode.all[(int)n]));
            Core.scene.keyUp(KeyCode.all[(int)n]);
        });
        c.ops.put("type", n -> tell(Core.scene.keyTyped((char)n)));
        c.ops.put("state", n -> Vars.state.set(State.values()[(int)n]));
        c.ops.put("role", n -> role = (int)n);
        c.ops.put("mobile", n -> Vars.mobile = n > 0);
        c.ops.put("hud", n -> Vars.ui.hudfrag.shown = n > 0);
        c.ops.put("info", n -> info.visible = n > 0);
        c.ops.put("do", n -> {
            act.get(n);
            tell(Vars.ui.hasAnnouncement());
        });
        c.steps = steps;
        return c;
    }

    static class Client extends NetClient{
        @Override public void addRemovedEntity(int id){ tell("removed", id); }
    }

    /** The labels in the world: shown, told of again, taken away, and gone by themselves. */
    static Case labels(){
        Floatc act = n -> {
            UI ui = Vars.ui;
            switch((int)n){
                case 0 -> ui.showLabel("abc", -1, 0.05f, 1.5f, 2f, 3);
                case 1 -> ui.showLabel("a", 5, 0.05f, 3f, -4f, 0);
                case 2 -> ui.showLabel("b", 5, 0.1f, 7f, 8f, 255);
                case 3 -> ui.showLabel("c", 6, Float.MAX_VALUE, 0f, 1f, 128 | 4);
                case 4 -> ui.showLabel("ab", 6, 0.05f, 0f, 1f, 127);
                case 5 -> ui.showLabel(null, 5, 1f, 0f, 0f, 0);
                case 6 -> ui.showLabel(null, 6, 1f, 0f, 0f, 0);
                case 7 -> ui.showLabel("cab", -1, -1f, 0f, 1f, 300);
                case 8 -> ui.showLabel("", 0, 0f, 0f, 1f, 8);
                case 9 -> Groups.all.update();
                case 10 -> Events.fire(new ResetEvent());
                case 11 -> ui.showLabel("bc", 5, Float.MAX_VALUE, 7f, 8f, 16);
            }
            for(Entityc e : Groups.all) if(e instanceof WorldLabel w)
                tell("[", w.id, shown(w.x), shown(w.y), w.text, w.flags, shown(w.duration), shown(w.fontSize), shown(w.z), w.isAdded(), w.expired != null, "]");
        };
        ArrayList<Object> steps = new ArrayList<>();
        for(int role : new int[]{0, 1, 2}){
            Collections.addAll(steps, "role", role);
            for(int n : new int[]{0, 1, 9, 2, 9, 9, 2, 1, 5, 5, 1, 9, 9, 9, 9, 3, 9, 4, 9, 9, 9, 3, 6, 7, 9, 8, 9, 9, 8, 9, 11, 9, 1, 10, 1, 5, 9, 9, 9, 9, 9}) Collections.addAll(steps, "do", n);
        }
        Case c = stage(root -> {
            Vars.ui = new UI();
            try{
                Vars.netClient = VectorsUiFragments.blank(Client.class);
            }catch(Exception e){
                throw new RuntimeException(e);
            }
            if(Groups.all == null) Groups.init();
            Groups.clear();
        }, act, steps.toArray());
        c.after = () -> {
            Groups.clear();
            Vars.netClient = null;
        };
        return c;
    }

    static final int ENTER = KeyCode.enter.ordinal(), ESCAPE = KeyCode.escape.ordinal(), BACK = KeyCode.back.ordinal();
    static final int PLAYING = State.playing.ordinal(), MENU = State.menu.ordinal();
    static final String LONG = "a b c ab abc cab a b c aab bbc cba a c b abc abc cab bca a b c ab abc cab a b c aab bbc cba";

    static Case boxes(){
        boolean[] gone = {false};
        Runnable ok = () -> tell("yes"), no = () -> tell("no");
        Cons<String> text = s -> tell("[" + s + "]");
        Element[] tipped = {null};
        Floatc act = n -> {
            UI ui = Vars.ui;
            switch((int)n){
                case 0 -> ui.showInfo(LONG);
                case 1 -> ui.showInfoOnHidden("abc", ok);
                case 2 -> ui.showStartupInfo(LONG);
                case 3 -> ui.showErrorMessage(LONG);
                case 4 -> ui.showException(error(new IllegalArgumentException("abc")));
                case 5 -> ui.showException("@key", error(new RuntimeException("a", new IllegalStateException("b", new NullPointerException()))));
                case 6 -> ui.showException("cab", error(new RuntimeException()));
                case 7 -> ui.showText("abc", LONG);
                case 8 -> ui.showText("@key", LONG, Align.left);
                case 9 -> ui.showInfoText("abc", LONG);
                case 10 -> ui.showSmall("abc", "@key");
                case 11 -> ui.showConfirm(LONG, ok);
                case 12 -> ui.showConfirm("abc", LONG, ok);
                case 13 -> ui.showConfirm("abc", "cab", () -> gone[0], ok);
                case 14 -> gone[0] = !gone[0];
                case 15 -> ui.showCustomConfirm("abc", LONG, "a", "@key", ok, no);
                case 16 -> ui.showOkText("abc", LONG, ok);
                case 17 -> ui.showInfoFade("abc");
                case 18 -> ui.showInfoFade("@key", 2f);
                case 19 -> ui.showInfoToast("abc", 2f);
                case 20 -> ui.showInfoPopup("abc", "a", 2f, Align.topLeft, 1, 2, 3, 4);
                case 21 -> ui.showInfoPopup("@key", "a", 1f, Align.bottomRight, 5, 6, 7, 8);
                case 22 -> ui.showInfoPopup("cab", null, 1f, Align.center, 0, 10, 0, 0);
                case 23 -> ui.showInfoPopup(null, "a", 1f, Align.center, 0, 0, 0, 0);
                case 24 -> ui.showInfoPopup("c", "b", 5f, Align.left, 0, 0, 0, 0);
                case 25 -> ui.announce("abc\n@key");
                case 26 -> ui.announce("a", 1f);
                case 27 -> ui.showTextInput("abc", "cab", "ab", text);
                case 28 -> ui.showTextInput("@key", "@key", 3, "", text);
                case 29 -> ui.showTextInput("abc", "a", 4, "12", true, text);
                case 30 -> ui.showTextInput("abc", "a", 5, "a", false, text, no);
                case 31 -> ui.showTextInput("abc", "a", 5, "", false, true, text, no);
                case 32 -> ui.addDescTooltip(tipped[0], null);
                case 33 -> ui.addDescTooltip(tipped[0], "@key");
                case 34 -> {
                    for(arc.scene.event.EventListener l : tipped[0].getListeners()) if(l instanceof Tooltip t){
                        try{
                            Method place = t.getClass().getDeclaredMethod("setContainerPosition", Element.class, float.class, float.class);
                            place.setAccessible(true);
                            place.invoke(t, tipped[0], 3f, 4f);
                        }catch(ReflectiveOperationException e){
                            throw new RuntimeException(e);
                        }
                        Table at = t.getContainer();
                        tell(shown(at.x), shown(at.y), shown(at.originX), shown(at.originY), t.allowMobile);
                    }
                }
                default -> Events.fire(new ResetEvent());
            }
        };
        ArrayList<Object> steps = new ArrayList<>(List.of("act", 0.1, "do", 32, "do", 33, "do", 34, "act", 0.1));
        // each box shown, then closed in each way it can be
        for(int box : new int[]{0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 15, 16}){
            Collections.addAll(steps, "do", box, "act", 0.1, "act", 0.6, "act", 0.1, "draw", 0, "buttons", 0, "act", 0.1, "act", 0.6, "act", 0.1);
            for(int key : new int[]{ENTER, ESCAPE, BACK}) Collections.addAll(steps, "do", box, "act", 0.6, "key", key, "act", 0.6, "act", 0.1, "clear", 0);
            Collections.addAll(steps, "do", box, "act", 0.6, "buttons", 1, "act", 0.6, "act", 0.1, "draw", 0, "clear", 0);
        }
        Collections.addAll(steps, "do", 13, "act", 0.6, "do", 14, "act", 0.1, "act", 0.6, "act", 0.1, "mobile", 1, "do", 11, "act", 0.6, "clear", 0, "do", 15, "act", 0.6, "clear", 0);
        for(int box = 27; box < 32; box++) Collections.addAll(steps, "do", box);
        Collections.addAll(steps, "mobile", 0);
        for(int box = 27; box < 32; box++){
            Collections.addAll(steps, "do", box, "act", 0.1, "act", 0.6, "draw", 0, "key", ENTER, "clear", 0, "do", box, "act", 0.6, "type", (int)'b', "type", (int)'1', "type", (int)'c', "act", 0.1, "buttons", 1, "clear", 0,
                "do", box, "act", 0.6, "buttons", 0, "act", 0.6, "act", 0.1, "do", box, "act", 0.6, "key", ESCAPE, "act", 0.6, "act", 0.1, "clear", 0);
        }
        // what fades: in a menu, in a game, with and without the core's items and the interface
        for(int fade : new int[]{17, 18, 19, 20, 22, 25, 26}){
            Collections.addAll(steps, "state", MENU, "do", fade, "act", 0.1, "act", 0.1, "clear", 0, "state", PLAYING, "do", fade, "act", 0.1, "draw", 0, "act", 0.9, "draw", 0, "act", 0.9, "draw", 0, "act", 0.15, "draw", 0, "act", 1.1, "act", 5, "act", 0.1,
                "info", 0, "do", fade, "act", 0.1, "hud", 0, "act", 0.1, "act", 0.1, "hud", 1, "act", 0.1, "state", MENU, "act", 0.1, "act", 0.1, "info", 1, "clear", 0);
        }
        Collections.addAll(steps, "state", PLAYING, "do", 20, "act", 0.1, "do", 24, "act", 0.1, "do", 21, "act", 0.1, "draw", 0, "do", 23, "act", 0.1, "do", 23, "do", 20, "act", 1.5, "do", 21, "act", 0.8, "act", 0.3, "act", 0.1, "do", 20, "do", 99, "do", 21, "act", 0.1, "do", 23, "act", 0.1);
        Case c = stage(root -> tipped[0] = root.add("abc").get(), act, steps.toArray());
        // presses a dialog's nth button, whatever it is, if one is there
        c.ops.put("buttons", n -> {
            Dialog d = Core.scene.getDialog();
            if(d == null) return;
            int at = 0;
            for(int i = 0; i < count; i++) if(order[i] instanceof Button b && b.isDescendantOf(d) && at++ == (int)n) b.fireClick();
        });
        c.ops.put("clear", n -> {
            for(Element e : Core.scene.root.getChildren().copy()) if(e != Core.scene.root.getChildren().first()) e.remove();
        });
        return c;
    }

    static final String[] SOURCES = {
        "defaults { color: red pad: 2 } label: \"abc\" { id: a pad: 4 } row button: \"ok\" { clicked: done size: 100 } field: \"ab\" { id: f enter: typed } row check: \"c\" { id: k checked: true }",
        "table { id: part background: button label: \"a\" } button: \"b\" { clicked: other }",
        "pane { id: part label: \"a\" row label: \"b\" } image: net-cat { id: i } imageButton { icon: net-cat clicked: icon }",
    };
    static final String[] PARTS = {
        "label: \"new\" { id: n } button: \"cc\" { clicked: inner id: b style: togglet }",
        "image: net-dog slider { id: s min: 1 max: 5 step: 1 defaultValue: 3 }",
    };

    static Case menus(){
        String[][] options = {{"a", "b"}, {}, {"c", null, "@key"}, {"abc"}};
        Floatc act = n -> {
            switch((int)n){
                case 0 -> Menus.menu(0, "abc", LONG, options);
                case 1 -> Menus.menu(1, null, null, null);
                case 2 -> Menus.menu(7, "@key", "a", options);
                case 3 -> Menus.followUpMenu(1, "abc", "cab", options);
                case 4 -> Menus.followUpMenu(1, "c", null, new String[][]{{"a", "b", "c"}});
                case 5 -> Menus.followUpMenu(-1, null, "a", null);
                case 6 -> Menus.hideFollowUpMenu(1);
                case 7 -> Menus.hideFollowUpMenu(5);
                case 8 -> Menus.textInput(1, "abc", "a", 5, "ab", false);
                case 9 -> Menus.textInput(0, null, null, 9, null, true, true);
                case 10 -> Menus.textInput(9, "abc", "a", 5, "ab", false);
                case 11 -> Menus.announce("abc");
                case 12 -> Menus.announce(null);
                case 13 -> Menus.infoMessage("abc");
                case 14 -> Menus.infoMessage(null);
                case 15 -> Menus.infoPopup("abc", "id", 1f, Align.top, 1, 2, 3, 4);
                case 16 -> Menus.infoPopup(null, "id", 1f, Align.top, 1, 2, 3, 4);
                case 17 -> Menus.infoPopup("ab", 1f, Align.left, 1, 2, 3, 4);
                case 18 -> Menus.infoPopupReliable("abc", "id", 1f, Align.top, 1, 2, 3, 4);
                case 19 -> Menus.infoPopupReliable("ab", 1f, Align.left, 1, 2, 3, 4);
                case 20 -> Menus.infoToast("abc", 1f);
                case 21 -> Menus.infoToast(null, 1f);
                case 22 -> Menus.warningToast('a', "abc");
                case 23 -> Menus.warningToast('a' + 0x10000, "abc");
                case 24 -> Menus.warningToast(0x4e00, "abc");
                case 25 -> Menus.warningToast('a', null);
                case 26 -> Menus.openURI("a.b");
                case 27 -> Menus.openURI(null);
                case 28 -> Menus.copyToClipboard("abc");
                case 29 -> Menus.copyToClipboard(null);
                case 30 -> Menus.setHudText("abc");
                case 31 -> Menus.setHudText(null);
                case 32 -> Menus.setHudTextReliable("cab");
                case 33 -> Menus.hideHudText();
                case 34 -> Menus.label("abc", 5, 1f, 2f, 3f, 9);
                case 35 -> Menus.label("abc", 6, 1f, 2f, 3f);
                case 36 -> Menus.label("abc", 1f, 2f, 3f);
                case 37 -> Menus.labelReliable("abc", 5, 1f, 2f, 3f, 9);
                case 38 -> Menus.labelReliable("abc", 6, 1f, 2f, 3f);
                case 39 -> Menus.labelReliable(null, 1f, 2f, 3f);
                case 40 -> Menus.menuChoose(null, 0, 1);
                case 41 -> Menus.textInputResult(null, 0, "a");
                case 42 -> Menus.menuBuilderChoose(null, 0, new MenuResult("a"));
                case 43 -> Menus.menuBuilderChoose(Vars.player, 1, new MenuResult("a"));
                case 44 -> Menus.menuBuilderChoose(Vars.player, 8, new MenuResult(null));
                case 45 -> Menus.menuChoose(Vars.player, -1, 2);
                default -> Menus.removeWorldLabel(3);
            }
        };
        ArrayList<Object> steps = new ArrayList<>(List.of("state", PLAYING, "act", 0.1));
        for(int role = 0; role < 3; role++){
            steps.add("role");
            steps.add(role);
            // the buttons are numbered among the dialog's: each menu once for every one, and once closed by a key
            for(int menu : new int[]{0, 1, 2, 8, 9, 10, 26, 28}) for(int button = 0; button < (role == 0 && menu == 0 ? 5 : 2); button++)
                Collections.addAll(steps, "do", menu, "act", 0.6, "draw", 0, "buttons", button, "act", 0.6, "act", 0.1, "clear", 0);
            for(int menu : new int[]{0, 8, 26}) Collections.addAll(steps, "do", menu, "act", 0.6, "key", ESCAPE, "act", 0.6, "act", 0.1);
        }
        Collections.addAll(steps, "do", 3, "act", 0.1, "act", 0.6, "buttons", 1, "act", 0.1, "do", 4, "act", 0.1, "act", 0.6, "do", 5, "act", 0.6, "do", 6, "act", 0.1, "act", 0.6, "act", 0.1, "do", 6, "do", 7,
            "key", BACK, "act", 0.6, "act", 0.1, "do", 3, "act", 0.6, "state", MENU, "buttons", 2, "act", 0.6, "act", 0.1, "do", 4, "act", 0.6, "key", BACK, "act", 0.6, "act", 0.1, "do", 6, "state", PLAYING, "clear", 0);
        for(int n = 11; n <= 46; n++) if(n != 26 && n != 28) Collections.addAll(steps, "do", n, "act", 0.1, "clear", 0);
        Case c = stage(root -> {}, act, steps.toArray());
        Case box = boxes();
        told = c.told;
        c.ops.put("buttons", box.ops.get("buttons"));
        c.ops.put("clear", box.ops.get("clear"));
        return c;
    }

    static Case builders(Atlas atlas){
        Floatc act = n -> {
            int i = (int)n % 10;
            switch((int)n / 10){
                // id, token, title, hideOnClick, hidePrevious, fillScreen
                case 0 -> Menus.menuBuilder(0, 0x100000002L, "abc", true, true, true, UiDslParser.parse(SOURCES[i]));
                case 1 -> Menus.menuBuilder(1, 7L, null, false, true, false, UiDslParser.parse(SOURCES[i]));
                case 2 -> Menus.menuBuilder(1, 8L, "@key", false, false, true, UiDslParser.parse(SOURCES[i]));
                case 3 -> Menus.menuBuilderUpdate(1, "part", UiDslParser.parse(PARTS[i]));
                case 4 -> Menus.menuBuilderUpdate(1, "i", UiDslParser.parse(PARTS[i]));
                case 5 -> Menus.menuBuilderUpdate(9, "part", UiDslParser.parse(PARTS[i]));
                case 6 -> Menus.hideMenuBuilder(i);
                default -> {
                    String name = i == 0 ? "net-cat" : "net-dog";
                    atlas.absent.remove(name);
                    Events.fire(new TextureStreamEvent(name));
                }
            }
        };
        ArrayList<Object> steps = new ArrayList<>(List.of("state", PLAYING, "role", 2, "act", 0.1));
        for(int button = 0; button < 3; button++) Collections.addAll(steps, "do", 0, "act", 0.1, "act", 0.6, "draw", 0, "buttons", button, "act", 0.6, "act", 0.1);
        for(int menu : new int[]{10, 11, 12, 20, 21}) Collections.addAll(steps, "do", menu, "act", 0.6, "buttons", 0, "act", 0.1, "buttons", 1, "act", 0.6, "act", 0.1, "do", 30, "act", 0.1, "buttons", 1, "draw", 0, "buttons", 0, "act", 0.1);
        Collections.addAll(steps, "do", 11, "act", 0.6, "do", 30, "act", 0.1, "buttons", 0, "buttons", 1, "do", 31, "act", 0.1, "buttons", 1, "do", 40, "do", 50, "do", 12, "act", 0.6, "act", 0.1, "do", 31, "act", 0.1, "draw", 0, "do", 40, "do", 70, "act", 0.1, "draw", 0, "do", 71, "act", 0.1, "draw", 0,
            "do", 61, "act", 0.1, "act", 0.6, "act", 0.1, "do", 61, "do", 65, "do", 70, "role", 0, "do", 11, "act", 0.1, "act", 0.6, "act", 0.1, "role", 1, "do", 10, "act", 0.6, "buttons", 0, "buttons", 1, "key", ESCAPE, "act", 0.6, "act", 0.1);
        Case c = stage(root -> {}, act, steps.toArray());
        Case box = boxes();
        told = c.told;
        c.ops.put("buttons", box.ops.get("buttons"));
        return c;
    }

    static final String[] KINDS = {"table", "pane", "stack", "label", "image", "button", "imageButton", "field", "check", "slider", "space", "buttonTable"};
    static final String[] TEXTS = {"\"a\"", "\"abc cab\"", "\"@key\"", "\"\"", "\"a b c\\nab\""};
    static final String[] IMAGES = {"cat", "button", "cancel", "net-cat", "nowhere", "error", "whiteui"};
    static final String[] ALIGNS = {"center", "top", "bottom", "left", "right", "topLeft", "topRight", "bottomLeft", "botLeft", "bottomRight", "botRight", "middle"};
    static final String[] STYLES = {"cleart", "togglet", "defaultt", "cleari", "clearNonei", "emptyi", "outlineLabel", "techLabel", "defaultLabel", "smallPane", "noBarPane", "nodeField", "areaField", "defaultCheck", "defaultSlider", "squareTogglei", "defaultb", "none", "black6"};
    static final String[] CONDITIONS = {"portrait", "landscape", "\" landscape \"", "\"width > 600\"", "\"width >= 640\"", "\"width < 640\"", "\"height <= 480\"", "\"height  <  480\"", "\"height > 480\"", "\"depth > 1\"", "\"width > a\"", "\"width = 3\"", "\"wide\"", "\"width <= 639.5\""};
    static final String[] SWITCHES = {"grow", "growX", "growY", "fill", "fillX", "fillY", "expand", "expandX", "expandY", "uniform", "uniformX", "uniformY", "disabled"};
    static final String[] FLOATS = {"width", "height", "size", "minWidth", "maxWidth", "minHeight", "maxHeight", "pad", "padTop", "padLeft", "padBottom", "padRight"};
    static final String[] COLORS = {"red", "\"ff8000\"", "\"#11223344\"", "accent", "\"not a color\""};

    static String pick(java.util.Random rand, String[] from){
        return from[rand.nextInt(from.length)];
    }

    static String number(java.util.Random rand, int most){
        return "" + rand.nextInt(most * 4) / 4f;
    }

    /** The properties a cell takes. For a space, a color or an id is an exception of Java's. */
    static void cell(java.util.Random rand, StringBuilder b, boolean colored){
        while(rand.nextInt(5) < 2) b.append(pick(rand, SWITCHES)).append(rand.nextInt(6) == 0 ? ": \"no\" " : ": true ");
        while(rand.nextInt(5) < 2) b.append(pick(rand, FLOATS)).append(": ").append(number(rand, 90)).append(' ');
        if(rand.nextInt(4) == 0) b.append("align: ").append(pick(rand, ALIGNS)).append(' ');
        if(rand.nextInt(6) == 0) b.append("colspan: ").append(1 + rand.nextInt(3)).append(rand.nextBoolean() ? ".75 " : " ");
        if(rand.nextInt(5) == 0 && colored) b.append("color: ").append(pick(rand, COLORS)).append(' ');
    }

    static void body(java.util.Random rand, StringBuilder b, int depth, int[] ids, boolean loose){
        int nodes = 1 + rand.nextInt(depth == 0 ? 6 : 3);
        for(int i = 0; i < nodes; i++){
            if(loose && rand.nextInt(4) == 0) b.append("row ");
            if(loose && rand.nextInt(6) == 0){
                b.append("defaults { ");
                cell(rand, b, false);
                b.append("} ");
            }
            if(loose && rand.nextInt(9) == 0) b.append("background: ").append(pick(rand, IMAGES)).append(" margin: ").append(number(rand, 12)).append(" align: ").append(pick(rand, ALIGNS)).append(' ');
            String kind = pick(rand, KINDS);
            boolean holds = kind.equals("table") || kind.equals("pane") || kind.equals("stack") || kind.equals("buttonTable");
            if(depth > 2 && holds) kind = "label";
            holds &= depth <= 2;
            b.append(kind);
            boolean texted = kind.equals("label") || kind.equals("button") || kind.equals("field") || kind.equals("check") || kind.equals("slider");
            b.append(" { ");
            if(texted && rand.nextInt(8) != 0) b.append("text: ").append(pick(rand, TEXTS)).append(' ');
            if(rand.nextInt(3) != 0 && !kind.equals("space")) b.append("id: e").append(rand.nextInt(5) == 0 ? 0 : ids[0]++).append(' ');
            if(rand.nextInt(6) == 0) b.append("condition: ").append(pick(rand, CONDITIONS)).append(' ');
            if(rand.nextInt(2) == 0) b.append("style: ").append(pick(rand, STYLES)).append(' ');
            switch(kind){
                case "table" -> {
                    if(rand.nextInt(4) == 0) b.append("wrap: true ");
                    if(rand.nextInt(3) == 0) b.append("background: ").append(pick(rand, IMAGES)).append(' ');
                    if(rand.nextInt(3) == 0) b.append("margin: ").append(number(rand, 12)).append(' ');
                }
                case "label" -> {
                    if(rand.nextInt(3) == 0) b.append("wrap: true ");
                    if(rand.nextInt(3) == 0) b.append("labelAlign: ").append(pick(rand, ALIGNS)).append(' ');
                }
                case "image" -> {
                    if(rand.nextInt(6) != 0) b.append(rand.nextInt(4) == 0 ? "icon: " : "region: ").append(pick(rand, IMAGES)).append(' ');
                    if(rand.nextInt(3) == 0) b.append("placeholder: ").append(pick(rand, IMAGES)).append(' ');
                    if(rand.nextInt(3) == 0) b.append("scaling: ").append(pick(rand, new String[]{"fit", "stretch", "none", "bounded", "wrong"})).append(' ');
                }
                case "field" -> {
                    if(rand.nextInt(2) == 0) b.append("hint: \"c\" ");
                    if(rand.nextInt(2) == 0) b.append("maxLength: ").append(pick(rand, new String[]{"2", "3.9", "5000"})).append(' ');
                    if(rand.nextInt(2) == 0) b.append("enter: entered ");
                }
                case "slider" -> {
                    if(rand.nextInt(2) == 0) b.append("min: -").append(number(rand, 5)).append(' ');
                    if(rand.nextInt(2) == 0) b.append("max: ").append(1 + rand.nextInt(9)).append(' ');
                    if(rand.nextInt(2) == 0) b.append("step: 0.25 ");
                    if(rand.nextInt(2) == 0) b.append("defaultValue: ").append(number(rand, 5)).append(' ');
                }
                case "buttonTable" -> {
                    if(rand.nextInt(3) == 0) b.append("margin: ").append(number(rand, 12)).append(' ');
                }
                default -> {}
            }
            if(kind.equals("button") || kind.equals("imageButton")){
                if(rand.nextInt(2) == 0) b.append("icon: ").append(pick(rand, IMAGES)).append(' ');
                if(rand.nextInt(3) == 0) b.append("placeholder: ").append(pick(rand, IMAGES)).append(' ');
            }
            if(kind.toLowerCase().contains("button") || kind.equals("check")){
                if(rand.nextInt(3) == 0) b.append("group: g").append(rand.nextInt(2)).append(' ');
                if(rand.nextInt(3) == 0) b.append("checked: true ");
                if(rand.nextInt(3) != 0) b.append("clicked: c").append(ids[0]).append(' ');
            }
            cell(rand, b, !kind.equals("space"));
            if(holds) body(rand, b, depth + 1, ids, !kind.equals("stack"));
            b.append("} ");
        }
    }

    static Case tree(String source, boolean listens){
        Table at = new Table();
        return stage(root -> {
            root.row();
            root.add(at).grow();
            var built = listens ? UiTreeBuilder.build(at, UiDslParser.parse(source), res -> tell(shown(res))) : UiTreeBuilder.build(at, UiDslParser.parse(source));
            // read at the first step
            at.userObject = built;
        }, n -> {
            var built = (UiTreeBuilder.BuildResult)at.userObject;
            for(var entry : built.idElements) tell(entry.key, entry.value == null ? "none" : Structs.indexOf(order, entry.value));
            for(var entry : built.images) tell(entry.key, entry.value.size, Structs.indexOf(order, entry.value.first()));
        }, "do", 0, "act", 0.1, "draw", 0, "press", 0, "press", 1, "press", 2, "act", 0.1, "enter", 0, "slide", 2);
    }

    static void trees(StringJoiner out) throws Exception{
        java.util.Random rand = new java.util.Random(77);
        StringJoiner all = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 90; i++){
            StringBuilder b = new StringBuilder();
            body(rand, b, 0, new int[]{1}, true);
            String source = b.toString();
            Case c = tree(source, i % 9 != 8);
            c.ops.put("press", n -> {
                int at = 0;
                for(int k = 0; k < count; k++) if(order[k] instanceof Button button && at++ == (int)n) button.fireClick();
            });
            c.ops.put("enter", n -> {
                for(int k = 0; k < count; k++) if(order[k] instanceof TextField field && field.getListeners().size > 1){
                    Core.scene.setKeyboardFocus(field);
                    try{
                        tell(Core.scene.keyDown(KeyCode.enter));
                    }catch(NullPointerException e){
                        tell("no listener");
                    }
                    return;
                }
            });
            c.ops.put("slide", n -> {
                for(int k = 0; k < count; k++) if(order[k] instanceof Slider slider) slider.setValue(n);
                Core.scene.act(0.1f);
            });
            all.add("[" + str(source) + ", " + (i % 9 != 8) + ", " + play(c) + "]");
        }
        out.add("\"trees\": " + all);
    }

    static Case loading(){
        float[] progress = {0.25f};
        Case c = stage(root -> {
            Vars.ui.loadfrag = new LoadingFragment();
            Vars.ui.loadfrag.build(Core.scene.root);
        }, n -> {
            var load = Vars.ui.loadfrag;
            switch((int)n){
                case 0 -> load.show();
                case 1 -> load.show("abc");
                case 2 -> load.setProgress(() -> progress[0]);
                case 3 -> load.setProgress(0.555f);
                case 4 -> load.setProgress(0.999f);
                case 5 -> load.showProgressBar();
                case 6 -> load.snapProgress();
                case 7 -> load.setButton(() -> tell("cancelled"));
                case 8 -> load.setText("cab");
                case 9 -> load.setText("@key", Color.scarlet);
                case 10 -> load.hide();
                case 11 -> load.toFront();
                case 12 -> progress[0] = 0.75f;
                default -> Core.scene.add(new Element());
            }
            tell(load.shown(), load.showingProgress(), Core.scene.getKeyboardFocus() != null);
        }, "act", 0.1, "draw", 0, "do", 0, "act", 0.1, "draw", 0, "press", 0, "do", 2, "act", 0.1, "draw", 0, "do", 12, "act", 0.1, "draw", 0, "do", 6, "act", 0.1, "draw", 0, "do", 3, "act", 0.1, "draw", 0,
            "do", 7, "act", 0.1, "draw", 0, "press", 0, "key", ENTER, "key", ESCAPE, "key", BACK, "do", 9, "act", 0.1, "draw", 0, "do", 8, "do", 13, "do", 11, "do", 13, "do", 10, "act", 0.1, "act", 0.2, "draw", 0, "act", 0.4, "act", 0.1, "draw", 0,
            "do", 1, "act", 0.1, "do", 3, "act", 0.1, "draw", 0, "do", 4, "act", 0.1, "do", 5, "act", 0.1, "draw", 0, "do", 10, "act", 0.2, "do", 0, "act", 0.1, "do", 5, "act", 0.1, "draw", 0);
        c.ops.put("press", n -> {
            for(int k = 0; k < count; k++) if(order[k] instanceof Button button) button.fireClick();
        });
        return c;
    }

    static Case fadeIn(){
        Case c = stage(root -> new FadeInFragment().build(Core.scene.root), n -> {
            for(int i = 0; i < n; i++) Core.scene.act(0.1f);
        }, "draw", 0, "do", 1, "draw", 0, "do", 20, "draw", 0, "do", 17, "draw", 0, "do", 1, "draw", 0, "do", 1, "draw", 0, "do", 1, "draw", 0, "do", 1, "draw", 0);
        return c;
    }

    static void cases(StringJoiner out) throws Exception{
        Atlas atlas = (Atlas)Core.atlas;
        atlas.absent.addAll("cancel", "net-cat", "net-dog", "nowhere");
        for(int i = 0; i < 2; i++){
            int id = i;
            Menus.registerMenu((player, option) -> tell("menu", id, shown(player), option));
            Menus.registerTextInput((player, text) -> tell("text", id, shown(player), text));
            Menus.registerMenuBuilder((player, result) -> tell("builder", id, shown(player), shown(result)));
        }
        Events.on(MenuOptionChooseEvent.class, e -> tell("event", shown(e.player), e.menuId, e.option));
        Events.on(TextInputEvent.class, e -> tell("event", shown(e.player), e.textInputId, e.text));
        Events.on(MenuBuilderOptionChooseEvent.class, e -> tell("event", shown(e.player), e.menuId, shown(e.result)));
        Core.app = (Application)Proxy.newProxyInstance(VectorsUiMenus.class.getClassLoader(), new Class<?>[]{Application.class}, (self, method, args) -> {
            if(method.getName().equals("openURI") || method.getName().equals("setClipboardText")){
                tell(method.getName(), args[0]);
                return method.getName().equals("openURI") ? true : null;
            }
            return method.invoke(app, args);
        });
        StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}");
        cases.add("\"boxes\": " + play(boxes()));
        cases.add("\"labels\": " + play(labels()));
        cases.add("\"menus\": " + play(menus()));
        cases.add("\"builders\": " + play(builders(atlas)));
        atlas.absent.addAll("net-cat", "net-dog");
        cases.add("\"loading\": " + play(loading()));
        cases.add("\"fadeIn\": " + play(fadeIn()));
        out.add("\"cases\": " + cases);
        trees(out);
        Core.app = app;
    }

    @Test
    public void write() throws Exception{
        record("uimenus", ObjectMap.of("key", "bca", "ok", "ok", "cancel", "a", "confirm", "b", "error.title", "c", "details", "abc", "loading", "ab", "linkopen", "a {0} b", "clipboardcopy", "c {0}", "back", "ba"), VectorsUiMenus::cases);
    }
}
