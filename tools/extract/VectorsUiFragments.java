// Rodustry: original file (GPL-3.0).
// The ui lane's vectors for mindustry.ui.fragments' chat, console, player list, performance and main menu fragments, for
// FileChooser and UiHotReload, and for what the loading fragment's vectors leave out. Written to
// RODUSTRY_OUT/vectors/uifragments.json for tests/core/ui/Fragments.spec.luau, in the format of VectorsUiScreens.java:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java \
//     tools/extract/VectorsUiMenus.java tools/extract/VectorsUiFragments.java
//
// The steps are VectorsUiMenus.java's, and: "press" taps a key, by its ordinal, for one act, "scroll" turns the wheel for
// one, "time" runs Time.update so many times, "later" posts what a Timer waits to run, "write" puts one of TEXTS in the first field, "any" lets that field have
// chars that its font hasn't, "nth" clicks the scene's nth button, "mouse" moves the pointer to a 1000th of the number and
// the number's rest, and "on" switches the flag with that number. "wait" lets so many milliseconds pass.
package rodustry;

import arc.*;
import arc.files.*;
import arc.graphics.*;
import arc.func.*;
import arc.input.*;
import arc.math.*;
import arc.mock.*;
import arc.scene.*;
import arc.scene.event.*;
import arc.scene.ui.*;
import arc.scene.ui.layout.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.core.GameState.*;
import mindustry.game.EventType.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.input.*;
import mindustry.mod.*;
import mindustry.net.*;
import mindustry.type.*;
import mindustry.ui.*;
import mindustry.ui.builder.*;
import mindustry.ui.dialogs.*;
import mindustry.ui.fragments.*;
import mindustry.world.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.lang.reflect.*;
import java.nio.*;
import java.util.*;

import static rodustry.VectorsUiMenus.*;
import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;

public class VectorsUiFragments{
    static final String[] TEXTS = {"abc", "", "  a b ", "/t ab", "/t", "5,6 bac", "12, 3 a b", "99,1 c", "4,x a", "clear", "a[red]b", "/a", "3,4", "   ", "a:ok:b", ":a:", "-1,2 b", "é5,6 c", "5 ,6 b", "1,2,3 a"};

    /** Whether the hud, the minimap, the console, the chat and the map editor say they're shown, and what the mods say. */
    static boolean[] flags = new boolean[8];
    static final int HUD = 0, MINIMAP = 1, CONSOLE = 2, CHAT = 3, EDITOR = 4, ERRORS = 5, UPDATE = 6;

    static <T> T blank(Class<T> type) throws Exception{
        Field f = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        f.setAccessible(true);
        return type.cast(((sun.misc.Unsafe)f.get(null)).allocateInstance(type));
    }

    static void set(Object of, Class<?> from, String name, Object value){
        try{
            Field f = from.getDeclaredField(name);
            f.setAccessible(true);
            f.set(of, value);
        }catch(ReflectiveOperationException e){
            throw new RuntimeException(e);
        }
    }

    static class Hud extends HudFragment{
        @Override public boolean shown(){ return flags[HUD]; }
    }
    static class Map extends MinimapFragment{
        @Override public boolean shown(){ return flags[MINIMAP]; }
    }
    static class Commands extends ConsoleFragment{
        @Override public boolean shown(){ return flags[CONSOLE]; }
        @Override public void toggleMobile(){ tell("toggleMobile"); }
    }
    static class Talk extends ChatFragment{
        @Override public boolean shown(){ return flags[CHAT]; }
    }
    static class Code extends Scripts{
        @Override public String runConsole(String text){
            tell("run", text);
            if(text.equals("bad")) throw new IllegalStateException("c");
            return "[a] b";
        }
    }
    static class Modded extends Mods{
        @Override public Scripts getScripts(){
            try{
                return blank(Code.class);
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        }
        @Override public boolean hasContentErrors(){ return flags[ERRORS]; }
    }
    static class Watcher extends DesktopInput{
        @Override public void spectate(Unit unit){ tell("spectate", unit == shownUnit); }
    }
    static Unit shownUnit;

    static float mouseX, mouseY;
    static int[] size = {800, 600}, insets = {0, 0, 0, 0};

    static TextField field(){
        for(int i = 0; i < count; i++) if(order[i] instanceof TextField f) return f;
        return null;
    }

    static void press(KeyCode key, float n){
        if(key != null) Core.input.getKeyboard().keyDown(key);
        else Core.input.getKeyboard().scrolled(0, n);
        Core.scene.act(0.1f);
        if(key != null) Core.input.getKeyboard().keyUp(key);
        Core.input.getKeyboard().postUpdate();
    }

