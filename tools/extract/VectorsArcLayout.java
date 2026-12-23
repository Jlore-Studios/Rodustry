// Rodustry: original file (GPL-3.0).
// The arc lane's vectors for arc.scene.ui.layout: scripts of random calls on tables, their cells, stacks, collapsers and
// what is in them. Written to RODUSTRY_OUT/vectors/scene-layout.json for tests/core/arc/scene/Layout.spec.luau. Run it
// alone: RODUSTRY_OUT=/tmp/v sh tools/upstream-test.sh tools/extract/VectorsArcLayout.java
//
// A step is [op, what it's called on, floats as bits, ints, what it returned, the log, what changed]. An element is a
// number, in the order they were made, and so is a cell, in the order they were first seen. What changed is a line for
// each element and cell: its letter and number, then the fields' names and values.
package rodustry;

import arc.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.math.*;
import arc.math.geom.*;
import arc.mock.*;
import arc.scene.*;
import arc.scene.event.*;
import arc.scene.style.*;
import arc.scene.ui.layout.*;
import arc.scene.ui.layout.Stack;
import arc.scene.utils.*;
import arc.struct.*;
import arc.util.*;
import arc.util.pooling.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.Field;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

public class VectorsArcLayout{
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
        GL20 gl = Core.gl, gl20 = Core.gl20;
        Core.app = new MockApplication();
        Core.graphics = new Screen();
        Core.input = new MockInput();
        Core.batch = new Blank();
        Core.gl = Core.gl20 = new MockGL20();
        try{
            java.nio.file.Files.write(dir.resolve("scene-layout.json"), (scripts() + "\n").getBytes(StandardCharsets.UTF_8));
        }finally{
            Scl.setProduct(1f);
            Core.app = app;
            Core.graphics = graphics;
            Core.input = input;
            Core.scene = before;
            Core.batch = batch;
            Core.gl = gl;
            Core.gl20 = gl20;
        }
    }

    static class Screen extends MockGraphics{
        @Override public int getWidth(){ return 800; }
        @Override public int getHeight(){ return 600; }
        @Override public int getBackBufferWidth(){ return 800; }
        @Override public int getBackBufferHeight(){ return 600; }
        @Override public float getDeltaTime(){ return 0.25f; }
        @Override public void requestRendering(){ log.add("render"); }
    }

    static class Blank extends Batch{
        @Override protected void draw(Texture texture, float[] vertices, int offset, int count){}
        @Override protected void draw(TextureRegion region, float x, float y, float originX, float originY, float width, float height, float rotation){}
        @Override protected void flush(){}
    }

    static final java.util.Random r = new java.util.Random(81);
    static StringJoiner log = new StringJoiner(";");
    static Scene scene;
    static final Seq<Element> elements = new Seq<>();
    static final Seq<Cell> cells = new Seq<>();
    /** What the spacers' and the collapsers' functions say. */
    static final float[] amounts = new float[4];
    static final boolean[] flags = new boolean[4];
    /** The step's own numbers. */
    static final float[] a = new float[6];
    static final int[] n = new int[4];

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

    static class Leaf extends Element implements Disableable{
        final int id = elements.size;
        final float[] sizes;
        boolean disabled;
        Leaf(float... sizes){
            this.sizes = sizes;
            elements.add(this);
        }
        /** Takes another's sizes, and tells its parents. */
        void resize(Leaf other){
            System.arraycopy(other.sizes, 0, sizes, 0, 6);
            invalidateHierarchy();
        }
        @Override public float getPrefWidth(){ return sizes[0]; }
        @Override public float getPrefHeight(){ return sizes[1]; }
        @Override public float getMinWidth(){ return sizes[2]; }
        @Override public float getMinHeight(){ return sizes[3]; }
        @Override public float getMaxWidth(){ return sizes[4]; }
        @Override public float getMaxHeight(){ return sizes[5]; }
        @Override public void layout(){ log.add("layout " + id); }
        @Override public void draw(){ super.draw(); Rect clip = clip(); float[] trans = Draw.trans().val; log.add("draw " + id + " " + bits(x, y, parentAlpha, trans[Mat.M02], trans[Mat.M12]) + (clip == null ? "" : " in " + bits(clip.x, clip.y, clip.width, clip.height))); }
        @Override public boolean isDisabled(){ return disabled; }
        @Override public void setDisabled(boolean disabled){ this.disabled = disabled; log.add("disabled " + id + " " + disabled); }
    }

    /** What's drawn is clipped to this, or null: peek() refuses an empty stack. */
    static Rect clip(){
        try{
            return ScissorStack.peek();
        }catch(IllegalStateException empty){
            return null;
        }
    }

    /** A background, by its sizes. */
    static class Back extends BaseDrawable{
        Back(float... s){
            setLeftWidth(s[0]);
            setRightWidth(s[1]);
            setTopHeight(s[2]);
            setBottomHeight(s[3]);
            setMinWidth(s[4]);
            setMinHeight(s[5]);
        }
        @Override public void draw(float x, float y, float width, float height){ log.add("back " + bits(x, y, width, height, Draw.getColor().a)); }
    }

    /** An element with a preferred size, a smaller minimum, and at times a maximum. */
    static Leaf leaf(int k){
        float by = 1f + k * 0.37f;
        return new Leaf(a[0] * by, a[1] * by, a[2] * by, a[3] * by, n[3] % 3 == 0 ? a[4] : 0f, n[3] % 4 == 0 ? a[5] : 0f);
    }

    static <T extends Element> T made(T element){
        elements.add(element);
        return element;
    }

    static Back back(){
        return n[2] == 0 ? null : new Back(a[2] / 4, a[3] / 4, a[4] / 9, a[5] / 9, a[0], a[1]);
    }

    static int id(Element e){
        return e == null ? -1 : elements.indexOf(e, true);
    }

    static int cell(Cell c){
        if(c == null) return -1;
        int i = cells.indexOf(c, true);
        if(i != -1) return i;
        cells.add(c);
        return cells.size - 1;
    }

    static final int[] aligns = {Align.center, Align.left, Align.right, Align.top, Align.bottom, Align.topLeft, Align.topRight, Align.bottomLeft, Align.bottomRight};

    static String on(String op, Element e){
        Table t = e instanceof Table ? (Table)e : null;
        Collapser col = e instanceof Collapser ? (Collapser)e : null;
        int k = n[0], m = n[1];
        switch(op){
            case "addLeaf": return cell(t.add(leaf(0))) + "";
            case "addNone": return cell(t.add()) + "";
            case "addOld": return cell(t.add(elements.get(m))) + "";
            case "addElements": t.add(leaf(0), leaf(1)); return "";
            case "table":{
                Cell<Table> c;
                if(k % 5 == 0) c = t.table();
                else if(k % 5 == 1) c = t.table(back());
                else if(k % 5 == 2) return cell(t.table(inner -> { made(inner); inner.add(leaf(0)); })) + "";
                else if(k % 5 == 3) return cell(t.table(back(), inner -> { made(inner); inner.add(leaf(0)).grow(); })) + "";
                else return cell(t.table(back(), aligns[m], inner -> { made(inner); inner.add(leaf(0)); inner.row(); inner.add(leaf(1)); })) + "";
                made(c.get());
                return cell(c) + "";
            }
            case "wrapTable": return cell(t.wrapTable(inner -> { made(inner); for(int i = 0; i < 2 + m % 5; i++) inner.add(leaf(i)).pad(a[4] / 20); })) + "";
            case "stack":{
                if(k % 4 == 0) return cell(t.stack(made(new Stack()))) + "";
                Element[] inside = k % 4 == 1 ? null : k % 4 == 2 ? new Element[]{leaf(0)} : new Element[]{leaf(0), leaf(1)};
                Cell<Stack> c = t.stack(inside);
                made(c.get());
                return cell(c) + "";
            }
            case "widgets": return cell(t.add(made(new WidgetGroup(leaf(0), leaf(1))))) + "";
            case "spacer":{
                Cell<Spacer> c = k % 3 == 0 ? t.spacer(() -> amounts[m % 4], () -> amounts[(m + 1) % 4]) : k % 3 == 1 ? t.spacerX(() -> amounts[m % 4]) : t.spacerY(() -> amounts[m % 4]);
                made(c.get());
                return cell(c) + "";
            }
            case "collapser":{
                arc.func.Cons<Table> cons = inner -> { made(inner); inner.add(leaf(0)); };
                Table inner = k % 2 == 0 ? made(new Table(null, in -> in.add(leaf(0)))) : null;
                Cell<Collapser> c = k % 4 == 0 ? t.collapser(inner, () -> flags[m % 4]) : k % 4 == 1 ? t.collapser(cons, () -> flags[m % 4]) : k % 4 == 2 ? t.collapser(inner, true, () -> flags[m % 4]) : t.collapser(cons, k < 6, () -> flags[m % 4]);
                made(c.get());
                return cell(c) + "";
            }
            case "ownCollapser": return cell(t.add(made(k % 2 == 0 ? new Collapser(inner -> { made(inner); inner.add(leaf(0)); }, m < 4) : new Collapser(made(new Table()), m < 4)))) + "";
            case "rect":{
                Cell<?> c = t.rect((x, y, width, height) -> log.add("rect " + bits(x, y, width, height)));
                made(c.get());
                return cell(c) + "";
            }
            case "fill":
                if(k % 4 == 0) made(t.fill());
                else if(k % 4 == 1) t.fill(inner -> { made(inner); inner.add(leaf(0)); });
                else if(k % 4 == 2) t.fill(back(), inner -> { made(inner); inner.add(leaf(0)).growX(); });
                else made(t.fill((x, y, width, height) -> log.add("fill " + bits(x, y, width, height))));
                return "";
            case "sceneTable":
                if(k % 3 == 0) made(scene.table());
                else if(k % 3 == 1) scene.table(inner -> { made(inner); inner.add(leaf(0)); });
                else scene.table(back(), inner -> { made(inner); inner.add(leaf(0)).grow(); });
                return "";
            case "row": return (t.row() == t) + "";
            case "margin": if(k % 2 == 0) t.margin(a[0] / 9); else t.margin(a[0] / 9, a[1] / 9, a[2] / 9, a[3] / 9); return "";
            case "marginSide": switch(k % 4){ case 0: t.marginTop(a[0] / 9); break; case 1: t.marginLeft(a[0] / 9); break; case 2: t.marginBottom(a[0] / 9); break; default: t.marginRight(a[0] / 9); } return "";
            case "align": switch(k % 6){ case 0: t.align(aligns[m]); break; case 1: t.center(); break; case 2: t.top(); break; case 3: t.left(); break; case 4: t.bottom(); break; default: t.right(); } return t.getAlign() + "";
            case "background": t.background(back()); return (t.getBackground() == null) + "";
            case "setClip": t.setClip(k < 5); return t.getClip() + "";
            case "setRound": t.setRound(k < 5); return "";
            case "clearChildren": ((Group)e).clearChildren(); return "";
            case "reset":
                if(k < 6) t.align(aligns[m]).margin(a[4]);
                t.reset();
                return "";
            case "swapBack":{
                t.validate();
                BaseDrawable old = (BaseDrawable)t.getBackground();
                if(old == null) return "";
                boolean across = k < 5;
                t.setBackground(new Back(across ? old.getRightWidth() : old.getLeftWidth(), across ? old.getLeftWidth() : old.getRightWidth(), across ? old.getTopHeight() : old.getBottomHeight(), across ? old.getBottomHeight() : old.getTopHeight(), old.getMinWidth(), old.getMinHeight()));
                return "";
            }
            case "alpha": e.color.a = a[0] / 100; return "";
            case "grid":
                for(int i = 0; i < 9; i++){
                    Cell<?> c = t.add(leaf(i % 4)).expand((i * k + m) % 4, (i + k * m) % 4);
                    if(i % 2 == 0) c.pad(a[4] / 20).fill(a[0] / 90, a[1] / 90);
                    cell(c);
                    if(i % 3 == 2) t.row();
                }
                return "";
            case "removeChild": return ((Group)e).removeChild(elements.get(m)) + "";
            case "remove": return e.remove() + "";
            case "getRow":{
                StringJoiner rows = new StringJoiner(" ");
                for(int i = 0; i < 12; i++) rows.add(t.getRow(a[0] / 3 + i * 17) + "");
                return rows.toString();
            }
            case "resize": ((Leaf)e).resize(leaf(0)); return "";
            case "counts": return t.getRows() + " " + t.getColumns();
            case "getCell": return cell(t.getCell(elements.get(m))) + "";
            case "rowHeight": return bits(t.getRowHeight(m));
            case "columnWidth": return bits(t.getColumnWidth(m));
            case "defaults": return cell(t.defaults()) + "";
            case "sizes": return bits(e.getPrefWidth(), e.getPrefHeight(), e.getMinWidth(), e.getMinHeight(), e.getMaxWidth(), e.getMaxHeight());
            case "pack": e.pack(); return "";
            case "setBounds": e.setBounds(a[0], a[1], a[2] * 5, a[3] * 5); return "";
            case "setSize": e.setSize(a[0] * 4, a[1] * 4); return "";
            case "validate": e.validate(); return "";
            case "invalidate": e.invalidate(); return "";
            case "invalidateHierarchy": e.invalidateHierarchy(); return "";
            case "setLayoutEnabled": e.setLayoutEnabled(k < 6); return "";
            case "setFillParent": e.setFillParent(k < 5); return "";
            case "hit": return id(e.hit(a[0], a[1], k < 5)) + " " + id(e.hit(0, a[1], k < 5)) + " " + id(e.hit(a[0], 0, k < 5)) + " " + id(e.hit(-a[0] / 9, a[1], k < 5)) + " " + id(e.hit(a[0], -a[1] / 9, k < 5)) + " " + id(e.hit(e.getWidth(), a[1], k < 5)) + " " + id(e.hit(a[0], e.getHeight(), k < 5));
            case "sceneHit": return id(scene.hit(a[0] * 6, a[1] * 5, k < 5)) + "";
            case "touchable": e.touchable = k < 5 ? Touchable.disabled : Touchable.enabled; return "";
            case "act": scene.act(a[4] / 200); return "";
            case "draw": scene.draw(); return "";
            case "amount": amounts[m % 4] = a[0]; return "";
            case "flag": flags[m % 4] = !flags[m % 4]; return "";
            case "global": Cell.defaults().pad(a[4] / 30); return "";
            case "addChild": ((Group)e).addChild(leaf(0)); return "";
            case "stackAdd": ((Stack)e).add(leaf(0)); return "";
            case "toggle": if(k % 3 == 0) col.toggle(); else col.toggle(k % 3 == 1); return "";
            case "setCollapsed": if(k % 3 == 0) col.setCollapsed(m < 5); else col.setCollapsed(m < 5, k % 3 == 1); return "";
            case "collapsedFunc": if(k % 3 == 0) col.setCollapsed(() -> flags[m % 4]); else col.setCollapsed(k % 3 == 1, () -> flags[m % 4]); return "";
            case "duration": return (col.setDuration(a[4] / 50) == col) + " " + col.isCollapsed();
            case "enforce": col.setEnforceMinSize(k < 5); return "";
            case "setTable": col.setTable(made(new Table(inner -> inner.add(leaf(0))))); return "";
        }
        throw new IllegalArgumentException(op);
    }

    static final String[] cellOps = {"size1", "size2", "width", "height", "minSize1", "minSize2", "maxSize1", "maxSize2", "minWidth", "minHeight", "maxWidth", "maxHeight", "pad1", "pad4", "padTop", "padLeft", "padBottom", "padRight",
        "fill", "fill2", "fillX", "fillY", "fillBool1", "fillBool2", "align", "center", "top", "left", "bottom", "right", "grow", "growX", "growY", "expand", "expand2", "expandX", "expandY", "expandBool", "uniform", "uniform2", "uniformX", "uniformY",
        "grow", "uniform", "growX", "fillX", "expand2", "cellBounds", "setElement", "clearElement", "marginCell", "name", "disabled", "cellTouchable", "visible", "color", "cellRow", "with", "cellGet", "cellSizes", "colspan", "colspan", "colspan", "colspan", "set", "pad4", "pad4"};

    @SuppressWarnings("unchecked")
    static String on(String op, Cell c){
        int k = n[0], m = n[1];
        float p = a[4] / 9, q = a[5] / 9;
        boolean x = k < 5, y = m < 5;
        Cell same = c;
        switch(op){
            case "size1": same = c.size(a[0]); break;
            case "size2": same = c.size(a[0], a[1]); break;
            case "width": same = c.width(a[0]); break;
            case "height": same = c.height(a[0]); break;
            case "minSize1": same = c.minSize(a[2]); break;
            case "minSize2": same = c.minSize(a[2], a[3]); break;
            case "maxSize1": same = c.maxSize(a[4]); break;
            case "maxSize2": same = c.maxSize(a[4], a[5]); break;
            case "minWidth": same = c.minWidth(a[2]); break;
            case "minHeight": same = c.minHeight(a[2]); break;
            case "maxWidth": same = c.maxWidth(a[4]); break;
            case "maxHeight": same = c.maxHeight(a[4]); break;
            case "pad1": same = c.pad(p); break;
            case "pad4": same = c.pad(p, q, a[0] / 9, a[1] / 9); break;
            case "padTop": same = c.padTop(p); break;
            case "padLeft": same = c.padLeft(p); break;
            case "padBottom": same = c.padBottom(p); break;
            case "padRight": same = c.padRight(p); break;
            case "fill": same = c.fill(); break;
            case "fill2": same = c.fill(a[0] / 90, a[1] / 90); break;
            case "fillX": same = c.fillX(); break;
            case "fillY": same = c.fillY(); break;
            case "fillBool1": same = c.fill(x); break;
            case "fillBool2": same = c.fill(x, y); break;
            case "align": same = c.align(aligns[m]); break;
            case "center": same = c.center(); break;
            case "top": same = c.top(); break;
            case "left": same = c.left(); break;
            case "bottom": same = c.bottom(); break;
            case "right": same = c.right(); break;
            case "grow": same = c.grow(); break;
            case "growX": same = c.growX(); break;
            case "growY": same = c.growY(); break;
            case "expand": same = c.expand(); break;
            case "expand2": same = c.expand(k % 4, m % 4); break;
            case "expandX": same = c.expandX(); break;
            case "expandY": same = c.expandY(); break;
            case "expandBool": same = c.expand(x, y); break;
            case "uniform": same = c.uniform(); break;
            case "uniform2": same = c.uniform(x, y); break;
            case "uniformX": same = c.uniformX(); break;
            case "uniformY": same = c.uniformY(); break;
            case "colspan": same = c.colspan(1 + k % 3); break;
            case "set": same = c.set(cells.get(m)); break;
            case "cellBounds": c.setBounds(a[0], a[1], a[2], a[3]); break;
            case "setElement": same = c.setElement(leaf(0)); break;
            case "clearElement": same = c.clearElement(); break;
            case "marginCell": switch(k % 5){ case 0: same = c.margin(p); break; case 1: same = c.marginTop(p); break; case 2: same = c.marginBottom(p); break; case 3: same = c.marginLeft(p); break; default: same = c.marginRight(p); } break;
            case "name": same = c.name("n" + m); return (same == c) + " " + c.toString().replace("VectorsArcLayout$Leaf", "Element"); // the port's Leaf has no name
            case "disabled": if(k % 2 == 0) same = c.disabled(m < 5); else same = c.disabled(e -> { log.add("asked " + id((Element)e)); return m < 5; }); break;
            case "cellTouchable": if(k % 2 == 0) same = c.touchable(m < 5 ? Touchable.disabled : Touchable.enabled); else same = c.touchable(() -> flags[m % 4] ? Touchable.childrenOnly : Touchable.enabled); break;
            case "visible": if(k % 2 == 0) same = c.visible(m < 6); else same = c.visible(() -> flags[m % 4]); break;
            case "color": same = c.color(new Color(0.5f, 0.25f, 1f, 0.5f)); break;
            case "cellRow": c.row(); break;
            case "with": same = k % 3 == 0 ? c.with(e -> log.add("with " + id((Element)e))) : k % 3 == 1 ? c.self(o -> log.add("self " + (o == c))) : c.update(e -> log.add("update " + id((Element)e))); break;
            case "cellGet": return id(c.get()) + " " + c.hasElement() + " " + c.isEndRow() + " " + id(c.getTable());
            case "cellSizes": return bits(c.prefWidth(), c.prefHeight(), c.minWidth(), c.minHeight(), c.maxWidth(), c.maxHeight());
            default: throw new IllegalArgumentException(op);
        }
        return (same == c) + "";
    }

    static final String[] elementFields = {"x", "y", "width", "height"};
    static final String[] tableFields = {"columns", "rows", "implicitEndRow", "sizeInvalid", "tableMinWidth", "tableMinHeight", "tablePrefWidth", "tablePrefHeight", "align", "marginTop", "marginLeft", "marginBot", "marginRight"};
    static final String[] collapserFields = {"collapsed", "actionRunning", "currentHeight"};
    static final String[] cellFields = {"minWidth", "minHeight", "maxWidth", "maxHeight", "padTop", "padLeft", "padBottom", "padRight", "fillX", "fillY", "align", "expandX", "expandY", "colspan", "uniformX", "uniformY",
        "element", "elementX", "elementY", "elementWidth", "elementHeight", "endRow", "column", "row", "cellAboveIndex", "table"};
    static final Map<String, Field> found = new HashMap<>();

    static String value(Class<?> type, Object on, String name) throws Exception{
        String key = type.getName() + name;
        Field f = found.get(key);
        if(f == null){
            f = type.getDeclaredField(name);
            f.setAccessible(true);
            found.put(key, f);
        }
        Object v = f.get(on);
        return v instanceof Float ? bits((Float)v) : v == null ? "-1" : v instanceof Element ? id((Element)v) + "" : v + "";
    }

    static void changes(StringJoiner out, String who, Map<String, String> old, Map<String, String> now){
        StringBuilder s = new StringBuilder(who);
        for(Map.Entry<String, String> e : now.entrySet()) if(!e.getValue().equals(old.put(e.getKey(), e.getValue()))) s.append(' ').append(e.getKey()).append(' ').append(e.getValue());
        if(s.length() > who.length()) out.add(str(s.toString()));
    }

    static final Seq<Map<String, String>> elementStates = new Seq<>(), cellStates = new Seq<>();

    static String changed() throws Exception{
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(int i = 0; i < elements.size; i++){
            Element e = elements.get(i);
            Map<String, String> s = new LinkedHashMap<>();
            for(String f : elementFields) s.put(f, value(Element.class, e, f));
            s.put("layout", e.needsLayout() + "");
            s.put("parent", id(e.parent) + "");
            s.put("touchable", e.touchable + "");
            s.put("visible", e.visible + "");
            if(e instanceof Table) for(String f : tableFields) s.put(f, value(Table.class, e, f));
            if(e instanceof Collapser) for(String f : collapserFields) s.put(f, value(Collapser.class, e, f));
            if(i == elementStates.size) elementStates.add(new HashMap<>());
            changes(out, "e" + i, elementStates.get(i), s);
        }
        for(int i = 0; i < cells.size; i++){
            Map<String, String> s = new LinkedHashMap<>();
            for(String f : cellFields) s.put(f, value(Cell.class, cells.get(i), f));
            if(i == cellStates.size) cellStates.add(new HashMap<>());
            changes(out, "c" + i, cellStates.get(i), s);
        }
        return out.toString();
    }

    static final String[] adds = {"addLeaf", "addLeaf", "addLeaf", "addLeaf", "addLeaf", "addNone", "addOld", "addElements", "table", "table", "wrapTable", "stack", "widgets", "spacer", "collapser", "ownCollapser", "rect"};
    static final String[] onTables = {"row", "row", "row", "row", "margin", "marginSide", "align", "align", "background", "background", "setClip", "setRound", "setRound", "clearChildren", "reset", "getRow", "getRow", "counts", "getCell", "rowHeight", "columnWidth", "defaults", "fill", "removeChild", "swapBack", "swapBack", "swapBack", "grid", "grid", "grid", "setClip"};
    static final String[] onAny = {"sizes", "sizes", "pack", "setBounds", "setSize", "setSize", "validate", "validate", "invalidate", "invalidateHierarchy", "setLayoutEnabled", "setFillParent", "hit", "sceneHit", "touchable", "remove", "alpha", "hit", "resize", "resize", "resize"};
    static final String[] onScene = {"act", "act", "act", "draw", "draw", "amount", "flag", "sceneTable", "global"};
    static final String[] onCollapsers = {"toggle", "setCollapsed", "collapsedFunc", "duration", "enforce", "setTable", "addChild"};

    static Element pick(arc.func.Boolf<Element> which){
        Seq<Element> all = elements.select(which);
        return all.isEmpty() ? null : all.get(r.nextInt(all.size));
    }

    static String scripts() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        Field cellPool = Table.class.getDeclaredField("cellPool"), rowHeight = Table.class.getDeclaredField("rowHeight"), columnWidth = Table.class.getDeclaredField("columnWidth");
        for(Field f : new Field[]{cellPool, rowHeight, columnWidth}) f.setAccessible(true);
        for(int script = 0; script < 70; script++){
            ((Pool<?>)cellPool.get(null)).clear();
            elements.clear();
            cells.clear();
            elementStates.clear();
            cellStates.clear();
            Arrays.fill(amounts, 10f);
            Arrays.fill(flags, true);
            float product = script % 3 == 0 ? 1f : 0.75f + script % 4 * 0.35f;
            Scl.setProduct(product);
            Core.scene = scene = new Scene();
            Table root = made(script % 5 == 4 ? new WrapTable() : new Table());
            scene.add(root);
            root.setBounds(10, 20, 500, 400);
            root.setRound(script % 2 == 0);
            StringJoiner steps = new StringJoiner(",\n", "[" + bits(product) + ", " + (script % 5 == 4) + ", " + (script % 2 == 0) + ", " + changed() + ",\n", "]");
            for(int step = 0; step < 75; step++){
                for(int i = 0; i < a.length; i++) a[i] = r.nextInt(8) == 0 ? r.nextInt(5) * 10 : i == 2 || i == 3 ? r.nextFloat() * 30 : 10 + r.nextFloat() * 80;
                for(int i = 0; i < n.length; i++) n[i] = r.nextInt(9);
                n[2] = r.nextInt(4);
                String op;
                Element e = root;
                Cell c = null;
                int kind = step < 9 ? step % 3 == 0 ? 0 : step % 3 == 1 ? 40 : 20 : r.nextInt(100);
                if(kind < 20){
                    op = adds[r.nextInt(adds.length)];
                    e = r.nextInt(3) != 0 || step < 9 ? root : pick(o -> o instanceof Table);
                }else if(kind < 38){
                    op = onTables[step < 9 ? r.nextInt(4) : r.nextInt(onTables.length)];
                    e = r.nextInt(3) == 0 ? root : pick(o -> o instanceof Table);
                }else if(kind < 64){
                    op = cellOps[r.nextInt(cellOps.length)];
                    e = r.nextInt(4) != 0 ? root : pick(o -> o instanceof Table);
                    Seq<Cell> all = ((Table)e).getCells();
                    c = all.isEmpty() || (r.nextInt(8) == 0 && !op.equals("setElement") && !op.equals("cellRow")) ? ((Table)e).defaults() : all.get(r.nextInt(all.size));
                    // a cell that's been laid out with fewer columns can't take more
                    if(op.equals("colspan") && all.any()) c = all.peek();
                }else if(kind < 82){
                    op = onAny[r.nextInt(onAny.length)];
                    e = r.nextInt(4) == 0 ? root : elements.get(r.nextInt(elements.size));
                }else if(kind < 94){
                    op = onScene[r.nextInt(onScene.length)];
                }else{
                    op = onCollapsers[r.nextInt(onCollapsers.length)];
                    e = pick(o -> o instanceof Collapser);
                    if(r.nextInt(5) == 0){
                        op = "stackAdd";
                        e = pick(o -> o instanceof Stack);
                    }
                    if(e == null){
                        op = "validate";
                        e = root;
                    }
                }
                if(op.equals("addOld")){
                    Element into = e;
                    Element old = pick(o -> o != into && !into.isDescendantOf(o) && o.parent != null);
                    if(old == null) op = "addLeaf";
                    else n[1] = id(old);
                }
                if(op.equals("getCell") || op.equals("removeChild")){
                    n[1] = r.nextInt(elements.size);
                    Seq<Element> inside = ((Group)e).getChildren().select(o -> id(o) != -1);
                    if(inside.any() && r.nextInt(3) != 0) n[1] = id(inside.get(r.nextInt(inside.size)));
                }
                if(op.equals("set")) n[1] = r.nextInt(cells.size);
                if(op.equals("rowHeight") || op.equals("columnWidth")){
                    float[] all = (float[])(op.equals("rowHeight") ? rowHeight : columnWidth).get(e);
                    if(all == null || all.length == 0) op = "counts";
                    else n[1] = r.nextInt(all.length);
                }
                if(op.equals("resize")){
                    boolean inTable = r.nextBoolean();
                    Element some = pick(o -> o instanceof Leaf && o.parent instanceof Table == inTable);
                    if(some == null) op = "validate";
                    else e = some;
                }
                if(e == root && (op.equals("remove") || op.equals("touchable"))) op = "validate";
                // a reset table's defaults have no table
                if(c != null && c.getTable() == null && (op.equals("setElement") || op.equals("cellRow"))) op = "cellGet";
                if(op.equals("marginCell")){
                    Element inner = pick(o -> o instanceof Table && o.parent instanceof Table && ((Table)o.parent).getCell(o) != null);
                    if(inner != null) c = ((Table)(e = inner.parent)).getCell(inner);
                }
                // most of these are for a cell with an element
                if(c != null && c.get() == null && List.of("name", "cellTouchable", "visible", "color", "with", "disabled").contains(op)) op = "cellGet";

                log = new StringJoiner(";");
                String result;
                // where a cell is: its table, and which of its cells, or -1 for its defaults
                int index = c == null ? -1 : ((Table)e).getCells().indexOf(c, true);
                int at = c == null ? id(e) : cell(c);
                boolean ends = false;
                try{
                    result = c == null ? on(op, e) : on(op, c);
                }catch(ArcRuntimeException ex){
                    result = "ArcRuntimeException: " + ex.getMessage();
                }catch(ArrayIndexOutOfBoundsException ex){
                    // a colspan past the columns: the script ends there
                    result = "out of bounds";
                    ends = true;
                }
                steps.add("[" + str(op) + ", " + (c == null) + ", " + at + ", [" + String.join(", ", bits(a).split(" ")) + "], [" + n[0] + ", " + n[1] + ", " + n[2] + ", " + n[3] + ", " + (c == null ? -1 : id(e)) + ", " + index + "], " + str(result) + ", " + str(ends ? "" : log.toString()) + ", " + (ends ? "[]" : changed()) + "]");
                if(ends) break;
            }
            Cell.defaults().pad(0);
            out.add(steps.toString());
        }
        return out.toString();
    }
}
