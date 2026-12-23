// Rodustry: original file (GPL-3.0).
// The defense lane's vectors for the dialog of a map's world processors, as VectorsEditorObjectives' cases are, over small
// worlds. Written to RODUSTRY_OUT/vectors/editor-processors.json for tests/core/editor/EditorProcessors.spec.luau. Run it with:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java \
//     tools/extract/VectorsEditorDialogs.java tools/extract/VectorsEditorObjectives.java tools/extract/VectorsEditorProcessors.java
//
// world makes the world with that number, tell writes its blocks and its processors, editor says whether the editor is
// open, and game whether it's the game, with the editor's rules.
package rodustry;

import arc.*;
import arc.func.*;
import arc.math.geom.*;
import arc.struct.*;
import mindustry.*;
import mindustry.ai.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.core.GameState.*;
import mindustry.editor.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.graphics.*;
import mindustry.input.*;
import mindustry.logic.*;
import mindustry.ui.*;
import mindustry.ui.fragments.*;
import mindustry.world.*;
import mindustry.world.blocks.logic.LogicBlock.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.util.*;

import static rodustry.VectorsEditorDialogs.*;
import static rodustry.VectorsEditorObjectives.*;
import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;

public class VectorsEditorProcessors{
    static final int W = 5, H = 4;

    static boolean shown;

    static class SomeProcessorsUI extends TalkingUI{
        @Override public void showConfirm(String text, Runnable confirmed){
            told.append("confirm ").append(text).append(' ');
            confirmed.run();
        }
        @Override public void showTextInput(String title, String text, int length, String def, Cons<String> confirmed){
            told.append("input ").append(title).append(' ').append(text).append(' ').append(length).append(' ').append(def).append(' ');
            confirmed.get(def.isEmpty() ? "Abc" : def + "x");
        }
    }

    static class SomeCodeDialog extends LogicDialog{
        @Override public void show(String code, LExecutor executor, boolean privileged, Cons<String> modified){
            told.append("logic ").append(code).append(' ').append(executor != null).append(' ').append(privileged).append(' ');
            modified.get("end");
        }
    }

    static class SomeEditorDialog extends MapEditorDialog{
        @Override public boolean isShown(){ return shown; }
    }

    static class SomeFloor extends FloorRenderer{
        @Override public void recacheTile(int x, int y){ told.append("floor ").append(x).append(' ').append(y).append(' '); }
    }

    static class SomeConfig extends BlockConfigFragment{
        @Override public void showConfig(Building tile){ told.append("config ").append(tile.tile.x).append(' ').append(tile.tile.y).append(' '); }
    }

    static class SomeHandler extends DesktopInput{
        @Override public void panCamera(Vec2 position){ told.append("pan ").append(position).append(' '); }
    }

    static void set(Class<?> in, Object on, String name, Object value) throws Exception{
        Field f = in.getDeclaredField(name);
        f.setAccessible(true);
        f.set(on, value);
    }

    /** One of the fonts' maps. */
    static <T> T of(String map, Class<T> type) throws Exception{
        Field f = Fonts.class.getDeclaredField(map);
        f.setAccessible(true);
        return type.cast(f.get(null));
    }

    static ObjectMap<?, ?> largeIcons() throws Exception{
        return of("largeIcons", ObjectMap.class);
    }

    static LogicBuild processor(int x, int y, String tag, char icon){
        Tile tile = Vars.world.tile(x, y);
        tile.setBlock(Blocks.worldProcessor, Team.sharded, 0);
        LogicBuild build = (LogicBuild)tile.build;
        build.tag = tag;
        build.iconTag = icon;
        return build;
    }

    /** 0 has none, 1 a few, 2 no room, 3 room for the last alone, and 4 one that's open on its right. Every other column's floor is water, which has no wall of its own. */
    static void world(int n){
        Tiles tiles = Vars.world.resize(W, H);
        for(int i = 0; i < W * H; i++) tiles.set(i % W, i / W, new Tile(i % W, i / W, i % W % 2 == 0 ? Blocks.darksand : Blocks.deepwater, Blocks.air, Blocks.air));
        if(n == 1){
            processor(0, 0, "abc", (char)0);
            processor(1, 1, null, Iconc.add);
            processor(1, 2, "Mac", Iconc.blockDuo);
            processor(3, 3, "", (char)0);
            processor(4, 0, "x", (char)0);
            for(int[] at : new int[][]{{1, 0}, {0, 1}, {4, 1}, {2, 1}}) tiles.get(at[0], at[1]).setBlock(Blocks.stoneWall);
            tiles.get(2, 3).setBlock(Blocks.router, Team.sharded, 0);
        }else if(n == 4){
            processor(0, 0, "abc", (char)0);
            tiles.get(0, 1).setBlock(Blocks.stoneWall);
        }else if(n >= 2){
            for(Tile tile : tiles) if(n == 2 || tile.x < W - 1 || tile.y < H - 1) tile.setBlock(Blocks.copperWall, Team.sharded, 0);
        }
    }

    static String blocks(){
        StringBuilder out = new StringBuilder();
        for(Tile tile : Vars.world.tiles) if(tile.block() != Blocks.air){
            out.append(tile.x).append(',').append(tile.y).append(' ').append(tile.block().name);
            if(tile.build instanceof LogicBuild build) out.append(' ').append(build.team).append(' ').append(build.tag).append(' ').append((int)build.iconTag).append(' ').append(build.rotation).append(' ').append(build.code);
            out.append("; ");
        }
        return out.toString();
    }

