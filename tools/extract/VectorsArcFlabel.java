// Rodustry: original file (GPL-3.0).
// The arc lane's vectors for arc.flabel, the labels that type themselves: labels in a scene, and random calls and frames.
// Written to RODUSTRY_OUT/vectors/flabel.json for tests/core/arc/flabel/:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java \
//     tools/extract/VectorsArcDialogs.java tools/extract/VectorsArcMapDialogs.java tools/extract/VectorsArcFlabel.java
//
// The cases are VectorsArcDialogs', whose header has the format. Their texts are "texts", by number, and "starts" has each case's
// labels' first texts. A step "of" says which
// label the next ones are about, and "look" tells everything a label has: its texts, its counters, its glyphs and the
// vertices of its cache. "upper" is String.toUpperCase of every code point which isn't the case of its char: [code point,
// what it is].
package rodustry;

import arc.*;
import arc.flabel.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.math.*;
import arc.scene.ui.*;
import arc.scene.ui.layout.*;
import arc.struct.*;
import mindustry.ui.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.util.*;

import static rodustry.VectorsArcDialogs.*;
import static rodustry.VectorsArcMapDialogs.*;
import static rodustry.VectorsUiStyles.*;

public class VectorsArcFlabel{
    static final String[] TEXTS = {"back", "bac"};
    static final String[] FIELDS = {"textSpeed", "charCooldown", "rawCharIndex", "glyphCharIndex", "glyphCharCompensation", "cachedGlyphCharIndex", "lastLayoutX", "lastLayoutY", "parsed", "paused", "ended", "skipping", "ignoringEvents", "ignoringEffects"};

    static final String[] PIECES = {
        "abc", "a b c", "cab bca abc cab", "M", "0", "z", " ", ",", ".", "!", "\n", "\n\n", "\u00e9", "\\", "\\{wait}", "\\[red]", "[red]", "[#ff000080]", "[]", "[[", "[blue", "{", "}", "{}", "{=}", "{red", "[a{b]c}",
        "{wait}", "{wait=0.1}", "{wait=0.3;2}", "{wait=c}", "{WAIT}", "{speed}", "{speed=2}", "{speed=0.5;1}", "{speed=c}", "{SPEED=3}", "{slower}", "{slow}", "{normal}", "{fast}", "{faster}", "{Fast}",
        "{color=red}", "{/color}", "{clearcolor}", "{endcolor}", "{var=ab}", "{event}", "{event=abc}", "{event=a b;c}", "{EVENT=0}", "{cab}", "{cab=bca}", "{a b=c}", "{reset}", "{skip}", "{skip=3}", "{x$a}", "{x$b}", "{x$c}", "{$}", "{$a}", "{x$A}", "{x$B}",
    };
    static final String[] EFFECTS = {"ease", "jump", "shake", "sick", "wave", "wind", "rainbow", "gradient", "fade", "blink"};
    static final String[] PARAMS = {"", "=", "=1", "=2;0.5", "=-1.5;3;2", "=0.5;0.25;4;0.5", "=red;blue", "=red;00ff0080;0.5;3", "=blue;ff0000;0.25;0.75;0.2", "=c;c;c;c;c", "=2;2;true", "=1;0.2;TRUE", "=;;0.5;0.5", "=red"};

    static FLabel[] labels;
    static int of;

    static Object get(String name){
        return field(FLabel.class, labels[of], name);
    }

    static String text(int pieces){
        StringBuilder b = new StringBuilder();
        for(int i = 0; i < pieces; i++){
            int n = r.nextInt(10);
            if(n < 4){
                b.append(PIECES[r.nextInt(7)]);
            }else if(n < 7){
                b.append(PIECES[r.nextInt(PIECES.length)]);
            }else{
                String effect = EFFECTS[r.nextInt(EFFECTS.length)];
                b.append('{').append(effect).append(PARAMS[r.nextInt(PARAMS.length)]).append('}').append(PIECES[r.nextInt(3)]);
                if(r.nextInt(3) > 0) b.append("{/").append(effect).append('}');
            }
        }
        return b.toString();
    }

    static class Heard implements FListener{
        final int kind;
        Heard(int kind){ this.kind = kind; }
        @Override public void event(String event){ told.append("event ").append(event).append(' '); }
        @Override public void end(){ told.append("end "); }
        @Override public String replaceVariable(String variable){
            told.append("variable ").append(variable).append(' ');
            return kind == 1 ? null : "ab" + variable;
        }
        @Override public void onChar(char ch){ told.append("char ").append((int)ch).append(' '); }
    }

