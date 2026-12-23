// Rodustry: original file (GPL-3.0).
// The maps lane's vectors for the widgets of the map filters' options (docs/LANES.md): each case builds options into a
// table, then drags, presses and picks from them in a scene. "offered" is which blocks they offer. Written to
// RODUSTRY_OUT/vectors/filteroptions.json, in the form of VectorsArcDialogs' cases, whose steps these use, for
// tests/core/maps/filters/FilterOptions.spec.luau.
package rodustry;

import arc.*;
import arc.backend.headless.*;
import arc.files.*;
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
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.gen.*;
import mindustry.logic.*;
import mindustry.maps.filters.*;
import mindustry.graphics.*;
import mindustry.ui.*;
import mindustry.ui.dialogs.*;
import mindustry.world.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.charset.*;
import java.util.*;

import static rodustry.VectorsArcDialogs.*;
import static rodustry.VectorsUiScreens.Recorder;
import static rodustry.VectorsUiStyles.*;

public class VectorsMapsFilterOptions{
    static String clipboard;

    static class ToldUI extends UI{
        @Override public void showInfoFade(String info){ told.append(info).append(' '); }
    }

    static class ToldLogic extends LogicDialog{
        @Override public void show(String code, LExecutor executor, boolean privileged, Cons<String> modified){
            told.append(code).append(executor == null).append(privileged).append(' ');
            modified.get(code == null ? "first" : code + "+");
        }
    }

    @SuppressWarnings("unchecked")
    static <T> T unsafe(Class<T> type) throws Exception{
        Field f = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        f.setAccessible(true);
        return (T)((sun.misc.Unsafe)f.get(null)).allocateInstance(type);
    }

    static FilterOption option(String kind, Class<?>[] types, Object... args) throws Exception{
        Constructor<?> make = Class.forName("mindustry.maps.filters.FilterOption$" + kind).getDeclaredConstructor(types);
        make.setAccessible(true);
        FilterOption option = (FilterOption)make.newInstance(args);
        option.changed = () -> told.append("changed ");
        return option;
    }

    static Table root(FilterOption... options){
        Table root = new Table();
        root.setFillParent(true);
        Core.scene.add(root);
        for(FilterOption option : options) option.build(root);
        return root;
    }

    static void touch(Element e, KeyCode key, float across){
        // the scene is as large as the screen, whose y a scene takes from the bottom too
        Vec2 at = e.localToStageCoordinates(new Vec2(e.getWidth() * across, e.getHeight() / 2f));
        Core.scene.touchDown((int)at.x, (int)at.y, 0, key);
        told.append("| ");
        Core.scene.touchUp((int)at.x, (int)at.y, 0, key);
    }

    static <T> T first(Element e, Class<T> type, int skip){
        for(int i = 0; i < VectorsUiScreens.count; i++){
            if(type.isInstance(VectorsUiScreens.order[i]) && skip-- == 0) return type.cast(VectorsUiScreens.order[i]);
        }
        throw new IllegalStateException(type.getName());
    }

