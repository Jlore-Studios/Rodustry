// Rodustry: original file (GPL-3.0).
// The defense lane's vectors for the objectives' dialog and its canvas, as VectorsEditorDialogs' cases are. Written to
// RODUSTRY_OUT/vectors/editor-objectives.json for tests/core/editor/EditorObjectives.spec.luau. Run it with:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java \
//     tools/extract/VectorsEditorDialogs.java tools/extract/VectorsEditorObjectives.java
//
// The steps that these cases have besides VectorsEditorDialogs': x and y, where the mouse is; down, right, drag and up, a
// touch there, of the pointer with that number; wait, until a touch is no longer seen as pressed; time, Time.time; key, the
// letter that's tapped with control held; clip, the clipboard's text; over, a pointer over that connector; icon, choice and
// image, the button with an image, the one with a text and the image to click that the dialog on top has at that number; pick,
// as choice, but for the button that closes it; other, any other button; write, type of a field in it;
// fill, a text from that number on in each of its fields; checks, a click on each of its boxes; and tell, the objectives as JSON and where each is.
//
// A button looks pressed for no time after it was, and held keeps the canvas as it looks for 100 ms after a press until
// wait, so that nothing depends on how fast the machine is.
//
// Most elements stay as they are from one step to the next, so "elements" has each that differs once, and a step or an
// element that has one gives its number there, from 0. An element comes after those that it has.
package rodustry;

import arc.*;
import arc.backend.headless.*;
import arc.func.*;
import arc.graphics.*;
import arc.input.*;
import arc.math.geom.*;
import arc.mock.*;
import arc.scene.*;
import arc.scene.event.*;
import arc.scene.ui.*;
import arc.struct.*;
import arc.util.*;
import arc.util.serialization.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.ctype.*;
import mindustry.editor.*;
import mindustry.editor.MapObjectivesCanvas.ObjectiveTilemap.ObjectiveTile.*;
import mindustry.game.*;
import mindustry.game.MapObjectives.*;
import mindustry.io.*;
import mindustry.logic.*;
import mindustry.ui.dialogs.*;
import org.junit.jupiter.api.*;

import java.lang.annotation.*;
import java.lang.reflect.*;
import java.util.*;

import static rodustry.VectorsEditorDialogs.*;
import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;

public class VectorsEditorObjectives{
    static int mouseX, mouseY;
    static KeyCode tapped;
    static String clipboard;

    static class SomeApp extends HeadlessApplication{
        SomeApp(){ super(null); }
        @Override public String getClipboardText(){ return clipboard; }
        @Override public void setClipboardText(String text){
            clipboard = text;
            told.append("clipboard ").append(text).append(' ');
        }
    }

    static class SomeInput extends MockInput{
        @Override public int mouseX(){ return mouseX; }
        @Override public int mouseY(){ return mouseY; }
        @Override public long getCurrentEventTime(){ return 1000000000L; }
        @Override public boolean ctrl(){ return tapped != null; }
        @Override public boolean keyTap(KeyCode key){ return key == tapped; }
    }

    static class SomePicker extends ColorPicker{
        @Override public void show(Color color, Cons<Color> consumer){
            told.append("picker ").append(color).append(' ');
            consumer.get(new Color(0.25f, 0.5f, 0.75f, 1f));
        }
    }

    static class SomeLogicDialog extends LogicDialog{
        @Override public void show(String code, LExecutor executor, boolean privileged, Cons<String> modified){
            told.append("logic ").append(code).append(' ').append(executor).append(' ').append(privileged).append(' ');
            modified.get("end");
        }
    }

    static class TalkingUI extends SomeUI{
        @Override public void showInfoFade(String info){ told.append("info ").append(info).append(' '); }
        @Override public void showInfo(String info){ told.append("showInfo ").append(info).append(' '); }
        @Override public void showErrorMessage(String text){ told.append("error ").append(text).append(' '); }
        @Override public void showConfirm(String title, String text, Runnable confirmed){
            told.append("confirm ").append(title).append(' ').append(text).append(' ');
            confirmed.run();
        }
    }

