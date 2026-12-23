// Rodustry: original file (GPL-3.0).
// The saves lane's vectors for mindustry.editor.data and FileChooser: upstream's MapAssetsDialog, driven step by step in a
// scene, with an interface, a file chooser, a clipboard and sounds that only tell what they're asked. Written to
// RODUSTRY_OUT/vectors/save-editor.json for tests/core/editor/data/MapAssetsDialog.spec.luau. VectorsArcDialogs plays the
// cases, VectorsUiScreens writes the tree, and VectorsUiStyles makes the fonts and the atlas:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java \
//     tools/extract/VectorsArcDialogs.java tools/extract/VectorsSavesEditor.java
//
// A step is VectorsArcDialogs', but its tree is [i, children...], where elements[i] is the element without its children.
// The steps of these cases' own have what they work on in their name (ops() says what each does). files are the files the
// cases start with, in hex, and bundle the texts.
package rodustry;

import arc.*;
import arc.assets.*;
import arc.audio.*;
import arc.files.*;
import arc.func.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.graphics.g2d.TextureAtlas.*;
import arc.mock.*;
import arc.scene.*;
import arc.scene.event.*;
import arc.scene.style.*;
import arc.scene.ui.*;
import arc.scene.ui.layout.*;
import arc.struct.*;
import arc.util.*;
import arc.util.serialization.*;
import mindustry.*;
import mindustry.audio.*;
import mindustry.core.*;
import mindustry.ctype.*;
import mindustry.editor.*;
import mindustry.editor.data.*;
import mindustry.gen.*;
import mindustry.mod.*;
import mindustry.mod.data.*;
import mindustry.type.*;
import mindustry.ui.*;
import mindustry.ui.FileChooser.*;
import mindustry.ui.dialogs.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.lang.reflect.*;
import java.nio.charset.*;
import java.util.*;
import java.util.zip.*;

import static rodustry.VectorsArcDialogs.*;
import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;

public class VectorsSavesEditor{
    static final TreeMap<String, byte[]> files = new TreeMap<>();
    static final TreeMap<String, String> bundle = new TreeMap<>();
    static final LinkedHashMap<String, Integer> elements = new LinkedHashMap<>();
    static Fi dir;
    /** Where the game's own file chooser looks. It shows the path, so the folder has a fixed one. */
    static final String PICK = "/tmp/rodustry-pick";
    static final String[] PICKED = {"deep/x.png", "One.PNG", "note.txt", "two.jpg", "z.json"};

    static String clipboard;
    static FileChooserParams asked;
    static Runnable confirm;
    static Cons<String> input;
    static final Seq<Runnable> loading = new Seq<>();
    static final ObjectMap<String, AudioSource> audio = new ObjectMap<>();

    /** Without the folder's place, nor the names patches make for themselves, which aren't the same twice. */
    static void tell(String what){
        told.append(what.replaceAll("patch-[0-9a-f-]{36}", "patch-?").replace(dir.absolutePath(), "").replace('\n', '/')).append(' ');
    }

    @SuppressWarnings("unchecked")
    static <T> T bare(Class<T> type) throws Exception{
        Field f = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        f.setAccessible(true);
        return (T)((sun.misc.Unsafe)f.get(null)).allocateInstance(type);
    }

    static class FakeUI extends UI{
        @Override public void loadAnd(Runnable call){ tell("load"); call.run(); }
        @Override public void showConfirm(String text, Runnable confirmed){ tell("confirm " + text); confirm = confirmed; }
        @Override public void showInfo(String info){ tell("info " + info); }
        @Override public void showInfoFade(String info){ tell("fade " + info); }
        @Override public void showErrorMessage(String text){ tell("error " + text); }
        @Override public void showException(Throwable t){ tell("exception " + Strings.getSimpleMessage(t)); }
        @Override public void showException(String text, Throwable t){ tell("exception " + text + " " + Strings.getSimpleMessage(t)); }
        @Override public void showTextInput(String title, String text, int length, String def, Cons<String> confirmed){ tell("input " + title + " " + text + " " + length + " " + def); input = confirmed; }
    }

    static class FakeEditor extends MapEditorDialog{
        @Override public void rebuildBlockSelection(){ tell("blocks"); }
    }

    static class FakeControl extends SoundControl{
        @Override public void keepSilent(){ tell("silent"); }
    }

    /** What the game asks of a sound or a tune. */
    static class Beep extends Sound{
        final String name;
        boolean valid, lazy;
        int playing;
        Beep(String name, boolean valid, boolean lazy){ this.name = name; this.valid = valid; this.lazy = lazy; }
        @Override public boolean valid(){ return valid; }
        @Override public boolean isLazy(){ return lazy; }
        @Override public int countPlaying(){ return playing; }
        @Override public float getLength(){ return 75.5f; }
        @Override public int play(AudioBus bus){ tell("play " + name + " " + (bus == Vars.control.sound.uiBus)); playing ++; return 1; }
        @Override public void stop(){ tell("stop " + name); playing = 0; }
        @Override public void checkLazyLoad(Runnable complete){
            tell("lazy " + name);
            loading.add(() -> { lazy = false; valid = true; complete.run(); });
        }
    }

    static class Tune extends Music{
        final String name;
        boolean valid;
        float at;
        int playing;
        Tune(String name, boolean valid){ this.name = name; this.valid = valid; }
        @Override public boolean valid(){ return valid; }
        @Override public int countPlaying(){ return playing; }
        @Override public boolean isPlaying(){ return playing > 0; }
        @Override public float getLength(){ return 130.25f; }
        @Override public float getPosition(){ return at; }
        @Override public void setPosition(float position){ tell("seek " + name + " " + bits(position)); at = position; }
        @Override public void play(){ tell("play " + name); playing = 1; }
        @Override public void stop(){ tell("stop " + name); playing = 0; }
    }

    /** The game's data assets, with what draws only told: its images aren't packed, nor its content's sprites made. */
    static class Data extends DataManager{
        @Override public void regenerateContentSprites(boolean forcePack){ tell("sprites " + forcePack); }
        @Override public void reloadImages(Seq<ImageAsset> images){ tell("images " + (images == getImages())); }
    }

