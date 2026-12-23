// Rodustry: original file (GPL-3.0).
// The units lane's vectors for its part of mindustry.ui.fragments: what each builds, step by step, with what it tells the
// building it shows, the server and the events. Written to RODUSTRY_OUT/vectors/units-fragments.json for the specs in
// tests/core/ui/fragments (tests/screens.luau replays them). VectorsUiStyles makes the fonts and the atlas, and
// VectorsUiScreens takes the steps. What is the same as in the last step's tree is written "=" (tests/fragments.luau reads it):
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java tools/extract/VectorsUnitsScreens.java tools/extract/VectorsUnitsFragments.java
//
// The steps the cases share: over (the element the pointer is over), press and release (of an element, at a point of it),
// delta (Time.delta), and margin (the scene's, at the left and at the bottom).
package rodustry;

import arc.*;
import arc.files.*;
import arc.func.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.input.*;
import arc.mock.*;
import arc.scene.*;
import arc.scene.event.*;
import arc.scene.ui.layout.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.game.EventType.*;
import mindustry.game.*;
import mindustry.entities.units.*;
import mindustry.gen.*;
import mindustry.graphics.*;
import mindustry.input.*;
import mindustry.type.*;
import mindustry.ui.*;
import mindustry.ui.fragments.*;
import mindustry.world.*;
import mindustry.world.blocks.storage.*;
import mindustry.world.blocks.storage.StorageBlock.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.charset.*;
import java.util.*;

import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;

public class VectorsUnitsFragments{
    static boolean client;
    static Case now;

    static void field(Class<?> type, Object of, String name, Object value) throws Exception{
        Field f = type.getDeclaredField(name);
        f.setAccessible(true);
        f.set(of, value);
    }

    static Object field(Class<?> type, Object of, String name) throws Exception{
        Field f = type.getDeclaredField(name);
        f.setAccessible(true);
        return f.get(of);
    }

    static void tell(Object... words){
        StringJoiner s = new StringJoiner(" ", "", ";");
        for(Object word : words) s.add(word instanceof Float ? bits((Float)word) : word + "");
        now.told.append(s);
    }

    static boolean touch(float element, InputEvent.InputEventType type){
        InputEvent event = new InputEvent();
        Element e = order[(int)element];
        event.type = type;
        event.pointer = 0;
        event.keyCode = KeyCode.mouseLeft;
        event.stageX = e.localToStageCoordinates(new arc.math.geom.Vec2(2f, 3f)).x;
        event.stageY = e.localToStageCoordinates(new arc.math.geom.Vec2(2f, 3f)).y;
        e.fire(event);
        return event.handled;
    }

    /** Whether the pointer can touch an element: it is still there, and in a table that isn't disabled, as one that hides is. */
    static boolean touches(float element){
        Element e = order[(int)element];
        return e != null && e.isDescendantOf(order[1]) && order[1].touchable != Touchable.disabled;
    }

