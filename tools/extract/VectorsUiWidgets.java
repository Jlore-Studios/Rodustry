// Rodustry: original file (GPL-3.0).
// The ui lane's vectors for arc.scene.ui's widgets, and arc.scene.utils.Selection: scripts of random calls on them, touches
// and frames. Written to RODUSTRY_OUT/vectors/widgets.json for tests/core/arc/scene/Widgets.spec.luau, and the scripts about
// the widgets with text to RODUSTRY_OUT/vectors/widgets-text.json for tests/core/arc/scene/Text.spec.luau. Run it alone:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiWidgets.java
//
// RODUSTRY_SCRIPTS=<number> makes that many scripts, for a longer search than the committed file is.
//
// The file is {fields: each class's own fields, scripts}. A script is [product of the scale, drawables, styles, steps]: a
// drawable is [kind, its sizes], and a style [class, its fields' values in the class's order]. A step is [op, what it's
// called on, arguments, what it returned, the log, what changed]. An op is "method:kinds of its arguments", or "@" and a
// name for what the spec has by hand.
//
// A value is its kind and its bits, number or index: f a float, i an int, z a boolean, s a string, o an object of the
// script (in the order they were made), d a drawable, S a style, I an interpolation, v a Vec2, r a Rect, c a Circle, k a
// Color, "-" null, "[...]" a sequence and "?" anything else.
//
// The scripts about text have more: T a font, q floats, n ints, l whether a long isn't 0, g a glyph layout and h a char.
// Their file starts with the runs of chars that are letters or digits, and the font files. A script has its fonts second:
// [which file, flipped, markup, integer positions]. "!" returned is an error of upstream's own, which ends a script.
package rodustry;

import arc.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.input.*;
import arc.math.*;
import arc.math.geom.*;
import arc.mock.*;
import arc.scene.*;
import arc.scene.actions.*;
import arc.scene.event.*;
import arc.scene.style.*;
import arc.scene.ui.*;
import arc.scene.ui.CheckBox.*;
import arc.scene.ui.Dialog.*;
import arc.scene.ui.Label.*;
import arc.scene.ui.TextButton.*;
import arc.scene.ui.TextField.*;
import arc.scene.ui.layout.*;
import arc.scene.utils.*;
import arc.struct.*;
import arc.util.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

