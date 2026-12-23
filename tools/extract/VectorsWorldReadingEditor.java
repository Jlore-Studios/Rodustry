// Rodustry: original file (GPL-3.0).
// The world lane's vectors for its second reading of the editor's dialogs: what the ones of a map's waves, texts and
// objectives do with what VectorsEditorWaves, VectorsEditorLocales and VectorsEditorObjectives don't type in them. That is
// numbers past an int's and a float's range, digits and letters that aren't English, and texts that aren't what a dialog
// loads. Each case is one of theirs, whose hosts this uses. Written to RODUSTRY_OUT/vectors/world-reading-editor.json for
// tests/core/editor/SecondReadingEditor.spec.luau. Run it with:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java \
//     tools/extract/VectorsEditorDialogs.java tools/extract/VectorsEditorObjectives.java tools/extract/VectorsEditorWaves.java \
//     tools/extract/VectorsEditorLocales.java tools/extract/VectorsWorldReadingEditor.java
//
// "typed" has the texts of each case, which the spec types too.
package rodustry;

import arc.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.ai.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.game.*;
import mindustry.game.MapObjectives.*;
import mindustry.maps.*;
import mindustry.type.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.util.Locale;
import java.util.StringJoiner;

import static rodustry.VectorsEditorDialogs.*;
import static rodustry.VectorsEditorObjectives.*;
import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;

public class VectorsWorldReadingEditor{
    static final Object[] closed = {"act", 1, "act", 0, "act", 0};
    static final StringJoiner texts = new StringJoiner(",\n", "{\n", "\n}");

    static String[] typed(String name, String... typed){
        StringJoiner all = new StringJoiner(", ", "[", "]");
        for(String text : typed) all.add(str(text));
        texts.add(str(name) + ": " + all);
        return typed;
    }

    /** The steps of VectorsEditorWaves' case, on the dialog of its own. */
    static Case waves(String... typed){
        Case all = VectorsEditorWaves.waves(), c = acted(typed);
        c.build = root -> {
            Tmp.c1.set(0f, 0f, 0f, 0f); // whose alpha the units' colors take
            all.build.get(root);
        };
        for(String op : new String[]{"show", "rules", "card", "tell"}) c.ops.put(op, all.ops.get(op));
        return c;
    }

    /** Each field of a group, written with what's hardly a number. */
    static Case numbers(){
        Case c = waves(typed("numbers", "3", "2147483647", "2147483648", "00012", "1e9", "0.0001", "99999999999999999999", "-5", "\u0663", "1.", ".5", "NaN", "Infinity", "1e-9", "1f", "0x10", "1e40", "0.3", "16777217"));
        Seq<Object> s = Seq.with("rules", 2, "show", 0, "act", 0.5, "card", 0, "act", 0.1);
        for(int at = 1; at <= 8; at++){
            for(int text = 1; text < 19; text++) s.addAll("write", at * 100 + text, "act", 0.1, "tell", 0, "card", 0, "act", 0.1, "card", 0, "act", 0.1);
            s.addAll("draw", 0, "write", at * 100, "act", 0.1);
        }
        // and the wave that's looked for
        for(int text = 1; text < 9; text++) s.addAll("write", text, "act", 0.1, "tell", 0);
        c.steps = s.toArray(Object.class);
        return c;
    }

    /** Groups of so many units that an int or a float can't count them, in the graph, and ones that no map should have. */
    static Case many(){
        Case c = waves(typed("many",
            "[{type:dagger,amount:1500000000,max:1500000000},{type:flare,amount:1500000000,max:1500000000,begin:3},{type:dagger,amount:1500000000,max:1500000000,begin:5}]",
            "[{type:flare,amount:100000001,max:100000001}]",
            "[{type:dagger,begin:-5,end:2147483647,spacing:0,scaling:0,max:-1,amount:-3,shields:-2.5,shieldScaling:1e10,spawn:-1},{type:flare,begin:2147483647,end:-1,spacing:-2,scaling:-0.5,spawn:-65537}]",
            "[{type:flare,scaling:-0.3,max:9,amount:7},{},{type:mace,spacing:-1,begin:2,end:9}]",
            "[null]", "[5]", "{type:flare}", "[{type:flare,begin:abc}]", "[{type:flare,team:900}]", "[{type:flare,effect:nothing,spawn:9999999999}]"
        ));
        Seq<Object> s = Seq.with("rules", 2, "show", 0, "act", 0.5);
        for(int clip = 0; clip < 10; clip++){
            s.addAll("clip", clip, "choice", 6, "act", 0.5, "choice", 1);
            if(clip == 6) s.addAll("back", 0); // it can't be loaded, and the menu stays
            s.addAll(closed).addAll("tell", 0, "draw", 0);
            if(clip != 6) s.addAll("choice", 3, "act", 0.1, "draw", 0, "choice", 2);
            if(clip == 2 || clip == 3) for(int card = 0; card < 2; card++) s.addAll("card", card, "act", 0.1, "draw", 0, "card", card, "act", 0.1);
        }
        c.steps = s.toArray(Object.class);
        return c;
    }