    /** What Math.random() draws from, which nothing but this can seed. */
    static Random system(){
        try{
            Field theUnsafe = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
            theUnsafe.setAccessible(true);
            sun.misc.Unsafe unsafe = (sun.misc.Unsafe)theUnsafe.get(null);
            Field f = Class.forName("java.lang.Math$RandomNumberGeneratorHolder").getDeclaredField("randomNumberGenerator");
            return (Random)unsafe.getObject(unsafe.staticFieldBase(f), unsafe.staticFieldOffset(f));
        }catch(Exception e){
            throw new RuntimeException(e);
        }
    }

    static void look(){
        FLabel label = labels[of];
        told.append(label.getText()).append('|').append(label.getOriginalText()).append('|');
        for(String name : FIELDS){
            Object value = get(name);
            told.append(value instanceof Float f ? bits(f) : value).append(' ');
        }
        told.append(label.hasEnded()).append(' ').append(label.isPaused()).append(' ').append(((Seq<?>)get("activeEffects")).size).append(' ').append(((Seq<?>)field(FLabel.class, label, "tokenEntries")).size)
            .append(' ').append(get("layoutLineBreaks")).append(' ').append(get("glyphRunCapacities")).append(' ').append(get("offsetCache")).append('|');
        for(FGlyph g : (Seq<FGlyph>)get("glyphCache")){
            told.append(g.id).append(' ').append(g.xoffset).append(' ').append(g.yoffset).append(' ').append(g.width).append(' ').append(g.height).append(' ').append(field(FGlyph.class, g, "internalIndex")).append(' ').append(g.color).append(' ').append(g.run != null).append(';');
        }
        FontCache cache = (FontCache)field(Label.class, label, "cache");
        int length = cache.getVertexCount(0);
        float[] vertices = cache.getVertices();
        told.append('|');
        // a corner's place and color, and the one across from it
        for(int i = 0; i < length; i += 12) told.append(bits(vertices[i], vertices[i + 1], vertices[i + 2])).append(i % 24 == 0 ? ' ' : ';');
        told.append(' ');
    }

    /** A step, whose error is told. */
    static void trying(Runnable run){
        try{
            run.run();
        }catch(RuntimeException e){
            told.append("thrown ").append(e.getClass().getSimpleName()).append(' ').append(e.getMessage()).append(' ');
        }
    }

    static String[] started;
    static final ObjectFloatMap<Field> sizes = new ObjectFloatMap<>();

    /** The font as it was before any case scaled it, which leaves its sizes a little off. */
    static void sameFont(){
        try{
            boolean first = sizes.size == 0;
            for(Field f : Font.FontData.class.getDeclaredFields()){
                if(f.getType() != float.class || Modifier.isStatic(f.getModifiers())) continue;
                f.setAccessible(true);
                if(first) sizes.put(f, f.getFloat(Fonts.def.getData()));
                f.setFloat(Fonts.def.getData(), sizes.get(f, 0));
            }
        }catch(Exception e){
            throw new RuntimeException(e);
        }
    }

