// Rodustry: original file (GPL-3.0).
// The mod lane's vectors for upstream's ModsDialog and ModBrowserDialog: real ones, over real mods in a data directory and
// a network that is a table of answers. Each case takes steps as VectorsUiScreens' cases do. Those with the flag "looks",
// the random ones among them, have no trees, which would be too much: each step tells the texts that are seen, where they
// aren't the last ones, and a sum of their places, and "look" is their act. Written to
// RODUSTRY_OUT/vectors/mods-browser.json for tests/core/ui/dialogs/ModsDialog.spec.luau:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java \
//     tools/extract/VectorsModBrowser.java
//
// The file also has the bundle's texts, each case's flags, files and own answers, every case's answers by address, each
// [code, headers, body in base 64] or [-1, message, cause's message], and what the versions' own methods give. The cases'
// own steps, whose number is n:
//
//   mods, browser      shows that dialog
//   net                answers the first n requests that wait
//   press <text>       clicks the n-th button that is seen and has that text, or that icon's name, whole if there is one
//   any                clicks the n-th button that is seen, counting round
//   type <text>        writes in the field that is seen, the n-th from the last
//   escape             presses it on the top dialog
//   choose             gives the file chooser the first n files of new/
//   icon               gives every mod an icon that has none
//   resize             the window's size changed
//   state, order       tells the mods and files there are, or the listing's order
//   repo, github, releases, dependencies: calls of the dialogs' own methods (made())
package rodustry;

import arc.*;
import arc.files.*;
import arc.func.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.input.*;
import arc.mock.*;
import arc.scene.*;
import arc.scene.event.*;
import arc.scene.ui.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.core.*;
import mindustry.ctype.*;
import mindustry.game.EventType.*;
import mindustry.mod.*;
import mindustry.mod.Mods.*;
import mindustry.type.*;
import mindustry.ui.*;
import mindustry.ui.dialogs.*;
import mindustry.ui.fragments.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.lang.reflect.*;
import java.net.*;
import java.nio.charset.*;
import java.util.*;
import java.util.concurrent.*;
import java.util.zip.*;

import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;

public class VectorsModBrowser{
    static StringBuilder told;
    /** The steps that found no button. */
    static final StringJoiner missed = new StringJoiner("\n");

    static final String API = "https://api.github.com/repos/", RAW = "https://raw.githubusercontent.com/Anuken/MindustryMods/master/", CDN = "https://cdn.jsdelivr.net/gh/anuken/mindustrymods/";

    /** What the network says: {code, headers, body} or {-1, message, cause's message}. */
    record Answer(int code, String[] headers, byte[] body, String message, String cause){}

    static HashMap<String, Answer> answers = new HashMap<>();
    static final ArrayDeque<Runnable> requests = new ArrayDeque<>();
    static FileChooser.FileChooserParams chooser;

    static Answer ok(byte[] body, String... headers){ return new Answer(200, headers, body, null, null); }
    static Answer ok(String body){ return ok(body.getBytes(StandardCharsets.UTF_8), "Content-Length", "" + body.getBytes(StandardCharsets.UTF_8).length); }
    static Answer code(int code){ return new Answer(code, new String[0], new byte[0], null, null); }
    static Answer down(String message, String cause){ return new Answer(-1, null, null, message, cause); }

    static class Connection extends HttpURLConnection{
        final Answer answer;

        Connection(URL url){
            super(url);
            answer = answers.getOrDefault(url.toString(), down("unreachable", null));
        }
        @Override public void connect() throws IOException{
            told.append("get ").append(url).append(' ').append(getReadTimeout()).append(' ');
            if(answer.code == -1) throw answer.cause == null ? new IOException(answer.message) : new IOException(answer.message, new RuntimeException(answer.cause));
        }
        @Override public void disconnect(){}
        @Override public boolean usingProxy(){ return false; }
        @Override public int getResponseCode(){ return answer.code; }
        @Override public InputStream getInputStream(){ return new ByteArrayInputStream(answer.body); }
        @Override public String getHeaderField(String name){
            for(int i = 0; i < answer.headers.length; i += 2) if(answer.headers[i].equalsIgnoreCase(name)) return answer.headers[i + 1];
            return null;
        }
    }

    /** Runs a task at once, or leaves it for the net step. */
    static class Tasks extends AbstractExecutorService{
        final boolean waits;

        Tasks(boolean waits){ this.waits = waits; }
        @Override public void execute(Runnable task){
            if(waits) requests.add(task); else task.run();
        }
        @Override public void shutdown(){}
        @Override public List<Runnable> shutdownNow(){ return List.of(); }
        @Override public boolean isShutdown(){ return false; }
        @Override public boolean isTerminated(){ return false; }
        @Override public boolean awaitTermination(long timeout, TimeUnit unit){ return true; }
    }

    /** Java's own stack traces aren't the port's, so an exception is told and not shown. */
    static class Ui extends UI{
        @Override public void showException(String text, Throwable exc){
            loadfrag.hide();
            told.append("showException ").append(text).append(" (").append(Strings.getFinalMessage(exc)).append(") ");
        }
    }

    static class Info extends ContentInfoDialog{
        @Override public void show(UnlockableContent content){ told.append("content ").append(content.name).append(' '); }
    }

    @SuppressWarnings("unchecked")
    static <T> T blank(Class<T> type) throws Exception{
        Field unsafe = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        unsafe.setAccessible(true);
        return (T)((sun.misc.Unsafe)unsafe.get(null)).allocateInstance(type);
    }

    static final String[] TEXTS = {
        "confirm", "cca", "ok", "bb", "cancel", "ccc", "back", "ba", "loading", "aca", "error.title", "a cab", "mods", "abab", "mods.none", "bab bab", "mods.guide", "bbb", "mods.openfolder", "ab ba", "mods.restore", "aaa",
        "mods.browser", "bcb", "mod.import", "acc", "mod.import.file", "caa", "mod.import.github", "cbb", "mod.reloadrequired", "abc abc", "mod.remove.confirm", "ab ab ab", "none.found", "cc",
        "mod.enabled", "bca", "mod.disabled", "baa", "mod.failed", "cba", "mods.viewcontent", "cab ba", "mods.browser.reinstall", "bcc", "mods.browser.add", "aab", "mods.browser.view-releases", "cac",
        "mods.browser.releases", "abca", "mods.browser.noreleases", "ab cc", "mods.browser.latest", "(b)", "mods.browser.current", "bb cc", "mods.browser.fetching", "acab", "mods.browser.sortdate", "a b", "mods.browser.sortstars", "b a",
        "mods.github.open", "ccb", "mods.github.open-release", "bbc", "mods.update.available", "a: {0}", "mods.update.all", "aabb", "mods.downloading", "bacc {0}", "mod.installed", "ac", "mod.requiresversion", "bac {0}",
        "mod.requiresversion.details", "bc {0} cb", "mod.incompatiblemod", "caca", "mod.incompatiblemod.details", "caca bb", "mod.blacklisted", "acbc", "mod.blacklisted.details", "acbc bb", "mod.incompatiblegame", "cabc",
        "mod.circulardependencies", "aaca", "mod.circulardependencies.details", "aaca bb", "mod.incompletedependencies", "bbca", "mod.incompletedependencies.details", "bbca {0}", "mod.unmetdependencies", "ccaa", "mod.missingdependencies.details", "ccaa {0}",
        "mod.erroredcontent", "abcc", "mod.erroredcontent.details", "abcc bb", "mod.multiplayer.compatible", "bcbc", "mod.version", "cacb", "editor.name", "bcab", "editor.author", "abac", "editor.description", "cbab",
        "connectfail", "aba {0}", "feature.unsupported", "abba", "mods.reloadexit", "caab", "mod.dependencies.status", "ababa", "mod.dependencies.success", "bcbcb", "mod.dependencies.failure", "cacac"};