    /** Clicks the nth element of a class in the dialog on top, again from the first after the last. Tells if it has none. */
    static <T extends Element> void click(Class<T> type, int n, Boolf<Element> filter){
        Seq<T> found = all(type, filter);
        if(found.isEmpty()) told.append("none ");
        else found.get(n % found.size).fireClick();
    }

    static <T extends Element> Seq<T> all(Class<T> type, Boolf<Element> filter){
        Seq<T> found = new Seq<>();
        Element top = Core.scene.getDialog();
        // one that hides can leave the one under it without the focus
        if(top == null) for(Element e : Core.scene.root.getChildren()) if(e instanceof Dialog) top = e;
        if(top != null) ((Group)top).forEach(e -> { if(type.isInstance(e) && filter.get(e)) found.add((T)e); });
        return found;
    }

    static boolean clicks(Element e){
        for(var l : e.getListeners()) if(l instanceof ClickListener) return true;
        return false;
    }

    static MapObjectivesDialog dialog;

    static String where(Seq<MapObjective> objectives){
        StringBuilder s = new StringBuilder();
        for(MapObjective o : objectives){
            s.append(o.getClass().getSimpleName()).append('@').append(o.editorX).append(',').append(o.editorY).append('<');
            for(MapObjective parent : o.parents) s.append(objectives.indexOf(parent)).append(',');
            s.append(' ');
        }
        return s.toString();
    }

    /** A case with every step that isn't of the objectives alone. */
    static Case acted(String... typed){
        Case c = dialog(typed);
        c.ops.put("x", v -> mouseX = (int)v);
        c.ops.put("y", v -> mouseY = (int)v);
        c.ops.put("down", v -> told.append(Core.scene.touchDown(mouseX, mouseY, (int)v, KeyCode.mouseLeft)).append(' '));
        c.ops.put("right", v -> told.append(Core.scene.touchDown(mouseX, mouseY, (int)v, KeyCode.mouseRight)).append(' '));
        c.ops.put("drag", v -> Core.scene.touchDragged(mouseX, mouseY, (int)v));
        c.ops.put("up", v -> Core.scene.touchUp(mouseX, mouseY, (int)v, KeyCode.mouseLeft));
        c.ops.put("wait", v -> Threads.sleep(120));
        c.ops.put("time", v -> Time.time = v);
        c.ops.put("key", v -> tapped = v == 0 ? null : v == 1 ? KeyCode.c : KeyCode.v);
        c.ops.put("clip", v -> clipboard = v < 0 ? null : typed[(int)v]);
        c.ops.put("icon", v -> click(ImageButton.class, (int)v, e -> true));
        c.ops.put("choice", v -> click(TextButton.class, (int)v, e -> true));
        c.ops.put("pick", v -> click(TextButton.class, (int)v, e -> !((TextButton)e).getText().toString().contains("back")));
        c.ops.put("image", v -> click(Image.class, (int)v, VectorsEditorObjectives::clicks));
        c.ops.put("other", v -> click(Button.class, (int)v, e -> !(e instanceof ImageButton || e instanceof TextButton || e instanceof Connector)));
        c.ops.put("checks", v -> all(CheckBox.class, e -> true).each(Element::fireClick));
        c.ops.put("write", v -> {
            Seq<TextField> found = all(TextField.class, e -> true);
            if((int)v / 100 >= found.size){
                told.append("none ");
                return;
            }
            TextField field = found.get((int)v / 100);
            field.setProgrammaticChangeEvents(true);
            field.setText(typed[(int)v % 100]);
            told.append(field.isValid()).append(' ');
        });
        c.ops.put("fill", v -> {
            int i = (int)v;
            for(TextField field : all(TextField.class, e -> true)){
                field.setProgrammaticChangeEvents(true);
                field.setText(typed[i++ % typed.length]);
                told.append(field.isValid()).append(' ');
            }
        });
        c.ops.put("mobile", v -> Vars.mobile = v > 0);
        return c;
    }

    static Field shownPressed;

    /** Until when the canvas looks pressed, by the machine's clock. */
    static long shownPressed(){
        try{
            if(shownPressed == null) (shownPressed = MapObjectivesCanvas.class.getDeclaredField("visualPressed")).setAccessible(true);
            return shownPressed.getLong(dialog.canvas);
        }catch(ReflectiveOperationException e){
            throw new RuntimeException(e);
        }
    }