public class VectorsUiWidgets{
    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);

        Application app = Core.app;
        Graphics graphics = Core.graphics;
        Input input = Core.input;
        Scene before = Core.scene;
        Batch batch = Core.batch;
        TextureAtlas atlas = Core.atlas;
        GL20 gl = Core.gl, gl20 = Core.gl20;
        I18NBundle bundle = Core.bundle;
        Core.app = new App();
        Core.graphics = new Screen();
        Core.batch = new Blank();
        Core.gl = Core.gl20 = new MockGL20();
        // its thread would run a script's tasks at any time: "@timer" does instead
        arc.util.Timer.instance().stop();
        try{
            String scripts = scripts();
            StringJoiner fields = new StringJoiner(",\n", "{\n", "\n}");
            for(Map.Entry<String, String> e : schema.entrySet()) fields.add(str(e.getKey()) + ": " + e.getValue());
            java.nio.file.Files.write(dir.resolve("widgets.json"), ("{\"fields\": " + fields + ",\n\"scripts\": " + scripts + "}\n").getBytes(StandardCharsets.UTF_8));

            texts = true;
            schema.clear();
            fieldsOf.clear();
            textCalls();
            styled = textStyled;
            scripts = textScripts();
            fields = new StringJoiner(",\n", "{\n", "\n}");
            for(Map.Entry<String, String> e : schema.entrySet()) fields.add(str(e.getKey()) + ": " + e.getValue());
            StringJoiner files = new StringJoiner(",\n", "[\n", "\n]");
            for(String file : fontFiles) files.add(str(file));
            java.nio.file.Files.write(dir.resolve("widgets-text.json"), ("{\"letters\": " + letters() + ",\n\"fonts\": " + files + ",\n\"fields\": " + fields + ",\n\"scripts\": " + scripts + "}\n").getBytes(StandardCharsets.UTF_8));
        }finally{
            arc.util.Timer.instance().start();
            Scl.setProduct(1f);
            Core.bundle = bundle;
            Core.app = app;
            Core.graphics = graphics;
            Core.input = input;
            Core.scene = before;
            Core.batch = batch;
            Core.atlas = atlas;
            Core.gl = gl;
            Core.gl20 = gl20;
        }
    }

    // The host

    static StringJoiner log = new StringJoiner(";");

    static class App extends MockApplication{
        ApplicationType type = ApplicationType.desktop;
        String clipboard;
        @Override public ApplicationType getType(){ return type; }
        @Override public String getClipboardText(){ return clipboard; }
        @Override public void setClipboardText(String text){
            log.add("clip " + text);
            clipboard = text;
        }
    }

    static class Screen extends MockGraphics{
        @Override public int getWidth(){ return 800; }
        @Override public int getHeight(){ return 600; }
        @Override public int getBackBufferWidth(){ return 800; }
        @Override public int getBackBufferHeight(){ return 600; }
        boolean continuous;
        @Override public boolean isContinuousRendering(){ return continuous; }
        @Override public float getDeltaTime(){ return 0.25f; }
        @Override public void requestRendering(){ log.add("render"); }
        @Override public void setSystemCursor(Cursor.SystemCursor cursor){ log.add("cursor " + cursor); }
    }

    static class Pointer extends MockInput{
        long time = 1000000000L;
        boolean held;
        boolean[] touched = new boolean[20];
        int x, y;
        @Override public int mouseX(){ return x; }
        @Override public int mouseY(){ return y; }
        @Override public boolean isTouched(){ return touched[0]; }
        @Override public boolean isTouched(int pointer){ return touched[pointer]; }
        @Override public long getCurrentEventTime(){ return time; }
        List<KeyCode> keys = List.of();
        TextInput asked;
        @Override public boolean keyDown(KeyCode key){ return texts ? keys.contains(key) : held; }
        @Override public void setOnscreenKeyboardVisible(boolean visible){ log.add("keyboard " + visible); }
        @Override public void getTextInput(TextInput input){
            asked = input;
            log.add("input " + input.multiline + " " + input.maxLength + " " + input.text);
        }
    }

    static class Blank extends Batch{
        @Override protected void draw(Texture texture, float[] vertices, int offset, int count){ 
            if(!texts){
                log.add("vertices " + count);
                return;
            }
            int hash = 1;
            for(int i = offset; i < offset + count; i++) hash = 31 * hash + Float.floatToIntBits(vertices[i]);
            log.add("vertices " + ((Tex)texture).width + " " + count + " " + hash);
        }
        @Override protected void draw(TextureRegion region, float x, float y, float originX, float originY, float width, float height, float rotation){
            log.add("region " + bits(x, y, originX, originY, width, height, rotation));
        }
        @Override protected void flush(){}
    }

    static final class Tex extends Texture{
        Tex(int width, int height){
            this.width = width;
            this.height = height;
        }
        @Override public boolean isDisposed(){ return false; }
    }

    // What is written

    static String str(String s){
        StringBuilder b = new StringBuilder("\"");
        for(char ch : s.toCharArray()){
            if(ch == '"' || ch == '\\') b.append('\\').append(ch);
            else if(ch < 0x20 || ch > 0x7e) b.append(String.format("\\u%04x", (int)ch));
            else b.append(ch);
        }
        return b.append('"').toString();
    }

    static String bits(float... values){
        StringJoiner s = new StringJoiner(" ");
        for(float f : values) s.add(Integer.toUnsignedString(Float.floatToIntBits(f)));
        return s.toString();
    }

    static final Seq<Object> objects = new Seq<>();
    static final Seq<Drawable> drawables = new Seq<>();
    static final Seq<Object> styles = new Seq<>();
    static final Interp[] interps = {Interp.linear, Interp.fade, Interp.pow2, Interp.pow3In, Interp.smooth, Interp.exp5Out};

    static String value(Object v){
        if(v == null) return "-";
        if(v instanceof Float) return "f" + bits((Float)v);
        if(v instanceof Integer) return "i" + v;
        if(v instanceof Boolean) return "z" + v;
        if(v instanceof CharSequence) return "s" + v;
        if(v instanceof Character) return "i" + (int)(Character)v;
        if(v instanceof Long) return "l" + ((Long)v != 0);
        if(v instanceof Font) return "T" + fonts.indexOf((Font)v, true);
        if(v instanceof FloatSeq) return "q" + bits(((FloatSeq)v).toArray());
        if(v instanceof IntSeq) return "n" + ((IntSeq)v).toString(" ");
        if(v instanceof GlyphLayout) return glyphs((GlyphLayout)v);
        int i = objects.indexOf(v, true);
        if(i != -1) return "o" + i;
        if(v instanceof Drawable) return (i = drawables.indexOf((Drawable)v, true)) == -1 ? "?" : "d" + i;
        if((i = styles.indexOf(v, true)) != -1) return "S" + i;
        if(v instanceof Interp) return (i = Structs.indexOf(interps, (Interp)v)) == -1 ? "?" : "I" + i;
        if(v instanceof Vec2) return "v" + bits(((Vec2)v).x, ((Vec2)v).y);
        if(v instanceof Rect) return "r" + bits(((Rect)v).x, ((Rect)v).y, ((Rect)v).width, ((Rect)v).height);
        if(v instanceof Circle) return "c" + bits(((Circle)v).x, ((Circle)v).y, ((Circle)v).radius);
        if(v instanceof Color) return "k" + bits(((Color)v).r, ((Color)v).g, ((Color)v).b, ((Color)v).a);
        if(v instanceof Seq || v instanceof OrderedSet){
            StringJoiner s = new StringJoiner(" ", "[", "]");
            for(Object o : (Iterable<?>)v) s.add(value(o));
            return s.toString();
        }
        return "?";
    }

    static String glyphs(GlyphLayout layout){
        StringJoiner s = new StringJoiner(" ");
        s.add("g" + bits(layout.width, layout.height));
        for(GlyphLayout.GlyphRun run : layout.runs){
            int hash = 1;
            for(Font.Glyph glyph : run.glyphs) hash = 31 * hash + glyph.id;
            for(int i = 0; i < run.xAdvances.size; i++) hash = 31 * hash + Float.floatToIntBits(run.xAdvances.get(i));
            s.add(bits(run.x, run.y, run.width, run.color.toFloatBits())).add(hash + "");
        }
        return s.toString();
    }

    static final Map<String, String> schema = new LinkedHashMap<>();
    static final Map<Class<?>, List<Field>> fieldsOf = new HashMap<>();
    static final Seq<Map<String, String>> states = new Seq<>();

    static Field field(Class<?> type, String name){
        try{
            Field f = type.getDeclaredField(name);
            f.setAccessible(true);
            return f;
        }catch(Exception e){
            throw new RuntimeException(e);
        }
    }

    /** A widget's class, where a script's object may be of an anonymous one. */
    static Class<?> classOf(Object o){
        Class<?> c = o.getClass();
        while(c.isAnonymousClass() || c == Leaf.class) c = c.getSuperclass();
        return c;
    }

    static List<Field> fields(Class<?> type){
        return fieldsOf.computeIfAbsent(type, t -> {
            List<Field> all = new ArrayList<>();
            if(Element.class.isAssignableFrom(t)) for(String name : new String[]{"x", "y", "width", "height", "parent", "visible", "needsLayout", "color"}) all.add(field(name.equals("needsLayout") && WidgetGroup.class.isAssignableFrom(t) ? WidgetGroup.class : Element.class, name));
            if(Table.class.isAssignableFrom(t)) for(String name : new String[]{"marginTop", "marginLeft", "marginBot", "marginRight", "background"}) all.add(field(Table.class, name));
            for(Class<?> c = t; c != null; c = c.getSuperclass()){
                if(!c.getPackageName().equals("arc.scene.ui") && c != Selection.class) continue;
                for(Field f : c.getDeclaredFields()){
                    if(Modifier.isStatic(f.getModifiers()) || f.isSynthetic()) continue;
                    // the same as a TextButton's
                    if(c == CheckBox.class && f.getName().equals("style")) continue;
                    f.setAccessible(true);
                    all.add(f);
                }
            }
            StringJoiner names = new StringJoiner(", ", "[", "]");
            for(Field f : all) names.add("[" + str(nameOf(f)) + ", " + str(f.getType() == float.class ? "f" : f.getType() == int.class || f.getType() == char.class ? "i" : f.getType() == long.class ? "l" : "o") + "]");
            schema.put(t.getSimpleName(), names.toString());
            return all;
        });
    }

    /** What a field is called: a TextButton has two of one name. */
    static String nameOf(Field f){
        return f.getDeclaringClass() == TextButton.class && f.getName().equals("style") ? "textStyle" : f.getName();
    }

    static String changed() throws Exception{
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(int i = 0; i < objects.size; i++){
            Object o = objects.get(i);
            boolean first = i == states.size;
            if(first) states.add(new HashMap<>());
            Class<?> type = classOf(o);
            StringBuilder s = new StringBuilder("o" + i + (first ? " " + type.getSimpleName() : ""));
            int length = s.length();
            for(Field f : fields(type)){
                String v = value(f.get(o));
                if(!v.equals(states.get(i).put(nameOf(f), v))) s.append(first ? " " : " " + nameOf(f) + " ").append(v);
            }
            if(first || s.length() > length) out.add(str(s.toString()));
        }
        return out.toString();
    }

    // What a script is made of

    static java.util.Random r;
    static Scene scene;
    static Group root;
    static final boolean[] flags = new boolean[4];
    static final float[] a = new float[4];
    static int k, m, style;
    static final Drawable[] given = new Drawable[3];

    static class Leaf extends Element{
        final float w, h;
        final int id = objects.size;
        Leaf(float w, float h){
            this.w = w;
            this.h = h;
            name = "leaf";
            objects.add(this);
        }
        @Override public float getPrefWidth(){ return w; }
        @Override public float getPrefHeight(){ return h; }
        @Override public void draw(){ log.add("leaf " + id + " " + bits(x, y, parentAlpha) + " " + trans()); }
    }

    static Leaf leaf(int by){
        return new Leaf(a[0] * by, a[1] * by);
    }

    static String trans(){
        float[] v = Draw.trans().val;
        return bits(v[0], v[1], v[3], v[4], v[6], v[7]);
    }

    static void drew(BaseDrawable d, float... numbers){
        Color c = Draw.getColor();
        log.add("d" + drawables.indexOf(d, true) + " " + bits(numbers) + " " + bits(c.r, c.g, c.b, c.a) + " " + trans());
    }

    static class Back extends BaseDrawable{
        @Override public void draw(float x, float y, float width, float height){ drew(this, x, y, width, height); }
    }

    static class Turning extends Back implements TransformDrawable{
        @Override public void draw(float x, float y, float originX, float originY, float width, float height, float scaleX, float scaleY, float rotation){
            drew(this, x, y, originX, originY, width, height, scaleX, scaleY, rotation);
        }
    }

    static String drawable(int kind){
        float[] s = {r.nextInt(3) * 2.5f, r.nextFloat() * 6, r.nextInt(3) * 1.75f, r.nextFloat() * 6, 4 + r.nextFloat() * 30, 4 + r.nextFloat() * 30};
        BaseDrawable d = kind == 0 ? new Back() : kind == 1 ? new Turning() : new TextureRegionDrawable(new TextureRegion(new Tex(64, 48), 2, 3, 30, 20));
        d.setLeftWidth(s[0]);
        d.setRightWidth(s[1]);
        d.setTopHeight(s[2]);
        d.setBottomHeight(s[3]);
        d.setMinWidth(s[4]);
        d.setMinHeight(s[5]);
        drawables.add(d);
        return "[" + kind + ", " + str(bits(s)) + "]";
    }

    static Class<?>[] styled = {Button.ButtonStyle.class, ImageButton.ImageButtonStyle.class, ProgressBar.ProgressBarStyle.class, Slider.SliderStyle.class, ScrollPane.ScrollPaneStyle.class, Touchpad.TouchpadStyle.class, TreeElement.TreeStyle.class};
    static final int variants = 3;

    static List<Field> styleFields(Class<?> type){
        List<Field> all = new ArrayList<>();
        for(Class<?> c = type; c != Object.class; c = c.getSuperclass()) for(Field f : c.getDeclaredFields()) if(!Modifier.isStatic(f.getModifiers()) && (f.getType() == Drawable.class || f.getType() == Color.class || f.getType() == float.class || f.getType() == Font.class)) all.add(f);
        return all;
    }

    /** Whether the script is about a pane's bars: one large leaf in a pane, and touches on its edges. */
    static boolean panes;

    static String style(Class<?> type) throws Exception{
        Object s = type.getDeclaredConstructor().newInstance();
        StringJoiner values = new StringJoiner(",");
        for(Field f : styleFields(type)){
            if(f.getType() == float.class) f.setFloat(s, r.nextInt(3) == 0 ? r.nextFloat() * 4 - 2 : 0);
            else if(f.getType() == Font.class) f.set(s, f.getName().equals("messageFont") && r.nextBoolean() ? null : fonts.random(rand));
            else if(type == DialogStyle.class && f.getType() == Color.class || type == TextFieldStyle.class && f.getName().equals("fontColor")) f.set(s, new Color(r.nextFloat(), r.nextFloat(), 0.5f, 1f));
            else if(type == LabelStyle.class && f.getType() == Drawable.class) f.set(s, r.nextBoolean() ? null : drawables.random(rand));
            else if(f.getType() == Color.class) f.set(s, r.nextInt(2) == 0 ? null : new Color(r.nextFloat(), r.nextFloat(), 0.5f, r.nextInt(2)));
            else if(List.of("background", "plus", "minus").contains(f.getName()) || texts && (f.getName().equals("up") || f.getName().equals("cursor") || f.getName().equals("selection")) || panes && f.getName().contains("croll") || r.nextInt(4) != 0) f.set(s, drawables.random(rand));
            values.add(value(f.get(s)));
        }
        styles.add(s);
        // without any background a field takes other paths
        if(type == TextFieldStyle.class && styles.size % variants == 2){
            TextFieldStyle field = (TextFieldStyle)s;
            field.background = field.focusedBackground = field.disabledBackground = field.invalidBackground = null;
            values = new StringJoiner(",");
            for(Field f : styleFields(type)) values.add(value(f.get(s)));
        }
        return "[" + str(type.getSimpleName()) + ", " + str(values.toString()) + "]";
    }

    /** Seq.random's, seeded with the script. */
    static Rand rand;

    /** The step's style of a class. */
    @SuppressWarnings("unchecked")
    static <T> T styleOf(Class<T> type){
        for(int i = 0; i < styled.length; i++) if(styled[i] == type) return (T)styles.get(i * variants + style);
        throw new IllegalArgumentException(type + "");
    }

    /** Makes an object one of the script's, and what it holds. */
    static <T> T made(T o){
        if(objects.contains(o, true)) return o;
        objects.add(o);
        if(o instanceof Group) for(Element child : ((Group)o).getChildren()) made(child);
        if(o instanceof TreeElement) made(((TreeElement)o).getSelection());
        if(o instanceof Tooltip) made(((Tooltip)o).container);
        if(o instanceof Button || o instanceof ProgressBar || o instanceof TreeElement){
            int id = objects.indexOf(o, true);
            ((Element)o).addListener(new ChangeListener(){
                @Override public void changed(ChangeEvent event, Element actor){
                    log.add("changed " + id + " " + value(actor));
                    if(!flags[id % 4]) event.cancel();
                }
            });
        }
        if(o instanceof TextField){
            int id = objects.indexOf(o, true);
            // the clock's part: the cursor blinks each time it's drawn, or never
            ((TextField)o).setBlinkTime(id % 2 == 0 ? -1f : 1000000000000f);
            ((TextField)o).changed(() -> log.add("typed " + id + " " + ((TextField)o).getText()));
            ((TextField)o).addListener(new ChangeListener(){
                @Override public void changed(ChangeEvent event, Element actor){
                    if(!flags[id % 4]) event.cancel();
                }
            });
        }
        return o;
    }

    static void place(Element e){
        made(e);
        int i = objects.indexOf(e, true);
        root.addChild(e);
        // upstream searches forever for the line of an area that shows none
        if(e instanceof TextArea){
            e.setBounds(i % 5 * 160 + 5, i / 5 % 4 * 150 + 5, 50 + a[2], 65 + a[3]);
            return;
        }
        e.setBounds(i % 5 * 160 + 5, i / 5 % 4 * 150 + 5, 30 + a[2], 25 + a[3]);
        if(m % 4 != 0) e.validate();
    }

    static String cell(Cell<?> c){
        made(c.get());
        return value(c.get());
    }

    static TreeElement.TreeElementNode node(){
        TreeElement.TreeElementNode n = made(new TreeElement.TreeElementNode(leaf(1)));
        n.setObject("n" + objects.size);
        if(m % 3 == 0) n.setIcon(given[1]);
        if(m % 4 == 1){
            Leaf one = leaf(1), two = leaf(1);
            n.children(add -> {
                log.add("asked");
                add.get(made(new TreeElement.TreeElementNode(one)));
                add.get(made(new TreeElement.TreeElementNode(two)));
            });
        }
        return n;
    }

    static final Scaling[] scalings = Scaling.values();
    static final int[] aligns = {Align.center, Align.left, Align.right, Align.top, Align.bottom, Align.topLeft, Align.topRight, Align.bottomLeft, Align.bottomRight};

    static Tooltip.Tooltips tooltips(){
        return Tooltip.Tooltips.getInstance();
    }


    static final int makers = 14;
    static final int factories = 19;

    @SuppressWarnings("unchecked")
    static String by(String op, Object on) throws Exception{
        Drawable d = given[0], e = given[1], f = given[2];
        TextureRegion region = new TextureRegion(new Tex(100, 80), 5, 6, 40, 30);
        // the step's flag, for the functions that run later
        int flag = m % 4;
        if(texts){
            String done = byText(op, on);
            if(done != null) return done;
        }
        switch(op){
            case "@make":{
                Element made;
                switch(k){
                    case 0: made = m == 0 ? new Image() : m == 1 ? new Image(d, new Color(0.5f, 0.25f, 1f, 0.5f)) : m == 2 ? new Image(region) : m == 3 ? new Image(new Tex(37, 41)) : m == 4 ? new Image(new NinePatch(region, 3, 4, 5, 6)) : m == 5 ? new Image((Drawable)null) : new Image(d); break;
                    case 1: made = m < 4 ? new Image(d, scalings[m * 2 % scalings.length]) : new Image(d, scalings[m % scalings.length], aligns[(int)a[0] % 9]); break;
                    case 2: made = new ColorImage(new Color(0.25f, 1f, 0.5f, 0.75f)); break;
                    case 3: made = m == 0 ? new Button() : m == 1 ? new Button(d) : m == 2 ? new Button(d, e) : m == 3 ? new Button(d, e, f) : new Button(styleOf(Button.ButtonStyle.class)); break;
                    case 4: made = m == 0 ? new ImageButton() : m == 1 ? new ImageButton(d, styleOf(ImageButton.ImageButtonStyle.class)) : m == 2 ? new ImageButton(region) : m == 3 ? new ImageButton(region, styleOf(ImageButton.ImageButtonStyle.class)) : m == 4 ? new ImageButton(d) : m == 5 ? new ImageButton(d, e) : m == 6 ? new ImageButton(d, e, f) : new ImageButton(styleOf(ImageButton.ImageButtonStyle.class)); break;
                    case 5: made = new ProgressBar(m - 3, m - 4 + a[0] / 10, m < 3 ? 1 : a[1] / 100, m % 2 == 0, styleOf(ProgressBar.ProgressBarStyle.class)); break;
                    case 6: case 7: case 8: made = m < 3 ? new Slider(m - 3, m + a[0] / 5, 1 + m / 2f, m == 1) : new Slider(-10, a[0], a[1] / 40, m % 2 == 0, styleOf(Slider.SliderStyle.class)); break;
                    case 9: case 10: case 11:{
                        Element inside = m == 0 ? null : m == 1 ? new Slider(0, 10, 1, false) : m == 2 ? new Table(t -> { t.add(leaf(3)); t.row(); t.add(leaf(2)); }) : leaf(m < 6 ? 5 : 2);
                        if(inside instanceof Table || inside instanceof Slider) made(inside);
                        made = m % 2 == 0 ? new ScrollPane(inside) : new ScrollPane(inside, styleOf(ScrollPane.ScrollPaneStyle.class));
                        break;
                    }
                    case 12: made = m < 4 ? new Touchpad(a[0] / 10, styleOf(Touchpad.TouchpadStyle.class)) : new Touchpad(a[0] / 10); break;
                    default:
                        made = m < 4 ? new TreeElement() : new TreeElement(styleOf(TreeElement.TreeStyle.class));
                        place(made);
                        ((TreeElement)made).add(node());
                        ((TreeElement)made).add(node());
                        return value(made);
                }
                place(made);
                return value(made);
            }
            case "@into":{
                Table t = (Table)on;
                Runnable run = () -> log.add("run");
                arc.func.Floatc moved = v -> log.add("moved " + bits(v));
                arc.func.Cons<Table> fill = inner -> { made(inner); inner.add(leaf(2)); inner.row(); inner.add(leaf(3)); };
                if(m % 3 == 0) t.row();
                Cell<?> c;
                switch(k){
                    case 0: c = t.pane(fill); break;
                    case 1: c = t.pane(styleOf(ScrollPane.ScrollPaneStyle.class), fill); break;
                    case 2: c = t.pane(leaf(3)); break;
                    case 3: c = t.pane(styleOf(ScrollPane.ScrollPaneStyle.class), leaf(3)); break;
                    case 4: c = t.image(); break;
                    case 5: c = t.image(d); break;
                    case 6: c = t.image(d, new Color(1f, 0f, 0.5f, 0.25f)); break;
                    case 7: c = t.image(region); break;
                    case 8:
                        c = t.image(() -> { log.add("prov"); return region; });
                        c.get().name = "prov";
                        break;
                    case 9: c = t.imageDraw(() -> flags[flag] ? d : e); break;
                    case 10: c = t.button(b -> b.add(leaf(1)), run); break;
                    case 11: c = t.button(b -> b.add(leaf(1)), styleOf(Button.ButtonStyle.class), run); break;
                    case 12: c = t.button(d, m == 0 ? null : run); break;
                    case 13: c = t.button(d, a[0] / 3, run); break;
                    case 14: c = t.button(d, styleOf(ImageButton.ImageButtonStyle.class), a[0] / 3, run); break;
                    case 15: c = t.button(d, styleOf(ImageButton.ImageButtonStyle.class), run); break;
                    case 16: c = t.slider(0, 10, 0.5f, m == 0 ? null : moved); break;
                    case 17: c = t.slider(-5, a[0], 1, 3, m == 0 ? null : moved); break;
                    default: c = t.slider(0, 100, 5, 20, m < 4, m == 0 ? null : moved);
                }
                return cell(c);
            }
            case "@cell":{
                Element of = (Element)on;
                Cell<Element> c = ((Table)of.parent).getCell(of);
                Cell<?> same;
                switch(k){
                    case 0: same = c.disabled(x -> { log.add("disabled " + value(x)); return !flags[flag]; }); break;
                    case 1: same = c.disabled(m < 4); break;
                    case 2: same = c.scrollX(m < 4); break;
                    case 3: same = c.scrollY(m < 4); break;
                    case 4: same = c.scaling(scalings[m % scalings.length]); break;
                    case 5: same = c.group((ButtonGroup<Button>)objects.get(1 + m % 2)); break;
                    case 6: same = c.checked(m < 4); break;
                    case 7: same = c.checked(x -> flags[flag]); break;
                    case 8: same = c.style(m == 0 ? null : of instanceof ImageButton ? null : of instanceof Button ? styleOf(Button.ButtonStyle.class) : of instanceof ScrollPane ? styleOf(ScrollPane.ScrollPaneStyle.class) : styleOf(Slider.SliderStyle.class)); break;
                    case 9: same = c.tooltip(t -> { made(t); t.add(leaf(1)); }); break;
                    case 10: same = c.tooltip(m < 4, t -> { made(t); t.add(leaf(1)); }); break;
                    default: same = c.size(a[0], a[1]);
                }
                return (same == c) + "";
            }
            case "@tooltip":{
                Tooltip tip = m < 3 ? new Tooltip(t -> t.add(leaf(1)), () -> log.add("showing")) : new Tooltip(t -> t.add(leaf(m == 7 ? 6 : 1)));
                tip.allowMobile = k % 2 == 0;
                tip.setInstant(k % 3 != 0);
                tip.setAlways(m % 2 == 0);
                made(tip);
                ((Element)on).addListener(tip);
                return value(tip) + " " + (tip.getManager() == tooltips()) + " " + value(tip.getContainer());
            }
            case "@pane":{
                ScrollPane pane = new ScrollPane(leaf(8), styleOf(ScrollPane.ScrollPaneStyle.class));
                pane.setFadeScrollBars(k % 2 == 0);
                pane.setScrollbarsOnTop(k / 2 % 2 == 0);
                pane.setScrollBarPositions(m / 4 == 0, k / 4 == 0);
                pane.setFlickScroll(m % 2 == 0);
                pane.setSmoothScrolling(m / 2 % 2 == 0);
                pane.setVariableSizeKnobs(a[2] < 55);
                pane.setCancelTouchFocus(a[3] < 55);
                root.addChild(made(pane));
                pane.setBounds(100, 100, 200, 180);
                pane.validate();
                return value(pane);
            }
            case "@show": ((Tooltip)on).show((Element)root.getChildren().get(m % root.getChildren().size), a[0], a[1]); return "";
            case "@manager":{
                Tooltip.Tooltips t = tooltips();
                switch(k % 7){
                    case 0: t.enabled = m < 5; break;
                    case 1: t.animations = m < 4; break;
                    case 2: t.instant(); break;
                    case 3: t.offsetX = a[0] / 4; t.offsetY = -a[1] / 4; break;
                    case 4: t.edgeDistance = a[0] / 3; break;
                    default: t.initialTime = m < 4 ? 0f : 1000f;
                }
                return bits(field(Tooltip.Tooltips.class, "time").getFloat(t)) + " " + value(field(Tooltip.Tooltips.class, "showTooltip").get(t))
                    + " " + ((arc.util.Timer.Task)field(Tooltip.Tooltips.class, "showTask").get(t)).isScheduled() + " " + ((arc.util.Timer.Task)field(Tooltip.Tooltips.class, "resetTask").get(t)).isScheduled();
            }
            case "@addNode": ((TreeElement)on).add(node()); return "";
            case "@insertNode": ((TreeElement)on).insert(0, node()); return "";
            case "@addTo": return value(((TreeElement.TreeElementNode)on).add(node()));
            case "@addAllTo": return value(((TreeElement.TreeElementNode)on).addAll(Seq.with(node(), node())));
            case "@findExpanded":{
                Seq<Object> all = new Seq<>();
                if(on instanceof TreeElement) ((TreeElement)on).findExpandedObjects(all);
                else ((TreeElement.TreeElementNode)on).findExpandedObjects(all);
                if(on instanceof TreeElement){
                    ((TreeElement)on).collapseAll();
                    ((TreeElement)on).restoreExpandedObjects(all);
                }
                return value(all);
            }
            case "@groupAll":{
                ButtonGroup<Button> g = (ButtonGroup<Button>)on;
                Button x = made(new Button(d)), y = made(new Button(e));
                if(k % 3 == 0){
                    g.add(x, y);
                    if(m < 3) g.remove(x, y);
                    return value(g.getButtons());
                }
                ButtonGroup<Button> other = made(new ButtonGroup<>(x, y));
                other.clear();
                return value(other.getButtons());
            }
            case "@styleCopy":{
                StringJoiner s = new StringJoiner(" ");
                Object from = styles.get(k), to = null;
                for(Constructor<?> c : from.getClass().getConstructors()) if(c.getParameterCount() == 1 && c.getParameterTypes()[0] == from.getClass()) to = c.newInstance(from);
                if(to == null) return "none";
                for(Field g : styleFields(from.getClass())) s.add(value(g.get(to)));
                return s.toString();
            }
            case "@selectionList":{
                Selection<Object> s = (Selection<Object>)on;
                Seq<Object> items = Seq.with(("a" + m % 3).intern(), "b", ("a" + k % 3).intern());
                // a tree's is of its nodes
                Seq<Object> nodes = objects.select(o -> o instanceof TreeElement.TreeElementNode);
                if(on != objects.get(3)) items = Seq.with(nodes.get(m % nodes.size), nodes.get(k % nodes.size), nodes.get((m + k) % nodes.size));
                if(k % 3 == 0) s.setAll(items);
                else if(k % 3 == 1) s.addAll(items);
                else s.removeAll(items);
                return value(s.toArray()) + " " + value(s.toArray(Seq.with("x")));
            }
            case "@flag": flags[m % 4] = !flags[m % 4]; return "";
            case "@held": pointer().held = !pointer().held; return "";
            case "@mobile": ((App)Core.app).type = m < 3 ? Application.ApplicationType.android : Application.ApplicationType.desktop; return "";
            case "@act": scene.act(k == 0 ? 0f : a[0] / 400); return "";
            case "@draw": scene.draw(); return "";
            case "@timer":{
                Method update = arc.util.Timer.class.getDeclaredMethod("update", long.class, long.class);
                update.setAccessible(true);
                update.invoke(arc.util.Timer.instance(), Long.MAX_VALUE / 4, 0L);
                return arc.util.Timer.instance().isEmpty() + "";
            }
            case "@touchDown": pointer().touched[m] = true; point(); return scene.touchDown(sx, sy, m, k == 0 ? KeyCode.mouseRight : KeyCode.mouseLeft) + "";
            case "@touchDragged": point(); return scene.touchDragged(sx, sy, m) + "";
            case "@touchUp": pointer().touched[m] = false; point(); return scene.touchUp(sx, sy, m, k == 0 ? KeyCode.mouseRight : KeyCode.mouseLeft) + "";
            case "@mouseMoved": point(); return scene.mouseMoved(sx, sy) + "";
            case "@scrolled": return scene.scrolled(k - 3, m - 3) + "";
            case "@scrollFocus": return scene.setScrollFocus((Element)on) + "";
            case "@removeElement": return ((Element)on).remove() + "";
        }
        throw new IllegalArgumentException(op);
    }

    static Pointer pointer(){ return (Pointer)Core.input; }
    static int sx, sy;
    static void point(){
        if(m == 0){
            pointer().x = sx;
            pointer().y = sy;
        }
        pointer().time += 16000000L;
    }

    // Calls on an object by name. A letter is a kind of argument: f a float, u one from 0 to 1.2, v a value of a bar's, t a
    // time, i an int, z a boolean, d a drawable, D one that isn't null, e an element, S a style, I an interpolation, N a
    // node, x an item of a selection, s a scaling, a an alignment, F floats, p a flag's function, B a button and U a scale.

    static final Map<Class<?>, String[]> calls = new LinkedHashMap<>();
    static{
        calls.put(Element.class, new String[]{"setSize:ff", "setScale:UU", "setRotation:f", "setOrigin:a", "setPosition:ff", "validate:", "pack:", "invalidate:", "getPrefWidth:", "getPrefHeight:", "getMinWidth:", "getMinHeight:", "toFront:", "hit:ffz"});
        calls.put(Image.class, new String[]{"toString:", "layout:", "setDrawable:d", "setDrawable:D", "setScaling:s", "setAlign:a", "setAlign:a", "getImageX:", "getImageY:", "getImageWidth:", "getImageHeight:", "getDrawable:", "getMinWidth:", "getPrefWidth:", "getPrefHeight:"});
        calls.put(Button.class, new String[]{"toString:", "toggle:", "toggle:", "isChecked:", "setChecked:z", "setChecked:zz", "isPressed:", "isOver:", "isDisabled:", "setDisabled:z", "setDisabled:p", "childrenPressed:", "setProgrammaticChangeEvents:z", "getStyle:", "getButtonGroup:", "getPrefWidth:", "getPrefHeight:", "getMinWidth:", "getMinHeight:"});
        calls.put(ImageButton.class, new String[]{"resizeImage:f", "getImage:", "updateImage:", "replaceImage:e", "setStyle:S"});
        calls.put(ProgressBar.class, new String[]{"toString:", "getValue:", "getVisualValue:", "getPercent:", "getVisualPercent:", "getKnobDrawable:", "getKnobPosition:", "setValue:v", "setValue:v", "setValue:vz", "clamp:v", "setRange:vv", "getMinValue:", "getMaxValue:", "getStepSize:", "setStepSize:f", "setAnimateDuration:t", "setAnimateDuration:t", "setAnimateInterpolation:I", "setVisualInterpolation:I", "setRound:z", "isDisabled:", "setDisabled:z", "isVertical:", "setStyle:S", "getStyle:"});
        calls.put(Slider.class, new String[]{"snap:v", "setSnapToValues:Ff", "isDragging:", "setVisualInterpolationInverse:I", "calculatePositionAndValue:ff"});
        calls.put(ScrollPane.class, new String[]{"toString:", "validate:", "validate:", "validate:", "cancelTouchFocus:", "cancel:", "clamp:", "getStyle:", "setStyle:S", "setClip:z", "layout:", "fling:tVV", "fling:tVV", "getPrefWidth:", "getPrefHeight:", "getWidget:", "scrollX:f", "scrollY:f", "getMouseWheelX:", "getMouseWheelY:",
            "setScrollXForce:f", "getScrollX:", "setScrollYForce:f", "getScrollY:", "updateVisualScroll:", "getVisualScrollX:", "getVisualScrollY:", "getVisualScrollPercentX:", "getVisualScrollPercentY:", "getScrollPercentX:", "setScrollPercentX:u", "getScrollPercentY:", "setScrollPercentY:u", "setFlickScroll:z", "setFlickScroll:z", "setFlickScrollTapSquareSize:f",
            "scrollTo:ffff", "scrollTo:ffff", "scrollTo:ffffzz", "getMaxX:", "getMaxY:", "getScrollBarHeight:", "getScrollBarWidth:", "getScrollWidth:", "getScrollHeight:", "isScrollX:", "setScrollX:f", "isScrollY:", "setScrollY:f", "setScrollingDisabled:zz", "setScrollingDisabledX:z", "setScrollingDisabledY:z", "isScrollingDisabledX:", "isScrollingDisabledY:",
            "isLeftEdge:", "isRightEdge:", "isTopEdge:", "isBottomEdge:", "isDragging:", "isPanning:", "isFlinging:", "getVelocityX:", "setVelocityX:V", "getVelocityY:", "setVelocityY:V", "setOverscroll:zz", "setupOverscroll:fff", "setForceScroll:zz", "isForceScrollX:", "isForceScrollY:", "setFlingTime:t", "setClamp:z", "setScrollBarPositions:zz", "setScrollBarPositions:zz", "setFadeScrollBars:z", "setFadeScrollBars:z", "setupFadeScrollBars:tt",
            "setSmoothScrolling:z", "setScrollbarsOnTop:z", "setScrollbarsOnTop:z", "getVariableSizeKnobs:", "setVariableSizeKnobs:z", "setCancelTouchFocus:z"});
        calls.put(Touchpad.class, new String[]{"toString:", "calculatePositionAndValue:ffz", "calculatePositionAndValue:ffz", "getStyle:", "setStyle:S", "isTouched:", "getResetOnTouchUp:", "setResetOnTouchUp:z", "setDeadzone:f", "getKnobX:", "getKnobY:", "getKnobPercentX:", "getKnobPercentY:", "getPrefWidth:", "getPrefHeight:"});
        calls.put(TreeElement.class, new String[]{"toString:", "clearChildren:", "remove:N", "getNodes:", "getNodeAt:f", "getNodeAt:f", "getStyle:", "setStyle:S", "getRootNodes:", "getOverNode:", "setOverNode:N", "getOverObject:", "setPadding:f", "getIndentSpacing:", "getYSpacing:", "setYSpacing:f", "setIconSpacing:ff", "findNode:x", "collapseAll:", "expandAll:", "expandAll:"});
        calls.put(TreeElement.TreeElementNode.class, new String[]{"hoverable:z", "hasChildren:", "remove:", "removeAll:", "getTree:", "isExpanded:", "setExpanded:z", "setExpanded:z", "setExpanded:z", "setExpanded:z", "getChildren:", "updateChildren:", "getParent:", "getObject:", "getIcon:", "setIcon:d", "getLevel:", "findNode:x", "collapseAll:", "expandAll:", "expandTo:", "isSelectable:", "setSelectable:z", "getHeight:"});
        calls.put(Selection.class, new String[]{"toString:", "choose:x", "choose:x", "choose:x", "choose:x", "hasItems:", "isEmpty:", "size:", "items:", "first:", "set:x", "add:x", "add:x", "remove:x", "clear:", "fireChangeEvent:", "contains:x", "getLastSelected:", "isDisabled:", "setDisabled:z", "getToggle:", "setToggle:z", "getMultiple:", "setMultiple:z", "setMultiple:z", "getRequired:", "setRequired:z", "setProgrammaticChangeEvents:z"});
        calls.put(ButtonGroup.class, new String[]{"add:B", "add:B", "add:B", "remove:B", "clear:", "uncheckAll:", "getChecked:", "getCheckedIndex:", "getAllChecked:", "getButtons:", "setMinCheckCount:i", "setMaxCheckCount:c", "setUncheckLast:z"});
        calls.put(Tooltip.class, new String[]{"hide:", "setInstant:z", "setAlways:z"});
    }

    static Object pick(arc.func.Boolf<Object> which){
        Seq<Object> all = objects.select(which);
        return all.isEmpty() ? null : all.get(r.nextInt(all.size));
    }

    static float number(){
        return r.nextInt(6) == 0 ? r.nextInt(5) * 10 : 1 + r.nextFloat() * 90;
    }

    static Object argument(char kind, Object on){
        switch(kind){
            case 'f': return number();
            case 'u': return r.nextFloat() * 1.4f - 0.2f;
            case 'U': return 0.5f + r.nextFloat();
            case 'v': return r.nextFloat() * 110 - 15;
            case 'V': return (r.nextFloat() - 0.5f) * 900;
            case 't': return r.nextInt(4) == 0 ? 0f : r.nextFloat() * 1.5f;
            case 'i': return r.nextInt(3);
            case 'c': return r.nextInt(4) - (r.nextInt(3) == 0 ? 1 : 0);
            case 'z': return r.nextBoolean();
            case 'd': return r.nextInt(4) == 0 ? null : drawables.random(rand);
            case 'D': return drawables.random(rand);
            case 'e': return leaf(1);
            case 'S':
                Class<?> of = on instanceof CheckBox ? CheckBoxStyle.class : on instanceof TextButton ? TextButtonStyle.class : on instanceof Label ? LabelStyle.class : on instanceof TextField ? TextFieldStyle.class : on instanceof Dialog ? DialogStyle.class : null;
                for(int i = 0; i < styled.length; i++){
                    if(of != null ? styled[i] == of : on instanceof ImageButton ? styled[i] == ImageButton.ImageButtonStyle.class : on instanceof Slider ? styled[i] == Slider.SliderStyle.class : on instanceof ProgressBar ? styled[i] == ProgressBar.ProgressBarStyle.class
                        : on instanceof ScrollPane ? styled[i] == ScrollPane.ScrollPaneStyle.class : on instanceof Touchpad ? styled[i] == Touchpad.TouchpadStyle.class : styled[i] == TreeElement.TreeStyle.class) return styles.get(i * variants + r.nextInt(variants));
                }
                throw new IllegalArgumentException();
            case 'I': return interps[r.nextInt(interps.length)];
            case 'N': return pick(o -> o instanceof TreeElement.TreeElementNode);
            case 'x':
                if(on instanceof TreeElement || on instanceof TreeElement.TreeElementNode) return r.nextInt(5) == 0 ? "none" : ((TreeElement.TreeElementNode)pick(o -> o instanceof TreeElement.TreeElementNode)).getObject();
                // the tree's selection is of its nodes
                for(Object o : objects) if(o instanceof TreeElement && ((TreeElement)o).getSelection() == on) return pick(n -> n instanceof TreeElement.TreeElementNode);
                return ("a" + r.nextInt(3)).intern();
            case 's': return scalings[r.nextInt(scalings.length)];
            case 'a': return aligns[r.nextInt(aligns.length)];
            case 'F': return r.nextInt(4) == 0 ? null : new float[]{number() / 5, number() / 3, number()};
            case 'p':{
                int flag = r.nextInt(5);
                return flag == 4 ? null : new Flag(flag);
            }
            case 'B': return pick(o -> o instanceof Button);
            case 'w': case 'W': return r.nextInt(14) == 0 ? null : someText();
            case 'Y': return someText();
            case 'y': return r.nextInt(3) == 0 ? null : r.nextBoolean() ? "..." : "~";
            case 'h': return "*\u0095a\u2022".charAt(r.nextInt(4));
            case 'j': return r.nextInt(14) - (r.nextInt(9) == 0 ? 2 : 0);
            case 'n': return r.nextInt(12);
            case 'R': return (float)r.nextInt(6);
            // always over, or never
            case 'b': return r.nextBoolean() ? -1f : 1000000000000f;
            case 'Z': return r.nextInt(5) == 0;
        }
        throw new IllegalArgumentException(kind + "");
    }

    static class Flag implements arc.func.Boolp{
        final int flag;
        Flag(int flag){ this.flag = flag; }
        @Override public boolean get(){ return !flags[flag]; }
    }

    static Class<?> typeOf(char kind){
        switch(kind){
            case 'f': case 'u': case 'U': case 'v': case 'V': case 't': return float.class;
            case 'i': case 'a': case 'c': return int.class;
            case 'z': case 'Z': return boolean.class;
            case 'd': case 'D': return Drawable.class;
            case 'I': return Interp.class;
            case 's': return Scaling.class;
            case 'F': return float[].class;
            case 'p': return arc.func.Boolp.class;
            case 'w': case 'y': return String.class;
            case 'W': case 'Y': return CharSequence.class;
            case 'h': return char.class;
            case 'j': case 'n': return int.class;
            case 'R': case 'b': return float.class;
            default: return null;
        }
    }

    static Method method(Class<?> type, String name, String kinds){
        for(Class<?> c = type; c != null; c = c.getSuperclass()){
            search:
            for(Method method : c.getDeclaredMethods()){
                if(!method.getName().equals(name) || method.getParameterCount() != kinds.length() || method.isBridge()) continue;
                for(int i = 0; i < kinds.length(); i++){
                    Class<?> want = typeOf(kinds.charAt(i)), have = method.getParameterTypes()[i];
                    if(want != null ? have != want : have.isPrimitive() || have.isArray()) continue search;
                }
                method.setAccessible(true);
                return method;
            }
        }
        throw new IllegalArgumentException(type + "." + name + ":" + kinds);
    }

    static String written(Object v){
        if(v instanceof Scaling) return "x" + ((Scaling)v).ordinal();
        if(v instanceof Flag) return "p" + ((Flag)v).flag;
        if(v instanceof float[]) return "F" + bits((float[])v);
        if(v instanceof Character) return "h" + (int)(Character)v;
        return value(v);
    }


    static String scripts() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        Tooltip.Tooltips manager = tooltips();
        // three more for every eight are about fewer things: a pane's bars
        int general = Integer.parseInt(System.getenv().getOrDefault("RODUSTRY_SCRIPTS", "80"));
        for(int script = 0; script < general + general * 3 / 8; script++){
            // or about bars, drawn often, the buttons of one group, a tree's selection, and touchpads and image buttons
            int about = script < general ? -1 : (script - general) % 6;
            panes = about == 0 || about == 1;
            boolean bars = about == 2, group = about == 3, trees = about == 4, pads = about == 5;
            r = new java.util.Random(4100 + script);
            rand = new Rand(script);
            objects.clear();
            drawables.clear();
            styles.clear();
            states.clear();
            Arrays.fill(flags, true);
            Core.input = new Pointer();
            ((App)Core.app).type = Application.ApplicationType.desktop;
            ClickListener.visualPressedDuration = script % 3 == 0 ? 1000000f : -1000000f;
            manager.enabled = true;
            manager.animations = false;
            manager.offsetX = 15;
            manager.offsetY = 19;
            manager.edgeDistance = 7;
            manager.initialTime = 0f;
            manager.subsequentTime = 0f;
            manager.resetTime = 1000f;
            field(Tooltip.Tooltips.class, "time").setFloat(manager, 0f);
            field(Tooltip.Tooltips.class, "showTooltip").set(manager, null);
            float product = script % 4 == 3 ? 1.25f : 1f;
            Scl.setProduct(product);
            Core.scene = scene = new Scene();
            Core.atlas = new TextureAtlas();
            Core.atlas.addRegion(script % 2 == 0 ? "whiteui" : "white", new TextureRegion(new Tex(32, 32), 1, 1, 9, 11));

            StringJoiner drawn = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < 12; i++) drawn.add(drawable(i < 6 ? 0 : i < 10 ? 1 : 2));
            StringJoiner made = new StringJoiner(", ", "[", "]");
            for(Class<?> type : styled) for(int i = 0; i < variants; i++) made.add(style(type));
            for(int i = 0; i < styled.length; i++) addStyle(styled[i], styles.get(i * variants));

            // half of the scripts lay their widgets out in a table
            boolean table = script % 2 == 1 && script < general;
            root = script % 2 == 1 ? new Table() : new Group(){};
            scene.add(root);
            root.setBounds(0, 0, 800, 600);
            objects.add(root);
            objects.add(new ButtonGroup<Button>());
            objects.add(new ButtonGroup<Button>());
            Selection<Object> selection = new Selection<>();
            objects.add(selection);
            StringJoiner steps = new StringJoiner(",\n", "[\n", "\n]");
            int down = -1;
            for(int step = 0; step < 110; step++){
                for(int i = 0; i < a.length; i++) a[i] = 10 + r.nextFloat() * 90;
                for(int i = 0; i < given.length; i++) given[i] = drawables.random(rand);
                style = r.nextInt(variants);
                k = r.nextInt(8);
                m = r.nextInt(8);
                Object on = root;
                String op;
                int kind = r.nextInt(100);
                boolean fresh = step < 6 || kind < 6 && step < 80;
                if(panes && step == 0){
                    op = "@pane";
                }else if(panes && kind < 45){
                    on = pick(o -> o instanceof ScrollPane);
                    m = 0;
                    if(down == -1){
                        op = kind < 36 ? "@touchDown" : "@mouseMoved";
                        k = 1;
                        // on a bar, or on what it scrolls
                        Element e = (Element)on;
                        float along = r.nextFloat(), across = r.nextInt(3) == 0 ? r.nextFloat() : r.nextBoolean() ? 0.015f : 0.985f;
                        boolean up = r.nextBoolean();
                        Vec2 at = e.localToStageCoordinates(new Vec2(e.getWidth() * (up ? across : along), e.getHeight() * (up ? along : across)));
                        sx = (int)at.x;
                        sy = (int)at.y;
                        if(op.equals("@touchDown")) down = m;
                    }else{
                        op = r.nextInt(4) == 0 ? "@touchUp" : "@touchDragged";
                        sx += r.nextInt(81) - 40;
                        sy += r.nextInt(81) - 40;
                        k = 1;
                        if(op.equals("@touchUp")) down = -1;
                    }
                }else if(panes && kind < 75){
                    op = r.nextInt(4) == 0 ? "@draw" : "@act";
                }else if((bars || group || trees || pads) && step < 8){
                    op = group && step == 7 ? "@groupAll" : trees && step > 1 ? "@addTo" : "@make";
                    if(group && step == 7) on = objects.get(1);
                    if(trees && step > 1) on = pick(o -> o instanceof TreeElement.TreeElementNode);
                    k = bars ? 5 + r.nextInt(2) : group ? 3 : trees ? 13 : step % 2 == 0 ? 12 : 4;
                }else if(trees && kind < 12){
                    op = "@flag";
                }else if(bars && kind < 40){
                    op = "@draw";
                }else if((bars || group || trees || pads) && kind > (trees ? 40 : 70)){
                    Class<?> type = bars ? ProgressBar.class : group ? ButtonGroup.class : trees ? Selection.class : r.nextBoolean() ? Touchpad.class : ImageButton.class;
                    on = group ? objects.get(1) : pick(o -> type.isInstance(o) && o != selection);
                    String[] all = trees && r.nextInt(4) == 0 ? new String[]{"@selectionList"} : calls.get(bars && on instanceof Slider && r.nextInt(4) == 0 ? Slider.class : pads && on instanceof ImageButton && r.nextInt(3) != 0 ? Button.class : type);
                    op = all[r.nextInt(all.length)];
                    if((op.equals("add:B") || op.equals("remove:B")) && pick(o -> o instanceof Button) == null) op = "clear:";
                    if(trees && op.equals("toString:")) op = "size:";
                }else if(fresh && !panes){
                    op = table ? "@into" : "@make";
                    k = r.nextInt(table ? factories : makers);
                    if(table && r.nextInt(3) == 0){
                        op = "@make";
                        k = r.nextInt(makers);
                    }
                    // each script has its turn of each
                    if(step < 6 && op.equals(table ? "@into" : "@make")) k = (script / 2 * 6 + step) % (table ? factories : makers);
                }else if(kind < (pads ? 50 : 26) || down != -1 && kind < 50){
                    // a touch goes down on a widget, is dragged about, and is let go
                    if(down == -1){
                        op = kind < 17 ? "@touchDown" : kind < 21 || kind > 30 ? "@mouseMoved" : kind < 24 ? "@scrolled" : "@scrollFocus";
                        m = r.nextInt(12) == 0 ? 1 : 0;
                        k = r.nextInt(12);
                        Element e = (Element)pick(o -> o instanceof Element && o != root && ((Element)o).getScene() == scene && !(o instanceof Leaf && r.nextInt(3) != 0));
                        if(e == null) e = root;
                        Vec2 at = e.localToStageCoordinates(new Vec2(e.getWidth() * spot(), e.getHeight() * spot()));
                        sx = (int)at.x;
                        sy = (int)at.y;
                        if(op.equals("@touchDown")) down = m;
                        if(op.equals("@scrolled")){
                            k = r.nextInt(7);
                            m = r.nextInt(7);
                        }
                        if(op.equals("@scrollFocus")) on = e;
                    }else{
                        op = r.nextInt(3) == 0 ? "@touchUp" : "@touchDragged";
                        m = down;
                        sx += r.nextInt(81) - 40;
                        sy += r.nextInt(81) - 40;
                        k = 1;
                        if(op.equals("@touchUp")) down = -1;
                    }
                }else if(kind < 42){
                    op = r.nextInt(3) == 0 ? "@draw" : r.nextInt(7) == 0 ? "@timer" : "@act";
                }else if(kind < 46){
                    op = r.nextInt(4) == 0 ? "@held" : r.nextInt(6) == 0 ? "@mobile" : "@flag";
                }else if(kind < 53){
                    op = new String[]{"@tooltip", "@tooltip", "@manager", "@show", "@show", "@groupAll", "@styleCopy", "@selectionList", "@selectionList"}[r.nextInt(9)];
                    if(op.equals("@tooltip")) on = pick(o -> o instanceof Element && ((Element)o).getScene() == scene);
                    if(op.equals("@show") && (on = pick(o -> o instanceof Tooltip)) == null) op = "@manager";
                    if(op.equals("@show") && root.getChildren().size == 0) op = "@flag";
                    if(op.equals("@groupAll")) on = objects.get(1 + r.nextInt(2));
                    if(op.equals("@styleCopy")) k = r.nextInt(styles.size);
                    if(op.equals("@selectionList")) on = selection;
                }else if(kind < 60 && table){
                    op = "@cell";
                    k = r.nextInt(12);
                    on = pick(o -> o instanceof Element && ((Element)o).parent == root && ((Table)root).getCell((Element)o) != null);
                    if(on == null) op = "@flag";
                }else if(kind < 61){
                    op = "@removeElement";
                    on = pick(o -> o instanceof Element && ((Element)o).parent == root);
                    if(on == null) op = "@flag";
                }else if(kind < 68 && pick(o -> o instanceof TreeElement) != null){
                    op = new String[]{"@addNode", "@insertNode", "@addTo", "@addTo", "@addAllTo", "@findExpanded", "@findExpanded"}[r.nextInt(7)];
                    on = op.endsWith("Node") || r.nextInt(3) == 0 && op.equals("@findExpanded") ? pick(o -> o instanceof TreeElement) : pick(o -> o instanceof TreeElement.TreeElementNode);
                }else{
                    // a class first, so that there are as many calls on each
                    Seq<Class<?>> here = new Seq<>();
                    for(Class<?> c : calls.keySet()) if(objects.contains(c::isInstance)) here.add(c);
                    Class<?> of = here.get(r.nextInt(here.size));
                    if((panes || r.nextInt(5) < 2) && objects.contains(o -> o instanceof ScrollPane)) of = ScrollPane.class;
                    Class<?> type = of;
                    on = pick(o -> type.isInstance(o) && !(o instanceof Leaf && type == Element.class));
                    String[] all = calls.get(of);
                    op = all[r.nextInt(all.length)];
                    if(on == root || on == null) op = "@flag";
                    // a node prints as its address
                    if(op.equals("toString:") && on instanceof Selection && on != selection) op = "size:";
                    // what it shows must stay a region's
                    if(op.startsWith("setDrawable") && "prov".equals(((Element)on).name)) op = "getDrawable:";
                    if(op.equals("add:B") && pick(o -> o instanceof Button) == null || op.equals("remove:B") && pick(o -> o instanceof Button) == null) op = "clear:";
                }
                // upstream's own fault: a tooltip that was touched before it was hovered over has nothing to show at
                Tooltip shown = (Tooltip)field(Tooltip.Tooltips.class, "showTooltip").get(manager);
                if((op.equals("@timer") || op.equals("@manager")) && shown != null && field(Tooltip.class, "targetActor").get(shown) == null) op = "@flag";
                steps.add(step("script " + script + " step " + step + " ", op, on));
            }
            arc.util.Timer.instance().clear();
            out.add("[" + bits(product) + ", " + drawn + ", " + made + ", " + steps + "]");
        }
        ClickListener.visualPressedDuration = 0.1f;
        return out.toString();
    }

    /** Whether upstream failed, so that what it left half done says nothing. */
    static boolean ended;

    /** Runs a step, and writes it. */
    static String step(String where, String op, Object on) throws Exception{
        String result;
        log = new StringJoiner(";");
        int at = objects.indexOf(on, true);
        StringJoiner given = new StringJoiner(", ", "[", "]");
        Object[] args = {};
        if(op.startsWith("@")){
            given.add(k + "").add(m + "").add(str(bits(a))).add(style + "");
            for(Drawable d : VectorsUiWidgets.given) given.add(drawables.indexOf(d, true) + "");
            given.add(sx + "").add(sy + "");
            if(texts) given.add(str(value(text))).add(str(value(other)));
        }else{
            String kinds = op.substring(op.indexOf(':') + 1);
            args = new Object[kinds.length()];
            for(int i = 0; i < args.length; i++){
                int before = objects.size;
                args[i] = argument(kinds.charAt(i), on);
                // a leaf made for the call is its size
                given.add(str(objects.size > before ? "l" + bits(((Leaf)args[i]).w, ((Leaf)args[i]).h) : written(args[i])));
            }
        }
        try{
            if(op.startsWith("@")){
                result = by(op, on);
            }else{
                Method method = method(on.getClass(), op.substring(0, op.indexOf(':')), op.substring(op.indexOf(':') + 1));
                Object got = method.invoke(on, args);
                result = method.getReturnType() == void.class ? "" : value(got);
            }
        }catch(InvocationTargetException | RuntimeException e){
            Throwable cause = e instanceof InvocationTargetException ? e.getCause() : e;
            if(!(cause instanceof IllegalArgumentException || cause instanceof IllegalStateException) || cause.getMessage() == null || cause.getStackTrace()[0].getClassName().startsWith("rodustry")){
                if(!texts || cause instanceof Error) throw new RuntimeException(where + op + " on " + on, cause);
                ended = true;
                Log.info("@@: @", where, op, cause);
                return "[" + str(op) + ", " + at + ", " + given + ", \"!\", \"\", []]";
            }
            result = cause.getClass().getSimpleName() + ": " + cause.getMessage();
        }catch(Exception e){
            throw new RuntimeException(where + op + " on " + on, e);
        }
        return "[" + str(op) + ", " + at + ", " + given + ", " + str(result) + ", " + str(log.toString()) + ", " + changed() + "]";
    }

    @SuppressWarnings("unchecked")
    static <T> void addStyle(Class<T> type, Object style){
        scene.addStyle(type, (T)style);
    }

    static float spot(){
        int kind = r.nextInt(5);
        return kind == 0 ? 0.02f : kind == 1 ? 0.97f : 0.1f + r.nextFloat() * 0.8f;
    }

    // The scripts about text

    /** Whether the scripts are about widgets with text. */
    static boolean texts;
    static final Seq<Font> fonts = new Seq<>();
    static final Seq<String> fontFiles = new Seq<>();
    /** The step's texts. */
    static String text, other;
    /** How often a step ran the timer, so that a task that repeats does. */
    static int ticks;

    static final Class<?>[] textStyled = {LabelStyle.class, TextButtonStyle.class, CheckBoxStyle.class, TextFieldStyle.class, DialogStyle.class, ImageButton.ImageButtonStyle.class, ScrollPane.ScrollPaneStyle.class, Slider.SliderStyle.class, Button.ButtonStyle.class};

    static final String[] words = {"", "a", "hello", "some words here", "a longer line of words to wrap at a width", "two\nlines", "[red]red[] one", "@key", "@none", "$key", "123 45.6", "-0.5", "ends\n", "\n\n", "x\r\ny", "caf\u00e9 \u2022",
        "verylongwordwithoutanyspaces", "tab\tbed", "[", "\u4e2d x", "a-b_c d", "one two\nthree four five\n\nsix", "[#ff8000]o[]", "7"};

    static String someText(){
        return words[r.nextInt(words.length)];
    }

    static final KeyCode[] keyCodes = {KeyCode.left, KeyCode.right, KeyCode.home, KeyCode.end, KeyCode.up, KeyCode.down, KeyCode.v, KeyCode.c, KeyCode.x, KeyCode.a, KeyCode.z, KeyCode.insert, KeyCode.forwardDel, KeyCode.escape, KeyCode.back, KeyCode.b, KeyCode.enter};
    static final List<List<KeyCode>> modifiers = List.of(List.of(), List.of(KeyCode.controlLeft), List.of(KeyCode.shiftLeft), List.of(KeyCode.shiftRight, KeyCode.controlRight), List.of(KeyCode.altLeft, KeyCode.controlLeft), List.of(KeyCode.shiftLeft), List.of(KeyCode.sym), List.of());
    static final String typedChars = "ab c1.\n\b\u007f\t\r\u0007[\u00e9\u4e2dq\b\nz-";

    /** A font of made-up widths: AngelCode's text, with one page. */
    static String fontFile(int number){
        StringBuilder b = new StringBuilder("info face=\"Font\" size=20 padding=" + r.nextInt(3) + "," + r.nextInt(3) + "," + r.nextInt(3) + "," + r.nextInt(3) + " spacing=1,1\n");
        int line = 14 + r.nextInt(12);
        b.append("common lineHeight=").append(line).append(" base=").append(line - 4).append(" scaleW=256 scaleH=256 pages=1 packed=0\npage id=0 file=\"font.png\"\nchars count=60\n");
        String all = " abcdefghijklmnopqrstuvwxyzABCHIMX0123456789.,-_~*[]#\u00e9\u2022\u0095";
        for(char ch : all.toCharArray()){
            // the last lacks some
            if(number == 3 && "q~\u0095\u00e9".indexOf(ch) != -1) continue;
            boolean blank = ch == ' ';
            b.append("char id=").append((int)ch).append(" x=").append(r.nextInt(200)).append(" y=").append(r.nextInt(200)).append(" width=").append(blank ? 0 : 3 + r.nextInt(10)).append(" height=").append(blank ? 0 : 6 + r.nextInt(10))
                .append(" xoffset=").append(r.nextInt(5) - 2).append(" yoffset=").append(r.nextInt(6)).append(" xadvance=").append(4 + r.nextInt(9)).append(" page=0\n");
        }
        b.append("kernings count=40\n");
        for(int i = 0; i < 40; i++) b.append("kerning first=").append((int)all.charAt(r.nextInt(27))).append(" second=").append((int)all.charAt(r.nextInt(27))).append(" amount=").append(r.nextInt(5) - 3).append('\n');
        return b.toString();
    }

    static arc.files.Fi fontFi(String text){
        return new arc.files.Fi(new java.io.File("fonts/font.fnt")){
            @Override public java.io.InputStream read(){ return new java.io.ByteArrayInputStream(text.getBytes(StandardCharsets.UTF_8)); }
        };
    }

    /** The runs of chars that Character.isLetterOrDigit takes: [first, last]. */
    static String letters(){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        int from = -1;
        for(int c = 0; c <= 0x10000; c++){
            boolean is = c < 0x10000 && Character.isLetterOrDigit((char)c);
            if(is && from == -1) from = c;
            if(!is && from != -1){
                out.add("[" + from + ", " + (c - 1) + "]");
                from = -1;
            }
        }
        return out.toString();
    }

    // Kinds of argument besides: w a text or null, W the same as a CharSequence, Y a text as a CharSequence, y an ellipsis
    // or null, h a char, j an index that may be before the text, n a length, R rows, b a blink's time and Z a boolean that is
    // seldom true.
    static void textCalls(){
        String[] button = {"getStyle:", "setStyle:S", "getText:", "setText:w", "setText:w", "getPrefWidth:", "getPrefHeight:", "toggle:", "setChecked:z", "isChecked:", "setDisabled:Z", "toString:", "getLabel:", "pack:", "validate:"};
        String[] check = Arrays.copyOf(button, button.length + 2);
        check[button.length] = check[button.length + 1] = "getImage:";
        String[] field = {"removeInputDialog:", "addInputDialog:", "getMaxLength:", "setMaxLength:n", "clearText:", "setOnlyFontChars:z", "getStyle:", "setStyle:S", "setStyle:S", "isValid:", "copy:", "cut:", "cut:", "paste:wz", "paste:wz", "next:z", "next:z",
            "setFocusTraversal:Z", "setFocusTraversal:z", "getMessageText:", "setMessageText:w", "setMessageText:w", "appendText:w", "appendText:w", "getText:", "setText:w", "setText:w", "setText:w", "getProgrammaticChangeEvents:", "setProgrammaticChangeEvents:z",
            "getSelectionStart:", "getSelection:", "getSelection:", "setSelection:jj", "setSelection:jj", "setSelection:jj", "selectAll:", "clearSelection:", "getCursorPosition:", "setCursorPosition:j", "setCursorPosition:j", "getPrefWidth:", "getPrefHeight:",
            "setAlignment:a", "setAlignment:a", "isPasswordMode:", "setPasswordMode:Z", "setPasswordMode:z", "setPasswordCharacter:h", "setBlinkTime:b", "isDisabled:", "setDisabled:Z", "letterUnderCursor:f", "letterUnderCursor:f"};
        String[] own = {"setPrefRows:R", "getPrefHeight:", "getLines:", "newLineAtEnd:", "moveCursorLine:c", "moveCursorLine:c", "moveCursorLine:n", "getCursorLine:", "getFirstLineShowing:", "getLinesShowing:", "getCursorX:", "getCursorY:"};
        String[] area = Arrays.copyOf(own, own.length + field.length);
        System.arraycopy(field, 0, area, own.length, field.length);
        calls.clear();
        calls.put(Label.class, new String[]{"getStyle:", "setStyle:S", "setText:W", "setText:W", "setText:W", "textEquals:Y", "getText:", "invalidate:", "validate:", "pack:", "getMinWidth:", "getPrefWidth:", "getPrefWidth:", "getPrefHeight:", "getPrefHeight:",
            "getGlyphLayout:", "setWrap:z", "setWrap:z", "setWrap:zz", "getLabelAlign:", "getLineAlign:", "setAlignment:a", "setAlignment:aa", "setFontScale:U", "setFontScale:UU", "getFontScaleX:", "setFontScaleX:U", "getFontScaleY:", "setFontScaleY:U",
            "setEllipsis:y", "setEllipsis:z", "toString:", "setSize:ff"});
        calls.put(TextButton.class, button);
        calls.put(CheckBox.class, check);
        calls.put(TextField.class, field);
        calls.put(TextArea.class, area);
        calls.put(Dialog.class, new String[]{"getStyle:", "setStyle:S", "centerWindow:", "isMovable:", "setMovable:z", "isModal:", "setModal:z", "setKeepWithinStage:z", "isCentered:", "setCentered:z", "isResizable:", "setResizable:z", "setResizeBorder:n", "isDragging:",
            "updateScrollFocus:", "addCloseButton:", "isShown:", "toggle:", "toggle:", "pack:", "setPosition:ff", "setSize:ff"});
    }

    static final arc.func.Boolc checked = on -> log.add("checked " + on);
    static final arc.func.Cons<String> entered = s -> log.add("entered " + s);
    static final Runnable pressed = () -> log.add("run");

    static Element textMaker(Drawable d, Drawable e) throws Exception{
        switch(k){
            case 0: return m < 3 ? new Label(text) : m < 6 ? new Label(text, styleOf(LabelStyle.class)) : new Label((CharSequence)null);
            case 1: return m < 4 ? new TextButton(text) : new TextButton(text, styleOf(TextButtonStyle.class));
            case 2: return m < 4 ? new CheckBox(text) : new CheckBox(text, styleOf(CheckBoxStyle.class));
            case 3: case 4: case 5: return m == 0 ? new TextField() : m < 4 ? new TextField(text) : new TextField(text, styleOf(TextFieldStyle.class));
            case 6: case 7: return m < 4 ? new TextArea(text) : new TextArea(text, styleOf(TextFieldStyle.class));
            case 8:{
                Element inside = m % 2 == 0 ? new TextField(text) : new Label(text);
                made(inside);
                return new ScrollPane(inside);
            }
            default: return dialog();
        }
    }

    static Dialog dialog(){
        Dialog d = m == 0 ? new Dialog() : m < 4 ? new Dialog(text) : new Dialog(text, styleOf(DialogStyle.class));
        d.setMovable(a[0] < 60);
        d.setResizable(a[1] < 70);
        d.setModal(a[2] < 70);
        d.setCentered(a[3] < 50);
        d.cont.add(new TextField(other));
        d.cont.row();
        if(m % 3 == 0) d.cont.pane(new Label(text));
        else d.cont.add(leaf(1));
        d.buttons.button("ok", d::hide);
        int id = objects.size;
        if(m % 2 == 0) d.shown(() -> log.add("shown " + id));
        else d.resizedShown(() -> log.add("resizedShown " + id));
        d.hidden(() -> log.add("hidden " + id));
        d.resized(m % 4 == 0, () -> log.add("resized " + id));
        if(m < 3) d.closeOnBack(() -> log.add("back " + id));
        else if(m < 6) d.closeOnBack();
        return d;
    }

    static final int textFactories = 40;

    static Cell<?> textFactory(Table t, Drawable d) throws Exception{
        LabelStyle label = styleOf(LabelStyle.class);
        TextButtonStyle button = styleOf(TextButtonStyle.class);
        TextFieldStyle field = styleOf(TextFieldStyle.class);
        switch(k){
            case 2: return t.labelWrap(text);
            case 3: return t.add(text);
            case 4: return t.add(text, 0.5f + a[0] / 80);
            case 5: return t.add(text, label, 0.5f + a[0] / 80);
            case 6: return t.add(text, new Color(1f, 0.5f, 0.25f, 0.75f), 0.5f + a[0] / 80);
            case 7: return t.add(text, label);
            case 8: return t.add(text, new Color(1f, 0.5f, 0.25f, 0.75f));
            case 9: return t.check(text, m == 0 ? null : checked);
            case 10: return t.check(text, m < 4, checked);
            case 11: return t.check(text, a[0] / 2, m < 4, checked);
            case 12: return t.button(text, m == 0 ? null : pressed);
            case 13: return t.button(text, button, pressed);
            case 14: return t.field(text, entered);
            case 15: return t.field(text, TextField.TextFieldFilter.digitsOnly, entered);
            case 16: return t.field(text, field, entered);
            case 17: return t.area(text, entered);
            case 18: return t.area(text, field, entered);
            case 19: return t.buttonRow(text, d, pressed);
            case 20: return t.button(text, d, pressed);
            case 21: return t.button(text, d, a[0] / 2, pressed);
            case 22: return t.button(text, d, button, a[0] / 2, pressed);
            case 23: return t.button(text, d, button, pressed);
            case 24: return t.buttonCenter(text, d, a[0] / 2, pressed);
            case 25: return t.buttonCenter(text, d, pressed);
            case 26: return t.buttonCenter(text, d, button, a[0] / 2, pressed);
            case 27: return t.add(Elem.newCheck(text, checked));
            case 28: return t.add(Elem.newButton(text, pressed));
            case 29: return t.add(Elem.newButton(text, button, m == 0 ? null : pressed));
            case 30: return t.add(Elem.newImageButton(d, m == 0 ? null : pressed));
            case 31: return t.add(Elem.newImageButton(d, a[0] / 2, m == 0 ? null : pressed));
            case 32: return t.add(Elem.newImageButton(styleOf(ImageButton.ImageButtonStyle.class), d, a[0] / 2, m == 0 ? null : pressed));
            case 33: return t.add(Elem.newImageButton(d, a[0] / 2, new Color(1f, 0.5f, 0.25f, 0.75f), m == 0 ? null : pressed));
            case 34: return t.add(Elem.newField(text, m == 0 ? null : entered));
            case 35: return t.field(text, entered).valid(s -> s.length() < 6);
            default: return t.field(text, entered);
        }
    }

    static final int textCells = 15;

    static Cell<?> textCell(Cell<Element> c, Element of){
        switch(k){
            case 0: return c.valid(s -> !s.contains("a"));
            case 1: return c.maxTextLength(m * 2);
            case 2: return c.wrap();
            case 3: return c.wrap(m < 4);
            case 4: return c.ellipsis(m < 5);
            case 5: return c.labelAlign(aligns[m]);
            case 6: return c.labelAlign(aligns[m], aligns[(m + 4) % 8]);
            case 7: return c.wrapLabel(m < 4);
            case 8: return c.fontScale(0.5f + a[0] / 80);
            case 9: return c.style(m == 0 ? null : of instanceof Label ? styleOf(LabelStyle.class) : of instanceof ScrollPane ? styleOf(ScrollPane.ScrollPaneStyle.class) : styleOf(Button.ButtonStyle.class));
            case 10: return c.tooltip(text);
            case 11: return c.tooltip(text, m < 4);
            case 12: return c.group(group());
            case 13: return c.checked(m < 4);
            default: return c.minWidth(a[0]);
        }
    }

    @SuppressWarnings("unchecked")
    static ButtonGroup<Button> group(){
        return (ButtonGroup<Button>)objects.get(1 + m % 2);
    }

    /** A step of the scripts about text, or null where the other scripts have it. */
    @SuppressWarnings("unchecked")
    static String byText(String op, Object on) throws Exception{
        String text = VectorsUiWidgets.text, other = VectorsUiWidgets.other;
        TextField field = on instanceof TextField ? (TextField)on : null;
        switch(op){
            case "@make":{
                // what runs later keeps the step's texts
                Element made = k == 0 && m == 6 ? new Label(() -> { log.add("prov"); return flags[1] ? text : other; }) : textMaker(given[0], given[1]);
                if(made instanceof Dialog && m % 2 == 0) made(made);
                else place(made);
                return value(made);
            }
            case "@into":{
                Table t = (Table)on;
                if(m % 3 == 0) t.row();
                Cell<?> c = k == 0 ? t.label(() -> flags[2] ? other : "off") : k == 1 ? t.labelWrap(() -> flags[2] ? other : "off") : textFactory(t, given[0]);
                // upstream searches forever for the line of an area that shows none
                if(c.get() instanceof TextArea) c.minSize(70, 110);
                return cell(c);
            }
            case "@cell":{
                Element of = (Element)on;
                Cell<Element> c = ((Table)of.parent).getCell(of);
                return (textCell(c, of) == c) + "";
            }
            case "@grow": ((Element)on).setSize(200, 160); return "";
            // an area that shows two lines
            case "@low":{
                TextArea area = (TextArea)on;
                for(int h = 30; h == 30 || area.getLinesShowing() < 2; h += 2) area.setSize(60 + a[0], h);
                return area.getLinesShowing() + "";
            }
            case "@text": ((TextField)on).setText(text); return "";
            case "@plain":{
                Dialog d = new Dialog(text);
                d.setResizable(true);
                d.cont.add(new Leaf(a[0], a[1]));
                made(d);
                return d.isMovable() + " " + d.isModal() + " " + d.isCentered() + " " + value(d.show());
            }
            case "@window":{
                Dialog d = (Dialog)on;
                d.setMovable(k % 2 == 0);
                d.setResizable(k % 4 != 1);
                d.setModal(m % 2 == 0);
                d.setCentered(k == 7);
                d.setKeepWithinStage(m % 4 < 3);
                d.touchable = m < 5 ? Touchable.enabled : m == 5 ? Touchable.childrenOnly : Touchable.disabled;
                d.setBounds(a[0] * 3, a[1] * 2, 150 + a[2], 120 + a[3]);
                return "";
            }
            case "@hitOut": return value(((Element)on).hit(sx, sy, m < 4));
            // from an edge, a corner or the title, by sx and sy, in two goes
            case "@drag":{
                Dialog d = (Dialog)on;
                float w = d.getWidth(), h = d.getHeight();
                Vec2 at = d.localToStageCoordinates(new Vec2(k < 2 ? 1f : k < 5 ? w - 1f : w / 2f, m < 3 ? 1f : m < 5 ? h - 3f : h / 2f));
                int x = (int)at.x, y = (int)at.y;
                pointer().x = x;
                pointer().y = y;
                String told = scene.touchDown(x, y, 0, KeyCode.mouseLeft) + " " + d.isDragging();
                scene.touchDragged(x + sx / 2, y + sy / 2, 0);
                told += " " + bits(d.x, d.y, d.getWidth(), d.getHeight());
                scene.touchDragged(x + sx, y + sy, 0);
                told += " " + bits(d.x, d.y, d.getWidth(), d.getHeight());
                scene.touchUp(x + sx, y + sy, 0, KeyCode.mouseLeft);
                return told + " " + d.isDragging();
            }
            case "@keys": pointer().keys = modifiers.get(k); return "";
            case "@keyDown": return scene.keyDown(keyCodes[sx]) + "";
            case "@keyUp": return scene.keyUp(keyCodes[sx]) + "";
            case "@typed":
                // the clock's part: a change long after the last, or right after it
                if(scene.getKeyboardFocus() instanceof TextField) VectorsUiWidgets.field(TextField.class, "lastChangeTime").setLong(scene.getKeyboardFocus(), m < 5 ? 0L : Long.MAX_VALUE / 2);
                return scene.keyTyped((char)sx) + "";
            case "@listener":
                if(m < 2) field.setTextFieldListener((f, c) -> log.add("heard " + value(f) + " " + (int)c));
                else if(m < 4) field.typed('b', () -> log.add("typed b"));
                else if(m < 6) field.typed(c -> log.add("typed char " + (int)(char)c));
                else field.setTextFieldListener(null);
                return "";
            case "@filter":
                field.setFilter(m < 2 ? TextField.TextFieldFilter.digitsOnly : m < 4 ? TextField.TextFieldFilter.floatsOnly : m < 6 ? (f, c) -> c != 'a' : null);
                return (field.getFilter() == null) + "";
            case "@validator":
                field.setValidator(m < 3 ? s -> s.length() < 6 : m < 5 ? s -> flags[3] : null);
                return (field.getValidator() == null) + "";
            case "@word":{
                Method at = TextField.class.getDeclaredMethod("wordUnderCursor", int.class), under = TextField.class.getDeclaredMethod("wordUnderCursor", float.class);
                at.setAccessible(true);
                under.setAccessible(true);
                return Arrays.toString((int[])at.invoke(on, m * 2)) + " " + Arrays.toString((int[])under.invoke(on, a[0]));
            }
            case "@ime": field.imeData = field.imeData == null ? "ime" : null; return "";
            case "@focus": return scene.setKeyboardFocus((Element)on) + "";
            case "@clipboard": ((App)Core.app).clipboard = m == 0 ? null : text; return "";
            case "@continuous": ((Screen)Core.graphics).continuous = m < 5; return "";
            case "@useKeyboard": Core.input.setUseKeyboard(m < 4); return "";
            case "@answer":{
                Input.TextInput asked = pointer().asked;
                if(asked == null) return "none";
                pointer().asked = null;
                if(m < 5) asked.accepted.get(text);
                else asked.canceled.run();
                return "";
            }
            case "@prov": ((Label)on).setText(() -> { log.add("prov"); return flags[1] ? text : other; }); return "";
            case "@dialog":{
                Dialog d = (Dialog)on;
                Object got = null;
                switch(m){
                    case 0: case 1: got = d.show(); break;
                    case 2: got = d.show(scene); break;
                    case 3: got = d.show(scene, k % 2 == 0 ? null : Actions.fadeIn(0.1f)); break;
                    case 4: d.hide(null); break;
                    case 5: d.hide(Actions.fadeOut(0.1f)); break;
                    default: d.hide();
                }
                return value(got);
            }
            case "@actions":
                Dialog.setShowAction(m < 4 ? () -> Actions.alpha(0.5f) : () -> Actions.sequence(Actions.alpha(0), Actions.fadeIn(0.4f, Interp.fade)));
                Dialog.setHideAction(m % 2 == 0 ? () -> Actions.fadeOut(0.2f) : () -> Actions.fadeOut(0.4f, Interp.fade));
                return "";
            case "@resize": scene.resize(700 + m * 20, 520 + k * 10); return "";
            case "@scene": return scene.hasField() + " " + scene.hasDialog() + " " + value(scene.getDialog()) + " " + value(scene.getKeyboardFocus()) + " " + value(scene.getScrollFocus());
            case "@groupText":
                group().setChecked(text);
                return value(group().getChecked());
            case "@wrongStyle":
                ((Button)on).setStyle(new Button.ButtonStyle());
                return "";
            case "@timer":{
                Method update = arc.util.Timer.class.getDeclaredMethod("update", long.class, long.class);
                update.setAccessible(true);
                update.invoke(arc.util.Timer.instance(), (1L << 50) + 1000L * ++ticks, 0L);
                return arc.util.Timer.instance().isEmpty() + "";
            }
        }
        return null;
    }

    static final int[] found = {78, 87, 99, 103, 115, 132, 151, 157, 163, 167, 178, 233};
    static final String[] aimedWords = {"ab\nc\n\nabc ab", "abc abcabcabc ab c abcabcabcabc\nab", "\nab", "a\rb\nc", "\n\n", "abcabcabcabcabc abc\n", "ab ab ab ab ab ab ab ab ab ab ab ab"};

    static String textScripts() throws Exception{
        // the last of the other scripts' says nothing here
        panes = false;
        sx = sy = 0;
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        r = new java.util.Random(77);
        for(int i = 0; i < 4; i++) fontFiles.add(fontFile(i));
        Tooltip.Tooltips manager = tooltips();
        manager.animations = false;
        manager.initialTime = manager.subsequentTime = 0f;
        IntSeq numbers = new IntSeq();
        String longer = System.getenv("RODUSTRY_SCRIPTS");
        for(int i = 0; i < (longer == null ? 72 : Integer.parseInt(longer)); i++) numbers.add(i);
        // ones that a longer search found to notice what the first don't
        if(longer == null) numbers.addAll(found);
        // dragged dialogs, and areas whose cursors go from line to line
        numbers.addAll(1000, 1006, 1012, 1018, 1002, 1003, 1008, 1009, 1014, 1015, 1200, 1201);
        for(int n = 0; n < numbers.size; n++){
            int script = numbers.get(n);
            boolean aimed = script >= 1000;
            // a third are about fields and areas alone, a third are laid out by a table, a sixth about dialogs, the rest of all
            int about = script % 6;
            boolean typing = about < 2, table = about == 2 || about == 3, dialogs = about == 4;
            r = new java.util.Random(9100 + script);
            rand = new Rand(script);
            objects.clear();
            drawables.clear();
            styles.clear();
            states.clear();
            fonts.clear();
            Arrays.fill(flags, true);
            ticks = 0;
            ended = false;
            Core.input = new Pointer();
            ((App)Core.app).clipboard = "clip";
            // half of a touch's scripts are on a phone, whose fields ask for their text
            ((App)Core.app).type = script % 5 == 4 ? Application.ApplicationType.android : Application.ApplicationType.desktop;
            ((Screen)Core.graphics).continuous = script % 2 == 0;
            ClickListener.visualPressedDuration = script % 3 == 0 ? 1000000f : -1000000f;
            manager.enabled = true;
            field(Tooltip.Tooltips.class, "time").setFloat(manager, 0f);
            field(Tooltip.Tooltips.class, "showTooltip").set(manager, null);
            Dialog.setShowAction(() -> Actions.sequence(Actions.alpha(0), Actions.fadeIn(0.4f, Interp.fade)));
            Dialog.setHideAction(() -> Actions.fadeOut(0.4f, Interp.fade));
            float product = script % 4 == 3 ? 1.25f : 1f;
            Scl.setProduct(product);
            Core.scene = scene = new Scene();
            Core.atlas = new TextureAtlas();
            Core.atlas.addRegion("whiteui", new TextureRegion(new Tex(32, 32), 1, 1, 9, 11));
            Core.bundle = script % 7 == 6 ? null : I18NBundle.createEmptyBundle();
            if(Core.bundle != null) Core.bundle.getProperties().put("key", "from the bundle");

            StringJoiner fonted = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < 4; i++){
                boolean flip = r.nextInt(6) == 0, markup = r.nextInt(3) != 0, integer = r.nextBoolean();
                Font font = new Font(new Font.FontData(fontFi(fontFiles.get(i)), flip), new TextureRegion(new Tex(300 + i, 256), 0, 0, 256, 256), integer);
                font.getData().markupEnabled = markup;
                fonts.add(font);
                fonted.add("[" + i + ", " + flip + ", " + markup + ", " + integer + "]");
            }
            StringJoiner drawn = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < 10; i++) drawn.add(drawable(i < 5 ? 0 : i < 8 ? 1 : 2));
            StringJoiner made = new StringJoiner(", ", "[", "]");
            for(Class<?> type : styled) for(int i = 0; i < variants; i++) made.add(style(type));
            for(int i = 0; i < styled.length; i++) addStyle(styled[i], styles.get(i * variants));

            root = table ? new Table() : new Group(){};
            scene.add(root);
            root.setBounds(0, 0, 800, 600);
            objects.add(root);
            objects.add(new ButtonGroup<Button>());
            objects.add(new ButtonGroup<Button>());
            StringJoiner steps = new StringJoiner(",\n", "[\n", "\n]");
            int down = -1;
            for(int step = 0; step < 110 && !ended; step++){
                for(int i = 0; i < a.length; i++) a[i] = 10 + r.nextFloat() * 90;
                for(int i = 0; i < given.length; i++) given[i] = drawables.random(rand);
                style = r.nextInt(variants);
                k = r.nextInt(8);
                m = r.nextInt(8);
                text = someText();
                other = someText();
                Object on = root;
                String op;
                int kind = r.nextInt(100);
                Object small = pick(o -> o instanceof TextArea && ((TextArea)o).getLinesShowing() < 2);
                Object focused = scene.getKeyboardFocus();
                if(aimed && about == 4 && small == null){
                    // two fields behind, a dialog as it's made and one that's set up, then drags from the edges past every side
                    if(step < 4){
                        op = "@make";
                        k = step < 2 ? 3 : 9;
                        m = step < 2 ? 1 : 2;
                    }else{
                        Object dialog = pick(o -> o instanceof Dialog && ((Dialog)o).getScene() == scene);
                        op = kind < 60 ? "@drag" : kind < 68 ? "@window" : kind < 74 ? "@dialog" : kind < 80 ? "@focus" : kind < 86 ? "@hitOut" : kind < 90 ? "@plain" : kind < 95 ? "@act" : "@draw";
                        if(dialog == null && !op.equals("@plain")) op = "@dialog";
                        if(op.equals("@dialog")) m = dialog == null ? r.nextInt(2) : m;
                        on = op.equals("@focus") ? pick(o -> o instanceof TextField && ((TextField)o).getScene() == scene) : op.equals("@dialog") ? pick(o -> o instanceof Dialog) : dialog;
                        sx = r.nextInt(1400) - 700;
                        sy = r.nextInt(1000) - 500;
                    }
                }else if(script >= 1200 && small == null){
                    // fields that nobody types in: messages at every side, and passwords
                    if(step < 6){
                        op = "@make";
                        k = 3;
                        m = step;
                    }else{
                        op = kind < 40 ? "@draw" : new String[]{"setText:w", "setText:w", "setMessageText:w", "setAlignment:a", "setAlignment:a", "setPasswordMode:z", "setPasswordCharacter:h", "setStyle:S", "getPrefHeight:"}[r.nextInt(9)];
                        on = objects.select(o -> o instanceof TextField).random(rand);
                        if(op.equals("setText:w") && kind < 85) text = "";
                    }
                }else if(aimed && typing && small == null){
                    text = aimedWords[r.nextInt(aimedWords.length)];
                    if(step < 3){
                        op = "@make";
                        k = 6;
                        m = 1 + step * 2;
                    }else if(step < 6){
                        op = "@low";
                        on = objects.select(o -> o instanceof TextArea).get(step - 3);
                    }else if(kind < 8 || !(focused instanceof TextArea)){
                        op = "@focus";
                        on = pick(o -> o instanceof TextArea);
                    }else if(kind < 60){
                        op = "@keyDown";
                        sx = kind < 54 ? r.nextInt(6) : r.nextInt(keyCodes.length);
                    }else if(kind < 66){
                        op = "@keys";
                        k = new int[]{0, 0, 2, 2, 5, 1}[r.nextInt(6)];
                    }else if(kind < 74){
                        op = kind < 71 ? "getCursorY:" : "getFirstLineShowing:";
                        on = focused;
                    }else if(kind < 91){
                        op = "@draw";
                    }else if(kind < 94){
                        op = "@typed";
                        sx = typedChars.charAt(r.nextInt(typedChars.length()));
                    }else{
                        op = "@text";
                        on = pick(o -> o instanceof TextArea);
                    }
                }else if(small != null){
                    op = "@grow";
                    on = small;
                }else if(step < 5 || kind < 4 && step < 80){
                    op = table ? "@into" : "@make";
                    k = table ? (step < 5 ? (script / 3 * 5 + step) % textFactories : r.nextInt(textFactories)) : typing ? 3 + r.nextInt(5) : dialogs ? (step < 3 ? 9 : r.nextInt(10)) : (script * 5 + step) % 10;
                }else if(kind < 9 || typing && !(focused instanceof TextField)){
                    op = "@focus";
                    on = pick(o -> o instanceof TextField && ((TextField)o).getScene() == scene);
                    if(on == null || r.nextInt(12) == 0) on = pick(o -> o instanceof Element && ((Element)o).getScene() == scene);
                }else if(kind < (typing ? 45 : 22)){
                    op = r.nextInt(5) < 2 ? "@typed" : r.nextInt(6) == 0 ? "@keyUp" : r.nextInt(5) == 0 ? "@keys" : "@keyDown";
                    sx = op.equals("@typed") ? typedChars.charAt(r.nextInt(typedChars.length())) : r.nextInt(keyCodes.length);
                }else if(kind < (typing ? 58 : 45)){
                    if(down == -1){
                        op = r.nextInt(4) == 0 ? "@mouseMoved" : "@touchDown";
                        m = r.nextInt(12) == 0 ? 1 : 0;
                        k = r.nextInt(12);
                        Element e = (Element)pick(o -> o instanceof Element && o != root && ((Element)o).getScene() == scene && !(o instanceof Leaf));
                        if(dialogs && r.nextInt(3) != 0) e = (Element)pick(o -> o instanceof Dialog && ((Dialog)o).getScene() == scene);
                        if(e == null) e = root;
                        Vec2 at = e.localToStageCoordinates(new Vec2(e.getWidth() * spot(), e.getHeight() * spot()));
                        sx = (int)at.x;
                        sy = (int)at.y;
                        if(op.equals("@touchDown")) down = m;
                    }else{
                        op = r.nextInt(2) == 0 ? "@touchUp" : "@touchDragged";
                        m = down;
                        // let go where it went down, it is a tap, and taps after each other select
                        if(r.nextInt(3) != 0){
                            sx += r.nextInt(81) - 40;
                            sy += r.nextInt(81) - 40;
                        }
                        k = 1;
                        if(op.equals("@touchUp")) down = -1;
                    }
                }else if(kind < 72){
                    op = r.nextInt(2) == 0 ? "@draw" : r.nextInt(5) == 0 ? "@timer" : "@act";
                }else if(kind < 84){
                    String[] all = dialogs ? new String[]{"@dialog", "@dialog", "@dialog", "@dialog", "@actions", "@resize", "@resize", "@scene", "@flag"}
                        : table && r.nextInt(3) != 0 ? new String[]{"@cell"}
                        : new String[]{"@listener", "@filter", "@validator", "@word", "@word", "@ime", "@clipboard", "@clipboard", "@continuous", "@useKeyboard", "@answer", "@answer", "@answer", "@prov", "@scene", "@groupText", "@groupText", "@wrongStyle", "@flag", "@styleCopy", "@dialog", "@resize"};
                    op = all[r.nextInt(all.length)];
                    if(List.of("@listener", "@filter", "@validator", "@word", "@ime").contains(op)) on = pick(o -> o instanceof TextField);
                    if(op.equals("@ime") && on != null && ((TextField)on).imeData == null && r.nextInt(2) == 0) op = "@word";
                    if(op.equals("@prov")) on = pick(o -> o instanceof Label);
                    if(op.equals("@wrongStyle")) on = pick(o -> o instanceof TextButton);
                    if(op.equals("@dialog")) on = pick(o -> o instanceof Dialog);
                    if(op.equals("@styleCopy")) k = r.nextInt(styles.size);
                    if(op.equals("@cell")){
                        k = r.nextInt(textCells);
                        on = pick(o -> o instanceof Element && ((Element)o).parent == root && ((Table)root).getCell((Element)o) != null);
                    }
                    if(on == null) op = "@flag";
                }else{
                    Seq<Class<?>> here = new Seq<>();
                    for(Class<?> c : calls.keySet()) if(objects.contains(c::isInstance)) here.add(c);
                    if(here.isEmpty()){
                        op = "@flag";
                    }else{
                        Class<?> of = here.get(r.nextInt(here.size));
                        on = pick(of::isInstance);
                        String[] all = calls.get(of);
                        op = all[r.nextInt(all.length)];
                    }
                }
                if(on == null) on = root;
                steps.add(step("script " + script + " step " + step + " ", op, on));
            }
            arc.util.Timer.instance().clear();
            out.add("[" + bits(product) + ", " + fonted + ", " + drawn + ", " + made + ", " + (script % 5 == 4) + ", " + (Core.bundle != null) + ", " + steps + ", " + script + "]");
        }
        ClickListener.visualPressedDuration = 0.1f;
        return out.toString();
    }
}