    /** Names and texts in other alphabets, which are sorted, searched for, renamed, copied and loaded again. */
    static Case letters(){
        String bundle = "de:\n\u00c9 = 1\n\u00e9 = 2\n\ud83d\ude00 = \ud83d\ude00\ud83d\ude00\n\uff21 = 4\nZ = \u0130\n_ = \u00df\na = 7\n\u0130x = \u03a3\u0391\u03a3\n = 9\nb =  c = d \n\nfr:\r\n\u00c9 = 1\rZ = \u0131\\n\\\\n\\\\\\n\\\nen:\n\u00c9 = \n:\nq = r";
        Case c = VectorsEditorLocales.locales(typed("letters", bundle, "\u00e9", "\u00c9", "i", "\u0130", "SS", "\ud83d\ude00", "\uff41", "\u03c3", "a\r\nb\tc", "\\n\\\\n\n", " ", "=", "", "a", "\ud83d\ude00".repeat(40)));
        // three languages, so the menu of all is the ninth text to press
        Object[] load = {"choice", 8, "act", 0.5, "choice", 1}, copy = {"choice", 8, "act", 0.5, "choice", 0};
        Seq<Object> s = Seq.<Object>with("clip", 0, "show", 1, "act", 0.5).addAll(load).addAll(closed).addAll("tell", 0, "draw", 0, "choice", 0, "act", 0.1, "draw", 0, "tell", 0);
        s.addAll(copy).addAll(closed).addAll(load).addAll(closed).addAll("tell", 0);
        for(int text : new int[]{1, 2, 3, 4, 5, 6, 7, 8, 11, 12, 13}) s.addAll("write", text, "act", 0.1, "draw", 0);
        for(int field : new int[]{1, 2, 3, 4, 5}) for(int text : new int[]{9, 10, 1, 11, 6, 15, 13}) s.addAll("write", field * 100 + text, "act", 0.1, "tell", 0);
        s.addAll(copy).addAll(closed);
        c.steps = s.toArray(Object.class);
        return c;
    }

    /** Objectives' and markers' fields, written with what's hardly a number. */
    static Case fields(){
        Case c = objectives(n -> {
            MapObjective o = MapObjectives.allObjectiveTypes.get(n % 13).get();
            if(n >= 13) o.markers = new ObjectiveMarker[]{markers()[n - 13]};
            return Seq.with(at(o, 0, 2));
        }, typed("fields", "2147483648", "1e40", "-0", "0.1", "16777217", "1e-50", "NaN", "\u0663", "0x1", "1f", "+5", "-2147483648", "3.4028236e38", "007", "1.0E10", "123456789", "0.30000001"));
        Seq<Object> s = new Seq<>();
        for(int n = 0; n < 21; n++){
            s.addAll("show", n, "act", 0.5, "icon", 0, "act", 0.5);
            for(int i = 0; i < 17; i++) s.addAll("fill", i, "tell", 0);
            s.addAll("back", 0, "back", 0).addAll(closed);
            // what's shown of the last ones
            s.addAll("icon", 0, "act", 0.5, "draw", 0, "back", 0).addAll(closed);
        }
        c.steps = s.toArray(Object.class);
        return c;
    }

    /** What isn't an objective, or a list of them, pasted and loaded. */
    static Case pasted(){
        String[] typed = typed("pasted", "{class:Text,text:abc}", "5", "null", "true", "{}", "\"abc\"", "{class:ItemStack}", "[{class:Flag}]", "{class:Item,item:nothing,amount:abc}", "{class:Item,amount:7,nothing:5,editorPos:65537}", "{class:Timer,duration:null,details:null}",
            "[null]", "[{}]", "[5]", "[{class:Timer,parents:[0],editorPos:5}]", "[{class:Item,parents:[5],editorPos:5}]", "[{class:Item}]", "[{class:Item},{class:Flag,parents:[0,0],editorPos:131073}]", "[{class:Text}]", "[]");
        Case c = objectives(n -> new Seq<>(), typed);
        Seq<Object> s = Seq.with("show", 0, "act", 0.5);
        for(int clip = 0; clip < 11; clip++) s.addAll("clip", clip, "x", 200 + clip % 2 * 320, "y", 80 + clip / 2 * 130, "key", 2, "act", 0.1, "key", 0, "tell", 0);
        s.addAll("draw", 0);
        for(int clip = 11; clip < typed.length; clip++) s.addAll("clip", clip, "choice", 2, "act", 0.5, "choice", 1).addAll(closed).addAll("tell", 0);
        c.steps = s.toArray(Object.class);
        return c;
    }

    @Test
    public void write() throws Exception{
        record("world-reading-editor", ObjectMap.of("locales.property.name", "a name", "locales.property.text", "a text", "locales.viewing", "seen: {0}"), VectorsWorldReadingEditor::cases);
    }

    static void cases(StringJoiner out) throws Exception{
        World world = Vars.world;
        Maps maps = Vars.maps;
        WaveSpawner spawner = Vars.spawner;
        Seq<SpawnGroup> spawns = Vars.state.rules.spawns;
        String had = Core.settings.getString("locale", "default");
        Locale[] locales = Vars.locales;
        acting(() -> {
            Vars.world = new World();
            Vars.maps = unmade(Maps.class);
            Vars.spawner = new WaveSpawner();
            Core.settings.put("locale", "en");
            Vars.locales = new Locale[VectorsEditorLocales.CODES.length];
            for(int i = 0; i < Vars.locales.length; i++) Vars.locales[i] = VectorsEditorLocales.locale(VectorsEditorLocales.CODES[i]);
            Vars.editor = new SomeEditor();
            Vars.state.mapLocales = null;
            StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}");
            for(String name : new String[]{"numbers", "many", "letters", "fields", "pasted"}){
                cases.add(str(name) + ": " + played((Case)VectorsWorldReadingEditor.class.getDeclaredMethod(name).invoke(null)));
            }
            out.add(sharedElements()).add("\"cases\": " + cases).add("\"typed\": " + texts);
        });
        Core.settings.put("locale", had);
        Vars.locales = locales;
        Vars.world = world;
        Vars.maps = maps;
        Vars.spawner = spawner;
        Vars.state.rules.spawns = spawns;
    }
}
