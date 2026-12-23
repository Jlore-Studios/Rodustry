// Rodustry: original file (GPL-3.0).
// The units lane's vectors for HudFragment: the waves and their button, the player's bars and status effects, the core's
// table, the editor's teams and blocks, the messages that pass by and the phone's buttons, step by step. Written to
// RODUSTRY_OUT/vectors/units-hud.json for tests/core/ui/fragments/HudFragment.spec.luau, whose ops and stand-ins are the
// same. It needs VectorsUnitsFragments.java and what that needs beside it.
//
// The fragments that the HUD holds have vectors of their own: here the hints and the blocks only tell that they were
// built, and the minimap has no map to draw.
package rodustry;

import arc.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.input.*;
import arc.math.geom.*;
import arc.mock.*;
import arc.scene.*;
import arc.scene.event.*;
import arc.scene.ui.*;
import arc.scene.ui.layout.*;
import arc.struct.*;
import arc.util.*;
import arc.util.Timer;
import mindustry.*;
import mindustry.ai.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.core.GameState.*;
import mindustry.ctype.*;
import mindustry.game.EventType.*;
import mindustry.game.*;
import mindustry.game.MapObjectives.*;
import mindustry.gen.*;
import mindustry.graphics.*;
import mindustry.input.*;
import mindustry.type.*;
import mindustry.ui.*;
import mindustry.ui.dialogs.*;
import mindustry.ui.fragments.*;
import mindustry.world.*;
import mindustry.world.blocks.payloads.*;
import mindustry.world.blocks.storage.CoreBlock.*;
import mindustry.world.modules.*;
import org.junit.jupiter.api.*;

import java.util.*;

import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;
import static rodustry.VectorsUnitsFragments.*;

public class VectorsUnitsHud{
    static boolean waiting, chatShown, near, spawning, saving, waitingWave, portrait, server, schematic, cancel;
    static KeyBind tapped;

    static class Hints extends HintsFragment{ @Override public void build(Group parent){ named(parent, "hints"); } }
    static class Blocks2 extends PlacementFragment{ @Override public void build(Group parent){ named(parent, "blocks"); } }
    static class Chat2 extends ChatFragment{
        @Override public boolean shown(){ return chatShown; }
        @Override public void hide(){ tell("chat hide"); }
        @Override public void toggle(){ tell("chat toggle"); }
    }
    static class Console2 extends ConsoleFragment{ @Override public void toggleMobile(){ tell("console"); } }
    static class List2 extends PlayerListFragment{ @Override public void toggle(){ tell("players"); } }
    static class Paused2 extends PausedDialog{ @Override public Dialog show(){ tell("paused"); return this; } }
    static class Schematics2 extends SchematicsDialog{ @Override public Dialog show(){ tell("schematics"); return this; } }
    static class Research2 extends ResearchDialog{ @Override public Dialog show(){ tell("research"); return this; } }
    static class Database2 extends DatabaseDialog{ @Override public Dialog show(){ tell("database"); return this; } }
    static class Ui extends UI{ @Override public void announce(String text, float duration){ tell("announce", text, duration); } }
    static class Desktop2 extends DesktopInput{ @Override public void panCamera(Vec2 position){ tell("pan", position.x, position.y); } }
    static class Mobile2 extends MobileInput{
        @Override public boolean hasSchematic(){ return schematic; }
        @Override public boolean showCancel(){ return cancel; }
    }
    /** A block with a table of its own in the editor. */
    static class Signs extends Block{
        Signs(){ super(null); }
        @Override public void buildEditorConfig(Table table){ table.add("abc").left().pad(3f); }
    }
    static class Server2 extends NetServer{ @Override public boolean isWaitingForPlayers(){ return waiting; } }
    static class Client2 extends NetClient{ @Override public int getPing(){ return 42; } }
    static class Spawner2 extends WaveSpawner{
        @Override public boolean playerNear(){ return near; }
        @Override public boolean isSpawning(){ return spawning; }
    }
    static class Logic2 extends Logic{
        @Override public void skipWave(){ tell("skip"); }
        @Override public boolean isWaitingWave(){ return waitingWave; }
    }
    static class Saves2 extends Saves{ @Override public boolean isSaving(){ return saving; } }

    /** A sound that tells it was played. */
    static class Tone extends arc.audio.Sound{
        String name;
        @Override public int play(){ tell(name); return 0; }
        @Override public int play(float volume, float pitch, float pan){ tell(name, volume, pitch, pan); return 0; }
    }

    static arc.audio.Sound tone(String name) throws Exception{
        Tone out = blank(Tone.class);
        out.name = name;
        return out;
    }

    /** What stands for another fragment: where it's built is told by its place. */
    static void named(Group parent, String name){
        Element e = new Element();
        e.name = name;
        parent.addChild(e);
    }

    static class Keys extends MockInput{
        static int x, y;
        @Override public int mouseX(){ return x; }
        @Override public int mouseY(){ return y; }
        @Override public boolean keyTap(KeyBind key){ return tapped != null && tapped == key; }
    }

    static class Screen extends MockGraphics{
        @Override public int getWidth(){ return 800; }
        @Override public int getHeight(){ return 600; }
        @Override public boolean isPortrait(){ return portrait; }
        @Override public int getFramesPerSecond(){ return 57; }
    }

    // made without its constructor: it has the queue of the application it's for
    static class App extends arc.backend.headless.HeadlessApplication{
        static final Seq<ApplicationListener> all = new Seq<>();
        App(){ super(null); }
        @Override public Seq<ApplicationListener> getListeners(){ return all; }
        @Override public long getJavaHeap(){ return 123731968L; }
        @Override public long getNativeHeap(){ return 987758592L; }
    }

    static Object get(HudFragment f, String name) throws Exception{ return field(HudFragment.class, f, name); }
    static void set(HudFragment f, String name, Object value) throws Exception{ field(HudFragment.class, f, name, value); }

    interface Op{ void run(float v) throws Exception; }

