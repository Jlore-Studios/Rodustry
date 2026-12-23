// Rodustry: original file (GPL-3.0).
// The defense lane's vectors for the dialog of a map's filters, as VectorsEditorObjectives' cases are. Written to
// RODUSTRY_OUT/vectors/editor-generate.json for tests/core/editor/EditorGenerate.spec.luau. Run it with:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java \
//     tools/extract/VectorsEditorDialogs.java tools/extract/VectorsEditorObjectives.java tools/extract/VectorsEditorGenerate.java
//
// The preview is made where it's asked for, as the port's executor does, so that nothing depends on when a thread runs;
// "act" then runs what it posted. filters gives the dialog the filters with that number; seed, Mathf's random numbers
// their seed; px and py put the mouse that far across the preview, in hundredths; since says that the last update of a
// drag was long ago, or that it's still to come. tell writes the dialog's filters, the preview's pixels and what the
// dialog waits for, and tiles the editor's tiles.
package rodustry;

import arc.*;
import arc.func.*;
import arc.graphics.*;
import arc.math.*;
import arc.math.geom.*;
import arc.scene.*;
import arc.scene.ui.*;
import arc.struct.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.editor.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.graphics.*;
import mindustry.io.*;
import mindustry.maps.*;
import mindustry.maps.filters.*;
import mindustry.world.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.util.*;
import java.util.concurrent.*;

import static rodustry.VectorsEditorDialogs.*;
import static rodustry.VectorsEditorObjectives.*;
import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;

public class VectorsEditorGenerate{
    static int W = 9, H = 7;

    static MapGenerateDialog generate;

    static class SomeGenerateUI extends TalkingUI{
        @Override public void showException(Throwable e){ told.append("exception "); }
    }

    /** Runs a task where it's submitted. */
    static class Direct extends AbstractExecutorService{
        @Override public void execute(Runnable run){ run.run(); }
        @Override public void shutdown(){}
        @Override public java.util.List<Runnable> shutdownNow(){ return java.util.List.of(); }
        @Override public boolean isShutdown(){ return false; }
        @Override public boolean isTerminated(){ return false; }
        @Override public boolean awaitTermination(long time, TimeUnit unit){ return true; }
    }

    static class SomeFloor extends FloorRenderer{
        @Override public void recacheTile(int x, int y){}
        @Override public void reload(boolean ignoreWalls){ told.append("floor ").append(ignoreWalls).append(' '); }
    }

    static class SomeBlocks extends BlockRenderer{
        @Override public void reload(){ told.append("blocks "); }
        @Override public void invalidateTile(Tile tile){}
        @Override public void addFloorIndex(Tile tile){}
        @Override public void removeFloorIndex(Tile tile){}
        @Override public void recacheWall(Tile tile){}
        @Override public void updateShadowTile(Tile tile){}
        @Override public void updateShadows(boolean ignoreBuildings, boolean ignoreTerrain){ told.append("shadows ").append(ignoreBuildings).append(ignoreTerrain).append(' '); }
    }

    /** A filter that asks for another update while the preview is made, once for each of busy, and may fail then. */
    static class BusyFilter extends GenerateFilter{
        static int busy;
        static boolean fails;

        @Override public FilterOption[] options(){ return new FilterOption[0]; }
        @Override public void apply(GenerateInput in){
            if(busy > 0){
                busy--;
                call("update");
                if(fails) throw new IllegalStateException("busy");
            }
            if(in.x == 0 && in.y == 0) told.append("made ").append(Vars.world.isGenerating()).append(' ');
            in.floor = Blocks.grass;
        }
    }

    static Object of(String name){
        try{
            Field f = MapGenerateDialog.class.getDeclaredField(name);
            f.setAccessible(true);
            return f.get(generate);
        }catch(ReflectiveOperationException e){
            throw new RuntimeException(e);
        }
    }

    static void put(String name, Object value){
        try{
            Field f = MapGenerateDialog.class.getDeclaredField(name);
            f.setAccessible(true);
            f.set(generate, value);
        }catch(ReflectiveOperationException e){
            throw new RuntimeException(e);
        }
    }

    static void call(String name){
        try{
            Method m = MapGenerateDialog.class.getDeclaredMethod(name);
            m.setAccessible(true);
            m.invoke(generate);
        }catch(ReflectiveOperationException e){
            throw new RuntimeException(e);
        }
    }

