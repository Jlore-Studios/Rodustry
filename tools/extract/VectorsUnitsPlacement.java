// Rodustry: original file (GPL-3.0).
// The units lane's vectors for PlacementFragment: the blocks and their categories, the keys that pick them, what is
// hovered over, and the units commanded, step by step. Written to RODUSTRY_OUT/vectors/units-placement.json for
// tests/core/ui/fragments/PlacementFragment.spec.luau, whose ops and stand-ins are the same. It needs
// VectorsUnitsFragments.java and what that needs beside it.
//
// What hovers tells its name in the table: a unit's, a building's or a tile's own display has vectors of its own.
package rodustry;

import arc.*;
import arc.func.*;
import arc.graphics.*;
import arc.input.*;
import arc.math.geom.*;
import arc.mock.*;
import arc.scene.*;
import arc.scene.event.*;
import arc.scene.ui.*;
import arc.scene.ui.layout.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.ai.*;
import mindustry.ai.types.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.core.GameState.*;
import mindustry.ctype.*;
import mindustry.entities.units.*;
import mindustry.game.EventType.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.input.*;
import mindustry.type.*;
import mindustry.ui.*;
import mindustry.ui.dialogs.*;
import mindustry.ui.fragments.*;
import mindustry.world.*;
import mindustry.world.blocks.*;
import mindustry.world.meta.*;
import mindustry.world.modules.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.util.*;

import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;
import static rodustry.VectorsUnitsFragments.*;

public class VectorsUnitsPlacement{
    static boolean hudShown, chatShown, consoleShown, shift, control;
    static float mouseX, mouseY;
    static int tapped;
    static KeyBind[] keys;

    static class Hud extends HudFragment{ @Override public boolean shown(){ return hudShown; } }
    static class Chat2 extends ChatFragment{ @Override public boolean shown(){ return chatShown; } }
    static class Console2 extends ConsoleFragment{ @Override public boolean shown(){ return consoleShown; } }
    static class Info extends ContentInfoDialog{ @Override public void show(UnlockableContent content){ tell("info", content.name); } }
    static class Ui extends UI{ @Override public void showInfoFade(String info){ tell("fade", info); } }
    static class Input3 extends DesktopInput{ @Override public void buildPlacementUI(Table table){ table.add("abc").left(); } }

    static class Keys extends MockInput{
        @Override public int mouseX(){ return (int)mouseX; }
        @Override public int mouseY(){ return (int)mouseY; }
        @Override public boolean keyTap(KeyBind key){ return tapped >= 0 && keys[tapped] == key; }
        @Override public boolean keyDown(KeyCode key){ return shift && key == KeyCode.shiftLeft || control && key == KeyCode.controlLeft; }
    }

    // made without its constructor: it has the queue of the application it's for
    static class App extends arc.backend.headless.HeadlessApplication{
        App(){ super(null); }
        @Override public void setClipboardText(String text){ tell("clipboard", Integer.toHexString(text.charAt(0)), text.length()); }
    }

    /** An item module that tells of its flow. */
    static class Items2 extends ItemModule{
        String name;
        Items2(String name){ this.name = name; }
        @Override public void updateFlow(){ tell(name, "items flow"); }
        @Override public void stopFlow(){ tell(name, "items stop"); }
    }
    static class Liquids2 extends LiquidModule{
        String name;
        Liquids2(String name){ this.name = name; }
        @Override public void updateFlow(){ tell(name, "liquids flow"); }
        @Override public void stopFlow(){ tell(name, "liquids stop"); }
    }

    static class Built extends Building{
        String name;
        Object config;
        boolean fog, hidden;
        @Override public Object config(){ return config; }
        @Override public boolean inFogTo(Team team){ return fog; }
        @Override public boolean displayable(){ return !hidden; }
        @Override public void display(Table table){ table.add(name); }
    }

    static class Current extends ConstructBlock.ConstructBuild{
        Current(){ ((ConstructBlock)ConstructBlock.get(1)).super(); }
        @Override public boolean inFogTo(Team team){ return false; }
        @Override public void display(Table table){ table.add("current"); }
    }

    static class Flier extends UnitEntity{
        @Override public void display(Table table){ table.add("flier"); }
    }

    static class Ground extends Tile{
        Ground(int x, int y){ super(x, y); }
        @Override public void display(Table table){ table.add("ground " + x); }
    }

    static Object get(PlacementFragment f, String name) throws Exception{ return field(PlacementFragment.class, f, name); }
    static void set(PlacementFragment f, String name, Object value) throws Exception{ field(PlacementFragment.class, f, name, value); }

    static String name(Object of){
        return of == null ? "null" : of instanceof UnlockableContent c ? c.name : of instanceof Built b ? b.name : of instanceof Current ? "current" : of instanceof Flier ? "flier" : of instanceof Unit u ? u.type.name : of instanceof Tile t ? "tile " + t.x : of.toString();
    }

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

    static final String[] BUTTONS = {"block-conveyor", "block-router", "block-junction", "block-duo", "block-copper-wall", "block-sorter", "category-turret", "category-production", "category-distribution", "category-defense", "category-power", "blockinfo", "category-units"};