    static Case fragment(){
        Case c = new Case();
        now = c;
        Core.graphics.restoreCursor();
        c.ops.put("over", v -> {
            try{
                field(Scene.class, Core.scene, "mouseOverElement", v < 0 ? null : order[(int)v]);
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        });
        c.ops.put("press", v -> { if(touches(v)) tell("pressed", touch(v, InputEvent.InputEventType.touchDown)); });
        c.ops.put("release", v -> { if(touches(v)) touch(v, InputEvent.InputEventType.touchUp); });
        c.ops.put("delta", v -> Time.delta = v);
        c.ops.put("margin", v -> { Core.scene.marginLeft = v; Core.scene.marginBottom = v * 2f; });
        return c;
    }

    /** Where a JSON value of text ends, which starts at from. */
    static int end(String text, int from){
        int depth = 0;
        boolean quoted = false;
        for(int i = from; i < text.length(); i++){
            char c = text.charAt(i);
            if(quoted){
                if(c == '\\') i++;
                else if(c == '"') quoted = false;
            }else if(c == '"') quoted = true;
            else if(c == '{' || c == '[') depth++;
            else if((c == '}' || c == ']') && --depth == 0) return i + 1;
        }
        throw new IllegalArgumentException(text);
    }

    static final String CHILDREN = "\"children\": [";

    /** Where a tree's own children start in its text, or -1: a tooltip's, which has children too, comes before them. */
    static int childrenAt(String tree){
        int depth = 0;
        boolean quoted = false;
        for(int i = 0; i < tree.length(); i++){
            char c = tree.charAt(i);
            if(quoted){
                if(c == '\\') i++;
                else if(c == '"') quoted = false;
            }else if(depth == 1 && tree.startsWith(CHILDREN, i)) return i + CHILDREN.length();
            else if(c == '"') quoted = true;
            else if(c == '{' || c == '[') depth++;
            else if(c == '}' || c == ']') depth--;
        }
        return -1;
    }

    static Seq<String> children(String tree){
        Seq<String> out = new Seq<>();
        int at = childrenAt(tree);
        if(at == -1) return out;
        for(int i = at; tree.charAt(i) != ']';){
            if(tree.charAt(i) != '{'){
                i++;
                continue;
            }
            int to = end(tree, i);
            out.add(tree.substring(i, to));
            i = to;
        }
        return out;
    }

    /** A tree, with "=" for each part that is the last tree's at the same place. */
    static String shorter(String tree, String last){
        if(tree.equals(last)) return "\"=\"";
        Seq<String> now = children(tree), then = children(last);
        if(now.isEmpty() || then.isEmpty()) return tree;
        StringJoiner out = new StringJoiner(", ", tree.substring(0, childrenAt(tree)), "]}");
        for(int i = 0; i < now.size; i++) out.add(i < then.size ? shorter(now.get(i), then.get(i)) : now.get(i));
        return out.toString();
    }

    /** Steps whose tree, or a part of it, is the last one's have "=" for it. */
    static String shorter(String steps){
        StringBuilder out = new StringBuilder();
        String last = "";
        Seq<String> trees = new Seq<>();
        for(String step : steps.split("(?=\\n\\[\")")){
            int from = step.indexOf(", ", step.indexOf(", ") + 2) + 2, to = step.lastIndexOf(", \"", step.lastIndexOf(", \"") - 1);
            if(!step.startsWith("\n[")){
                out.append(step);
                continue;
            }
            String tree = step.substring(from, to);
            // play writes a whole scene that an earlier step had as that step's number
            if(Character.isDigit(tree.charAt(0))) tree = trees.get(Integer.parseInt(tree));
            trees.add(tree);
            out.append(step, 0, from).append(tree.equals("null") ? tree : shorter(tree, last)).append(step.substring(to));
            if(!tree.equals("null")) last = tree;
        }
        return out.toString();
    }

    static Building place(Block block, Team team, int x, int y){
        return place(block, block.newBuilding(), team, x, y);
    }

    static Building place(Block block, Building build, Team team, int x, int y){
        build.create(block, team);
        Tile tile = new Tile(x, y);
        build.tile = tile;
        tile.build = build;
        build.set(x * 8f + block.offset, y * 8f + block.offset);
        return build;
    }

    /** A building that tells what it is asked. */
    static class Told extends Building{
        String name;
        boolean taps = true, hides, shows = true;
        @Override public boolean configTapped(){ tell(name, "tapped"); return taps; }
        @Override public boolean shouldHideConfigure(Player player){ return hides; }
        @Override public void onConfigureClosed(){ tell(name, "closed"); }
        @Override public void updateTableAlign(Table table){ tell(name, "align", table.originX, table.originY); table.setPosition(120.5f, 90f, Align.top); }
        @Override public void buildConfiguration(Table table){
            if(!name.equals("c")) table.background(Tex.pane);
            table.button(Icon.play, () -> tell(name, "played")).size(40f);
            table.add(name);
        }
    }

    static Case config(){
        Case c = fragment();
        BlockConfigFragment[] f = {null};
        Told[] builds = new Told[3];
        for(int i = 0; i < 3; i++){
            Told build = builds[i] = new Told();
            build.name = new String[]{"abc", "bcaab", "c"}[i];
            build.block = i == 1 ? Blocks.sorter : Blocks.unloader;
            build.tile = new Tile(i, i);
            build.tile.build = build;
        }
        c.build = root -> (f[0] = new BlockConfigFragment()).build(root);
        c.ops.put("show", v -> f[0].showConfig(builds[(int)v]));
        c.ops.put("hide", v -> f[0].hideConfig());
        c.ops.put("force", v -> f[0].forceHide());
        c.ops.put("reset", v -> Events.fire(new ResetEvent()));
        c.ops.put("taps", v -> builds[(int)v].taps ^= true);
        c.ops.put("hides", v -> builds[(int)v].hides ^= true);
        c.ops.put("gone", v -> builds[(int)v].tile.build = null);
        c.ops.put("back", v -> builds[(int)v].tile.build = builds[(int)v]);
        c.ops.put("air", v -> builds[(int)v].block = Blocks.air);
        c.ops.put("tell", v -> tell(f[0].isShown(), f[0].getSelected() == null ? "none" : ((Told)f[0].getSelected()).name, f[0].hasConfigMouse()));
        c.steps = new Object[]{"tell", 0, "act", 0.1, "draw", 0, "show", 0, "tell", 0, "act", 0.01, "draw", 0, "act", 0.02, "act", 0.03, "draw", 0, "act", 0.05, "act", 0.1, "draw", 0, "tell", 0,
            "over", 2, "tell", 0, "over", 1, "tell", 0, "over", 0, "tell", 0, "over", -1, "tell", 0, "click", 2,
            "show", 1, "act", 0.1, "act", 0.1, "draw", 0, "taps", 2, "show", 2, "tell", 0, "act", 0.1, "act", 0.1, "tell", 0, "taps", 2, "show", 2, "act", 0.02, "hide", 0, "tell", 0, "act", 0.01, "act", 0.02, "draw", 0, "act", 0.1, "act", 0.1, "tell", 0,
            "show", 0, "act", 0.1, "act", 0.1, "hides", 0, "act", 0.03, "tell", 0, "act", 0.1, "act", 0.1, "act", 0.1, "tell", 0, "hides", 0, "show", 0, "act", 0.1, "act", 0.1, "gone", 0, "act", 0.1, "tell", 0, "act", 0.1, "back", 0,
            "show", 0, "act", 0.1, "force", 0, "tell", 0, "act", 0.1, "show", 1, "act", 0.1, "reset", 0, "tell", 0, "act", 0.1, "hide", 0, "act", 0.1, "act", 0.1, "show", 2, "act", 0.1, "act", 0.1, "air", 2, "act", 0.02, "tell", 0, "act", 0.1, "act", 0.1, "tell", 0, "back", 2,
            // one that shows while the last one hides, and the end of the time that hiding takes
            "show", 0, "act", 0.1, "act", 0.1, "hide", 0, "show", 1, "act", 0.05, "act", 0.02, "tell", 0, "act", 0.1, "tell", 0, "hide", 0, "act", 0.03, "act", 0.01, "act", 0.025, "tell", 0, "act", 0.1};
        return c;
    }

    /** The player's unit, and how far they are. */
    static Case inventory(int seed) throws Exception{
        Case c = fragment();
        java.util.Random rand = new java.util.Random(seed);
        Vars.state = new GameState();
        Vars.state.set(GameState.State.playing);
        BlockInventoryFragment[] f = {null};
        Unit unit = UnitTypes.alpha.create(Team.sharded);
        unit.set(60f, 50f);
        // or it is over its cap, and dies
        unit.spawnedByCore = true;
        unit.add();
        Player player = Vars.player = Player.create();
        player.team(Team.sharded);
        player.unit(unit);
        player.set(60f, 50f);
        boolean[] locked = {false};
        Building[] builds = {null, place(Blocks.vault, Team.crux, 3, 4), place(Blocks.itemBridge, Team.crux, 12, 1), place(Blocks.copperWall, Team.crux, 5, 5)};
        builds[0] = place(Blocks.container, ((StorageBlock)Blocks.container).new StorageBuild(){
            @Override public boolean canWithdraw(){ return !locked[0]; }
        }, Team.crux, 9, 8);
        Group[] parent = {null};
        c.build = root -> (f[0] = new BlockInventoryFragment()).build(parent[0] = root);
        c.ops.put("lock", v -> locked[0] = v > 0);
        c.ops.put("lead", v -> builds[0].items.set(Items.lead, (int)v));
        c.ops.put("show", v -> f[0].showFor(builds[(int)v]));
        c.ops.put("hide", v -> f[0].hide());
        c.ops.put("load", v -> Events.fire(new WorldLoadEvent()));
        // item, then how many, of the building v / 100
        c.ops.put("copper", v -> builds[(int)v / 10].items.set(Items.copper, (int)v % 10));
        c.ops.put("fill", v -> {
            Building build = builds[(int)v / 100];
            int i = 0;
            for(Item item : Vars.content.items()) build.items.set(item, i++ % (1 + (int)v % 100) == 0 ? 1 + i * i * i * 37 : 0);
        });
        c.ops.put("empty", v -> builds[(int)v].items.clear());
        c.ops.put("many", v -> builds[1].items.set(Items.lead, (int)v));
        c.ops.put("away", v -> player.set(v, 50f));
        c.ops.put("held", v -> { if(v < 0) unit.clearItem(); else unit.stack.set(Vars.content.item((int)v / 100), (int)v % 100); });
        c.ops.put("dead", v -> unit.dead = v > 0);
        c.ops.put("state", v -> Vars.state.set(GameState.State.values()[(int)v]));
        c.ops.put("gone", v -> builds[(int)v].tile.build = null);
        c.ops.put("back", v -> builds[(int)v].tile.build = builds[(int)v]);
        c.ops.put("client", v -> client = v > 0);
        c.ops.put("tell", v -> {
            try{
                tell(field(BlockInventoryFragment.class, f[0], "holding"), field(BlockInventoryFragment.class, f[0], "held"), field(BlockInventoryFragment.class, f[0], "holdTime"), field(BlockInventoryFragment.class, f[0], "emptyTime"), field(BlockInventoryFragment.class, f[0], "build") != null, field(BlockInventoryFragment.class, f[0], "lastItem"), parent[0].isTransform(), order[1].hasActions());
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        });
        client = true;
        if(seed == 0){
            c.steps = new Object[]{"act", 0.1, "show", 3, "act", 0.1, "show", 0, "act", 0.1, "show", 0, "act", 0.1, "act", 0.1, "copper", 7, "show", 0, "tell", 0, "act", 0.02, "draw", 0, "act", 0.03, "act", 0.1, "draw", 0,
                "press", 2, "tell", 0, "act", 0.1, "release", 2, "tell", 0, "act", 0.1, "delta", 6, "press", 2, "act", 0.1, "act", 0.1, "act", 0.1, "tell", 0, "act", 0.1, "tell", 0, "act", 0.1, "release", 2, "press", 2, "release", 2,
                "copper", 9, "act", 0.1, "held", 5, "press", 2, "release", 2, "held", 29, "press", 2, "release", 2, "held", 30, "press", 2, "release", 2, "held", 105, "press", 2, "release", 2, "held", -1, "away", 400, "press", 2, "release", 2, "away", 275, "press", 2, "release", 2, "away", 60,
                "dead", 1, "press", 2, "release", 2, "dead", 0, "state", 0, "press", 2, "release", 2, "act", 0.1, "state", 1, "client", 0, "press", 2, "release", 2, "client", 1, "gone", 0, "press", 2, "release", 2, "act", 0.1, "act", 0.1, "tell", 0, "back", 0,
                "show", 0, "act", 0.1, "empty", 0, "delta", 25, "act", 0.1, "tell", 0, "act", 0.1, "act", 0.1, "copper", 3, "act", 0.1, "tell", 0, "empty", 0, "act", 0.1, "act", 0.1, "act", 0.1, "act", 0.1, "tell", 0, "act", 0.1, "act", 0.1, "tell", 0, "act", 0.1, "delta", 1.5,
                "fill", 104, "show", 1, "act", 0.1, "act", 0.1, "draw", 0, "hover", 6, "leave", 6, "many", 999, "act", 0.1, "many", 1000, "act", 0.1, "many", 1999, "act", 0.1, "many", 999999, "act", 0.1, "many", 1000000, "act", 0.1, "many", 16777217, "act", 0.1, "draw", 0, "margin", 12, "act", 0.1, "draw", 0, "margin", 0, "delta", 40, "many", 0, "act", 0.1, "act", 0.1, "act", 0.1, "act", 0.1, "delta", 1.5,
                "fill", 200, "show", 2, "act", 0.1, "act", 0.1, "draw", 0, "load", 0, "tell", 0, "act", 0.1, "act", 0.1, "show", 2, "act", 0.1, "state", 2, "act", 0.1, "act", 0.1, "tell", 0, "act", 0.1, "tell", 0, "state", 1, "empty", 0, "lead", 0,
                // locked, clicked without a press, the hand over it, and one item after another while it's held
                "copper", 9, "show", 0, "act", 0.1, "act", 0.1, "tell", 0, "lock", 1, "press", 2, "release", 2, "lock", 0, "click", 2, "tell", 0, "leave", 2, "hover", 2, "leave", 2, "dead", 1, "hover", 2, "leave", 2, "dead", 0,
                "delta", 10, "press", 2, "act", 0.1, "tell", 0, "act", 0.1, "tell", 0, "act", 0.1, "act", 0.1, "act", 0.1, "tell", 0, "release", 2,
                "press", 2, "held", 30, "act", 0.1, "act", 0.1, "tell", 0, "act", 0.1, "tell", 0, "held", -1, "act", 0.1, "tell", 0, "release", 2,
                // another item comes while one is held, and as the table opens
                "delta", 5, "press", 2, "act", 0.1, "tell", 0, "lead", 5, "act", 0.1, "tell", 0, "act", 0.1, "tell", 0, "release", 2, "lead", 0, "delta", 1.5,
                "show", 0, "act", 0.1, "act", 0.1, "show", 0, "act", 0.01, "act", 0.02, "lead", 3, "act", 0.01, "act", 0.01, "act", 0.1, "tell", 0};
        }else{
            String[] ops = {"act", "act", "act", "act", "press", "press", "press", "release", "release", "release", "show", "copper", "fill", "empty", "held", "away", "delta", "state", "client", "gone", "back", "tell", "tell", "dead"};
            c.steps = new Object[2 * 160];
            c.steps[0] = "fill"; c.steps[1] = 3f; c.steps[2] = "show"; c.steps[3] = 0f; c.steps[4] = "act"; c.steps[5] = 0.1f; c.steps[6] = "act"; c.steps[7] = 0.1f;
            for(int i = 8; i < c.steps.length; i += 2){
                String op = ops[rand.nextInt(ops.length)];
                c.steps[i] = op;
                c.steps[i + 1] = switch(op){
                    case "act" -> 0.01f + rand.nextInt(10) * 0.02f;
                    case "press", "release" -> 2f;
                    case "show", "gone", "back", "empty" -> (float)rand.nextInt(3);
                    case "copper" -> (float)rand.nextInt(30);
                    case "fill" -> rand.nextInt(3) * 100f + rand.nextInt(6);
                    case "held" -> rand.nextInt(2) == 0 ? -1f : rand.nextInt(3) * 100f + 1 + rand.nextInt(30);
                    case "away" -> rand.nextInt(8) == 0 ? 500f : 60f;
                    case "delta" -> new float[]{1f, 1.5f, 5f, 12f, 25f}[rand.nextInt(5)];
                    case "state" -> rand.nextInt(6) == 0 ? 0f : 1f;
                    case "client" -> rand.nextInt(3) == 0 ? 0f : 1f;
                    case "dead" -> rand.nextInt(8) == 0 ? 1f : 0f;
                    default -> 0f;
                };
            }
        }
        return c;
    }

    static class Config extends BlockConfigFragment{ @Override public void hideConfig(){ tell("hideConfig"); } }

    /** The configuration of a plan. The world is 20 tiles on a side, and every plan but the last waits in the unit's queue. */
    static Case plan(int seed) throws Exception{
        Case c = fragment();
        java.util.Random rand = new java.util.Random(seed);
        Vars.state = new GameState();
        Vars.state.set(GameState.State.playing);
        Vars.world.resize(20, 20).fill();
        Vars.control = blank(Control.class);
        Vars.control.input = blank(Pans.class);
        Vars.control.input.selectPlans = new Seq<>();
        field(InputHandler.class, Vars.control.input, "config", new Config());
        Unit unit = UnitTypes.alpha.create(Team.sharded);
        unit.spawnedByCore = true;
        unit.add();
        Player player = Vars.player = Player.create();
        player.team(Team.sharded);
        player.unit(unit);
        for(Liquid liquid : Vars.content.liquids()) shown(liquid);
        for(UnitType type : Vars.content.units()) shown(type);
        Block[] blocks = {Blocks.sorter, Blocks.groundFactory, Blocks.liquidSource, Blocks.copperWall, Blocks.powerNode, null, Blocks.sorter, Blocks.unloader};
        BuildPlan[] plans = new BuildPlan[blocks.length];
        for(int i = 0; i < blocks.length; i++){
            plans[i] = new BuildPlan(2 + i * 2, 3 + i, 0, blocks[i], i == 6 ? Items.lead : i == 1 ? (Integer)1 : null);
            if(i < 7) unit.plans.addLast(plans[i]);
        }
        PlanConfigFragment f = new PlanConfigFragment();
        c.build = f::build;
        c.ops.put("show", v -> f.showConfig(plans[(int)v]));
        c.ops.put("hide", v -> f.hide());
        c.ops.put("force", v -> f.forceHide());
        c.ops.put("reset", v -> Events.fire(new ResetEvent()));
        c.ops.put("built", v -> { try{ field(Tile.class, plans[(int)v].tile(), "block", plans[(int)v].block); }catch(Exception e){ throw new RuntimeException(e); } });
        c.ops.put("razed", v -> { try{ field(Tile.class, plans[(int)v].tile(), "block", Blocks.air); }catch(Exception e){ throw new RuntimeException(e); } });
        c.ops.put("queue", v -> { if(!unit.plans.remove(plans[(int)v])) unit.plans.addLast(plans[(int)v]); });
        c.ops.put("select", v -> { if(!Vars.control.input.selectPlans.remove(plans[(int)v])) Vars.control.input.selectPlans.add(plans[(int)v]); });
        c.ops.put("move", v -> plans[(int)v / 100].x = (int)v % 100);
        c.ops.put("dead", v -> unit.dead = v > 0);
        // upstream throws for a button of a table that is hiding: it has no plan by then
        c.ops.put("pick", v -> {
            if(order[(int)v] == null || !order[(int)v].isDescendantOf(order[1])) return;
            try{ order[(int)v].fireClick(); }catch(NullPointerException e){ tell("threw"); }
        });
        c.ops.put("tell", v -> {
            try{
                Object selected = field(PlanConfigFragment.class, f, "selected");
                StringBuilder configs = new StringBuilder();
                for(BuildPlan plan : plans) configs.append(plan.config).append(",");
                Element table = (Element)field(PlanConfigFragment.class, f, "table");
                tell(table.visible, table.originX, table.originY, selected == null ? -1 : Structs.indexOf(plans, (BuildPlan)selected), configs);
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        });
        Object[] steps;
        if(seed == 0){
            steps = new Object[]{"act", 0.1, "show", 3, "act", 0.1, "show", 5, "act", 0.1, "show", 0, "act", 0.02, "draw", 0, "act", 0.03, "act", 0.1, "draw", 0, "pick", 6, "act", 0.02, "draw", 0, "act", 0.1,
                "show", 0, "act", 0.1, "draw", 0, "pick", 6, "act", 0.1, "act", 0.1, "show", 0, "act", 0.1, "show", 0, "act", 0.03, "act", 0.1, "show", 6, "act", 0.1, "draw", 0, "move", 619, "act", 0.1, "draw", 0, "show", 1, "act", 0.1, "act", 0.1, "draw", 0, "pick", 7, "act", 0.1, "act", 0.1, "show", 1, "act", 0.1, "act", 0.1, "draw", 0,
                "show", 2, "act", 0.1, "act", 0.1, "draw", 0, "show", 4, "act", 0.1, "tell", 0, "show", 3, "show", 0, "act", 0.1, "force", 0, "act", 0.1, "show", 0, "act", 0.1, "reset", 0, "act", 0.1, "show", 0, "act", 0.1, "built", 0, "act", 0.1, "act", 0.1, "razed", 0,
                "show", 0, "act", 0.1, "queue", 0, "act", 0.1, "act", 0.1, "select", 0, "show", 0, "act", 0.1, "act", 0.1, "select", 0, "act", 0.1, "act", 0.1, "show", 7, "act", 0.1, "act", 0.1, "dead", 1, "show", 7, "act", 0.1, "act", 0.1, "draw", 0, "dead", 0, "act", 0.1, "act", 0.1, "queue", 0,
                "show", 0, "act", 0.1, "act", 0.1, "move", 40, "act", 0.1, "act", 0.1, "hide", 0, "act", 0.1, "show", 0, "act", 0.1, "move", 2, "show", 6, "act", 0.05, "hide", 0, "show", 2, "act", 0.05, "act", 0.02, "act", 0.1, "draw", 0, "show", 1, "act", 0.01, "act", 0.01, "act", 0.02, "draw", 0, "act", 0.01, "act", 0.025, "act", 0.01, "act", 0.1, "hide", 0, "act", 0.01, "act", 0.01, "act", 0.02, "draw", 0, "act", 0.01, "act", 0.025, "act", 0.01, "act", 0.1};
        }else{
            String[] ops = {"show", "show", "show", "show", "hide", "force", "reset", "built", "razed", "queue", "select", "move", "dead", "pick", "pick", "pick", "pick", "act", "act", "act", "act", "act", "draw", "draw"};
            steps = new Object[2 * 120];
            for(int i = 0; i < steps.length; i += 2){
                String op = ops[rand.nextInt(ops.length)];
                steps[i] = op;
                steps[i + 1] = switch(op){
                    case "show", "queue", "select" -> (float)new int[]{1, 1, 1, 1, 2, 2, 3, 4, 5, 6}[rand.nextInt(10)];
                    case "built", "razed" -> new float[]{0f, 1f, 2f, 6f}[rand.nextInt(4)];
                    case "move" -> rand.nextInt(8) * 100f + 1 + rand.nextInt(18);
                    case "dead" -> (float)rand.nextInt(2);
                    case "act" -> 0.01f + rand.nextInt(6) * 0.03f;
                    case "pick" -> 4f + rand.nextInt(9);
                    default -> 0f;
                };
            }
        }
        told(c, steps);
        return c;
    }

    /** The steps, with a tell after each. */
    static void told(Case c, Object[] steps){
        c.steps = new Object[steps.length * 2];
        for(int i = 0; i < steps.length; i += 2){
            c.steps[i * 2] = steps[i];
            c.steps[i * 2 + 1] = steps[i + 1];
            c.steps[i * 2 + 2] = "tell";
            c.steps[i * 2 + 3] = 0;
        }
    }

    static void shown(mindustry.ctype.UnlockableContent content){
        content.uiIcon = Core.atlas.find(content.name + "-shown");
        content.localizedName = content.name;
    }

    @SuppressWarnings("unchecked")
    static <T> T blank(Class<T> type){
        try{
            Field f = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
            f.setAccessible(true);
            return (T)((sun.misc.Unsafe)f.get(null)).allocateInstance(type);
        }catch(Exception e){
            throw new RuntimeException(e);
        }
    }

    // stand-ins, made without their constructors
    static boolean chatting, control, menu;
    static Cons<String> typed;
    static Texture map;

    static class Chat extends ChatFragment{ @Override public boolean shown(){ return chatting; } }
    static class Asks extends UI{
        @Override public void showTextInput(String title, String text, int length, String def, Cons<String> confirmed){
            tell("showTextInput", title, text, length, def);
            typed = confirmed;
        }
    }
    static class Map extends MinimapRenderer{
        @Override public Texture getTexture(){ return map; }
        @Override public void drawEntities(float x, float y, float w, float h, boolean full){ tell("drawEntities", x, y, w, h, full); }
    }
    static class Pans extends DesktopInput{ @Override public void panCamera(arc.math.geom.Vec2 to){ tell("panCamera", to.x, to.y); } }

    static void fire(Element on, InputEvent.InputEventType type, float at, int pointer, KeyCode key, float scroll){
        InputEvent event = new InputEvent();
        event.type = type;
        event.pointer = pointer;
        event.keyCode = key;
        event.stageX = (int)at / 1000;
        event.stageY = (int)at % 1000;
        event.scrollAmountX = 0f;
        event.scrollAmountY = scroll;
        on.fire(event);
        tell("handled", event.handled);
    }

    /** The map: what touches do to it is given as x * 1000 + y. */
    static Case minimap(int seed) throws Exception{
        Case c = fragment();
        java.util.Random rand = new java.util.Random(seed);
        chatting = control = menu = Vars.mobile = false;
        typed = null;
        map = null;
        Core.input = new MockInput(){
            @Override public boolean keyTap(KeyBind key){ return key == Binding.menu && menu; }
            @Override public boolean ctrl(){ return control; }
        };
        Vars.ui = blank(Asks.class);
        Vars.ui.chatfrag = blank(Chat.class);
        Vars.control = blank(Control.class);
        Vars.control.input = blank(Pans.class);
        Vars.renderer = blank(Renderer.class);
        field(Renderer.class, Vars.renderer, "minimap", blank(Map.class));
        Vars.world.tiles = new Tiles(50, 40);
        boolean[] dead = {false};
        Player player = Vars.player = new Player(){ @Override public boolean dead(){ return dead[0]; } };
        player.set(100f, 60f);
        MinimapFragment f = new MinimapFragment();
        Element[] other = {null};
        c.build = root -> {
            f.build(root);
            root.add((Element)(other[0] = new arc.scene.ui.TextField("abc")));
        };
        c.ops.put("toggle", v -> f.toggle());
        c.ops.put("gone", v -> f.hide());
        c.ops.put("texture", v -> {
            map = v == 0 ? null : new Tex2(1);
            if(map != null){
                map.width = v == 1 ? 50 : 30;
                map.height = v == 1 ? 40 : 70;
            }
        });
        c.ops.put("world", v -> Vars.world.tiles = new Tiles((int)v / 1000, (int)v % 1000));
        c.ops.put("dead", v -> dead[0] = v > 0);
        c.ops.put("at", v -> player.set(v, v / 3f));
        c.ops.put("down", v -> fire(f.elem, InputEvent.InputEventType.touchDown, v, 0, KeyCode.mouseLeft, 0f));
        c.ops.put("drag", v -> fire(f.elem, InputEvent.InputEventType.touchDragged, v, 0, KeyCode.mouseLeft, 0f));
        c.ops.put("up", v -> fire(f.elem, InputEvent.InputEventType.touchUp, v, 0, KeyCode.mouseLeft, 0f));
        c.ops.put("down2", v -> fire(f.elem, InputEvent.InputEventType.touchDown, v, 1, KeyCode.mouseLeft, 0f));
        c.ops.put("drag2", v -> fire(f.elem, InputEvent.InputEventType.touchDragged, v, 1, KeyCode.mouseLeft, 0f));
        c.ops.put("up2", v -> fire(f.elem, InputEvent.InputEventType.touchUp, v, 1, KeyCode.mouseLeft, 0f));
        c.ops.put("downRight", v -> fire(f.elem, InputEvent.InputEventType.touchDown, v, 0, KeyCode.mouseRight, 0f));
        c.ops.put("dragRight", v -> fire(f.elem, InputEvent.InputEventType.touchDragged, v, 0, KeyCode.mouseRight, 0f));
        c.ops.put("upRight", v -> fire(f.elem, InputEvent.InputEventType.touchUp, v, 0, KeyCode.mouseRight, 0f));
        c.ops.put("scroll", v -> fire(f.elem, InputEvent.InputEventType.scrolled, 100100, 0, null, v));
        c.ops.put("ping", v -> fire(f.elem, InputEvent.InputEventType.keyDown, v, 0, Binding.ping.value.key, 0f));
        c.ops.put("key", v -> fire(f.elem, InputEvent.InputEventType.keyDown, v, 0, KeyCode.f12, 0f));
        c.ops.put("typed", v -> { if(typed != null) typed.get("abc :play: tap"); });
        c.ops.put("control", v -> control = v > 0);
        c.ops.put("menu", v -> menu = v > 0);
        c.ops.put("mobile", v -> Vars.mobile = v > 0);
        c.ops.put("chat", v -> chatting = v > 0);
        c.ops.put("focus", v -> { Core.scene.setKeyboardFocus(v > 0 ? other[0] : null); Core.scene.setScrollFocus(null); });
        c.ops.put("tell", v -> {
            try{
                tell(f.shown(), field(MinimapFragment.class, f, "panx"), field(MinimapFragment.class, f, "pany"), field(MinimapFragment.class, f, "zoom"), field(MinimapFragment.class, f, "lastZoom"), Core.scene.getKeyboardFocus() == f.elem, Core.scene.getScrollFocus() == f.elem);
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        });
        client = true;
        Object[] steps;
        if(seed == 0){
            steps = new Object[]{"act", 0.1, "draw", 0, "toggle", 0, "act", 0.1, "draw", 0, "gone", 0, "act", 0.1, "texture", 1, "toggle", 0, "act", 0.1, "draw", 0, "at", 37, "dead", 1, "toggle", 0, "toggle", 0, "draw", 0, "dead", 0, "toggle", 0, "toggle", 0, "draw", 0,
                "down", 300200, "drag", 310215, "drag", 360260, "up", 360260, "draw", 0, "downRight", 100300, "dragRight", 200310, "dragRight", 250100, "upRight", 250100, "down", 790590, "up", 790590, "downRight", 790590, "upRight", 790590, "downRight", 1001, "upRight", 1001,
                "scroll", 1, "scroll", -3, "draw", 0, "scroll", 20, "scroll", -200, "draw", 0, "scroll", -200, "draw", 0, "scroll", 9, "down", 300200, "down2", 400250, "drag2", 500300, "drag", 250160, "draw", 0, "drag2", 700500, "up2", 700500, "drag", 260160, "up", 260160, "down", 300200, "down2", 700500, "drag2", 320220, "up2", 320220, "up", 300200,
                "down", 300200, "up", 300200, "down", 300200, "up", 300200, "mobile", 1, "down", 350210, "up", 350210, "down", 350210, "up", 350210, "down", 350210, "up", 350210, "mobile", 0, "ping", 420310, "key", 420310, "margin", 13, "ping", 420310, "control", 1, "ping", 220310, "typed", 0, "margin", 0, "control", 0,
                "chat", 1, "focus", 0, "act", 0.1, "chat", 0, "focus", 1, "act", 0.1, "focus", 0, "act", 0.1, "menu", 1, "act", 0.1, "menu", 0, "act", 0.1, "world", 200120, "texture", 2, "toggle", 0, "act", 0.1, "draw", 0, "ping", 420310, "client", 0, "client", 1, "scroll", -200, "down", 300200, "down2", 310210, "drag2", 700500, "up2", 700500, "up", 300200, "click", 4, "act", 0.1};
        }else{
            String[] ops = {"down", "drag", "drag", "drag", "up", "down2", "drag2", "drag2", "up2", "downRight", "dragRight", "upRight", "scroll", "scroll", "ping", "control", "typed", "toggle", "toggle", "at", "dead", "texture", "world", "margin", "mobile", "act", "draw", "draw"};
            steps = new Object[2 * 220];
            for(int i = 0; i < steps.length; i += 2){
                String op = i == 0 ? "texture" : ops[rand.nextInt(ops.length)];
                steps[i] = op;
                steps[i + 1] = switch(op){
                    case "scroll" -> rand.nextInt(13) - 6f;
                    case "texture" -> rand.nextInt(6) == 5 ? 0f : 1f + rand.nextInt(2);
                    case "world" -> new float[]{50040f, 200120f, 30300f}[rand.nextInt(3)];
                    case "margin" -> rand.nextInt(2) * 11f;
                    case "control", "dead", "mobile" -> (float)rand.nextInt(2);
                    case "at" -> rand.nextInt(4000) / 10f;
                    case "act" -> 0.1f;
                    default -> rand.nextInt(800) * 1000f + rand.nextInt(600);
                };
            }
        }
        c.ops.put("client", v -> client = v > 0);
        told(c, steps);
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
                    Core.settings.setDataDirectory(new Fi(java.nio.file.Files.createTempDirectory("rodustry-units-fragments").toFile()));
                    Vars.headless = true;
                    Vars.net = new mindustry.net.Net(null){
                        @Override public boolean active(){ return client; }
                        @Override public boolean client(){ return client; }
                        @Override public boolean server(){ return false; }
                        @Override public void send(Object packet, boolean reliable){
                            if(packet instanceof RequestItemCallPacket p) tell("requestItem", p.build.block.name, p.item, p.amount, reliable);
                            else if(packet instanceof RequestBlockSnapshotCallPacket p) tell("requestBlockSnapshot", p.pos, reliable);
                            else if(packet instanceof PingLocationCallPacket p) tell("pingLocation", p.x, p.y, p.text, reliable);
                            else tell(packet.getClass().getSimpleName());
                        }
                    };
                    Vars.tree = new FileTree();
                    Vars.init();
                    Vars.world = new World();
                    Vars.content.createBaseContent();
                    add(Vars.logic = new Logic());
                    Vars.content.init();
                    app = Core.app; // whose queue VectorsUiScreens' play runs, as its own json sets it
                    java.nio.file.Files.write(dir.resolve("units-fragments.json"), json().getBytes(StandardCharsets.UTF_8));
                }catch(Throwable e){
                    error[0] = e;
                }
                done[0] = true;
            }
        }, e -> error[0] = e);
        while(!done[0] && error[0] == null) Thread.sleep(10);
        if(error[0] != null) throw new RuntimeException(error[0]);
    }