    @SuppressWarnings("unchecked")
    static Seq<GenerateFilter> filters(){
        return (Seq<GenerateFilter>)of("filters");
    }

    static MirrorFilter mirror(int angle, float x, float y) throws Exception{
        MirrorFilter out = new MirrorFilter();
        for(var e : java.util.Map.of("angle", (Object)angle, "axisX", x, "axisY", y).entrySet()){
            Field f = MirrorFilter.class.getDeclaredField(e.getKey());
            f.setAccessible(true);
            f.set(out, e.getValue());
        }
        return out;
    }

    static NoiseFilter noise(Block floor, Block block, float threshold) throws Exception{
        NoiseFilter out = new NoiseFilter();
        out.seed = 77;
        for(var e : java.util.Map.of("floor", (Object)floor, "block", block, "threshold", threshold, "scl", 5f).entrySet()){
            Field f = NoiseFilter.class.getDeclaredField(e.getKey());
            f.setAccessible(true);
            f.set(out, e.getValue());
        }
        return out;
    }

    /** 0 has none, 1 a few, 2 two mirrors, 3 one, 4 one with something before it, 5 the busy one, 6 one of each that the editor can apply, 7 two mirrors whose lines are past the map, and 8 one that looks far around. */
    static Seq<GenerateFilter> filters(int n){
        try{
            return switch(n){
                case 0 -> new Seq<>();
                case 1 -> Seq.with(noise(Blocks.sand, Blocks.sandWall, 0.5f), noise(Blocks.grass, Blocks.air, 0.45f), new ScatterFilter());
                case 2 -> Seq.with(mirror(45, 0.5f, 0.5f), mirror(90, 0.25f, 0.5f));
                case 3 -> Seq.with(mirror(0, 0.5f, 0.25f));
                case 4 -> Seq.with(noise(Blocks.sand, Blocks.sandWall, 0.5f), mirror(135, 0.5f, 0.5f));
                case 5 -> Seq.with(new BusyFilter());
                case 7 -> Seq.with(mirror(0, 1.5f, 0.5f), mirror(90, 0.5f, 1.7f));
                case 8 -> {
                    MedianFilter median = new MedianFilter();
                    Field radius = MedianFilter.class.getDeclaredField("radius");
                    radius.setAccessible(true);
                    radius.set(median, 7f);
                    yield Seq.with(median);
                }
                default -> {
                    Seq<GenerateFilter> all = new Seq<>();
                    for(Prov<GenerateFilter> type : Maps.allFilterTypes){
                        GenerateFilter filter = type.get();
                        filter.seed = 100 + all.size;
                        if(!filter.isPost()) all.add(filter);
                    }
                    yield all;
                }
            };
        }catch(Exception e){
            throw new RuntimeException(e);
        }
    }

    /** Floors of three kinds, a wall of rock here and there, an ore, one that's built, and a tile with data. */
    static void world(){
        Tiles tiles = Vars.world.resize(W, H);
        for(int i = 0; i < W * H; i++){
            int x = i % W, y = i / W;
            tiles.set(x, y, new EditorTile(x, y, (x + y) % 3 == 0 ? Blocks.darksand.id : x > 5 ? Blocks.stone.id : Blocks.grass.id, x == 3 ? Blocks.oreCopper.id : Blocks.air.id, x * y % 5 == 4 ? Blocks.stoneWall.id : i == 11 ? Blocks.copperWall.id : Blocks.air.id));
        }
        tiles.get(1, 0).data = 5;
        tiles.get(2, 0).extraData = 300;
    }

    static void tell(){
        told.append(filters().isEmpty() || !(filters().first() instanceof BusyFilter) ? JsonIO.write(filters()) : "busy").append(' ').append(of("generating")).append(' ').append(of("updateQueued")).append(' ').append(of("dragging") == null ? -1 : filters().indexOf((GenerateFilter)of("dragging"), true)).append(' ');
        Pixmap pixmap = (Pixmap)of("pixmap");
        told.append(pixmap == null).append(of("texture") == null).append(of("preview") == null).append(of("buffer1") == null).append(of("buffer2") == null).append(' ');
        if(pixmap != null) for(int y = 0; y < pixmap.height; y++) for(int x = 0; x < pixmap.width; x++) told.append(Integer.toHexString(pixmap.get(x, y))).append(x == pixmap.width - 1 ? ' ' : ',');
        told.append(Vars.world.isGenerating()).append(' ');
    }

