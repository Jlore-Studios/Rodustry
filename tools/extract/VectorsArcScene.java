// Rodustry: original file (GPL-3.0).
// The arc lane's test vectors for Arc's scene graph (docs/LANES.md): what arc.scene and arc.util.viewport answer, written
// to RODUSTRY_OUT/vectors/scene.json, scene-actions.json, scene-classes.json and scene-style.json for tests/core/arc/scene. Run it alone:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsArcScene.java
//
// A float is its bits, an unsigned int, with every NaN Java's own.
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
import arc.scene.event.EventListener;
import arc.scene.ui.layout.*;
import arc.scene.utils.*;
import arc.struct.*;
import arc.util.*;
import arc.util.Timer;
import arc.util.viewport.*;
import org.junit.jupiter.api.*;

import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

public class VectorsArcScene{
    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);

        Application app = Core.app;
        Graphics graphics = Core.graphics;
        Input input = Core.input;
        Scene scene = Core.scene;
        Batch batch = Core.batch;
        GL20 gl = Core.gl, gl20 = Core.gl20;
        Core.app = new App();
        Core.graphics = new Screen();
        Core.batch = new Blank();
        Core.gl = Core.gl20 = new MockGL20();
        try{
            String text = "{\"viewports\": " + viewports() + ",\n\"scl\": " + scl() + ",\n\"scripts\": " + scripts() + "}\n";
            java.nio.file.Files.write(dir.resolve("scene.json"), text.getBytes(StandardCharsets.UTF_8));
            java.nio.file.Files.write(dir.resolve("scene-actions.json"), (ActionScripts.scripts() + "\n").getBytes(StandardCharsets.UTF_8));
            java.nio.file.Files.write(dir.resolve("scene-classes.json"), (classes() + "\n").getBytes(StandardCharsets.UTF_8));
            java.nio.file.Files.write(dir.resolve("scene-style.json"), (Styles.cases() + "\n").getBytes(StandardCharsets.UTF_8));
        }finally{
            Core.app = app;
            Core.graphics = graphics;
            Core.input = input;
            Core.scene = scene;
            Core.batch = batch;
            Core.gl = gl;
            Core.gl20 = gl20;
        }
    }

    static String str(String s){
        StringBuilder b = new StringBuilder("\"");
        for(char ch : s.toCharArray()){
            if(ch == '"' || ch == '\\') b.append('\\').append(ch);
            else if(ch < 0x20 || ch > 0x7e) b.append(String.format("\\u%04x", (int)ch));
            else b.append(ch);
        }
        return b.append('"').toString();
    }

    static StringJoiner list(){
        return new StringJoiner(",\n", "[\n", "\n]");
    }

    static StringJoiner inline(){
        return new StringJoiner(", ", "[", "]");
    }

    /** Floats' bits, apart by spaces. */
    static String bits(float... all){
        StringJoiner s = new StringJoiner(" ");
        for(float f : all) s.add(Long.toString(Float.floatToIntBits(f) & 0xffffffffL));
        return s.toString();
    }

    static String at(Vec2 v){
        return bits(v.x, v.y);
    }

    static class App extends MockApplication{
        ApplicationType type = ApplicationType.desktop;
        @Override public ApplicationType getType(){ return type; }
    }

    static StringJoiner log = new StringJoiner(";");

    static class Screen extends MockGraphics{
        int width = 800, height = 600;
        float density = 1f;
        @Override public int getWidth(){ return width; }
        @Override public int getHeight(){ return height; }
        @Override public int getBackBufferWidth(){ return width; }
        @Override public int getBackBufferHeight(){ return height; }
        @Override public float getDeltaTime(){ return 0.25f; }
        @Override public float getDensity(){ return density; }
        @Override public void requestRendering(){ log.add("render"); }
        @Override public void setSystemCursor(Cursor.SystemCursor cursor){ log.add("cursor " + cursor); }
    }

    /** A batch that draws nothing. */
    static class Blank extends Batch{
        @Override protected void draw(Texture texture, float[] vertices, int offset, int count){}
        @Override protected void draw(TextureRegion region, float x, float y, float originX, float originY, float width, float height, float rotation){}
        @Override protected void flush(){}
    }

    static class Pointer extends MockInput{
        long time = 1000000000L;
        boolean[] touched = new boolean[20];
        boolean held;
        int x, y;
        @Override public int mouseX(){ return x; }
        @Override public int mouseY(){ return y; }
        @Override public boolean isTouched(int pointer){ return touched[pointer]; }
        @Override public long getCurrentEventTime(){ return time; }
        @Override public boolean keyDown(KeyCode key){ return held; }
    }

    // Viewports

    static final String[] viewportNames = {"screen", "fit", "fill", "stretch", "extend", "extendMax", "bounded", "none"};

    static Viewport viewport(int kind, float w, float h, float maxW, float maxH){
        switch(kind){
            case 0:{
                ScreenViewport v = new ScreenViewport();
                v.setUnitsPerPixel(w / 100f);
                return v;
            }
            case 1: return new FitViewport(w, h);
            case 2: return new FillViewport(w, h);
            case 3: return new StretchViewport(w, h);
            case 4: return new ExtendViewport(w, h);
            case 5: return new ExtendViewport(w, h, maxW, maxH);
            case 6: return new ScalingViewport(Scaling.bounded, w, h);
            default: return new ScalingViewport(Scaling.none, w, h);
        }
    }

    static String viewports(){
        java.util.Random r = new java.util.Random(61);
        Screen screen = (Screen)Core.graphics;
        StringJoiner out = list();
        for(int i = 0; i < 160; i++){
            int kind = i % 8, sw = 1 + r.nextInt(2000), sh = 1 + r.nextInt(1500);
            float w = r.nextInt(3) == 0 ? 10 + r.nextInt(900) : 1 + r.nextFloat() * 900, h = 1 + r.nextFloat() * 900;
            float maxW = r.nextInt(3) == 0 ? 0 : w * (1 + r.nextFloat()), maxH = r.nextInt(3) == 0 ? 0 : h * (1 + r.nextFloat());
            boolean center = r.nextInt(3) != 0;
            screen.width = sw + r.nextInt(50);
            screen.height = sh + r.nextInt(50);
            float x = r.nextFloat() * 900 - 200, y = r.nextFloat() * 900 - 200, cx = r.nextFloat() * 300, cy = r.nextFloat() * 300;
            Viewport v = viewport(kind, w, h, maxW, maxH);
            v.getCamera().position.set(cx, cy);
            if(center) v.update(sw, sh, true);
            else v.update(sw, sh);
            Mat mat = new Mat().setToTranslation(cx, cy).rotate(i % 3 == 0 ? 0 : x).scale(1.5f, 0.75f);
            Rect scissor = new Rect();
            v.calculateScissors(mat, new Rect(cx, cy, w / 2, h / 3), scissor);
            out.add("[" + kind + ", " + sw + ", " + sh + ", " + screen.width + ", " + screen.height + ", " + center + ", " + String.join(", ", bits(w, h, maxW, maxH, x, y, cx, cy).split(" ")) + ", "
                + str(v.getScreenX() + " " + v.getScreenY() + " " + v.getScreenWidth() + " " + v.getScreenHeight() + " " + bits(v.getWorldWidth(), v.getWorldHeight(), v.getCamera().width, v.getCamera().height, v.getCamera().position.x, v.getCamera().position.y)
                + " " + v.getLeftGutterWidth() + " " + v.getRightGutterX() + " " + v.getRightGutterWidth() + " " + v.getBottomGutterHeight() + " " + v.getTopGutterY() + " " + v.getTopGutterHeight()
                + " " + at(v.unproject(new Vec2(x, y))) + " " + at(v.project(new Vec2(x, y))) + " " + at(v.toScreenCoordinates(new Vec2(x, y), mat)) + " " + bits(scissor.x, scissor.y, scissor.width, scissor.height)) + "]");
        }
        screen.width = 800;
        screen.height = 600;
        return out.toString();
    }

    static String scl(){
        java.util.Random r = new java.util.Random(62);
        StringJoiner out = list();
        for(int i = 0; i < 40; i++){
            boolean mobile = i % 4 != 0;
            ((App)Core.app).type = mobile ? Application.ApplicationType.android : i % 8 == 0 ? Application.ApplicationType.web : Application.ApplicationType.desktop;
            float density = r.nextFloat() * 5, addition = r.nextFloat() - 0.5f, product = 0.5f + r.nextInt(4) / 4f, amount = r.nextFloat() * 100;
            ((Screen)Core.graphics).density = density;
            Scl.setProduct(product);
            Scl.setAddition(addition);
            out.add("[" + mobile + ", " + String.join(", ", bits(density, addition, product, amount, Scl.scl(), Scl.scl(amount)).split(" ")) + "]");
        }
        ((App)Core.app).type = Application.ApplicationType.desktop;
        Scl.setProduct(1f);
        Scl.setAddition(0f);
        return out.toString();
    }

    // Scripts of calls on a scene

    static java.lang.reflect.Field field(Class<?> type, String name){
        try{
            java.lang.reflect.Field f = type.getDeclaredField(name);
            f.setAccessible(true);
            return f;
        }catch(Exception e){
            throw new RuntimeException(e);
        }
    }

    static final java.lang.reflect.Field widthField = field(Element.class, "width"), heightField = field(Element.class, "height"), alphaField = field(Element.class, "parentAlpha");

    /** What an element of a script does, and tells. */
    static String drawn(Element e){
        Mat t = Draw.trans();
        try{
            return "draw " + name(e) + " " + bits(e.x, e.y, alphaField.getFloat(e)) + " " + bits(t.val) + (e.parent == null ? "" : " " + bits(e.parent.x, e.parent.y));
        }catch(Exception ex){
            throw new RuntimeException(ex);
        }
    }

    static class Leaf extends Element implements Disableable{
        final int id;
        boolean disabled;
        Leaf(int id){ this.id = id; }
        @Override public void draw(){ log.add(drawn(this)); super.draw(); }
        @Override public void layout(){ log.add("layout " + id); }
        @Override protected void sizeChanged(){ log.add("size " + id); super.sizeChanged(); }
        @Override protected void rotationChanged(){ log.add("rotation " + id); }
        @Override public float getPrefWidth(){ return id * 11.5f; }
        @Override public float getPrefHeight(){ return id * 7.25f; }
        @Override public boolean isDisabled(){ return disabled; }
        @Override public void setDisabled(boolean disabled){ this.disabled = disabled; }
    }

    static class Branch extends Group{
        final int id;
        Branch(int id){ this.id = id; }
        @Override public void draw(){ log.add(drawn(this)); validate(); super.draw(); }
        @Override public void layout(){ log.add("layout " + id); }
        @Override protected void sizeChanged(){ log.add("size " + id); super.sizeChanged(); }
        @Override protected void childrenChanged(){ log.add("children " + id); }
        @Override public float getPrefWidth(){ return id * 31.5f; }
        @Override public float getPrefHeight(){ return id * 27.25f; }
    }

    static Element[] elements;
    static Element root;

    static String name(Element e){
        if(e == null) return "-";
        for(int i = 0; i < elements.length; i++) if(elements[i] == e) return i + "";
        return "?";
    }

    /** What a listener answers, and what it does to its event or its element. */
    static class Answer{
        final int id, kind;
        final boolean yes;
        final int does;
        Answer(int id, int kind, boolean yes, int does){
            this.id = id;
            this.kind = kind;
            this.yes = yes;
            this.does = does;
        }
        boolean tell(String what, SceneEvent e, Element other, int pointer, KeyCode key, float... values){
            log.add(id + " " + what + " " + (e == null ? "" : name(e.targetActor) + " " + name(e.listenerActor) + " " + e.capture + " " + e.handled) + " " + name(other) + " " + pointer + " " + (key == null ? "-" : key.ordinal() + "") + " " + bits(values));
            if(e != null && !what.equals("touchDown")){
                if(does == 1) e.stop();
                if(does == 2) e.cancel();
                if(does == 3 && e.listenerActor != null && e.listenerActor != root) e.listenerActor.remove();
            }else if(e != null && does == 1){
                e.stop();
            }
            return yes;
        }
    }

    static EventListener listener(Answer a, float interval){
        switch(a.kind){
            case 0: return new InputListener(){
                @Override public boolean touchDown(InputEvent e, float x, float y, int p, KeyCode b){ return a.tell("touchDown", e, null, p, b, x, y); }
                @Override public void touchUp(InputEvent e, float x, float y, int p, KeyCode b){ a.tell("touchUp " + e.isTouchFocusCancel(), e, null, p, b, x, y); }
                @Override public void touchDragged(InputEvent e, float x, float y, int p){ a.tell("touchDragged", e, null, p, null, x, y); }
                @Override public boolean mouseMoved(InputEvent e, float x, float y){ return a.tell("mouseMoved", e, null, 0, null, x, y); }
                @Override public void enter(InputEvent e, float x, float y, int p, Element from){ a.tell("enter", e, from, p, null, x, y); }
                @Override public void exit(InputEvent e, float x, float y, int p, Element to){ a.tell("exit", e, to, p, null, x, y); }
                @Override public boolean scrolled(InputEvent e, float x, float y, float ax, float ay){ return a.tell("scrolled", e, null, 0, null, x, y, ax, ay); }
                @Override public boolean keyDown(InputEvent e, KeyCode k){ return a.tell("keyDown", e, null, 0, k); }
                @Override public boolean keyUp(InputEvent e, KeyCode k){ return a.tell("keyUp", e, null, 0, k); }
                @Override public boolean keyTyped(InputEvent e, char c){ return a.tell("keyTyped " + (int)c, e, null, 0, null); }
            };
            case 1:{
                ClickListener click = a.yes ? new ClickListener(){
                    @Override public void clicked(InputEvent e, float x, float y){ a.tell("clicked " + getTapCount(), e, null, 0, null, x, y); }
                } : new ClickListener(null){
                    @Override public void clicked(InputEvent e, float x, float y){ a.tell("clicked " + getTapCount(), e, null, 0, null, x, y); }
                };
                click.setTapCountInterval(interval);
                return click;
            }
            case 2: return a.yes ? new HandCursorListener() : new HandCursorListener(() -> a.does != 1, a.does == 2);
            case 3: return new IbeamCursorListener();
            case 4: return new FocusListener(){
                @Override public void keyboardFocusChanged(FocusEvent e, Element element, boolean focused){ log.add(e.type + ""); a.tell("keyboard " + focused, e, e.relatedActor, 0, null); }
                @Override public void scrollFocusChanged(FocusEvent e, Element element, boolean focused){ log.add(e.type + ""); a.tell("scroll " + focused, e, e.relatedActor, 0, null); }
            };
            case 5: return new ChangeListener(){
                @Override public void changed(ChangeEvent e, Element actor){ a.tell("changed", e, actor, 0, null); }
            };
            case 6: return new VisibilityListener(){
                @Override public boolean shown(){ return a.tell("shown", null, null, 0, null); }
                @Override public boolean hidden(){ return a.tell("hidden", null, null, 0, null); }
            };
            case 7: return new ResizeListener(){
                @Override public void resized(){ a.tell("resized", null, null, 0, null); }
            };
            case 8: return new DragListener(){
                @Override public void dragStart(InputEvent e, float x, float y, int p){ a.tell("dragStart", null, null, p, null, x, y, getDeltaX(), getDeltaY()); }
                @Override public void drag(InputEvent e, float x, float y, int p){ a.tell("drag", null, null, p, null, x, y, getDeltaX(), getDeltaY()); }
                @Override public void dragStop(InputEvent e, float x, float y, int p){ a.tell("dragStop", null, null, p, null, x, y, getDeltaX(), getDeltaY()); }
            };
            default: return new ElementGestureListener(20, 1000000f, 1000000f, 0.15f){
                @Override public void touchDown(InputEvent e, float x, float y, int p, KeyCode b){ a.tell("touchDown", e, getTouchDownTarget(), p, b, x, y); }
                @Override public void touchUp(InputEvent e, float x, float y, int p, KeyCode b){ a.tell("touchUp", e, null, p, b, x, y); }
                @Override public void tap(InputEvent e, float x, float y, int count, KeyCode b){ a.tell("tap", null, null, count, b, x, y); }
                @Override public boolean longPress(Element actor, float x, float y){ return a.tell("longPress", null, actor, 0, null, x, y); }
                @Override public void fling(InputEvent e, float x, float y, KeyCode b){ a.tell("fling", null, null, 0, b, x, y); }
                @Override public void pan(InputEvent e, float x, float y, float dx, float dy){ a.tell("pan", null, null, 0, null, x, y, dx, dy); }
                @Override public void zoom(InputEvent e, float initial, float distance){ a.tell("zoom", null, null, 0, null, initial, distance); }
                @Override public void pinch(InputEvent e, Vec2 i1, Vec2 i2, Vec2 p1, Vec2 p2){ a.tell("pinch", null, null, 0, null, i1.x, i1.y, i2.x, i2.y, p1.x, p1.y, p2.x, p2.y); }
            };
        }
    }

    /** What a listener keeps, of the kinds that keep something. */
    static String kept(EventListener l) throws Exception{
        if(l instanceof ClickListener){
            ClickListener c = (ClickListener)l;
            return field(ClickListener.class, "overAny").getBoolean(c) + " " + c.isPressed() + " " + c.isOver() + " " + c.isVisualPressed() + " " + c.inTapSquare() + " " + c.inTapSquare(3, 4) + " " + c.getTapCount() + " " + c.getPressedPointer() + " " + (c.getPressedButton() == null ? "-" : c.getPressedButton().ordinal() + "")
                + " " + (c.getButton() == null ? "-" : c.getButton().ordinal() + "") + " " + bits(c.getTouchDownX(), c.getTouchDownY(), c.getTapSquareSize());
        }
        if(l instanceof DragListener){
            DragListener d = (DragListener)l;
            return d.isDragging() + " " + d.getButton() + " " + bits(d.getTouchDownX(), d.getTouchDownY(), d.getStageTouchDownX(), d.getStageTouchDownY(), d.getDeltaX(), d.getDeltaY(), d.getTapSquareSize());
        }
        return "";
    }

    static class Count extends Action{
        final int id;
        int left;
        final int does;
        Count(int id, int left, int does){
            this.id = id;
            this.left = left;
            this.does = does;
        }
        @Override public boolean act(float delta){
            log.add("act " + id + " " + left + " " + name(actor) + " " + name(target) + " " + bits(delta));
            if(does == 1 && actor != null) actor.clearActions();
            if(does == 2 && actor != null) actor.removeAction(this);
            if(does == 3 && actor != null && actor.getActions().size < 6) actor.addAction(new Count(id + 100, 1, 0));
            return --left <= 0;
        }
        @Override public void restart(){ log.add("restart " + id); }
    }

    static final arc.util.pooling.Pool<Action> pool = new arc.util.pooling.Pool<Action>(){
        @Override protected Action newObject(){ return null; }
        @Override public void free(Action action){
            log.add("free " + ((Count)action).id);
            action.reset();
        }
    };

    static final String[] ops = {
        "add", "add", "add", "addAt", "addBefore", "addAfter", "removeChild", "removeKeep", "remove", "clearChildren", "swapInt", "swapInt", "swapInt", "swap", "setZIndex", "toFront", "toBack",
        "setPosition", "setPosition", "setPositionAlign", "moveBy", "setWidth", "setHeight", "setSize", "setSize", "setSizeOne", "sizeBy", "sizeByOne", "setBounds", "setBounds", "setBounds", "setOrigin", "setOriginAlign", "setScale", "setScaleOne", "scaleBy", "scaleByOne",
        "setRotation", "setRotationOrigin", "rotateBy", "setColor", "setColorOf", "setTranslation", "getAligned", "sizes",
        "localToStage", "stageToLocal", "screenToLocal", "localToParent", "parentToLocal", "localToAscendant", "localToDescendant", "stageToScreen", "toScreen",
        "hit", "sceneHit", "hasMouse", "relations", "validate", "invalidateHierarchy", "pack", "fillParent", "layoutEnabled", "keepInStage",
        "visible", "visibleProv", "touchable", "touchableProv", "update", "cullable", "cullingArea", "transform", "disabled",
        "find", "findVisible", "findBoolf", "forEach", "toString", "fillRect",
        "addListener", "addListener", "addListener", "addListener", "addCaptureListener", "removeListener", "removeCaptureListener", "clearListeners", "helper", "helper", "fireClick", "change", "fireVisibility", "fireResize", "kept", "kept", "clickCancel", "drag", "drag", "drag",
        "addAction", "addAction", "removeAction", "clearActions", "sceneAction",
        "touchDown", "touchDown", "touchDown", "touchDown", "touchDragged", "touchDragged", "touchDragged", "touchUp", "touchUp", "touchUp", "mouseMoved", "mouseMoved", "scrolled", "keyDown", "keyUp", "keyTyped",
        "keyboardFocus", "keyboardFocus", "keyboardFocusNone", "scrollFocus", "scrollFocus", "scrollFocusNone", "request", "unfocus", "unfocusAll", "cancelTouchFocus", "cancelTouchFocusAll", "cancelTouchFocusExcept", "removeTouchFocus", "removeTouchFocus", "rootTouch",
        "act", "act", "act", "act", "draw", "draw", "margins", "resize", "viewport", "clip", "clear", "app", "requestRendering",
    };

    static final int[] aligns = {Align.center, Align.left, Align.right, Align.top, Align.bottom, Align.topLeft, Align.topRight, Align.bottomLeft, Align.bottomRight};
    static final KeyCode[] buttons = {KeyCode.mouseLeft, KeyCode.mouseLeft, KeyCode.mouseLeft, KeyCode.mouseRight};
    static final Touchable[] touchables = {Touchable.enabled, Touchable.enabled, Touchable.childrenOnly, Touchable.disabled};

    static Scene scene;
    static final Seq<EventListener> listeners = new Seq<>();
    static final Seq<Action> actions = new Seq<>();

    static Object op(String op, int i, int j, int n, float a, float b, float c, float d, boolean x) throws Exception{
        Element e = elements[i], f = elements[j];
        // the first five are groups
        Group g = (Group)elements[i % 5];
        Pointer pointer = (Pointer)Core.input;
        int sx = (int)a, sy = (int)b;
        EventListener l = listeners.isEmpty() ? null : listeners.get(n % listeners.size);
        switch(op){
            case "add":
            case "addAt":
            case "addBefore":
            case "addAfter":
                if(f == root || g.isDescendantOf(f)) return "loop";
                if(op.equals("add")) g.addChild(f);
                else if(op.equals("addAt")) g.addChildAt(n, f);
                else if(!g.hasChildren() || g.getChildren().first() == f) return "none";
                else if(g.getChildren().get(n % g.getChildren().size) == f) return "same";
                else if(op.equals("addBefore")) g.addChildBefore(g.getChildren().get(n % g.getChildren().size), f);
                else g.addChildAfter(g.getChildren().get(n % g.getChildren().size), f);
                return null;
            case "removeChild": return g.removeChild(f);
            case "removeKeep": return g.removeChild(f, false);
            case "remove": return e.remove();
            case "clearChildren": if(n < 3) g.clearChildren(); return null;
            case "swapInt": return g.swapActor(n - 1, j - 1);
            case "swap": return x && g.hasChildren() ? g.swapActor(g.getChildren().get(n % g.getChildren().size), g.getChildren().get(j % g.getChildren().size)) : g.swapActor(e, f);
            case "setZIndex": e.setZIndex(n - 1); return e.getZIndex();
            case "toFront": e.toFront(); return null;
            case "toBack": e.toBack(); return null;
            case "setPosition": e.setPosition(a, b); return null;
            case "setPositionAlign": e.setPosition(a, b, aligns[n]); return null;
            case "moveBy": e.moveBy(x ? 0 : a, b); return null;
            case "setWidth": e.setWidth(a); return null;
            case "setHeight": e.setHeight(b); return null;
            case "setSize": e.setSize(a, b); return null;
            case "setSizeOne": e.setSize(a); return null;
            case "sizeBy": e.sizeBy(x ? 0 : c, d); return null;
            case "sizeByOne": e.sizeBy(x ? 0 : c); return null;
            case "setBounds": e.setBounds(c * 40, d * 40, a, b); return null;
            case "setOrigin": e.setOrigin(c * 9, d * 9); return null;
            case "setOriginAlign": e.setOrigin(aligns[n]); return null;
            case "setScale": e.setScale(c, d); return null;
            case "setScaleOne": e.setScale(x ? 1 : c); return null;
            case "scaleBy": e.scaleBy(c / 3, d / 3); return null;
            case "scaleByOne": e.scaleBy(c / 3); return null;
            case "setRotation": e.setRotation(x ? 0 : a); return null;
            case "setRotationOrigin": e.setRotationOrigin(x ? 0 : a, aligns[n]); return null;
            case "rotateBy": e.rotateBy(x ? 0 : b); return e.getRotation();
            case "setColor": e.setColor(a / 800, b / 600, c, d); return bits(e.color.r, e.color.g, e.color.b, e.color.a);
            case "setColorOf": e.setColor(f.color); return null;
            case "setTranslation": e.setTranslation(x ? 0 : c * 5, x ? 0 : d * 5); return null;
            case "getAligned": return bits(e.getX(aligns[n]), e.getY(aligns[n]), e.getTop(), e.getRight());
            case "sizes": return bits(e.getWidth(), e.getHeight(), e.getMinWidth(), e.getMinHeight(), e.getPrefWidth(), e.getPrefHeight(), e.getMaxWidth(), e.getMaxHeight());
            case "localToStage": return at(e.localToStageCoordinates(new Vec2(a, b)));
            case "stageToLocal": return at(e.stageToLocalCoordinates(new Vec2(a, b)));
            case "screenToLocal": return at(e.screenToLocalCoordinates(new Vec2(a, b)));
            case "localToParent": return at(e.localToParentCoordinates(new Vec2(a, b)));
            case "parentToLocal": return at(e.parentToLocalCoordinates(new Vec2(a, b)));
            case "localToAscendant": return at(e.localToAscendantCoordinates(f, new Vec2(a, b)));
            case "localToDescendant":
                if(f != g && f.hasParent() && !f.isDescendantOf(g)) return "none";
                if(f == g) return "self";
                return at(g.localToDescendantCoordinates(f, new Vec2(a, b)));
            case "stageToScreen": return at(scene.stageToScreenCoordinates(new Vec2(a, b)));
            case "toScreen": return at(scene.toScreenCoordinates(new Vec2(a, b), new Mat().setToRotation(c * 90)));
            case "hit": return name(e.hit(a, b, x));
            case "sceneHit": return name(scene.hit(a, b, x));
            case "hasMouse":
                pointer.x = sx;
                pointer.y = sy;
                return e.hasMouse() + " " + scene.hasMouse() + " " + scene.hasMouse(a, b) + " " + name(scene.getHoverElement()) + " " + e.hasKeyboard() + " " + e.hasScroll() + " " + scene.hasKeyboard() + " " + scene.hasScroll() + " " + scene.hasField() + " " + scene.hasDialog() + " " + (scene.getDialog() == null);
            case "relations": return e.isDescendantOf(f) + " " + e.isAscendantOf(f) + " " + e.isDescendantOf(o -> o.name.equals("n" + n)) + " " + e.hasParent() + " " + e.isTouchable() + " " + (e.getScene() == scene) + " " + g.hasChildren() + " " + g.isTransform() + " " + e.hasActions();
            case "validate": e.validate(); return null;
            case "invalidateHierarchy": e.invalidateHierarchy(); return null;
            case "pack": e.pack(); return null;
            case "fillParent": e.setFillParent(x && e != root); return null;
            case "layoutEnabled": e.setLayoutEnabled(x); return null;
            case "keepInStage": e.keepInStage(); return null;
            case "visible": e.visible = x; return null;
            case "visibleProv": e.visible(n < 4 || e == root ? null : () -> { log.add("visible " + i); return n < 8; }); return null;
            case "touchable": e.touchable = touchables[n % 4]; return null;
            case "touchableProv": e.touchable(n < 4 ? null : () -> { log.add("touchable " + i); return touchables[n % 4]; }); return null;
            case "update": return e.update(n < 4 ? null : () -> log.add("update " + i)) == e;
            case "cullable": e.cullable = x; return null;
            case "cullingArea": g.setCullingArea(n < 5 ? null : new Rect(c * 40, d * 40, Math.abs(a) / 5, Math.abs(b) / 5)); return (g.getCullingArea() == null) + "";
            case "transform": g.setTransform(x); return null;
            case "disabled": if(e instanceof Leaf) ((Leaf)e).setDisabled(n < 3); return null;
            case "find": return name(scene.find("n" + n)) + " " + name(g.find("n" + j));
            case "findVisible": return name(scene.findVisible("n" + n)) + " " + name(g.findVisible("n" + j));
            case "findBoolf": return name(scene.find(o -> o.x > a)) + " " + name(g.find((Element o) -> o.name.equals("n" + j)));
            case "forEach":{
                StringJoiner s = new StringJoiner(" ");
                g.forEach(o -> s.add(name(o)));
                return s.toString();
            }
            case "toString": return e.toString();
            case "fillRect":{
                Element filled = g.fill((rx, ry, rw, rh) -> log.add("rect " + bits(rx, ry, rw, rh)));
                scene.draw();
                filled.name = "filled";
                String s = filled.touchable + " " + filled.fillParent + " " + g.getChildren().size;
                filled.remove();
                return s;
            }
            case "addListener":
            case "addCaptureListener":{
                int kind = n < 3 ? 0 : n < 5 ? 1 : j % 8 + 2;
                EventListener made = listener(new Answer(listeners.size, kind, x, (int)(Math.abs(a) * 7) % 8), b > 300 ? 1000000000f : -1f);
                boolean added = op.equals("addListener") ? e.addListener(made) : e.addCaptureListener(made);
                listeners.add(made);
                return added + " " + (op.equals("addListener") ? e.addListener(made) : e.addCaptureListener(made)) + " " + kind + " " + e.getListeners().size + " " + e.getCaptureListeners().size;
            }
            case "removeListener": return l == null ? "none" : e.removeListener(l) + "";
            case "removeCaptureListener": return l == null ? "none" : e.removeCaptureListener(l) + "";
            case "clearListeners": if(n < 3) e.clearListeners(); return null;
            case "helper":
                switch(n){
                    case 0: e.dragged((dx, dy) -> log.add("dragged " + bits(dx, dy))); return null;
                    case 1:
                        e.scrolled(s -> log.add("scrolled " + bits(s)));
                        scene.setScrollFocus(e);
                        return scene.scrolled(c, d);
                    case 2: e.keyDown(KeyCode.a, () -> log.add("key a")); return null;
                    case 3: e.keyDown(k -> log.add("key " + k.ordinal())); return null;
                    case 4: listeners.add(e.clicked(() -> log.add("clicked " + i))); return null;
                    case 5: listeners.add(e.clicked(x ? KeyCode.mouseRight : null, () -> log.add("clicked button " + i))); return null;
                    case 6: listeners.add(e.clicked(t -> t.setTapSquareSize(a), t -> log.add("clicked runner " + bits(t.getTapSquareSize())))); return null;
                    case 7: listeners.add(e.tapped(() -> log.add("tapped " + i))); return null;
                    case 8:
                        e.hovered(() -> log.add("hovered " + i));
                        e.exited(() -> log.add("exited " + i));
                        e.released(() -> log.add("released " + i));
                        e.changed(() -> log.add("changed " + i));
                        return null;
                }
            case "fireClick": e.fireClick(); return null;
            case "change": e.change(); return null;
            case "fireVisibility": return e.fire(x ? new VisibilityEvent() : new VisibilityEvent(true));
            case "fireResize": return e.fire(new SceneResizeEvent());
            case "kept": return l == null ? "none" : kept(l);
            case "clickCancel": if(l instanceof ClickListener) ((ClickListener)l).cancel(); return null;
            case "drag":{
                // what upstream never calls: the button's an int
                DragListener drag = null;
                for(EventListener o : listeners) if(o instanceof DragListener) drag = (DragListener)o;
                if(drag == null){
                    listeners.add(drag = (DragListener)listener(new Answer(listeners.size, 8, x, 0), -1f));
                    e.addListener(drag);
                }
                InputEvent event = new InputEvent();
                event.stageX = a;
                event.stageY = b;
                String s = "";
                for(int q = 0; q < 8; q++){
                    int m = (n + q * (j + 1)) % 9;
                    float dx = q % 3 == 1 ? -c * 9 : c * 9, dy = q % 4 == 1 ? -d * 9 : d;
                    if(m < 3) s += drag.touchDown(event, dx, dy, j / 6, m - 1) + " ";
                    else if(m < 6) drag.touchDragged(event, dy, dx, j / 6);
                    else if(m < 8) drag.touchUp(event, dx, dy, j / 6, 0);
                    else drag.setButton(j - 1);
                    s += kept(drag) + " ";
                }
                return s;
            }
            case "addAction":{
                Count action = new Count(actions.size, n % 3, j % 5);
                if(x) action.setPool(pool);
                actions.add(action);
                e.addAction(action);
                return e.getActions().size + " " + action + " " + (action.getPool() == null) + " " + name(action.getActor());
            }
            case "removeAction": if(actions.any()) e.removeAction(actions.get(n % actions.size)); return null;
            case "clearActions": e.clearActions(); return null;
            case "sceneAction": actions.add(new Count(actions.size, 1, 0)); scene.addAction(actions.peek()); return null;
            case "touchDown":
                pointer.touched[n % 2] = true;
                pointer.held = j != 0;
                pointer.time += j * 20000000L;
                return scene.touchDown(sx, sy, n % 2, buttons[j % 4]);
            case "touchDragged":
                pointer.time += j * 20000000L;
                return scene.touchDragged(sx, sy, n % 2);
            case "touchUp":
                pointer.touched[n % 2] = false;
                pointer.time += j * 20000000L;
                return scene.touchUp(sx, sy, n % 2, buttons[j % 4]);
            case "mouseMoved": return scene.mouseMoved(sx, sy);
            case "scrolled": return scene.scrolled(c, d);
            case "keyDown": return scene.keyDown(x ? KeyCode.a : KeyCode.b);
            case "keyUp": return scene.keyUp(x ? KeyCode.a : KeyCode.b);
            case "keyTyped": return scene.keyTyped((char)(60 + n));
            case "keyboardFocus": return scene.setKeyboardFocus(e);
            case "keyboardFocusNone": return scene.setKeyboardFocus(null);
            case "scrollFocus": return scene.setScrollFocus(e);
            case "scrollFocusNone": return scene.setScrollFocus(null);
            case "request": e.requestKeyboard(); f.requestScroll(); return null;
            case "unfocus": scene.unfocus(e); return null;
            case "unfocusAll": scene.unfocusAll(); return null;
            case "cancelTouchFocus": scene.cancelTouchFocus(e); return null;
            case "cancelTouchFocusAll": scene.cancelTouchFocus(); return null;
            case "cancelTouchFocusExcept": scene.cancelTouchFocusExcept(l, e); return null;
            case "removeTouchFocus": {
                SnapshotSeq<?> focuses = (SnapshotSeq<?>)field(Scene.class, "touchFocuses").get(scene);
                if(focuses.isEmpty()) return "none";
                // one there is, or all of it but one part
                Object focus = focuses.get(n % focuses.size);
                EventListener listener = (EventListener)field(touchFocus, "listener").get(focus);
                Element listenerActor = (Element)field(touchFocus, "listenerActor").get(focus), target = (Element)field(touchFocus, "target").get(focus);
                int pointerOf = field(touchFocus, "pointer").getInt(focus);
                KeyCode button = (KeyCode)field(touchFocus, "button").get(focus);
                scene.removeTouchFocus(j == 1 ? null : listener, j == 2 ? null : listenerActor, j == 3 ? null : target, j == 4 ? 7 : pointerOf, j == 5 ? KeyCode.unknown : button);
                return focuses.size;
            }
            case "rootTouch":{
                Touchable before = root.touchable;
                root.touchable = Touchable.enabled;
                boolean handled = scene.touchDown(sx, sy, 0, buttons[j % 4]);
                root.touchable = before;
                return handled;
            }
            case "act": if(x) scene.act(c); else scene.act(); return null;
            case "draw": scene.draw(); return at(new Vec2(scene.getCamera().position)) + " " + bits(Draw.proj().val);
            case "margins":
                scene.marginLeft = n < 5 ? 0 : c * 10;
                scene.marginRight = n < 5 ? 0 : d * 10;
                scene.marginTop = n < 5 ? 0 : a / 10;
                scene.marginBottom = n < 5 ? 0 : b / 10;
                return bits(root.getWidth(), root.getHeight());
            case "resize":
                ((Screen)Core.graphics).width = 300 + j * 90;
                ((Screen)Core.graphics).height = 200 + n * 70;
                scene.resize(Core.graphics.getWidth(), Core.graphics.getHeight());
                return bits(scene.getWidth(), scene.getHeight());
            case "viewport":
                scene.setViewport(viewport(n < 5 ? 0 : n - 1, 100 + j * 80, 90 + i * 60, 1500, 1200));
                scene.getViewport().update(Core.graphics.getWidth(), Core.graphics.getHeight(), x);
                return null;
            case "clip":{
                if(e.getScene() == null) return "none";
                boolean clipped = x ? e.clipBegin() : e.clipBegin(c * 10, d * 10, a, b);
                if(!clipped) return "false";
                Rect rect = ScissorStack.peek();
                String s = bits(rect.x, rect.y, rect.width, rect.height);
                Rect inner = new Rect();
                boolean again = f.getScene() != null && f.clipBegin();
                if(again){
                    inner.set(ScissorStack.peek());
                    f.clipEnd();
                }
                e.clipEnd();
                return s + " " + again + " " + bits(inner.x, inner.y, inner.width, inner.height);
            }
            case "clear": if(n == 0) scene.clear(); else if(n < 3) e.clear(); return null;
            case "app": ((App)Core.app).type = x ? Application.ApplicationType.desktop : Application.ApplicationType.android; return null;
            case "requestRendering": scene.setActionsRequestRendering(x); return scene.getActionsRequestRendering();
        }
        throw new IllegalArgumentException(op);
    }

    /** Scene's, which is private. */
    static final Class<?> touchFocus = Scene.class.getDeclaredClasses()[0];

    /** How many objects each pool has free. */
    static String free() throws Exception{
        StringJoiner s = new StringJoiner(" ");
        ObjectMap<?, ?> pools = (ObjectMap<?, ?>)field(arc.util.pooling.Pools.class, "typePools").get(null);
        for(Class<?> type : new Class<?>[]{InputEvent.class, FocusListener.FocusEvent.class, touchFocus}){
            Object pool = ((ObjectMap)pools).get(type);
            s.add((pool == null ? 0 : ((arc.util.pooling.Pool<?>)pool).getFree()) + "");
        }
        return s.toString();
    }

    static final String[] drawing = {"setTranslation", "setTranslation", "cullingArea", "cullingArea", "transform", "transform", "setColor", "setScale", "setRotation", "setOrigin", "setPosition", "setSize", "draw", "draw", "draw", "draw"};

    /** What an element is, for a script to tell when it changes. */
    static String state(Element e) throws Exception{
        String s = bits(e.x, e.y, widthField.getFloat(e), heightField.getFloat(e), e.originX, e.originY, e.scaleX, e.scaleY, e.rotation, e.translation.x, e.translation.y, alphaField.getFloat(e))
            + " " + e.visible + " " + e.touchable + " " + e.needsLayout() + " " + name(e.parent) + " " + e.getZIndex() + " " + (e.getScene() != null) + " " + e.getActions().size;
        if(e instanceof Group){
            s += " [";
            for(Element child : ((Group)e).getChildren()) s += " " + name(child);
            s += " ]";
        }
        return s;
    }

    static String scripts() throws Exception{
        java.util.Random r = new java.util.Random(63);
        java.lang.reflect.Field task = field(GestureDetector.class, "longPressTask");
        StringJoiner out = list();
        for(int script = 0; script < 90; script++){
            Core.input = new Pointer();
            ((App)Core.app).type = Application.ApplicationType.desktop;
            ((Screen)Core.graphics).width = 800;
            ((Screen)Core.graphics).height = 600;
            Core.graphics.restoreCursor();
            Draw.trans(new Mat());
            // a press shows for good, or never
            ClickListener.visualPressedDuration = script % 2 == 0 ? 1000000f : -1000000f;
            ClickListener.clicked = () -> log.add("click");
            log = new StringJoiner(";");
            listeners.clear();
            actions.clear();
            Core.scene = scene = script % 5 == 4 ? new Scene(viewport(4, 500, 400, 0, 0)) : new Scene();
            if(script % 5 == 4) scene.getViewport().update(800, 600, true);
            root = scene.root;
            elements = new Element[]{root, new Branch(1), new Branch(2), new Branch(3), new Branch(4), new Leaf(5), new Leaf(6), new Leaf(7), new Leaf(8)};
            String[] states = new String[elements.length];
            for(int i = 0; i < elements.length; i++){
                elements[i].name = "n" + i;
                states[i] = state(elements[i]);
            }
            ((ObjectMap<?, ?>)field(arc.util.pooling.Pools.class, "typePools").get(null)).clear();
            String freed = free();
            StringJoiner steps = list();
            // a third are gentle: nothing turns, scales or hides, so that most input lands
            boolean gentle = script % 3 != 0;
            float lastX = 400, lastY = 300;
            for(int k = 0; k < 170; k++){
                String op = k < 8 ? "add" : k < 17 ? "setBounds" : k < 26 ? "addListener" : ops[r.nextInt(ops.length)];
                int i = k < 8 ? Math.max(0, k < 4 ? 0 : r.nextInt(5)) : k < 17 ? k - 8 : r.nextInt(9), j = k < 8 ? k + 1 : r.nextInt(9), n = r.nextInt(9);
                float a = r.nextInt(12) == 0 ? -20 : r.nextFloat() * 800, b = r.nextInt(12) == 0 ? 0 : r.nextFloat() * 600, c = r.nextFloat() * 4 - 1, d = r.nextFloat() * 4 - 1;
                boolean x = r.nextBoolean();
                if(k < 17 && k >= 8) a = Math.max(a, 200);
                if(gentle && (op.contains("cale") || op.contains("otat") || op.equals("clear") || op.equals("clearChildren") || op.contains("isible") || op.equals("viewport") || op.contains("remove") || op.contains("ranslation") || (op.startsWith("touchable") && n % 4 > 1))) op = "finger";
                // a finger or the mouse, doing what it can do next, near where it was
                if(op.equals("finger") || (gentle && k >= 26 && r.nextInt(3) == 0)){
                    boolean down = ((Pointer)Core.input).touched[0];
                    int next = r.nextInt(5);
                    op = down ? next < 2 ? "touchUp" : "touchDragged" : next < 4 ? "touchDown" : "mouseMoved";
                    j = next == 0 ? 3 : r.nextInt(3);
                    n = r.nextInt(5) == 0 ? 1 : 0;
                    if(down || r.nextInt(3) == 0){
                        a = lastX + (r.nextFloat() - 0.5f) * (r.nextInt(3) == 0 ? 90 : 9);
                        b = lastY + (r.nextFloat() - 0.5f) * (r.nextInt(3) == 0 ? 90 : 9);
                    }
                    lastX = a;
                    lastY = b;
                }
                // the others draw a lot, moved, turned, culled and through see-through parents
                if(!gentle && k >= 26 && r.nextInt(3) == 0) op = drawing[r.nextInt(drawing.length)];
                // whole numbers, so that edges meet
                if(r.nextInt(4) == 0){
                    a = (int)(a / 50) * 50;
                    b = (int)(b / 50) * 50;
                    c = Math.round(c);
                    d = Math.round(d);
                }
                log = new StringJoiner(";");
                String result;
                try{
                    Object v = op(op, i, j, n, a, b, c, d, x);
                    result = v == null ? "" : v instanceof Float ? bits((Float)v) : v.toString();
                }catch(IllegalArgumentException t){
                    result = "IllegalArgumentException: " + t.getMessage();
                }
                StringJoiner changed = inline();
                for(int at = 0; at < elements.length; at++){
                    String now = state(elements[at]);
                    if(!now.equals(states[at])){
                        states[at] = now;
                        changed.add(str(at + ": " + now));
                    }
                }
                if(!freed.equals(free())) changed.add(str("free: " + (freed = free())));
                steps.add("[" + str(op) + ", " + i + ", " + j + ", " + n + ", " + String.join(", ", bits(a, b, c, d).split(" ")) + ", " + x + ", " + str(result) + ", " + str(log.toString()) + ", " + changed + "]");
            }
            for(EventListener l : listeners) if(l instanceof ElementGestureListener) ((Timer.Task)task.get(((ElementGestureListener)l).getGestureDetector())).cancel();
            out.add(steps.toString());
        }
        ClickListener.visualPressedDuration = 0.1f;
        ClickListener.clicked = () -> {};
        return out.toString();
    }

    /** Scripts of actions: trees of them, built at random, acting on a few elements. */
    static class ActionScripts{
        static final Interp[] interps = {null, Interp.linear, Interp.smooth, Interp.pow2In, Interp.exp5Out, Interp.bounce, Interp.swing};
        static final String[] leaves = {"moveTo", "moveToAligned", "moveBy", "translateTo", "translateBy", "sizeTo", "sizeBy", "scaleTo", "scaleBy", "rotateTo", "rotateBy", "color", "alpha", "fadeOut", "fadeIn",
            "show", "hide", "visible", "touchable", "remove", "delay", "run", "run", "run", "layout", "addListener", "removeListener", "originCenter", "float", "int", "rotateShort", "scaleToOne", "scaleByOne", "removeAction", "removeAction", "tell", "tell"};
        static final String[] branches = {"addAction", "delayed", "timeScale", "sequence", "sequence", "parallel", "parallel", "repeat", "repeat", "forever", "after"};
        static final Class<?>[] types = {AddAction.class, AddListenerAction.class, AfterAction.class, AlphaAction.class, ColorAction.class, DelayAction.class, LayoutAction.class, MoveByAction.class, MoveToAction.class, ParallelAction.class,
            RemoveAction.class, RemoveActorAction.class, RemoveListenerAction.class, RepeatAction.class, RotateByAction.class, RotateToAction.class, RunnableAction.class, ScaleByAction.class, ScaleToAction.class, SequenceAction.class, SizeByAction.class,
            SizeToAction.class, TimeScaleAction.class, TouchableAction.class, TranslateByAction.class, VisibleAction.class};

        static final java.util.Random r = new java.util.Random(64);
        /** Every action made, in the order they are finished. */
        static final Seq<Action> made = new Seq<>();
        static final EventListener[] heard = {e -> false, e -> false};

        static String bit(float f){
            return bits(f);
        }

        /** An action's tree and, in json, how to build it: [name, floats, ints, children]. */
        static Action build(int depth, boolean repeated, StringJoiner json){
            boolean leaf = depth == 0 || r.nextInt(5) < 2;
            String kind = leaf ? leaves[r.nextInt(leaves.length)] : branches[r.nextInt(branches.length)];
            // added twice, an action would be freed twice
            if(repeated && kind.equals("addAction")) kind = "sequence";
            float a = r.nextFloat() * 200 - 50, b = r.nextFloat() * 200 - 50, c = r.nextFloat(), d = r.nextInt(5) == 0 ? 0 : r.nextFloat() * 2;
            if(r.nextInt(4) == 0) d = r.nextInt(3) * 0.5f;
            // how many of the duration and the interpolation are given
            int given = r.nextInt(3), interp = r.nextInt(interps.length), n = r.nextInt(9), on = r.nextInt(6);
            Interp in = interps[interp];
            StringJoiner children = inline();
            Action[] sub = new Action[leaf ? 0 : kind.equals("sequence") || kind.equals("parallel") ? r.nextInt(7) : 1];
            for(int i = 0; i < sub.length; i++) sub[i] = build(depth - 1, repeated || kind.equals("repeat") || kind.equals("forever"), children);
            Element target = on < 3 ? elements[on] : null;
            json.add("[" + str(kind) + ", " + bit(a) + ", " + bit(b) + ", " + bit(c) + ", " + bit(d) + ", " + given + ", " + interp + ", " + n + ", " + on + ", " + children + "]");
            Action out = make(kind, a, b, c, d, given, in, n, target, sub);
            made.add(out);
            return out;
        }

        static Action make(String kind, float a, float b, float c, float d, int given, Interp in, int n, Element target, Action[] sub){
            int id = made.size;
            switch(kind){
                case "moveTo": return given == 0 ? Actions.moveTo(a, b) : given == 1 ? Actions.moveTo(a, b, d) : Actions.moveTo(a, b, d, in);
                case "moveToAligned": return given == 0 ? Actions.moveToAligned(a, b, aligns[n]) : given == 1 ? Actions.moveToAligned(a, b, aligns[n], d) : Actions.moveToAligned(a, b, aligns[n], d, in);
                case "moveBy": return given == 0 ? Actions.moveBy(a, b) : given == 1 ? Actions.moveBy(a, b, d) : Actions.moveBy(a, b, d, in);
                case "translateTo": return Actions.translateTo(a, b);
                case "translateBy": return given == 0 ? Actions.translateBy(a, b) : given == 1 ? Actions.translateBy(a, b, d) : Actions.translateBy(a, b, d, in);
                case "sizeTo": return given == 0 ? Actions.sizeTo(a, b) : given == 1 ? Actions.sizeTo(a, b, d) : Actions.sizeTo(a, b, d, in);
                case "sizeBy": return given == 0 ? Actions.sizeBy(a, b) : given == 1 ? Actions.sizeBy(a, b, d) : Actions.sizeBy(a, b, d, in);
                case "scaleTo": return given == 0 ? Actions.scaleTo(a, b) : given == 1 ? Actions.scaleTo(a, b, d) : Actions.scaleTo(a, b, d, in);
                case "scaleBy": return given == 0 ? Actions.scaleBy(a, b) : given == 1 ? Actions.scaleBy(a, b, d) : Actions.scaleBy(a, b, d, in);
                case "rotateTo": return given == 0 ? Actions.rotateTo(a) : given == 1 ? Actions.rotateTo(a, d) : Actions.rotateTo(a, d, in);
                case "rotateBy": return given == 0 ? Actions.rotateBy(a) : given == 1 ? Actions.rotateBy(a, d) : Actions.rotateBy(a, d, in);
                case "color":{
                    Color color = new Color(c, a / 200, b / 200, 1 - c);
                    return given == 0 ? Actions.color(color) : given == 1 ? Actions.color(color, d) : Actions.color(color, d, in);
                }
                case "alpha": return given == 0 ? Actions.alpha(c) : given == 1 ? Actions.alpha(c, d) : Actions.alpha(c, d, in);
                case "fadeOut": return given == 0 ? Actions.fadeOut(d) : Actions.fadeOut(d, in);
                case "fadeIn": return given == 0 ? Actions.fadeIn(d) : Actions.fadeIn(d, in);
                case "show": return Actions.show();
                case "hide": return Actions.hide();
                case "visible": return Actions.visible(n < 5);
                case "touchable": return Actions.touchable(touchables[n % 4]);
                case "remove": return target == null ? Actions.remove() : Actions.remove(target);
                case "delay": return Actions.delay(d);
                case "run": return Actions.run(() -> {
                    log.add("run " + id);
                    if(n == 0) elements[0].clearActions();
                    if(n == 1) elements[1].clearActions();
                    if(n == 2) elements[2].remove();
                });
                case "layout": return Actions.layout(n < 5);
                case "addListener": return target == null ? Actions.addListener(heard[n % 2], n < 5) : Actions.addListener(heard[n % 2], n < 5, target);
                case "removeListener": return target == null ? Actions.removeListener(heard[n % 2], n < 5) : Actions.removeListener(heard[n % 2], n < 5, target);
                case "originCenter": return Actions.originCenter();
                case "tell": return new Tell(id, n);
                case "float": return n < 5 ? new FloatAction() : new FloatAction(a, b);
                case "int": return n < 5 ? new IntAction() : new IntAction((int)a, (int)b);
                case "rotateShort":{
                    RotateToAction action = new RotateToAction(n < 7);
                    action.setRotation(a * 5);
                    action.setDuration(d);
                    return action;
                }
                case "scaleToOne":{
                    ScaleToAction action = new ScaleToAction();
                    action.setScale(a);
                    return action;
                }
                case "scaleByOne": return new ScaleByAction(a);
                case "removeAction":{
                    Action gone = id == 0 ? null : made.get((int)(c * id));
                    return target == null ? Actions.removeAction(gone) : Actions.removeAction(gone, target);
                }
                case "addAction": return target == null ? Actions.addAction(sub[0]) : Actions.addAction(sub[0], target);
                case "delayed": return Actions.delay(d, sub[0]);
                case "timeScale": return Actions.timeScale(c * 3, sub[0]);
                case "repeat": return Actions.repeat(n % 4, sub[0]);
                case "forever": return Actions.forever(sub[0]);
                case "after": return Actions.after(sub[0]);
                case "sequence":
                    if(n == 8) return sequenceOf(sub);
                    switch(sub.length){
                        case 0: return Actions.sequence();
                        case 1: return Actions.sequence(sub[0]);
                        case 2: return Actions.sequence(sub[0], sub[1]);
                        case 3: return Actions.sequence(sub[0], sub[1], sub[2]);
                        case 4: return Actions.sequence(sub[0], sub[1], sub[2], sub[3]);
                        case 5: return Actions.sequence(sub[0], sub[1], sub[2], sub[3], sub[4]);
                        default: return Actions.sequence(sub);
                    }
                case "parallel":
                    switch(sub.length){
                        case 0: return Actions.parallel();
                        case 1: return Actions.parallel(sub[0]);
                        case 2: return Actions.parallel(sub[0], sub[1]);
                        case 3: return Actions.parallel(sub[0], sub[1], sub[2]);
                        case 4: return Actions.parallel(sub[0], sub[1], sub[2], sub[3]);
                        case 5: return Actions.parallel(sub[0], sub[1], sub[2], sub[3], sub[4]);
                        default: return Actions.parallel(sub);
                    }
            }
            throw new IllegalArgumentException(kind);
        }

        static Action sequenceOf(Action[] sub){
            switch(sub.length){
                case 1: return new SequenceAction(sub[0]);
                case 2: return new SequenceAction(sub[0], sub[1]);
                case 3: return new SequenceAction(sub[0], sub[1], sub[2]);
                case 4: return new SequenceAction(sub[0], sub[1], sub[2], sub[3]);
                case 5: return new SequenceAction(sub[0], sub[1], sub[2], sub[3], sub[4]);
                default: return Actions.sequence(sub);
            }
        }

        static String value(Object v){
            if(v == null) return "null";
            if(v instanceof Float) return bits((Float)v);
            if(v instanceof Color) return bits(((Color)v).r, ((Color)v).g, ((Color)v).b, ((Color)v).a);
            if(v instanceof Element) return "element " + name((Element)v);
            if(v instanceof Seq) return "seq " + ((Seq<?>)v).size;
            if(v instanceof Interp){
                for(int i = 1; i < interps.length; i++) if(interps[i] == v) return "interp " + i;
            }
            if(v instanceof Action || v instanceof Number || v instanceof Boolean || v instanceof Touchable) return v.toString();
            return "some";
        }

        /** Says how long it's told each step is, for a few steps. */
        static class Tell extends Action{
            final int id, steps;
            int left;
            Tell(int id, int steps){
                this.id = id;
                this.steps = left = steps;
            }
            @Override public boolean act(float delta){
                log.add("tell " + id + " " + left + " " + bits(delta));
                return left-- <= 0;
            }
            @Override public void restart(){ left = steps; }
        }

        /** What an action's getters say: [name, value], sorted by name. */
        static String getters(Action action) throws Exception{
            TreeMap<String, String> all = new TreeMap<>();
            for(java.lang.reflect.Method m : action.getClass().getMethods()){
                if(m.getParameterCount() == 0 && !m.getName().equals("getClass") && (m.getName().startsWith("get") || m.getName().startsWith("is"))) all.put(m.getName(), value(m.invoke(action)));
            }
            StringJoiner s = inline();
            for(Map.Entry<String, String> e : all.entrySet()) s.add("[" + str(e.getKey()) + ", " + str(e.getValue()) + "]");
            return s.toString();
        }

        /** Its setters that take one float, int, boolean, color, interpolation or touchability, sorted. */
        static List<java.lang.reflect.Method> setters(Action action){
            List<java.lang.reflect.Method> all = new ArrayList<>();
            for(java.lang.reflect.Method m : action.getClass().getMethods()){
                if(m.getParameterCount() != 1 || !(m.getName().startsWith("set") || m.getName().equals("touchable"))) continue;
                Class<?> type = m.getParameterTypes()[0];
                if(type == float.class || type == int.class || type == boolean.class || type == Color.class || type == Interp.class || type == Touchable.class) all.add(m);
            }
            all.sort(Comparator.comparing(m -> m.getName() + m.getParameterTypes()[0].getName()));
            return all;
        }

        static String is(Element e) throws Exception{
            Color c = e.color;
            return state(e) + " " + bits(c.r, c.g, c.b, c.a) + " " + e.getListeners().size + " " + e.getCaptureListeners().size + " " + field(Element.class, "layoutEnabled").getBoolean(e);
        }

        static String freed() throws Exception{
            ObjectMap<?, ?> pools = (ObjectMap<?, ?>)field(arc.util.pooling.Pools.class, "typePools").get(null);
            StringJoiner s = new StringJoiner(" ");
            for(Class<?> type : types){
                Object pool = ((ObjectMap)pools).get(type);
                s.add((pool == null ? 0 : ((arc.util.pooling.Pool<?>)pool).getFree()) + "");
            }
            return s.toString();
        }

        static String scripts() throws Exception{
            Core.input = new Pointer();
            StringJoiner out = list();
            for(int script = 0; script < 90; script++){
                Core.scene = scene = new Scene();
                root = scene.root;
                elements = new Element[]{new Branch(1), new Leaf(5), new Leaf(6)};
                made.clear();
                ((ObjectMap<?, ?>)field(arc.util.pooling.Pools.class, "typePools").get(null)).clear();
                for(Element e : elements) scene.add(e);
                String[] states = new String[elements.length];
                for(int i = 0; i < elements.length; i++) states[i] = is(elements[i]);
                String free = freed();
                StringJoiner steps = list();
                for(int k = 0; k < 50; k++){
                    log = new StringJoiner(";");
                    int kind = k < 3 ? 0 : r.nextInt(20), i = k < 3 ? k : r.nextInt(elements.length), n = r.nextInt(1000);
                    float delta = r.nextInt(6) == 0 ? 0.5f * r.nextInt(4) : r.nextFloat() * 0.6f;
                    Element e = elements[i];
                    String op, args = "[]", result = "[]";
                    if(kind < 4){
                        op = "add";
                        StringJoiner built = inline();
                        Action action = build(k % 4, false, built);
                        e.addAction(action);
                        args = built.toString();
                        result = str(action.toString());
                    }else if(kind == 4){
                        op = "actions";
                        StringJoiner built = inline();
                        Action[] all = new Action[n % 4];
                        for(int j = 0; j < all.length; j++) all[j] = build(1, false, built);
                        e.actions(all);
                        args = built.toString();
                    }else if(kind == 5){
                        op = n < 300 ? "clearActions" : "readd";
                        if(n < 300) e.clearActions();
                        else for(Element o : elements) if(o.parent == null) scene.add(o);
                    }else if(kind == 6 && e.getActions().any()){
                        op = "removeAction";
                        e.removeAction(e.getActions().get(n % e.getActions().size));
                    }else if((kind == 7 || kind == 9) && made.any()){
                        op = "set";
                        Action action = made.get(n % made.size);
                        // the nearest one with a setter
                        for(int j = 0; j < made.size && setters(action).isEmpty(); j++) action = made.get((n + j) % made.size);
                        List<java.lang.reflect.Method> all = setters(action);
                        if(all.isEmpty()){
                            args = "[\"getActor\", 0, 0]";
                        }else{
                            java.lang.reflect.Method m = all.get((n / 7) % all.size());
                            Class<?> type = m.getParameterTypes()[0];
                            Object v = type == float.class ? (Object)delta : type == int.class ? (Object)aligns[n % 9] : type == boolean.class ? (Object)(n % 2 == 0) : type == Color.class ? new Color(delta, 0.5f, 1f, 0.25f)
                                : type == Interp.class ? interps[n % interps.length] : touchables[n % 4];
                            m.invoke(action, v);
                            args = "[" + str(m.getName()) + ", " + str(type.getSimpleName()) + ", " + made.indexOf(action, true) + "]";
                            result = getters(action);
                        }
                    }else if(kind == 8 && made.any()){
                        op = "poke";
                        Action action = made.get(n % made.size);
                        if(n % 3 == 0) action.restart();
                        else if(action instanceof TemporalAction) ((TemporalAction)action).finish();
                        else if(action instanceof DelayAction) ((DelayAction)action).finish();
                        else if(action instanceof RepeatAction) ((RepeatAction)action).finish();
                    }else if(kind < 12 && made.any()){
                        op = "getters";
                        result = getters(made.get(n % made.size));
                    }else{
                        op = "act";
                        // an action freed twice is two actions at once, and may lose its element: the script ends there
                        try{
                            scene.act(delta);
                        }catch(NullPointerException ex){
                            result = "\"null\"";
                            k = 50;
                        }
                    }
                    StringJoiner changed = inline();
                    for(int j = 0; j < elements.length; j++){
                        String now = is(elements[j]);
                        if(!now.equals(states[j])) changed.add(str(j + ": " + (states[j] = now)));
                    }
                    if(!free.equals(freed())) changed.add(str("free: " + (free = freed())));
                    steps.add("[" + str(op) + ", " + i + ", " + n + ", " + bits(delta) + ", " + args + ", " + result + ", " + str(log.toString()) + ", " + changed + "]");
                }
                out.add(steps.toString());
            }
            return out.toString();
        }
    }

    /** The drawables of arc.scene.style: their sizes, and what they draw. */
    static class Styles{
        static final java.util.Random r = new java.util.Random(65);

        /** A texture with a size and no image. */
        static final class Tex extends Texture{
            Tex(int width, int height){
                this.width = width;
                this.height = height;
            }
            @Override public boolean isDisposed(){ return false; }
        }

        /** What is drawn: a region is "r" with its numbers, vertices "q" with theirs. Colors are bits. */
        static class Recorder extends Batch{
            StringJoiner out = inline();
            @Override protected void draw(Texture texture, float[] v, int offset, int count){
                StringJoiner s = inline().add("\"q\"");
                for(int i = offset; i < offset + count; i++) s.add(i % 6 == 2 || i % 6 == 5 ? bits(v[i]) : v[i] + "");
                out.add(s.toString());
            }
            @Override protected void draw(TextureRegion t, float x, float y, float originX, float originY, float width, float height, float rotation){
                StringJoiner s = inline().add("\"r\"").add(bits(colorPacked));
                for(float f : new float[]{x, y, originX, originY, width, height, rotation, t.u, t.v, t.u2, t.v2}) s.add(f + "");
                out.add(s.toString());
            }
            @Override protected void flush(){}
        }

        static final String[] kinds = {"base", "nine", "scaled", "scaledBy", "region", "regionScale", "tiled", "copyBase", "copyNine", "copyScaled", "copyRegion", "copyTiled"};

        static String sizes(arc.scene.style.BaseDrawable d){
            return str(bits(d.getLeftWidth(), d.getRightWidth(), d.getTopHeight(), d.getBottomHeight(), d.getMinWidth(), d.getMinHeight()) + " " + d);
        }

        static String draws(arc.scene.style.BaseDrawable d, float... a){
            Recorder batch = (Recorder)Core.batch;
            batch.out = inline();
            Draw.color(1f, 0.5f, 0.25f, 0.75f);
            d.draw(a[0], a[1], a[2], a[3]);
            String s = batch.out.toString();
            batch.out = inline();
            Draw.color(1f, 0.5f, 0.25f, 0.75f);
            try{
                d.draw(a[0], a[1], a[4], a[5], a[2], a[3], a[6], a[7], a[8]);
                return s + ", " + batch.out;
            }catch(UnsupportedOperationException e){
                return s + ", null";
            }
        }

        static String cases(){
            // the scripts before this leave a phone's
            ((App)Core.app).type = Application.ApplicationType.desktop;
            Batch before = Core.batch;
            Core.batch = new Recorder();
            StringJoiner out = list();
            for(int i = 0; i < 120; i++){
                String kind = kinds[i % kinds.length];
                int tw = 64 + r.nextInt(200), th = 64 + r.nextInt(200), rx = r.nextInt(16), ry = r.nextInt(16), rw = 17 + r.nextInt(30), rh = 17 + r.nextInt(30), left = 1 + r.nextInt(7), right = 1 + r.nextInt(7), top = 1 + r.nextInt(7), bottom = 1 + r.nextInt(7);
                float by = 0.25f + r.nextFloat() * 3, set = r.nextFloat() * 20, product = 0.5f + r.nextInt(5) / 4f;
                Scl.setProduct(product);
                TextureRegion region = new TextureRegion(new Tex(tw, th), rx, ry, rw, rh);
                NinePatch patch = new NinePatch(region, left, right, top, bottom);
                arc.scene.style.BaseDrawable d, from = null;
                switch(kind){
                    case "base": d = new arc.scene.style.BaseDrawable(); break;
                    case "nine": d = new arc.scene.style.NinePatchDrawable(patch); break;
                    case "scaled": d = new arc.scene.style.ScaledNinePatchDrawable(patch); break;
                    case "scaledBy": d = new arc.scene.style.ScaledNinePatchDrawable(patch, by); break;
                    case "region": d = new arc.scene.style.TextureRegionDrawable(region); break;
                    case "regionScale": d = new arc.scene.style.TextureRegionDrawable(region, by); break;
                    case "tiled": d = new arc.scene.style.TiledDrawable(region); break;
                    case "copyBase":
                        from = new arc.scene.style.TextureRegionDrawable(region, by);
                        from.setName("named");
                        from.setLeftWidth(set);
                        d = new arc.scene.style.BaseDrawable(from);
                        break;
                    case "copyNine":
                        from = new arc.scene.style.ScaledNinePatchDrawable(patch, by);
                        d = new arc.scene.style.NinePatchDrawable((arc.scene.style.NinePatchDrawable)from);
                        break;
                    case "copyScaled":
                        from = new arc.scene.style.NinePatchDrawable(patch);
                        from.setName("patch");
                        d = new arc.scene.style.ScaledNinePatchDrawable((arc.scene.style.NinePatchDrawable)from);
                        break;
                    case "copyRegion":
                        from = (arc.scene.style.BaseDrawable)new arc.scene.style.TextureRegionDrawable(region, by).tint(0.5f, 1f, 0.5f, 1f);
                        from.setTopHeight(set);
                        d = new arc.scene.style.TextureRegionDrawable((arc.scene.style.TextureRegionDrawable)from);
                        break;
                    default:
                        from = new arc.scene.style.TextureRegionDrawable(region, by);
                        from.setBottomHeight(set);
                        d = new arc.scene.style.TiledDrawable((arc.scene.style.TextureRegionDrawable)from);
                }
                String made = sizes(d);
                d.setLeftWidth(set);
                d.setTopHeight(set / 2);
                d.setMinHeight(set * 3);
                if(d instanceof arc.scene.style.TiledDrawable && i % 24 > 11) ((arc.scene.style.TiledDrawable)d).setTileSize(18 + by * 5, 16 + set);
                float[] a = {r.nextFloat() * 100, r.nextFloat() * 100, 10 + r.nextFloat() * 110, 10 + r.nextFloat() * 110, r.nextFloat() * 20, r.nextFloat() * 20, 0.5f + r.nextFloat(), 0.5f + r.nextFloat(), i % 2 == 0 ? 0 : r.nextFloat() * 360};
                // whole tiles, now and then
                if(kind.equals("tiled") && i % 24 < 12) a[2] = rw * 3;
                if(kind.equals("tiled") && i % 36 < 24) a[3] = rh * 2;
                String tinted = "null";
                Color tint = new Color(r.nextFloat(), r.nextFloat(), 0.25f, 0.5f);
                arc.scene.style.Drawable t = d instanceof arc.scene.style.NinePatchDrawable ? ((arc.scene.style.NinePatchDrawable)d).tint(tint)
                    : d instanceof arc.scene.style.TextureRegionDrawable ? ((arc.scene.style.TextureRegionDrawable)d).tint(tint) : null;
                String drawn = kind.endsWith("ase") ? "[], []" : draws(d, a);
                if(t != null) tinted = "[" + sizes((arc.scene.style.BaseDrawable)t) + ", " + draws((arc.scene.style.BaseDrawable)t, a) + "]";
                out.add("[" + str(kind) + ", [" + tw + ", " + th + ", " + rx + ", " + ry + ", " + rw + ", " + rh + ", " + left + ", " + right + ", " + top + ", " + bottom + "], [" + String.join(", ", bits(by, set, product, tint.r, tint.g).split(" ")) + "], ["
                    + String.join(", ", bits(a).split(" ")) + "], " + made + ", " + sizes(d) + ", " + bits(d.imageSize()) + ", " + (d instanceof arc.scene.style.TransformDrawable) + ", " + drawn + ", " + tinted + "]");
            }
            Scl.setProduct(1f);
            Core.batch = before;
            return out.toString();
        }
    }

    /** The classes the port describes to Class.luau: [name, kind, what it extends, what it implements, whether new() takes nothing]. */
    static String classes(){
        List<Class<?>> all = new ArrayList<>(List.of(ActionScripts.types));
        all.addAll(List.of(Action.class, DelegateAction.class, FloatAction.class, IntAction.class, OriginAction.class, RelativeTemporalAction.class, TemporalAction.class,
            arc.scene.style.BaseDrawable.class, arc.scene.style.NinePatchDrawable.class, arc.scene.style.ScaledNinePatchDrawable.class, arc.scene.style.TextureRegionDrawable.class, arc.scene.style.TiledDrawable.class, arc.scene.style.TransformDrawable.class,
            Cell.class, Collapser.class, Spacer.class, arc.scene.ui.layout.Stack.class, WrapTable.class));
        all.sort(Comparator.comparing(Class::getName));
        StringJoiner out = list();
        for(Class<?> c : all){
            boolean make = false;
            for(java.lang.reflect.Constructor<?> made : c.getDeclaredConstructors()) make |= made.getParameterCount() == 0;
            StringJoiner interfaces = inline();
            for(Class<?> i : c.getInterfaces()) interfaces.add(str(i.getName()));
            out.add("[" + str(c.getName()) + ", " + str(c.isInterface() ? "interface" : java.lang.reflect.Modifier.isAbstract(c.getModifiers()) ? "abstract" : "class") + ", "
                + (c.getSuperclass() == null || c.getSuperclass() == Object.class ? "null" : str(c.getSuperclass().getName())) + ", " + interfaces + ", " + make + "]");
        }
        return out.toString();
    }
}