    static void op(Case c, String name, Op op){
        c.ops.put(name, v -> {
            try{
                op.run(v);
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        });
    }

    static final String[] BUTTONS = {"skip", "menu", "flip", "schematics", "pause", "chat"};
    static final String[] SETTINGS = {"minimap", "position", "mouseposition", "fps", "coreitems", "console", "editor-blocks-shown"};
    static final String[] SHOWN = {"router", "duo", "titanium-conveyor", "copper-wall", "ore-copper", "stone", "sand-water", "remove-ore", "remove-wall", "air", "spawn", "build1", "ore-titanium", "stone-wall", "beryllium-wall", "ore-beryllium", "world-processor", "boulder", "cliff", "illuminator", "bridge-conveyor"};
    static final String[] SEARCHES = {"", "zzz", "  ROUTER ", "remove", "titanium   con", "ore", "m-c"};

    static void added(Unit unit) throws Exception{
        Class<?> type = unit.getClass();
        while(true){
            try{
                field(type, unit, "added", true);
                return;
            }catch(NoSuchFieldException e){
                type = type.getSuperclass();
            }
        }
    }

    /** What the settings keep of the favorites, in order. */
    static String favorites(){
        @SuppressWarnings("unchecked")
        ObjectSet<String> all = Core.settings.getJson("editor-block-favorites", ObjectSet.class, String.class, ObjectSet::new);
        return all.toSeq().sort().toString(",");
    }

    /** The pane the editor's blocks are in. */
    static ScrollPane pane(Group root){
        ScrollPane[] out = {null};
        ((Group)root.find("teams")).forEach(e -> { if(e instanceof ScrollPane p) out[0] = p; });
        return out[0];
    }

    /** What is clicked is where it's drawn: a pick comes after a draw. */
    static Object[] drawn(Object[] steps){
        Seq<Object> out = new Seq<>();
        for(int i = 0; i < steps.length; i += 2){
            if(steps[i].equals("pick") && !steps[i - 2].equals("draw") && !steps[i - 2].equals("pick")) out.addAll("draw", 0);
            out.addAll(steps[i], steps[i + 1]);
        }
        return out.toArray();
    }

    static final String[] CASES = {"waves", "skip", "unit", "core", "toasts", "unlocks", "editor", "phone", "phoneEditor", "random1", "random2", "phone1", "phone2", "phone3"};

    /** A case's HUD: a computer's, or a phone's by its name. */
    static Case hud(String name) throws Exception{
        Case c = fragment();
        c.whole = true;
        boolean mobile = Vars.mobile = name.startsWith("phone");
        Vars.android = name.equals("phone");
        waiting = chatShown = near = spawning = saving = waitingWave = portrait = server = client = schematic = cancel = false;
        tapped = null;
        Keys.x = 142;
        Keys.y = 379;
        Time.delta = 1f;
        Time.time = 0f;
        // a message that has to wait is the timer's, whose own thread would bring it whenever the machine got there, even in
        // another case
        Timer.instance().stop();
        Timer.instance().clear();
        // the fragment makes elements as it's made: play has a scene of its own
        Core.scene = new Scene();
        Tex.loadStyles();
        Events.clear();
        for(String setting : SETTINGS) Core.settings.put(setting, false);
        Core.settings.put("macnotch", name.equals("random2"));
        Core.settings.remove("ui-hidden");
        Core.settings.put("locale", "en");
        Core.settings.putJson("editor-block-favorites", String.class, name.equals("editor") ? ObjectSet.with("router", "gone") : new ObjectSet<String>());

        GameState state = Vars.state = new GameState();
        state.set(State.playing);
        state.rules.planet = Planets.serpulo;
        Vars.world.tiles = new Tiles(20, 20);

        Player player = Vars.player = Player.create();
        player.team(Team.sharded);
        player.set(37f, 90f);
        CoreBuild core = (CoreBuild)place(Blocks.coreShard, Team.sharded, 17, 17);
        core.items = new ItemModule();
        Seq<CoreBuild> cores = Team.sharded.data().cores;
        cores.add(core);
        Team.crux.data().cores.add((CoreBuild)place(Blocks.coreShard, Team.crux, 3, 3));

        // a plain unit, one that carries, two with shields, and a turret's
        Building turret = place(Blocks.duo, Team.sharded, 5, 5);
        BlockUnitUnit gunner = (BlockUnitUnit)UnitTypes.block.create(Team.sharded);
        gunner.tile(turret);
        Unit[] units = {UnitTypes.alpha.create(Team.sharded), UnitTypes.mega.create(Team.sharded), UnitTypes.quasar.create(Team.sharded), UnitTypes.tecta.create(Team.sharded), gunner};
        for(Unit unit : units) added(unit);
        player.unit(units[0]);
        Payloadc mega = (Payloadc)units[1];

        Vars.net = new mindustry.net.Net(null){
            @Override public boolean active(){ return client || server; }
            @Override public boolean client(){ return client; }
            @Override public boolean server(){ return server; }
            @Override public void send(Object packet, boolean reliable){
                if(packet instanceof AdminRequestCallPacket p) tell("adminRequest", p.action, p.params, reliable);
                else if(packet instanceof SetPlayerTeamEditorCallPacket p) tell("setPlayerTeamEditor", p.team, reliable);
                else tell(packet.getClass().getSimpleName().replace("CallPacket", ""), reliable);
            }
        };
        Core.input = new Keys();
        Core.graphics = new Screen();
        if(!(Core.app instanceof App)){
            App app = blank(App.class);
            field(arc.backend.headless.HeadlessApplication.class, app, "runnables", posted());
            Core.app = app;
        }
        Vars.logic = blank(Logic2.class);
        Vars.spawner = blank(Spawner2.class);
        Vars.netServer = blank(Server2.class);
        Vars.netClient = blank(Client2.class);
        Vars.renderer = blank(Renderer.class);
        field(Renderer.class, Vars.renderer, "minimap", blank(MinimapRenderer.class));
        Vars.control = blank(Control.class);
        field(Control.class, Vars.control, "saves", blank(Saves2.class));
        InputHandler input = Vars.control.input = mobile ? blank(Mobile2.class) : blank(Desktop2.class);
        UI ui = Vars.ui = blank(Ui.class);
        ui.hints = blank(Hints.class);
        ui.chatfrag = blank(Chat2.class);
        ui.consolefrag = blank(Console2.class);
        ui.listfrag = blank(List2.class);
        ui.paused = blank(Paused2.class);
        ui.schematics = blank(Schematics2.class);
        ui.research = blank(Research2.class);
        ui.database = blank(Database2.class);

        HudFragment f = ui.hudfrag = new HudFragment();
        f.blockfrag = blank(Blocks2.class);
        Signs signs = blank(Signs.class);
        field(MappableContent.class, signs, "name", "signs");
        signs.uiIcon = Blocks.router.uiIcon;
        signs.editorConfigurable = true;
        Group[] root = {null};
        TextField other = new TextField("abc");
        c.build = to -> {
            root[0] = to;
            f.build(to);
            to.addChild(other);
        };

        long[] fresh = {0};
        op(c, "button", v -> { Button b = root[0].find(BUTTONS[(int)v]); if(b != null) b.fireClick(); });
        op(c, "setting", v -> Core.settings.put(SETTINGS[(int)v / 2], (int)v % 2 == 1));
        op(c, "key", v -> tapped = v == 0 ? null : v == 1 ? Binding.toggleMenus : Binding.skipWave);
        op(c, "focus", v -> Core.scene.setKeyboardFocus(v > 0 ? other : null));
        op(c, "chat", v -> chatShown = v > 0);
        op(c, "hide", v -> input.logicHideHud = v > 0);
        op(c, "margins", v -> { Core.scene.marginLeft = (int)v % 10; Core.scene.marginRight = (int)v / 10 % 10; Core.scene.marginTop = (int)v / 100; });
        op(c, "portrait", v -> portrait = v > 0);
        op(c, "carry", v -> { schematic = v == 1; cancel = v == 2; });
        op(c, "client", v -> client = v > 0);
        op(c, "server", v -> server = v > 0);
        op(c, "admin", v -> player.admin = v > 0);
        op(c, "waiting", v -> waiting = v > 0);
        op(c, "near", v -> near = v > 0);
        op(c, "saving", v -> saving = v > 0);
        op(c, "spawning", v -> spawning = v > 0);
        op(c, "waitingWave", v -> waitingWave = v > 0);
        op(c, "state", v -> state.set(new State[]{State.menu, State.paused, State.playing}[(int)v]));
        op(c, "over", v -> state.gameOver = v > 0);
        op(c, "afterOver", v -> state.afterGameOver = v > 0);
        op(c, "campaign", v -> state.rules.sector = v > 0 ? SectorPresets.groundZero.sector : null);
        op(c, "editor", v -> state.rules.editor = v > 0);
        op(c, "locked", v -> state.rules.pauseDisabled = v > 0);
        op(c, "unpausable", v -> f.showPauseDisabled());
        op(c, "time", v -> Time.time = v);
        op(c, "tps", v -> state.serverTps = (int)v);

        // what the waves say
        op(c, "waves", v -> state.rules.waves = v > 0);
        op(c, "sending", v -> state.rules.waveSending = v > 0);
        op(c, "timer", v -> state.rules.waveTimer = v > 0);
        op(c, "attack", v -> state.rules.attackMode = v > 0);
        op(c, "wave", v -> state.wave = (int)v);
        op(c, "winWave", v -> state.rules.winWave = (int)v);
        op(c, "wavetime", v -> state.wavetime = v);
        op(c, "enemies", v -> state.enemies = (int)v);
        op(c, "mission", v -> state.rules.mission = v == 0 ? null : v == 1 ? "" : "Tap abc");
        op(c, "factories", v -> state.rules.unitFactoryActivationDelay = v);
        op(c, "tick", v -> state.tick = v);
        op(c, "present", v -> {
            state.teams.present.clear();
            for(int i = 0; i < v; i++) state.teams.present.add((i == 0 ? Team.sharded : i == 1 ? Team.crux : Team.blue).data());
            Team.blue.data().cores.clear();
            Team.blue.data().cores.add((CoreBuild)place(Blocks.coreShard, Team.blue, 9, 9));
        });
        op(c, "objectives", v -> {
            state.rules.objectives.clear();
            for(int i = 0; i < v; i++){
                FlagObjective of = new FlagObjective("flag", new String[]{"abc", null, "", "@guardian", "cab :alpha:", "hidden"}[i]);
                of.hidden = i == 5;
                state.rules.objectives.add(of);
            }
        });
        op(c, "completed", v -> field(MapObjective.class, state.rules.objectives.all.get((int)v), "completed", true));
        op(c, "bosswave", v -> {
            state.rules.spawns.clear();
            SpawnGroup plain = new SpawnGroup(UnitTypes.flare);
            state.rules.spawns.add(plain);
            if(v < 0) return;
            SpawnGroup boss = new SpawnGroup(UnitTypes.dagger);
            boss.effect = StatusEffects.boss;
            boss.begin = boss.end = (int)v;
            state.rules.spawns.add(boss);
        });
        op(c, "warn", v -> Events.fire(new WaveEvent()));
        op(c, "bosses", v -> {
            state.teams.bosses.clear();
            for(int i = 0; i < v; i++){
                Unit boss = (i % 2 == 0 ? UnitTypes.dagger : UnitTypes.fortress).create(Team.crux);
                boss.health = boss.maxHealth * (i + 1) / 9f;
                state.teams.bosses.add(boss);
            }
        });
        op(c, "sector", v -> {
            Sector sector = SectorPresets.groundZero.sector;
            if(v == 0) Events.fire(new SectorCaptureEvent(sector, true));
            if(v == 1) Events.fire(new SectorLoseEvent(sector));
            if(v == 2) Events.fire(new SectorInvasionEvent(sector));
        });
        op(c, "reset", v -> Events.fire(new ResetEvent()));

        // the player and what it is in
        op(c, "unit", v -> { if(v < 0) player.clearUnit(); else player.unit(units[(int)v]); });
        op(c, "team", v -> player.team(v > 0 ? Team.crux : Team.sharded));
        op(c, "health", v -> { for(Unit unit : units) unit.health = unit.maxHealth * v; });
        op(c, "shield", v -> { units[2].shield = v; for(var ability : units[3].abilities) ability.data = v; });
        op(c, "ammo", v -> gunner.ammo(v));
        op(c, "load", v -> {
            if(v == 0) mega.payloads().clear();
            if(v == 1) mega.payloads().add(new BuildPayload(Blocks.router, Team.sharded));
            if(v == 2) mega.payloads().add(new UnitPayload(units[0]));
        });
        op(c, "status", v -> { for(Unit unit : units) unit.apply(new StatusEffect[]{StatusEffects.burning, StatusEffects.boss, StatusEffects.wet}[(int)v / 1000], v % 1000f); });
        op(c, "unstatus", v -> { for(Unit unit : units) unit.clearStatuses(); });
        op(c, "clear", v -> { 
            if(!client) return;
            input.recentRespawnTimer = 0f;
            input.controlledType = UnitTypes.dagger;
            input.droppingItem = true;
            ((Group)((Group)root[0].find("status")).getChildren().first()).getChildren().get(1).fireClick();
            tell(input.recentRespawnTimer, input.controlledType == null, input.droppingItem);
        });
        op(c, "cores", v -> { cores.clear(); if(v > 0) cores.add(core); });
        op(c, "attacked", v -> Events.fire(Trigger.teamCoreDamage));
        op(c, "stock", v -> core.items.set(Items.copper, (int)v));
        op(c, "damaged", v -> Vars.control.lastDamagedCore = v > 0 ? core : null);
        op(c, "see", v -> root[0].forEach(e -> { if(e instanceof Label l && l.getText().toString().equals("Tap core")) at(l, InputEvent.InputEventType.touchDown, KeyCode.mouseLeft); }));
        op(c, "shown", v -> f.shown = v > 0);
        // units of no health at all: 0 of 0, and 5 of 0
        op(c, "broken", v -> { for(Unit unit : units){ unit.maxHealth = v == 2 ? unit.type.health : 0f; unit.health = v == 0 ? 0f : v == 1 ? 5f : unit.maxHealth; } });
        op(c, "capacity", v -> units[1].type.payloadCapacity = v);
        // over the nth of the status effects
        op(c, "tip", v -> {
            Seq<Element> icons = ((Group)((Group)root[0].find("infotable")).getChildren().get(1)).getChildren();
            if((int)v < icons.size) pointer(icons.get((int)v), InputEvent.InputEventType.enter);
        });

        // the editor
        op(c, "teams", v -> { if(root[0].find("teams") instanceof Table t && ((Table)t.getChildren().first()).getChildren().get((int)v) instanceof Button b) b.fireClick(); });
        op(c, "search", v -> {
            if(root[0].find("editor/search") instanceof TextField field){
                // setText would drop the characters the font lacks
                field(TextField.class, field, "text", SEARCHES[(int)v]);
                field.change();
            }
        });
        op(c, "block", v -> input.block = v < 0 ? null : new Block[]{Blocks.router, Blocks.stone, Blocks.sandWater, signs}[(int)v]);
        op(c, "pick", v -> { Button b = block(root[0], (int)v % 100); if(b != null) for(InputEvent.InputEventType type : new InputEvent.InputEventType[]{InputEvent.InputEventType.touchDown, InputEvent.InputEventType.touchUp}) at(b, type, v >= 100 ? KeyCode.mouseRight : KeyCode.mouseLeft); });
        // the tools that remove, without an icon, aren't in the list: then it can be empty
        op(c, "bare", v -> { for(Block block : new Block[]{Blocks.removeOre, Blocks.removeWall}) block.uiIcon = Core.atlas.find(v > 0 ? "error" : block.name + "-shown"); });
        op(c, "planet", v -> state.rules.planet = v > 0 ? Planets.erekir : Planets.serpulo);
        op(c, "chosen", v -> tell(input.block == null ? "none" : input.block.name, Core.settings.getBool("editor-blocks-shown"), player.team(), favorites()));
        op(c, "mouse", v -> { Keys.x = (int)v / 1000; Keys.y = (int)v % 1000; });
        op(c, "wheel", v -> Core.scene.setScrollFocus(pane(root[0])));
        op(c, "wheeled", v -> tell(Core.scene.getScrollFocus() == pane(root[0])));
        op(c, "typed", v -> tell(((TextField)root[0].find("editor/search")).getMaxLength()));

        // the messages. last: when the last one came, long ago or a moment, with none before it still to come
        op(c, "last", v -> {
            if(v <= 0) Timer.instance().clear();
            set(f, "lastToast", fresh[0] = v > 0 ? 0L : Time.millis() - 1500L);
        });
        op(c, "toast", v -> {
            if(v == 0) f.showToast("abc");
            if(v == 1) f.showToast(Icon.warning, "Tap abc abc cab abc abc abc cab");
            if(v == 2) f.showToast(Icon.play, 20f, "cab");
        });
        op(c, "unlocks", v -> f.showUnlock(Vars.content.item((int)v)));
        op(c, "told", v -> {
            long last = (long)get(f, "lastToast");
            tell(last == fresh[0] ? "none" : last == fresh[0] + 3500L ? "later" : "now", f.hasToast(), get(f, "lastUnlockTable") != null, f.shown);
        });
        // the message that had to wait
        op(c, "wait", v -> {
            java.lang.reflect.Method update = Timer.class.getDeclaredMethod("update", long.class, long.class);
            update.setAccessible(true);
            update.invoke(Timer.instance(), Long.MAX_VALUE / 4, 0L);
        });
        op(c, "text", v -> f.setHudText(v == 0 ? "" : "Tap cab"));
        op(c, "untext", v -> f.toggleHudText(v > 0));
        c.steps = drawn(steps(name));
        return c;
    }

    /** The nth block of the editor's, if it's open. */
    static Button block(Group root, int n){
        if(!(root.find("editor/search") instanceof TextField field) || field.getScene() == null) return null;
        Seq<Button> out = new Seq<>();
        ((Group)root.find("teams")).forEach(e -> { if(e instanceof ImageButton b && b.parent instanceof arc.scene.ui.layout.Stack) out.add(b); });
        return n < out.size ? out.get(n) : null;
    }

    static void at(Element e, InputEvent.InputEventType type, KeyCode key){
        InputEvent event = new InputEvent();
        event.type = type;
        event.keyCode = key;
        Vec2 to = e.localToStageCoordinates(new Vec2(2f, 3f));
        event.stageX = to.x;
        event.stageY = to.y;
        e.fire(event);
    }

    static Object[] steps(String name){
        return switch(name){
            // the settings of what shows, and what the waves say
            case "waves" -> new Object[]{"act", 0.1, "act", 0.1, "draw", 0, "delta", 3, "draw", 0, "told", 0,
                "setting", 1, "setting", 3, "setting", 5, "setting", 7, "setting", 9, "act", 0.1, "act", 0.1, "draw", 0, "client", 1, "act", 0.1, "tps", 33, "act", 0.1, "tps", -1, "act", 0.1, "client", 0, "setting", 2, "act", 0.1, "setting", 4, "act", 0.1, "setting", 0, "setting", 6, "setting", 8, "act", 0.1,
                "waves", 1, "act", 0.1, "wave", 7, "winWave", 1, "act", 0.1, "wave", 1, "act", 0.1, "wave", 2, "winWave", 2, "act", 0.1, "wave", 7, "winWave", 7, "act", 0.1, "winWave", 6, "act", 0.1, "winWave", 30, "enemies", 1, "act", 0.1, "enemies", 2, "act", 0.1, "timer", 0, "act", 0.1, "enemies", 0, "act", 0.1, "timer", 1, "wavetime", 3599, "act", 0.1, "wavetime", 3600, "act", 0.1, "wavetime", 4305, "act", 0.1, "wavetime", 36059, "act", 0.1, "waitingWave", 1, "act", 0.1, "waitingWave", 0,
                "wavetime", 4200, "act", 0.1, "wavetime", 4260, "act", 0.1, "factories", 7200, "act", 0.1, "tick", 3000, "act", 0.1, "tick", 7199, "act", 0.1, "tick", 7200, "act", 0.1, "factories", 0};
            // the button and the keys, and what overrides the waves
            case "skip" -> new Object[]{"act", 0.1, "act", 0.1, "draw", 0,
                "waves", 1,
                "sending", 1, "act", 0.1, "act", 0.1, "draw", 0, "button", 0, "enemies", 1, "act", 0.1, "act", 0.1, "button", 0, "enemies", 0, "spawning", 1, "act", 0.1, "spawning", 0, "act", 0.1, "client", 1, "act", 0.1, "button", 0, "admin", 1, "act", 0.1, "button", 0, "key", 2, "act", 0.1, "focus", 1, "act", 0.1, "focus", 0, "client", 0, "act", 0.1, "sending", 0, "act", 0.1, "sending", 1, "waves", 0, "act", 0.1, "waves", 1, "admin", 0, "server", 1, "act", 0.1, "server", 0, "key", 0,
                "key", 1, "act", 0.1, "told", 0, "act", 0.1, "told", 0, "chat", 1, "act", 0.1, "told", 0, "chat", 0, "focus", 1, "act", 0.1, "told", 0, "focus", 0, "act", 0.1, "act", 0.1, "key", 0, "draw", 0, "key", 1, "act", 0.1, "key", 0, "told", 0, "hide", 1, "act", 0.1, "draw", 0, "hide", 0, "act", 0.1,
                "shown", 1, "admin", 1, "key", 2, "act", 0.1, "client", 1, "admin", 0, "act", 0.1, "client", 0, "key", 0, "waves", 0, "act", 0.1, "campaign", 1, "act", 0.1, "attack", 1, "present", 1, "act", 0.1, "present", 2, "act", 0.1, "present", 3, "act", 0.1, "attack", 0, "waves", 1, "afterOver", 1, "act", 0.1, "campaign", 0, "act", 0.1, "afterOver", 0, "mission", 1, "act", 0.1, "mission", 2, "act", 0.1, "mission", 0,
                "objectives", 1, "act", 0.1, "objectives", 6, "act", 0.1, "completed", 0, "act", 0.1, "completed", 3, "act", 0.1, "completed", 4, "act", 0.1, "objectives", 0};
            // a boss, the player's bars and status effects
            case "unit" -> new Object[]{"act", 0.1, "act", 0.1, "draw", 0,
                "waves", 1,
                "bosses", 1, "act", 0.1, "draw", 0, "bosses", 4, "act", 0.1, "draw", 0, "bosses", 6, "act", 0.1, "draw", 0, "bosses", 7, "act", 0.1, "draw", 0, "waves", 0, "act", 0.1, "waves", 1, "bosses", 0, "act", 0.1,
                "delta", 30, "health", 1.5, "draw", 0, "draw", 0, "health", 0.7, "draw", 0, "draw", 0, "health", 0.2, "draw", 0, "draw", 0, "delta", 1, "health", 1, "draw", 0, "health", 0.5, "draw", 0, "draw", 0, "health", 0.2, "draw", 0, "draw", 0, "health", 1, "draw", 0, "draw", 0, "draw", 0, "health", 0, "draw", 0, "health", 1, "unit", 1, "act", 0.1, "draw", 0, "load", 1, "act", 0.1, "draw", 0, "act", 0.1, "load", 2, "act", 0.1, "act", 0.1, "draw", 0, "load", 0, "act", 0.1, "act", 0.1, "load", 1, "act", 0.1, "unit", 0, "act", 0.1, "act", 0.1, "unit", 1, "act", 0.1, "act", 0.1,
                "unit", 2, "shield", 100, "act", 0.1, "draw", 0, "shield", 50, "draw", 0, "unit", 3, "act", 0.1, "draw", 0, "shield", 900, "act", 0.1, "draw", 0, "unit", 4, "ammo", 0.5, "act", 0.1, "draw", 0, "ammo", 0, "act", 0.1, "draw", 0, "unit", -1, "act", 0.1, "draw", 0, "cores", 0, "act", 0.1, "draw", 0, "cores", 1, "unit", 0,
                "broken", 0, "draw", 0, "draw", 0, "broken", 1, "draw", 0, "draw", 0, "broken", 2, "unit", 1, "load", 1, "act", 0.1, "capacity", 0, "draw", 0, "draw", 0, "capacity", 256, "load", 1, "act", 0.1, "act", 0.1, "draw", 0, "load", 2, "act", 0.1, "act", 0.1, "draw", 0, "load", 0, "act", 0.1, "act", 0.1, "unit", 0, "act", 0.1, "act", 0.1,
                "status", 100, "act", 0.1, "act", 0.1, "draw", 0, "tip", 0, "act", 0.1, "act", 0.1, "status", 1010, "act", 0.1, "tip", 1, "act", 0.1, "act", 0.1, "status", 2700, "act", 0.1, "act", 0.1, "tip", 0, "act", 0.1, "act", 0.1, "unstatus", 0, "act", 0.1, "act", 0.1, "status", 300, "unit", -1, "act", 0.1, "unit", 0, "act", 0.1, "unstatus", 0, "act", 0.1};
            // the core under attack, a pause, the edges and the texts
            case "core" -> new Object[]{"act", 0.1, "act", 0.1, "draw", 0,
                "attacked", 0, "act", 0.1, "act", 0.1, "act", 0.2, "draw", 0, "time", 3, "act", 0.1, "draw", 0, "see", 0, "damaged", 1, "see", 0, "delta", 230, "act", 0.1, "act", 0.4, "delta", 1, "reset", 0, "act", 0.1, "act", 0.4, "attacked", 0, "delta", 239, "act", 0.1, "act", 0.4, "delta", 1, "act", 0.1, "act", 0.4, "attacked", 0, "delta", 240, "act", 0.1, "act", 0.4, "delta", 1, "attacked", 0, "act", 0.1, "act", 0.4, "state", 1, "act", 0.1, "act", 0.4, "state", 2, "act", 0.1, "delta", 100, "act", 0.1, "act", 0.1, "act", 0.1, "act", 0.4, "delta", 1, "attacked", 0, "act", 0.1, "act", 0.4, "reset", 0, "act", 0.1, "act", 0.4, "attacked", 0, "act", 0.4, "cores", 0, "act", 0.1, "act", 0.4, "cores", 1, "act", 0.4, "attacked", 0, "act", 0.1, "hide", 1, "act", 0.4, "hide", 0, "act", 0.4,
                "state", 1, "act", 0.1, "draw", 0, "over", 1, "act", 0.1, "campaign", 1, "act", 0.1, "waiting", 1, "act", 0.1, "draw", 0, "state", 2, "act", 0.1, "waiting", 0, "over", 0, "campaign", 0, "act", 0.1, "act", 0.4,
                "unpausable", 0, "act", 0.1, "draw", 0, "over", 1, "act", 0.1, "campaign", 1, "act", 0.1, "over", 0, "act", 0.1, "campaign", 0, "delta", 20, "act", 0.1, "draw", 0, "act", 0.1, "act", 0.1, "act", 0.1, "act", 0.1, "delta", 1, "margins", 37, "act", 0.1, "draw", 0, "state", 1, "act", 0.1, "draw", 0, "state", 2, "margins", 1, "act", 0.1, "draw", 0, "margins", 0,
                "near", 1, "act", 0.1, "act", 0.1, "draw", 0, "time", 20, "act", 0.1, "near", 0, "act", 0.1, "act", 0.1, "saving", 1, "act", 0.1, "draw", 0, "saving", 0, "act", 0.1,
                "setting", 9, "stock", 90, "act", 0.1, "act", 0.1, "draw", 0, "stock", 0, "act", 0.1, "act", 0.1, "draw", 0, "reset", 0, "act", 0.1, "act", 0.1, "draw", 0, "setting", 8,
                "text", 1, "act", 0.1, "act", 0.1, "draw", 0, "delta", 30, "act", 0.1, "draw", 0, "untext", 0, "act", 0.1, "act", 0.1, "untext", 1, "act", 0.1, "reset", 0, "act", 0.1, "delta", 1};
            // the messages
            case "toasts" -> new Object[]{"act", 0.1, "act", 0.1, "draw", 0,
                "last", 1, "toast", 0, "told", 0, "act", 0.1, "draw", 0, "act", 0.5, "act", 0.5, "act", 2.5, "act", 0.1, "act", 0.5, "act", 0.5, "act", 0.1, "last", 1, "toast", 1, "told", 0, "act", 0.1, "hide", 1, "act", 0.1, "act", 0.1, "hide", 0, "last", 1, "toast", 2, "act", 0.1, "state", 0, "act", 0.1, "toast", 0, "unlocks", 0, "told", 0, "state", 2, "act", 3, "act", 3,
                "last", 0, "toast", 0, "told", 0, "act", 0.1, "wait", 0, "act", 0.1, "act", 0.1, "act", 4, "act", 4};
            // what is unlocked, guardians to come and sectors
            case "unlocks" -> new Object[]{"act", 0.1, "act", 0.1, "draw", 0,
                "last", 1, "unlocks", 0, "told", 0, "act", 0.1, "unlocks", 1, "act", 0.1, "unlocks", 2, "act", 0.1, "unlocks", 3, "act", 0.1, "unlocks", 4, "unlocks", 5, "unlocks", 6, "act", 0.1, "unlocks", 7, "act", 0.1, "draw", 0, "unlocks", 8, "act", 0.1, "unlocks", 9, "act", 0.1, "act", 4, "told", 0, "act", 4, "told", 0, "last", 1, "unlocks", 1, "state", 0, "act", 0.1, "told", 0, "state", 2,
                // the wave is the first, then the fifth: one, two, five and ten to go, the last wave there is, and past it
                "wave", 1, "winWave", 0, "bosswave", 0, "last", 1, "warn", 0, "told", 0, "act", 0.1, "act", 4, "act", 4, "bosswave", 1, "last", 1, "warn", 0, "told", 0, "act", 0.1, "act", 4, "act", 4, "bosswave", 2, "last", 1, "warn", 0, "told", 0, "act", 0.1, "act", 4, "act", 4, "bosswave", 4, "last", 1, "warn", 0, "told", 0, "act", 0.1, "act", 4, "act", 4, "bosswave", 5, "last", 1, "warn", 0, "told", 0, "act", 0.1, "act", 4, "act", 4, "bosswave", 8, "last", 1, "warn", 0, "told", 0, "act", 0.1, "act", 4, "act", 4, "bosswave", 9, "last", 1, "warn", 0, "told", 0, "act", 0.1, "act", 4, "act", 4, "bosswave", 10, "last", 1, "warn", 0, "told", 0, "act", 0.1, "act", 4, "act", 4, "bosswave", 11, "last", 1, "warn", 0, "told", 0, "act", 0.1, "act", 4, "act", 4, "wave", 5, "winWave", 0, "bosswave", 3, "last", 1, "warn", 0, "told", 0, "act", 0.1, "act", 4, "act", 4, "bosswave", 4, "last", 1, "warn", 0, "told", 0, "act", 0.1, "act", 4, "act", 4, "bosswave", 5, "last", 1, "warn", 0, "told", 0, "act", 0.1, "act", 4, "act", 4, "bosswave", 8, "last", 1, "warn", 0, "told", 0, "act", 0.1, "act", 4, "act", 4, "bosswave", 13, "last", 1, "warn", 0, "told", 0, "act", 0.1, "act", 4, "act", 4, "bosswave", 14, "last", 1, "warn", 0, "told", 0, "act", 0.1, "act", 4, "act", 4, "wave", 1, "winWave", 11, "bosswave", 9, "last", 1, "warn", 0, "told", 0, "act", 0.1, "act", 4, "act", 4, "wave", 1, "winWave", 10, "bosswave", 9, "last", 1, "warn", 0, "told", 0, "act", 0.1, "act", 4, "act", 4, "wave", 1, "winWave", 1, "bosswave", 0, "last", 1, "warn", 0, "told", 0, "act", 0.1, "act", 4, "act", 4, "wave", 1, "winWave", 2, "bosswave", 0, "last", 1, "warn", 0, "told", 0, "act", 0.1, "act", 4, "act", 4, "wave", 1, "winWave", 0, "bosswave", -1, "last", 1, "warn", 0, "told", 0, "act", 0.1, "act", 4, "act", 4, "winWave", 0,
                "last", 1, "sector", 0, "act", 0.1, "act", 4, "act", 4, "last", 1, "sector", 1, "act", 0.1, "act", 4, "act", 4, "last", 1, "sector", 2, "act", 0.1, "act", 4, "act", 4, "campaign", 1, "sector", 0, "client", 1, "last", 1, "sector", 0, "client", 0, "campaign", 0, "told", 0, "act", 4, "act", 4};
            // the editor's teams and blocks
            case "editor" -> new Object[]{"act", 0.1, "act", 0.1, "draw", 0,
                "editor", 1, "act", 0.1, "act", 0.1, "draw", 0, "teams", 1, "chosen", 0, "act", 0.1, "client", 1, "teams", 2, "chosen", 0, "client", 0, "teams", 0, "act", 0.1, "teams", 6, "chosen", 0, "act", 0.1, "act", 0.4, "draw", 0, "block", 0, "act", 0.1, "pick", 0, "chosen", 0, "act", 0.1, "pick", 2, "chosen", 0, "act", 0.1, "pick", 103, "chosen", 0, "act", 0.1, "act", 0.1, "act", 0.3, "draw", 0, "pick", 102, "chosen", 0, "act", 0.1, "act", 0.3, "pick", 100, "chosen", 0, "act", 0.1, "act", 0.3,
                "search", 1, "act", 0.1, "act", 0.1, "search", 2, "act", 0.1, "act", 0.1, "search", 3, "act", 0.1, "act", 0.1, "pick", 100, "search", 4, "act", 0.1, "act", 0.1, "pick", 102, "act", 0.1, "search", 6, "act", 0.1, "act", 0.1, "typed", 0, "search", 0, "act", 0.1, "act", 0.1, "pick", 105, "act", 0.1, "act", 0.3, "search", 5, "act", 0.1, "draw", 0, "search", 0, "act", 0.1, "act", 0.1, "bare", 1, "search", 1, "act", 0.1, "act", 0.1, "draw", 0, "search", 6, "act", 0.1, "act", 0.1, "bare", 0, "planet", 1, "act", 0.1, "act", 0.1, "search", 5, "act", 0.1, "act", 0.1, "planet", 0, "act", 0.1, "act", 0.1, "block", 2, "act", 0.1, "act", 0.3, "block", 3, "act", 0.1, "act", 0.3, "act", 0.1, "draw", 0, "block", 0, "act", 0.1, "act", 0.3, "block", 3, "act", 0.1, "act", 0.3,
                "wheel", 0, "wheeled", 0, "act", 0.1, "wheeled", 0, "mouse", 40480, "act", 0.1, "act", 0.1, "wheel", 0, "act", 0.1, "wheeled", 0, "mouse", 700100, "act", 0.1, "wheeled", 0, "block", -1, "act", 0.1, "act", 0.3, "teams", 6, "act", 0.1, "act", 0.4, "chosen", 0, "editor", 0, "teams", 3, "chosen", 0, "act", 0.1};
            // a phone's buttons, and its editor
            case "phone" -> new Object[]{"act", 0.1, "act", 0.1, "draw", 0, "setting", 7, "setting", 9, "margins", 300, "act", 0.1, "draw", 0, "margins", 0, "button", 1, "button", 2, "told", 0, "act", 0.1, "act", 0.1, "button", 2, "told", 0, "act", 0.1, "setting", 11, "button", 2, "act", 0.1, "told", 0, "key", 1, "act", 0.1, "told", 0, "key", 0, "act", 0.1, "told", 0, "setting", 10, "act", 0.1, "button", 3,
                "button", 4, "act", 0.1, "draw", 0, "portrait", 1, "act", 0.1, "draw", 0, "over", 1, "act", 0.1, "campaign", 1, "act", 0.1, "waiting", 1, "act", 0.1, "waiting", 0, "button", 2, "act", 0.1, "button", 2, "over", 0, "button", 5, "campaign", 0, "act", 0.1, "button", 5, "button", 4, "act", 0.1, "portrait", 0, "locked", 1, "act", 0.1, "button", 4, "act", 0.1, "locked", 0, "campaign", 1, "afterOver", 1, "act", 0.1, "afterOver", 0, "act", 0.1, "campaign", 0,
                "client", 1, "act", 0.1, "draw", 0, "button", 4, "button", 5, "chat", 1, "button", 5, "chat", 0, "locked", 1, "act", 0.1, "locked", 0, "clear", 0, "unit", -1, "clear", 0, "unit", 0, "client", 0, "act", 0.1, "hide", 1, "act", 0.1, "hide", 0, "act", 0.1, "unpausable", 0, "act", 0.1, "act", 0.4, "delta", 100, "act", 0.1, "delta", 1,
                "waves", 1, "bosses", 2, "act", 0.1, "portrait", 1, "act", 0.1, "portrait", 0, "bosses", 0, "sending", 1, "act", 0.1, "act", 0.1, "draw", 0, "button", 0, "enemies", 3, "act", 0.1, "act", 0.1};
            case "phoneEditor" -> new Object[]{"act", 0.1, "act", 0.1, "draw", 0,
                "editor", 1, "act", 0.1, "act", 0.1, "carry", 1, "act", 0.1, "act", 0.1, "carry", 0, "setting", 13, "act", 0.1, "act", 0.4, "draw", 0, "carry", 1, "act", 0.1, "act", 0.1, "act", 0.1, "carry", 2, "act", 0.1, "act", 0.1, "act", 0.1, "portrait", 1, "act", 0.1, "act", 0.1, "act", 0.1, "carry", 0, "portrait", 0, "act", 0.1, "act", 0.1, "search", 2, "act", 0.1, "pick", 0, "chosen", 0, "act", 0.1, "pick", 0, "pick", 0, "chosen", 0, "act", 0.1, "act", 0.3, "search", 3, "act", 0.1, "pick", 0, "pick", 0, "chosen", 0, "act", 0.1, "act", 0.3, "search", 0, "act", 0.1, "pick", 3, "pick", 3, "chosen", 0, "act", 0.1, "act", 0.3, "act", 1, "pick", 4, "chosen", 0, "act", 0.1, "act", 1, "setting", 12, "act", 0.4, "act", 0.1, "editor", 0, "act", 0.1};
            default -> random(new java.util.Random(name.hashCode()));
        };
    }

    static Object[] random(java.util.Random rand){
        Object[][] ops = {{"button", 0, 0, 1, 2, 2, 3, 4, 4, 5}, {"setting", 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11}, {"key", 0, 0, 1, 2}, {"focus", 0, 0, 1}, {"chat", 0, 1}, {"hide", 0, 0, 0, 1}, {"margins", 0, 12, 340}, {"portrait", 0, 0, 1}, {"client", 0, 1}, {"server", 0, 0, 1}, {"admin", 0, 1}, {"waiting", 0, 0, 0, 1}, {"near", 0, 1}, {"saving", 0, 1}, {"spawning", 0, 0, 1}, {"waitingWave", 0, 0, 1},
            {"state", 1, 2, 2, 2}, {"over", 0, 0, 1}, {"afterOver", 0, 0, 1}, {"campaign", 0, 0, 1}, {"locked", 0, 0, 1}, {"unpausable", 0}, {"time", 0, 5, 17, 40}, {"waves", 0, 1, 1, 1}, {"sending", 0, 1, 1}, {"timer", 0, 1, 1}, {"attack", 0, 0, 1}, {"wave", 1, 2, 9, 30}, {"winWave", 0, 0, 1, 9, 30}, {"wavetime", 0, 59, 61, 3700, 8000}, {"enemies", 0, 0, 0, 1, 5}, {"mission", 0, 0, 0, 1, 2}, {"factories", 0, 0, 600}, {"present", 0, 1, 2, 3},
            {"objectives", 0, 0, 0, 2, 6}, {"bosses", 0, 0, 1, 3, 8}, {"unit", 0, 1, 1, 2, 3, 4, -1}, {"team", 0, 0, 1}, {"health", 1, 0.7, 0.3}, {"shield", 0, 60, 300}, {"ammo", 0, 0.25, 1}, {"load", 0, 1, 2}, {"status", 60, 1005, 2300}, {"unstatus", 0}, {"clear", 0}, {"attacked", 0}, {"cores", 0, 1, 1}, {"text", 0, 1}, {"untext", 0, 1}, {"reset", 0}, {"delta", 1, 1, 2.5, 30}, {"tps", -1, 20}};
        Object[] steps = new Object[2 * 160];
        for(int i = 0; i < steps.length; i += 2){
            Object[] op = ops[rand.nextInt(ops.length)];
            int turn = i / 2 % 8;
            steps[i] = turn == 7 ? "draw" : turn % 2 == 1 ? "act" : op[0];
            steps[i + 1] = turn == 7 ? 0 : turn % 2 == 1 ? 0.1 : op[1 + rand.nextInt(op.length - 1)];
        }
        return steps;
    }

    @Test
    public void write() throws Exception{
        String[][] words = {{"guardian", "Tap"}, {"wave", "abc {0}"}, {"wave.cap", "cab {0}/{1}"}, {"wave.enemy", "{0} b"}, {"wave.enemies", "{0} bb"}, {"wave.enemycore", "{0} core"}, {"wave.enemycores", "{0} cores"}, {"wave.waiting", "in {0}"}, {"wave.waveInProgress", "abcab"}, {"waiting", "ba"},
            {"rules.unitfactoryactivation.objective", "cab {0}"}, {"sector.curcapture", "bab"}, {"wave.guardianwarn", "abc {0} cab"}, {"wave.guardianwarn.one", "abc {0} b"}, {"sector.capture", "a {0}"}, {"sector.lost", "b {0}"}, {"sector.attacked", "c {0}"}, {"sector.capture.current", "aa"}, {"sector.curlost", "bb"}, {"paused", "Tap"}, {"pause.disabled", "Tap abc"}, {"waiting.players", "abcabc"}, {"coreattack", "Tap core"}, {"nearpoint", "Map"}, {"saving", "ccc"}, {"unlocked", "Fab"}, {"none.found", "cc"}, {"players.search", "a"},
            {"showui", "Mac {0} {1}"}, {"fps", "a {0}"}, {"ping", "b {0}"}, {"tps", "c {0}"}, {"memory", "ab {0}"}, {"memory2", "ba {0} {1}"}, {"unit.billions", "b"}, {"unit.millions", "m"}, {"unit.thousands", "k"}};
        ObjectMap<String, String> texts = new ObjectMap<>();
        for(String[] word : words) texts.put(word[0], word[1]);
        record("units-hud", texts, out -> {
            Events.clear();
            Vars.content.init();
            Core.camera = new Camera();
            Core.camera.position.set(80.5f, 60.25f);
            Core.camera.resize(200f, 150f);
            Core.camera.update();
            for(ContentType type : new ContentType[]{ContentType.item, ContentType.unit, ContentType.status}) for(Content content : Vars.content.getBy(type)) shown((UnlockableContent)content);
            // a block without an icon isn't in the editor's list, which is long
            for(Block block : Vars.content.blocks()){
                block.localizedName = block.name;
                block.uiIcon = Core.atlas.find("error");
            }
            for(String name : SHOWN) shown(Vars.content.block(name));
            field(Fonts.class, null, "stringIcons", ObjectMap.of("dagger", "a", "fortress", "b"));
            Sounds.uiFavorite = tone("favorite");
            Sounds.uiNotify = tone("notify");
            // what a payload shows
            Blocks.router.fullIcon = Blocks.router.uiIcon;
            UnitTypes.alpha.fullIcon = UnitTypes.alpha.uiIcon;
            UI.billions = "b";
            UI.millions = "m";
            UI.thousands = "k";
            StringJoiner bundle = new StringJoiner(",\n", "{\n", "\n}");
            for(String key : texts.keys().toSeq().sort()) bundle.add(str(key) + ": " + str(texts.get(key)));
            out.add("\"bundle\": " + bundle);
            for(String name : CASES) out.add("\"" + name + "\": " + shorter(play(hud(name))));
        });
    }
}
