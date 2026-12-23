// Rodustry: original file (GPL-3.0).
// The mod lane's vectors for the dialogs of mindustry.mod.Mods: what a client is told, once it has loaded, of mods whose
// content has errors and of those whose dependencies are missing, and what it's asked once it has imported some. Each case
// writes mods into a data directory, loads them, and takes steps as VectorsUiScreens' cases do, with the whole scene's
// tree after each. Written to RODUSTRY_OUT/vectors/mods-dialogs.json for tests/core/mod/ModsDialogs.spec.luau:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java \
//     tools/extract/VectorsModsDialogs.java
//
// The file also has the bundle's texts and each case's files, {name: {path: text}}. The cases' own steps: check, which
// fires ClientLoadEvent; import, which imports the folder of that number; reload; button, which clicks the button of that
// number in the scene (not right after a draw, which counts no elements); and results, how many mods the next download gets.
package rodustry;

import arc.*;
import arc.files.*;
import arc.func.*;
import arc.mock.*;
import arc.scene.ui.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.core.*;
import mindustry.game.EventType.*;
import mindustry.mod.*;
import mindustry.ui.dialogs.*;
import mindustry.ui.fragments.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.util.*;

import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;

public class VectorsModsDialogs{
    static StringBuilder told;
    static int results;

    static class Ui extends UI{
        @Override public void showInfoOnHidden(String info, Runnable listener){
            told.append("showInfoOnHidden ").append(info).append(' ');
        }
    }

    static class Loading extends LoadingFragment{
        @Override public void hide(){ told.append("loadfrag.hide "); }
    }

    static class Browser extends ModBrowserDialog{
        @Override public void downloadDependencies(Seq<String> toImport, Cons<Seq<String>> imported){
            told.append("download ").append(toImport).append(' ');
            Seq<String> got = new Seq<>();
            for(int i = 0; i < results; i++) got.add("got" + i);
            imported.get(got);
        }
    }

    @SuppressWarnings("unchecked")
    static <T> T blank(Class<T> type) throws Exception{
        Field unsafe = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        unsafe.setAccessible(true);
        return (T)((sun.misc.Unsafe)unsafe.get(null)).allocateInstance(type);
    }

    static final String[] TEXTS = {
        "error.title", "a cab", "mod.errors", "abc abc abc abc cab cab bac bac cba cba abc abc abc abc", "details", "ca", "ok", "bb", "cancel", "ccc",
        "mods.name", "cab:", "mod.dependencies.error", "aaa bbb", "mod.dependencies.soft", "(b)", "mod.dependencies.download", "ab", "mod.dependencies.downloadreq", "abb", "mod.dependencies.downloadall", "abbb"};

    static String mod(String name, String dependencies, String soft){
        return "name: " + name + "\ndisplayName: \"" + name + " abc\"\nminGameVersion: \"160\"\ndependencies: [" + dependencies + "]\nsoftDependencies: [" + soft + "]";
    }

    static final Object[][] CASES = {
        // nothing to say
        {"none", new String[]{"mods/a/mod.json", mod("a", "", "cc")}, new Object[]{"check", 0, "act", 0.1, "draw", 0}, false},
        // content with errors, one of each mod since Java's order of two is by their identities' hashes, and one's details
        {"errors", new String[]{
            "mods/a/mod.json", mod("a", "", ""), "mods/a/content/items/ab.json", "hardness: {}", "mods/a/content/items/cc.json", "cost: 2", "mods/d/mod.json", mod("d", "", ""), "mods/d/content/liquids/bca.json", "color: [",
            "mods/b/mod.json", mod("b", "", ""), "mods/b/content/items/c.json", "cost: 2",
            "mods/c/mod.json", mod("c", "", ""), "mods/c/content/statuses/abccba.json", "speedMultiplier: abc"},
            new Object[]{"check", 0, "act", 0.1, "draw", 0, "act", 0.5, "draw", 0, "act", 0.1, "button", 0, "act", 0.1, "draw", 0, "act", 0.5, "draw", 0, "act", 0.1, "button", 4, "act", 0.6, "act", 0.1, "act", 0.1, "act", 0.1, "button", 3, "act", 0.6, "act", 0.1, "act", 0.1, "act", 0.1}, false},
        // mods that need others, one of them two, and content with errors under it
        {"missing", new String[]{
            "mods/a/mod.json", mod("a", "bb, abc", "cab"), "mods/b/mod.json", mod("b", "abc", ""), "mods/c/mod.json", mod("c", "", "cab"), "mods/c/content/items/ab.json", "hardness: {}",
            "mods/d/mod.json", mod("d", "a", "")},
            new Object[]{"check", 0, "act", 0.1, "draw", 0, "act", 0.5, "draw", 0, "results", 1, "button", 3, "act", 0.6, "act", 0.1, "act", 0.1, "act", 0.1, "draw", 0}, false},
        {"cancelled", new String[]{"mods/a/mod.json", mod("a", "bb", "")}, new Object[]{"check", 0, "act", 0.1, "act", 0.5, "button", 0, "act", 0.6, "act", 0.1, "act", 0.1, "act", 0.1}, false},
        {"unavailable", new String[]{"mods/a/mod.json", mod("a", "bb", "")}, new Object[]{"check", 0, "act", 0.1, "act", 0.5, "button", 1, "act", 0.6, "act", 0.1, "act", 0.1, "act", 0.1}, false},
        // imported: with nothing missing, then with what they need, then with what they'd like too
        {"imported", new String[]{"new/0/mod.json", mod("a", "", "")}, new Object[]{"import", 0, "reload", 0, "act", 0.1, "draw", 0}, false},
        {"needs", new String[]{"new/0/mod.json", mod("a", "b, c", ""), "new/1/mod.json", mod("c", "", "")},
            new Object[]{"import", 0, "import", 1, "reload", 0, "act", 0.1, "act", 0.5, "draw", 0, "results", 2, "button", 1, "act", 0.6, "act", 0.1, "act", 0.1, "act", 0.1}, false},
        {"wants", new String[]{"mods/cc/mod.json", mod("cc", "", ""), "new/0/mod.json", mod("a", "b, ab", "c, cc"), "new/1/mod.json", mod("ba", "ab", ""), "new/2/mod.json", mod("ca", "", "cba, b")},
            new Object[]{"import", 0, "import", 1, "import", 2, "reload", 0, "act", 0.1, "act", 0.5, "draw", 0, "results", 1, "button", 2, "act", 0.6, "act", 0.1, "act", 0.1, "act", 0.1, "reload", 0, "act", 0.5, "button", 1, "act", 0.6}, false},
        {"portrait", new String[]{"new/0/mod.json", mod("a", "", "c")}, new Object[]{"import", 0, "reload", 0, "act", 0.1, "act", 0.5, "draw", 0, "act", 0.1, "button", 0, "act", 0.6, "act", 0.1, "act", 0.1, "act", 0.1}, true},
    };