    static Play sliders(){
        Play c = new Play();
        float[] value = {30.254f, 0.5f, 2f};
        c.build = () -> {
            try{
                FilterOption[] options = new FilterOption[3];
                for(int i = 0; i < 3; i++){
                    int n = i;
                    Floatp get = () -> value[n];
                    Floatc set = v -> { value[n] = v; told.append(n).append('=').append(bits(v)).append(' '); };
                    options[i] = i == 1 ?
                        option("SliderOption", new Class<?>[]{String.class, Floatp.class, Floatc.class, float.class, float.class}, "scale", get, set, 0f, 1f) :
                        option("SliderOption", new Class<?>[]{String.class, Floatp.class, Floatc.class, float.class, float.class, float.class}, "octaves", get, set, i, 40f, i == 0 ? 1f : 0.5f);
                }
                Field display = options[2].getClass().getDeclaredField("display");
                display.setAccessible(true);
                display.setBoolean(options[2], false);
                Vars.updateEditorOnChange = false;
                Table root = root(options[0], options[1]);
                Vars.updateEditorOnChange = true;
                options[2].build(root);
                Vars.updateEditorOnChange = false;
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        };
        for(int i = 0; i < 3; i++){
            int n = i;
            c.ops.put("slide" + i, v -> first(null, Slider.class, n).setValue(v));
            c.ops.put("touch" + i, v -> touch(first(null, Slider.class, n), KeyCode.mouseLeft, v));
            c.ops.put("set" + i, v -> value[n] = v);
        }
        c.steps = new Object[]{"act", 0.1, "draw", 0, "slide0", 12.6, "act", 0.1, "draw", 0, "slide1", 0.123456, "act", 0.1, "draw", 0, "slide2", 7.3, "act", 0.1, "draw", 0,
            "touch0", 0.25, "act", 0.1, "draw", 0, "touch1", 0.75, "act", 0.1, "draw", 0, "touch2", 0.5, "act", 0.1, "draw", 0, "set0", 99.999, "set1", 7, "act", 0.1, "draw", 0,
            "width", 200, "act", 0.1, "act", 0.1, "draw", 0};
        return c;
    }

    static Play toggles(){
        Play c = new Play();
        boolean[] value = {true, false};
        c.build = () -> {
            try{
                FilterOption[] options = new FilterOption[2];
                for(int i = 0; i < 2; i++){
                    int n = i;
                    Boolp get = () -> value[n];
                    Boolc set = v -> { value[n] = v; told.append(n).append('=').append(v).append(' '); };
                    options[i] = option("ToggleOption", new Class<?>[]{String.class, Boolp.class, Boolc.class}, i == 0 ? "rotate" : "loop", get, set);
                }
                root(options);
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        };
        c.ops.put("touch", v -> touch(first(null, CheckBox.class, (int)v), KeyCode.mouseLeft, 0.5f));
        c.steps = new Object[]{"act", 0.1, "draw", 0, "touch", 0, "act", 0.1, "draw", 0, "touch", 1, "act", 0.1, "draw", 0, "touch", 0, "touch", 1, "act", 0.1, "draw", 0};
        return c;
    }

    static final String[] clips = {null, "no such block", "cliff", "copper-wall", "air", "deep-water"};

    /** A picker of this many blocks, air first, or of the first dozen without it. */
    static Play blocks(int many){
        Play c = new Play();
        Block[] value = {many == 0 ? Blocks.stone : Blocks.air};
        c.build = () -> {
            try{
                clipboard = null;
                root(option("BlockOption", new Class<?>[]{String.class, Prov.class, Cons.class, Boolf.class}, "block",
                    (Prov<Block>)() -> value[0], (Cons<Block>)b -> { value[0] = b; told.append(b.name).append(' '); },
                    (Boolf<Block>)b -> many == 0 ? b.id > 0 && b.id < 13 : b.id < many));
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        };
        c.ops.put("left", v -> touch(first(null, Button.class, 0), KeyCode.mouseLeft, 0.5f));
        c.ops.put("middle", v -> touch(first(null, Button.class, 0), KeyCode.mouseMiddle, 0.5f));
        c.ops.put("right", v -> touch(first(null, Button.class, 0), KeyCode.mouseRight, 0.5f));
        c.ops.put("clip", v -> clipboard = clips[(int)v]);
        c.ops.put("pick", v -> touch(picked((int)v), KeyCode.mouseLeft, 0.5f));
        c.ops.put("over", v -> VectorsUiScreens.pointer(picked((int)v), InputEvent.InputEventType.enter));
        c.ops.put("off", v -> VectorsUiScreens.pointer(picked((int)v), InputEvent.InputEventType.exit));
        c.steps = many > 0 ?
            new Object[]{"act", 0.1, "draw", 0, "left", 0, "act", 0.1, "act", 0.5, "draw", 0, "pick", 11, "act", 0.6, "act", 0.1, "draw", 0} :
            new Object[]{"act", 0.1, "draw", 0, "middle", 0, "right", 0, "clip", 1, "right", 0, "clip", 2, "right", 0, "clip", 3, "right", 0, "clip", 4, "right", 0, "act", 0.1, "draw", 0, "clip", 5, "right", 0, "act", 0.1, "draw", 0,
                "left", 0, "act", 0.5, "act", 0.1, "draw", 0, "over", 3, "act", 0.5, "act", 0.5, "draw", 0, "off", 3, "act", 0.5, "pick", 3, "act", 0.6, "act", 0.1, "draw", 0, "middle", 0,
                "left", 0, "act", 0.5, "key", KeyCode.escape.ordinal(), "act", 0.6, "act", 0.1};
        return c;
    }

    static Element picked(int i){
        BaseDialog dialog = (BaseDialog)Core.scene.root.getChildren().find(e -> e instanceof BaseDialog);
        return ((Group)((ScrollPane)dialog.cont.getChildren().first()).getWidget()).getChildren().get(i);
    }

    static Play logic(){
        Play c = new Play();
        LogicFilter filter = new LogicFilter();
        c.build = () -> {
            FilterOption[] options = filter.options();
            for(FilterOption option : options) option.changed = () -> told.append("changed ");
            root(options);
        };
        c.ops.put("touch", v -> {
            touch(first(null, Button.class, (int)v), KeyCode.mouseLeft, 0.5f);
            told.append(filter.code).append(filter.loop).append(' ');
        });
        c.steps = new Object[]{"act", 0.1, "draw", 0, "touch", 0, "touch", 0, "touch", 1, "act", 0.1, "draw", 0, "touch", 1};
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
        new HeadlessApplication(new ApplicationCore(){
            @Override public void setup(){
                Application app = Core.app;
                try{
                    Core.settings.setDataDirectory(new Fi(java.nio.file.Files.createTempDirectory("rodustry-options").toFile()));
                    Vars.headless = true;
                    Vars.net = new mindustry.net.Net(null){
                        @Override public boolean active(){ return online[0]; }
                    };
                    Vars.tree = new FileTree();
                    Vars.init();
                    Vars.world = new World();
                    Vars.content.createBaseContent();
                    java.nio.file.Files.write(dir.resolve("filteroptions.json"), json().getBytes(StandardCharsets.UTF_8));
                }catch(Throwable e){
                    e.printStackTrace();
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
        // as VectorsArcDialogs sets its scene, whose own cases use a folder that two of them can't at once
        r = new Random(61);
        names.clear();
        arc.util.Timer.instance().stop();
        // a pressed button looks it for 0.1 s of the real clock, which the port's specs stop and a busy machine doesn't
        ClickListener.visualPressedDuration = 1000000f;
        Core.app = new MockApplication(){
            @Override public void post(Runnable run){ posted.add(run); }
            @Override public String getClipboardText(){ return clipboard; }
            @Override public void setClipboardText(String text){ clipboard = text; told.append("copied:").append(text).append(' '); }
        };
        Core.graphics = new MockGraphics(){
            @Override public int getWidth(){ return width; }
            @Override public int getHeight(){ return height; }
            @Override public int getBackBufferWidth(){ return width; }
            @Override public int getBackBufferHeight(){ return height; }
        };
        Core.input = new MockInput();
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
        for(char ch : "0123456789def".toCharArray()) Fonts.def.getData().setGlyph(ch, Fonts.def.getData().getGlyph('a'));
        Tex.load();
        Icon.load();
        Styles.load();
        for(Class<?> from : new Class<?>[]{Fonts.class, Tex.class, Icon.class, Styles.class})
            for(Field f : from.getFields()) if(!(f.get(null) instanceof ObjectMap)) names.put(f.get(null), from.getSimpleName() + "." + f.getName());
        Vars.ui = unsafe(ToldUI.class);
        Vars.ui.logic = unsafe(ToldLogic.class);
        for(Block b : Vars.content.blocks()) if(b.id < 120) b.uiIcon = Core.atlas.find("block-" + b.name + "-ui");
        arc.audio.Sound back = Sounds.uiBack;
        Sounds.uiBack = new arc.audio.Sound(){
            @Override public int play(){
                told.append("uiBack ");
                return -1;
            }
        };
        StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}");
        cases.add("\"sliders\": " + play(sliders()));
        cases.add("\"toggles\": " + play(toggles()));
        cases.add("\"dozen\": " + play(blocks(0)));
        cases.add("\"hundred\": " + play(blocks(100)));
        cases.add("\"more\": " + play(blocks(101)));
        cases.add("\"logic\": " + play(logic()));
        Vars.ui = null;
        Sounds.uiBack = back;
        String offered = offered();
        StringJoiner bundle = new StringJoiner(", ", "{", "}");
        for(int i = 0; i < BUNDLE.length; i += 2) bundle.add(str(BUNDLE[i]) + ": " + str(BUNDLE[i + 1]));
        return "{\n\"offered\": " + offered + ",\n\"cases\": " + cases + ",\n\"bundle\": " + bundle + ",\n\"small\": " + str(small) + ",\n\"large\": " + str(large) + ",\n\"regions\": " + atlas.made + "\n}\n";
    }

    /** Which blocks each kind of option offers, when three blocks of four have an icon: a digit for each block, by id. */
    @SuppressWarnings("unchecked")
    static String offered() throws Exception{
        for(Block b : Vars.content.blocks()) b.fullIcon = Core.atlas.find(b.id % 4 == 3 ? "error" : "white");
        boolean headless = Vars.headless;
        Vars.headless = false;
        StringJoiner all = new StringJoiner(",\n", "{\n", "\n}");
        for(Field f : FilterOption.class.getFields()){
            if(!Modifier.isStatic(f.getModifiers())) continue;
            StringBuilder digits = new StringBuilder();
            for(Block b : Vars.content.blocks()) digits.append(((Boolf<Block>)f.get(null)).get(b) ? 1 : 0);
            all.add("\"" + f.getName() + "\": \"" + digits + "\"");
        }
        Vars.headless = headless;
        return all.toString();
    }
}