    static Case generate(boolean applied, Object... steps){
        Case c = acted("", "12", "[{class:mindustry.maps.filters.NoiseFilter,seed:5,scl:3,threshold:0.4,octaves:2,falloff:0.5,floor:sand,block:sand-wall}]", "[abc", "abc");
        c.build = root -> {
            world();
            clipboard = null;
            Mathf.rand.setSeed(12345);
            BusyFilter.busy = 0;
            generate = new MapGenerateDialog(applied);
        };
        c.ops.put("show", v -> {
            if(applied) generate.show(generate::applyToEditor);
            else generate.show(filters((int)v), out -> told.append("applied ").append(out == filters()).append(' ').append(out.size).append(' '));
        });
        c.ops.put("filters", v -> {
            filters().set(filters((int)v));
            if(v >= 0 && of("preview") != null){
                call("rebuildFilters");
                call("update");
            }
        });
        c.ops.put("seed", v -> Mathf.rand.setSeed((long)v));
        c.ops.put("busy", v -> {
            BusyFilter.busy = Math.abs((int)v);
            BusyFilter.fails = v < 0;
        });
        c.ops.put("px", v -> mouseX = (int)on(v / 100f, 0f).x);
        c.ops.put("py", v -> mouseY = (int)on(0f, v / 100f).y);
        c.ops.put("since", v -> put("lastDrag", v > 0 ? 0L : Long.MAX_VALUE / 2));
        c.ops.put("slide", v -> {
            Slider slider = all(Slider.class, e -> true).get((int)v);
            slider.setValue(slider.getMinValue() + (slider.getMaxValue() - slider.getMinValue()) / 4f);
        });
        c.ops.put("edit", v -> {
            Vars.editor.tile(0, 0).setFloor(Blocks.sand.asFloor());
            Vars.editor.flushOp();
            told.append(Vars.editor.canUndo()).append(' ');
        });
        c.ops.put("changes", v -> Vars.updateEditorOnChange = v > 0);
        c.ops.put("size", v -> {
            width = (int)v;
            Core.scene.resize(width, 600);
            Events.fire(new EventType.ResizeEvent());
        });
        c.ops.put("focus", v -> {
            Element focus = Core.scene.getScrollFocus();
            told.append(focus == null ? "null" : focus instanceof ScrollPane ? "pane" : focus == generate ? "dialog" : "other").append(' ');
        });
        c.ops.put("focused", v -> Core.scene.setKeyboardFocus(v == 0 ? null : v == 1 ? generate : (Element)of("preview")));
        c.ops.put("tell", v -> tell());
        c.ops.put("tiles", v -> {
            for(Tile tile : Vars.world.tiles) told.append(tile.blockID()).append(',').append(tile.floorID()).append(',').append(tile.overlayID()).append(',').append(tile.getPackedData()).append(tile.build == null ? " " : "b ");
            told.append(Vars.editor.canUndo()).append(' ');
        });
        Seq<Object> all = new Seq<>();
        for(Object step : steps) if(step instanceof Object[] more) all.addAll(more);
        else all.add(step);
        c.steps = all.toArray(Object.class);
        return c;
    }

    /** Where that much across the preview and up it is on the stage. */
    static Vec2 on(float x, float y){
        Element preview = (Element)of("preview");
        return preview.localToStageCoordinates(new Vec2(preview.getWidth() * x, preview.getHeight() * y));
    }

    static final Object[] CLOSED = {"act", 1, "act", 0, "act", 0};