    static Case placement(int seed) throws Exception{
        Case c = fragment();
        java.util.Random rand = new java.util.Random(seed);
        hudShown = true;
        chatShown = consoleShown = shift = control = Vars.mobile = false;
        mouseX = 142;
        mouseY = 379;
        tapped = -1;
        Events.clear();
        Block[] UNLOCKS = {Blocks.conveyor, Blocks.junction, Blocks.router, Blocks.duo, Blocks.copperWall, Blocks.mechanicalDrill, Blocks.sorter, Blocks.scatter, Blocks.itemBridge, Blocks.titaniumConveyor, Blocks.hail, Blocks.distributor};
        for(Block block : Vars.content.blocks()) field(UnlockableContent.class, block, "unlocked", false);
        for(int i = 0; i < 5; i++) field(UnlockableContent.class, UNLOCKS[i], "unlocked", true);
        for(Block block : Vars.content.blocks()) block.lastConfig = null;

        GameState state = Vars.state = new GameState();
        state.set(State.playing);
        state.rules.sector = seed == 0 || seed == 5 ? null : SectorPresets.groundZero.sector;
        state.rules.planet = Planets.serpulo;
        for(int i = 0; i < 5; i++) state.rules.researched.add(UNLOCKS[i]);
        Tiles tiles = Vars.world.tiles = new Tiles(20, 20);
        for(int x = 0; x < 20; x++) for(int y = 0; y < 20; y++) tiles.set(x, y, new Ground(x, y));
        for(Tile tile : tiles) field(Tile.class, tile, "floor", Blocks.stone);
        field(Tile.class, tiles.get(1, 14), "overlay", Blocks.oreCopper);
        field(Tile.class, tiles.get(2, 14), "block", Blocks.sandWall);
        field(Tile.class, tiles.get(3, 14), "floor", Blocks.water);
        field(Tile.class, tiles.get(4, 14), "overlay", Blocks.characterOverlayWhite);
        tiles.get(4, 14).overlayData = (byte)(3 << 6 | 5);

        Unit[] units = {UnitTypes.alpha.create(Team.sharded), UnitTypes.dagger.create(Team.sharded)};
        for(Unit unit : units) unit.spawnedByCore = true;
        Player player = Vars.player = Player.create();
        player.team(Team.sharded);
        player.unit(units[0]);
        Building core = place(Blocks.coreShard, Team.sharded, 17, 17);
        Seq<mindustry.world.blocks.storage.CoreBlock.CoreBuild> cores = Team.sharded.data().cores;
        cores.add((mindustry.world.blocks.storage.CoreBlock.CoreBuild)core);
        core.items = new ItemModule();

        // what can be picked or hovered over: at 2, 10 and up
        Building[] builds = new Building[5];
        for(int i = 0; i < 4; i++){
            Built build = new Built();
            build.name = new String[]{"abc", "bcaab", "c", "cab"}[i];
            build.block = new Block[]{Blocks.sorter, Blocks.router, Blocks.liquidRouter, Blocks.scrapWall}[i];
            build.team = i == 1 ? Team.crux : Team.sharded;
            build.config = i == 0 ? Items.lead : null;
            if(i != 3) build.items = new Items2(build.name);
            if(i >= 2) build.liquids = new Liquids2(build.name);
            builds[i] = build;
        }
        Current current = new Current();
        current.block = ConstructBlock.get(1);
        current.team = Team.sharded;
        current.current = Blocks.junction;
        builds[4] = current;
        for(int i = 0; i < 5; i++){
            Tile tile = tiles.get(2 + i, 10);
            field(Tile.class, tile, "block", builds[i].block);
            tile.build = builds[i];
            builds[i].tile = tile;
        }

        Flier flier = new Flier();
        flier.setType(UnitTypes.flare);
        flier.team = Team.sharded;
        flier.set(8f, 40f);
        // only what is in the world can be hovered over
        VectorsUnits.field(flier, "added").set(flier, true);
        VectorsUnits.field(units[0], "added").set(units[0], true);

        // the units to command
        UnitType[] types = {UnitTypes.dagger, UnitTypes.dagger, UnitTypes.nova, UnitTypes.mono, UnitTypes.poly, UnitTypes.mega, UnitTypes.flare, UnitTypes.crawler, UnitTypes.fortress, UnitTypes.horizon, UnitTypes.renale, Vars.content.unit("dummy"), Vars.content.unit("scathe-missile")};
        Unit[] army = new Unit[types.length];
        for(int i = 0; i < types.length; i++){
            army[i] = types[i].create(Team.sharded);
            army[i].id = 101 + i;
            CommandAI ai = new CommandAI();
            army[i].controller(ai);
            ai.command = types[i].defaultCommand == null ? types[i].commands.first() : types[i].defaultCommand;
        }

        client = seed % 2 == 1;
        Vars.net = new mindustry.net.Net(null){
            @Override public boolean active(){ return client; }
            @Override public boolean client(){ return client; }
            @Override public boolean server(){ return false; }
            @Override public void send(Object packet, boolean reliable){
                if(packet instanceof SetUnitCommandCallPacket p) tell("setUnitCommand", Arrays.toString(p.unitIds).replaceAll("[ \\[\\]]", ""), p.command.name, reliable);
                else if(packet instanceof SetUnitStanceCallPacket p) tell("setUnitStance", Arrays.toString(p.unitIds).replaceAll("[ \\[\\]]", ""), p.stance.name, p.enable, reliable);
                else tell(packet.getClass().getSimpleName());
            }
        };
        Core.input = new Keys();
        if(!(Core.app instanceof App)){
            App app = blank(App.class);
            field(arc.backend.headless.HeadlessApplication.class, app, "runnables", posted());
            Core.app = app;
        }
        UI ui = Vars.ui = blank(Ui.class);
        ui.chatfrag = blank(Chat2.class);
        ui.consolefrag = blank(Console2.class);
        ui.hudfrag = blank(Hud.class);
        ui.content = blank(Info.class);
        Vars.control = blank(Control.class);
        InputHandler input = Vars.control.input = blank(Input3.class);
        input.selectedUnits = new Seq<>();
        Events.on(BlockInfoEvent.class, e -> tell("blockInfoEvent"));
        Events.run(Trigger.unitCommandChange, () -> tell("changed"));

        keys = new KeyBind[]{Binding.blockSelect01, Binding.blockSelect02, Binding.blockSelect03, Binding.blockSelect04, Binding.blockSelect05, Binding.blockSelect06, Binding.blockSelect07, Binding.blockSelect08, Binding.blockSelect09, Binding.blockSelect10,
            Binding.blockSelectLeft, Binding.blockSelectRight, Binding.blockSelectUp, Binding.blockSelectDown, Binding.categoryPrev, Binding.categoryNext, Binding.blockInfo, Binding.pick,
            UnitStance.stop.keybind, UnitStance.holdFire.keybind, UnitCommand.moveCommand.keybind, UnitCommand.rebuildCommand.keybind};

        PlacementFragment f = new PlacementFragment();
        Group[] root = {null};
        Element[] other = {null, null};
        long[] fresh = {0};
        c.build = to -> {
            root[0] = to;
            f.build(to);
            to.addChild(other[0] = new TextField("abc"));
        };
        // a frame, whose keys and late are the step before's
        boolean[] late = {true};
        // orders are sent on a client alone, and what is unlocked in a campaign is the host's there
        op(c, "client", v -> { client = v > 0; if(!client && tapped > 17) tapped = -1; });
        op(c, "research", v -> { if(!state.rules.researched.remove(UNLOCKS[(int)v])) state.rules.researched.add(UNLOCKS[(int)v]); });
        op(c, "tap", v -> tapped = v > 17 && !client ? -1 : (int)v);
        op(c, "late", v -> late[0] = v > 0);
        op(c, "frame", v -> {
            // the combo's clock: long ago, or just now
            set(f, "blockSelectSeqMillis", fresh[0] = late[0] ? 0L : Time.millis() + 1000000L);
        });
        op(c, "after", v -> {
            tell(tapped >= 0, (long)get(f, "blockSelectSeqMillis") != fresh[0]);
            tapped = -1;
        });
        op(c, "shift", v -> shift = v > 0);
        op(c, "mouse", v -> { mouseX = (int)v / 1000; mouseY = (int)v % 1000; });
        op(c, "hud", v -> hudShown = v > 0);
        op(c, "chat", v -> chatShown = v > 0);
        op(c, "console", v -> consoleShown = v > 0);
        op(c, "focus", v -> Core.scene.setKeyboardFocus(v > 0 ? other[0] : null));
        op(c, "button", v -> { Button b = root[0].find(BUTTONS[(int)v]); if(b != null) b.fireClick(); });
        op(c, "enter", v -> { Element b = root[0].find(BUTTONS[(int)v]); if(b != null) pointer(b, InputEvent.InputEventType.enter); });
        op(c, "exit", v -> { Element b = root[0].find(BUTTONS[(int)v]); if(b != null) pointer(b, InputEvent.InputEventType.exit); });
        op(c, "block", v -> input.block = v < 0 ? null : UNLOCKS[(int)v]);
        op(c, "unlock", v -> {
            field(UnlockableContent.class, UNLOCKS[(int)v], "unlocked", true);
            Events.fire(new UnlockEvent(UNLOCKS[(int)v]));
        });
        op(c, "item", v -> Events.fire(new UnlockEvent(Items.lead)));
        op(c, "load", v -> Events.fire(new WorldLoadEvent()));
        op(c, "reset", v -> Events.fire(new ResetEvent()));
        op(c, "update", v -> Events.fire(Trigger.update));
        op(c, "rebuild", v -> f.rebuild());
        op(c, "campaign", v -> state.rules.sector = v > 0 ? SectorPresets.groundZero.sector : null);
        op(c, "erekir", v -> { state.rules.planet = v > 0 ? Planets.erekir : Planets.serpulo; state.rules.env = v > 0 ? Planets.erekir.defaultEnv : Vars.defaultEnv; });
        op(c, "space", v -> state.rules.env = v > 0 ? Env.space : Vars.defaultEnv);
        op(c, "ban", v -> { if(!state.rules.bannedBlocks.remove(UNLOCKS[(int)v])) state.rules.bannedBlocks.add(UNLOCKS[(int)v]); });
        op(c, "limit", v -> { state.rules.blockLimits.put(Blocks.router, (int)v); Team.sharded.data().getBuildings(Blocks.router).clear(); Team.sharded.data().getBuildings(Blocks.router).add(builds[1]); });
        op(c, "editor", v -> state.rules.editor = v > 0);
        op(c, "editing", v -> state.set(v > 0 ? State.playing : State.paused));
        op(c, "infinite", v -> state.rules.infiniteResources = v > 0);
        op(c, "cost", v -> state.rules.buildCostMultiplier = v);
        op(c, "stock", v -> { for(Item item : Vars.content.items()) core.items.set(item, (int)v); });
        op(c, "core", v -> { cores.clear(); if(v > 0) cores.add((mindustry.world.blocks.storage.CoreBlock.CoreBuild)core); });
        op(c, "team", v -> player.team(v > 0 ? Team.blue : Team.sharded));
        op(c, "unit", v -> player.unit(units[(int)v]));
        op(c, "mobile", v -> Vars.mobile = v > 0);
        op(c, "fog", v -> ((Built)builds[0]).fog = v > 0);
        op(c, "hidden", v -> ((Built)builds[1]).hidden = v > 0);
        op(c, "plan", v -> {
            units[0].plans.clear();
            // over the tile at 2, 10: one that breaks, one of two tiles, one with a config
            if(v == 1) units[0].plans.addLast(new BuildPlan(2, 10));
            if(v == 2) units[0].plans.addLast(new BuildPlan(1, 9, 0, Blocks.mechanicalDrill, null));
            if(v == 3) units[0].plans.addLast(new BuildPlan(2, 10, 0, Blocks.sorter, Items.copper));
        });
        op(c, "fly", v -> {
            Team.sharded.data().tree().clear();
            if(v > 0) Team.sharded.data().tree().insert(flier);
        });
        op(c, "type", v -> flier.type = v > 0 ? UnitTypes.mono : UnitTypes.flare);
        op(c, "scroll", v -> ((ScrollPane)get(f, "blockPane")).setScrollYForce(v));
        op(c, "limits", v -> { state.rules.limitMapArea = v > 0; state.rules.limitX = state.rules.limitY = 0; state.rules.limitWidth = 4; state.rules.limitHeight = 20; });
        op(c, "margin", v -> Core.scene.marginBottom = v);
        op(c, "commanding", v -> input.commandMode = v > 0);
        op(c, "army", v -> {
            // each unit whose bit is on
            input.selectedUnits.clear();
            for(int i = 0; i < army.length; i++) if(((int)v & 1 << i) != 0) input.selectedUnits.add(army[i]);
        });
        op(c, "change", v -> Events.fire(Trigger.unitCommandChange));
        op(c, "ai", v -> army[(int)v].controller(new GroundAI()));
        op(c, "order", v -> { CommandAI ai = (CommandAI)army[(int)v / 10].controller(); ai.command = army[(int)v / 10].type.commands.get((int)v % 10 % army[(int)v / 10].type.commands.size); });
        op(c, "stance", v -> { CommandAI ai = (CommandAI)army[(int)v / 10].controller(); ai.setStance(Vars.content.unitStances().get((int)v % 10)); });
        // the nth of the command table's buttons, or of the units there
        op(c, "command", v -> {
            Seq<Element> buttons = new Seq<>();
            ((Table)get(f, "commandTable")).forEach(e -> { if(e instanceof ImageButton) buttons.add(e); });
            if(client && (int)v < buttons.size) buttons.get((int)v).fireClick();
        });
        op(c, "pick", v -> stack(f, (int)v, KeyCode.mouseLeft));
        op(c, "drop", v -> stack(f, (int)v, KeyCode.mouseRight));
        op(c, "point", v -> { Element e = stackAt(f, (int)v); if(e != null) pointer(e, InputEvent.InputEventType.enter); });
        op(c, "tell", v -> {
            StringBuilder selected = new StringBuilder();
            ObjectMap<Category, Block> blocks = (ObjectMap<Category, Block>)get(f, "selectedBlocks");
            for(Category cat : Category.all) selected.append(name(blocks.get(cat))).append(",");
            StringBuilder ids = new StringBuilder();
            for(Unit unit : input.selectedUnits) ids.append(unit.id).append(",");
            tell(f.currentCategory.name(), name(input.block), input.block == null ? "none" : name(input.block.lastConfig), name(get(f, "menuHoverBlock")), name(f.hover()), get(f, "blockSelectSeq"), get(f, "blockSelectEnd"), ((ObjectFloatMap<Category>)get(f, "scrollPositions")).get(f.currentCategory, -1f),
                name(get(f, "lastFlowBuild")), name(get(f, "nextFlowBuild")), ((Element)get(f, "toggler")).getZIndex(), selected, ids);
        });
        op(c, "control", v -> control = v > 0);
        op(c, "close", v -> {
            for(Block block : UNLOCKS) field(UnlockableContent.class, block, "unlocked", false);
            state.rules.researched.clear();
        });
        op(c, "turned", v -> tell(input.rotation));
        op(c, "self", v -> { units[0].set(8f, 40f); Team.sharded.data().tree().clear(); if(v > 0) Team.sharded.data().tree().insert(units[0]); });
        op(c, "hoverable", v -> flier.type.hoverable = v > 0);
        op(c, "away", v -> flier.set(8f + v, 40f));
        op(c, "name", v -> {
            UNLOCKS[0].localizedName = v > 0 ? "abc cab abc cab abc cab abc cab abc" : "conveyor";
            Items.copper.localizedName = v > 0 ? "abc cab abc cab abc cab abc cab abc" : "copper";
        });
        // a finger that comes to one of the units or the buttons
        op(c, "hold", v -> { Element e = stackAt(f, (int)v); if(e != null) touched(e); });
        op(c, "holdCommand", v -> { Element e = commandAt(f, (int)v); if(e != null) touched(e); });
        op(c, "wheel", v -> Core.scene.setScrollFocus((Element)get(f, "blockPane")));
        op(c, "wheeled", v -> tell(Core.scene.getScrollFocus() == get(f, "blockPane")));
        Object[] steps = seed == 0 ? written() : seed == 5 ? more() : random(rand);
        Seq<Object> all = new Seq<>();
        for(int i = 0; i < steps.length; i += 2){
            if(steps[i].equals("act")) all.add("frame", 0);
            all.add(steps[i], steps[i + 1]);
            if(steps[i].equals("act")) all.add("after", 0);
            all.add("tell", 0);
        }
        c.steps = all.toArray(Object.class);
        return c;
    }

