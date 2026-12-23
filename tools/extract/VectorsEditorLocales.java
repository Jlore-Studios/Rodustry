// Rodustry: original file (GPL-3.0).
// The defense lane's vectors for the dialog of a map's texts, as VectorsEditorObjectives' cases are, and what Java calls
// each of the game's languages in each of them, which that dialog shows. Written to RODUSTRY_OUT/vectors/editor-locales.json,
// for tests/core/editor/EditorLocales.spec.luau, and locale-names.json, which tools/locale-data.luau makes a module of. Run it with:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java \
//     tools/extract/VectorsEditorDialogs.java tools/extract/VectorsEditorObjectives.java tools/extract/VectorsEditorLocales.java
//
// tell writes the texts as they are now, the language that's selected and whether there's nothing to save, then what was
// saved last. forget makes the settings' language that one, and few leaves a few of the interface's icons.
package rodustry;

import arc.*;
import arc.scene.ui.*;
import arc.struct.*;
import mindustry.*;
import mindustry.editor.*;
import mindustry.io.*;
import mindustry.type.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.util.*;

import static rodustry.VectorsEditorDialogs.*;
import static rodustry.VectorsEditorObjectives.*;
import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;

public class VectorsEditorLocales{
    static final String[] CODES = {"de", "en", "fr", "nl_BE", "pt_BR"};

    static MapLocalesDialog dialog;

    static Object of(String field) throws Exception{
        Field f = MapLocalesDialog.class.getDeclaredField(field);
        f.setAccessible(true);
        return f.get(dialog);
    }

    static Locale locale(String code){
        String[] parts = code.split("_");
        return parts.length == 1 ? new Locale(code) : new Locale(parts[0], parts[1]);
    }

    static MapLocales texts(int n){
        MapLocales all = new MapLocales();
        if(n == 1 || n == 2){
            all.put("en", StringMap.of("a", "x", "b", "abc", "c", "text", "d", "Abc\nline"));
            all.put("de", StringMap.of("a", "x", "b", "b", "c", "c"));
            all.put("fr", StringMap.of("a", "y", "b", "F", "c", "text"));
        }
        if(n == 2) for(String code : CODES) for(int i = 0; i < 7; i++) if(i % 3 != 0 || code.equals("en")) all.get(code, StringMap::new).put("ab" + i, i % 3 == 1 ? "x" + i : code + i);
        return all;
    }