    static final String LIST = """
        [
        {repo: "cab/aa", name: "aa cab\\nbb", internalName: "a", author: "cab", lastUpdated: "2024-03-05T10:20:30Z", description: "abc abc\\nab", minGameVersion: "160", version: "1.2", stars: 5, hasIcon: true, iconHash: "h1",
            releases: {"159": {id: "76", version: "1.0"}, "160.8": {id: "77", version: "1.1"}, "160": {id: "78", version: "1.5"}}},
        {repo: "cab/bb", name: "bb", internalName: "b", author: "ba", lastUpdated: "2024-13-01T00:00:00Z", description: "ab", minGameVersion: "150", version: "2.0", hasJava: true, stars: 9, hasIcon: true, iconHash: "h/2"},
        {repo: "cab/cc", name: "cc a", internalName: "c", author: "", lastUpdated: "2024-03-05T10:20:29Z", description: "", minGameVersion: "146", version: "0.3", hasJava: true, legacyCompatible: true, stars: 0, hasIcon: true, iconHash: ""},
        {repo: "cab/dd", name: "abab", internalName: "d", author: "cc", lastUpdated: "2023-12-31T23:59:59Z", description: "cab", minGameVersion: "170.1", version: "3", hasScripts: true, stars: 12, hasIcon: true, iconHash: "x", releases: {}},
        {repo: "cab/ee", name: "e bab", internalName: "e", lastUpdated: "2020-01-01T00:00:00Z", minGameVersion: "136", version: "1", hasScripts: true, iosCompatible: true, stars: 3, hasIcon: true, iconHash: "z",
            releases: {"159": {id: "90", version: "9"}}},
        {repo: "cab/none", name: "aabbcc", internalName: "f", author: "bab", lastUpdated: "2019-05-05T05:05:05Z", description: "aa", minGameVersion: "160.9", version: "1", stars: 5}
        ]""";

    static final String DATES = """
        [
        {repo: "0", name: "0", minGameVersion: "1", lastUpdated: "2024-02-29T00:00:00Z"}, {repo: "1", name: "1", minGameVersion: "1", lastUpdated: "2023-02-29T00:00:00Z"}, {repo: "2", name: "2", minGameVersion: "1", lastUpdated: "2023-02-28T23:59:59Z"},
        {repo: "3", name: "3", minGameVersion: "1", lastUpdated: "2022-14-31T25:61:61Z"}, {repo: "4", name: "4", minGameVersion: "1", lastUpdated: "2023-3-1T1:2:4Zabc"}, {repo: "5", name: "5", minGameVersion: "1", lastUpdated: " 2023- 3-1T1:2:3Z"},
        {repo: "6", name: "6", minGameVersion: "1", lastUpdated: "2023-00-00T00:00:00Z"}, {repo: "7", name: "7", minGameVersion: "1", lastUpdated: "2022-11-30T00:00:01Z"}, {repo: "8", name: "8", minGameVersion: "1", lastUpdated: "02023-04-01T00:00:00Z"},
        {repo: "9", name: "9", minGameVersion: "1", lastUpdated: "1969-12-31T23:59:59Z"}, {repo: "10", name: "10", minGameVersion: "1", lastUpdated: "1900-03-01T00:00:00Z"}, {repo: "11", name: "11", minGameVersion: "1", lastUpdated: "1900-02-29T00:00:01Z"},
        {repo: "12", name: "12", minGameVersion: "1", lastUpdated: "2100-02-29T00:00:00Z"}, {repo: "13", name: "13", minGameVersion: "1", lastUpdated: "2100-02-28T00:00:00Z"}, {repo: "15", name: "15", minGameVersion: "1", lastUpdated: "2024-03-01T00:00:00Z"}, {repo: "14", name: "14", minGameVersion: "1", lastUpdated: "%s"}
        ]""";

    /** One that needs just the first version for mods with classes, one a version less, and a name there is no room for. */
    static final String EDGES = """
        [
        {repo: "cab/aa", name: "aa", internalName: "a", minGameVersion: "154", hasJava: true, lastUpdated: "2024-01-03T00:00:00Z"}, {repo: "cab/bb", name: "bb", internalName: "b", minGameVersion: "153.9", hasJava: true, lastUpdated: "2024-01-02T00:00:00Z"},
        {repo: "cab/cc", name: "abc abc abc abc abc abc abc abc abc abc abc abc abc abc abc", internalName: "c", minGameVersion: "154", lastUpdated: "2024-01-01T00:00:00Z"},
        {repo: "cab/dd", name: "dd", internalName: "d", minGameVersion: "154", lastUpdated: "2023-01-01T00:00:00Z"}, {repo: "cab/ee", name: "ee", internalName: "e", minGameVersion: "154", lastUpdated: "2022-01-01T00:00:00Z"}
        ]""";

    static byte[] zip(String... files) throws Exception{
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        try(ZipOutputStream out = new ZipOutputStream(bytes)){
            for(int i = 0; i < files.length; i += 2){
                ZipEntry entry = new ZipEntry(files[i]);
                entry.setTimeLocal(java.time.LocalDateTime.of(2024, 1, 1, 0, 0));
                out.putNextEntry(entry);
                out.write(files[i + 1].getBytes(StandardCharsets.UTF_8));
                out.closeEntry();
            }
        }
        return bytes.toByteArray();
    }

    static byte[] png(int size, int color) throws Exception{
        Pixmap pixmap = new Pixmap(size, size);
        pixmap.fill(color);
        Fi file = Fi.tempFile("rodustry");
        file.writePng(pixmap);
        byte[] bytes = file.readBytes();
        file.delete();
        return bytes;
    }