    /** An image whose name has "lost" isn't there, and the data assets' have no splits, as packed ones have none. */
    static class Places extends Atlas{
        final ObjectMap<String, AtlasRegion> first = new ObjectMap<>();
        @Override void make(String name){
            if(name.contains("lost") || seen.contains(name) || getRegionMap().containsKey(name)) return;
            super.make(name);
            AtlasRegion region = getRegionMap().get(name);
            if(region == null) return;
            if(name.startsWith("dp-") || name.equals("alpha-bg")) region.splits = null;
            if(first != null) first.put(name, region);
        }
        /** As it was before a case changed it. */
        void restore(){
            getDrawables().clear();
            for(var entry : first){
                entry.value.name = entry.key;
                getRegionMap().put(entry.key, entry.value);
            }
        }
        String regions(){
            return made.toString().replaceAll("(\"(?:dp-|alpha-bg\")[^\\n]*, )\\[[^\\]]*\\]\\]", "$1null]");
        }
    }

    // Steps -----------------------------------------------------------------------------------------------------------

    /** What the cases ask for that isn't there: all of it, to be told at once. */
    static final Seq<String> mistakes = new Seq<>();

    static Dialog top(){
        Seq<Element> all = Core.scene.root.getChildren();
        for(int i = all.size - 1; i >= 0; i--) if(all.get(i) instanceof Dialog d) return d;
        return null;
    }

    static void each(Element e, Cons<Element> cons){
        cons.get(e);
        if(e instanceof Group g) for(Element child : g.getChildren()) each(child, cons);
    }

    /** The k-th of the elements in the dialog on top that are such, "what#k", from 0. */
    static <T> T find(String what, Func2<Element, String, Boolean> is){
        int k = 0;
        int at = what.lastIndexOf('#');
        if(at >= 0){
            k = Integer.parseInt(what.substring(at + 1));
            what = what.substring(0, at);
        }
        String want = what;
        Seq<Element> found = new Seq<>();
        each(top(), e -> { if(is.get(e, want)) found.add(e); });
        if(k >= found.size){
            StringJoiner texts = new StringJoiner(", ");
            each(top(), e -> { if(e instanceof Label l) texts.add(l.getText()); });
            throw new IllegalStateException("only " + found.size + " of " + what + " in " + texts);
        }
        return (T)found.get(k);
    }

    /** Whether it's a button with this icon, Icon.x, or with a text that has this. */
    static boolean isButton(Element button, String what){
        if(!(button instanceof Button)) return false;
        boolean[] has = {false};
        each(button, e -> {
            if(e instanceof Label l && !what.startsWith("Icon.") && l.getText().toString().contains(what)) has[0] = true;
            try{
                if(e instanceof Image i && what.startsWith("Icon.") && i.getDrawable() == Icon.class.getField(what.substring(5)).get(null)) has[0] = true;
            }catch(ReflectiveOperationException x){
                throw new RuntimeException(x);
            }
        });
        return has[0];
    }

    static String hex(byte[] bytes){
        StringBuilder out = new StringBuilder();
        for(byte b : bytes) out.append(String.format("%02x", b));
        return out.toString();
    }

    static byte[] sha(byte[] bytes){
        try{
            return java.security.MessageDigest.getInstance("SHA-256").digest(bytes);
        }catch(java.security.NoSuchAlgorithmException e){
            throw new RuntimeException(e);
        }
    }

    /** A zip's bytes, with every entry's time the earliest there is. */
    static byte[] timeless(byte[] zip){
        for(int i = 0; i + 4 <= zip.length; i++){
            if(zip[i] != 'P' || zip[i + 1] != 'K') continue;
            int at = zip[i + 2] == 3 && zip[i + 3] == 4 ? i + 10 : zip[i + 2] == 1 && zip[i + 3] == 2 ? i + 12 : -1;
            if(at < 0) continue;
            zip[at] = zip[at + 1] = zip[at + 3] = 0;
            zip[at + 2] = 0x21;
        }
        return zip;
    }

