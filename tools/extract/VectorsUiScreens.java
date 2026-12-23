// Rodustry: original file (GPL-3.0).
// The ui lane's vectors for what mindustry.ui builds: each case builds a table and takes steps with it, and after each
// step the whole tree is written down, with what it draws. Written to RODUSTRY_OUT/vectors/screens.json for
// tests/core/ui/Screens.spec.luau (tests/screens.luau replays it). VectorsUiStyles makes the fonts and the atlas:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java
//
// A step is [name, number, tree, drawn, told]. The steps every case has: act, by so many seconds, with Time.delta 1.5, after
// what was posted to the application; draw; click, hover and leave, of the element with that number, counted as the tree
// is written. The rest are the case's own. In a case of a whole scene, a tree that an earlier step had is that step's
// number, from 0.
package rodustry;

import arc.*;
import arc.assets.*;
import arc.files.*;
import arc.func.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.math.*;
import arc.mock.*;
import arc.scene.*;
import arc.scene.event.*;
import arc.scene.style.*;
import arc.scene.ui.*;
import arc.scene.ui.layout.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.type.*;
import mindustry.ui.*;
import mindustry.world.blocks.storage.CoreBlock.*;
import mindustry.world.modules.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.lang.reflect.*;
import java.nio.charset.*;
import java.util.*;

import static rodustry.VectorsUiStyles.*;

public class VectorsUiScreens{
    static StringJoiner drawn = new StringJoiner(";");

    /** A page's number, or the size of a texture that is none. */
    static String page(Texture texture){
        return texture instanceof Tex2 ? "" + ((Tex2)texture).page : texture.width + "x" + texture.height;
    }

    /** Writes a region whole, and of vertices, which NinePatch's and FontCache's own vectors have, where they are. */
    static class Recorder extends Batch{
        @Override protected void draw(Texture texture, float[] v, int offset, int count){
            float x1 = Float.MAX_VALUE, y1 = x1, x2 = -x1, y2 = -x1;
            for(int i = offset; i < offset + count; i += 6){
                x1 = Math.min(x1, v[i]);
                x2 = Math.max(x2, v[i]);
                y1 = Math.min(y1, v[i + 1]);
                y2 = Math.max(y2, v[i + 1]);
            }
            drawn.add("vertices " + page(texture) + " " + count + (count == 0 ? "" : " " + bits(x1, y1, x2, y2, v[offset + 2])));
        }
        @Override protected void draw(TextureRegion t, float x, float y, float originX, float originY, float width, float height, float rotation){
            drawn.add("region " + page(t.texture) + " " + bits(t.u, t.v, t.u2, t.v2) + " " + bits(x, y, originX, originY, width, height, rotation) + " " + bits(Draw.getColor().toFloatBits()));
        }
        @Override protected void flush(){}
    }

    /** A thing by its name, a region by its place, or null. */
    static String named(Object v) throws Exception{
        if(v == null) return "null";
        if(names.containsKey(v)) return str(names.get(v));
        if(v instanceof TextureRegionDrawable){
            Field tint = TextureRegionDrawable.class.getDeclaredField("tint");
            tint.setAccessible(true);
            TextureRegion t = ((TextureRegionDrawable)v).getRegion();
            return str("region " + page(t.texture) + " " + bits(t.u, t.v, t.u2, t.v2) + " " + value(tint.get(v)));
        }
        return str(value(v));
    }

    /** A style's name, or its fields. */
    static String style(Object style) throws Exception{
        if(style == null || names.containsKey(style)) return named(style);
        StringJoiner has = new StringJoiner(", ", "{", "}");
        for(Field f : fields(style.getClass())){
            f.setAccessible(true);
            has.add(str(f.getName()) + ": " + named(f.get(style)));
        }
        return has.toString();
    }

    static Element[] order = new Element[4096];
    static int count;