    /** The nth of the units commanded, if they show. */
    static Element stackAt(PlacementFragment f, int n) throws Exception{
        if(((Table)get(f, "commandTable")).getScene() == null) return null;
        Seq<Element> stacks = new Seq<>();
        ((Table)get(f, "commandTable")).forEach(e -> { if("stack amount".equals(e.name)) stacks.add(e.parent.parent); });
        return n < stacks.size ? stacks.get(n) : null;
    }

    static Element commandAt(PlacementFragment f, int n) throws Exception{
        Seq<Element> buttons = new Seq<>();
        ((Table)get(f, "commandTable")).forEach(e -> { if(e instanceof ImageButton) buttons.add(e); });
        return n < buttons.size && buttons.get(n).getScene() != null ? buttons.get(n) : null;
    }

    static void touched(Element e){
        InputEvent event = new InputEvent();
        event.type = InputEvent.InputEventType.enter;
        event.pointer = 0;
        e.fire(event);
    }

    static void stack(PlacementFragment f, int n, KeyCode key) throws Exception{
        Element e = stackAt(f, n);
        if(e == null) return;
        for(InputEvent.InputEventType type : new InputEvent.InputEventType[]{InputEvent.InputEventType.touchDown, InputEvent.InputEventType.touchUp}){
            InputEvent event = new InputEvent();
            event.type = type;
            event.keyCode = key;
            // over its icon: what isn't touchable isn't clicked
            Vec2 at = e.localToStageCoordinates(new Vec2(e.getWidth() / 2f, e.getHeight() / 2f));
            event.stageX = at.x;
            event.stageY = at.y;
            e.fire(event);
        }
    }

