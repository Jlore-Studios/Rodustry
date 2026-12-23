// Rodustry: original file (GPL-3.0).
// The ui lane's vectors for mindustry.ui.Minimap and mindustry.editor.WaveGraph. Written to
// RODUSTRY_OUT/vectors/uimaps.json for tests/core/ui/Maps.spec.luau, in the format of VectorsUiScreens.java:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java \
//     tools/extract/VectorsUiMenus.java tools/extract/VectorsUiFragments.java tools/extract/VectorsUiMaps.java
//
// The steps are VectorsUiFragments.java's, and: "down", "drag" and "up" are the first finger's or the mouse's left button,
// "right" and "unright" its right one, and "down2", "drag2" and "up2" a second finger's, each at what "mouse" says.
// "move" moves the mouse there, and says it's over what it's over, which a scene does on a desktop alone. "wheel" turns the wheel where the scene listens for it. A graph's units keep their order, which upstream's hash table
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
            tell("drawEntities", bits(x, y, w, h), fullView);
            Draw.rect("whiteui", x, y, 5f, 6f);
        }
    }
    static class Big extends MinimapFragment{
        @Override public void toggle(){ tell("toggle"); }
    }
    static class Camera extends DesktopInput{
        @Override public void panCamera(Vec2 position){ tell("panCamera", bits(position.x, position.y)); }
    }

    static void pointers(Case c){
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
        c.ops.put("right", n -> tell(Core.scene.touchDown((int)mouseX, (int)mouseY, 0, KeyCode.mouseRight)));
        c.ops.put("unright", n -> tell(Core.scene.touchUp((int)mouseX, (int)mouseY, 0, KeyCode.mouseRight)));
        c.ops.put("wheel", n -> tell(Core.scene.scrolled(0f, n)));
    }

    static Case minimap(boolean mobile){
        Object[] steps = {
            "act", 0.1, "draw", 0, "do", 1, "draw", 0, "do", 2, "draw", 0, "do", 3, "act", 0.1, "draw", 0, "do", 4, "act", 0.1,
            // over it the wheel zooms, and past it it doesn't
            "mouse", 60070, "move", 0, "wheel", 1.5, "mouse", 700500, "move", 0, "move", 0, "wheel", 1, "mouse", 60070, "move", 0, "wheel", -2,
            // the big one, and what isn't a click
            "down", 0, "up", 0, "down", 0, "mouse", 64078, "drag", 0, "up", 0, "down", 0, "mouse", 130150, "drag", 0, "mouse", 64078, "drag", 0, "up", 0, "down", 0, "mouse", 78078, "drag", 0, "up", 0,
            "mouse", 64078, "down", 0, "mouse", 700500, "drag", 0, "up", 0, "mouse", 64078, "down", 0, "up", 0,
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
        ArrayList<Object> steps = new ArrayList<>(List.of("act", 0.1, "draw", 0, "act", 0.1, "draw", 0, "act", 0.1));
        for(int mode = 0; mode < 3; mode++) Collections.addAll(steps, "mode", mode, "mouse", 300300, "act", 0.1, "draw", 0, "mouse", 612250, "draw", 0);
        Collections.addAll(steps, "mode", 0);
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

    @Test
    void vectors() throws Exception{
        record("uimaps", ObjectMap.of("waves.units.hide", "ab", "waves.units.show", "ba c", "wavemode.counts", "a", "wavemode.totals", "bb", "wavemode.health", "cab"), out -> {
            StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}");
            cases.add("\"minimap\": " + play(minimap(false)));
            cases.add("\"minimap mobile\": " + play(minimap(true)));
            cases.add("\"graph empty\": " + play(graph(0)));
            cases.add("\"graph\": " + play(graph(1)));
            cases.add("\"graph large\": " + play(graph(2)));
            out.add("\"cases\": " + cases);
        });
    }
}