    static void shownPressed(long time){
        try{
            shownPressed.setLong(dialog.canvas, time);
        }catch(ReflectiveOperationException e){
            throw new RuntimeException(e);
        }
    }

    static Case objectives(Func<Integer, Seq<MapObjective>> lists, String... typed){
        Case c = acted(typed);
        c.build = root -> dialog = new MapObjectivesDialog();
        c.ops.put("wait", v -> {
            Threads.sleep(120);
            if(shownPressed() > Time.millis()) shownPressed(0);
        });
        c.ops.put("held", v -> {
            if(shownPressed() > 0) shownPressed(Long.MAX_VALUE);
        });
        c.ops.put("over", v -> pointer(nth(Connector.class, (int)v), InputEvent.InputEventType.enter));
        c.ops.put("out", v -> pointer(nth(Connector.class, (int)v), InputEvent.InputEventType.exit));
        c.ops.put("tell", v -> told.append(JsonIO.write(new MapObjectives(dialog.canvas.objectives))).append(' ').append(where(dialog.canvas.objectives)));
        c.ops.put("show", v -> dialog.show(lists.get((int)v), out -> told.append("out ").append(where(out))));
        c.ops.put("team", v -> MapObjectivesDialog.showTeamSelect(v > 0, team -> told.append(team).append(' ')));
        return c;
    }

    static <T extends MapObjective> T at(T o, int x, int y){
        o.editorX = x;
        o.editorY = y;
        return o;
    }

    // what a dialog leaves with takes a frame to end and two more to go, so three follow each that closes