    static String tree(Element e) throws Exception{
        order[count++] = e;
        Class<?> type = e.getClass();
        while(type.isAnonymousClass()) type = type.getSuperclass();
        StringJoiner s = new StringJoiner(", ", "{", "}");
        s.add("\"class\": " + str(type.getSimpleName()));
        s.add("\"at\": " + str(bits(e.x, e.y, e.getWidth(), e.getHeight(), e.scaleX, e.scaleY)));
        s.add("\"color\": " + str(bits(e.color.r, e.color.g, e.color.b, e.color.a)));
        s.add("\"seen\": " + str(e.visible + " " + e.touchable));
        if(e.name != null) s.add("\"name\": " + str(e.name));
        if(e instanceof Label) s.add("\"text\": " + str(((Label)e).getText().toString())).add("\"style\": " + style(((Label)e).getStyle())).add("\"scale\": " + str(bits(((Label)e).getFontScaleX())));
        if(e instanceof Image) s.add("\"image\": " + named(((Image)e).getDrawable()));
        if(e instanceof Button) s.add("\"style\": " + style(((Button)e).getStyle())).add("\"button\": " + str(((Button)e).isChecked() + " " + ((Button)e).isDisabled() + " " + ((Button)e).isOver()));
        if(e instanceof Table) s.add("\"background\": " + named(((Table)e).getBackground()));
        if(e instanceof ScrollPane) s.add("\"style\": " + style(((ScrollPane)e).getStyle())).add("\"scroll\": " + str(bits(((ScrollPane)e).getScrollX(), ((ScrollPane)e).getScrollY(), ((ScrollPane)e).getMaxX(), ((ScrollPane)e).getMaxY())));
        if(e instanceof TextField) s.add("\"text\": " + str(((TextField)e).getText())).add("\"style\": " + style(((TextField)e).getStyle())).add("\"message\": " + (((TextField)e).getMessageText() == null ? "null" : str(((TextField)e).getMessageText())));
        if(e instanceof Slider) s.add("\"value\": " + str(bits(((Slider)e).getValue())));
        if(e instanceof Collapser) s.add("\"collapsed\": " + ((Collapser)e).isCollapsed());
        // what a tooltip shows isn't in the scene, so no step can name an element of it
        for(arc.scene.event.EventListener l : e.getListeners()) if(l instanceof Tooltip){
            Table shown = ((Tooltip)l).getContainer();
            shown.pack();
            shown.act(0f);
            int before = count;
            s.add("\"tooltip\": " + tree(shown));
            count = before;
        }
        if(e instanceof Group){
            StringJoiner kids = new StringJoiner(",\n", "[", "]");
            for(Element child : ((Group)e).getChildren()) kids.add(tree(child));
            s.add("\"children\": " + kids);
        }
        return s.toString();
    }

    /** A table's builder, and the steps of its own. */
    static class Case{
        final ObjectMap<String, Floatc> ops = new ObjectMap<>();
        final StringBuilder told = new StringBuilder();
        Cons<Table> build;
        Object[] steps;
        /** Whether the tree is the whole scene's, dialogs and all, and not the table's alone. */
        boolean whole;
        /** What puts back what the case set, or null. */
        Runnable after;
    }

    static void pointer(Element e, InputEvent.InputEventType type){
        InputEvent event = new InputEvent();
        event.type = type;
        event.pointer = -1;
        e.fire(event);
    }

    /** The headless application, which a case may put another before. Null for another recorder's, whose own is Core.app. */
    static Application app;

    /** What was posted to the application, which runs it before it updates. */
    static TaskQueue posted() throws Exception{
        Field queue = arc.backend.headless.HeadlessApplication.class.getDeclaredField("runnables");
        queue.setAccessible(true);
        return (TaskQueue)queue.get(app == null ? Core.app : app);
    }