    /** A step on, a value after it: act is a frame, with the keys tapped before it. */
    static Object[] written(){
        return new Object[]{
            // everything there is, with nothing picked: what hovers, and the flow of what did
            "act", 0.1, "draw", 0, "update", 0, "update", 0, "act", 0.1, "mouse", 174379, "act", 0.1, "update", 0, "act", 0.1, "mouse", 206379, "act", 0.1, "update", 0, "act", 0.1, "mouse", 238379, "act", 0.1, "update", 0, "act", 0.1, "mouse", 270379, "act", 0.1, "draw", 0,
            "mouse", 110507, "act", 0.1, "act", 0.1, "mouse", 142507, "act", 0.1, "mouse", 174507, "act", 0.1, "mouse", 206507, "act", 0.1, "mouse", 2002, "act", 0.1, "mouse", 700100, "act", 0.1, "fly", 1, "mouse", 110219, "act", 0.1, "act", 0.1, "type", 1, "act", 0.1, "act", 0.1, "type", 0,
            "fog", 1, "mouse", 142379, "act", 0.1, "act", 0.1, "fog", 0, "act", 0.1, "hidden", 1, "mouse", 174379, "act", 0.1, "act", 0.1, "hidden", 0, "limits", 1, "mouse", 206379, "act", 0.1, "act", 0.1, "mouse", 142379, "act", 0.1, "act", 0.1, "limits", 0,
            // a block, its cost and what stops it, before the campaign's few blocks
            "block", 0, "act", 0.1, "act", 0.1, "draw", 0, "core", 0, "act", 0.1, "core", 1, "stock", 0, "act", 0.1, "stock", 1, "cost", 3, "act", 0.1, "stock", 2, "act", 0.1, "stock", 3, "act", 0.1, "cost", 1, "cost", 2.5, "act", 0.1, "cost", 1, "infinite", 1, "act", 0.1, "infinite", 0, "stock", 1500, "act", 0.1, "block", 7, "act", 0.1, "draw", 0, "block", 11, "act", 0.1, "mobile", 1, "block", 9, "act", 0.1, "mobile", 0,
            "scroll", 40, "act", 0.1, "tap", 15, "act", 0.1, "act", 0.1, "scroll", 25, "act", 0.1, "tap", 14, "act", 0.1, "act", 0.1, "draw", 0, "tap", 14, "act", 0.1, "act", 0.1,
            "campaign", 1, "rebuild", 0, "act", 0.1, "act", 0.1, "draw", 0,
            "unit", 1, "act", 0.1, "block", 2, "act", 0.1, "act", 0.1, "unit", 0, "space", 1, "act", 0.1, "act", 0.1, "space", 0, "ban", 2, "act", 0.1, "act", 0.1, "ban", 2, "act", 0.1, "limit", 1, "act", 0.1, "act", 0.1, "team", 1, "act", 0.1, "act", 0.1, "team", 0, "editor", 1, "act", 0.1, "act", 0.1, "editor", 0, "limit", 2, "act", 0.1, "limit", 0, "act", 0.1, "block", 11, "act", 0.1, "act", 0.1, "block", -1, "act", 0.1,
            // the buttons
            "button", 0, "act", 0.1, "act", 0.1, "draw", 0, "button", 0, "act", 0.1, "button", 0, "button", 1, "act", 0.1, "shift", 1, "button", 0, "button", 1, "button", 2, "shift", 0, "act", 0.1, "enter", 2, "act", 0.1, "act", 0.1, "enter", 0, "act", 0.1, "exit", 2, "act", 0.1, "exit", 0, "act", 0.1, "button", 11, "act", 0.1, "enter", 1, "act", 0.1, "button", 11, "button", 1, "act", 0.1, "button", 11, "exit", 1, "act", 0.1, "ban", 2, "act", 0.1, "button", 1, "act", 0.1, "draw", 0, "button", 1, "act", 0.1, "ban", 2, "act", 0.1,
            "button", 6, "act", 0.1, "button", 3, "act", 0.1, "button", 9, "act", 0.1, "act", 0.1, "button", 4, "act", 0.1, "button", 8, "act", 0.1, "act", 0.1, "button", 10, "block", -1, "button", 7, "act", 0.1, "button", 12, "act", 0.1, "act", 0.1,
            // the keys: a category, then a block by one number or two
            "late", 1, "block", -1, "tap", 0, "act", 0.1, "act", 0.1, "block", 0, "tap", 2, "act", 0.1, "act", 0.1, "late", 0, "tap", 0, "act", 0.1, "tap", 1, "act", 0.1, "late", 1, "tap", 4, "act", 0.1, "tap", 2, "act", 0.1, "late", 0, "tap", 1, "act", 0.1, "tap", 9, "act", 0.1, "tap", 2, "act", 0.1, "late", 1, "tap", 2, "act", 0.1, "late", 0, "tap", 0, "act", 0.1, "tap", 0, "act", 0.1, "late", 0, "tap", 2, "act", 0.1, "late", 1, "tap", 2, "act", 0.1, "late", 0, "tap", 0, "act", 0.1, "tap", 9, "act", 0.1, "act", 0.1,
            "tap", 2, "act", 0.1, "block", 0, "tap", 11, "act", 0.1, "tap", 11, "act", 0.1, "tap", 11, "act", 0.1, "tap", 11, "act", 0.1, "tap", 10, "act", 0.1, "tap", 10, "act", 0.1, "tap", 12, "act", 0.1, "tap", 12, "act", 0.1, "tap", 13, "act", 0.1, "tap", 13, "act", 0.1, "unlock", 6, "act", 0.1, "unlock", 8, "act", 0.1, "unlock", 9, "act", 0.1, "act", 0.1, "draw", 0, "tap", 12, "act", 0.1, "tap", 12, "act", 0.1, "tap", 13, "act", 0.1, "tap", 13, "act", 0.1, "tap", 11, "act", 0.1, "tap", 12, "act", 0.1, "tap", 13, "act", 0.1, "tap", 10, "act", 0.1, "tap", 12, "act", 0.1, "item", 0, "act", 0.1,
            "unlock", 11, "act", 0.1, "tap", 12, "act", 0.1, "tap", 12, "act", 0.1, "tap", 13, "act", 0.1, "tap", 13, "act", 0.1, "tap", 14, "act", 0.1, "tap", 14, "act", 0.1, "tap", 14, "act", 0.1, "tap", 15, "act", 0.1, "tap", 15, "act", 0.1, "tap", 15, "act", 0.1, "act", 0.1,
            "chat", 1, "tap", 15, "act", 0.1, "chat", 0, "console", 1, "tap", 15, "act", 0.1, "console", 0, "focus", 1, "tap", 15, "act", 0.1, "tap", 17, "act", 0.1, "focus", 0, "hud", 0, "tap", 15, "act", 0.1, "hud", 1, "act", 0.1,
            // what is known of a thing, by its key
            "block", -1, "mouse", 142379, "tap", 16, "act", 0.1, "mouse", 174379, "tap", 16, "act", 0.1, "unlock", 2, "mouse", 270379, "tap", 16, "act", 0.1, "mouse", 206507, "tap", 16, "act", 0.1, "block", 0, "tap", 16, "act", 0.1, "enter", 0, "tap", 16, "act", 0.1, "exit", 0, "block", 11, "ban", 11, "tap", 16, "act", 0.1, "ban", 11, "block", -1, "mouse", 110219, "tap", 16, "act", 0.1, "campaign", 0, "tap", 16, "act", 0.1, "campaign", 1, "fly", 0,
            // picking from the world
            "mouse", 142379, "tap", 17, "act", 0.1, "act", 0.1, "draw", 0, "mouse", 174379, "tap", 17, "act", 0.1, "mouse", 206379, "tap", 17, "act", 0.1, "mouse", 270379, "tap", 17, "act", 0.1, "fog", 1, "mouse", 142379, "tap", 17, "act", 0.1, "fog", 0, "plan", 1, "tap", 17, "act", 0.1, "block", -1, "plan", 2, "tap", 17, "act", 0.1, "plan", 3, "tap", 17, "act", 0.1, "plan", 0, "unit", 1, "block", -1, "tap", 17, "act", 0.1, "unit", 0, "mouse", 2002, "tap", 17, "act", 0.1,
            "editor", 1, "mouse", 110507, "tap", 17, "act", 0.1, "mouse", 142507, "tap", 17, "act", 0.1, "mouse", 174507, "tap", 17, "act", 0.1, "mouse", 206379, "tap", 17, "act", 0.1, "act", 0.1, "editor", 0, "tap", 17, "act", 0.1, "block", -1, "act", 0.1,
            // the world, the planet and the room there is
            "load", 0, "act", 0.1, "act", 0.1, "reset", 0, "act", 0.1, "tap", 15, "act", 0.1, "erekir", 1, "rebuild", 0, "act", 0.1, "act", 0.1, "draw", 0, "erekir", 0, "rebuild", 0, "act", 0.1, "margin", 20, "act", 0.1, "draw", 0, "margin", 0, "act", 0.1,
            // commanding
            "client", 1, "rebuild", 0, "act", 0.1, "research", 6, "rebuild", 0, "act", 0.1, "unlock", 5, "act", 0.1, "commanding", 1, "act", 0.1, "act", 0.1, "draw", 0, "tap", 15, "act", 0.1, "army", 1, "act", 0.1, "act", 0.1, "army", 3, "act", 0.1, "act", 0.1, "draw", 0, "command", 0, "command", 1, "command", 2, "stance", 1, "act", 0.1, "command", 2, "act", 0.1, "stance", 1, "act", 0.1, "army", 1023, "act", 0.1, "act", 0.1, "draw", 0, "command", 0, "command", 1, "command", 2, "command", 3, "command", 4, "command", 5, "command", 6, "command", 7, "command", 8, "command", 9, "command", 10, "order", 1, "order", 31, "order", 41, "act", 0.1, "act", 0.1, "ai", 0, "act", 0.1, "draw", 0,
            "tap", 18, "act", 0.1, "tap", 19, "act", 0.1, "tap", 20, "act", 0.1, "tap", 21, "act", 0.1, "point", 2, "act", 0.1, "act", 0.1, "pick", 2, "act", 0.1, "act", 0.1, "army", 63, "change", 0, "act", 0.1, "drop", 1, "act", 0.1, "act", 0.1, "army", 56, "act", 0.1, "act", 0.1, "tap", 21, "act", 0.1, "army", 0, "act", 0.1, "act", 0.1, "commanding", 0, "act", 0.1, "act", 0.1, "draw", 0, "commanding", 1, "rebuild", 0, "act", 0.1, "act", 0.1, "commanding", 0, "act", 0.1, "rebuild", 0, "act", 0.1, "act", 0.1, "draw", 0};
    }