    static Case locales(String... typed){
        Case c = acted(typed);
        c.build = root -> dialog = new MapLocalesDialog();
        c.ops.put("show", v -> dialog.show(texts((int)v)));
        c.ops.put("forget", v -> Core.settings.put("locale", CODES[(int)v]));
        c.ops.put("tell", v -> {
            try{
                told.append(JsonIO.write(of("locales"))).append(' ').append(of("selectedLocale")).append(' ').append(of("saved")).append(' ')
                    .append(Vars.editor.tags.get("locales")).append(' ').append(Vars.state.mapLocales == null ? null : JsonIO.write(Vars.state.mapLocales)).append(' ');
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        });
        return c;
    }

    /** The texts' cards, the languages, and what's searched for. */
    static Case main(){
        Case c = locales("", "a", "b", "abc", "x", "text \\n more\\\\n", "c", " a=b:c", "A", "B");
        Seq<Object> s = Seq.with("show", 0, "act", 0.5, "draw", 0, "tell", 0, "choice", 4, "act", 0.1, "tell", 0, "back", 0, "act", 1, "act", 0, "act", 0, "tell", 0, "show", 1, "act", 0.5, "draw", 0);
        // collapsed, and one opened; then the search, by name
        s.addAll("icon", 6, "act", 0.1, "draw", 0, "icon", 10, "act", 0.1, "draw", 0, "act", 0.1, "icon", 6, "act", 0.1, "write", 1, "act", 0.1, "write", 6, "act", 0.1, "write", 5, "act", 0.1, "write", 8, "act", 0.1, "icon", 8, "act", 0.1);
        // each card's fields: a name that's free, one that's taken, a text
        for(int t : new int[]{103, 102, 107, 204, 201, 303, 405, 403, 100}) s.addAll("write", t, "act", 0.1, "tell", 0);
        s.addAll("draw", 0);
        // one language alone: named, written, removed, added
        s.addAll("checks", 0, "write", 104, "act", 0.1, "tell", 0, "write", 303, "act", 0.1, "tell", 0, "icon", 10, "act", 0.1, "tell", 0, "choice", 5, "act", 0.1, "tell", 0, "checks", 0, "choice", 5, "act", 0.1, "tell", 0, "icon", 10, "act", 0.1, "tell", 0, "choice", 7, "act", 0.1, "tell", 0, "choice", 9);
        // another language, the same again, and each one removed
        s.addAll("choice", 0, "act", 0.1, "draw", 0, "tell", 0, "choice", 0, "act", 0.1, "choice", 2, "act", 0.1, "tell", 0, "forget", 3);
        for(int i = 0; i < 3; i++) s.addAll("icon", 1, "act", 0.1, "tell", 0);
        s.addAll("forget", 1, "icon", 1, "act", 0.1, "tell", 0, "back", 0, "act", 1, "act", 0, "act", 0, "tell", 0);
        // many cards, on screens of each width
        s.addAll("show", 2, "act", 0.5, "size", 2400, "act", 0.1, "draw", 0, "size", 1600, "act", 0.1, "size", 1300, "act", 0.1, "draw", 0, "size", 1010, "act", 0.1, "size", 800, "act", 0.1, "choice", 6, "act", 1, "act", 0, "act", 0, "tell", 0);
        c.steps = s.toArray(Object.class);
        return c;
    }

    /** The dialogs that it opens. */
    static Case menus(){
        Case c = locales("a = b\nc=d\r\nab = b\\nc\\\\nx = 1\r = 2\nde:\nx", "de:\na = b\\nc\r\nb = \\\\n\ren = x:\rfr:\n\nnl_BE:x\npt_BR:\nab:\na=b:\nb = = c", "a = x\n", "", "e", "ENG", "x", "abc");
        Seq<Object> s = Seq.with("clip", -1, "show", 1, "act", 0.5);
        // a language to add
        s.addAll("choice", 3, "act", 0.5, "draw", 0, "choice", 1, "act", 1, "act", 0, "act", 0, "tell", 0, "draw", 0, "choice", 4, "act", 0.5, "choice", 0, "act", 1, "act", 0, "act", 0, "tell", 0, "choice", 0, "act", 0.1);
        // a language's own menu, with no clipboard and with one
        s.addAll("icon", 0, "act", 0.5, "draw", 0, "choice", 1, "choice", 0, "act", 1, "act", 0, "act", 0, "clip", 0, "icon", 0, "act", 0.5, "choice", 1, "act", 1, "act", 0, "act", 0, "tell", 0, "icon", 0, "act", 0.5, "choice", 0, "act", 1, "act", 0, "act", 0);
        // the button back, with something to save
        s.addAll("choice", 8, "act", 1, "act", 0, "act", 0, "tell", 0);
        c.steps = s.toArray(Object.class);
        return c;
    }

    /** The menu of all, which copies, loads and takes back. */
    static Case all(){
        Case c = locales("de:\na = b\\nc\r\nb = \\\\n\ren = x:\rfr:\n\nnl_BE:x\npt_BR:\nab:\na=b:\nb = = c", "ab", "x", "");
        Seq<Object> s = Seq.with("clip", -1, "show", 1, "act", 0.5);
        s.addAll("choice", 8, "act", 0.5, "draw", 0, "choice", 1, "choice", 2, "choice", 0, "act", 1, "act", 0, "act", 0, "write", 201, "act", 0.1, "tell", 0, "choice", 8, "act", 0.5, "choice", 2, "act", 1, "act", 0, "act", 0, "tell", 0);
        s.addAll("clip", 0, "choice", 8, "act", 0.5, "choice", 1, "act", 1, "act", 0, "act", 0, "tell", 0, "draw", 0, "back", 0, "act", 1, "act", 0, "act", 0, "tell", 0);
        c.steps = s.toArray(Object.class);
        return c;
    }

    /** A property's menu: given to the others, seen in each, with an icon after it, and taken back. */
    static Case property(){
        Case c = locales("", "a", "ENG", "FR", "x", "abc", "c", "du", "Co pper", "zzz", "ad");
        Seq<Object> s = Seq.with("show", 1, "act", 0.5);
        s.addAll("icon", 20, "act", 0.5, "draw", 0, "choice", 3, "choice", 0, "act", 1, "act", 0, "act", 0, "tell", 0, "write", 205, "act", 0.1, "icon", 11, "act", 0.5, "draw", 0, "choice", 3, "act", 1, "act", 0, "act", 0, "tell", 0, "choice", 3, "act", 0.5, "choice", 0, "act", 1, "act", 0, "act", 0, "tell", 0);
        // in a language that wasn't saved, nothing to take back
        s.addAll("choice", 6, "act", 0.1, "icon", 13, "act", 0.5, "draw", 0, "choice", 3, "back", 0, "act", 1, "act", 0, "act", 0, "tell", 0);
        s.addAll("choice", 2, "act", 0.1, "checks", 0, "icon", 13, "act", 0.1, "icon", 11, "act", 0.5, "choice", 1, "act", 1, "act", 0, "act", 0, "draw", 0, "tell", 0);
        // seen in each language: one that lacks it, one that's written, the search and the filter
        s.addAll("choice", 0, "act", 0.1, "tell", 0, "draw", 0, "write", 105, "act", 0.1, "tell", 0, "write", 206, "act", 0.1, "tell", 0, "draw", 0, "write", 2, "act", 0.1, "write", 3, "act", 0.1, "draw", 0, "write", 9, "act", 0.1, "icon", 1, "act", 0.1);
        s.addAll("icon", 0, "act", 0.5, "draw", 0, "choice", 1, "act", 0.1, "draw", 0, "choice", 5, "act", 1, "act", 0, "act", 0, "write", 4, "act", 0.1, "draw", 0, "write", 9, "act", 0.1, "write", 0, "act", 0.1);
        for(int i = 2; i < 5; i++) s.addAll("icon", 0, "act", 0.5, "choice", i, "act", 0.1, "draw", 0, "back", 0, "act", 1, "act", 0, "act", 0, "draw", 0);
        s.addAll("icon", 0, "act", 0.5, "choice", 2, "choice", 3, "choice", 4, "choice", 0, "act", 0.1, "draw", 0, "choice", 5, "act", 1, "act", 0, "act", 0, "size", 1500, "act", 0.1, "draw", 0, "size", 2300, "act", 0.1, "size", 800, "act", 0.1, "back", 0, "act", 1, "act", 0, "act", 0, "draw", 0, "tell", 0);
        c.steps = s.toArray(Object.class);
        return c;
    }

    /** What the filter leaves of the cards. */
    static Case filter(){
        Case c = locales("", "x", "X1");
        Seq<Object> s = Seq.with("show", 2, "act", 0.5);
        for(int i = 2; i < 5; i++) s.addAll("icon", 11, "act", 0.5, "choice", i, "act", 0.1, "back", 0, "act", 1, "act", 0, "act", 0, "draw", 0);
        s.addAll("icon", 11, "act", 0.5, "choice", 2, "choice", 3, "choice", 4, "choice", 1, "act", 0.1, "draw", 0, "choice", 5, "act", 1, "act", 0, "act", 0, "write", 1, "act", 0.1, "write", 2, "act", 0.1, "draw", 0, "icon", 12, "act", 0.1);
        c.steps = s.toArray(Object.class);
        return c;
    }

    /** What's saved after each change alone, a search kept from one opening to the next, and columns at their narrowest. */
    static Case kept(){
        Case c = locales("", "a", "b", "abc", ".", " = abc\nq = w\n", "de:\n = abc\nen:\n");
        // each field given more than it holds
        c.ops.put("long", v -> {
            for(TextField field : VectorsEditorObjectives.all(TextField.class, e -> true)){
                field.setProgrammaticChangeEvents(false);
                field.appendText("x".repeat(1100));
                told.append(field.getText().length()).append(' ');
            }
        });
        Object[] gone = {"act", 1, "act", 0, "act", 0};
        Seq<Object> s = Seq.with("clip", -1, "show", 1, "act", 0.5, "choice", 5, "tell", 0, "act", 0.1, "choice", 7, "tell", 0, "act", 0.1, "write", 103, "tell", 0, "write", 102, "draw", 0, "act", 0.1, "draw", 0, "icon", 9, "act", 0.1, "draw", 0);
        s.addAll("choice", 7, "act", 0.1, "write", 204, "tell", 0, "choice", 8, "act", 0.5, "choice", 2).addAll(gone).addAll("tell", 0, "clip", 5, "icon", 0, "act", 0.5, "choice", 1).addAll(gone).addAll("tell", 0);
        // searched, collapsed, and opened again
        s.addAll("write", 4, "act", 0.1, "draw", 0, "write", 1, "icon", 6, "act", 0.1, "back", 0).addAll(gone).addAll("show", 2, "act", 0.5, "draw", 0, "icon", 10, "act", 0.1, "icon", 12, "act", 0.1, "draw", 0);
        s.addAll("size", 1650, "act", 0.1, "draw", 0, "size", 2550, "act", 0.1, "draw", 0, "size", 800, "act", 0.1, "write", 1, "act", 0.1);
        // one seen in each language, with the search that's there
        s.addAll("icon", 15, "act", 0.5, "choice", 1).addAll(gone).addAll("draw", 0, "icon", 1, "act", 0.1, "draw", 0, "write", 103, "tell", 0);
        for(int width : new int[]{1000, 1150, 1650, 800}) s.addAll("size", width, "icon", 1, "act", 0.1, "draw", 0);
        s.addAll("long", 0, "back", 0).addAll(gone).addAll("draw", 0, "long", 0, "tell", 0);
        // the icons' columns, of which there are twenty at most
        s.addAll("size", 1600, "act", 0.1, "icon", 15, "act", 0.5, "choice", 2).addAll(gone).addAll("draw", 0, "long", 0);
        // a text without a name
        s.addAll("back", 0).addAll(gone).addAll("clip", 6, "choice", 10, "act", 0.5, "choice", 1).addAll(gone).addAll("tell", 0);
        c.steps = s.toArray(Object.class);
        return c;
    }

    static final String[] SOME = {"add", "admin", "copy", "download", "link", "save", "trash", "units", "upload"};

    /**
     * The icons to put after a text, on screens of three widths, and what's found of them. Upstream's search removes from the
     * map that it goes through. An icon that the removal moves is null to it, which it throws at: at any text at all, with
     * every icon there. So what's searched for here is searched for among a few, which are far enough apart.
     */
    static Case icons(){
        Case c = locales("", "Co pper", "zzzz", "ad", "crux", "scatter", "D", "down");
        ObjectIntMap<String> codes = new ObjectIntMap<>(mindustry.gen.Iconc.codes);
        c.ops.put("few", v -> {
            mindustry.gen.Iconc.codes.clear(51);
            if(v > 0) for(String name : SOME) mindustry.gen.Iconc.codes.put(name, codes.get(name));
            else mindustry.gen.Iconc.codes.set(codes);
        });
        Object[] open = {"icon", 11, "act", 0.5, "choice", 2, "act", 1, "act", 0, "act", 0}, closed = {"act", 1, "act", 0, "act", 0, "tell", 0};
        Seq<Object> s = Seq.with("show", 1, "act", 0.5);
        s.addAll(open).addAll("draw", 0, "act", 0.1, "size", 500, "act", 0.1, "size", 1600, "act", 0.1, "size", 800, "act", 0.1, "write", 0, "icon", 5).addAll(closed);
        s.addAll("few", 1).addAll(open);
        for(int t = 1; t < 8; t++) s.addAll("write", t, "act", 0.1, "draw", 0, "act", 0.1);
        s.addAll("size", 500, "act", 0.1, "size", 800, "act", 0.1, "icon", 0, "act", 0.1, "write", 3, "act", 0.1, "icon", 1).addAll(closed);
        s.addAll(open).addAll("write", 1, "act", 0.1, "icon", 1).addAll(closed).addAll(open).addAll("write", 4, "act", 0.1, "icon", 1).addAll(closed);
        s.addAll(open).addAll("back", 0).addAll(closed).addAll("few", 0);
        c.steps = s.toArray(Object.class);
        return c;
    }

    @Test
    public void write() throws Exception{
        record("editor-locales", ObjectMap.of("locales.property.name", "a name", "locales.property.text", "a text", "locales.viewing", "seen: {0}"), VectorsEditorLocales::cases);
    }

    static void cases(StringJoiner out) throws Exception{
        String had = Core.settings.getString("locale", "default");
        Locale[] locales = Vars.locales;
        acting(() -> {
            Core.settings.put("locale", "en");
            Vars.locales = new Locale[CODES.length];
            for(int i = 0; i < CODES.length; i++) Vars.locales[i] = locale(CODES[i]);
            StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}");
            for(String name : new String[]{"main", "menus", "all", "property", "filter", "icons", "kept"}){
                Vars.editor = new SomeEditor();
                Vars.state.mapLocales = null;
                cases.add(str(name) + ": " + played((Case)VectorsEditorLocales.class.getDeclaredMethod(name).invoke(null)));
            }
            out.add(sharedElements()).add("\"cases\": " + cases);
        });
        Core.settings.put("locale", had);
        Vars.locales = locales;

        java.nio.file.Path here = java.nio.file.Path.of(System.getProperty("user.dir"), "locales");
        if(!java.nio.file.Files.exists(here)) here = java.nio.file.Path.of(System.getProperty("user.dir"), "../core/assets/locales");
        // the game adds router to its languages
        String[] codes = (java.nio.file.Files.readString(here).trim() + " router").split("\\s+");
        // Java's names are those of Unicode's CLDR, whose notice goes with them: see tools/locale-data.luau
        StringJoiner names = new StringJoiner(",\n", "{\n", "\n}"), of = new StringJoiner(", ", "[", "]");
        for(String code : codes) of.add(str(code));
        List<String> in = new ArrayList<>(Arrays.asList(codes));
        in.add("");
        for(String shown : in){
            StringJoiner row = new StringJoiner(", ", "[", "]");
            for(String code : codes) row.add(str(locale(code).getDisplayName(locale(shown))));
            names.add(str(shown) + ": " + row);
        }
        java.nio.file.Files.writeString(java.nio.file.Path.of(System.getenv("RODUSTRY_OUT"), "vectors", "locale-names.json"), "{\n\"locales\": " + of + ",\n\"names\": " + names + "\n}\n");
    }
}