    /** What the editor applies: its buttons, each filter's, and what applying makes of the map. */
    static Case applied(){
        return generate(true, "show", 0, "tell", 0, "act", 0.5, "draw", 0, "tell", 0, "edit", 0, "tiles", 0,
            // some, made at random again, all and each; one up, one down, one more and one less
            "filters", 1, "tell", 0, "act", 0.1, "draw", 0, "tell", 0, "choice", 2, "act", 0.1, "tell", 0,
            "icon", 0, "act", 0.1, "tell", 0, "icon", 1, "act", 0.1, "tell", 0, "icon", 5, "act", 0.1, "tell", 0, "icon", 6, "act", 0.1, "tell", 0, "icon", 11, "act", 0.1, "tell", 0, "draw", 0,
            "icon", 15, "act", 0.1, "tell", 0, "icon", 3, "act", 0.1, "tell", 0,
            // an option
            "slide", 0, "tell", 0, "slide", 1, "act", 0.1, "tell", 0, "draw", 0,
            // applied to the map
            "choice", 1, "tell", 0, CLOSED, "tiles", 0, "show", 0, "act", 0.1, "tell", 0,
            // a filter that's added, the ores, and none
            "choice", 4, "act", 0.5, "draw", 0, "choice", 0, "act", 0.1, "tell", 0, CLOSED, "choice", 4, "act", 0.5, "choice", 9, CLOSED, "tell", 0, "choice", 5, "act", 0.5, "choice", 11, CLOSED, "tell", 0, "draw", 0,
            // the menu: copied, cleared, and loaded, with what can and can't be
            "clip", -1, "choice", 4, "act", 0.5, "draw", 0, "choice", 1, "choice", 0, CLOSED, "choice", 4, "act", 0.5, "choice", 2, CLOSED, "tell", 0, "choice", 3, "act", 0.5, "choice", 1, CLOSED, "tell", 0,
            "clip", 2, "choice", 4, "act", 0.5, "choice", 1, CLOSED, "tell", 0, "clip", 3, "choice", 3, "act", 0.5, "choice", 1, CLOSED, "tell", 0, "clip", 4, "choice", 3, "act", 0.5, "choice", 1, CLOSED, "choice", 3, "act", 0.5, "choice", 3, CLOSED,
            // left, which applies nothing, and opened again
            "choice", 0, CLOSED, "tell", 0, "tiles", 0, "show", 0, "act", 0.1, "tell", 0, "back", 0, CLOSED);
    }

    /** One of each filter, on the preview and the map. */
    static Case every(){
        return generate(true, "filters", 6, "show", 0, "act", 0.5, "draw", 0, "tell", 0, "choice", 3, "act", 0.1, "tell", 0, "size", 1700, "act", 0.1, "draw", 0, "size", 300, "act", 0.1, "size", 800, "act", 0.1, "checks", 0, "act", 0.1, "tell", 0, "choice", 2, CLOSED, "tiles", 0,
            "size", 1100, "tell", 0, "size", 800);
    }

    /** What a map keeps, which is applied however the dialog closes. */
    static Case kept(){
        return generate(false, "show", 1, "act", 0.5, "draw", 0, "tell", 0, "choice", 0, "tell", 0, CLOSED, "show", 0, "act", 0.5, "back", 0, CLOSED, "tell", 0,
            // as the game has them, and one that only the game runs
            "show", 0, "act", 0.5, "choice", 2, "act", 0.5, "draw", 0, "choice", 4, CLOSED, "tell", 0, "choice", 2, "act", 0.5, "choice", 3, CLOSED, "tell", 0,
            "choice", 3, "act", 0.5, "draw", 0, "choice", 11, CLOSED, "tell", 0, "choice", 3, "act", 0.5, "choice", 1, CLOSED, "choice", 1, "act", 0.1, "tell", 0, "back", 0, CLOSED, "tiles", 0);
    }