    /** What the first case leaves: every block of the planet's, long combos, what is picked with its config, and units with few orders. */
    static Object[] more(){
        return new Object[]{
            // a category by its number, then blocks by one or two, up to the last there is and past it
            "act", 0.1, "late", 1, "tap", 2, "act", 0.1, "late", 0, "tap", 0, "act", 0.1, "act", 0.1, "tap", 9, "act", 0.1, "act", 0.1, "draw", 0,
            "late", 1, "tap", 2, "act", 0.1, "late", 0, "tap", 0, "act", 0.1, "tap", 0, "act", 0.1, "act", 0.1, "late", 1, "tap", 2, "act", 0.1, "late", 0, "tap", 0, "act", 0.1, "tap", 3, "act", 0.1, "act", 0.1, "late", 1, "tap", 2, "act", 0.1, "late", 0, "tap", 0, "act", 0.1, "tap", 4, "act", 0.1, "act", 0.1, "late", 1, "tap", 2, "act", 0.1, "late", 0, "tap", 0, "act", 0.1, "tap", 5, "act", 0.1, "act", 0.1,
            "late", 1, "tap", 2, "act", 0.1, "late", 0, "tap", 1, "act", 0.1, "tap", 0, "act", 0.1, "late", 1, "tap", 0, "act", 0.1, "late", 0, "tap", 1, "act", 0.1, "tap", 8, "act", 0.1, "act", 0.1, "late", 1, "tap", 2, "act", 0.1, "late", 0, "tap", 0, "act", 0.1, "tap", 8, "act", 0.1, "act", 0.1, "draw", 0, "late", 1, "tap", 2, "act", 0.1, "late", 0, "tap", 1, "act", 0.1, "tap", 9, "act", 0.1, "act", 0.1, "draw", 0, "late", 1, "tap", 2, "act", 0.1, "late", 0, "tap", 8, "act", 0.1, "act", 0.1, "tap", 0, "act", 0.1,
            // the walls of a sandbox, past the twentieth, and Erekir's
            "infinite", 1, "late", 1, "tap", 5, "act", 0.1, "late", 0, "tap", 0, "act", 0.1, "tap", 8, "act", 0.1, "act", 0.1, "draw", 0, "late", 1, "tap", 5, "act", 0.1, "late", 0, "tap", 1, "act", 0.1, "tap", 9, "act", 0.1, "act", 0.1, "draw", 0, "infinite", 0,
            "erekir", 1, "rebuild", 0, "late", 1, "tap", 2, "act", 0.1, "act", 0.1, "draw", 0, "erekir", 0, "rebuild", 0, "act", 0.1,
            // why one can't be placed
            "ban", 2, "block", 2, "act", 0.1, "act", 0.1, "draw", 0, "ban", 2, "act", 0.1,
            // from each of a row, up and down
            "block", 0, "late", 1, "tap", 2, "act", 0.1, "late", 0, "tap", 4, "act", 0.1, "tap", 12, "act", 0.1, "tap", 12, "act", 0.1, "tap", 12, "act", 0.1, "tap", 11, "act", 0.1, "tap", 12, "act", 0.1, "tap", 12, "act", 0.1, "tap", 12, "act", 0.1, "tap", 13, "act", 0.1, "tap", 13, "act", 0.1, "tap", 13, "act", 0.1, "tap", 11, "act", 0.1, "tap", 11, "act", 0.1, "tap", 13, "act", 0.1, "tap", 13, "act", 0.1, "tap", 13, "act", 0.1, "tap", 13, "act", 0.1, "tap", 10, "act", 0.1, "tap", 10, "act", 0.1, "act", 0.1,
            // a long name, over and picked
            "name", 1, "block", -1, "act", 0.1, "block", 0, "act", 0.1, "act", 0.1, "draw", 0, "name", 0, "block", -1, "act", 0.1,
            // the glyph a block has, if it has one, by either key
            "shift", 1, "button", 0, "act", 0.1, "button", 2, "act", 0.1, "shift", 0, "control", 1, "button", 0, "act", 0.1, "button", 2, "act", 0.1, "control", 0, "block", -1, "act", 0.1,
            // where the list was, and the wheel's focus
            "scroll", 40, "act", 0.1, "act", 0.1, "tap", 15, "act", 0.1, "act", 0.1, "tap", 14, "act", 0.1, "act", 0.1, "tell", 0, "wheel", 0, "wheeled", 0, "act", 0.1, "wheeled", 0, "mouse", 600100, "act", 0.1, "act", 0.1, "wheel", 0, "act", 0.1, "wheeled", 0, "mouse", 700040, "act", 0.1, "act", 0.1, "wheel", 0, "act", 0.1, "wheeled", 0, "mouse", 142379, "act", 0.1,
            "margin", 1, "act", 0.1, "draw", 0, "margin", 0, "act", 0.1,
            // who hovers: near or not, the player's own, and one that can't be hovered over
            "block", -1, "mouse", 110219, "fly", 1, "act", 0.1, "act", 0.1, "tap", 16, "act", 0.1, "act", 0.1, "hoverable", 0, "act", 0.1, "act", 0.1, "hoverable", 1, "act", 0.1, "fly", 0, "self", 1, "act", 0.1, "act", 0.1, "unit", 1, "act", 0.1, "unit", 0, "self", 0, "act", 0.1,
            "away", 9, "fly", 1, "act", 0.1, "act", 0.1, "away", 10, "fly", 1, "act", 0.1, "act", 0.1, "away", 11, "fly", 1, "act", 0.1, "act", 0.1, "away", 12, "fly", 1, "act", 0.1, "act", 0.1, "away", 13, "fly", 1, "act", 0.1, "act", 0.1, "away", 14, "fly", 1, "act", 0.1, "act", 0.1, "away", 15, "fly", 1, "act", 0.1, "act", 0.1, "away", 0, "fly", 0,
            "mouse", 40300, "act", 0.1, "act", 0.1,
            // an overlay's letter
            "editor", 1, "mouse", 206507, "tap", 17, "act", 0.1, "turned", 0, "mouse", 238507, "tap", 17, "act", 0.1, "turned", 0, "act", 0.1, "editor", 0, "block", -1, "act", 0.1,
            // no category has a block
            "tap", 15, "act", 0.1, "campaign", 1, "close", 0, "rebuild", 0, "act", 0.1, "tap", 15, "act", 0.1, "act", 0.1, "tap", 15, "act", 0.1, "tap", 14, "act", 0.1, "act", 0.1, "campaign", 0, "rebuild", 0, "act", 0.1,
            // what a finger and a mouse show of them, and clicks on them.
            "client", 1, "commanding", 1, "rebuild", 0, "army", 1023, "act", 0.1, "act", 0.1, "draw", 0, "hold", 0, "act", 0.1, "act", 0.1, "hold", 3, "act", 0.1, "act", 0.1, "holdCommand", 0, "act", 0.1, "act", 0.1, "holdCommand", 6, "act", 0.1, "act", 0.1, "holdCommand", 9, "act", 0.1, "act", 0.1, "holdCommand", 11, "act", 0.1, "act", 0.1, 
            "pick", 1, "tell", 0, "act", 0.1, "act", 0.1, "army", 7, "act", 0.1, "draw", 0, "act", 0.1, "pick", 0, "tell", 0, "act", 0.1, "act", 0.1, "army", 7, "act", 0.1, "draw", 0, "act", 0.1, "drop", 0, "tell", 0, "act", 0.1, "act", 0.1, "army", 7, "act", 0.1, "draw", 0, "act", 0.1, "drop", 1, "tell", 0, "act", 0.1, "act", 0.1, "army", 1023, "act", 0.1, "draw", 0, "act", 0.1, "drop", 2, "tell", 0, "act", 0.1, "act", 0.1, "army", 1023, "act", 0.1, "draw", 0, "act", 0.1, "point", 1, "tell", 0, "act", 0.1, "act", 0.1, "drop", 1, "act", 0.1, "act", 0.1,
            // units of one order and of few stances, and others of the same orders. The types there were
            // are kept in one word of bits: with one past it chosen, the table is made anew each frame, and nothing there can be clicked
            "army", 1024, "act", 0.1, "act", 0.1, "draw", 0, "army", 2048, "act", 0.1, "act", 0.1, "draw", 0, "army", 4096, "act", 0.1, "act", 0.1, "draw", 0, "army", 6144, "act", 0.1, "act", 0.1, "army", 7168, "act", 0.1, "act", 0.1,
            "army", 1, "act", 0.1, "act", 0.1, "army", 257, "act", 0.1, "act", 0.1, "army", 256, "act", 0.1, "act", 0.1, "army", 1, "act", 0.1, "act", 0.1, "army", 3, "act", 0.1, "stance", 1, "act", 0.1, "act", 0.1, "army", 2, "act", 0.1, "act", 0.1, "command", 0, "command", 1, "army", 1, "act", 0.1, "act", 0.1, "command", 1, "stance", 2, "stance", 3, "stance", 4, "act", 0.1, "draw", 0, "ai", 0, "act", 0.1, "draw", 0, "act", 0.1, "army", 0, "act", 0.1, "act", 0.1, "tap", 18, "act", 0.1};
    }

