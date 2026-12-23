// Rodustry: original file (GPL-3.0).
// The defense lane's vectors for the dialog of a map's waves, as VectorsEditorObjectives' cases are. Written to
// RODUSTRY_OUT/vectors/editor-waves.json for tests/core/editor/EditorWaves.spec.luau. Run it with:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java \
//     tools/extract/VectorsEditorDialogs.java tools/extract/VectorsEditorObjectives.java tools/extract/VectorsEditorWaves.java
//
// rules gives the map the groups with that number, spawns the world that many spawns, and card clicks a button as the
// mouse's left button does, and middle as its middle one. random makes waves by chance, which are only counted, and puts
// the groups before back. tell writes the dialog's groups, which of them is expanded, and whether they're the map's.
package rodustry;

import arc.*;
import arc.input.*;
import arc.math.geom.*;
import arc.scene.event.*;
import arc.scene.ui.*;
import arc.struct.*;
import mindustry.*;
import mindustry.ai.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.editor.*;
import mindustry.game.*;
import mindustry.maps.*;
import mindustry.type.*;
import mindustry.world.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.util.*;

import static rodustry.VectorsEditorDialogs.*;
import static rodustry.VectorsEditorObjectives.*;
import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;

public class VectorsEditorWaves{
    static final int W = 6, H = 5;

    static WaveInfoDialog waves;

    static Field field(String name) throws Exception{
        Field f = WaveInfoDialog.class.getDeclaredField(name);
        f.setAccessible(true);
        return f;
    }

    @SuppressWarnings("unchecked")
    static Seq<SpawnGroup> groups(){
        try{
            return (Seq<SpawnGroup>)field("groups").get(waves);
        }catch(Exception e){
            throw new RuntimeException(e);
        }
    }

    static SpawnGroup group(UnitType type, int begin, int end, int spacing){
        SpawnGroup out = new SpawnGroup(type);
        out.begin = begin;
        out.end = end;
        out.spacing = spacing;
        return out;
    }

    /** 0 has none, so the default waves are what's shown; 1 a few, two of them alike; 2 one. */
    static Seq<SpawnGroup> rules(int n){
        Seq<SpawnGroup> out = new Seq<>();
        if(n == 1){
            SpawnGroup dagger = group(UnitTypes.dagger, 4, 10, 1), flare = group(UnitTypes.flare, 2, SpawnGroup.never, 3), mace = group(UnitTypes.mace, 2, 40, 2);
            dagger.unitScaling = 2f;
            dagger.max = 30;
            flare.shields = 20.7f;
            flare.shieldScaling = 5f;
            flare.effect = StatusEffects.boss;
            flare.unitScaling = 0f;
            mace.effect = StatusEffects.none;
            mace.spawn = Point2.pack(1, 2);
            mace.team = Team.crux;
            mace.unitAmount = 3;
            mace.unitScaling = 0.7f;
            out.addAll(dagger, flare, mace, group(UnitTypes.horizon, 1, 5, 1), group(UnitTypes.horizon, 1, 5, 1));
        }else if(n == 2){
            out.add(group(UnitTypes.fortress, 0, 3, 1));
        }
        return out;
    }

    static void spawns(int n){
        Tiles tiles = Vars.world.resize(W, H);
        for(int i = 0; i < W * H; i++) tiles.set(i % W, i / W, new Tile(i % W, i / W, Blocks.stone, i < n ? Blocks.spawn : Blocks.air, Blocks.air));
    }

    /** Clicks the nth button that's no text or image, as the mouse's button does: fireClick would be every button at once. */
    static void card(int n, KeyCode button){
        for(arc.scene.event.EventListener l : all(Button.class, e -> e.getClass() == Button.class).get(n).getListeners()) if(l instanceof ClickListener c && c.getButton() == button) c.clicked(new InputEvent(), -1, -1);
    }

