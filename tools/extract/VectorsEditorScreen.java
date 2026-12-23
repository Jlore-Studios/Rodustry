// Rodustry: original file (GPL-3.0).
// The defense lane's vectors for the map editor's screen and the dialog of a map's information, as
// VectorsEditorObjectives' cases are. Written to RODUSTRY_OUT/vectors/editor-screen.json for
// tests/core/editor/EditorScreen.spec.luau. Run it with:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java \
//     tools/extract/VectorsEditorDialogs.java tools/extract/VectorsEditorObjectives.java \
//     tools/extract/VectorsEditorGenerate.java tools/extract/VectorsEditorScreen.java
//
// The maps, the platform, the logic, the game's control and the editor's renderer only say what they're asked. at puts the
// mouse on the image button of that number; hit taps the key of that number (KEYS), or none, with what mods says is held:
// 1 for control and 2 for shift. file is the file that's chosen next, by its number in files(); map, the map that's saved
// next. state writes what the editor and its dialog hold, and tags the map's tags.
package rodustry;

import arc.*;
import arc.files.*;
import arc.func.*;
import arc.graphics.*;
import arc.input.*;
import arc.math.*;
import arc.math.geom.*;
import arc.scene.*;
import arc.scene.event.*;
import arc.scene.ui.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.editor.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.game.MapObjectives.*;
import mindustry.gen.*;
import mindustry.io.*;
import mindustry.maps.*;
import mindustry.maps.Map;
import mindustry.type.*;
import mindustry.ui.dialogs.*;
import mindustry.ui.*;
import mindustry.ui.FileChooser.*;
import mindustry.world.*;
import mindustry.world.blocks.defense.*;
import mindustry.world.meta.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.util.*;

import static rodustry.VectorsEditorDialogs.*;
import static rodustry.VectorsEditorObjectives.*;
import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;

public class VectorsEditorScreen{
    static final KeyCode[] KEYS = {KeyCode.escape, KeyCode.r, KeyCode.e, KeyCode.z, KeyCode.y, KeyCode.s, KeyCode.g, KeyCode.num1, KeyCode.num2, KeyCode.num5, KeyCode.num0, KeyCode.b, KeyCode.v, KeyCode.l, KeyCode.i};

    static MapEditorDialog screen;
    static MapInfoDialog info;
    static int mods, file, saved;
    static Fi dir;

    static class SomeKeys extends SomeInput{
        @Override public boolean ctrl(){ return (mods & 1) != 0; }
        @Override public boolean shift(){ return (mods & 2) != 0; }
    }

    static class SomeScreenUI extends TalkingUI{
        @Override public void showException(Throwable e){ told.append("exception ").append(said(e)).append(' '); }
        @Override public void showException(String text, Throwable e){ told.append("exception ").append(text).append(' ').append(said(e)).append(' '); }
    }

    static String said(Throwable e){
        return e.getClass().getSimpleName() + ": " + (e.getMessage() == null ? "null" : e.getMessage().replace(dir.absolutePath() + "/", ""));
    }

    static class SomePlatform implements Platform{
        @Override public void publish(Publishable map){ told.append("publish ").append(((Map)map).name()).append(((Map)map).workshop).append(' '); }
        @Override public void viewListing(Publishable map){ told.append("listing ").append(((Map)map).name()).append(((Map)map).workshop).append(' '); }
        @Override public void viewListingID(String id){ told.append("listed ").append(id).append(' '); }
        // the one that showing the editor asks for comes when a timer says so
        @Override public void updateRPC(){ if(Structs.contains(Thread.currentThread().getStackTrace(), f -> f.getMethodName().equals("hide"))) told.append("rpc "); }
        @Override public void beginForceLandscape(){ told.append("landscape "); }
        @Override public void endForceLandscape(){ told.append("portrait "); }
        @Override public void showFileChooser(FileChooserParams params){
            told.append("choose ").append(params.open).append(' ').append(params.title).append(' ').append(params.fileName).append(' ').append(String.join(",", params.extensions)).append(' ');
            if(file >= 0) params.handleChooseResult(files()[file]);
        }
    }

    /** A map, a picture, what is neither, one that's too wide, one that's too high, and two that just aren't. */
    static Fi[] files(){
        return new Fi[]{dir.child("a.msav"), dir.child("b.png"), dir.child("c.msav"), dir.child("wide.png"), dir.child("high.png"), dir.child("widest.png"), dir.child("highest.png")};
    }

    static class SavingMaps extends SomeMaps{
        @Override public Map byName(String name){ return null; }
        @Override public Map saveMap(ObjectMap<String, String> tags, boolean embed){
            told.append("save ").append(embed).append(' ').append(tags(tags));
            Map map = new Map(new Fi("saved.msav"), 9, 7, new StringMap(tags), true);
            // 1 has where the enemy comes from, and 2 two teams
            if(saved == 1) map.spawns = 1;
            if(saved == 2) map.teams.addAll(1, 2);
            map.texture = texture();
            return map;
        }
    }

    static class SomeCustom extends CustomGameDialog{
        @Override public void hide(){ told.append("custom "); }
    }

