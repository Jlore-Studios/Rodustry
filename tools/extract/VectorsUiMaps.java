// Rodustry: original file (GPL-3.0).
// The ui lane's vectors for mindustry.ui.Minimap, mindustry.editor.WaveGraph and what UI.loadSync sets up. Written to
// RODUSTRY_OUT/vectors/uimaps.json for tests/core/ui/Maps.spec.luau, in the format of VectorsUiScreens.java:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java \
//     tools/extract/VectorsUiMenus.java tools/extract/VectorsUiFragments.java tools/extract/VectorsUiMaps.java
//
// The steps are VectorsUiFragments.java's, and: "down", "drag" and "up" are the first finger's or the mouse's left button,
// "right" and "unright" its right one, and "down2", "drag2" and "up2" a second finger's, each at what "mouse" says.
// "move" moves the mouse there, and says it's over what it's over, which a scene does on a desktop alone. "hold" says whether the left button is down, which a drag asks. "wheel" turns the wheel where the scene listens for it. "clip" says what part of the screen is drawn on. A graph's units keep their order, which upstream's hash table
// loses when one is hidden.
package rodustry;

import arc.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.input.*;
import arc.math.geom.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.editor.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.graphics.*;
import mindustry.input.*;
import mindustry.type.*;
import mindustry.ui.*;
import mindustry.ui.fragments.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.util.*;

import static rodustry.VectorsUiFragments.*;
import static rodustry.VectorsUiMenus.*;
import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;

public class VectorsUiMaps{
    static TextureRegion region;
    static Texture texture;

    static class Small extends MinimapRenderer{
        @Override public TextureRegion getRegion(){ return region; }
        @Override public Texture getTexture(){ return texture; }
        @Override public void zoomBy(float amount){ tell("zoomBy", bits(amount)); }
        @Override public void setZoom(float amount){ tell("setZoom", bits(amount)); }
        @Override public void drawEntities(float x, float y, float w, float h, boolean fullView){
            tell("drawEntities", bits(x, y, w, h), fullView, bits(Draw.getColor().a), clip());
            Draw.rect("whiteui", x, y, 5f, 6f);
        }
    }
    static class Big extends MinimapFragment{
        @Override public void toggle(){ tell("toggle"); }
    }
    static class Camera extends DesktopInput{
        @Override public void panCamera(Vec2 position){ tell("panCamera", bits(position.x, position.y)); }
    }

    /** Where what is drawn now shows. */
    static String clip(){
        Rect view = ScissorStack.getViewport();
        return bits(view.x, view.y, view.width, view.height);
    }

    static void pointers(Case c){
        c.ops.put("clip", n -> tell("clip", clip()));
        c.ops.put("move", n -> {
            Core.scene.mouseMoved((int)mouseX, (int)mouseY);
            var hit = Core.scene.hit(mouseX, mouseY, true);
            if(hit != null) VectorsUiScreens.pointer(hit, arc.scene.event.InputEvent.InputEventType.enter);
            Core.scene.act(0.1f);
        });
        c.ops.put("down", n -> tell(Core.scene.touchDown((int)mouseX, (int)mouseY, 0, KeyCode.mouseLeft)));
        c.ops.put("drag", n -> tell(Core.scene.touchDragged((int)mouseX, (int)mouseY, 0)));
        c.ops.put("up", n -> tell(Core.scene.touchUp((int)mouseX, (int)mouseY, 0, KeyCode.mouseLeft)));
        c.ops.put("down2", n -> tell(Core.scene.touchDown((int)mouseX, (int)mouseY, 1, KeyCode.mouseLeft)));
        c.ops.put("drag2", n -> tell(Core.scene.touchDragged((int)mouseX, (int)mouseY, 1)));
        c.ops.put("up2", n -> tell(Core.scene.touchUp((int)mouseX, (int)mouseY, 1, KeyCode.mouseLeft)));
        c.ops.put("hold", n -> {
            if(n > 0) Core.input.getKeyboard().keyDown(KeyCode.mouseLeft);
            else Core.input.getKeyboard().keyUp(KeyCode.mouseLeft);
            Core.input.getKeyboard().postUpdate();
        });
        c.ops.put("right", n -> tell(Core.scene.touchDown((int)mouseX, (int)mouseY, 0, KeyCode.mouseRight)));
        c.ops.put("unright", n -> tell(Core.scene.touchUp((int)mouseX, (int)mouseY, 0, KeyCode.mouseRight)));
        c.ops.put("wheel", n -> tell(Core.scene.scrolled(0f, n)));
    }