    /** A line that the mouse drags. */
    static Case mirrors(){
        Seq<Object> s = Seq.with("show", 2, "act", 0.5, "draw", 0, "px", 50, "py", 50, "right", 0, "tell", 0, "up", 0, "down", 0, "tell", 0, "act", 0.1, "draw", 0, "px", 60, "py", 40, "since", 0, "drag", 0, "tell", 0, "act", 0.1, "since", 1, "drag", 0, "tell", 0, "act", 0.1, "draw", 0, "px", 70, "py", 30, "up", 0, "tell", 0, "act", 0.1, "tell", 0, "drag", 0, "up", 0, "tell", 0);
        // on either line, near them and by neither
        for(int[] at : new int[][]{{25, 20}, {25, 80}, {90, 10}, {10, 90}, {50, 34}, {72, 50}, {76, 50}, {68, 10}, {1, 50}, {99, 99}, {35, 90}, {15, 10}}) s.addAll("px", at[0], "py", at[1], "down", 0, "tell", 0, "act", 0.1, "up", 0, "act", 0.1);
        // the only one, from anywhere on the map and just beside it, and as far as it goes
        s.addAll("show", 3, "act", 0.5, "draw", 0);
        for(int[] at : new int[][]{{50, 90}, {2, 85}, {98, 50}, {50, 17}, {50, 1}, {50, 99}, {-1, 50}, {-12, 50}, {101, 50}, {112, 50}, {50, 82}, {50, 86}, {50, 14}}) s.addAll("px", at[0], "py", at[1], "down", 0, "tell", 0, "act", 0.1, "px", at[1] * 3 - 100, "py", 200 - at[0] * 3, "drag", 0, "act", 0.1, "up", 0, "act", 0.1, "tell", 0);
        // with another filter before it; what's drawn over the preview while it works
        s.addAll("show", 4, "act", 0.5, "draw", 0, "px", 50, "py", 50, "down", 0, "tell", 0, "draw", 0, "act", 0.1, "up", 0, "draw", 0, "changes", 1, "draw", 0, "changes", 0, "act", 0, "draw", 0, "tell", 0);
        s.addAll("show", 1, "act", 0.1, "down", 0, "drag", 0, "up", 0, "tell", 0, "down", 0, "back", 0).addAll(CLOSED).addAll("tell", 0);
        return generate(false, s.toArray(Object.class));
    }

    /** What a map can't have by itself: lines past its edges; a preview that's wider than the map; and what asks for an update at once. */
    static Case more(){
        Seq<Object> s = new Seq<>();
        for(int[] at : new int[][]{{7, 98, 50}, {7, 50, 84}, {7, 50, 50}, {3, 97, 50}, {3, 99, 50}, {3, 102, 50}}) s.addAll("show", at[0], "act", 0.5, "px", at[1], "py", at[2], "down", 0, "tell", 0, "act", 0.1, "up", 0, "act", 0.1);
        s.addAll("size", 1700);
        for(int px : new int[]{2, 20, 30, 50, 70, 98}) s.addAll("show", 3, "act", 0.5, "draw", 0, "px", px, "py", 50, "down", 0, "tell", 0, "act", 0.1, "up", 0, "act", 0.1);
        s.addAll("size", 800, "changes", 1, "show", 1, "act", 0.5, "draw", 0, "slide", 0, "tell", 0, "act", 0.1, "tell", 0, "changes", 0);
        // cleared, and with the ores
        s.addAll("choice", 2, "act", 0.5, "draw", 0, "choice", 2, "tell", 0).addAll(CLOSED).addAll("tell", 0, "choice", 3, "act", 0.5, "draw", 0, "choice", 15, "tell", 0).addAll(CLOSED).addAll("tell", 0);
        s.addAll("choice", 2, "act", 0.5, "choice", 3, "tell", 0).addAll(CLOSED).addAll("tell", 0);
        // closed while a line is dragged
        s.addAll("show", 3, "act", 0.5, "px", 50, "py", 50, "down", 0, "tell", 0, "back", 0).addAll(CLOSED).addAll("tell", 0);
        return generate(false, s.toArray(Object.class));
    }

    /** An update that's asked for while another is made waits for it, once however often it's asked for; and one that fails. */
    static Case busy(){
        return generate(true, "filters", 5, "show", 0, "tell", 0, "act", 0.1, "tell", 0, "busy", 1, "choice", 2, "tell", 0, "act", 0, "tell", 0, "act", 0, "tell", 0, "busy", 3, "choice", 2, "choice", 2, "tell", 0, "act", 0, "tell", 0, "act", 0, "tell", 0,
            "busy", -1, "choice", 2, "tell", 0, "act", 0, "tell", 0, "act", 0, "tell", 0,
            // closed before the preview is there
            "choice", 2, "tell", 0, "choice", 1, "tell", 0, CLOSED, "tell", 0, "tiles", 0, "act", 0, "tell", 0,
            // which of the panes the mouse's wheel scrolls
            "filters", 1, "show", 0, "act", 0.5, "x", 700, "y", 400, "act", 0.1, "focus", 0, "x", 50, "act", 0.1, "focus", 0, "x", 700, "y", 5, "act", 0.1, "focus", 0, "y", 400, "act", 0.1, "focus", 0, "x", 5000, "act", 0.1, "focus", 0, "x", 700, "focused", 0, "act", 0.1, "focus", 0, "y", 5000, "act", 0.1, "focus", 0, "y", 400, "focused", 2, "act", 0.1, "focus", 0, "focused", 1,
            "choice", 3, "act", 0.5, "x", 50, "act", 0.1, "focus", 0, "back", 0, CLOSED, "focus", 0, "back", 0, CLOSED);
    }