    /** The canvas is 800 by 600, and a tile of its grid 60: an objective is 300 by 120. */
    static Case canvas(){
        String good = "[{class:Timer,text:abc,duration:90,parents:[],editorPos:196612},{class:Item,item:lead,amount:12,parents:[0],editorPos:655364}]";
        Case c = objectives(n -> switch(n){
            case 0 -> new Seq<>();
            case 1 -> {
                MapObjective a = at(new ItemObjective(Items.lead, 5), 0, 2), b = at(new TimerObjective("abc", 60f), 6, 2), d = at(new FlagObjective(), 0, 5);
                d.parents.add(a);
                yield Seq.with(a, b, d);
            }
            // made by a program, few and many
            case 2 -> {
                MapObjective a = new ItemObjective(Items.lead, 5), b = new ResearchObjective(null), d = at(new BuildCountObjective(null, 2), 4, 4);
                b.parents.add(a);
                d.parents.add(a, b);
                yield Seq.with(a, b, d);
            }
            default -> {
                Seq<MapObjective> all = new Seq<>();
                for(int i = 0; i < n; i++) all.add(new DestroyUnitsObjective(i));
                yield all;
            }
        }, "", "[abc", "abc", good, "{class:Flag,flag:abc}", "{class:nothing}");
        Seq<Object> s = Seq.with("time", 30, "show", 0, "act", 0.5, "draw", 0, "tell", 0, "back", 0, "act", 1, "act", 0, "act", 0, "show", 1, "act", 0.5, "draw", 0);
        // a line from a child to a parent, and away again; time moves what goes along it
        s.addAll("x", 270, "y", 180, "over", 1, "act", 0.1, "draw", 0, "down", 0, "x", 420, "y", 300, "drag", 0, "time", 100, "draw", 0, "over", 2, "over", 3, "act", 0.1, "x", 390, "y", 180, "drag", 0, "draw", 0, "up", 0, "act", 0.1, "tell", 0, "draw", 0, "out", 1, "out", 2, "out", 3);
        s.addAll("x", 270, "y", 180, "down", 0, "x", 390, "drag", 0, "draw", 0, "up", 0, "tell", 0);
        // from a parent to a child, and onto what it can't go to
        s.addAll("x", 390, "y", 190, "down", 0, "x", 270, "y", 370, "drag", 0, "time", 250, "draw", 0, "up", 0, "tell", 0, "draw", 0, "x", 390, "y", 190, "down", 0, "x", 270, "y", 370, "drag", 0, "draw", 0, "up", 0, "tell", 0);
        s.addAll("x", 270, "y", 180, "down", 0, "y", 370, "drag", 0, "draw", 0, "up", 0, "x", 270, "y", 180, "down", 0, "x", 30, "drag", 0, "up", 0, "x", 270, "down", 0, "x", 700, "y", 480, "drag", 0, "up", 0, "tell", 0);
        // a second pointer on another connector, which stays
        s.addAll("x", 270, "y", 180, "down", 0, "down", 1, "x", 390, "down", 1, "drag", 1, "up", 1, "drag", 0, "up", 1, "up", 0, "tell", 0, "x", 390, "y", 180, "down", 0, "x", 270, "y", 370, "drag", 0, "up", 0, "tell", 0);
        // a line that's all but flat, and one from where it was pressed
        s.addAll("show", 1, "act", 0.1, "x", 260, "y", 192, "down", 0, "draw", 0, "x", 420, "y", 181, "drag", 0, "draw", 0, "y", 180, "drag", 0, "draw", 0, "up", 0);
        // to a parent that has another child
        s.addAll("show", 1, "act", 0.1, "x", 558, "y", 180, "down", 0, "x", 30, "drag", 0, "draw", 0, "up", 0, "tell", 0);
        // a tile: onto another, in one cell of another, where there's room, and with a second pointer on it
        s.addAll("x", 150, "y", 225, "down", 0, "draw", 0, "x", 170, "y", 400, "drag", 0, "draw", 0, "up", 0, "act", 0.1, "tell", 0, "draw", 0);
        s.addAll("x", 150, "y", 225, "down", 0, "x", 212, "y", 226, "drag", 0, "draw", 0, "x", 273, "drag", 0, "draw", 0, "up", 0, "tell", 0, "x", 150, "y", 225, "down", 0, "y", 290, "drag", 0, "draw", 0, "up", 0, "tell", 0);
        s.addAll("x", 150, "y", 250, "down", 0, "x", 300, "y", 380, "drag", 0, "x", 560, "y", 470, "drag", 0, "down", 1, "draw", 0, "up", 0, "up", 1, "act", 0.1, "tell", 0, "draw", 0, "y", 500, "down", 0, "down", 1, "x", 590, "drag", 0, "drag", 1, "draw", 0, "up", 1, "x", 620, "drag", 0, "up", 0, "tell", 0);
        // the board, with nothing there, and as far as it goes
        s.addAll("x", 780, "y", 150, "down", 0, "x", 700, "y", 200, "drag", 0, "x", 650, "y", 220, "drag", 0, "act", 0.1, "draw", 0, "x", 9000, "y", 8000, "drag", 0, "act", 0.1, "draw", 0, "x", -9000, "y", -9000, "drag", 0, "act", 0.1, "draw", 0, "up", 0);
        // one more objective: where there's room and where there's none, then no more
        s.addAll("show", 1, "act", 0.1, "choice", 1, "act", 0.5, "draw", 0, "choice", 7, "act", 1, "act", 0, "act", 0, "wait", 0, "x", 500, "y", 400, "draw", 0, "x", 300, "y", 200, "draw", 0, "down", 0, "up", 0, "tell", 0, "x", 500, "y", 400, "down", 0, "draw", 0, "up", 0, "act", 0.1, "tell", 0, "down", 0, "up", 0, "tell", 0);
        s.addAll("choice", 1, "act", 0.5, "choice", 3, "act", 1, "act", 0, "act", 0, "right", 0, "up", 0, "x", 700, "y", 200, "down", 0, "up", 0, "right", 0, "up", 0, "tell", 0, "icon", 1, "act", 0.1, "tell", 0);
        // one that can't go there: how it's shown while it's pressed, for a while after, and then
        s.addAll("show", 1, "act", 0.1, "choice", 1, "act", 0.5, "choice", 3, "act", 1, "act", 0, "act", 0, "x", 200, "y", 200, "down", 0, "wait", 0, "draw", 0, "up", 0, "wait", 0, "draw", 0, "down", 0, "up", 0, "held", 0, "draw", 0, "wait", 0, "draw", 0, "tell", 0);
        // at each corner of the board, a cell too far and as far as it goes
        for(int[] corner : new int[][]{{9000, 9000, 1, 1}, {-19000, -19000, -1, -1}}){
            s.addAll("x", 400, "y", 300, "down", 0, "x", corner[0], "y", corner[1], "drag", 0, "up", 0, "wait", 0);
            for(int[] at : new int[][]{{100, 40}, {108, 150}, {156, 150}, {300, -10}, {300, 30}, {300, 78}}) s.addAll("x", corner[2] > 0 ? at[0] : 800 - at[0], "y", corner[3] > 0 ? at[1] : 600 - at[1], "draw", 0);
        }
        // opened again, it's forgotten
        s.addAll("show", 1, "act", 0.1, "x", 500, "y", 450, "draw", 0, "down", 0, "up", 0, "tell", 0);
        // the menu
        s.addAll("choice", 2, "act", 0.5, "draw", 0, "choice", 1, "choice", 0, "act", 1, "act", 0, "act", 0, "choice", 2, "act", 0.5, "choice", 2, "act", 1, "act", 0, "act", 0, "tell", 0, "choice", 2, "act", 0.5, "choice", 0, "choice", 1, "act", 1, "act", 0, "act", 0, "tell", 0);
        for(int clip : new int[]{0, 1, 2, 3}){
            s.addAll("clip", clip, "choice", 2, "act", 0.5, "choice", 1);
            if(clip % 2 == 0) s.addAll("back", 0); // it can't be loaded, and the menu stays
            s.addAll("act", 1, "act", 0, "act", 0, "tell", 0);
        }
        // copied and pasted: under the mouse, and beside it
        for(int[] at : new int[][]{{330, 340}, {60, 100}, {180, 300}, {479, 299}, {481, 361}}) s.addAll("x", at[0], "y", at[1], "key", 1, "act", 0.1, "key", 0);
        s.addAll("clip", 4, "x", 400, "y", 540, "key", 2, "act", 0.1, "act", 0.1, "tell", 0);
        for(int clip : new int[]{-1, 0, 1, 5, 4}) s.addAll("clip", clip, "x", 300 + clip * 40, "y", 180, "key", 2, "act", 0.1, "key", 0, "tell", 0);
        s.addAll("back", 0, "act", 1, "act", 0, "act", 0, "show", 2, "act", 0.1, "draw", 0, "tell", 0, "show", 14, "act", 0.1, "tell", 0, "show", 15, "tell", 0, "show", 40, "act", 0.1, "tell", 0, "choice", 0, "act", 1, "act", 0, "act", 0);
        s.addAll("team", 0, "act", 0.5, "image", 3, "act", 1, "act", 0, "act", 0, "team", 1, "act", 0.5, "image", 1, "act", 1, "act", 0, "act", 0, "team", 1, "act", 0.5, "icon", 0, "act", 1, "act", 0, "act", 0);
        c.steps = s.toArray(Object.class);
        return c;
    }