    static Case processors(){
        MapProcessorsDialog[] d = {null};
        Case c = acted("", "ab", "MAC", "x", "a.");
        c.build = root -> {
            shown = false;
            world(0);
            d[0] = new MapProcessorsDialog();
        };
        c.ops.put("show", v -> d[0].show());
        c.ops.put("world", v -> world((int)v));
        c.ops.put("editor", v -> shown = v > 0);
        c.ops.put("game", v -> {
            Vars.state.rules.editor = v == 1;
            Vars.state.set(v > 0 ? State.playing : State.menu);
        });
        c.ops.put("tell", v -> told.append(blocks()));
        Object[] closed = {"act", 1, "act", 0, "act", 0};
        // none, then one that's added, and another with the editor open
        Seq<Object> s = new Seq<>();
        s.addAll("show", 0, "act", 0.5, "draw", 0, "tell", 0, "write", 1, "act", 0.1, "write", 0, "act", 0.1, "choice", 1, "act", 0.1, "draw", 0, "tell", 0, "editor", 1, "choice", 2, "act", 0.1, "tell", 0, "choice", 2).addAll(closed);
        // no room
        s.addAll("world", 2, "show", 0, "act", 0.5, "choice", 1, "tell", 0, "choice", 0).addAll(closed);
        s.addAll("world", 3, "show", 0, "act", 0.5, "choice", 1, "tell", 0, "choice", 1).addAll(closed);
        s.addAll("world", 4, "show", 0, "act", 0.5, "icon", 2, "act", 0.1, "tell", 0, "back", 0).addAll(closed);
        // a few, some of which are found
        s.addAll("world", 1, "show", 0, "act", 0.5, "draw", 0, "write", 1, "act", 0.1, "draw", 0, "write", 2, "act", 0.1, "write", 3, "act", 0.1, "write", 4, "act", 0.1, "write", 0, "act", 0.1);
        // one's code, its name and its icon
        s.addAll("choice", 1, "act", 0.1, "tell", 0, "icon", 4, "act", 0.1, "tell", 0, "icon", 1, "act", 0.1, "tell", 0, "icon", 0, "act", 0.5, "draw", 0, "icon", 1).addAll(closed).addAll("tell", 0, "draw", 0);
        // on a phone, and in the game, where one can be gone to
        s.addAll("mobile", 1, "write", 1, "act", 0.1, "draw", 0, "mobile", 0, "write", 0, "act", 0.1, "game", 2, "write", 1, "act", 0.1, "write", 0, "act", 0.1, "game", 1, "write", 1, "act", 0.1, "write", 0, "act", 0.1, "draw", 0, "icon", 6).addAll(closed).addAll("tell", 0, "game", 0, "show", 0, "act", 0.5);
        // each deleted: with walls around it, with others beside it, and what's left alone in the open
        for(int i : new int[]{2, 2, 11, 5, 2, 2}) s.addAll("icon", i, "act", 0.1, "tell", 0);
        s.addAll("draw", 0, "back", 0).addAll(closed);
        c.steps = s.toArray(Object.class);
        return c;
    }

    @Test
    public void write() throws Exception{
        record("editor-processors", new ObjectMap<>(), VectorsEditorProcessors::cases);
    }

    @SuppressWarnings("unchecked")
    static void cases(StringJoiner out) throws Exception{
        World world = Vars.world;
        Control control = Vars.control;
        Renderer renderer = Vars.renderer;
        Block[] walls = {Blocks.darksand.asFloor().wall, Blocks.deepwater.asFloor().wall};
        Blocks.darksand.asFloor().wall = Blocks.duneWall;
        Blocks.deepwater.asFloor().wall = Blocks.air;
        acting(() -> {
            SomeProcessorsUI ui = unmade(SomeProcessorsUI.class);
            ui.logic = unmade(SomeCodeDialog.class);
            ui.editor = unmade(SomeEditorDialog.class);
            Vars.ui = ui;
            // as the game has it once its fonts know the content's icons
            largeIcons().clear();
            Fonts.registerIcon("duo", "block-duo", Iconc.blockDuo, Core.atlas.find("block-duo"));
            Vars.world = new World();
            // as it is once a world has loaded, one of this size
            for(String ores : new String[]{"ores", "wallOres"}) set(BlockIndexer.class, Vars.indexer, ores, new IntSeq[Vars.content.items().size][][]);
            for(String size : new String[]{"quadWidth", "quadHeight"}) set(BlockIndexer.class, Vars.indexer, size, 1);
            Vars.renderer = unmade(Renderer.class);
            BlockRenderer blocks = unmade(BlockRenderer.class);
            set(BlockRenderer.class, blocks, "floor", unmade(SomeFloor.class));
            set(Renderer.class, Vars.renderer, "blocks", blocks);
            Vars.control = unmade(Control.class);
            Vars.control.input = unmade(SomeHandler.class);
            set(InputHandler.class, Vars.control.input, "config", unmade(SomeConfig.class));
            String played = "{\n\"processors\": " + played(processors()) + "\n}";
            out.add(sharedElements()).add("\"cases\": " + played);
        });
        Vars.world = world;
        Vars.control = control;
        Vars.renderer = renderer;
        Blocks.darksand.asFloor().wall = walls[0];
        Blocks.deepwater.asFloor().wall = walls[1];
        // the next recorder's fonts are others
        largeIcons().clear();
        of("unicodeIcons", ObjectIntMap.class).remove("duo");
        of("stringIcons", ObjectMap.class).remove("duo");
        of("unicodeToName", IntMap.class).remove(Iconc.blockDuo);
    }
}