    /** A phone's preview has a pixel for each three tiles. */
    static Case mobile(){
        Case c = generate(true, "filters", 1, "show", 0, "act", 0.5, "draw", 0, "tell", 0, "choice", 1, CLOSED, "tiles", 0, "filters", 2, "show", 0, "act", 0.5, "tell", 0, "filters", 0, "act", 0.1, "tell", 0, "filters", 6, "act", 0.1, "tell", 0, "filters", 8, "act", 0.1, "tell", 0, "mobile", 0);
        Cons<arc.scene.ui.layout.Table> build = c.build;
        c.build = root -> {
            Vars.mobile = true;
            build.get(root);
        };
        return c;
    }

    @Test
    public void write() throws Exception{
        record("editor-generate", new ObjectMap<>(), VectorsEditorGenerate::cases);
    }

    /** Gives each block a color and each floor a decoration. Returns what puts back their own. */
    static Runnable dressed(){
        // what the default filters scatter, which each floor finds for itself once the content has its icons, and the colors, which come from them
        ObjectMap<Block, Block> decorations = new ObjectMap<>();
        ObjectMap<Block, Color> colors = new ObjectMap<>();
        for(Block block : Vars.content.blocks()){
            colors.put(block, block.mapColor);
            block.mapColor = new Color((block.id % 256 << 24) | (block.id * 7 % 256 << 16) | (block.id * 31 % 256 << 8) | 255);
            if(block.isFloor()){
                decorations.put(block, block.asFloor().decoration);
                block.asFloor().decoration = block.id % 11 == 0 ? Blocks.boulder : Blocks.air;
            }
        }
        return () -> {
            for(var e : decorations) e.key.asFloor().decoration = e.value;
            for(var e : colors) e.key.mapColor = e.value;
        };
    }

    /** A renderer whose blocks and floor only say what they're asked. */
    static Renderer renderer() throws Exception{
        Renderer renderer = unmade(Renderer.class);
        BlockRenderer blocks = unmade(SomeBlocks.class);
        set(BlockRenderer.class, blocks, "floor", unmade(SomeFloor.class));
        set(Renderer.class, renderer, "blocks", blocks);
        return renderer;
    }

    static void set(Class<?> in, Object on, String name, Object value) throws Exception{
        Field f = in.getDeclaredField(name);
        f.setAccessible(true);
        f.set(on, value);
    }

    static void cases(StringJoiner out) throws Exception{
        World world = Vars.world;
        Maps maps = Vars.maps;
        MapEditor editor = Vars.editor;
        Renderer renderer = Vars.renderer;
        ExecutorService executor = Vars.mainExecutor;
        Runnable undressed = dressed();
        acting(() -> {
            Vars.ui = unmade(SomeGenerateUI.class);
            Vars.mainExecutor = new Direct();
            Vars.world = new World();
            Vars.maps = unmade(Maps.class);
            Vars.renderer = renderer();
            Field chunks = EditorRenderer.class.getDeclaredField("chunks");
            chunks.setAccessible(true);
            // the editor's sprites are VectorsUi's
            chunks.set(Vars.editor.renderer, Array.newInstance(chunks.getType().getComponentType(), 0));
            StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}");
            cases.add("\"applied\": " + played(applied()));
            cases.add("\"every\": " + played(every()));
            cases.add("\"kept\": " + played(kept()));
            cases.add("\"mirrors\": " + played(mirrors()));
            cases.add("\"more\": " + played(more()));
            cases.add("\"busy\": " + played(busy()));
            cases.add("\"mobile\": " + played(mobile()));
            out.add(sharedElements()).add("\"cases\": " + cases);
        });
        Groups.clear();
        undressed.run();
        Vars.world = world;
        Vars.maps = maps;
        Vars.editor = editor;
        Vars.renderer = renderer;
        Vars.mainExecutor = executor;
    }
}