    static final String[][] TEXTS = {{"unit.billions", "b"}, {"unit.millions", "m"}, {"unit.thousands", "k"}, {"minimap", "abc xM"}, {"back", "bac"}};

    static String json() throws Exception{
        r = new java.util.Random(54);
        names.clear();
        Core.graphics = new MockGraphics(){
            @Override public int getWidth(){ return 800; }
            @Override public int getHeight(){ return 600; }
            @Override public int getBackBufferWidth(){ return 800; }
            @Override public int getBackBufferHeight(){ return 600; }
            @Override public void setSystemCursor(Cursor.SystemCursor cursor){ if(now != null) tell("cursor", cursor); }
        };
        Core.input = new MockInput();
        Core.gl = Core.gl20 = new MockGL20();
        Core.batch = new Recorder();
        Core.camera = new Camera();
        Core.camera.position.set(80.5f, 60.25f);
        Core.camera.resize(200f, 150f);
        Core.camera.update();
        Core.bundle = I18NBundle.createEmptyBundle();
        ObjectMap<String, String> texts = new ObjectMap<>();
        StringJoiner bundle = new StringJoiner(",\n", "{\n", "\n}");
        for(String[] text : TEXTS){
            texts.put(text[0], text[1]);
            bundle.add(str(text[0]) + ": " + str(text[1]));
        }
        Core.bundle.setProperties(texts);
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
        for(Item item : Vars.content.items()){
            item.uiIcon = atlas.find(item.name + "-shown");
            item.localizedName = item.name;
        }
        UI.billions = Core.bundle.get("unit.billions");
        UI.millions = Core.bundle.get("unit.millions");
        UI.thousands = Core.bundle.get("unit.thousands");
        Events.on(WithdrawEvent.class, e -> tell("withdrawn", e.tile.block.name, e.player == Vars.player, e.item, e.amount));

        StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}");
        client = false;
        cases.add("\"config\": " + shorter(play(config())));
        for(int i = 0; i < 5; i++) cases.add("\"inventory" + i + "\": " + shorter(play(inventory(i))));
        for(int i = 0; i < 3; i++) cases.add("\"plan" + i + "\": " + shorter(play(plan(i))));
        for(int i = 0; i < 3; i++) cases.add("\"minimap" + i + "\": " + shorter(play(minimap(i))));

        StringJoiner out = new StringJoiner(",\n", "{\n", "\n}\n");
        out.add("\"bundle\": " + bundle).add("\"cases\": " + cases);
        out.add("\"small\": " + str(small)).add("\"large\": " + str(large)).add("\"regions\": " + atlas.made);
        return out.toString();
    }
}