    static Object[] random(java.util.Random rand){
        Object[][] ops = {{"tap", 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21}, {"tap", 0, 2, 5, 11, 12, 13, 14, 15, 17}, {"late", 0, 0, 1}, {"mouse", 142379, 174379, 206379, 238379, 270379, 110507, 142507, 174507, 206507, 110219, 700100, 2002}, {"button", 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12},
            {"enter", 0, 1, 2, 3, 4, 5}, {"exit", 0, 1, 2, 3, 4, 5}, {"block", -1, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11}, {"unlock", 5, 6, 7, 8, 9, 10, 11}, {"load", 0}, {"reset", 0}, {"update", 0}, {"update", 0}, {"rebuild", 0}, {"erekir", 0, 0, 1}, {"space", 0, 0, 0, 1}, {"ban", 0, 1, 2, 6}, {"limit", 0, 1, 2}, {"editor", 0, 0, 0, 1}, {"infinite", 0, 0, 1},
            {"cost", 0.5, 1, 2, 3.3}, {"stock", 0, 1, 2, 3, 5, 10, 1500}, {"core", 0, 1, 1}, {"team", 0, 0, 1}, {"unit", 0, 0, 1}, {"mobile", 0, 1}, {"fog", 0, 1}, {"hidden", 0, 1}, {"plan", 0, 1, 2, 3}, {"fly", 0, 1}, {"type", 0, 1}, {"limits", 0, 0, 0, 1}, {"commanding", 0, 0, 1}, {"army", 0, 1, 3, 17, 63, 130, 192, 1023, 516}, {"change", 0},
            {"order", 1, 11, 20, 31, 41, 50, 71}, {"stance", 0, 1, 2, 11, 21, 31, 62}, {"command", 0, 1, 2, 3, 4, 5, 6, 7, 8}, {"command", 0, 1, 2, 3, 4, 5, 6, 7, 8}, {"pick", 0, 1, 2}, {"drop", 0, 1, 2}, {"point", 0, 1}, {"shift", 0, 0, 1}, {"chat", 0, 0, 1}, {"focus", 0, 0, 1}, {"client", 0, 1, 1}, {"research", 0, 1, 2, 5, 6, 7, 8, 9, 10}};
        Object[] steps = new Object[2 * 220];
        for(int i = 0; i < steps.length; i += 2){
            Object[] op = ops[rand.nextInt(ops.length)];
            boolean act = i % 6 == 4;
            steps[i] = act ? "act" : op[0];
            steps[i + 1] = act ? 0.1 : op[1 + rand.nextInt(op.length - 1)];
        }
        return steps;
    }