    static Play newLabels(String[] first){
        Play c = new Play();
        started = first;
        c.build = () -> {
            sameFont();
            Fonts.def.getData().markupEnabled = false;
            Table table = new Table();
            table.setFillParent(true);
            labels = new FLabel[first.length];
            of = 0;
            for(int i = 0; i < first.length; i++){
                labels[i] = new FLabel(first[i]);
                table.add(labels[i]).width(150f).height(70f).row();
            }
            Core.scene.add(table);
        };
        c.ops.put("of", v -> of = (int)v);
        c.ops.put("look", v -> look());
        c.ops.put("frame", v -> trying(() -> Core.scene.act(v)));
        c.ops.put("paint", v -> trying(() -> Core.scene.draw()));
        c.ops.put("text", v -> labels[of].setText(texts.get((int)v)));
        c.ops.put("restart", v -> labels[of].restart(texts.get((int)v)));
        c.ops.put("again", v -> labels[of].restart());
        c.ops.put("parse", v -> trying(() -> labels[of].parseTokens()));
        c.ops.put("skip", v -> {
            if(v == 0) labels[of].skipToTheEnd();
            if(v == 1) labels[of].skipToTheEnd(false);
            if(v == 2) labels[of].skipToTheEnd(true, true);
            if(v == 3) labels[of].skipToTheEnd(false, true);
        });
        c.ops.put("cancel", v -> labels[of].cancelSkipping());
        c.ops.put("pause", v -> { if(v > 0) labels[of].pause(); else labels[of].resume(); });
        c.ops.put("default", v -> {
            labels[of].setDefaultToken(v < 0 ? null : texts.get((int)v));
            told.append(labels[of].getDefaultToken()).append(' ');
        });
        c.ops.put("variable", v -> labels[of].setVariable("$a", v < 0 ? null : texts.get((int)v)));
        c.ops.put("variables", v -> {
            labels[of].setVariables(ObjectMap.of("$b", texts.get((int)v), "$\u00dfa", "a"));
            told.append(labels[of].getVariables().get("$B")).append(' ').append(labels[of].getVariables().get("$SSA")).append(' ').append(labels[of].getVariables().size).append(' ');
        });
        c.ops.put("forget", v -> labels[of].clearVariables());
        c.ops.put("global", v -> { if(v < 0) FConfig.globalVars.clear(); else FConfig.globalVars.put("$c", texts.get((int)v)); });
        c.ops.put("listener", v -> {
            labels[of].setTypingListener(v == 0 ? null : new Heard((int)v));
            told.append(labels[of].getTypingListener() != null).append(' ');
        });
        c.ops.put("clear", v -> labels[of].getClearColor().set(Color.sky));
        c.ops.put("markup", v -> {
            labels[of].setForceMarkupColor(v > 0);
            Fonts.def.getData().markupEnabled = false;
        });
        c.ops.put("scale", v -> labels[of].setFontScale(v, v * 0.75f));
        c.ops.put("wrap", v -> labels[of].setWrap(v > 0));
        c.ops.put("ellipsis", v -> labels[of].setEllipsis(v > 0));
        c.ops.put("align", v -> labels[of].setAlignment((int)v));
        c.ops.put("padded", v -> {
            Label.LabelStyle style = new Label.LabelStyle(labels[of].getStyle());
            style.background = v > 0 ? Styles.black3 : null;
            labels[of].setStyle(style);
        });
        c.ops.put("limit", v -> FConfig.charLimitPerFrame = (int)v);
        c.ops.put("remove", v -> told.append(labels[of].remove()).append(' '));
        c.ops.put("seed", v -> {
            Mathf.rand.setSeed((long)v);
            system().setSeed((long)v);
        });
        c.ops.put("effect", v -> {
            if(v > 0) FConfig.registerEffect("cab", arc.flabel.effects.WaveEffect::new);
            else FConfig.unregisterEffect("cab");
        });
        c.ops.put("restore", v -> {
            try{
                Method restore = FLabel.class.getDeclaredMethod("restoreOriginalText");
                restore.setAccessible(true);
                restore.invoke(labels[of]);
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        });
        c.ops.put("last", v -> {
            for(FEffect e : (Seq<FEffect>)get("activeEffects")) e.duration = v;
        });
        return c;
    }

    static Play chosen(){
        Play c = newLabels(new String[]{"abc{wait=0.5}cab {event=abc}a", "[red]a[]b{/color}c{reset}a", "abc abc abc abc abc abc", ""});
        c.steps = new Object[]{"look", 0, "of", 1, "look", 0, "listener", 1, "clear", 0, "of", 0, "listener", 1,
            "frame", 0.01, "look", 0, "frame", 0.03, "look", 0, "paint", 0, "look", 0, "frame", 0.1, "paint", 0, "look", 0, "frame", 0.2, "paint", 0, "frame", 0.5, "paint", 0, "look", 0, "frame", 0.5, "paint", 0, "look", 0, "frame", 0.1,
            "of", 1, "look", 0, "again", 0, "look", 0, "frame", 0.1, "paint", 0, "skip", 0, "frame", 0.01, "look", 0, "paint", 0, "look", 0,
            "of", 2, "wrap", 1, "look", 0, "again", 0, "frame", 0.3, "paint", 0, "look", 0, "pause", 1, "frame", 0.5, "paint", 0, "pause", 0, "limit", 4, "frame", 0.5, "paint", 0, "frame", 0.5, "paint", 0, "look", 0, "limit", -1, "frame", 1, "paint", 0, "look", 0,
            "of", 3, "look", 0, "text", t("abc"), "frame", 0.1, "paint", 0, "look", 0, "restart", t("abc cab{x$a}{x$b}{x$c}"), "frame", 0.1, "paint", 0, "look", 0,
            "listener", 0, "variable", t("[blue]"), "variables", t("c{wave}"), "global", t("M"), "restart", t("abc cab{x$a}{x$b}{x$c}{x$d}"), "skip", 1, "frame", 0.1, "paint", 0, "look", 0, "listener", 2, "again", 0, "restart", t("abc{x$a}"), "frame", 0, "look", 0, "forget", 0, "global", -1, "listener", 1, "restart", t("a{x$a}b{x$b}c{x$c}"), "look", 0,
            "default", t("{jump}"), "frame", 0.1, "look", 0, "restart", t("abc{reset}cab"), "frame", 0.2, "paint", 0, "frame", 0.2, "paint", 0, "look", 0, "default", -1, "frame", 0.2, "look", 0,
            // skipped, with its events or its effects or without them
            "restart", t("a{event=b}{wave}bc"), "skip", 0, "frame", 0.1, "look", 0, "restart", t("a{event=b}{wave}bc"), "skip", 1, "frame", 0.1, "look", 0, "frame", 0.1, "look", 0, "restart", t("a{event=b}{wave}bc"), "skip", 2, "frame", 0.1, "look", 0, "restart", t("a{event=b}{wave}bc"), "skip", 3, "cancel", 0, "frame", 0.1, "look", 0, "cancel", 0,
            // without color markup
            "markup", 0, "restart", t("[red]a[]b"), "frame", 0.2, "paint", 0, "look", 0, "markup", 1, "restart", t("[red]a[]b"), "frame", 0.2, "paint", 0, "look", 0,
            // effects of one's own
            "restart", t("a{cab=2;3}bc{/cab}a{reset}"), "frame", 0.3, "look", 0, "effect", 1, "restart", t("a{cab=2;3}bc{/cab}a{reset}"), "frame", 0.3, "paint", 0, "frame", 0.1, "paint", 0, "look", 0, "effect", 0, "restart", t("a{cab=2;3}bc{/cab}a{reset}"), "frame", 0.3, "look", 0,
            // a frame as long as a char takes, exactly, and variables by the names they have
            "listener", 1, "restart", t("abc"), "frame", 0.035f, "look", 0, "frame", 0.035f, "look", 0, "listener", 0, "variable", t("[blue]"), "restart", t("a{x$A}b{x$a}"), "frame", 0.1, "look", 0, "text", t("c{wave}b"), "restore", 0, "look", 0, "frame", 0.1, "look", 0, "listener", 1,
            // an elastic ease from its first glyph on, and glyphs that are sick, get well, and may be sick again
            "restart", t("{ease=6;4;true}abc{/ease}"), "frame", 0.15, "paint", 0, "frame", 0.15, "paint", 0, "frame", 0.15, "paint", 0, "frame", 0.15, "paint", 0, "frame", 0.15, "paint", 0, "frame", 0.15, "paint", 0, "frame", 0.15, "paint", 0, "frame", 0.15, "paint", 0,
            "restart", t("{ease=6;4}abcabc{/ease}"), "frame", 0.05, "paint", 0, "frame", 0.05, "paint", 0, "frame", 0.05, "paint", 0, "frame", 0.05, "paint", 0, "frame", 0.05, "paint", 0,
            "seed", 3, "restart", t("{sick=4;1}abcabcabcabcabc"), "skip", 0, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "paint", 0, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "paint", 0, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "paint", 0, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "paint", 0, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "paint", 0, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "paint", 0, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "paint", 0, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "paint", 0, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "paint", 0, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "paint", 0, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "paint", 0, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "paint", 0, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "paint", 0, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "paint", 0, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "paint", 0, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "frame", 0.04, "paint", 0,
            // no number at all before the first semicolon
            "restart", t("abc"), "text", t("a{wait=;}"), "parse", 0, "text", t("a{speed=;;}"), "parse", 0, "remove", 0, "look", 0, "remove", 0};
        return c;
    }

    /** Every effect with every parameters, by itself. */
    static Play effects(int n){
        String[] first = new String[PARAMS.length / 2];
        for(int i = 0; i < first.length; i++) first[i] = "a{" + EFFECTS[n] + PARAMS[i * 2 + (n + i) % 2] + "}bca c{/" + EFFECTS[n] + "}b";
        Play c = newLabels(first);
        Seq<Object> steps = Seq.with("seed", n, "global", -1);
        for(int i = 0; i < 14; i++){
            steps.addAll("frame", i == 0 ? 0.4 : r.nextFloat() / (i % 4 == 0 ? 1 : 4), "paint", 0);
            if(i == 7) for(int l = 0; l < first.length; l += 2) steps.addAll("of", l, "last", 1.5 + l * 0.25);
            if(i % 2 == 1) for(int l = i / 2 % 2; l < first.length; l += 2) steps.addAll("of", l, "look", 0);
        }
        c.steps = steps.toArray(Object.class);
        return c;
    }

    static Play random(){
        Play c = newLabels(new String[]{text(5), text(8), text(12), text(3)});
        Seq<Object> steps = Seq.with("seed", r.nextInt(1000), "global", r.nextBoolean() ? -1 : t(text(1)));
        for(int i = 0; i < 4; i++) steps.addAll("of", i, "listener", r.nextInt(3), "wrap", r.nextInt(2));
        int[] aligns = {arc.util.Align.left, arc.util.Align.right, arc.util.Align.center, arc.util.Align.topLeft, arc.util.Align.bottomRight, arc.util.Align.top};
        for(int i = 0; i < 45; i++){
            steps.addAll("of", r.nextInt(4));
            switch(r.nextInt(22)){
                case 0 -> steps.addAll("text", t(text(1 + r.nextInt(6))));
                case 1, 2, 3 -> steps.addAll("restart", t(text(1 + r.nextInt(9))));
                case 4 -> steps.addAll("again", 0);
                case 5 -> steps.addAll("skip", r.nextInt(4));
                case 6 -> steps.addAll("pause", r.nextInt(2));
                case 7 -> steps.addAll("default", t(text(1)));
                case 8 -> steps.addAll("variable", t(text(1)));
                case 9 -> steps.addAll("variables", t(text(1)));
                case 10 -> steps.addAll("scale", 0.5f + r.nextInt(5) / 4f);
                case 11 -> steps.addAll("wrap", r.nextInt(2));
                case 12 -> steps.addAll("align", aligns[r.nextInt(aligns.length)]);
                case 13 -> steps.addAll("padded", r.nextInt(2));
                case 14 -> steps.addAll("ellipsis", r.nextInt(2));
                case 15 -> steps.addAll("limit", r.nextInt(3) == 0 ? r.nextInt(6) : -1);
                case 16 -> steps.addAll("last", r.nextFloat() * 3);
                default -> {}
            }
            steps.addAll("frame", r.nextFloat() / (1 << r.nextInt(6)));
            if(r.nextInt(5) > 0) steps.addAll("paint", 0);
            steps.addAll("look", 0);
        }
        steps.addAll("limit", -1);
        c.steps = steps.toArray(Object.class);
        return c;
    }

    static final StringJoiner starts = new StringJoiner(", ", "{", "}");

    static void add(StringJoiner cases, String name, Play c) throws Exception{
        StringJoiner all = new StringJoiner(", ", "[", "]");
        for(String text : started) all.add(str(text));
        starts.add(str(name) + ": " + all);
        cases.add(str(name) + ": " + play(c));
    }

    @Test
    public void write() throws Exception{
        texts.clear();
        VectorsArcDialogs.write("flabel.json", TEXTS, cases -> {
            add(cases, "chosen", chosen());
            for(int i = 0; i < EFFECTS.length; i++) add(cases, EFFECTS[i], effects(i));
            for(int i = 0; i < 16; i++) add(cases, "random" + i, random());
        }, out -> {
            StringJoiner all = new StringJoiner(", ", "[", "]");
            for(String text : texts) all.add(str(text));
            out.add("\"texts\": " + all);
            out.add("\"starts\": " + starts);
            StringJoiner upper = new StringJoiner(", ", "[", "]");
            for(int c = 0; c <= Character.MAX_CODE_POINT; c++){
                String of = new String(Character.toChars(c)), to = of.toUpperCase(Locale.ROOT);
                if(!to.equals(new String(Character.toChars(Character.toUpperCase(c))))) upper.add("[" + c + ", " + str(to) + "]");
            }
            out.add("\"upper\": " + upper);
        });
    }
}