    static String mod(String name, String version, String more){
        return "name: " + name + "\ndisplayName: \"" + name + " abc\"\nminGameVersion: \"160\"\nversion: \"" + version + "\"\n" + more;
    }

    /** The answers every case has. */
    static HashMap<String, Answer> network() throws Exception{
        HashMap<String, Answer> all = new HashMap<>();
        all.put(RAW + "mods.json", ok(LIST));
        // icons: one, one there isn't, one from the other address after a refusal, and one that is none
        all.put(RAW + "icons/cab_aa", ok(png(3, 0xff0000ff)));
        all.put(RAW + "icons/cab_bb", code(404));
        all.put(RAW + "icons/cab_cc", code(429));
        all.put(CDN + "icons/cab_cc", ok(png(5, 0x00ff00ff)));
        all.put(RAW + "icons/cab_dd", ok("no image"));
        all.put(CDN + "icons/cab_dd", ok("no image"));
        // aa: a mod of data, whose branch's zip is elsewhere, and whose release's is there
        all.put(API + "cab/aa", ok("{\"default_branch\": \"main\", \"language\": null}"));
        all.put(API + "cab/aa/zipball/main", new Answer(302, new String[]{"location", "https://zip/aa"}, new byte[0], null, null));
        byte[] aa = zip("aa-1/mod.json", mod("a", "1.2", ""), "aa-1/content/items/ab.json", "{}");
        all.put("https://zip/aa", ok(aa, "Content-Length", "" + aa.length));
        all.put(API + "cab/aa/releases/77", ok("{\"zipball_url\": \"https://zip/77\"}"));
        all.put("https://zip/77", ok(zip("mod.json", mod("a", "1.1", ""))));
        all.put(API + "cab/aa/releases", ok("[{\"name\": \"ab 2\", \"published_at\": \"2024-03-05T10:20:30Z\", \"html_url\": \"https://html/2\", \"url\": \"https://api/releases/77\"}, "
            + "{\"name\": null, \"published_at\": \"2023-01-02T10:20:30Z\", \"html_url\": \"https://html/1\", \"url\": \"https://api/releases/404\"}]"));
        // bb: a mod with classes, its jar for Android first
        all.put(API + "cab/bb", ok("{\"default_branch\": \"main\", \"language\": \"Java\"}"));
        String jars = "{\"assets\": [{\"name\": \"source.zip\", \"browser_download_url\": \"https://zip/source\"}, {\"name\": \"bb.jar\", \"browser_download_url\": \"https://zip/bb\"}%s]}";
        all.put(API + "cab/bb/releases/latest", ok(jars.formatted(", {\"name\": \"dexed.jar\", \"browser_download_url\": \"https://zip/dexed\"}")));
        all.put(API + "cab/bb/releases/12", ok(jars.formatted("")));
        all.put(API + "cab/bb/releases", ok("[{\"name\": \"bb\", \"published_at\": \"2024-03-05\", \"html_url\": \"https://html/3\", \"url\": \"12\"}]"));
        all.put("https://zip/dexed", ok(zip("mod.json", mod("b", "2.0", "java: true"))));
        all.put("https://zip/bb", ok(zip("mod.json", mod("b", "1.9", "java: true"))));
        // cc: a release without a jar. dd: no branch's zip. ee: the zip is no mod, and none is no zip
        all.put(API + "cab/cc/releases/latest", ok("{\"assets\": []}"));
        all.put(API + "cab/dd", ok("{\"default_branch\": \"main\"}"));
        all.put(API + "cab/dd/releases", ok("[]"));
        all.put(API + "cab/dd/zipball/main", code(500));
        all.put(API + "cab/ee", ok("{\"default_branch\": \"b/c\", \"language\": \"JavaScript\"}"));
        all.put(API + "cab/ee/zipball/b/c", ok(zip("abc.txt", "abc")));
        all.put(API + "cab/ee/releases", ok("no json: ["));
        all.put(API + "cab/none", ok("{\"default_branch\": \"main\", \"language\": \"Kotlin\"}"));
        all.put(API + "cab/none/releases/latest", down("no protocol", null));
        all.put(API + "cab/none/releases", down("ab", "bad SSL"));
        all.put(API + "ab/zip", ok("{\"default_branch\": \"main\"}"));
        all.put(API + "ab/zip/zipball/main", ok("no zip"));
        all.put(API + "ab/none", code(451));
        return all;
    }

    /** A case's own answers. */
    static void change(HashMap<String, Answer> all, String flags){
        if(flags.contains("second")){
            all.put(CDN + "mods.json", all.get(RAW + "mods.json"));
            all.put(RAW + "mods.json", code(500));
        }
        if(flags.contains("down")) all.put(RAW + "mods.json", down("trust anchor ab", null));
        if(flags.contains("refused")){
            all.put(RAW + "mods.json", code(503));
            all.put(CDN + "mods.json", code(403));
        }
        if(flags.contains("garbage")) all.put(RAW + "mods.json", ok("[{repo: [}"));
        if(flags.contains("empty")) all.put(RAW + "mods.json", ok("[]"));
        if(flags.contains("dates")) all.put(RAW + "mods.json", ok(DATES.formatted("abc")));
        if(flags.contains("edges")) all.put(RAW + "mods.json", ok(EDGES));
    }

    static final String[] SOME = {
        "mods/a/mod.json", mod("a", "1.0", "repo: cab/aa\nauthor: \"cab\"\ndescription: \"abc bca\""),
        "mods/b/mod.json", mod("b", "2.0", "java: true\nrepo: cab/bb"),
        "mods/c/mod.json", mod("c", "", "hidden: true\ndescription: \"aaa\"")};

    /** Mods in every state there is. */
    static final String[] STATES = {
        "mods/a/mod.json", "name: a\ndisplayName: \"[red]aa[]\"\nversion: \"1\"\ndescription: \"abc\"\nsubtitle: \"ab ba\"\nminGameVersion: \"100\"",
        "mods/b/mod.json", mod("ui-lib", "1", "author: b"), "mods/c/mod.json", "name: c\ndisplayName: \"c\"\nminGameVersion: \"170\"",
        "mods/d/mod.json", mod("d", "1", "dependencies: [e]"), "mods/e/mod.json", mod("e", "1", "dependencies: [d]"),
        "mods/f/mod.json", mod("f", "1", "dependencies: [g]"), "mods/g/mod.json", mod("g", "1", "dependencies: [zz, yy]"),
        "mods/h/mod.json", mod("h", "1", "description: \"abc\\nabc\""), "mods/h/content/items/ab.json", "cost: 2", "mods/h/content/items/cc.json", "{}",
        "mods/i/mod.json", mod("i", "1", "hidden: true"), "mods/j/mod.json", mod("j", "1", "description: \"aabbcc\"")};