    @Test
    public void write() throws Exception{
        String[][] words = {{"placement.blockselectkeys", "abc [accent][{0},"}, {"block.unknown", "abc"}, {"commandmode.name", "Tap xM"}, {"commandmode.nounits", "abc Tap"}, {"unit.nobuild", "bac"}, {"unsupported.environment", "cab abc cab"}, {"banned", "caab"}, {"block.limit", "cab {0} abc"}, {"unit.billions", "b"}, {"unit.millions", "m"}, {"unit.thousands", "k"}};
        ObjectMap<String, String> texts = new ObjectMap<>();
        for(String[] word : words) texts.put(word[0], word[1]);
        record("units-placement", texts, out -> {
            Vars.logic = new Logic();
            Events.clear();
            Vars.content.init();
            Core.camera = new Camera();
            Core.camera.position.set(80.5f, 60.25f);
            Core.camera.resize(200f, 150f);
            Core.camera.update();
            for(ContentType type : new ContentType[]{ContentType.item, ContentType.block, ContentType.unit}) for(Content content : Vars.content.getBy(type)) shown((UnlockableContent)content);
            ObjectIntMap<String> letters = new ObjectIntMap<>();
            letters.put("conveyor", 0xe801);
            letters.put("duo", 0xf8ff);
            field(Fonts.class, null, "unicodeIcons", letters);
            UI.billions = "b";
            UI.millions = "m";
            UI.thousands = "k";
            StringJoiner bundle = new StringJoiner(",\n", "{\n", "\n}");
            for(String key : texts.keys().toSeq().sort()) bundle.add(str(key) + ": " + str(texts.get(key)));
            out.add("\"bundle\": " + bundle);
            for(int i = 0; i < 6; i++) out.add("\"placement" + i + "\": " + shorter(play(placement(i))));
        });
    }
}