    /** Where there's no mouse, a tap says where the new objective goes and a button puts it there. */
    static Case mobile(){
        Case c = objectives(n -> new Seq<>());
        Cons<arc.scene.ui.layout.Table> build = c.build;
        c.build = root -> {
            Vars.mobile = true;
            build.get(root);
        };
        c.steps = new Object[]{"show", 0, "act", 0.5, "choice", 1, "act", 0.5, "choice", 4, "act", 1, "act", 0, "act", 0, "wait", 0, "draw", 0, "x", 400, "y", 300, "down", 0, "up", 0, "act", 0.1, "wait", 0, "draw", 0, "tell", 0, "choice", 4, "act", 0.1, "tell", 0, "choice", 1, "act", 0.5, "choice", 5, "act", 1, "act", 0, "act", 0, "choice", 3, "act", 0.1, "draw", 0, "tell", 0, "mobile", 0};
        return c;
    }

    static ObjectiveMarker[] markers(){
        Seq<ObjectiveMarker> all = new Seq<>();
        for(var type : MapObjectives.allMarkerTypes) all.add(type.get());
        return all.toArray(ObjectiveMarker.class);
    }

    static final String[] TYPED = {"12", "abc", "-3", "0.5", "", "1e2", "300", "7", "-", "b c", ".25"};