    static Case minimap(boolean mobile){
        Object[] steps = {
            "act", 0.1, "draw", 0, "do", 1, "draw", 0, "do", 2, "draw", 0, "do", 3, "act", 0.1, "draw", 0, "clip", 0, "do", 4, "act", 0.1,
            // over it the wheel zooms, and past it it doesn't
            "mouse", 60070, "move", 0, "wheel", 1.5, "mouse", 700500, "move", 0, "move", 0, "wheel", 1, "mouse", 60070, "move", 0, "wheel", -2,
            // the big one, and what isn't a click
            "down", 0, "up", 0, "down", 0, "mouse", 64078, "drag", 0, "up", 0, "down", 0, "mouse", 130150, "drag", 0, "mouse", 64078, "drag", 0, "up", 0, "down", 0, "mouse", 78078, "drag", 0, "up", 0,
            "mouse", 64078, "down", 0, "mouse", 700500, "drag", 0, "up", 0, "mouse", 64078, "down", 0, "up", 0,
            "hold", 1, "mouse", 60070, "down", 0, "mouse", 64078, "drag", 0, "up", 0, "mouse", 60070, "down", 0, "mouse", 60084, "drag", 0, "mouse", 60070, "drag", 0, "up", 0, "mouse", 60070, "down", 0, "mouse", 60083, "drag", 0, "up", 0, "hold", 0,
            // where the right button looks
            "right", 0, "unright", 0, "mouse", 20030, "right", 0, "unright", 0, "mouse", 170160, "right", 0, "unright", 0, "do", 0, "right", 0, "unright", 0, "draw", 0, "do", 1, "do", 5, "mouse", 100090, "right", 0, "unright", 0, "down", 0, "mouse", 100190, "drag", 0, "up", 0,
            "act", 0.1, "draw", 0};
        float[] alpha = {1f};
        Case c = scene(root -> {
            try{
                Vars.mobile = mobile;
                Vars.renderer = blank(Renderer.class);
                set(Vars.renderer, Renderer.class, "minimap", blank(Small.class));
                Vars.control.input = blank(Camera.class);
                Vars.ui.minimapfrag = blank(Big.class);
                region = null;
                texture = null;
                root.left().bottom().add(new Minimap()).pad(7.3f);
                root.update(() -> root.color.a = alpha[0]);
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        }, n -> {
            switch((int)n){
                case 0 -> region = null;
                case 1 -> region = new TextureRegion(pages[0], 100, 50, 300, 200);
                case 2 -> texture = pages[0];
                case 3 -> alpha[0] = 0.5f;
                case 4 -> alpha[0] = 1f;
                case 5 -> {
                    Vars.world.tiles = new mindustry.world.Tiles(70, 130);
                }
            }
        }, steps);
        pointers(c);
        c.after = () -> Vars.renderer = null;
        return c;
    }

    static void digits(boolean add){
        var data = Fonts.outline.getData();
        for(int i = 0; i < 10; i++) data.setGlyph('0' + i, add ? data.getGlyph("abcxMFEabc".charAt(i)) : null);
    }

    static Case graph(int kind){
        UnitType[] types = {UnitTypes.dagger, UnitTypes.flare, UnitTypes.mace, UnitTypes.zenith, UnitTypes.dagger};
        WaveGraph[] graph = {null};
        ArrayList<Object> steps = new ArrayList<>(List.of("act", 0.1, "draw", 0, "clip", 0, "act", 0.1, "draw", 0, "act", 0.1));
        for(int mode = 0; mode < 3; mode++) Collections.addAll(steps, "mode", mode, "mouse", 300300, "act", 0.1, "draw", 0, "mouse", 612250, "draw", 0);
        Collections.addAll(steps, "mode", 0);
        if(kind == 0) for(double max : new double[]{-1, 0, 0.5, 1, 1.5, 2, 3, 4.9, 5, 5.5, 6, 9, 10, 11, 20, 49, 50, 55, 99, 100, 101, 500, 12345, 5e6}) Collections.addAll(steps, "step", max);
        // the edges, and the wave before the first
        for(int at : new int[]{40300, 10300, 60300, 80300, 100300, 740300, 780300, 400040, 400180, 400580, 400595}) Collections.addAll(steps, "mouse", at, "draw", 0);
        // the wheel, once the mouse is over it
        Collections.addAll(steps, "wheel", 1, "mouse", 400300, "move", 0, "wheel", 1, "draw", 0, "act", 0.1, "wheel", 3, "draw", 0, "act", 0.1, "wheel", -4, "wheel", -4, "wheel", -4, "wheel", -4, "wheel", -4, "wheel", -4, "wheel", -4, "draw", 0, "act", 0.1);
        for(int i = 0; i < 12; i++) Collections.addAll(steps, "wheel", 2);
        Collections.addAll(steps, "draw", 0, "act", 0.1, "draw", 0);
        for(int i = 0; i < 3; i++) Collections.addAll(steps, "wheel", -2);
        // dragged there and back
        Collections.addAll(steps, "draw", 0, "act", 0.1, "down", 0, "mouse", 250310, "drag", 0, "mouse", 90310, "drag", 0, "draw", 0, "act", 0.1, "up", 0, "mouse", 90300, "down", 0, "mouse", 160300, "drag", 0, "mouse", 170300, "drag", 0, "up", 0, "draw", 0, "act", 0.1);
        // pinched
        Collections.addAll(steps, "mouse", 300300, "down", 0, "mouse", 400300, "down2", 0, "mouse", 500310, "drag2", 0, "draw", 0, "mouse", 440310, "drag2", 0, "mouse", 280290, "drag", 0, "draw", 0, "act", 0.1, "mouse", 440310, "up2", 0, "mouse", 280290, "up", 0,
            "mouse", 200300, "down", 0, "mouse", 500300, "down2", 0, "mouse", 350300, "drag2", 0, "draw", 0, "mouse", 350300, "up2", 0, "mouse", 200300, "up", 0, "act", 0.1);
        // units hidden, one and all
        if(kind > 0){
            for(int b : new int[]{1, 2, 1, 0, 0, 2, 0, 0, 1, 0}) Collections.addAll(steps, "nth", b, "act", 0.1, "draw", 0);
            Collections.addAll(steps, "mode", 1, "draw", 0, "mode", 2, "draw", 0, "do", 1, "draw", 0, "act", 0.1, "draw", 0, "nth", 0, "act", 0.1, "draw", 0, "do", 3, "act", 0.1, "draw", 0, "do", 2, "act", 0.1, "draw", 0);
        }
        Case c = scene(root -> {
            digits(true);
            // whose alpha the units' colors take
            Tmp.c1.set(Color.white);
            for(UnitType type : types) type.uiIcon = Core.atlas.find(type.name);
            root.add(graph[0] = new WaveGraph()).size(560.3f, kind == 2 ? 300f : 400f);
            for(int i = 0; i < (kind == 0 ? 0 : types.length); i++){
                SpawnGroup group = new SpawnGroup(types[i]);
                group.begin = i * 2;
                group.end = kind == 2 ? 30 + i : SpawnGroup.never;
                group.unitScaling = 1 + i;
                group.unitAmount = kind == 2 ? 13 * (i + 1) : 1 + i;
                group.spacing = 1 + i % 3;
                group.max = kind == 2 ? 4000 : 20 + i;
                graph[0].groups.add(group);
            }
        }, n -> {
            switch((int)n){
                case 1 -> graph[0].groups.remove(0);
                case 2 -> Core.scene.resize(500, 420);
                case 3 -> graph[0].color.a = 0.5f;
            }
            if(n == 1) graph[0].rebuild();
        }, steps.toArray());
        pointers(c);
        // the axis' top for a most of so many
        c.ops.put("step", n -> {
            try{
                Method nextStep = WaveGraph.class.getDeclaredMethod("nextStep", float.class);
                nextStep.setAccessible(true);
                tell("step", nextStep.invoke(graph[0], n));
            }catch(ReflectiveOperationException e){
                throw new RuntimeException(e);
            }
        });
        c.ops.put("mode", n -> ((arc.scene.ui.Button)((arc.scene.Group)graph[0].getChildren().peek()).getChildren().get((int)n)).fireClick());
        var nth = c.ops.get("nth");
        c.ops.put("nth", n -> {
            nth.get(n);
            try{
                Field used = WaveGraph.class.getDeclaredField("used");
                used.setAccessible(true);
                ((OrderedSet<UnitType>)used.get(graph[0])).orderedItems().sort();
            }catch(ReflectiveOperationException e){
                throw new RuntimeException(e);
            }
        });
        c.after = () -> digits(false);
        return c;
    }

    /** What UI.loadSync sets up, and what it makes of dialogs, tooltips, clicks and settings that can't be saved. */
    static Case load(boolean mobile){
        Case c = scene(root -> {
            Vars.mobile = mobile;
            Fonts.def.getData().markupEnabled = Fonts.outline.getData().markupEnabled = false;
            Fonts.def.setOwnsTexture(true);
            Fonts.def.setUseIntegerPositions(false);
            Fonts.outline.setUseIntegerPositions(false);
            Core.assets = new arc.assets.AssetManager(){
                @Override public synchronized <T> Seq<T> getAll(Class<T> type, Seq<T> out){
                    tell("all", type.getSimpleName());
                    out.add((T)Fonts.def);
                    return out;
                }
            };
            Core.graphics = new arc.mock.MockGraphics(){
                @Override public int getWidth(){ return 700; }
                @Override public int getHeight(){ return 500; }
                @Override public int[] getSafeInsets(){ return new int[]{1, 2, 3, 4}; }
                @Override public Cursor newCursor(String name, int scale){
                    tell("cursor", name, scale);
                    return null;
                }
            };
        }, n -> {
            var tips = arc.scene.ui.Tooltip.Tooltips.getInstance();
            switch((int)n){
                case 0 -> {
                    float before = tips.offsetY;
                    int processors = Core.input.getInputProcessors().size;
                    Vars.ui.loadSync();
                    tell(Fonts.def.getData().markupEnabled, Fonts.outline.getData().markupEnabled, Fonts.def.ownsTexture(), Fonts.def.usesIntegerPositions(), Fonts.outline.usesIntegerPositions());
                    tell(bits(tips.offsetY - before), tips.animations, Core.input.getInputProcessors().size - processors, Core.input.getInputProcessors().peek() == Core.scene);
                    tell(bits(Core.scene.getWidth(), Core.scene.getHeight(), Core.scene.marginLeft, Core.scene.marginRight, Core.scene.marginTop, Core.scene.marginBottom));
                }
                case 1 -> new arc.scene.ui.Dialog("abc").show();
                case 2 -> Core.scene.getDialog().hide();
                case 3 -> {
                    arc.scene.ui.layout.Table shown = tips.create("ab").getContainer();
                    shown.pack();
                    tell(shown.getBackground() == Styles.black8, bits(shown.getWidth(), shown.getHeight()), ((arc.scene.ui.Label)shown.getChildren().first()).getText());
                }
                case 4 -> {
                    try{
                        Field handler = Settings.class.getDeclaredField("errorHandler");
                        handler.setAccessible(true);
                        ((arc.func.Cons<Throwable>)handler.get(Core.settings)).get(new RuntimeException("a"));
                    }catch(ReflectiveOperationException e){
                        throw new RuntimeException(e);
                    }
                }
                case 5 -> {
                    Sounds.uiButton = new arc.audio.Sound(){
                        @Override public int play(){
                            tell("click");
                            return 0;
                        }
                    };
                    arc.scene.event.ClickListener.clicked.run();
                }
            }
            for(var e : Core.scene.root.getChildren()) tell(e instanceof arc.scene.ui.Dialog, bits(e.color.a, e.x, e.y, e.getWidth(), e.getHeight()));
        }, "do", 0, "do", 1, "act", 0.05, "do", 9, "act", 0.04, "do", 9, "act", 0.02, "do", 9, "do", 2, "act", 0.05, "do", 9, "act", 0.06, "act", 0.01, "do", 9, "do", 3, "do", 4, "do", 9, "act", 0.1, "act", 0.1, "do", 9, "do", 5);
        c.after = () -> {
            arc.scene.event.ClickListener.clicked = () -> {};
            Core.settings.setErrorHandler(null);
        };
        return c;
    }

    @Test
    void vectors() throws Exception{
        record("uimaps", ObjectMap.of("waves.units.hide", "ab", "waves.units.show", "ba c", "wavemode.counts", "a", "wavemode.totals", "bb", "wavemode.health", "cab"), out -> {
            StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}");
            cases.add("\"minimap\": " + play(minimap(false)));
            cases.add("\"minimap mobile\": " + play(minimap(true)));
            cases.add("\"graph empty\": " + play(graph(0)));
            cases.add("\"graph\": " + play(graph(1)));
            cases.add("\"graph large\": " + play(graph(2)));
            // they load the interface again, so they come last
            cases.add("\"load\": " + play(load(false)));
            cases.add("\"load mobile\": " + play(load(true)));
            out.add("\"cases\": " + cases);
        });
    }
}