    static final String[] NEW = {
        "new/0/mod.json", mod("n", "1", ""), "new/1/abc.txt", "abc", "new/2/mod.json", mod("m", "1", "dependencies: [n]")};

    static String[] join(String[]... all){
        return Seq.with(all).<String>flatMap(Seq::with).toArray(String.class);
    }

    /** Steps from words: "name" or "name n", where a name's own words end with a /. */
    static Object[] steps(String... lines){
        ArrayList<Object> out = new ArrayList<>();
        for(String line : lines){
            for(String step : line.split(", ")){
                int space = step.lastIndexOf(' ');
                out.add(step.substring(0, space));
                out.add(Float.parseFloat(step.substring(space + 1)));
            }
        }
        return out.toArray();
    }

    static final String SHOWN = "act 0.1, act 0.5", GONE = "act 0.6, act 0.1, act 0.1, act 0.1";

    static final Object[][] CASES = {
        // the list of mods that can be had
        {"browser", "", SOME, steps("browser 0", SHOWN, "net 1", SHOWN, "draw 0", "act 0.1", "net 9", "act 0.1", "draw 0", "act 0.1", "net 9", "act 0.1", "draw 0", "act 0.1", "state 0", "press Icon.list 0", "act 0.1", "type b 0", "act 0.1", "type ab/cc 0", "act 0.1", "type zz 0", "act 0.1",
            "type  0", "act 0.1", "resize 0", "escape 0", GONE, "browser 0", SHOWN, "draw 0", "state 0")},
        {"listing", "", SOME, steps("browser 0", "net 1", SHOWN, "press aa cab 0", SHOWN, "draw 0", "press ccb 0", "press cac 0", "act 0.1", "net 9", SHOWN, "draw 0", "press bbc 1", "press ccb 0", "press aab 1", "act 0.1", "net 9", "act 0.1", GONE,
            "press ba 2", GONE, "press ba 1", GONE, "press bb 0", SHOWN, "press ba 0", GONE)},
        {"add", "looks", new String[0], steps("mods 0", "net 1", "browser 0", "act 0.1", SHOWN, "press aa cab 0", SHOWN, "press aab 0", "act 0.1", "draw 0", "net 9", "act 0.1", "net 9", "state 0", "act 0.1", GONE, "state 0", "escape 0", GONE, "escape 0", GONE, "act 0.5", "press bb 0", GONE, "state 0")},
        {"tall", "tall mobile", SOME, steps("mods 0", "net 1", SHOWN, "browser 0", SHOWN, "draw 0", "act 0.1", "net 9", "act 0.1", "draw 0", "act 0.1", "press e bab 0", SHOWN, "draw 0", "state 0")},
        {"ios", "ios mobile", SOME, steps("browser 0", "net 1", SHOWN, "press Icon.list 0", "act 0.1")},
        {"second", "second", SOME, steps("browser 0", "net 1", "act 0.1", "net 1", SHOWN)},
        {"down", "down", SOME, steps("browser 0", SHOWN, "net 1", "act 0.1", "net 1", "act 0.1", SHOWN, GONE)},
        {"refused", "refused", SOME, steps("mods 0", SHOWN, "net 9", "act 0.1", SHOWN, "draw 0", "browser 0", "act 0.1", "net 1", "act 0.1")},
        {"garbage", "garbage", SOME, steps("browser 0", SHOWN, "net 9", "act 0.1", SHOWN, "browser 0", "net 1", "act 0.1")},
        {"empty", "empty", SOME, steps("browser 0", "net 9", SHOWN, "order 0")},
        {"dates", "dates", SOME, steps("browser 0", "net 9", "act 0.1", "order 0")},
        {"dependencies", "", new String[0], steps("dependencies 0", "net 1", "act 0.1", "act 0.5", "draw 0", "net 9", "act 0.1", "net 9", "state 0", "act 0.1", "press bb 0", GONE)},
        {"dependencies switched off", "looks off", new String[0], steps("dependencies 0", "net 1", "act 0.1", "act 0.5", "net 9", "act 0.1", "net 9", "state 0", "act 0.1", "press bb 0", GONE)},
        {"wide", "wide", SOME, steps("browser 0", "net 1", SHOWN, "draw 0", "resize 0")},
        {"edges", "edges wide", new String[]{"mods/a/mod.json", "name: a\ndisplayName: \"abc abc abc abc abc abc abc abc abc abc abc abc abc abc abc abc abc abc\"\nminGameVersion: \"160\""},
            steps("browser 0", "net 1", SHOWN, "draw 0", "escape 0", GONE, "mods 0", SHOWN, "draw 0")},
        {"a bad icon", "", new String[]{"modIconCache/cab_aa_h1.png", "no image"}, steps("browser 0", "net 1", SHOWN, "state 0", "draw 0", "act 0.1", "state 0", "draw 0")},
        {"no dependency", "", new String[0], steps("dependencies 1", "net 1", "act 0.1", "act 0.5", "draw 0", "escape 0", GONE)},
        // the mods there are
        {"none", "", new String[0], steps("mods 0", SHOWN, "draw 0", "press bbb 0", "press ab ba 0", "press ba 0", GONE)},
        {"mods", "", SOME, steps("mods 0", SHOWN, "draw 0", "icon 0", "act 0.1", "net 1", "act 0.1", "draw 0", "press Icon.downOpen 1", "act 0.1", "state 0", "type b 0", "act 0.1", "type zz 0", "act 0.1", "resize 0", "press Icon.trash 0", SHOWN, "press bb 0", "act 0.1", GONE, "state 0",
            "press Icon.trash 1", "act 0.1", "press ccc 0", GONE, "escape 0", GONE, "act 0.5", "draw 0")},
        {"states", "", STATES, steps("mods 0", SHOWN, "draw 0")},
        {"states shown", "looks", STATES, steps("mods 0", "press ]aa 0", SHOWN, "press ba 1", GONE, "press d abc 0", SHOWN, "press ba 1", GONE, "press f abc 0", SHOWN, "press ba 1", GONE, "press g abc 0", SHOWN, "press ba 1", GONE,
            "press ui-lib 0", SHOWN, "press ba 1", GONE, "press cabc 0", SHOWN, "press ba 1", GONE, "press h abc 0", SHOWN, "draw 0", "press cab ba 0", SHOWN, "draw 0", "act 0.1", "press region 0", "resize 0", GONE)},
        {"failed", "failed", SOME, steps("mods 0", SHOWN, "state 0", "press aaa 0", "act 0.1", "state 0")},
        {"steam", "steam looks", SOME, steps("mods 0", "net 1", SHOWN, "press Icon.link 0", "press Icon.export 0", "press Icon.export 1", "press a abc 0", SHOWN, "press ccb 0")},
        {"mobile", "mobile looks", SOME, steps("mods 0", SHOWN, "press a abc 0", SHOWN, "draw 0")},
        {"tall mods", "mobile tall", SOME, steps("mods 0", SHOWN, "type c 0", "act 0.1", "draw 0")},
        {"details", "", SOME, steps("mods 0", SHOWN, "net 1", "press a abc 0", SHOWN, "draw 0", "press ab ba 1", "press ccb 0", "press bcc 0", "act 0.1", "net 1", SHOWN, GONE, "draw 0", "press ccb 1", "press aab 0", "net 1", "act 0.1", "net 1", "net 1", "state 0", "act 0.1", GONE, "act 0.1", "state 0")},
        {"a release", "looks", SOME, steps("mods 0", "press a abc 0", SHOWN, "press bcc 0", "act 0.1", "net 2", SHOWN, "press bbc 0", "press aab 2", "net 1", "net 1", "act 0.1", "act 0.5", "press ccc 0", GONE, "press aab 1", "net 1", "net 1", "net 1", "state 0", "act 0.1", GONE)},
        {"a jar", "looks", SOME, steps("mods 0", "press b abc 0", SHOWN, "press bcc 0", "act 0.1", "net 2", SHOWN, "press aab 0", "net 1", "net 1", "state 0", "act 0.1", GONE, "act 0.1", "net 9")},
        {"releases", "looks", SOME, steps("releases 0", "act 0.1", "net 9", "act 0.1", GONE, "releases 1", "act 0.1", "net 9", "act 0.1", "act 0.1", GONE, "releases 2", "act 0.1", "net 9", "act 0.1", GONE, "releases 3", "act 0.1", "net 9", "act 0.1", "releases 4", "net 9", "act 0.1", "net 9", "act 0.1", GONE)},
        // importing
        {"files", "", join(SOME, NEW), steps("mods 0", "net 1", SHOWN, "press acc 0", SHOWN, "draw 0", "press caa 0", GONE, "choose 3", "act 0.1", SHOWN, "state 0", "press ba 0", GONE, "press bb 0", GONE)},
        {"github", "", new String[0], steps("mods 0", SHOWN, "press acc 0", SHOWN, "press cbb 0", "act 0.1", SHOWN, "draw 0", "type  https://github.com/cab/a a  0", "act 0.1", "press bb 0", "act 0.1", "net 1", "act 0.1", "net 1", "act 0.1", "net 9", "state 0", GONE, "act 0.1")},
        {"github, switched off", "looks off", new String[0], steps("mods 0", SHOWN, "press acc 0", SHOWN, "press cbb 0", "act 0.1", SHOWN, "type cab/aa 0", "act 0.1", "press bb 0", "act 0.1", "net 9", "act 0.1", "net 9", "act 0.1", "net 9", "state 0", GONE, "act 0.1")},
        {"files that fail", "looks dex", join(SOME, NEW), steps("mods 0", "net 1", SHOWN, "press acc 0", SHOWN, "press caa 0", GONE, "choose 3", "act 0.1", SHOWN, "state 0")},
        {"github listed", "looks", new String[0], steps("mods 0", "net 1", SHOWN, "press acc 0", SHOWN, "press cbb 0", SHOWN, "type CAB/AA 0", "act 0.1", "press bb 0", "act 0.1", "net 1", "net 1", "net 1", "state 0", "act 0.1", GONE, "state 0", "press acc 0", "press cbb 0", SHOWN)},
        {"imports", "looks", new String[0], steps("mods 0", "net 1", SHOWN, "github 0", "act 0.1", "net 9", "act 0.1", SHOWN, "github 1", "net 9", "act 0.1", SHOWN, "github 2", "net 9", "act 0.1", "github 3", "net 9", "act 0.1", "github 4", "net 9", "act 0.1", SHOWN,
            "github 5", "net 9", "act 0.1", SHOWN, "github 6", "net 9", "act 0.1", "state 0", "github 7", "net 9", "act 0.1", "act 0.6", "github 8", "net 9", "act 0.1", "state 0")},
        {"cancelled", "looks", new String[0], steps("mods 0", "net 1", SHOWN, "github 0", "act 0.1", "press ccc 0", "net 1", GONE, "github 9", "net 1", "act 0.1", "press ccc 0", "net 9", GONE, "github 9", "net 2", "press ccc 0", "net 9", GONE, "github 6", "net 1", "press ccc 0", "net 9", "act 0.1", "github 8", "press ccc 0", "net 9", "github 8", "net 1", "press ccc 0", "net 9", GONE, "state 0")},
        // updating
        {"updates", "", new String[]{"mods/a/mod.json", mod("a", "0.9", "repo: cab/aa"), "mods/b/mod.json", mod("b", "1.9", "java: true"), "mods/c/mod.json", mod("c", "0.3", "repo: cab/cc")},
            steps("repo 0", "mods 0", SHOWN, "net 1", "act 0.1", "state 0", "draw 0", "press aabb 0", "act 0.1", "act 0.1", "net 1", "net 1", "net 1", "act 0.1", "act 0.6", "act 0.1", "state 0", "act 0.1", "net 9", "act 0.1", "act 0.6", "act 0.1", "act 0.1", "state 0", "press ba 0", GONE)},
        {"update", "looks", new String[]{"mods/a/mod.json", mod("a", "0.9", "repo: cab/aa"), "mods/c/mod.json", mod("c", "0.2", "repo: cab/cc")},
            steps("mods 0", "net 1", SHOWN, "press a: 0", "act 0.1", "net 9", "act 0.1", GONE, "state 0", "press a: 0", "net 9", "act 0.1", "act 0.1", "state 0", "press Icon.trash 1", SHOWN, "press bb 0", GONE, "state 0")},
        {"updates stopped", "looks", new String[]{"mods/a/mod.json", mod("a", "0.9", "repo: cab/aa"), "mods/c/mod.json", mod("c", "0.2", "repo: cab/cc")},
            steps("mods 0", "net 1", SHOWN, "press aabb 0", "act 0.1", "press aabb 0", "act 0.1", "press ccc 0", "act 0.1", GONE, "net 9", "press aabb 0", "press ba 0", GONE, "net 9", "state 0")},
        {"updates, switched off", "looks off", new String[]{"mods/a/mod.json", mod("a", "0.9", "repo: cab/aa"), "mods/c/mod.json", mod("c", "0.2", "repo: cab/cc")},
            steps("mods 0", "net 1", SHOWN, "press a: 1", "act 0.1", "net 9", "act 0.1", "net 9", "act 0.1", "net 9", "act 0.1", GONE, "act 0.6", "state 0")},
        {"update them all, switched off", "looks off", new String[]{"mods/a/mod.json", mod("a", "0.9", "repo: cab/aa"), "mods/c/mod.json", mod("c", "0.2", "repo: cab/cc")},
            steps("mods 0", "net 1", SHOWN, "press aabb 0", "act 0.1", "net 9", "act 0.1", "act 0.6", "act 0.1", "net 9", "act 0.1", "state 0")},
        {"updates, less one", "looks", new String[]{"mods/a/mod.json", mod("a", "0.9", "repo: cab/aa"), "mods/c/mod.json", mod("c", "0.2", "repo: cab/cc")},
            steps("mods 0", "net 1", SHOWN, "press Icon.trash 0", SHOWN, "press bb 0", GONE, SHOWN, "state 0")},
        {"updates, stopped and again", "looks", new String[]{"mods/a/mod.json", mod("a", "0.9", "repo: cab/aa"), "mods/c/mod.json", mod("c", "0.2", "repo: cab/cc")},
            steps("mods 0", "net 1", SHOWN, "press aabb 0", "act 0.1", "press ccc 0", "act 0.1", GONE, "net 9", "act 0.1", "press aabb 0", "act 0.1", "net 9", "act 0.1", "act 0.6", "act 0.1", "net 9", "act 0.1", "state 0")},
    };