    /** Every objective's fields and every marker's, with something typed in each. */
    static Case fields(){
        Case c = objectives(n -> {
            MapObjective o = MapObjectives.allObjectiveTypes.get(n % 13).get();
            if(n >= 13) o.markers = new ObjectiveMarker[]{markers()[n - 13]};
            return Seq.with(at(o, 0, 2));
        }, TYPED);
        Seq<Object> s = new Seq<>();
        for(int n = 0; n < 21; n++){
            s.addAll("show", n, "act", 0.5, "icon", 0, "act", 0.5);
            if(n % 6 == 0) s.addAll("draw", 0);
            s.addAll("fill", n, "act", 0.1, "tell", 0, "fill", n + 5, "checks", 0, "act", 0.1, "tell", 0, "checks", 0, "tell", 0, "back", 0, "back", 0, "act", 1, "act", 0, "act", 0);
        }
        c.steps = s.toArray(Object.class);
        return c;
    }

    /** The buttons of the fields, whichever comes: what they open, and the lists that they change. */
    /** What's chosen from, left with nothing chosen: by going back, and by a click outside, which fades it. */
    static Case select(){
        Case c = objectives(n -> {
            MapObjective o = n == 1 ? new DestroyBlocksObjective(Blocks.router, Team.crux, new Point2(1, 2)) : new FlagObjective();
            if(n == 2) o.markers = new ObjectiveMarker[]{new TextMarker("abc", 80f, 160f)};
            if(n == 3){
                QuadMarker quad = new QuadMarker();
                for(int i = 0; i < quad.vertices.length; i++) if(i % 6 != 2 && i % 6 != 5) quad.vertices[i] = i * 1.5f + 1f;
                o.markers = new ObjectiveMarker[]{quad};
            }
            return Seq.with(at(o, 0, 2));
        }, TYPED);
        Seq<Object> s = new Seq<>();
        s.addAll("show", 1, "act", 0.5, "icon", 0, "act", 0.5);
        for(int i = 1; i < 3; i++) s.addAll("other", i, "act", 0.5, "draw", 0, "back", 0, "act", 1, "act", 0, "act", 0, "tell", 0);
        s.addAll("back", 0, "act", 1, "act", 0, "act", 0, "show", 2, "act", 0.5, "icon", 0, "act", 0.5, "other", 1, "act", 0.1, "draw", 0, "act", 0.5, "x", 5, "y", 5, "down", 0, "up", 0, "act", 0.1, "draw", 0, "act", 0.1, "act", 0.15, "act", 0, "act", 0, "down", 0, "up", 0, "tell", 0, "draw", 0);
        s.addAll("back", 0, "act", 1, "act", 0, "act", 0, "show", 3, "act", 0.5, "icon", 0, "act", 0.5, "draw", 0, "tell", 0);
        c.steps = s.toArray(Object.class);
        return c;
    }

    /** A list of four, each of its buttons pressed and each of its texts written; what's beside an objective, which isn't copied; and what a map may lack. */
    static Case lists(){
        Case c = objectives(n -> {
            if(n == 1) return Seq.with(at(new FlagObjective(), -999, 2), at(new TimerObjective("abc", 60f), 9, 5));
            if(n == 2) return Seq.with(at(new TimerObjective("abc", 60f), 9, 5), at(new FlagObjective(), 0, -999));
            if(n == 3) return Seq.with(at(new ResearchObjective(null), 0, 2), at(new BuildCountObjective(null, 2), 0, 5));
            FlagObjective o = new FlagObjective();
            if(n == 0) o.flagsAdded = new String[]{"a", "b", "c", "x"};
            else o.markers = new ObjectiveMarker[]{new PointMarker(1, 0), new PointMarker(2, 0), new PointMarker(3, 0), new PointMarker(4, 0)};
            return Seq.with(at(o, 4, 3));
        }, TYPED);
        Seq<Object> s = Seq.with("show", 0, "act", 0.1, "tell", 0);
        for(int[] at : new int[][]{{210, 270}, {270, 270}, {510, 270}, {570, 270}, {390, 150}, {390, 210}, {390, 270}, {390, 330}}) s.addAll("x", at[0], "y", at[1], "key", 1, "act", 0.1, "key", 0);
        s.addAll("icon", 0, "act", 0.5, "draw", 0);
        for(int i = 0; i < 3; i++) s.addAll("fill", i, "act", 0.1, "tell", 0);
        s.addAll("back", 0, "act", 1, "act", 0, "act", 0);
        for(int i = 0; i < 18; i++) s.addAll("show", i < 5 ? 0 : 4, "act", 0.1, "icon", 0, "act", 0.5, "icon", i, "act", 0.1, "tell", 0, "back", 0, "act", 1, "act", 0, "act", 0);
        for(int n = 1; n < 4; n++) s.addAll("show", n, "act", 0.1, "tell", 0);
        s.addAll("icon", 0, "act", 0.5, "draw", 0, "back", 0, "act", 1, "act", 0, "act", 0, "icon", 2, "act", 0.5, "draw", 0);
        c.steps = s.toArray(Object.class);
        return c;
    }