    static Case made(Object[] row) throws Exception{
        Case c = new Case();
        c.whole = true;
        c.steps = (Object[])row[2];
        told = c.told;
        results = 0;
        Vars.dataDirectory.emptyDirectory();
        Vars.modDirectory.mkdirs();
        Core.settings.clear();
        String[] files = (String[])row[1];
        for(int i = 0; i < files.length; i += 2) Vars.dataDirectory.child(files[i]).writeString(files[i + 1]);
        Vars.tree = new FileTree();
        Vars.content = new ContentLoader();
        Vars.content.createBaseContent();
        Events.clear();
        Mods mods = Vars.mods = new Mods();
        mods.load();
        mods.loadContent();
        Field requires = Mods.class.getDeclaredField("requiresReload");
        requires.setAccessible(true);
        c.build = root -> {};
        c.ops.put("check", v -> Events.fire(new ClientLoadEvent()));
        c.ops.put("import", v -> {
            try{
                mods.importMod(Vars.dataDirectory.child("new").child("" + (int)v));
                told.append(mods.requiresReload()).append(' ');
                requires.set(mods, false);
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        });
        c.ops.put("reload", v -> mods.reload());
        c.ops.put("results", v -> results = (int)v);
        c.ops.put("button", v -> {
            int left = (int)v;
            for(int i = 0; i < VectorsUiScreens.count; i++) if(order[i] instanceof Button b && left-- == 0){
                b.fireClick();
                told.append(mods.requiresReload()).append(' ');
                return;
            }
            throw new IllegalArgumentException("no such button");
        });
        return c;
    }

    static void cases(StringJoiner out) throws Exception{
        Vars.ui = blank(Ui.class);
        Vars.ui.loadfrag = new Loading();
        Vars.ui.mods = blank(ModsDialog.class);
        Vars.ui.mods.browser = blank(Browser.class);
        Vars.skipModCode = true;
        Log.level = Log.LogLevel.none;
        Graphics wide = Core.graphics;
        StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}"), files = new StringJoiner(",\n", "{\n", "\n}"), texts = new StringJoiner(", ", "{", "}");
        for(int i = 0; i < TEXTS.length; i += 2) texts.add(str(TEXTS[i]) + ": " + str(TEXTS[i + 1]));
        for(Object[] row : CASES){
            Case c = made(row);
            if((boolean)row[3]) Core.graphics = new MockGraphics(){
                @Override public int getWidth(){ return 500; }
                @Override public int getHeight(){ return 600; }
                @Override public int getBackBufferWidth(){ return 500; }
                @Override public int getBackBufferHeight(){ return 600; }
            };
            cases.add(str((String)row[0]) + ": " + play(c));
            Core.graphics = wide;
            StringJoiner its = new StringJoiner(", ", "{", "}");
            String[] all = (String[])row[1];
            for(int i = 0; i < all.length; i += 2) its.add(str(all[i]) + ": " + str(all[i + 1]));
            files.add(str((String)row[0]) + ": " + its);
        }
        out.add("\"cases\": " + cases).add("\"files\": " + files).add("\"texts\": " + texts);
    }

    @Test
    public void write() throws Exception{
        VectorsUiScreens.record("mods-dialogs", ObjectMap.of((Object[])TEXTS), VectorsModsDialogs::cases);
    }
}