    static final ObjectMap<String, Cons<String>> ops = new ObjectMap<>();
    static{
        // until a dialog has come or gone
        ops.put("settle", v -> { for(int i = 0; i < 5; i++) Core.scene.act(0.5f); });
        // a button's icon changes as it draws
        ops.put("frame", v -> { Core.scene.act(0.1f); Core.scene.draw(); });
        ops.put("press", v -> VectorsSavesEditor.<Element>find(v, VectorsSavesEditor::isButton).fireClick());
        // a click on the k-th image that a click means something to, but for buttons'
        ops.put("picture", v -> VectorsSavesEditor.<Element>find(v, (e, n) -> e instanceof BorderImage).fireClick());
        ops.put("typed", v -> {
            Core.scene.setKeyboardFocus(find("#0", (e, n) -> e instanceof TextField));
            for(char c : v.toCharArray()) Core.scene.keyTyped(c);
        });
        ops.put("erase", v -> {
            Core.scene.setKeyboardFocus(find("#0", (e, n) -> e instanceof TextField));
            for(int i = 0; i < Integer.parseInt(v); i++) Core.scene.keyTyped('\b');
        });
        ops.put("slide", v -> VectorsSavesEditor.<Slider>find("#0", (e, n) -> e instanceof Slider).setValue(Float.parseFloat(v)));
        ops.put("clip", v -> clipboard = v.equals("null") ? null : v.replace('/', '\n'));
        ops.put("choose", v -> {
            FileChooserParams params = asked;
            params.handleChooseResult(v.isEmpty() ? new Fi[0] : Seq.with(v.split(",")).map(dir::child).toArray(Fi.class));
        });
        ops.put("yes", v -> confirm.run());
        ops.put("input", v -> input.get(v));
        ops.put("loaded", v -> { while(loading.any()) loading.remove(0).run(); });
        ops.put("playing", v -> {
            if(audio.get(v) instanceof Beep b) b.playing = 0;
            if(audio.get(v) instanceof Tune t) t.playing = 0;
        });
        ops.put("at", v -> ((Tune)audio.get("song")).at = Float.parseFloat(v));
        ops.put("broken", v -> {
            if(audio.get(v) instanceof Beep b) b.valid = false;
            if(audio.get(v) instanceof Tune t) t.valid = false;
        });
        ops.put("mobile", v -> Vars.mobile = v.equals("true"));
        ops.put("android", v -> OS.isAndroid = v.equals("true"));
        ops.put("ios", v -> Vars.ios = v.equals("true"));
        ops.put("read", v -> tell(dir.child(v).readString()));
        ops.put("hash", v -> {
            byte[] bytes = timeless(dir.child(v).readBytes());
            tell(bytes.length + " " + hex(sha(bytes)));
        });
        ops.put("data", v -> {
            for(DataAssetType type : DataAssetType.all)
                for(DataAsset a : Vars.state.data.<DataAsset>getAssets(type)){
                    tell(type + ":" + a.name + ":" + a.path + ":" + hex(sha(a.isAlwaysEmbedded() ? a.getData() : a.getCacheFile() == null ? new byte[0] : a.getCacheFile().readBytes())).substring(0, 8));
                    if(a instanceof PatchAsset p) tell("" + p.warnings.size);
                    if(a instanceof ContentAsset c) tell(c.warnings.size + " " + c.errored + " " + c.type);
                }
        });
        // how many listeners the elements have, and the tooltips' texts
        ops.put("tips", v -> {
            int[] at = {0, 0};
            each(top(), e -> {
                at[0] += e.getListeners().size;
                for(arc.scene.event.EventListener l : e.getListeners())
                    if(l instanceof Tooltip tip) each(tip.container, x -> { if(x instanceof Label text) tell(at[1] + ":" + text.getText()); });
                at[1] ++;
            });
            tell("" + at[0]);
        });
        ops.put("uiicon", v -> {
            Seq<ContentAsset> all = Vars.state.data.getContent();
            String[] at = v.split(",");
            UnlockableContent u = (UnlockableContent)all.find(a -> a.name.equals(at[0])).content;
            u.uiIcon = Core.atlas.find(at[1]);
            u.fullIcon = Core.atlas.find(at[2]);
        });
        // how many items the empty module has room for, and how many there are
        ops.put("arrays", v -> tell(mindustry.world.modules.ItemModule.empty.length() + " " + Vars.content.items().size));
        // a tune that something else plays
        ops.put("starts", v -> ((Tune)audio.get(v)).playing = 1);
        ops.put("has", v -> tell(v + " " + (Vars.content.getByName(ContentType.valueOf(v.split(",")[0]), v.split(",")[1]) != null)));
        ops.put("drawable", v -> Core.atlas.drawable(v));
        ops.put("region", v -> tell(v + " " + Core.atlas.getRegionMap().containsKey(v) + " " + Core.atlas.getDrawables().containsKey(v)));
        // FileChooser by itself: extensions, a title, a name, and what's done with it
        ops.put("ask", v -> {
            String[] at = v.split("\\|", -1);
            FileChooserParams p = at[0].equals("open") ? FileChooser.open(at[1].isEmpty() ? new String[0] : at[1].split(",")) : FileChooser.save(at[1].isEmpty() ? new String[0] : at[1].split(","));
            if(!at[2].isEmpty()) p.title(at[2]);
            if(!at[3].isEmpty()) p.name(at[3]);
            try{
                if(at[4].equals("one")) p.submit(f -> tell("one " + f.name()));
                else p.submitMulti(all -> { for(Fi f : all) tell("many " + f.name()); });
            }catch(IllegalArgumentException e){
                tell(e.toString());
            }
        });
        ops.put("fallback", v -> {
            String[] at = v.split("\\|"), extensions = at[2].split(",");
            FileChooserDialog.setLastDirectory(new Fi(PICK));
            FileChooserParams params = at[0].equals("save") ? FileChooser.save(extensions) : FileChooser.open(extensions);
            params.title(at[1]);
            if(at[0].equals("many")) params.multipleHandler = all -> { for(Fi f : all) tell("many " + f.path()); };
            else params.handler = f -> tell("one " + f.path());
            FileChooser.showFallbackFileChooser(params);
        });
        ops.put("file", v -> nth(TextButton.class, Integer.parseInt(v)).fireClick());
        ops.put("export", v -> {
            String[] at = v.split("\\|", -1);
            FileChooser.export(at[0], at[1], f -> {
                if(at[2].isEmpty()) throw new IOException("no");
                f.writeString(at[2]);
            });
        });
    }