    static class SomeScreenLogic extends Logic{
        @Override public void reset(){ told.append("reset "); }
        @Override public void play(){ told.append("play "); }
    }

    static class SomeControl extends Control{
        @Override public void playMap(Map map, Rules rules, boolean playtest){
            told.append("playMap ").append(map.name()).append(' ').append(JsonIO.write(rules)).append(' ').append(playtest).append(' ');
        }
    }

    static class SomeEditorWorld extends World{
        @Override public void endMapLoad(){
            told.append("loaded ").append(Vars.state.map.name()).append(' ').append(tags(Vars.state.map.tags));
            for(Tile tile : tiles) if(tile.build instanceof mindustry.world.blocks.storage.CoreBlock.CoreBuild core && tile.isCenter()) Vars.state.teams.registerCore(core);
        }
    }

    static class SomeRenderer extends EditorRenderer{
        @Override public void resize(int width, int height){ told.append("size ").append(width).append(' ').append(height).append(' '); }
        @Override public void draw(float x, float y, float width, float height){ told.append("map ").append(bits(x, y, width, height)).append(' '); }
        @Override public void dispose(){ told.append("dispose "); }
    }

    /** Without when a file was saved. */
    static String tags(ObjectMap<String, String> tags){
        StringBuilder all = new StringBuilder();
        for(String key : tags.keys().toSeq().sort()) if(!key.equals("saved")) all.append(key).append('=').append(tags.get(key)).append(' ');
        return all.toString();
    }

    /** A map's picture, which is 40 by 40. */
    static Texture texture(){
        Texture texture = unmade(Texture.class);
        texture.width = texture.height = 40;
        return texture;
    }

    static void countup(TimerObjective timer, float to){
        try{
            VectorsEditorGenerate.set(TimerObjective.class, timer, "countup", to);
        }catch(Exception e){
            throw new RuntimeException(e);
        }
    }

    static Object of(Object on, String name){
        try{
            Field f = on.getClass().getDeclaredField(name);
            f.setAccessible(true);
            return f.get(on);
        }catch(ReflectiveOperationException e){
            throw new RuntimeException(e);
        }
    }

    static void state(){
        MapEditor editor = Vars.editor;
        told.append(editor.width()).append('x').append(editor.height()).append(' ').append(editor.brushSize).append(' ').append(editor.rotation).append(' ').append(editor.drawBlock).append(' ').append(editor.drawTeam).append(' ');
        told.append(editor.showBuildings).append(editor.showTerrain).append(editor.showFloor).append(editor.canUndo()).append(editor.canRedo()).append(' ');
        MapView view = screen.getView();
        told.append(view.getTool()).append(' ').append(view.getTool().mode).append(' ').append(view.isGrid()).append(' ').append(of(view, "zoom")).append(' ').append(of(view, "offsetx")).append(' ').append(of(view, "offsety")).append(' ');
        told.append(of(screen, "saved")).append(of(screen, "shownWithMap")).append(of(screen, "lastSavedRules") == null).append(screen.isShown()).append(screen.hasPane()).append(' ');
        Element focus = Core.scene.getScrollFocus();
        told.append(focus == null ? "null" : focus == view ? "view" : focus instanceof ScrollPane ? "pane" : "other").append(' ');
        told.append(Vars.state.getState()).append(' ').append(Vars.state.rules.editor).append(Vars.state.rules.allowEditRules).append(' ').append(Vars.state.rules.objectiveFlags.size).append(' ');
    }

    static void tiles(){
        for(Tile tile : Vars.world.tiles) told.append(tile.blockID()).append(',').append(tile.floorID()).append(',').append(tile.overlayID()).append(tile.build == null ? " " : "b ");
    }

    /** Lists few blocks, since each step writes all that the scene has. */
    static void few(){
        TextField field = screen.find("editor/search");
        field.setProgrammaticChangeEvents(true);
        field.setText("conv");
    }

    static void small(){
        Vars.editor.beginEdit(9, 7);
        told.setLength(0);
    }

    static void begin(){
        clipboard = null;
        mods = 0;
        file = -1;
        saved = 0;
        tapped = null;
        mouseX = mouseY = 0;
        Mathf.rand.setSeed(12345);
        SomeMaps.some.clear();
        for(EditorTool tool : EditorTool.all) tool.mode = -1;
        Vars.editor = new MapEditor();
        Vars.editor.renderer = new SomeRenderer();
        try{
            // the editor's sprites are VectorsUi's
            Field chunks = EditorRenderer.class.getDeclaredField("chunks");
            VectorsEditorGenerate.set(EditorRenderer.class, Vars.editor.renderer, "chunks", Array.newInstance(chunks.getType().getComponentType(), 0));
        }catch(Exception e){
            throw new RuntimeException(e);
        }
        Vars.state.rules = new Rules();
        Vars.state.set(GameState.State.menu);
        Vars.state.teams = new Teams();
        Groups.clear();
        Vars.player = Player.create();
    }

    static final String[] TYPED = {"", "abc", "conv", "  ore   COP ", "zzz", "30", "9999", "x", "0", "60", "600", "599", "."};