    static Case buttons(){
        Case c = objectives(n -> {
            MapObjective o = switch(n){
                case 0 -> new ResearchObjective(Items.lead);
                case 1 -> new BuildCountObjective(Blocks.router, 3);
                case 2 -> new DestroyBlocksObjective(Blocks.router, Team.crux, new Point2(1, 2), new Point2(3, 4), new Point2(-5, 6));
                case 3 -> new UnitCountObjective(UnitTypes.dagger, 3);
                case 4 -> new CoreItemObjective(Items.lead, 3);
                default -> new FlagObjective();
            };
            if(n == 5) o.flagsAdded = new String[]{"a", "b", "c"};
            if(n == 6) o.markers = markers();
            if(n == 7) o.markers = new ObjectiveMarker[]{new TextMarker("abc", 80f, 160f)};
            return Seq.with(at(o, 0, 2));
        }, TYPED);
        Seq<Object> s = new Seq<>();
        for(int n = 0; n < 5; n++){
            s.addAll("show", n, "act", 0.5, "icon", 0, "act", 0.5);
            for(int i = 0; i < 3; i++) s.addAll("other", i, "act", 0.5, "image", 7 - i, "act", 1, "act", 0, "act", 0, "tell", 0);
            s.addAll("back", 0, "act", 1, "act", 0, "act", 0, "back", 0, "act", 1, "act", 0, "act", 0);
        }
        for(int n : new int[]{2, 5, 6}){
            s.addAll("show", n, "act", 0.5, "icon", 0, "act", 0.5);
            for(int i = 0; i < 14; i++) s.addAll("icon", i * 5 + 1, "act", 0.1, "pick", i, "act", 1, "act", 0, "act", 0, "tell", 0);
            s.addAll("back", 0, "act", 1, "act", 0, "act", 0, "back", 0, "act", 1, "act", 0, "act", 0, "back", 0, "act", 1, "act", 0, "act", 0);
        }
        // the ways a text is aligned
        s.addAll("show", 7, "act", 0.5, "icon", 0, "act", 0.5);
        for(int i = 1; i < 4; i++) s.addAll("other", i, "act", 0.1, "act", 0.5, "draw", 0, "text", 4, "act", 0.1, "act", 1, "act", 0, "act", 0, "tell", 0);
        s.addAll("other", 2, "act", 0.5, "back", 0, "act", 1, "act", 0, "act", 0, "act", 0.1);
        c.steps = s.toArray(Object.class);
        return c;
    }

    /** What annotates each field that these dialogs show, for the port's table of it. */
    static String annotations(){
        StringJoiner types = new StringJoiner(",\n", "{\n", "\n}");
        Seq<Class<?>> classes = new Seq<>();
        for(var type : MapObjectives.allObjectiveTypes) classes.add(type.get().getClass());
        for(var type : MapObjectives.allMarkerTypes) classes.add(type.get().getClass());
        for(Class<?> type : classes){
            StringJoiner fields = new StringJoiner(", ", "[", "]");
            for(var e : JsonIO.json.getFields(type).values()){
                StringJoiner of = new StringJoiner(" ");
                of.add(e.field.getName());
                for(Annotation a : e.field.getDeclaredAnnotations()){
                    if(a.annotationType().getDeclaringClass() == MapObjectives.class) of.add(a.annotationType().getSimpleName());
                    if(a instanceof Alignment align) of.add(align.hor() + " " + align.ver());
                }
                fields.add(str(of.toString()));
            }
            types.add(str(type.getSimpleName()) + ": " + fields);
        }
        return types.toString();
    }