    /** Steps at random, told by what is seen. */
    static Object[] random(int seed){
        java.util.Random rand = new java.util.Random(seed);
        ArrayList<String> out = new ArrayList<>(List.of(seed % 3 == 0 ? "browser 0" : "mods 0", "act 0.1", "act 0.5", "net 1", "act 0.1"));
        String[] words = {"a", "b", "cab", "cab/aa", "cab/bb", "ab/zip", "https://github.com/cab/none"};
        for(int i = 0; i < 30; i++){
            switch(rand.nextInt(12)){
                case 0, 1, 2, 3, 4 -> out.add("any " + rand.nextInt(60));
                case 5, 6 -> out.add("net " + (1 + rand.nextInt(3)));
                case 7 -> out.add("type " + words[rand.nextInt(words.length)] + " 0");
                case 8 -> out.add("choose " + rand.nextInt(4));
                case 9 -> out.add("draw 0");
                case 10 -> out.add(rand.nextBoolean() ? "escape 0" : "resize 0");
                default -> {
                    out.add("act 0.6");
                    out.add("act 0.1");
                }
            }
            out.add("act 0.1");
        }
        out.add("state 0");
        return steps(String.join(", ", out));
    }

    /** What is on the scene and seen, in its order. */
    static <T extends Element> ArrayList<T> seen(Class<T> type, Element e, ArrayList<T> out){
        if(!e.visible) return out;
        if(type.isInstance(e)) out.add(type.cast(e));
        if(e instanceof Group g) for(Element child : g.getChildren()) seen(type, child, out);
        return out;
    }