    /** A case with stand-ins for the fragments it isn't about. */
    static Case scene(Cons<Table> build, Floatc act, Object... steps){
        Case c = stage(root -> {
            try{
                Arrays.fill(flags, false);
                flags[HUD] = true;
                mouseX = mouseY = 0;
                size[0] = 800;
                size[1] = 600;
                Core.graphics = new MockGraphics(){
                    @Override public int getWidth(){ return size[0]; }
                    @Override public int getHeight(){ return size[1]; }
                    @Override public int getBackBufferWidth(){ return size[0]; }
                    @Override public int getBackBufferHeight(){ return size[1]; }
                    @Override public float getDeltaTime(){ return 0.25f; }
                    @Override public int[] getSafeInsets(){ return insets; }
                };
                Time.clear();
                // what isn't a time starts it from 0
                float delta = Time.delta;
                Time.delta = Float.POSITIVE_INFINITY;
                Time.update();
                Time.delta = delta;
                for(int i = 0; i < 20; i++) Time.update();
                Core.input = new MockInput(){
                    @Override public int mouseX(){ return (int)mouseX; }
                    @Override public int mouseY(){ return (int)mouseY; }
                    @Override public void getTextInput(TextInput i){
                        tell("getTextInput", i.title, i.message, i.text, i.numeric, i.maxLength, i.allowEmpty, i.multiline);
                        i.accepted.get("ab c");
                        i.canceled.run();
                    }
                    @Override public void setOnscreenKeyboardVisible(boolean visible){ tell("keyboard", visible); }
                };
                Core.settings.put("chatopacity", 60);
                Core.settings.put("console", false);
                Core.settings.put("showperformance", false);
                Core.settings.put("macnotch", false);
                Vars.world = new World();
                Vars.world.tiles = new Tiles(20, 10);
                Vars.mods = blank(Modded.class);
                Vars.platform = new Port();
                Vars.control = blank(Control.class);
                Vars.control.input = blank(Watcher.class);
                Vars.ui.hudfrag = blank(Hud.class);
                Vars.ui.hudfrag.shown = true;
                Vars.ui.minimapfrag = blank(Map.class);
                Vars.ui.consolefrag = blank(Commands.class);
                Vars.ui.chatfrag = blank(Talk.class);
                build.get(root);
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        }, act, steps);
        c.ops.put("press", n -> press(KeyCode.all[(int)n], 0));
        c.ops.put("scroll", n -> press(null, n));
        c.ops.put("time", n -> { for(int i = 0; i < n; i++) Time.update(); });
        // the thread that runs what waits for real time may have posted it already, which is the same
        c.ops.put("later", n -> {
            try{
                Method update = arc.util.Timer.class.getDeclaredMethod("update", long.class, long.class);
                update.setAccessible(true);
                update.invoke(arc.util.Timer.instance(), System.nanoTime() / 1000000 + 100000, 100000L);
            }catch(ReflectiveOperationException e){
                throw new RuntimeException(e);
            }
        });
        c.ops.put("write", n -> {
            field().setText(TEXTS[(int)n]);
            field().setCursorPosition(TEXTS[(int)n].length());
        });
        c.ops.put("cursor", n -> tell(field().getCursorPosition()));
        c.ops.put("any", n -> field().setOnlyFontChars(n == 0));
        c.ops.put("nth", n -> {
            int at = 0;
            for(int i = 0; i < count; i++) if(order[i] instanceof Button b && at++ == (int)n) b.fireClick();
        });
        c.ops.put("mouse", n -> { mouseX = (int)n / 1000; mouseY = (int)n % 1000; });
        c.ops.put("on", n -> flags[(int)n] = !flags[(int)n]);
        c.ops.put("buttons", n -> {
            Dialog d = Core.scene.getDialog();
            if(d == null) return;
            int at = 0;
            for(int i = 0; i < count; i++) if(order[i] instanceof Button b && b.isDescendantOf(d) && at++ == (int)n) b.fireClick();
        });
        c.ops.put("setting", n -> Core.settings.put(new String[]{"console", "showperformance", "macnotch"}[(int)n], !Core.settings.getBool(new String[]{"console", "showperformance", "macnotch"}[(int)n])));
        return c;
    }

    static int key(KeyBind bind){ return bind.value.key.ordinal(); }

    static Case chat(boolean mobile){
        ChatFragment[] chat = {null};
        int enter = key(Binding.chat), prev = key(Binding.chatHistoryPrev), next = key(Binding.chatHistoryNext), mode = key(Binding.chatMode), console = key(Binding.console);
        String[] says = {"abc", "a b c ab abc cab a b c aab bbc cba a c b abc abc cab bca a b c ab abc cab", "a[red]b[]c", null, "cc"};
        Floatc act = n -> {
            switch((int)n){
                case 0, 1, 2, 3, 4 -> chat[0].addMessage(says[(int)n]);
                case 5 -> chat[0].clearMessages();
                case 6 -> chat[0].toggle();
                case 7 -> chat[0].hide();
                case 8 -> Vars.player.admin = !Vars.player.admin;
                case 9 -> tell(chat[0].shown());
                case 10 -> chat[0].nextMode();
                case 11 -> Core.scene.setKeyboardFocus(new Element());
                case 12 -> Core.scene.setKeyboardFocus(new TextField("a"));
                case 13 -> Core.scene.setKeyboardFocus(null);
                case 14 -> Core.scene.marginBottom = 7f;
                case 15 -> Time.delta = 90f;
                case 16 -> Time.delta = 1.5f;
            }
        };
        ArrayList<Object> steps = new ArrayList<>(List.of("act", 0.1, "draw", 0, "do", 0, "act", 0.1, "draw", 0, "press", enter, "role", 2, "draw", 0, "act", 0.1, "on", HUD, "act", 0.1, "on", HUD, "act", 0.1, "do", 0, "draw", 0, "do", 15));
        for(int i = 0; i < 10; i++) Collections.addAll(steps, "draw", 0);
        Collections.addAll(steps, "do", 16);
        // what the messages fade to, as more come in
        Collections.addAll(steps, "do", 1, "draw", 0, "do", 2, "do", 3, "do", 4, "draw", 0, "do", 14);
        for(int i = 0; i < 130; i++) Collections.addAll(steps, "draw", 0);
        Collections.addAll(steps, "do", 6, "do", 9, "act", 0.1, "draw", 0, "act", 0.1, "draw", 0, "scroll", 2);
        for(int i = 0; i < 12; i++) Collections.addAll(steps, "do", i % 5);
        Collections.addAll(steps, "draw", 0, "scroll", -1, "draw", 0, "scroll", 3, "draw", 0, "do", 0, "draw", 0, "do", 4, "scroll", 100, "draw", 0, "scroll", -2.5, "scroll", 0.7, "draw", 0);
        // messages sent, and the ones before them called back
        for(int any = 0; any < 2; any++){
            Collections.addAll(steps, "any", any);
            for(int text = 0; text < TEXTS.length; text++) Collections.addAll(steps, "write", text, "press", enter, "later", 0, "act", 0.1, "press", enter, "act", 0.1);
            for(int k : new int[]{prev, prev, prev, next, prev, mode, prev, prev, mode, mode, next, next, next, next, next}) Collections.addAll(steps, "press", k, "cursor", 0);
            Collections.addAll(steps, "write", 0, "press", prev, "press", next, "do", 8, "press", mode, "press", mode, "cursor", 0, "press", mode, "do", 8, "press", mode, "press", mode, "write", 3, "press", mode, "press", mode, "write", 0, "press", mode, "do", 10, "do", 7, "act", 0.1, "draw", 0, "do", 6);
        }
        // an icon's name between two colons
        for(String typed : new String[]{":", ":ok:", "a:ok:b", ":x:", "::", "a:ok", "ok:star:star:", "\u00e9:ok:"}){
            Collections.addAll(steps, "write", 1);
            for(char ch : typed.toCharArray()) Collections.addAll(steps, "type", (int)ch);
            Collections.addAll(steps, "cursor", 0);
        }
        Collections.addAll(steps, "write", 0, "press", prev, "do", 7, "act", 0.1);
        // when the key is another's
        for(int n : new int[]{11, 12}) Collections.addAll(steps, "do", n, "press", enter, "do", 9, "do", 13, "press", enter, "press", enter, "do", 9, "later", 0, "act", 0.1, "do", 7, "on", MINIMAP, "do", n, "press", enter, "do", 9, "do", 13, "act", 0.1, "do", 7, "act", 0.1, "on", MINIMAP);
        Collections.addAll(steps, "on", CONSOLE, "press", enter, "do", 9, "on", CONSOLE, "press", enter, "do", 9, "act", 0.1, "role", 0, "act", 0.1, "do", 9, "do", 5, "act", 0.1, "role", 1, "do", 2, "act", 0.1, "draw", 0);
        return scene(root -> {
            Vars.mobile = mobile;
            (chat[0] = Vars.ui.chatfrag = new ChatFragment()).build(null);
        }, act, steps.toArray());
    }

    static Case console(boolean mobile){
        ConsoleFragment[] frag = {null};
        int enter = key(Binding.chat), prev = key(Binding.chatHistoryPrev), next = key(Binding.chatHistoryNext), open = key(Binding.console);
        String[] says = {"abc", "a b c ab abc cab a b c aab bbc cba a c b abc abc cab bca a b c ab abc cab a b c aab bbc cba a c b abc abc", "a[red]b"};
        Floatc act = n -> {
            switch((int)n){
                case 0, 1, 2 -> frag[0].addMessage(says[(int)n]);
                case 3 -> frag[0].clearMessages();
                case 4 -> frag[0].toggle();
                case 5 -> frag[0].hide();
                case 6 -> frag[0].close();
                case 7 -> frag[0].toggleMobile();
                case 8 -> tell(frag[0].open(), frag[0].shown());
                case 9 -> Core.scene.setKeyboardFocus(new TextField("a"));
                case 10 -> Core.scene.setKeyboardFocus(new Element());
                case 11 -> Core.scene.setKeyboardFocus(null);
                case 12 -> Core.scene.marginBottom = 7f;
                case 13 -> Core.scene.root.addChild(new Element());
                case 14 -> chosen.handleChooseResult(new Source("a.js", "good"));
                case 15 -> chosen.handleChooseResult(new Source("a.js", "bad"));
                case 16 -> tell(Core.scene.getKeyboardFocus() == null, Core.scene.getKeyboardFocus() == field());
            }
        };
        ArrayList<Object> steps = new ArrayList<>(List.of("act", 0.1, "draw", 0, "do", 0, "press", open, "do", 8, "press", enter, "setting", 0, "do", 13, "press", open, "act", 0.1, "do", 8, "draw", 0, "act", 0.1, "draw", 0, "do", 1, "do", 2, "do", 12, "draw", 0));
        for(int i = 0; i < 33; i++) Collections.addAll(steps, "do", i % 3 / 2);
        Collections.addAll(steps, "draw", 0, "scroll", 2, "draw", 0, "scroll", 100, "draw", 0, "scroll", -3.5, "draw", 0, "press", open, "do", 8, "act", 0.1, "draw", 0, "press", open, "do", 8, "act", 0.1);
        if(mobile){
            for(int i = 0; i < 5; i++) Collections.addAll(steps, "nth", i, "act", 0.1, "draw", 0);
            Collections.addAll(steps, "do", 14, "do", 15, "do", 7, "do", 8, "act", 0.1, "do", 3, "act", 0.1, "nth", 1, "nth", 2, "act", 0.1, "do", 0, "act", 0.1, "nth", 1, "act", 0.1, "nth", 1, "nth", 2, "act", 0.1, "do", 7, "do", 8, "act", 0.1);
        }else{
            for(int any = 0; any < 2; any++){
                Collections.addAll(steps, "do", 3, "any", any);
                for(int text : new int[]{0, 0, 1, 2, 10, 13, 14, 3}) Collections.addAll(steps, "write", text, "do", 4, "do", 8, "act", 0.1, "do", 4, "act", 0.1);
                for(int k : new int[]{prev, prev, prev, prev, prev, next, next, prev, next, next, next, next}) Collections.addAll(steps, "press", k, "cursor", 0);
                Collections.addAll(steps, "write", 9, "press", enter, "do", 8, "press", enter, "do", 8, "press", prev, "draw", 0);
            }
            Collections.addAll(steps, "do", 5, "do", 8, "act", 0.1, "draw", 0, "do", 6, "do", 8, "act", 0.1);
            // when the key is another's
            for(int n : new int[]{9, 10}) Collections.addAll(steps, "do", n, "press", open, "do", 8, "press", enter, "do", 8, "do", 11, "do", 6, "act", 0.1);
            Collections.addAll(steps, "press", open, "do", 16, "do", 10, "press", open, "do", 8, "do", 16, "press", open, "do", 16, "press", open, "do", 8, "do", 16, "do", 11);
            Collections.addAll(steps, "on", CHAT, "press", open, "do", 8, "on", CHAT, "press", open, "do", 8, "setting", 0, "press", enter, "press", open, "do", 8, "press", open, "do", 8);
        }
        return scene(root -> {
            Vars.mobile = mobile;
            (frag[0] = Vars.ui.consolefrag = new ConsoleFragment()).build(null);
        }, act, steps.toArray());
    }

    static Player player(String name, Team team, boolean admin, int color, boolean connected){
        Player p = Player.create();
        p.name = name;
        p.team(team);
        p.admin = admin;
        p.color.set(color);
        if(connected) p.con = new NetConnection("a"){
            { uuid = "id of " + name; usid = "us of " + name; }
            @Override public void send(Object object, boolean reliable){}
            @Override public void close(){}
        };
        return p;
    }

    static Case players(boolean mobile){
        PlayerListFragment[] list = {null};
        Player[] all = new Player[5];
        Floatc act = n -> {
            Rules rules = Vars.state.rules;
            switch((int)n){
                case 0 -> list[0].toggle();
                case 1 -> rules.pvp = !rules.pvp;
                case 2 -> rules.infiniteResources = !rules.infiniteResources;
                case 3 -> rules.fog = !rules.fog;
                case 4 -> rules.sector = rules.sector == null ? blankSector() : null;
                case 5 -> all[0].admin = !all[0].admin;
                case 6 -> { for(Player p : all) if(!p.isAdded()) Groups.player.add(p); }
                case 7 -> Groups.player.clear();
                case 8 -> Groups.player.add(all[0]);
                case 9 -> all[4].con = null;
                case 10 -> { // taps the players' icons
                    for(Player p : all) if(Core.scene.find(p.name) != null) pointer(Core.scene.find(p.name), InputEvent.InputEventType.touchDown);
                }
                case 11 -> { for(Player p : all) if(Core.scene.find(p.name) != null) pointer(Core.scene.find(p.name), InputEvent.InputEventType.enter); }
                case 12 -> tell(all[1].admin, all[2].admin, all[3].admin, Vars.netServer.admins.isAdmin("id of ab", "us of ab"));
                case 13 -> Core.scene.setKeyboardFocus(Core.scene.find("search"));
                case 14 -> all[3].team(Team.sharded);
            }
        };
        ArrayList<Object> steps = new ArrayList<>(List.of("act", 0.1, "do", 0, "act", 0.1, "state", PLAYING, "do", 0, "act", 0.1, "role", 2, "do", 0, "act", 0.1, "draw", 0, "do", 8, "time", 20, "act", 0.1, "do", 6, "time", 10, "act", 0.1, "time", 30, "act", 0.1, "draw", 0, "do", 11, "draw", 0, "do", 10, "act", 0.1, "draw", 0));
        if(mobile) return finish(mobile, list, all, act, steps);
        for(int c : new int[]{'b', 'c', 'x', 8}) Collections.addAll(steps, "do", 13, "type", c, "act", 0.1);
        Collections.addAll(steps, "do", 0, "do", 0, "act", 0.1);
        // as a client that is an admin or isn't, in a game that lets teams be switched or doesn't, then as the server
        for(int role : new int[]{2, 1}) for(int rule : new int[]{-1, 1, 2, 4, 3, 5, 1, 2, 4, 3, 1}){
            if(rule >= 0) steps.addAll(List.of("do", rule));
            Collections.addAll(steps, "role", role, "do", 0, "do", 0, "act", 0.1, "do", 10, "act", 0.1, "draw", 0, "clear", 0);
        }
        Collections.addAll(steps, "do", 5, "do", 2);
        for(int role : new int[]{2, 1}){
            Collections.addAll(steps, "role", role, "do", 0, "do", 0, "act", 0.1);
            // a server would act on what is asked of it, so there only an admin is made
            for(int user = 0; user < 5; user++) for(int button = 0; button < 6; button++) if(role == 2 || button != 2) Collections.addAll(steps, "nth", user, "act", 0.1, "act", 0.6, "buttons", button, "act", 0.1, "act", 0.6, "act", 0.1, "buttons", role == 2 || button == 4 ? 1 : 9, "act", 0.1, "act", 0.6, "act", 0.1, "do", 12, "clear", 0);
        }
        Collections.addAll(steps, "do", 5, "do", 14, "role", 2, "do", 0, "do", 0, "act", 0.1);
        for(int user = 0; user < 5; user++) Collections.addAll(steps, "nth", user, "act", 0.1, "act", 0.6, "write", 0, "act", 0.1, "clear", 0);
        Collections.addAll(steps, "role", 1, "do", 9, "do", 0, "do", 0, "act", 0.1, "draw", 0, "do", 7, "do", 0, "do", 0, "act", 0.1);
        for(int i = 0; i < 9; i++) Collections.addAll(steps, "nth", i, "act", 0.1);
        return finish(mobile, list, all, act, steps);
    }

    static Sector blankSector(){
        try{
            return blank(Sector.class);
        }catch(Exception e){
            throw new RuntimeException(e);
        }
    }

    static Case finish(boolean mobile, PlayerListFragment[] list, Player[] all, Floatc act, ArrayList<Object> steps){
        Case c = scene(root -> {
            Vars.mobile = mobile;
            Groups.player.clear();
            UnitTypes.alpha.uiIcon = Core.atlas.find("unit-alpha-ui");
            UnitTypes.dagger.uiIcon = Core.atlas.find("unit-dagger-ui");
            Vars.netServer = new NetServer();
            all[0] = Vars.player;
            all[0].name = "a b";
            all[1] = player("ab", Team.crux, true, 0x11223344, true);
            all[2] = player("b[red]C", Team.sharded, false, 0xff8000ff, true);
            all[3] = player("cab", Team.crux, false, 0x000000ff, true);
            all[4] = player("abc", Team.sharded, true, 0xffffffff, true);
            for(int i = 0; i < 5; i++) all[i].id = 70 + i;
            shownUnit = UnitTypes.dagger.create(Team.sharded);
            // a unit that isn't in the world counts as dead
            for(Class<?> type = shownUnit.getClass(); type != Object.class; type = type.getSuperclass()){
                for(Field f : type.getDeclaredFields()) if(f.getName().equals("added")) set(shownUnit, type, "added", true);
            }
            set(all[2], Player.class, "unit", shownUnit);
            Vars.ui.bans = null;
            try{
                Vars.ui.bans = blank(Bans.class);
                Vars.ui.admins = blank(Admins.class);
            }catch(Exception e){
                throw new RuntimeException(e);
            }
            list[0] = new PlayerListFragment();
            list[0].build(Core.scene.root);
        }, act, steps.toArray());
        // keeps the list, and takes away the boxes over it
        c.ops.put("check", n -> ((Button)Core.scene.find("becheck")).fireClick());
        c.ops.put("clear", n -> { for(Element e : Core.scene.root.getChildren().copy()) if(Core.scene.root.getChildren().indexOf(e) > 1) e.remove(); });
        return c;
    }

    static class Bans extends BansDialog{
        @Override public Dialog show(){ tell("bans"); return this; }
    }
    static class Admins extends AdminsDialog{
        @Override public Dialog show(){ tell("admins"); return this; }
    }

    static Case performance(){
        Floatc act = n -> {
            for(PerfCounter counter : PerfCounter.all){
                set(counter, PerfCounter.class, "refreshValue", n == 0 ? 0f : counter.ordinal() * 1.37f + n);
                set(counter, PerfCounter.class, "valueRefreshTime", Time.millis() + 1000000000L);
            }
        };
        ArrayList<Object> steps = new ArrayList<>(List.of("do", 1, "act", 0.1, "draw", 0, "setting", 1, "act", 0.1, "act", 0.1, "draw", 0));
        for(int x = 0; x < 520; x += 37) Collections.addAll(steps, "mouse", x * 1000 + 560, "draw", 0);
        Collections.addAll(steps, "mouse", 100300, "draw", 0, "mouse", 100598, "draw", 0, "mouse", 100001, "do", 50, "act", 0.1, "act", 0.1, "draw", 0, "mouse", 100560, "draw", 0, "do", 0, "act", 0.1, "act", 0.1, "draw", 0, "setting", 1, "act", 0.1, "draw", 0);
        return scene(root -> new PerformanceFragment().build(Core.scene.root), act, steps.toArray());
    }

    /** A file of this repository, wherever Gradle runs the test. */
    static java.io.File root(String path){
        java.io.File folder = new java.io.File("").getAbsoluteFile();
        while(!new java.io.File(folder, path).exists()) folder = folder.getParentFile();
        return new java.io.File(folder, path);
    }

    /** GL that says all is well with what a menu's world is kept in. */
    static class Willing extends MockGL20{
        @Override public int glCheckFramebufferStatus(int target){ return GL20.GL_FRAMEBUFFER_COMPLETE; }
        @Override public void glGetShaderiv(int shader, int name, IntBuffer params){ params.put(0, 1); }
        @Override public void glGetProgramiv(int program, int name, IntBuffer params){ params.put(0, name == GL20.GL_LINK_STATUS ? 1 : 0); }
        @Override public String glGetShaderInfoLog(int shader){ return ""; }
        @Override public String glGetProgramInfoLog(int program){ return ""; }
        @Override public int glCreateShader(int type){ return 1; }
        @Override public int glCreateProgram(){ return 1; }
    }
    static class Backdrop extends mindustry.graphics.MenuRenderer{
        @Override public void render(){ tell("render"); }
    }
    static class Port implements Platform{
        @Override public void openWorkshop(){ tell("openWorkshop"); }
        @Override public void shareFile(Fi file){ tell("shareFile", file.name()); }
        @Override public void showFileChooser(FileChooser.FileChooserParams p){
            tell("showFileChooser", p.open, p.allowMultiple, p.title, p.fileName, String.join("|", p.extensions), p.handler != null, p.multipleHandler != null);
            chosen = p;
        }
    }
    static FileChooser.FileChooserParams chosen;

    static final String[] DIALOGS = {"planet", "join", "custom", "load", "schematics", "database", "about", "maps", "mods", "settings", "discord", "editor"};

    static class Updates extends BeControl{
        @Override public boolean active(){ return Vars.steam; }
        @Override public boolean isUpdateAvailable(){ return flags[UPDATE]; }
        @Override public void checkUpdate(Boolc done){
            tell("checkUpdate");
            done.get(flags[UPDATE]);
        }
    }

    static Case menu(boolean mobile, boolean ios, boolean steam, int customs){
        MenuFragment[] frag = {null};
        Floatc act = n -> {
            switch((int)n){
                case 0 -> Core.scene.marginLeft = 11f;
                case 1 -> Core.scene.marginRight = 12f;
                case 2 -> Core.scene.marginBottom = 13f;
                case 3 -> Core.scene.marginTop = 14f;
                case 4, 5, 6 -> {
                    size[0] = n == 4 ? 500 : n == 5 ? 900 : 60;
                    size[1] = n == 4 ? 700 : 450;
                    Core.scene.resize(size[0], size[1]);
                    Events.fire(new ResizeEvent());
                }
            }
        };
        ArrayList<Object> steps = new ArrayList<>(List.of("act", 0.1, "draw", 0, "setting", 2, "draw", 0, "setting", 2, "setting", 0, "act", 0.1, "on", CONSOLE, "act", 0.1, "draw", 0, "on", CONSOLE, "on", EDITOR, "act", 0.1, "draw", 0, "on", EDITOR, "act", 0.1));
        for(int m = 0; m < 4; m++) Collections.addAll(steps, "do", m, "draw", 0);
        for(int i = 0; i < 17; i++) Collections.addAll(steps, "nth", i, "act", 0.1);
        // through a submenu, and shut in the middle of its fade
        Collections.addAll(steps, "nth", 0, "act", 0.1, "act", 0.1, "draw", 0, "nth", 0, "act", 0.05, "act", 0.1, "act", 0.3, "act", 0.1, "nth", 0, "act", 0.1, "nth", 1, "act", 0.1, "act", 0.1);
        for(int i = 6; i < 13; i++) Collections.addAll(steps, "nth", 1, "act", 0.05, "nth", i, "act", 0.05);
        Collections.addAll(steps, "do", 4, "act", 0.1, "act", 0.1, "draw", 0, "on", ERRORS);
        for(int i = 0; i < 12; i++) Collections.addAll(steps, "nth", i, "act", 0.1, "act", 0.6, "clear", 0);
        Collections.addAll(steps, "do", 5, "act", 0.1, "act", 0.1, "draw", 0, "do", 6, "draw", 0, "do", 5, "act", 0.1);
        // whether there is a newer version
        if(steam) Collections.addAll(steps, "check", 0, "act", 0.1, "clear", 0, "on", UPDATE, "act", 0.1, "draw", 0, "check", 0, "act", 0.1);
        Case c = scene(root -> {
            Vars.mobile = mobile;
            Vars.ios = ios;
            Vars.steam = steam;
            Version.build = steam ? 160 : -1;
            Version.revision = steam ? 8 : 0;
            Version.modifier = "abc";
            Version.type = "official";
            Events.clear();
            Application under = app;
            Core.app = (Application)Proxy.newProxyInstance(Application.class.getClassLoader(), new Class<?>[]{Application.class}, (self, method, args) -> {
                if(method.getName().equals("exit")){
                    tell("exit");
                    return null;
                }
                return method.isDefault() && !method.getName().equals("post") ? InvocationHandler.invokeDefault(self, method, args) : method.invoke(under, args);
            });
            try{
                for(String name : DIALOGS){
                    Field f = UI.class.getField(name);
                    f.set(Vars.ui, blank(shown(name)));
                }
                // MenuRenderer has its own vectors. This one is drawn by another atlas and then left alone.
                arc.graphics.g2d.TextureAtlas atlas = Core.atlas;
                GL20 gl = Core.gl20;
                World world = Vars.world;
                System.load(root("upstream/arc/natives/natives-desktop/libs/libarc" + (System.getProperty("os.arch").equals("aarch64") ? "arm" : "") + "64.so").getPath());
                Core.gl = Core.gl20 = new Willing();
                Core.atlas = new Atlas();
                Mathf.rand.setSeed(3);
                for(Block b : Vars.content.blocks()) if(b instanceof mindustry.world.blocks.environment.Floor || b instanceof mindustry.world.blocks.environment.Prop){
                    b.loadIcon();
                    b.load();
                }
                Vars.becontrol = blank(Updates.class);
                Vars.ui.loadfrag = new LoadingFragment(){
                    @Override public void show(){ tell("loading"); }
                    @Override public void hide(){ tell("hide"); }
                };
                frag[0] = new MenuFragment();
                Drawable3 custom = new Drawable3(frag[0], customs);
                custom.add();
                frag[0].build(Core.scene.root);
                Core.atlas = atlas;
                Core.gl = Core.gl20 = gl;
                Vars.world = world;
                set(frag[0], MenuFragment.class, "renderer", blank(Backdrop.class));
                VectorsUiMenus.told.setLength(0);
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        }, act, steps.toArray());
        c.ops.put("check", n -> ((Button)Core.scene.find("becheck")).fireClick());
        c.ops.put("clear", n -> { for(Element e : Core.scene.root.getChildren().copy()) if(e instanceof Dialog) e.remove(); });
        c.after = () -> {
            Core.app = app;
            Vars.ios = Vars.steam = false;
            Vars.becontrol = null;
            Events.clear();
        };
        return c;
    }

    /** Adds the menu's custom buttons in each of the ways there are. */
    record Drawable3(MenuFragment frag, int customs){
        void add(){
            for(int i = 0; i < customs; i++){
                int n = i;
                switch(i % 4){
                    case 0 -> frag.addButton("a", Icon.cancel, () -> tell("custom", n));
                    case 1 -> frag.addButton("b", () -> tell("custom", n));
                    case 2 -> frag.addButton(new MenuFragment.MenuButton("c", Icon.ok, () -> tell("custom", n), new MenuFragment.MenuButton("d", Icon.ok, () -> tell("sub", n))));
                    default -> frag.addButton(new MenuFragment.MenuButton("ab", Icon.ok, () -> tell("custom", n), new MenuFragment.MenuButton[0]));
                }
            }
        }
    }

    static Class<?> shown(String name){
        return switch(name){
            case "planet" -> Planet.class;
            case "join" -> Join.class;
            case "custom" -> Custom.class;
            case "load" -> Load.class;
            case "schematics" -> Schemes.class;
            case "database" -> Base.class;
            case "about" -> About.class;
            case "maps" -> Maps2.class;
            case "mods" -> ModList.class;
            case "settings" -> Settings2.class;
            case "discord" -> Discord.class;
            default -> Edit.class;
        };
    }
    static class Planet extends PlanetDialog{ @Override public Dialog show(){ tell("planet"); return this; } }
    static class Join extends JoinDialog{ @Override public Dialog show(){ tell("join"); return this; } }
    static class Custom extends CustomGameDialog{ @Override public Dialog show(){ tell("custom"); return this; } }
    static class Load extends LoadDialog{ @Override public Dialog show(){ tell("load"); return this; } }
    static class Schemes extends SchematicsDialog{ @Override public Dialog show(){ tell("schematics"); return this; } }
    static class Base extends DatabaseDialog{ @Override public Dialog show(){ tell("database"); return this; } }
    static class About extends AboutDialog{ @Override public Dialog show(){ tell("about"); return this; } }
    static class Maps2 extends EditorMapsDialog{ @Override public Dialog show(){ tell("maps"); return this; } }
    static class ModList extends ModsDialog{ @Override public Dialog show(){ tell("mods"); return this; } }
    static class Settings2 extends SettingsMenuDialog{ @Override public Dialog show(){ tell("settings"); return this; } }
    static class Discord extends DiscordDialog{ @Override public Dialog show(){ tell("discord"); return this; } }
    static class Edit extends mindustry.editor.MapEditorDialog{ @Override public boolean isShown(){ return flags[EDITOR]; } }

    /** A file whose text and time are the case's. */
    static class Source extends Fi{
        String text;
        long at = 5;
        Source(String name, String text){
            super(name);
            this.text = text;
        }
        @Override public long lastModified(){ return at; }
        @Override public String readString(){
            if(text == null) throw new ArcRuntimeException("abc");
            return text;
        }
    }

    static Case files(){
        Source file = new Source("a/b.msui", null);
        String[] sources = {"label: \"abc\" button: \"b\" { clicked: ab }", "label: \"abc\"\n  a b\nrow", "a", "label:\n\n", "table {\n label: \"b\"\n }}\nrow\nrow", null};
        Writers write = f -> {
            tell("write", f.name());
        };
        Writers fail = f -> { throw (IOException)error(new IOException("abc")); };
        Floatc act = n -> {
            switch((int)n){
                case 0 -> FileChooser.export("ab", "msav", write::go);
                case 1 -> FileChooser.export("ab.msav", "msav", write::go);
                case 2 -> FileChooser.export("a/b?c", "msav", fail::go);
                case 3 -> FileChooser.open("a", "b").submit(f -> tell("one", f.name()));
                case 4 -> FileChooser.open("a").title("abc").name("d").submitMulti(f -> tell("many", f.length));
                case 5 -> FileChooser.save("a", "c").title("@key").submit(f -> tell("one", f.name()));
                case 6 -> attempt(() -> FileChooser.save("a").submitMulti(f -> tell("many", f.length)));
                case 7 -> attempt(() -> FileChooser.open().submit(f -> {}));
                case 8 -> attempt(() -> new FileChooser.FileChooserParams().submit(f -> {}));
                case 9 -> chosen.handleChooseResult();
                case 10 -> chosen.handleChooseResult(new Fi("a/one.a"));
                case 11 -> chosen.handleChooseResult(new Fi("a/one.a"), new Fi("a/two.a"));
                case 12 -> new FileChooser.FileChooserParams().handleChooseResult(new Fi("a"));
                case 13 -> Vars.ios = !Vars.ios;
                case 14 -> UiHotReload.show();
                case 15 -> {
                    chosen.handleChooseResult(file);
                    untraced(Core.scene.root);
                    // that was laid out with the trace in it
                    for(Element e : Core.scene.root.getChildren()) if(e instanceof Dialog d) d.validate();
                }
                case 16 -> file.at++;
                default -> file.text = sources[(int)n - 20];
            }
        };
        ArrayList<Object> steps = new ArrayList<>();
        for(int n = 0; n < 9; n++) Collections.addAll(steps, "do", n, "do", 9, "do", 10, "later", 0, "act", 0.1, "act", 0.6, "clear", 0, "do", 11, "later", 0, "act", 0.1, "clear", 0);
        Collections.addAll(steps, "do", 12, "do", 13, "do", 0, "later", 0, "do", 2, "later", 0, "act", 0.1, "clear", 0, "do", 13);
        for(int n = 20; n < 26; n++) Collections.addAll(steps, "do", n, "do", 14, "do", 15, "act", 0.1, "act", 0.6, "buttons", 0, "act", 0.1, "act", 0.6, "clear", 0);
        // a file that changes as it's shown, and is read again a while after
        Collections.addAll(steps, "do", 20, "do", 14, "do", 15, "act", 0.1, "act", 0.6, "do", 21, "act", 0.1, "wait", 130, "act", 0.1, "do", 16, "act", 0.1, "wait", 130, "act", 0.1, "act", 0.1, "do", 20, "wait", 130, "act", 0.1, "do", 16, "act", 0.1, "wait", 130, "act", 0.1, "act", 0.1);
        Case c = scene(root -> {
            file.text = null;
            Vars.ui.loadfrag = new LoadingFragment(){
                @Override public void show(String text){ tell("loading", text); }
                @Override public void hide(){ tell("hide"); }
            };
        }, act, steps.toArray());
        c.ops.put("check", n -> ((Button)Core.scene.find("becheck")).fireClick());
        c.ops.put("clear", n -> { for(Element e : Core.scene.root.getChildren().copy()) if(e != Core.scene.root.getChildren().first()) e.remove(); });
        // the time in milliseconds is Java's own
        c.ops.put("wait", n -> {
            try{
                Thread.sleep((long)n);
            }catch(InterruptedException e){
                throw new RuntimeException(e);
            }
        });
        c.after = () -> Vars.ios = false;
        return c;
    }

    /** Leaves Java's own stack traces out of the labels. */
    static void untraced(Element e){
        if(e instanceof Label l && l.getText().toString().contains("\n\tat")) l.setText(l.getText().toString().split("\n\tat")[0]);
        if(e instanceof Group g) g.getChildren().each(VectorsUiFragments::untraced);
    }

    static Case frames(){
        Floatc act = n -> {
            UI ui = Vars.ui;
            switch((int)n){
                case 0 -> {
                    UI.loadColors();
                    for(String name : new String[]{"accent", "unlaunched", "highlight", "stat", "negstat"}) tell(Colors.get(name));
                }
                case 1 -> insets = new int[]{1, 2, 3, 4};
                case 2 -> Core.settings.put("uiEdgePadding", 11);
                case 3 -> ui.updateMargins();
                case 4, 5 -> {
                    size[0] = n == 4 ? 500 : 900;
                    size[1] = n == 4 ? 700 : 450;
                    ui.resize(size[0], size[1]);
                }
                case 6 -> ui.update();
                case 7 -> Vars.disableUI = !Vars.disableUI;
                case 8 -> {
                    Core.input.getKeyboard().keyDown(KeyCode.mouseLeft);
                    ui.update();
                    Core.input.getKeyboard().keyUp(KeyCode.mouseLeft);
                    Core.input.getKeyboard().postUpdate();
                }
                case 9 -> Core.scene.setKeyboardFocus(field());
                case 10 -> tell(ui.getIcon("play") == Icon.play, ui.getIcon("nope", "add") == Icon.add, ui.getIcon("play", "add") == Icon.play, ui.getIcon("nope").getRegion() == Core.atlas.find("error"));
                case 11 -> ui.loadAnd("abc", () -> tell("loaded"));
                case 12 -> ui.loadAnd(() -> tell("loaded"));
                case 13 -> tell(Menus.registerMenu((player, option) -> {}) - Menus.registerMenu((player, option) -> {}), Menus.registerTextInput((player, option) -> {}) - Menus.registerTextInput((player, option) -> {}), Menus.registerMenuBuilder((player, option) -> {}) - Menus.registerMenuBuilder((player, option) -> {}));
                case 14 -> ui.loadfrag.showProgressBar();
                case 15 -> ui.loadfrag.setButton(() -> {});
                case 16 -> ui.loadfrag.show();
            }
            tell(Core.scene.marginLeft, Core.scene.marginRight, Core.scene.marginTop, Core.scene.marginBottom, Core.scene.getKeyboardFocus() != null);
        };
        ArrayList<Object> steps = new ArrayList<>(List.of("act", 0.1, "draw", 0, "do", 0, "do", 13, "do", 10, "do", 1, "do", 3, "do", 2, "do", 3, "do", 4, "act", 0.1, "do", 5, "act", 0.1));
        Collections.addAll(steps, "do", 6, "do", 7, "do", 6, "do", 7, "do", 9, "do", 6, "do", 8, "do", 9, "mouse", 450225, "do", 8, "do", 6, "mouse", 450400, "do", 8, "do", 8, "do", 11, "later", 0, "act", 0.1, "act", 0.1, "do", 12, "later", 0, "act", 0.1, "act", 0.1);
        Collections.addAll(steps, "do", 16, "do", 14, "act", 0.1, "draw", 0, "do", 15, "act", 0.1, "do", 16, "act", 0.1, "do", 14, "act", 0.1, "draw", 0);
        Case c = scene(root -> {
            Events.clear();
            Events.run(Trigger.uiDrawBegin, () -> tell("begin"));
            Events.run(Trigger.uiDrawEnd, () -> tell("end"));
            Events.on(ResizeEvent.class, e -> tell("resized", Core.scene.getWidth(), Core.scene.getHeight()));
            root.field("abc", s -> {}).size(100f, 40f);
            Vars.ui.loadfrag = new LoadingFragment();
            Vars.ui.loadfrag.build(Core.scene.root);
        }, act, steps.toArray());
        c.after = () -> {
            insets = new int[4];
            Core.settings.remove("uiEdgePadding");
            Events.clear();
        };
        return c;
    }

    interface Writers{
        void go(Fi file) throws Exception;
    }

    static void attempt(Runnable run){
        try{
            run.run();
        }catch(RuntimeException e){
            tell(e);
        }
    }

    @Test
    public void write() throws Exception{
        record("uifragments", ObjectMap.of("key", "bca", "open", "ab", "save", "ba", "ok", "ok", "cancel", "a", "confirm", "b", "error.title", "c", "details", "abc", "players", "a {0}", "players.single", "b {0}", "players.search", "c",
            "players.notfound", "ab a", "viewplayer", "a {0}", "confirmban", "a {0} b", "confirmkick", "b {0} a", "confirmadmin", "c {0}", "confirmunadmin", "cc {0}", "votekick.reason", "ac", "votekick.reason.message", "ab {0}",
            "player.team", "ca", "back", "bac"), out -> {
            StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}");
            cases.add("\"chat\": " + play(chat(false)));
            cases.add("\"chat mobile\": " + play(chat(true)));
            cases.add("\"console\": " + play(console(false)));
            cases.add("\"console mobile\": " + play(console(true)));
            cases.add("\"players\": " + play(players(false)));
            cases.add("\"players mobile\": " + play(players(true)));
            cases.add("\"performance\": " + play(performance()));
            cases.add("\"files\": " + play(files()));
            cases.add("\"frames\": " + play(frames()));
            cases.add("\"menu\": " + play(menu(false, false, false, 0)));
            cases.add("\"menu steam\": " + play(menu(false, false, true, 4)));
            cases.add("\"menu mobile\": " + play(menu(true, false, false, 0)));
            cases.add("\"menu ios\": " + play(menu(true, true, false, 5)));
            out.add("\"cases\": " + cases);
        });
    }
}