    static Case screened(Object... steps){
        Case c = acted(TYPED);
        c.build = root -> {
            begin();
            screen = new MapEditorDialog();
            Vars.ui.editor = screen;
        };
        c.ops.put("show", v -> screen.show());
        c.ops.put("hide", v -> screen.hide());
        c.ops.put("resume", v -> screen.resumeEditing());
        c.ops.put("again", v -> screen.resumeAfterPlaytest(new Map(files()[(int)v], 9, 7, new StringMap(), true)));
        c.ops.put("dispose", v -> screen.dispose());
        c.ops.put("resetSaved", v -> screen.resetSaved());
        c.ops.put("moved", v -> {
            try{
                VectorsEditorGenerate.set(MapView.class, screen.getView(), "offsetx", v);
                VectorsEditorGenerate.set(MapView.class, screen.getView(), "offsety", -v);
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        });
        c.ops.put("slide", v -> all(Slider.class, b -> true).get(0).setValue(v));
        c.ops.put("rebuild", v -> screen.rebuildBlockSelection());
        c.ops.put("generateDialog", v -> told.append(screen.getGenerateDialog().isShown()).append(' '));
        c.ops.put("small", v -> {
            small();
            Vars.editor.tile(3, 3).setFloor(Blocks.sand.asFloor());
            Vars.editor.flushOp();
            few();
        });
        c.ops.put("few", v -> few());
        c.ops.put("at", v -> {
            Element e = all(ImageButton.class, b -> true).get((int)v);
            Vec2 at = e.localToStageCoordinates(new Vec2(e.getWidth() / 2f, e.getHeight() / 2f));
            mouseX = (int)at.x;
            mouseY = (int)at.y;
        });
        c.ops.put("upright", v -> Core.scene.touchUp(mouseX, mouseY, (int)v, KeyCode.mouseRight));
        c.ops.put("hit", v -> tapped = v < 0 ? null : KEYS[(int)v]);
        c.ops.put("mods", v -> mods = (int)v);
        c.ops.put("file", v -> file = (int)v);
        c.ops.put("map", v -> saved = (int)v);
        c.ops.put("state", v -> state());
        c.ops.put("tiles", v -> tiles());
        c.ops.put("tags", v -> told.append(tags(Vars.editor.tags)));
        c.ops.put("tag", v -> {
            switch((int)v){
                case 0 -> Vars.editor.tags.put("name", "  Some Map ");
                case 1 -> Vars.editor.tags.put("steamid", "1234");
                case 2 -> Vars.editor.tags.put("author", "abc");
                case 3 -> Vars.editor.tags.put("description", "abc");
                case 4 -> Vars.editor.tags.put("description", "abcd");
                case 5 -> Vars.editor.tags.remove("steamid");
                case 6 -> Vars.editor.tags.put("name", "   ");
                case 7 -> Vars.editor.tags.put("width", "3");
                case 8 -> Vars.editor.tags.put("height", "4");
                case 9 -> Vars.editor.tags.put("genfilters", "[{class:mindustry.maps.filters.NoiseFilter,seed:5,scl:3,threshold:0.4,octaves:2,falloff:0.5,floor:sand,block:sand-wall}]");
            }
        });
        // maps with that name: a custom one, one of the game's, one of the workshop's, and a custom one that's on it
        c.ops.put("maps", v -> {
            SomeMaps.some.clear();
            if(v < 0) return;
            Map map = new Map(new Fi("other.msav"), 9, 7, StringMap.of("name", v == 4 ? "Some Map" : "some MAP"), v == 0 || v == 3);
            map.workshop = v == 2;
            if(v >= 2) map.tags.put("steamid", "77");
            SomeMaps.some.add(new Map(files()[0], 9, 7, StringMap.of("name", "else"), true), map);
            for(Map of : SomeMaps.some) of.texture = texture();
        });
        c.ops.put("block", v -> Vars.editor.drawBlock = v < 0 ? null : new Block[]{Blocks.stone, Blocks.coloredFloor, Blocks.coloredWall, Blocks.runeOverlay, Blocks.characterOverlayWhite, Blocks.duo}[(int)v]);
        c.ops.put("landscape", v -> Core.settings.put("landscape", v > 0));
        c.ops.put("flags", v -> {
            Vars.state.rules.objectiveFlags.add("abc");
            Vars.state.rules.editor = Vars.state.rules.allowEditRules = true;
            TimerObjective timer = new TimerObjective("abc", 60f);
            countup(timer, 30f);
            Vars.state.rules.objectives.all.add(timer);
            Vars.state.stats.enemyUnitsDestroyed = 5;
        });
        c.ops.put("flagged", v -> told.append(of(Vars.state.rules.objectives.all.first(), "countup")).append(' ').append(Vars.state.stats.enemyUnitsDestroyed).append(' '));
        c.ops.put("unit", v -> {
            Vars.state.rules.disableUnitCap = true;
            Unit unit = UnitTypes.dagger.spawn(Team.sharded, 8f * v, 8f);
            unit.spawnedByCore = v > 0;
        });
        c.ops.put("mine", v -> Vars.player.unit(Groups.unit.first()));
        c.ops.put("core", v -> Vars.world.tile(4, 3).setBlock(Blocks.coreNucleus, Team.sharded));
        c.ops.put("env", v -> Vars.state.rules.env = Env.scorching);
        c.ops.put("units", v -> {
            for(Unit unit : Groups.unit) told.append(unit.type).append(' ').append(unit.team).append(' ').append(bits(unit.x, unit.y)).append(' ').append(unit.spawnedByCore).append(' ');
            told.append(Groups.weather.size()).append(' ').append(Vars.player.unit() == null ? "none" : Vars.player.unit().type).append(' ').append(bits(Vars.player.x, Vars.player.y)).append(' ').append(bits(Core.camera.position.x, Core.camera.position.y)).append(' ');
            Rules rules = Vars.state.rules;
            told.append(rules.limitMapArea).append(rules.sector == null).append(rules.fog).append(rules.infiniteResources).append(' ');
        });
        c.ops.put("weather", v -> {
            Vars.state.rules.limitMapArea = Vars.state.rules.fog = true;
            Vars.state.rules.sector = SectorPresets.groundZero.sector;
            Weathers.rain.create(1f, 100f);
        });
        c.ops.put("team", v -> Vars.editor.drawTeam = Team.get((int)v));
        c.ops.put("steam", v -> Vars.steam = v > 0);
        c.ops.put("works", v -> works());
        // not filled any more
        c.ops.put("empty", v -> {
            Vars.state.rules.teams.get(Team.sharded).fillItems = false;
            Vars.world.tile(7, 4).build.items.clear();
        });
        c.ops.put("player", v -> {
            if(v == 0){
                Vars.player.typing = Vars.player.admin = true;
                Vars.player.team(Team.crux);
            }
            told.append(Vars.player.typing).append(Vars.player.admin).append(' ').append(Vars.player.team()).append(' ');
        });
        c.ops.put("worked", v -> worked());
        c.steps = flat(steps);
        return c;
    }

    /** Something that carries items, something that makes power, and a core that its team's rules fill. */
    static void works(){
        World world = Vars.world;
        world.tile(0, 0).setBlock(Blocks.itemSource, Team.sharded);
        world.tile(0, 0).build.configureAny(Items.copper);
        for(int x = 1; x < 4; x++) world.tile(x, 0).setBlock(Blocks.conveyor, Team.sharded, 0);
        world.tile(4, 0).setBlock(Blocks.container, Team.sharded);
        world.tile(0, 5).setBlock(Blocks.solarPanel, Team.sharded);
        world.tile(1, 5).setBlock(Blocks.battery, Team.sharded);
        world.tile(1, 5).build.power.status = 0f;
        // the editor's tiles don't join what they make
        for(int x = 0; x < 2; x++) world.tile(0, 5).build.power.graph.add(world.tile(x, 5).build);
        world.tile(0, 5).build.power.graph.checkAdd();
        world.tile(7, 4).setBlock(Blocks.coreShard, Team.sharded);
        world.tile(8, 1).setBlock(Blocks.copperWall, Team.sharded);
        // a shield that cools, which is on nine tiles, and a team without a core
        world.tile(3, 3).setBlock(Blocks.forceProjector, Team.sharded);
        ((ForceProjector.ForceBuild)world.tile(3, 3).build).buildup = 5000f;
        world.tile(8, 6).setBlock(Blocks.copperWall, Team.crux);
        Vars.state.rules.teams.get(Team.crux).fillItems = true;
        // the team of the waves is there without one
        Vars.state.rules.waves = true;
        Vars.state.teams.getActive().add(Team.crux.data());
        Vars.state.rules.disableUnitCap = true;
        Vars.state.rules.planet = Planets.serpulo;
        Items.beryllium.shownPlanets.add(Planets.erekir);
        Time.setInternalTime(0);
        Vars.state.teams.registerCore((mindustry.world.blocks.storage.CoreBlock.CoreBuild)world.tile(7, 4).build);
        Vars.state.rules.teams.get(Team.sharded).fillItems = true;
        Time.run(5f, () -> told.append("ran "));
        Time.run(5000f, () -> told.append("late "));
        UnitTypes.dagger.spawn(Team.sharded, 30f, 30f);
        UnitTypes.dagger.weapons.first().bullet.create(null, Team.sharded, 20f, 20f, 0f);
    }

    static void worked(){
        World world = Vars.world;
        for(int x = 1; x < 5; x++) told.append(world.tile(x, 0).build.items.get(Items.copper)).append(' ');
        told.append(world.tile(7, 4).build.items.get(Items.lead)).append(' ').append(world.tile(7, 4).build.items.get(Items.beryllium)).append(' ').append(bits(world.tile(1, 5).build.power.status)).append(' ').append(Groups.unit.size()).append(' ').append(Groups.bullet.size()).append(' ').append(bits(Time.delta)).append(' ');
        told.append(bits(((ForceProjector.ForceBuild)world.tile(3, 3).build).buildup, Time.time)).append(' ');
        // nothing that waited is left
        float delta = Time.delta;
        Time.delta = 10000f;
        Time.update();
        Time.delta = delta;
    }

    static Object[] flat(Object... steps){
        Seq<Object> all = new Seq<>();
        for(Object step : steps) if(step instanceof Object[] more) all.addAll(flat(more));
        else all.add(step);
        return all.toArray(Object.class);
    }

    static final Object[] CLOSED = {"act", 1, "act", 0, "act", 0};

    static Object[] repeat(int from, int to, Func<Integer, Object[]> steps){
        Seq<Object> all = new Seq<>();
        for(int i = from; i < to; i++) all.addAll(steps.get(i));
        return all.toArray(Object.class);
    }

    /** The screen: its tools and their modes, the teams, the brush, the checks and the blocks. */
    static Case tools(){
        return screened("show", 0, "state", 0, "act", 0.5, "draw", 0, "small", 0, "act", 0.1, "draw", 0,
            repeat(1, 18, i -> new Object[]{"icon", i, "act", 0.1, "state", 0}),
            // turned all the way around, and once more
            repeat(0, 4, i -> new Object[]{"icon", 11, "act", 0.1, "state", 0}),
            // the modes of a tool, with the mouse's other button
            repeat(0, 10, i -> new Object[]{"at", i, "right", 0, "upright", 0, "act", 0.1, "state", 0}),
            "at", 7, "right", 0, "upright", 0, "act", 0.1, "draw", 0, "other", 1, "act", 0.1, "state", 0, "draw", 0, "right", 0, "upright", 0, "act", 0.1, "other", 2, "act", 0.1, "right", 0, "upright", 0, "act", 0.1, "other", 2, "act", 0.1, "state", 0,
            "right", 0, "upright", 0, "act", 0.1, "down", 0, "up", 0, "act", 0.1, "state", 0, "right", 0, "upright", 0, "act", 0.1,
            // each size of brush, one past the last, and one that's there when it's shown again
            repeat(0, 11, i -> new Object[]{"slide", i, "act", 0.1, "state", 0}), "slide", 3, "act", 0.1,
            // what's shown, and the middle of the map
            "checks", 0, "act", 0.1, "state", 0, "checks", 0, "state", 0, "moved", 30, "state", 0, "choice", 3, "state", 0,
            "x", 400, "y", 300, "act", 0.1, "state", 0, "hide", 0, "act", 0, "act", 0, "act", 0, "state", 0, CLOSED, "state", 0, "show", 0, "act", 0.1, "state", 0);
    }

    /** The blocks on the right: one is chosen, some are looked for, and what a block has to set. */
    static Case blocks(){
        return screened("show", 0, "act", 0.5, "small", 0, "write", 0,
            repeat(20, 40, i -> new Object[]{"icon", i * 7, "act", 0.1, "state", 0}),
            repeat(0, 5, i -> new Object[]{"write", i, "act", 0.1, "draw", 0}), "write", 12, "act", 0.1, "write", 0, "rebuild", 0, "act", 0.1,
            repeat(0, 6, i -> new Object[]{"block", i, "act", 0.1, "draw", 0, "act", 0.5, "draw", 0, "icon", 1000, "act", 0.1}),
            // the wheel goes back to the map once the mouse leaves the list
            "scroll", 0, "state", 0, "gone", 0, "state", 0, "gone", 0, "state", 0);
    }

    static Case keys(){
        Seq<Object> s = new Seq<>();
        s.addAll("show", 0, "act", 0.5, "small", 0);
        for(int mod = 0; mod < 4; mod++) for(int key = 0; key < KEYS.length; key++) s.addAll("mods", mod, "hit", key, "act", 0.1, "hit", -1, "state", 0, "back", 0, "act", 1, "act", 0, "act", 0);
        // each tool's modes by number
        for(int tool : new int[]{11, 13, 6}) s.addAll("mods", 0, "hit", tool, "act", 0.1, "mods", 1, "hit", 7, "act", 0.1, "state", 0, "hit", 8, "act", 0.1, "state", 0, "hit", 9, "act", 0.1, "state", 0, "hit", 10, "act", 0.1, "state", 0);
        // turned all the way around, and back
        for(int turn = 0; turn < 10; turn++) s.addAll("mods", 0, "hit", turn < 5 ? 1 : 2, "act", 0.1, "state", 0);
        // undone and done again, and not at all without the keyboard
        s.addAll("hit", 3, "act", 0.1, "state", 0, "hit", 4, "act", 0.1, "state", 0, "hit", 3, "act", 0.1, "mods", 3, "act", 0.1, "state", 0, "hit", -1, "keyboard", 0, "mods", 0, "hit", 1, "act", 0.1, "state", 0);
        return screened(s.toArray(Object.class));
    }

    /** What the menu opens and does. */
    static Case menu(){
        return screened("show", 0, "act", 0.5, "small", 0, "icon", 0, "act", 0.5, "draw", 0,
            // map info, generate, resize, a sector
            repeat(0, 4, i -> new Object[]{"choice", new int[]{1, 2, 3, 8}[i], "act", 0.5, "back", 0, CLOSED, "icon", 0, "act", 0.5}),
            // a new size, one that's the same, and one that's moved
            "choice", 3, "act", 0.5, "choice", 1, CLOSED, "state", 0, "icon", 0, "act", 0.5, "choice", 3, "act", 0.5, "write", 9, "write", 109, "choice", 1, CLOSED, "state", 0,
            "small", 0, "icon", 0, "act", 0.5,
            // export: the map and its picture
            "file", 0, "choice", 5, "act", 0.5, "draw", 0, "choice", 0, CLOSED, "tag", 0, "icon", 0, "act", 0.5, "file", 1, "choice", 5, "act", 0.5, "choice", 1, CLOSED,
            // import: them both, what is neither, and what is too large
            "file", 0, "icon", 0, "act", 0.5, "choice", 4, "act", 0.5, "draw", 0, "choice", 1, CLOSED, "state", 0, "tags", 0, "tiles", 0,
            repeat(1, 3, i -> new Object[]{"small", 0, "file", i, "icon", 0, "act", 0.5, "choice", 4, "act", 0.5, "choice", 1, CLOSED, "state", 0}),
            repeat(1, 5, i -> new Object[]{"small", 0, "file", i, "icon", 0, "act", 0.5, "choice", 4, "act", 0.5, "choice", 2, CLOSED, "state", 0, "tiles", 0}),
            repeat(5, 7, i -> new Object[]{"file", i, "icon", 0, "act", 0.5, "choice", 4, "act", 0.5, "choice", 2, CLOSED, "state", 0}), "small", 0,
            "file", -1, "icon", 0, "act", 0.5, "choice", 4, "act", 0.5, "choice", 2, CLOSED,
            // one of the maps there are
            "maps", 0, "icon", 0, "act", 0.5, "choice", 4, "act", 0.5, "choice", 0, "act", 0.5, "other", 1, "act", 0.1, "choice", 1, "act", 0.1, CLOSED, "state", 0,
            "icon", 0, "act", 0.5, "choice", 4, "act", 0.5, "choice", 0, "act", 0.5, "other", 0, "act", 0.1, "choice", 1, "act", 0.1, CLOSED, "state", 0,
            // only as wide, then only moved
            "small", 0, "icon", 0, "act", 0.5, "choice", 3, "act", 0.5, "write", 9, "choice", 1, CLOSED, "state", 0, "icon", 0, "act", 0.5, "choice", 3, "act", 0.5, "write", 205, "choice", 1, CLOSED, "state", 0,
            // what its filters make
            "small", 0, "tag", 9, "icon", 0, "act", 0.5, "choice", 2, "act", 0.5, "choice", 1, CLOSED, "tiles", 0, "state", 0,
            // out
            "icon", 0, "act", 0.5, "choice", 9, CLOSED, "state", 0, "tag", 0, "again", 0, "few", 0, "act", 0.1, "state", 0, "again", 2, "act", 0.1, "state", 0, "generateDialog", 0, "resetSaved", 0, "state", 0, "dispose", 0);
    }

    static Case saves(){
        Seq<Object> s = Seq.with("show", 0, "act", 0.5, "small", 0, "flags", 0, "state", 0, "icon", 0, "act", 0.5, "choice", 0, "act", 0.5, "state", 0, "flagged", 0, "tags", 0);
        s.addAll(CLOSED).addAll("back", 0).addAll(CLOSED).addAll("tag", 6, "icon", 0, "act", 0.5, "choice", 0, "act", 0.1, "back", 0).addAll(CLOSED).addAll("tag", 0, "tag", 7, "tag", 8);
        // the maps that have its name, in any letters
        for(int maps : new int[]{-1, 0, 1, 2, 3}) s.addAll("maps", maps, "resetSaved", 0, "mods", 1, "hit", 5, "act", 0.1, "hit", -1, "act", 0.1, "tags", 0, "state", 0, "tag", 5);
        // the player's unit leaves with what a core made
        s.addAll("maps", -1, "mods", 0, "unit", 0, "unit", 2, "mine", 0, "icon", 0, "act", 0.5, "choice", 0, "units", 0).addAll(CLOSED);
        // played, as the map lets it be; a phone's screen
        for(int map = 0; map < 3; map++) s.addAll("map", map, "mods", 2, "icon", 0, "act", 0.5, "choice", 7).addAll(CLOSED).addAll("state", 0, "show", 0, "act", 0.1, "small", 0, "tag", 0);
        s.addAll("tag", 6, "icon", 0, "act", 0.5, "choice", 7, "act", 0.5, "back", 0).addAll(CLOSED).addAll("mods", 0, "landscape", 1, "hide", 0).addAll(CLOSED).addAll("show", 0, "landscape", 0);
        // without shift, how to play is asked first
        for(int map = 0; map < 2; map++) s.addAll("tag", 0, "map", map, "icon", 0, "act", 0.5, "choice", 7, "act", 1, "act", 0, "act", 0, "draw", 0, "choice", 7, "state", 0).addAll(CLOSED).addAll("state", 0, "show", 0, "act", 0.1, "small", 0);
        return screened(s.toArray(Object.class));
    }

    /** In the game, and back in the editor. */
    static Case ingame(){
        return screened("show", 0, "act", 0.5, "small", 0, "team", 2, "unit", 0, "unit", 3, "weather", 0, "units", 0, "player", 0, "slide", 4, "icon", 0, "act", 0.5, "choice", 6, "state", 0, "units", 0, "player", 1, CLOSED, "resume", 0, "few", 0, "state", 0, "act", 0.5, "state", 0, "units", 0,
            "small", 0, "core", 0, "team", 1, "icon", 0, "act", 0.5, "choice", 6, "state", 0, "units", 0, CLOSED, "resume", 0, "few", 0, "act", 0.1, "small", 0, "env", 0, "icon", 0, "act", 0.5, "choice", 6, "units", 0, CLOSED, "resume", 0, "few", 0, "act", 0.1, "resume", 0, "few", 0, "state", 0);
    }

    static Case mobile(){
        Case c = screened("show", 0, "act", 0.5, "draw", 0, "state", 0, "at", 7, "down", 0, "up", 0, "act", 0.1, "down", 0, "up", 0, "act", 0.1, "draw", 0, "state", 0, "other", 1, "act", 0.1, "state", 0, "mobile", 0);
        Cons<arc.scene.ui.layout.Table> build = c.build;
        c.build = root -> {
            Vars.mobile = true;
            build.get(root);
        };
        return c;
    }

    /** What Steam's workshop has besides. */
    static Case steam(){
        Seq<Object> s = Seq.with("show", 0, "act", 0.5, "small", 0, "icon", 0, "act", 0.5, "draw", 0, "tag", 1, "act", 0.1, "tag", 2, "act", 0.1, "tag", 5, "tag", 0);
        for(int map = 0; map < 3; map++) for(int text = 3; text < 5; text++) s.addAll("map", map, "tag", text, "choice", 8).addAll(CLOSED).addAll("icon", 0, "act", 0.5);
        // it has a page: of a map of the game's, and of one that's custom; and it can't be saved
        for(int maps : new int[]{4, 1, 3, 2}) s.addAll("tag", 1, "maps", maps, "choice", 8).addAll(CLOSED).addAll("icon", 0, "act", 0.5);
        s.addAll("tag", 5, "maps", 1, "choice", 8).addAll(CLOSED).addAll("steam", 0);
        Case c = screened(s.toArray(Object.class));
        Cons<arc.scene.ui.layout.Table> build = c.build;
        c.build = root -> {
            Vars.steam = true;
            Vars.steamPlayerName = "abc";
            build.get(root);
        };
        return c;
    }

    /** The button to simulate, which only shows where a property is set. */
    static Case simulate(){
        Case c = screened("show", 0, "act", 0.5, "small", 0, "works", 0, "icon", 0, "act", 0.5, "draw", 0, "choice", 9, "act", 0.5, "draw", 0, "write", 6, "write", 1, "write", 8, "write", 5, "choice", 1, "worked", 0, CLOSED, "icon", 0, "act", 0.5, "choice", 9, "act", 0.5, "write", 1, "choice", 1, "worked", 0, CLOSED, "empty", 0, "icon", 0, "act", 0.5, "choice", 9, "act", 0.5, "write", 10, "write", 11, "write", 1, "choice", 1, "worked", 0, CLOSED, "icon", 0, "act", 0.5, "choice", 9, "act", 0.5, "choice", 1, "worked", 0);
        Cons<arc.scene.ui.layout.Table> build = c.build;
        c.build = root -> {
            System.setProperty("mindustry.editor.simulate.button", "true");
            build.get(root);
            System.clearProperty("mindustry.editor.simulate.button");
        };
        return c;
    }

    static Case info(){
        Case c = acted("", "abc", "a name that is a good deal longer than the fifty letters it may have", "{bundles:{en:{a:b}}}", "[abc", "[{class:NoiseFilter,seed:0}]", "ab".repeat(700));
        c.build = root -> {
            begin();
            Vars.editor.beginEdit(9, 7);
            screen = new MapEditorDialog();
            Vars.ui.editor = screen;
            screen.build();
            info = new MapInfoDialog();
        };
        c.ops.put("show", v -> info.show());
        c.ops.put("tags", v -> told.append(tags(Vars.editor.tags)));
        c.ops.put("locales", v -> Vars.editor.tags.put("locales", new String[]{"{en:{a:b}}", "[abc"}[(int)v]));
        c.ops.put("filters", v -> Vars.editor.tags.put("genfilters", "[{class:NoiseFilter,floor:sand,seed:5}]"));
        c.ops.put("objective", v -> Vars.state.rules.objectives.all.add(new FlagObjective()));
        c.ops.put("objectives", v -> told.append(Vars.state.rules.objectives.all.size).append(' '));
        Rules[] rules = {null};
        c.ops.put("winning", v -> {
            if(v == 0){
                rules[0] = Vars.state.rules;
                rules[0].winWave = 7;
            }else{
                told.append(rules[0].winWave).append(' ').append(Vars.state.rules == rules[0]).append(' ').append(Vars.state.rules.winWave).append(' ');
            }
        });
        Seq<Object> s = Seq.with("show", 0, "act", 0.5, "draw", 0, "tags", 0, "write", 2, "write", 106, "tags", 0, "write", 1, "write", 102, "write", 202, "tags", 0, "act", 0.1, "draw", 0);
        // waves, objectives, filters, texts, processors and assets
        for(int i : new int[]{1, 2, 3, 4, 5, 6}) s.addAll("choice", i, "act", 0.1, "act", 1, "act", 0, "act", 0, "back", 0).addAll(CLOSED).addAll("tags", 0, "show", 0, "act", 0.5);
        s.addAll("filters", 0, "choice", 3, "act", 0.1, "act", 1, "act", 0, "act", 0, "back", 0).addAll(CLOSED).addAll("tags", 0);
        for(int i = 0; i < 2; i++) s.addAll("locales", i, "show", 0, "act", 0.5, "choice", 4).addAll(CLOSED).addAll("back", 0).addAll(CLOSED).addAll("tags", 0);
        s.addAll("objective", 0, "show", 0, "act", 0.5, "choice", 2).addAll(CLOSED).addAll("back", 0).addAll(CLOSED).addAll("objectives", 0, "back", 0);
        // the rules, and new ones in their place
        s.addAll(CLOSED).addAll("winning", 0, "show", 0, "act", 0.5, "choice", 0, "act", 1, "act", 0, "act", 0, "winning", 1, "choice", 89, "act", 0.5, "choice", 2, "act", 1, "act", 0, "act", 0, "winning", 1, "back", 0).addAll(CLOSED);
        c.steps = s.toArray(Object.class);
        return c;
    }

    static final Case with(Case c){
        c.ops.put("scroll", v -> Core.scene.setScrollFocus(v == 0 ? (Element)of(screen, "pane") : screen.getView()));
        // a mouse hovers over nothing without a window, so the pane is told that it's gone
        c.ops.put("gone", v -> {
            for(var listener : ((Element)of(screen, "pane")).getListeners()) if(listener instanceof arc.scene.event.InputListener input) input.exit(null, 0f, 0f, -1, null);
        });
        c.ops.put("keyboard", v -> Core.scene.setKeyboardFocus(null));
        return c;
    }

    @Test
    public void write() throws Exception{
        record("editor-screen", new ObjectMap<>(), VectorsEditorScreen::cases);
    }

    static void cases(StringJoiner out) throws Exception{
        World world = Vars.world;
        Maps maps = Vars.maps;
        MapEditor editor = Vars.editor;
        Platform platform = Vars.platform;
        Logic logic = Vars.logic;
        Control control = Vars.control;
        Player player = Vars.player;
        Renderer renderer = Vars.renderer;
        double time = Time.getInternalTime();
        java.util.concurrent.ExecutorService executor = Vars.mainExecutor;
        Runnable undressed = VectorsEditorGenerate.dressed();
        dir = Fi.tempDirectory("rodustry");
        dir.child("c.msav").writeString("abc");
        Pixmap wide = new Pixmap(801, 1), high = new Pixmap(1, 801);
        dir.child("wide.png").writePng(wide);
        dir.child("high.png").writePng(high);
        dir.child("widest.png").writePng(new Pixmap(800, 1));
        dir.child("highest.png").writePng(new Pixmap(1, 800));
        String had = Core.settings.getString("locale", "default");
        Locale[] locales = Vars.locales;
        Core.settings.put("locale", "en");
        Vars.locales = new Locale[]{new Locale("de"), new Locale("en")};
        acting(() -> {
            Vars.ui = unmade(SomeScreenUI.class);
            Vars.ui.picker = unmade(SomePicker.class);
            Vars.ui.custom = unmade(SomeCustom.class);
            Vars.ui.consolefrag = unmade(mindustry.ui.fragments.ConsoleFragment.class);
            // the generate dialog's picture is there when it's asked for, not when a thread is done
            Vars.mainExecutor = new VectorsEditorGenerate.Direct();
            Core.input = new SomeKeys();
            Vars.world = new SomeEditorWorld();
            Vars.maps = unmade(SavingMaps.class);
            Vars.platform = new SomePlatform();
            Vars.renderer = VectorsEditorGenerate.renderer();
            Vars.logic = unmade(SomeScreenLogic.class);
            Vars.control = unmade(SomeControl.class);
            StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}");
            cases.add("\"info\": " + played(with(info())));
            cases.add("\"tools\": " + played(with(tools())));
            cases.add("\"blocks\": " + played(with(blocks())));
            cases.add("\"keys\": " + played(with(keys())));
            cases.add("\"menu\": " + played(with(menu())));
            cases.add("\"saves\": " + played(with(saves())));
            cases.add("\"ingame\": " + played(with(ingame())));
            cases.add("\"mobile\": " + played(with(mobile())));
            cases.add("\"steam\": " + played(with(steam())));
            cases.add("\"simulate\": " + played(with(simulate())));
            out.add(sharedElements()).add("\"cases\": " + cases);
        });
        Groups.clear();
        undressed.run();
        Time.setInternalTime(time);
        Items.beryllium.shownPlanets.remove(Planets.erekir);
        Vars.world = world;
        Vars.maps = maps;
        Vars.editor = editor;
        Vars.platform = platform;
        Vars.logic = logic;
        Vars.control = control;
        Vars.player = player;
        Vars.renderer = renderer;
        Vars.mainExecutor = executor;
        Core.settings.put("locale", had);
        Vars.locales = locales;
        dir.deleteDirectory();
    }
}