    static String play(Case c) throws Exception{
        Core.scene = new Scene();
        Tex.loadStyles();
        Core.scene.resize(800, 600);
        Table root = new Table();
        root.setFillParent(true);
        Core.scene.add(root);
        c.build.get(root);
        Element top = c.whole ? Core.scene.root : root;
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        count = 0;
        tree(top);
        HashMap<String, Integer> before = new HashMap<>();
        for(int i = 0; i < c.steps.length; i += 2){
            String name = (String)c.steps[i];
            float n = ((Number)c.steps[i + 1]).floatValue();
            drawn = new StringJoiner(";");
            c.told.setLength(0);
            switch(name){
                case "act" -> { posted().run(); Core.scene.act(n); }
                case "draw" -> Core.scene.draw();
                case "click" -> order[(int)n].fireClick();
                case "hover" -> pointer(order[(int)n], InputEvent.InputEventType.enter);
                case "leave" -> pointer(order[(int)n], InputEvent.InputEventType.exit);
                default -> c.ops.getThrow(name, () -> new IllegalArgumentException(name)).get(n);
            }
            count = 0;
            // the scene's whole tree, but for a draw, which changes none of it
            String now = tree(top);
            if(name.equals("draw")){
                now = "null";
            }else if(c.whole){
                Integer step = before.putIfAbsent(now, i / 2);
                if(step != null) now = "" + step;
            }
            out.add("[" + str(name) + ", " + str(bits(n)) + ", " + now + ", " + str(drawn.toString()) + ", " + str(c.told.toString()) + "]");
        }
        if(c.after != null) c.after.run();
        return out.toString();
    }

    static Case bars(){
        Case c = new Case();
        float[] f = {0.5f, 0.25f, 0.75f};
        String[] name = {"abc"};
        Color color = new Color(0.25f, 0.5f, 1f, 1f);
        Bar[] bars = new Bar[4];
        c.build = root -> {
            bars[0] = new Bar("bar.key", Color.scarlet, () -> f[0]);
            bars[1] = new Bar(() -> name[0], () -> color, () -> f[1]).outline(new Color(0.1f, 0.2f, 0.3f, 1f), 3f);
            bars[2] = new Bar();
            bars[3] = new Bar("no key", Color.sky, () -> f[2]).blink(Color.white);
            for(Bar bar : bars) root.add(bar).size(200f, 18f).pad(4f).row();
        };
        c.ops.put("first", v -> f[0] = v);
        c.ops.put("second", v -> f[1] = v);
        c.ops.put("third", v -> f[2] = v);
        c.ops.put("nan", v -> f[(int)v] = Float.NaN);
        c.ops.put("infinite", v -> f[(int)v] = Float.POSITIVE_INFINITY);
        c.ops.put("name", v -> { name[0] = "bcab"; color.set(v, v, 0f, 1f); });
        c.ops.put("alpha", v -> bars[3].color.a = v);
        c.ops.put("flash", v -> bars[(int)v].flash());
        c.ops.put("snap", v -> bars[(int)v].snap());
        c.ops.put("reset", v -> bars[0].reset(v));
        c.ops.put("set", v -> bars[2].set(() -> name[0] + "x", () -> f[2], Color.lime));
        c.steps = new Object[]{
            "draw", 0, "act", 0.1, "draw", 0, "draw", 0, "first", 0.9, "draw", 0, "second", 0.01, "draw", 0, "draw", 0, "set", 0, "act", 0.1, "draw", 0, "draw", 0,
            "name", 0.5, "act", 0.1, "draw", 0, "flash", 3, "draw", 0, "alpha", 0.5, "draw", 0, "snap", 1, "draw", 0, "reset", 0.3, "draw", 0, "first", 5, "second", -3, "draw", 0, "snap", 0, "snap", 1, "draw", 0,
            "nan", 0, "nan", 1, "infinite", 2, "draw", 0, "snap", 0, "snap", 1, "snap", 3, "draw", 0, "draw", 0, "third", 0, "draw", 0, "third", 0.02, "snap", 3, "draw", 0, "snap", 2, "draw", 0};
        return c;
    }