    /** What each element was written as, and its number. */
    static final OrderedMap<String, Integer> elements = new OrderedMap<>();

    /** Writes a value again, with an element's number in its place. */
    static String shared(JsonValue v){
        if(v.isNull()) return "null";
        if(v.isBoolean()) return v.asBoolean() + "";
        if(!v.isObject() && !v.isArray()) return str(v.asString());
        StringJoiner s = new StringJoiner(", ", v.isObject() ? "{" : "[", v.isObject() ? "}" : "]");
        for(JsonValue child = v.child; child != null; child = child.next) s.add((v.isObject() ? str(child.name) + ": " : "") + shared(child));
        if(!v.isObject() || !v.has("class")) return s.toString();
        return elements.get(s.toString(), () -> elements.size) + "";
    }

    static String played(Case c) throws Exception{
        StringJoiner steps = new StringJoiner(",\n", "[\n", "\n]");
        Seq<String> trees = new Seq<>();
        for(JsonValue step : new JsonReader().parse(play(c))){
            // a number is an earlier step's, whose tree this is again
            trees.add(step.get(2).isNumber() ? trees.get(step.getInt(2)) : shared(step.get(2)));
            StringJoiner all = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < step.size; i++) all.add(i == 2 ? trees.peek() : shared(step.get(i)));
            steps.add(all.toString());
        }
        return steps.toString();
    }

    @Test
    public void write() throws Exception{
        record("editor-objectives", new ObjectMap<>(), VectorsEditorObjectives::cases);
    }

    static void cases(StringJoiner out) throws Exception{
        acting(() -> {
            StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}");
            cases.add("\"canvas\": " + played(canvas()));
            cases.add("\"mobile\": " + played(mobile()));
            cases.add("\"fields\": " + played(fields()));
            cases.add("\"buttons\": " + played(buttons()));
            cases.add("\"select\": " + played(select()));
            cases.add("\"lists\": " + played(lists()));
            out.add(sharedElements()).add("\"cases\": " + cases).add("\"annotations\": " + annotations());
        });
    }

    interface Acts{
        void run() throws Exception;
    }

    /** The elements that the cases played since acting began have. */
    static String sharedElements(){
        return "\"elements\": [\n" + elements.orderedKeys().toString(",\n") + "\n]";
    }

    /** Runs with a mouse, a clipboard and an interface that say what's asked of them, and each content named and drawn. */
    static void acting(Acts run) throws Exception{
        host();
        // a button looks pressed for a while after it was, by the machine's clock: for no time here, so that no step depends on it
        float duration = ClickListener.visualPressedDuration;
        ClickListener.visualPressedDuration = 0f;
        elements.clear();
        mouseX = mouseY = 0;
        tapped = null;
        clipboard = null;
        Application app = Core.app;
        SomeApp mine = unmade(SomeApp.class);
        for(Field f : HeadlessApplication.class.getDeclaredFields()) if(!Modifier.isStatic(f.getModifiers())){
            f.setAccessible(true);
            f.set(mine, f.get(app));
        }
        Core.app = mine;
        Core.input = new SomeInput();
        TalkingUI ui = unmade(TalkingUI.class);
        ui.picker = unmade(SomePicker.class);
        ui.logic = unmade(SomeLogicDialog.class);
        Vars.ui = ui;
        for(ContentType type : ContentType.all) for(Content content : Vars.content.getBy(type)) if(content instanceof UnlockableContent u){
            u.uiIcon = Core.atlas.find(u.name);
            u.localizedName = u.name;
        }
        try{
            run.run();
        }finally{
            Core.app = app;
            ClickListener.visualPressedDuration = duration;
        }
    }
}