    static String textOf(Button b) throws Exception{
        if(b instanceof ImageButton i && i.getStyle().imageUp != null) return named(i.getStyle().imageUp).replace("\"", "");
        StringJoiner out = new StringJoiner("|");
        for(Label l : seen(Label.class, b, new ArrayList<>())) out.add(l.getText().toString());
        return out.toString();
    }

    static void press(Button b) throws Exception{
        told.append('<').append(textOf(b)).append("> ");
        if(!b.isDisabled()) b.fireClick();
    }

    /** Tells the texts and a sum of where they are, unless they're the last ones. */
    static void look(String[] last){
        CRC32 places = new CRC32();
        StringBuilder texts = new StringBuilder();
        for(Label l : seen(Label.class, Core.scene.root, new ArrayList<>())){
            texts.append(l.getText()).append('|');
            places.update((bits(l.x, l.y, l.getWidth(), l.getHeight(), l.color.a) + ";").getBytes(StandardCharsets.UTF_8));
        }
        if(!last[0].contentEquals(texts)) told.append(texts);
        last[0] = texts.toString();
        told.append(places.getValue()).append(' ');
    }

    static final Object[][] IMPORTS = {{"cab/aa", null}, {"cab/cc", null}, {"cab/dd", null}, {"cab/ee", null}, {"cab/none", null}, {"ab/none", null}, {"cab/bb", "12"}, {"ab/zip", null}, {"cab/aa", "77"}, {"cab/aa", null}};