    static Case items(){
        Case c = new Case();
        ItemsDisplay[] d = {null};
        c.build = root -> root.add(d[0] = new ItemsDisplay());
        c.ops.put("some", v -> {
            ItemSeq seq = new ItemSeq();
            int i = 0;
            for(Item item : Vars.content.items()) if(i++ % 3 == 0) seq.add(item, (int)(v * i * i * i));
            d[0].rebuild(seq);
        });
        c.ops.put("shine", v -> {
            ItemSeq seq = new ItemSeq();
            boolean[] shine = new boolean[Vars.content.items().size];
            for(Item item : Vars.content.items()){
                if(item.id < v) seq.add(item, 1 + item.id * 700);
                shine[item.id] = item.id % 2 == 1;
            }
            d[0].rebuild(seq, shine);
        });
        c.ops.put("none", v -> d[0].rebuild(null));
        c.steps = new Object[]{"act", 0.1, "draw", 0, "some", 40, "act", 0.1, "draw", 0, "click", 3, "act", 0.1, "act", 0.1, "draw", 0, "act", 0.5, "draw", 0, "some", 90000, "act", 0.1, "draw", 0,
            "click", 3, "act", 0.1, "act", 0.4, "draw", 0, "shine", 5, "act", 0.1, "act", 0.25, "draw", 0, "act", 1, "act", 0.1, "none", 0, "act", 0.1, "draw", 0};
        return c;
    }

    static Case core(){
        Case c = new Case();
        CoreItemsDisplay[] d = {null};
        CoreBuild build = (CoreBuild)Blocks.coreShard.newBuilding();
        build.team = Team.sharded;
        build.items = new ItemModule();
        Vars.state = new GameState();
        Vars.player = Player.create();
        Vars.player.team(Team.sharded);
        c.build = root -> root.add(d[0] = new CoreItemsDisplay());
        c.ops.put("core", v -> Vars.state.teams.registerCore(build));
        c.ops.put("gone", v -> Vars.state.teams.unregisterCore(build));
        c.ops.put("copper", v -> build.items.set(Items.copper, (int)v));
        c.ops.put("more", v -> { for(Item item : Vars.content.items()) if(item.id < v) build.items.set(item, 1 + item.id * 1700); });
        c.ops.put("reset", v -> d[0].resetUsed());
        c.steps = new Object[]{"act", 0.1, "draw", 0, "core", 0, "act", 0.1, "copper", 12, "act", 0.1, "act", 0.1, "draw", 0, "copper", 0, "act", 0.1, "more", 6, "act", 0.1, "act", 0.1, "act", 0.1, "act", 0.1, "act", 0.1, "act", 0.1, "act", 0.1, "draw", 0,
            "gone", 0, "act", 0.1, "reset", 0, "act", 0.1, "core", 0, "act", 0.1, "act", 0.1};
        return c;
    }

    static Case buttons(){
        Case c = new Case();
        boolean[] on = {true};
        c.build = root -> {
            root.defaults().pad(3f);
            root.add(new MobileButton(Icon.play, "abc bca cab abc", () -> c.told.append("mobile "))).size(90f, 100f);
            root.add(Elems.check("a", true, b -> c.told.append("a ").append(b).append(' ')));
            root.add(Elems.check("b", () -> on[0], b -> c.told.append("b ").append(b).append(' ')));
            root.row();
            root.add(Elems.check("c", (Boolp)null, b -> c.told.append("c ").append(b).append(' ')));
            root.add(Elems.check("bc", false, () -> on[0], b -> c.told.append("bc ").append(b).append(' ')));
            root.add(Elems.check("abc", true, null, b -> c.told.append("abc ").append(b).append(' ')));
        };
        c.ops.put("on", v -> on[0] = v > 0);
        c.steps = new Object[]{"act", 0.1, "draw", 0, "click", 1, "click", 4, "click", 7, "act", 0.1, "hover", 4, "hover", 7, "hover", 10, "act", 0.1, "draw", 0, "click", 4, "click", 10, "click", 13, "click", 16, "act", 0.1, "on", 0, "act", 0.1, "leave", 4, "act", 0.1, "draw", 0};
        return c;
    }

    interface Cases{
        void add(StringJoiner out) throws Exception;
    }

    @Test
    public void write() throws Exception{
        record("screens", ObjectMap.of("bar.key", "a bar", "globalitems", "bacab", "unit.billions", "b", "unit.millions", "m", "unit.thousands", "k", "link.wiki.title", "A wiki", "link.f-droid.description", "abc"), VectorsUiScreens::cases);
    }