    static Case waves(){
        String good = "[{type:nova,begin:3,end:7,scaling:2,max:9},{type:zenith,effect:shocked,shields:12,spawn:65538,team:2}]";
        Case c = acted("", "3", "0", "12", "2.5", "x", "0.25", good, "[abc", "[]", "abc", "[{type:nothing}]", "7", "1");
        c.build = root -> {
            spawns(0);
            waves = new WaveInfoDialog();
        };
        c.ops.put("show", v -> waves.show());
        c.ops.put("rules", v -> Vars.state.rules.spawns = rules((int)v));
        c.ops.put("spawns", v -> spawns((int)v));
        c.ops.put("card", v -> card((int)v, KeyCode.mouseLeft));
        c.ops.put("middle", v -> card((int)v, KeyCode.mouseMiddle));
        c.ops.put("random", v -> {
            Seq<SpawnGroup> before = groups();
            Seq<SpawnGroup> copy = before.copy();
            ((Button)waves.buttons.getChildren().get(2)).fireClick();
            try{
                told.append(before.size).append(' ').append(groups() != before && groups().size > 3).append(' ').append(((arc.scene.Group)field("table").get(waves)).getChildren().size == groups().size).append(' ');
                field("groups").set(waves, copy);
                Method build = WaveInfoDialog.class.getDeclaredMethod("buildGroups");
                build.setAccessible(true);
                build.invoke(waves);
            }catch(ReflectiveOperationException e){
                throw new RuntimeException(e);
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        });
        // each field given more than it holds
        c.ops.put("long", v -> {
            for(TextField field : all(TextField.class, e -> true)){
                field.setProgrammaticChangeEvents(false);
                field.appendText("3".repeat(20));
                told.append(field.getText().length()).append(' ');
            }
        });
        c.ops.put("tell", v -> {
            try{
                told.append(Vars.maps.writeWaves(groups())).append(' ').append(groups().indexOf((SpawnGroup)field("expandedGroup").get(waves), true)).append(' ').append(Vars.state.rules.spawns == groups()).append(' ');
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        });
        Object[] closed = {"act", 1, "act", 0, "act", 0};
        Seq<Object> s = new Seq<>();
        // the default waves
        s.addAll("rules", 0, "show", 0, "act", 0.5, "draw", 0, "tell", 0, "random", 0, "act", 0.1, "back", 0).addAll(closed).addAll("tell", 0);
        // a few, by each order and the other way around
        s.addAll("rules", 1, "show", 0, "act", 0.5, "draw", 0, "tell", 0);
        for(int by : new int[]{1, 2}) s.addAll("icon", 21, "act", 0.5, "draw", 0, "choice", by).addAll(closed).addAll("tell", 0);
        s.addAll("icon", 21, "act", 0.5, "choice", 3, "act", 0.1, "tell", 0, "choice", 4).addAll(closed).addAll("draw", 0, "icon", 21, "act", 0.5, "draw", 0, "choice", 0).addAll(closed).addAll("tell", 0, "icon", 21, "act", 0.5, "choice", 3, "choice", 4).addAll(closed).addAll("tell", 0);
        // those of a wave, which stays when it's opened again, and those of a type
        for(int text : new int[]{1, 12, 5, 3}) s.addAll("write", text, "act", 0.1, "draw", 0);
        s.addAll("back", 0).addAll(closed).addAll("tell", 0, "rules", 1, "show", 0, "act", 0.5, "draw", 0, "write", 2, "act", 0.1, "write", 1, "write", 0, "act", 0.1);
        // the first wave, opened again
        s.addAll("write", 13, "back", 0).addAll(closed).addAll("rules", 1, "show", 0, "act", 0.5, "draw", 0, "write", 0, "act", 0.1);
        for(int type : new int[]{2, 3, 0}) s.addAll("icon", 0, "act", 0.5, "draw", 0, "other", type).addAll(closed).addAll("draw", 0, "tell", 0);
        // copied, by its button and by the mouse's middle button, one of two that are alike, and deleted
        s.addAll("icon", 1, "act", 0.1, "tell", 0, "icon", 4, "act", 0.1, "tell", 0, "icon", 5, "act", 0.1, "tell", 0, "icon", 4, "act", 0.1, "tell", 0, "draw", 0, "middle", 2, "act", 0.1, "tell", 0, "draw", 0, "back", 0).addAll(closed);
        // one, opened and closed, and each of its fields
        s.addAll("rules", 2, "show", 0, "act", 0.5, "card", 0, "act", 0.1, "draw", 0, "tell", 0, "card", 0, "act", 0.1, "draw", 0, "card", 0, "act", 0.1);
        for(int at = 1; at <= 8; at++){
            for(int text : new int[]{1, 0, 2, 4, 6, 13, 3}) s.addAll("write", at * 100 + text, "act", 0.1, "tell", 0);
            s.addAll("draw", 0);
        }
        // what it keeps of them, a wave without an end among them
        s.addAll("write", 200, "card", 0, "act", 0.1, "card", 0, "act", 0.1, "draw", 0, "write", 502, "act", 0.1, "card", 0, "act", 0.1, "card", 0, "act", 0.1, "draw", 0, "write", 501);
        // a guardian, or not, and a team, or none
        s.addAll("choice", 0, "act", 0.1, "tell", 0, "draw", 0, "choice", 0, "act", 0.1, "tell", 0, "other", 1, "act", 0.5, "image", 2).addAll(closed).addAll("tell", 0, "draw", 0, "other", 1, "act", 0.5, "icon", 0).addAll(closed).addAll("tell", 0);
        // where it spawns: nowhere to, and once more since the spawns are looked for once each time it's opened
        s.addAll("choice", 1, "act", 0.5, "draw", 0, "choice", 0).addAll(closed).addAll("spawns", 3, "choice", 1, "act", 0.5, "choice", 0).addAll(closed).addAll("back", 0).addAll(closed);
        for(int count : new int[]{3, 19, 20, 21}){
            s.addAll("spawns", count, "show", 0, "act", 0.5, "card", 0, "act", 0.1, "choice", 1, "act", 0.5, "draw", 0, "choice", 1).addAll(closed).addAll("tell", 0, "act", 0.1, "draw", 0);
            s.addAll("choice", 1, "act", 0.5, "draw", 0, "choice", Math.min(count, 20)).addAll(closed).addAll("tell", 0, "back", 0).addAll(closed);
        }
        // its effect and its type
        s.addAll("show", 0, "act", 0.5);
        for(int effect : new int[]{2, 5, 0}) s.addAll("icon", 2, "act", 0.5, "draw", 0, "other", effect).addAll(closed).addAll("tell", 0, "draw", 0);
        s.addAll("icon", 3, "act", 0.5, "draw", 0, "other", 7).addAll(closed).addAll("tell", 0, "draw", 0);
        // one more, or not
        s.addAll("choice", 0, "act", 0.5, "draw", 0, "other", 4).addAll(closed).addAll("tell", 0, "draw", 0, "icon", 8, "act", 0.1, "tell", 0, "card", 0, "act", 0.1, "choice", 0, "act", 0.5, "choice", 0).addAll(closed).addAll("tell", 0);
        // the menu: copied, cleared, reset and loaded, with what can and can't be
        s.addAll("clip", -1, "choice", 6, "act", 0.5, "draw", 0, "choice", 1, "choice", 0).addAll(closed).addAll("tell", 0, "choice", 6, "act", 0.5, "choice", 2).addAll(closed).addAll("tell", 0, "draw", 0, "choice", 6, "act", 0.5, "draw", 0, "choice", 0, "choice", 1).addAll(closed).addAll("tell", 0, "draw", 0);
        for(int clip : new int[]{8, 11, 9}) s.addAll("clip", clip, "choice", 6, "act", 0.5, "choice", 1).addAll(closed).addAll("tell", 0, "draw", 0);
        for(int clip : new int[]{10, 0}) s.addAll("clip", clip, "choice", 6, "act", 0.5, "draw", 0, "choice", 1, "tell", 0, "choice", 4).addAll(closed);
        s.addAll("clip", 7, "choice", 6, "act", 0.5, "choice", 1).addAll(closed).addAll("tell", 0, "draw", 0, "choice", 6, "act", 0.5, "choice", 3).addAll(closed).addAll("tell", 0, "back", 0).addAll(closed).addAll("tell", 0);
        // one of each wave's few whose units don't grow
        s.addAll("rules", 1, "show", 0, "act", 0.5, "card", 3, "act", 0.1, "draw", 0, "tell", 0, "long", 0);
        c.steps = s.toArray(Object.class);
        return c;
    }

    @Test
    public void write() throws Exception{
        record("editor-waves", ObjectMap.of("waves.none", "abc ".repeat(20)), VectorsEditorWaves::cases);
    }

    static void cases(StringJoiner out) throws Exception{
        World world = Vars.world;
        Maps maps = Vars.maps;
        WaveSpawner spawner = Vars.spawner;
        Seq<SpawnGroup> spawns = Vars.state.rules.spawns;
        String name = UnitTypes.horizon.localizedName;
        acting(() -> {
            Vars.world = new World();
            Vars.maps = unmade(Maps.class);
            Vars.spawner = new WaveSpawner();
            // one whose name is its id is hidden
            for(StatusEffect effect : Vars.content.statusEffects()) effect.localizedName = "a " + effect.name;
            // one that's too long for its card
            UnitTypes.horizon.localizedName = "abc abc abc abc abc";
            String played = "{\n\"waves\": " + played(waves()) + "\n}";
            out.add(sharedElements()).add("\"cases\": " + played);
        });
        UnitTypes.horizon.localizedName = name;
        Vars.world = world;
        Vars.maps = maps;
        Vars.spawner = spawner;
        Vars.state.rules.spawns = spawns;
    }
}