    static Case made(String name, String flags, String[] files, Object[] steps) throws Exception{
        Case c = new Case();
        c.whole = !flags.contains("looks");
        c.steps = steps;
        told = c.told;
        requests.clear();
        answers = network();
        change(answers, flags);
        chooser = null;
        Vars.dataDirectory.emptyDirectory();
        Core.files.cache("modIconCache").deleteDirectory();
        Vars.modDirectory.mkdirs();
        Vars.tmpDirectory.mkdirs();
        Core.settings.clear();
        for(int i = 0; i < files.length; i += 2) Vars.dataDirectory.child(files[i]).writeString(files[i + 1]);
        Vars.mobile = flags.contains("mobile");
        Vars.ios = flags.contains("ios");
        Vars.steam = flags.contains("steam");
        if(flags.contains("steam")) Core.settings.put("c-steamid", "12");
        if(flags.contains("failed")){
            Core.settings.put("mod-b-failed", true);
            Core.settings.put("mod-b-enabled", false);
            Core.settings.put("mod-c-enabled", false);
        }
        // what was switched off before it was there
        if(flags.contains("off")) for(String mod : new String[]{"a", "b"}) Core.settings.put("mod-" + mod + "-enabled", false);
        Vars.tree = new FileTree();
        Vars.content = new ContentLoader();
        Vars.content.createBaseContent();
        Events.clear();
        Mods mods = Vars.mods = new Mods(){
            // what Android says of a jar it can't load, and an error that says nothing
            @Override public LoadedMod importMod(Fi file) throws IOException{
                if(flags.contains("dex")) throw new IOException(file.name().equals("0") ? "ab Writable Dex ab" : file.name().equals("1") ? "writable-dex" : null);
                return super.importMod(file);
            }
        };
        mods.load();
        mods.loadContent();
        for(ContentType type : ContentType.all) for(Content content : Vars.content.getBy(type)) if(content.minfo.mod != null && content instanceof UnlockableContent u) u.uiIcon = Core.atlas.find("item-copper");
        ModsDialog[] dialog = {null};
        Field updates = ModsDialog.class.getDeclaredField("withUpdates"), list = ModBrowserDialog.class.getDeclaredField("modList");
        updates.setAccessible(true);
        list.setAccessible(true);
        c.build = root -> {
            Vars.ui.loadfrag = new LoadingFragment();
            Vars.ui.loadfrag.build(Core.scene.root);
            dialog[0] = Vars.ui.mods = new ModsDialog();
            try{
                // Java's set has the order of the mods' identity hashes
                updates.set(dialog[0], new OrderedSet<LoadedMod>());
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        };
        c.ops.put("mods", v -> dialog[0].show());
        c.ops.put("browser", v -> dialog[0].browser.show());
        c.ops.put("net", v -> {
            for(int i = 0; i < (int)v && !requests.isEmpty(); i++) requests.poll().run();
        });
        c.ops.put("any", v -> {
            // a dialog over the others has the pointer
            ArrayList<Button> all = seen(Button.class, Vars.ui.loadfrag.shown() || Core.scene.getDialog() == null ? Core.scene.root : Core.scene.getDialog(), new ArrayList<>());
            try{
                if(!all.isEmpty()) press(all.get((int)v % all.size()));
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        });
        for(int i = 0; i < steps.length; i += 2){
            String step = (String)steps[i];
            if(step.startsWith("press ")) c.ops.put(step, v -> {
                try{
                    String want = step.substring(6);
                    ArrayList<Button> same = new ArrayList<>(), like = new ArrayList<>();
                    for(Button b : seen(Button.class, Core.scene.root, new ArrayList<>())){
                        if(textOf(b).equals(want)) same.add(b);
                        if(textOf(b).contains(want)) like.add(b);
                    }
                    if(!same.isEmpty()) like = same;
                    if((int)v >= like.size()){
                        StringJoiner all = new StringJoiner(", ");
                        for(Button b : seen(Button.class, Core.scene.root, new ArrayList<>())) all.add(textOf(b).replace("\n", "/"));
                        missed.add(name + ": no button to " + step + " " + v + " in " + all);
                        return;
                    }
                    press(like.get((int)v));
                }catch(Exception e){
                    throw new RuntimeException(e);
                }
            });
            if(step.startsWith("type ")) c.ops.put(step, v -> {
                ArrayList<TextField> all = seen(TextField.class, Core.scene.root, new ArrayList<>());
                if(all.isEmpty()) return;
                // the last is the top dialog's
                TextField field = all.get(all.size() - 1 - (int)v);
                // the recorder's font has few letters
                field.setOnlyFontChars(false);
                field.setText(step.substring(5));
                field.change();
            });
        }
        c.ops.put("escape", v -> {
            if(Core.scene.getDialog() == null) return;
            InputEvent event = new InputEvent();
            event.type = InputEvent.InputEventType.keyDown;
            event.keyCode = KeyCode.escape;
            Core.scene.getDialog().fire(event);
        });
        c.ops.put("choose", v -> {
            if(chooser == null) return;
            Seq<Fi> found = Seq.with(Vars.dataDirectory.child("new").list()).sort(Structs.comparing(Fi::name));
            found.truncate((int)v);
            var asked = chooser;
            chooser = null;
            asked.handleChooseResult(found.toArray(Fi.class));
        });
        c.ops.put("icon", v -> mods.list().each(m -> m.iconTexture == null, m -> m.iconTexture = new Texture(new Pixmap(7, 7))));
        c.ops.put("resize", v -> Events.fire(new ResizeEvent()));
        // the listing's order
        c.ops.put("order", v -> {
            try{
                Seq<ModListing> all = (Seq<ModListing>)list.get(dialog[0].browser);
                told.append(all == null ? "null" : all.toString(" ", m -> m.repo)).append(' ');
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        });
        // a mod's repository that only the settings have
        c.ops.put("repo", v -> mods.getMod("b").setRepo("cab/bb"));
        c.ops.put("github", v -> {
            Object[] what = IMPORTS[(int)v];
            if(what[1] == null) dialog[0].githubImportMod((String)what[0], what[0].equals("cab/cc"), v == 0f);
            else dialog[0].githubImportMod((String)what[0], what[0].equals("cab/bb"), (String)what[1], true);
        });
        c.ops.put("releases", v -> {
            String[] repos = {"cab/dd", "cab/dd", "cab/ee", "cab/none", "cab/zz"};
            dialog[0].viewReleases(repos[(int)v], v == 0f, v < 2f);
        });
        c.ops.put("dependencies", v -> dialog[0].browser.downloadDependencies(v == 0f ? Seq.with("b", "zz", "a", "yy") : Seq.with("zz"), got -> told.append("got ").append(got).append(' ')));
        c.ops.put("state", v -> {
            told.append(mods.requiresReload()).append(' ').append(Core.settings.getString("lastmod")).append(' ');
            for(LoadedMod m : mods.list()) told.append(m.name).append(' ').append(m.meta.version).append(' ').append(m.enabled()).append(' ').append(m.shouldBeEnabled()).append(' ').append(m.getRepo()).append(' ').append(dialog[0].hasUpdate(m)).append("; ");
            ArrayList<String> all = new ArrayList<>();
            for(String folder : new String[]{"tmp", "modIconCache", "mods"}) for(Fi file : Vars.dataDirectory.child(folder).list()) all.add(folder + "/" + file.name());
            for(Fi file : Core.files.cache("modIconCache").list()) all.add("cache/" + file.name());
            Collections.sort(all);
            told.append(all).append(' ');
        });
        if(!c.whole){
            // act by another name, since VectorsUiScreens' own step has nothing told after it
            c.ops.put("look", v -> {
                try{
                    posted().run();
                }catch(Exception e){
                    throw new RuntimeException(e);
                }
                Core.scene.act(v);
            });
            String[] last = {""};
            Seq<String> all = c.ops.keys().toSeq();
            for(String op : all){
                Floatc run = c.ops.get(op);
                c.ops.put(op, v -> {
                    run.get(v);
                    look(last);
                });
            }
            for(int i = 0; i < steps.length; i += 2) if(steps[i].equals("act")) steps[i] = "look";
        }
        return c;
    }

    static String versions(){
        String[] all = {null, "", "[v160]", "[v160.8] ab", "ab [v160.8]", "a [v160] b", "a [v160] b [v159]", "[b160]", "[v7]", "[v14.9]", "[v15]", "[v160.]", "[v160.]a[v160.8]", "[v160.8.1]", "[v99999999999]", "[v160.99999999999]", "[v160", "[[v160.7]]", "[v160][v159]", "[v7] [v160]", "[V160]", "v160", "[v-160]", "[v0160]",
            "160", "160.8", "160.0", "160.", ".8", ".", "1.2.3", "160.8.", "-1", "-1.8", "+160", "abc", "160.a", "a.8", " 160", "160.-8", "99999999999", "0", "160.9", "2147483647", "160.08"};
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        int build = Version.build, revision = Version.revision;
        for(String s : all){
            StringBuilder row = new StringBuilder("[" + (s == null ? "null" : str(s)) + ", ");
            for(int[] tag : new int[][]{ModsDialog.parseVersionTag(s), ModsDialog.parseVersion(s)}) row.append(tag == null ? "null" : Arrays.toString(tag)).append(", ");
            StringJoiner matches = new StringJoiner(" ");
            for(int[] at : new int[][]{{160, 8}, {160, 0}, {159, 8}, {-1, 0}}){
                Version.build = at[0];
                Version.revision = at[1];
                ModListing listing = new ModListing();
                if(s != null){
                    listing.releases = new ArrayMap<>();
                    listing.releases.put(s, new ModListing.ModRelease());
                    listing.releases.put("160", null);
                }
                ModListing.ModRelease release = listing.getMatchingRelease();
                matches.add(ModsDialog.matchesGameVersion(s) + " " + ModsDialog.matchesGameVersion(ModsDialog.parseVersion(s)) + " " + (release != null));
            }
            out.add(row.append(str(matches.toString())).append("]").toString());
        }
        Version.build = build;
        Version.revision = revision;
        return out.toString();
    }

    static String answer(Answer a){
        if(a.code == -1) return "[-1, " + str(a.message) + (a.cause == null ? "" : ", " + str(a.cause)) + "]";
        StringJoiner headers = new StringJoiner(", ", "{", "}");
        for(int i = 0; i < a.headers.length; i += 2) headers.add(str(a.headers[i]) + ": " + str(a.headers[i + 1]));
        return "[" + a.code + ", " + headers + ", " + str(Base64.getEncoder().encodeToString(a.body)) + "]";
    }

    static void set(Class<?> type, String field, Object value) throws Exception{
        Field f = type.getDeclaredField(field);
        f.setAccessible(true);
        f.set(null, value);
    }

    static void cases(StringJoiner out) throws Exception{
        URL.setURLStreamHandlerFactory(protocol -> !protocol.equals("https") ? null : new URLStreamHandler(){
            @Override protected URLConnection openConnection(URL url){ return new Connection(url); }
        });
        set(Http.class, "exec", new Tasks(true));
        set(Vars.class, "mainExecutor", new Tasks(false));
        Vars.ui = blank(Ui.class);
        Vars.ui.content = blank(Info.class);
        Vars.skipModCode = true;
        Vars.headless = false;
        Version.build = 160;
        Version.revision = 8;
        Version.type = "official";
        Log.useColors = false;
        Log.level = Log.LogLevel.err;
        Log.logger = (level, text) -> told.append("log ").append(text.split("\n")[0].replace(Vars.dataDirectory.absolutePath() + "/", "")).append(' ');
        Vars.platform = new Platform(){
            @Override public void showFileChooser(FileChooser.FileChooserParams params){
                chooser = params;
                told.append("chooser ").append(params.open).append(' ').append(params.allowMultiple).append(' ').append(Arrays.toString(params.extensions)).append(' ');
            }
            @Override public void viewListing(Publishable pub){ told.append("viewListing ").append(pub.steamTitle()).append(' '); }
            @Override public void publish(Publishable pub){ told.append("publish ").append(pub.steamTitle()).append(' '); }
        };
        Application headless = Core.app;
        String data = Vars.dataDirectory.absolutePath();
        Core.app = (Application)java.lang.reflect.Proxy.newProxyInstance(VectorsModBrowser.class.getClassLoader(), new Class<?>[]{Application.class}, (proxy, method, args) -> {
            switch(method.getName()){
                case "openURI", "openFolder" -> {
                    told.append(method.getName()).append(' ').append(((String)args[0]).replace(data, "")).append(' ');
                    return true;
                }
                case "exit" -> {
                    told.append("exit ");
                    return null;
                }
            }
            return method.invoke(headless, args);
        });
        Graphics wide = Core.graphics;
        StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}"), files = new StringJoiner(",\n", "{\n", "\n}"), texts = new StringJoiner(", ", "{", "}"), net = new StringJoiner(",\n", "{\n", "\n}");
        for(int i = 0; i < TEXTS.length; i += 2) texts.add(str(TEXTS[i]) + ": " + str(TEXTS[i + 1]));
        ArrayList<Object[]> all = new ArrayList<>(Arrays.asList(CASES));
        for(int i = 0; i < 24; i++) all.add(new Object[]{"random " + i, "looks " + new String[]{"", "tall mobile", "", "steam", "failed", "second"}[i % 6], i % 4 == 3 ? STATES : join(SOME, NEW), random(i)});
        HashMap<String, Answer> base = network();
        for(var entry : new TreeMap<>(base).entrySet()) net.add(str(entry.getKey()) + ": " + answer(entry.getValue()));
        for(Object[] row : all){
            String name = (String)row[0], flags = (String)row[1];
            Case c = made(name, flags, (String[])row[2], (Object[])row[3]);
            if(flags.contains("tall")) Core.graphics = new MockGraphics(){
                @Override public int getWidth(){ return 500; }
                @Override public int getHeight(){ return 600; }
                @Override public int getBackBufferWidth(){ return 500; }
                @Override public int getBackBufferHeight(){ return 600; }
            };
            if(flags.contains("wide")) Core.graphics = new MockGraphics(){
                @Override public int getWidth(){ return 1500; }
                @Override public int getHeight(){ return 700; }
                @Override public int getBackBufferWidth(){ return 1500; }
                @Override public int getBackBufferHeight(){ return 700; }
            };
            cases.add(str(name) + ": " + play(c));
            Core.graphics = wide;
            StringJoiner its = new StringJoiner(", ", "{", "}"), own = new StringJoiner(", ", "{", "}");
            String[] written = (String[])row[2];
            for(int i = 0; i < written.length; i += 2) its.add(str(written[i]) + ": " + str(written[i + 1]));
            for(var entry : new TreeMap<>(answers).entrySet()) if(!base.containsKey(entry.getKey()) || !answer(base.get(entry.getKey())).equals(answer(entry.getValue()))) own.add(str(entry.getKey()) + ": " + answer(entry.getValue()));
            files.add(str(name) + ": {\"flags\": " + str(flags) + ", \"files\": " + its + ", \"answers\": " + own + "}");
        }
        if(missed.length() > 0) throw new IllegalArgumentException(missed.toString());
        out.add("\"cases\": " + cases).add("\"made\": " + files).add("\"texts\": " + texts).add("\"answers\": " + net).add("\"versions\": " + versions());
    }

    @Test
    public void write() throws Exception{
        VectorsUiScreens.record("mods-browser", ObjectMap.of((Object[])TEXTS), VectorsModBrowser::cases);
    }
}