    static Play play(Runnable build, String... steps){
        Play c = new Play();
        c.build = () -> {
            try{
                clipboard = null;
                asked = null;
                confirm = null;
                input = null;
                loading.clear();
                audio.clear();
                ((Places)Core.atlas).restore();
                Core.assets = new AssetManager();
                Core.bundle = I18NBundle.createEmptyBundle();
                Core.bundle.setProperties(new ObjectMap<>());
                bundle.forEach((k, v) -> Core.bundle.getProperties().put(k, v));
                Vars.state.data = new Data();
                build.run();
                dialogs = new Dialog[]{new MapAssetsDialog()};
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        };
        c.steps = new Object[steps.length * 2];
        for(int i = 0; i < steps.length; i++){
            String step = steps[i], name = step.contains(" ") ? step.substring(0, step.indexOf(' ')) : step, rest = step.substring(Math.min(step.length(), name.length() + 1));
            if(ops.containsKey(name)){
                c.ops.put(step, v -> {
                    try{
                        ops.get(name).get(rest);
                    }catch(IllegalStateException e){
                        mistakes.add(step + ": " + e.getMessage());
                    }
                });
                c.steps[i * 2] = step;
                c.steps[i * 2 + 1] = 0;
            }else{
                c.steps[i * 2] = name;
                c.steps[i * 2 + 1] = rest.isEmpty() ? 0f : Float.parseFloat(rest);
            }
        }
        return c;
    }

    // Cases -----------------------------------------------------------------------------------------------------------

    static <T extends DataAsset> T made(T asset, String path, String file){
        asset.setPath(path);
        if(file == null) asset.setHash(new byte[32]);
        else asset.updateData(files.get(file));
        return asset;
    }

    static ContentAsset content(String name, ContentType type, String data){
        return new ContentAsset(name + ".json", type, data);
    }

    static void sound(String name, AudioSource source){
        audio.put(name, source);
        if(source instanceof Sound s) Core.assets.addAsset("dp-" + name, Sound.class, s);
        if(source instanceof Music m) Core.assets.addAsset("dp-" + name, Music.class, m);
    }

    static final String FIRST = "name: Abc\nitem.copper.hardness: 9\nitem: {lead: {flammability: 2, hardness: 4}}\n\tblock: {}";

    static LinkedHashMap<String, Play> cases(){
        LinkedHashMap<String, Play> all = new LinkedHashMap<>();
        all.put("patches", play(() -> Vars.state.data.load(Seq.with(new PatchAsset(FIRST), new PatchAsset("item.lead.hardness: 3"), new PatchAsset("name: bad\nitem.copper.nope: 1\nitem.nothing.x:\t2"))),
            "show 0", "settle", "draw", "tips", "data",
            "press Icon.warning", "settle", "draw", "press back", "settle",
            "press Abc", "settle", "draw", "press back", "settle", "press <unnamed>", "settle", "press back", "settle",
            "press Icon.copy#1",
            "press Icon.refresh#1", "settle", "draw", "clip null", "act 0.1", "press load.clipboard", "clip name: new/item.copper.hardness: 5", "act 0.1", "press load.clipboard", "data", "settle",
            "press Icon.refresh#0", "press import.file", "act 0.1", "choose", "choose patch.json", "data", "settle",
            "press Icon.refresh#0", "clip {{{", "press load.clipboard", "data", "settle",
            "press add", "settle", "clip item.sand.hardness: 1", "press load.clipboard", "data", "settle",
            "press add", "press import.file", "choose bad.json", "settle", "data",
            "typed NEW", "act 0.1", "draw", "typed z", "act 0.1", "draw", "erase 4", "act 0.1",
            "press Icon.trash", "data", "yes", "data", "act 0.1", "mobile true", "press Icon.trash", "yes", "act 0.1", "mobile false",
            "press Icon.trash", "yes", "press Icon.trash", "yes", "act 0.1", "draw", "data", "hide 0", "settle"));

        all.put("content", play(() -> Vars.state.data.load(Seq.with(content("tin", ContentType.item, "{hardness: 3,\tcolor: \"ff0000\"}"), content("zinc", ContentType.item, "{hardness: 4, nope: 1}"), content("slab", ContentType.block, "{type: \"Wall\", health: 50, size: 2}"), content("worse", ContentType.block, "{type: \"Nothing\"}"), content("goo", ContentType.liquid, "{}"))),
            "show 0", "settle", "press Icon.box", "act 0.1", "draw", "tips", "data",
            "press Icon.warning", "settle", "draw", "press back", "settle", "press Icon.warning#1", "settle", "draw", "press back", "settle",
            "uiicon tin,abc,cab", "uiicon zinc,lost,cab", "uiicon slab,lost,lost", "press Icon.box", "act 0.1", "draw", "uiicon zinc,lost,cab", "typed i", "erase 1", "act 0.1", "draw",
            "press tin", "settle", "draw", "press back", "settle",
            "press Icon.refresh", "settle", "clip null", "act 0.1", "press load.clipboard", "clip {hardness: 7}", "act 0.1", "press load.clipboard", "data", "settle",
            "press Icon.refresh", "press import.file", "choose item.json", "data", "settle",
            "press Icon.export", "settle", "draw", "press copy.clipboard", "settle", "press Icon.export", "press export.file", "choose out.json", "read out.json", "clip null", "settle", "press Icon.export", "act 0.1", "press copy.clipboard", "press back", "settle",
            "press add", "settle", "draw", "tips", "press asset.content.import.file", "typed a b", "act 0.1", "typed [", "act 0.1", "draw", "erase 1", "typed /", "act 0.1", "draw", "erase 1", "act 0.1", "press Icon.units", "act 0.1", "draw", "erase 2", "typed copper", "act 0.1", "draw", "press asset.content.import.clipboard", "typed x", "act 0.1", "press Icon.box", "clip null", "act 0.1", "press asset.content.import.clipboard", "clip {hardness: 2}", "act 0.1", "clip null", "press asset.content.import.clipboard", "clip {hardness: 2}", "press asset.content.import.clipboard", "data", "settle",
            "press add", "settle", "typed fresh", "act 0.1", "press Icon.power", "press asset.content.import.file", "choose item.json", "data", "settle", "press add", "settle", "press cancel", "settle",
            "typed zI", "act 0.1", "draw", "erase 2", "act 0.1", "has item,dp-tin", "has block,dp-slab", "has liquid,dp-goo", "press Icon.trash", "yes", "has item,dp-tin", "has block,dp-slab", "has liquid,dp-goo", "data", "act 0.1", "typed zzz", "act 0.1", "draw", "mobile true", "erase 3", "act 0.1", "mobile false", "press add", "settle", "typed more", "act 0.1", "press asset.content.import.file", "choose item.json", "settle", "has item,dp-more", "arrays", "hide 0", "arrays", "show 0", "settle", "press Icon.box", "act 0.1", "press Icon.trash", "yes", "has item,dp-more", "hide 0", "arrays", "settle"));

        all.put("bundles", play(() -> Vars.state.data.load(Seq.with(made(new BundleAsset(), "bundle_de.properties", "bundle_de.properties"), made(new BundleAsset(), "bundle_lost.properties", null))),
            "show 0", "settle", "press Icon.fileText", "act 0.1", "draw", "tips", "data", "press Icon.warning",
            "press bundle_de", "settle", "draw", "press back", "settle", "press bundle_lost", "press Icon.export#1",
            "press Icon.refresh", "settle", "draw", "press load.clipboard", "clip a = é/b = c", "act 0.1", "press load.clipboard", "data", "settle",
            "press Icon.refresh#1", "press import.file", "choose bundle_fr.properties", "data", "settle",
            "press Icon.export", "settle", "draw", "press copy.clipboard", "settle", "press Icon.export", "press export.file", "choose out.properties", "read out.properties", "settle",
            "press add", "choose bundle_de.properties,bundle_bad.properties,bundle_fr.properties", "data", "act 0.1", "draw",
            "typed _D", "act 0.1", "typed x", "act 0.1", "draw", "erase 3", "act 0.1", "mobile true", "press Icon.trash", "yes", "act 0.1", "press add", "choose bundle_de.properties", "act 0.1", "mobile false", "data", "press Icon.trash", "yes", "press Icon.trash", "yes", "act 0.1", "draw"));

        all.put("images", play(() -> Vars.state.data.load(Seq.with(made(new ImageAsset(), "a/One.png", "one.png"), made(new ImageAsset(), "blocks/environment/lost.png", "two.png"), made(new ImageAsset(), "lost-two.png", null), made(new ImageAsset(), "generated/x/three.png", "two.png"), made(new ImageAsset(), "four.png", "two.png"), made(new ImageAsset(), "five.png", "two.png"))),
            "show 0", "settle", "press Icon.image", "act 0.1", "draw", "tips", "data",
            "press Icon.info", "settle", "draw", "press back", "settle", "press Icon.info#3", "settle", "draw", "press back", "settle", "picture #4", "settle", "press back", "settle",
            "width 1700", "press Icon.image", "act 0.1", "draw", "width 1000", "press Icon.image", "act 0.1", "draw", "width 300", "press Icon.image", "act 0.1", "draw", "width 800",
            "press Icon.pencil", "input b/four", "input ../x", "input c/six.png", "act 0.1", "draw", "data", "press Icon.pencil#0", "input a/ONE.png", "input one", "press Icon.pencil#2", "input three", "act 0.1", "draw", "data", "region dp-One", "region dp-six", "region dp-three",
            "press Icon.export", "choose out.png", "hash out.png", "press Icon.export#4", "choose out.png",
            "typed ENV", "act 0.1", "draw", "erase 3", "drawable dp-one", "region dp-one", "press Icon.trash", "yes", "region dp-one", "act 0.1", "draw", "data",
            "press add", "choose one.png,big.png,edge.png,broken.png,bent.png,new.png", "act 0.1", "data", "draw",
            "press edit", "settle", "draw", "press asset.image.importzip", "choose images.zip", "settle", "draw", "data", "press ok", "settle",
            "press edit", "press asset.image.importzip", "choose none.zip", "settle", "draw", "press ok", "settle", "press edit", "press asset.image.importzip", "choose broken.png", "settle",
            "android true", "press edit", "press asset.image.importzip", "choose few.zip", "android false", "hash tmp/few.zip", "settle", "draw", "press ok", "settle", "data",
            "press edit", "press asset.image.exportzip", "choose out.zip", "hash out.zip", "settle",
            "press edit", "settle", "press asset.clearall", "settle", "yes", "act 0.1", "draw", "data"));

        // what the game made goes as others come, and an image that is only for the environment has no region
        all.put("generated", play(() -> Vars.state.data.load(Seq.with(made(new ImageAsset(), "blocks/environment/lost.png", "two.png"), made(new ImageAsset(), "generated/x/three.png", "two.png"), made(new ImageAsset(), "generated/x/ten.png", "two.png"))),
            "show 0", "settle", "press Icon.image", "act 0.1", "draw", "data", "press Icon.info", "settle", "draw", "press back", "settle",
            "press edit", "press asset.image.importzip", "choose images.zip", "settle", "draw", "data", "press ok", "settle"));

        all.put("zipped", play(() -> Vars.state.data.load(Seq.with(made(new ImageAsset(), "generated/x/three.png", "two.png"))),
            "show 0", "settle", "press Icon.menu", "press asset.importzip", "choose bent.zip", "settle", "draw", "data", "press ok", "settle"));

        all.put("sounds", play(() -> {
                Vars.state.data.load(Seq.with(made(new SoundAsset(), "Beep one.ogg", "beep.ogg"), made(new SoundAsset(), "late.mp3", "beep.ogg"), made(new SoundAsset(), "gone.ogg", null), made(new SoundAsset(), "mute.ogg", "beep.ogg"), made(new SoundAsset(), "none.ogg", "beep.ogg")));
                sound("Beep one", new Beep("Beep one", true, false));
                sound("late", new Beep("late", false, true));
                sound("gone", new Beep("gone", true, false));
                sound("mute", new Beep("mute", false, false));
            },
            "show 0", "settle", "press Icon.volumeUp", "frame", "tips", "data", "press Icon.warning", "press Icon.warning#1", "press Icon.warning#2",
            "press Icon.play", "frame", "press Icon.play", "frame", "frame", "press Icon.pause", "frame", "frame", "loaded", "frame", "press Icon.play#1", "frame", "broken late", "frame", "frame", "press Icon.warning#0", "draw", "playing late", "frame",
            "press Icon.export", "choose out.ogg", "hash out.ogg", "press Icon.export#2",
            "typed BEEP", "frame", "typed z", "frame", "erase 5", "frame", "mobile true", "press Icon.trash", "yes", "frame", "mobile false", "data",
            "press add", "choose other.ogg,beep.ogg,late.ogg,more.ogg", "data", "frame", "press add", "choose LATE.MP3", "press add", "choose more.ogg,note.txt", "data", "frame", "press Icon.play", "frame", "hide 0", "settle"));

        all.put("music", play(() -> {
                Vars.state.data.load(Seq.with(made(new MusicAsset(), "song.ogg", "beep.ogg"), made(new MusicAsset(), "tune.mp3", "beep.ogg"), made(new MusicAsset(), "mute.mp3", "beep.ogg"), made(new MusicAsset(), "gone.mp3", null)));
                sound("song", new Tune("song", true));
                sound("tune", new Tune("tune", true));
                sound("mute", new Tune("mute", false));
                sound("used", new Beep("used", true, false));
            },
            "show 0", "settle", "press Icon.music", "frame", "tips", "data",
            "press Icon.play", "frame", "at 61.5", "frame", "slide 30", "frame", "frame", "slide 200", "press Icon.play", "frame", "slide 5", "press Icon.pause", "frame", "frame", "press Icon.play", "playing song", "frame", "broken song", "press Icon.play", "frame",
            "mobile true", "press Icon.music", "frame", "mobile false", "press Icon.trash#3", "yes", "frame", "data", "press add", "choose used.ogg", "press add", "choose more.ogg", "frame", "data", "press Icon.play", "frame", "press add", "choose note.txt", "frame", "press add", "choose other.ogg", "frame", "starts song", "frame", "frame", "playing song", "press Icon.fileCode", "frame"));

        all.put("menu", play(() -> {
                PatchAsset patch = new PatchAsset("item.lead.hardness: 3");
                patch.setPath("one.json");
                Vars.state.data.load(Seq.with(patch, made(new SoundAsset(), "beep.ogg", "beep.ogg"), made(new ImageAsset(), "a/one.png", "one.png"), made(new ImageAsset(), "lost.png", null)));
            },
            "show 0", "settle", "press asset.guide", "press Icon.menu", "settle", "draw", "press asset.importzip", "choose assets.zip", "settle", "draw", "data", "press ok", "settle", "draw",
            "press Icon.music", "act 0.1", "draw", "press Icon.box", "act 0.1", "press Icon.menu", "press asset.importzip", "choose assets.zip", "settle", "draw", "data", "press ok", "settle",
            "press Icon.menu", "press asset.importzip", "choose none.zip", "settle", "draw", "press ok", "settle", "press Icon.menu", "press asset.importzip", "choose note.txt", "settle",
            "press Icon.menu", "press asset.exportzip", "choose out.zip", "hash out.zip", "settle",
            "press Icon.menu", "press asset.clearall", "settle", "yes", "data", "act 0.1", "android true", "press Icon.menu", "press asset.importzip", "choose few.zip", "android false", "hash tmp/few.zip", "settle", "data", "press ok", "settle", "press Icon.menu", "settle", "press back", "settle", "typed a", "hide 0", "settle", "show 0", "act 0.1"));

        all.put("chooser", play(() -> Vars.state.data.load(Seq.with(made(new BundleAsset(), "same.properties", "bundle_de.properties"), made(new BundleAsset(), "same.properties", "bundle_fr.properties"))),
            "ask open|png,jpg||| one".replace("| one", "|one"), "choose", "choose a,b", "ask open|png|A title|a:b|many", "choose", "choose a,b", "ask save|zip|@name|it.zip|one", "choose a", "ask save|zip|||many", "ask open||||one", "ask save||||one",
            "export abc|json|text", "choose abc.json", "read abc.json", "export abc.json|json|more", "choose abc.json", "read abc.json", "export abc|json|", "choose abc.json",
            "ios true", "export abc|txt|text", "read local/abc.txt", "export abc|txt|", "ios false",
            "show 0", "press Icon.menu", "press asset.exportzip", "choose out.zip", "hash out.zip", "hide 0", "act 0.6", "act 0.1",
            // the game's own dialog, where a host has no chooser
            "fallback open|A title|png,jpg", "settle", "draw 0", "file 2", "act 0.1", "press @load", "settle", "fallback open|A title|png", "settle", "file 1", "act 0.1", "act 0.1", "file 1", "act 0.1", "press @load", "settle",
            "fallback save|Other|json,zip", "settle", "draw 0", "erase 9", "typed ab.c.png", "act 0.1", "press save", "settle", "fallback many|A title|txt", "settle", "file 2", "act 0.1", "press @load", "settle"));
        return all;
    }

    // Files -----------------------------------------------------------------------------------------------------------

    static byte[] utf8(String text){
        return text.getBytes(StandardCharsets.UTF_8);
    }

    static byte[] png(int width, int height) throws IOException{
        Pixmap pix = new Pixmap(width, height);
        for(int i = 0; i < Math.min(width * height, 40); i++)
            if(i % 3 != 0) pix.set(i % width, i / width, 0x10203000 * (i + 1) | 0xff);
        byte[] bytes = PixmapIO.writePngBytes(pix);
        pix.dispose();
        return bytes;
    }

    static byte[] zip(Object... entries) throws IOException{
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        try(ZipOutputStream zos = new ZipOutputStream(out)){
            for(int i = 0; i < entries.length; i += 2){
                zos.putNextEntry(new ZipEntry((String)entries[i]));
                zos.write((byte[])entries[i + 1]);
                zos.closeEntry();
            }
        }
        return timeless(out.toByteArray());
    }

    static void files() throws IOException{
        byte[] note = utf8("a note"), one = png(4, 4), two = png(9, 5), beep = {1, 2, 3, 4, -5}, broken = {1, 2, 3};
        files.put("patch.json", utf8("{\"name\": \"from a file\", \"item.copper.hardness\": 6}"));
        files.put("bad.json", utf8("{\"name\": \"half"));
        files.put("item.json", utf8("{\"hardness\": 8}"));
        files.put("bundle_de.properties", utf8("a = b\n# a comment\nc = d\te\n"));
        files.put("bundle_fr.properties", utf8("a = \u00e9\nb = c\nd = e"));
        files.put("bundle_bad.properties", utf8("a = \\u00zz"));
        files.put("one.png", one);
        files.put("two.png", two);
        files.put("new.png", png(3, 8));
        files.put("big.png", png(2001, 1));
        files.put("edge.png", png(2000, 1));
        files.put("broken.png", broken);
        byte[] bent = one.clone();
        bent[45] ^= 0x7f;
        files.put("bent.png", bent);
        files.put("note.txt", note);
        for(String name : new String[]{"beep.ogg", "other.ogg", "late.ogg", "LATE.MP3", "more.ogg", "used.ogg"}) files.put(name, beep);
        files.put("none.zip", zip("note.txt", note, "b/c.txt", note));
        // an entry that can't be inflated, after one that can
        byte[] half = zip("patches/a.json", utf8("{\"item.copper.hardness\": 2}"), "patches/bent.json", utf8("{\"item.lead.hardness\": 2}"), "content/items/bent.json", utf8("{hardness: 3}"), "sounds/late.ogg", beep, "sprites/three.png", one);
        for(int i = 0, k = 0; i + 30 < half.length; i++)
            if(half[i] == 'P' && half[i + 1] == 'K' && half[i + 2] == 3 && k++ > 0 && k < 5) half[i + 30 + half[i + 26]] = 7;
        files.put("bent.zip", half);
        // what is open as the next entry begins, or the zip ends, is closed
        ByteArrayOutputStream open = new ByteArrayOutputStream();
        try(ZipOutputStream zos = new ZipOutputStream(open)){
            for(String name : new String[]{"a.txt", "b/c.txt"}){
                zos.putNextEntry(new ZipEntry(name));
                zos.write(note);
            }
        }
        files.put("open.zip", timeless(open.toByteArray()));
        files.put("few.zip", zip("x/seven.png", one, "patches/late.json", utf8("{\"item.copper.hardness\": 2}")));
        files.put("images.zip", zip("a/one.png", one, "a/seven.png", two, "big.png", files.get("big.png"), "edge.png", files.get("edge.png"), "broken.png", broken, "bent.png", bent, "note.txt", note, "blocks/environment/grass.PNG", one, "three.png", one, "b/seven.png", one));
        files.put("assets.zip", zip("patches/p.json", files.get("patch.json"), "patches/deep/q.HJSON", utf8("name: q\nitem.lead.hardness: 7"), "patches/no.txt", note, "content/items/tin.json", utf8("{hardness: 3}"), "content/blocks/a/slab.hjson", utf8("{type: \"Wall\"}"), "content/stray.json", note,
            "bundles/bundle_fr.properties", files.get("bundle_fr.properties"), "bundles/bundle_bad.properties", files.get("bundle_bad.properties"), "sprites/x/y.png", two, "sprites/b/one.png", one, "sprites/broken.png", broken, "sounds/beep.ogg", beep, "sounds/boop.ogg", beep, "music/song.mp3", beep, "other/x.png", one));
    }

    static void texts(){
        for(String key : ("add asset.audio.invalid asset.broken asset.clearall asset.clearall.confirm asset.content.add asset.content.badname asset.content.errors asset.content.exists asset.content.import.clipboard asset.content.import.file asset.content.type "
            + "asset.delete.confirm asset.exportzip asset.guide asset.image.clearall.confirm asset.image.delete.confirm asset.image.error asset.image.exportzip asset.image.imports asset.image.importzip asset.image.info asset.image.none asset.import.none asset.importzip asset.path.invalid cancel copied copy.clipboard edit edit.menu editor.export editor.import export.file import.file load.clipboard name none.found ok patch.delete.confirm patch.errors "
            + "patch.importerror patch.none patch.path save.rename search asset.image.packfailed asset.image.packfailed.env open save back").split(" ")) bundle.put(key, key);
        for(DataAssetType type : DataAssetType.all) bundle.put("asset." + type.name(), "an " + type.name());
        for(ContentType type : ContentAsset.loadableContent) bundle.put("content." + type.name(), "a " + type.name());
        for(String key : "asset.bundle.exists asset.exists asset.exists.audio asset.image.env asset.image.exists asset.image.filesize asset.image.imported asset.image.name asset.image.path asset.image.region.name asset.imported bundle.lines patch.fields patch.set".split(" ")) bundle.put(key, key + " {0}");
        bundle.put("asset.image.exists", "exists\n{0}");
        bundle.put("asset.image.size", "size {0} {1}");
        bundle.put("asset.image.toolarge", "large {0} {1} {2} {3}");
    }

    // Writing ---------------------------------------------------------------------------------------------------------

    /** An element as [i, children...], or 0 for what was there the step before. One that can have children has "children": [] of its own. */
    static String pack(JsonValue node){
        if(!node.isObject()) return "0";
        StringJoiner own = new StringJoiner(", ", "{", "}"), out = new StringJoiner(",", "[", "]");
        List<String> children = new ArrayList<>();
        for(JsonValue field = node.child; field != null; field = field.next){
            if(field.name.equals("children")){
                own.add("\"children\": []");
                for(JsonValue child = field.child; child != null; child = child.next) children.add(pack(child));
            }else own.add(str(field.name) + ": " + json(field));
        }
        Integer at = elements.computeIfAbsent(own.toString(), k -> elements.size());
        out.add("" + at);
        children.forEach(out::add);
        return out.toString();
    }

    static String json(JsonValue value){
        if(value.isNull()) return "null";
        if(value.isBoolean()) return "" + value.asBoolean();
        if(value.isArray()){
            StringJoiner all = new StringJoiner(", ", "[", "]");
            for(JsonValue x = value.child; x != null; x = x.next) all.add(json(x));
            return all.toString();
        }
        if(!value.isObject()) return str(value.asString());
        StringJoiner out = new StringJoiner(", ", "{", "}");
        // a tooltip's tree is one element's
        for(JsonValue field = value.child; field != null; field = field.next) out.add(str(field.name) + ": " + json(field));
        return out.toString();
    }

    static String packed(String played){
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        JsonValue steps = new JsonReader().parse(played);
        for(JsonValue step = steps.child; step != null; step = step.next){
            StringJoiner line = new StringJoiner(", ", "[", "]");
            int i = 0;
            for(JsonValue x = step.child; x != null; x = x.next) line.add(i++ != 2 ? str(x.asString()) : pack(x));
            out.add(line.toString());
        }
        return out.toString();
    }

    /** A font's file with the rest of ASCII too, since a field takes only what its font has. */
    static String letters(String font){
        StringBuilder b = new StringBuilder(font);
        for(char ch = 33; ch < 127; ch++){
            if("abcxMFE".indexOf(ch) < 0) b.append("char id=").append((int)ch).append(" x=").append((int)ch).append(" y=").append(r.nextInt(200)).append(" width=").append(3 + r.nextInt(10)).append(" height=").append(3 + r.nextInt(20))
                .append(" xoffset=").append(r.nextInt(3) - 1).append(" yoffset=").append(r.nextInt(6)).append(" xadvance=").append(4 + r.nextInt(9)).append(" page=0\n");
        }
        return b.toString();
    }

    /** What Inflater says of zlib streams with some of their bits changed: [the stream in hex, its message, or null if it has none and how many bytes come out]. */
    static String inflated(){
        java.util.Random r = new java.util.Random(83);
        StringJoiner rows = new StringJoiner(",\n", "[\n", "\n]\n");
        for(int i = 0; i < 700; i++){
            byte[] data = new byte[1 + r.nextInt(120)];
            int letters = 1 + r.nextInt(30);
            for(int k = 0; k < data.length; k++) data[k] = (byte)('a' + r.nextInt(letters));
            Deflater deflater = new Deflater(i % 5 == 0 ? 0 : 9);
            deflater.setStrategy(i % 3 == 0 ? Deflater.HUFFMAN_ONLY : Deflater.DEFAULT_STRATEGY);
            deflater.setInput(data);
            deflater.finish();
            byte[] stream = new byte[400];
            int length = 0;
            while(!deflater.finished()) length += deflater.deflate(stream, length, stream.length - length);
            stream = Arrays.copyOf(stream, length);
            // most of what can go wrong is said in a stream's first bytes
            for(int k = r.nextInt(4); k > 0; k--) stream[r.nextInt(r.nextBoolean() ? Math.min(20, stream.length) : stream.length)] ^= 1 << r.nextInt(8);
            if(r.nextInt(6) == 0) stream[1] = (byte)(31 - (stream[0] & 0xff) * 256 % 31);
            if(r.nextInt(8) == 0) stream = Arrays.copyOf(stream, r.nextInt(stream.length));
            // anything at all, as a block of codes
            if(i % 4 == 0){
                stream = new byte[60];
                r.nextBytes(stream);
                stream[0] = 0x78;
                stream[1] = (byte)0x9c;
                stream[2] = (byte)(stream[2] & 0xf8 | (i % 8 == 0 ? 2 : 4));
            }
            // another method, or too large a window
            if(i % 64 == 3) stream[0] = (byte)(i % 128 == 3 ? 0x98 : 0x79);
            if(i % 64 == 3 && stream.length > 1) stream[1] = (byte)(31 - (stream[0] & 0xff) * 256 % 31);
            Inflater inflater = new Inflater();
            inflater.setInput(stream);
            String said;
            int size = 0;
            try{
                byte[] out = new byte[1 << 16];
                size = inflater.inflate(out);
                said = inflater.finished() ? "null" : inflater.needsDictionary() ? str("a dictionary") : str("more");
            }catch(DataFormatException e){
                said = str(e.getMessage());
            }
            rows.add("[" + str(hex(stream)) + ", " + said + ", " + size + "]");
        }
        return rows.toString();
    }

    static String write(Fi folder) throws Exception{
        dir = folder;
        files();
        texts();
        r = new java.util.Random(71);
        names.clear();
        Vars.headless = true;
        Core.app = new MockApplication(){
            @Override public void post(Runnable run){ posted.add(run); }
            @Override public String getClipboardText(){ return clipboard; }
            @Override public void setClipboardText(String text){ tell("clipboard " + text); clipboard = text; }
            @Override public boolean openURI(String uri){ tell("open " + uri); return true; }
        };
        Core.graphics = new MockGraphics(){
            @Override public int getWidth(){ return width; }
            @Override public int getHeight(){ return height; }
            @Override public int getBackBufferWidth(){ return width; }
            @Override public int getBackBufferHeight(){ return height; }
        };
        Core.input = new MockInput();
        Core.files = new MockFiles(){
            @Override public Fi local(String path){ return dir.child("local").child(path); }
            @Override public String getExternalStoragePath(){ return PICK + "/deep"; }
        };
        Core.gl = Core.gl20 = new MockGL20();
        Core.batch = new Recorder(){
            @Override protected void draw(Texture texture, float[] v, int offset, int count){
                super.draw(texture, v, offset, count);
                if(count == 24 && v[offset + 2] != v[offset + 14]) told.append(bits(v[offset + 14])).append(' ');
            }
        };
        Core.camera = new Camera();
        Scl.setProduct(1.25f);
        Time.delta = 1.5f;
        Places atlas = new Places();
        Core.atlas = atlas;
        String small = letters(fontFile(23, false)), large = fontFile(30, true);
        Fonts.def = font(small, 0);
        Fonts.outline = font(small, 0);
        Fonts.icon = font(large, 2);
        Fonts.iconLarge = font(large, 2);
        Fonts.tech = font(large, 0);
        Fonts.logic = font(small, 0);
        Fonts.monospace = font(small, 0);
        // as VectorsArcDialogs has them
        for(char ch : "0123456789def".toCharArray()) Fonts.def.getData().setGlyph(ch, Fonts.def.getData().getGlyph('a'));
        // find(name, other) and getRegionMap() don't make one
        for(String name : "nomap dp-One dp-one dp-ONE dp-two dp-three dp-four dp-five dp-six dp-seven dp-big dp-edge dp-new dp-grass dp-y".split(" ")) atlas.has(name);
        Tex.load();
        Icon.load();
        Styles.load();
        for(Class<?> from : new Class<?>[]{Fonts.class, Tex.class, Icon.class, Styles.class})
            for(Field f : from.getFields()) if(!(f.get(null) instanceof ObjectMap)) names.put(f.get(null), from.getSimpleName() + "." + f.getName());
        Sounds.uiBack = new Sound(){
            @Override public int play(){ tell("uiBack"); return -1; }
        };
        Vars.assetCache = new DataAssetCache();
        // a zip's images one after another, or their errors come in the order the threads happen to end in
        Vars.mainExecutor = java.util.concurrent.Executors.newSingleThreadExecutor();
        Vars.tmpDirectory = dir.child("tmp");
        Vars.ui = bare(FakeUI.class);
        Vars.ui.editor = bare(FakeEditor.class);
        Vars.control = bare(Control.class);
        Vars.control.sound = bare(FakeControl.class);
        Vars.control.sound.uiBus = new AudioBus();
        Vars.platform = new Platform(){
            @Override public void showFileChooser(FileChooserParams params){
                tell("chooser " + params.open + " " + params.allowMultiple + " " + params.title + " " + params.fileName + " " + String.join(",", params.extensions));
                asked = params;
            }
            @Override public void shareFile(Fi file){ tell("share " + file.path()); }
        };
        files.forEach((name, bytes) -> dir.child(name).writeBytes(bytes));
        if(new Fi(PICK).exists()) throw new IllegalStateException(PICK + " exists");
        for(String name : PICKED) new Fi(PICK).child(name).writeString("a");

        // without the stack of an exception
        Log.logger = (level, text) -> tell(level + " " + text.split("\n")[0]);
        StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}"), out = new StringJoiner(",\n", "{\n", "\n}\n");
        for(Map.Entry<String, Play> c : cases().entrySet()){
            cases.add(str(c.getKey()) + ": " + packed(VectorsArcDialogs.play(c.getValue())));
            Vars.state.data.unload();
        }
        if(mistakes.any()) throw new IllegalStateException(mistakes.toString("\n"));
        out.add("\"cases\": " + cases);
        out.add("\"elements\": [\n" + String.join(",\n", elements.keySet()) + "\n]");
        StringJoiner hexes = new StringJoiner(",\n", "{\n", "\n}"), texts = new StringJoiner(",\n", "{\n", "\n}");
        files.forEach((name, bytes) -> hexes.add(str(name) + ": " + str(hex(bytes))));
        bundle.forEach((name, text) -> texts.add(str(name) + ": " + str(text)));
        out.add("\"files\": " + hexes).add("\"bundle\": " + texts);
        out.add("\"small\": " + str(small)).add("\"large\": " + str(large)).add("\"regions\": " + atlas.regions());
        return out.toString();
    }

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = java.nio.file.Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        Throwable[] error = {null};
        boolean[] done = {false};
        new arc.backend.headless.HeadlessApplication(new ApplicationCore(){
            @Override public void setup(){
                Application app = Core.app;
                try{
                    Core.settings.setDataDirectory(new Fi(java.nio.file.Files.createTempDirectory("rodustry-editor").toFile()));
                    Vars.headless = true;
                    Vars.net = new mindustry.net.Net(null){
                        @Override public boolean active(){ return online[0]; }
                    };
                    Vars.tree = new FileTree();
                    Vars.init();
                    Vars.world = new World();
                    Vars.content.createBaseContent();
                    Vars.content.init();
                    java.nio.file.Files.write(dir.resolve("save-inflate.json"), inflated().getBytes(StandardCharsets.UTF_8));
                    java.nio.file.Files.write(dir.resolve("save-editor.json"), VectorsSavesEditor.write(new Fi(java.nio.file.Files.createTempDirectory("rodustry-files").toFile())).getBytes(StandardCharsets.UTF_8));
                }catch(Throwable e){
                    error[0] = e;
                }finally{
                    new Fi(PICK).deleteDirectory();
                    Core.app = app;
                }
                done[0] = true;
            }
        }, e -> error[0] = e);
        while(!done[0] && error[0] == null) Thread.sleep(10);
        if(error[0] != null) throw new RuntimeException(error[0]);
    }
}