    /**
     * Writes vectors/(file).json: what cases adds, each a "name: json", with the fonts and the regions that tests/screens.luau
     * needs. For a recorder of another class too, which needs this file and VectorsUiStyles.java beside it. bundle: the texts.
     */
    static void record(String file, ObjectMap<String, String> bundle, Cases cases) throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = java.nio.file.Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        Throwable[] error = {null};
        boolean[] done = {false};
        new arc.backend.headless.HeadlessApplication(new ApplicationCore(){
            @Override public void setup(){
                try{
                    Core.settings.setDataDirectory(new Fi(java.nio.file.Files.createTempDirectory("rodustry-screens").toFile()));
                    Vars.headless = true;
                    Vars.net = new mindustry.net.Net(null);
                    Vars.tree = new FileTree();
                    Vars.init();
                    Vars.world = new World();
                    Vars.content.createBaseContent();
                    java.nio.file.Files.write(dir.resolve(file + ".json"), json(bundle, cases).getBytes(StandardCharsets.UTF_8));
                }catch(Throwable e){
                    error[0] = e;
                }
                done[0] = true;
            }
        }, e -> error[0] = e);
        while(!done[0] && error[0] == null) Thread.sleep(10);
        if(error[0] != null) throw new RuntimeException(error[0]);
    }

    static String json(ObjectMap<String, String> bundle, Cases cases) throws Exception{
        app = Core.app;
        r = new java.util.Random(52);
        names.clear();
        Core.graphics = new MockGraphics(){
            @Override public int getWidth(){ return 800; }
            @Override public int getHeight(){ return 600; }
            @Override public int getBackBufferWidth(){ return 800; }
            @Override public int getBackBufferHeight(){ return 600; }
        };
        Core.input = new MockInput();
        Core.gl = Core.gl20 = new MockGL20();
        Core.batch = new Recorder();
        Core.camera = new Camera();
        Core.bundle = I18NBundle.createEmptyBundle();
        Core.bundle.setProperties(bundle);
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
            item.uiIcon = atlas.find("item-" + item.name);
            item.localizedName = item.name;
        }
        UI.billions = Core.bundle.get("unit.billions");
        UI.millions = Core.bundle.get("unit.millions");
        UI.thousands = Core.bundle.get("unit.thousands");

        StringJoiner out = new StringJoiner(",\n", "{\n", "\n}\n");
        cases.add(out);
        out.add("\"small\": " + str(small)).add("\"large\": " + str(large)).add("\"regions\": " + atlas.made);
        return out.toString();
    }

    static void cases(StringJoiner out) throws Exception{
        StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}");
        cases.add("\"bars\": " + play(bars()));
        cases.add("\"items\": " + play(items()));
        cases.add("\"core\": " + play(core()));
        cases.add("\"buttons\": " + play(buttons()));
        out.add("\"cases\": " + cases);

        StringJoiner links = new StringJoiner(",\n", "[\n", "\n]");
        for(Links.LinkEntry l : Links.getLinks()) links.add("[" + str(l.name) + ", " + str(l.title) + ", " + str(l.description) + ", " + str(l.link) + ", " + named(l.icon) + ", " + named(l.color) + "]");
        out.add("\"links\": " + links);

        StringJoiner amounts = new StringJoiner(",\n", "[\n", "\n]");
        for(long n : new long[]{0, 1, 9, 999, 1000, 1049, 1050, 1099, 9999, 10000, 10999, 99999, 999999, 1000000, 1949999, 1950000, 999999999, 1000000000L, 1250000000L, 987654321012L, 9007199254740991L}) for(long m : new long[]{n, -n}) amounts.add("[" + m + ", " + str(UI.formatAmount(m)) + "]");
        out.add("\"amounts\": " + amounts).add("\"ends\": [" + str(UI.formatAmount(Long.MAX_VALUE)) + ", " + str(UI.formatAmount(Long.MIN_VALUE)) + "]");
        StringJoiner times = new StringJoiner(",\n", "[\n", "\n]");
        for(float t : new float[]{0, 59, 60, 599.9f, 600, 3599, 3600, 3660, 36000, 215999, 216000, 219660, 1296000 * 10f, 1e9f, -300, -36000}) times.add("[" + str(bits(t)) + ", " + str(UI.formatTime(t)) + "]");
        out.add("\"times\": " + times);
    }
}
