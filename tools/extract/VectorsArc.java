// Rodustry: original file (GPL-3.0).
// The arc lane's test vectors (docs/LANES.md): what Arc's own classes answer, written to RODUSTRY_OUT/vectors/<name>.json
// for the specs under tests/core/arc and tests/core/java. Run it alone:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsArc.java
//
// Text is written with every char outside ASCII escaped, so a lone surrogate survives. Floats are their bits, an
// unsigned int; doubles and longs are 16 hex digits; an exception is its class and message.
package rodustry;

import arc.*;
import arc.assets.*;
import arc.assets.loaders.*;
import arc.audio.*;
import arc.files.*;
import arc.input.*;
import arc.math.*;
import arc.math.geom.*;
import arc.mock.*;
import arc.struct.*;
import arc.util.*;
import arc.util.io.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.text.*;
import java.util.*;
import java.util.concurrent.*;
import java.util.function.*;
import java.util.zip.*;
import java.util.List;
import arc.util.Timer; // not java.util.Timer

public class VectorsArc{
    static java.nio.file.Path dir;

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        save("numberformat", numberFormat());
        save("textformatter", textFormatter());
        save("properties", properties());
        save("readers", readers());
        save("scaling", scaling());
        save("commandhandler", commandHandler());
        save("timer", timer());
        save("hashmap", hashMap());
        save("inflater", inflater());
        save("files", files());
        save("zips", zips());
        save("settings", settings());
        save("input", input());
        save("assets", assets());
        save("audio", audio());
    }

    static void save(String name, String json) throws Exception{
        java.nio.file.Files.write(dir.resolve(name + ".json"), (json + "\n").getBytes(StandardCharsets.UTF_8));
    }

    // JSON

    static String str(String s){
        if(s == null) return "null";
        StringBuilder b = new StringBuilder("\"");
        for(char ch : s.toCharArray()){
            if(ch == '"' || ch == '\\') b.append('\\').append(ch);
            else if(ch < 0x20 || ch > 0x7e) b.append(String.format("\\u%04x", (int)ch));
            else b.append(ch);
        }
        return b.append('"').toString();
    }

    static String bits(float f){
        return Long.toString(Float.floatToRawIntBits(f) & 0xffffffffL);
    }

    static String hex(double d){
        return String.format("\"%016x\"", Double.doubleToRawLongBits(d));
    }

    static String error(Throwable t){
        return "\"error\": " + str(t.getClass().getName()) + ", \"message\": " + str(t.getMessage());
    }

    static StringJoiner list(){
        return new StringJoiner(",\n", "[\n", "\n]");
    }

    static StringJoiner inline(){
        return new StringJoiner(", ", "[", "]");
    }

    interface Attempt{
        String get() throws Exception;
    }

    /** "out": what f returns, or its exception. */
    static String attempt(Attempt f){
        try{
            return "\"out\": " + f.get();
        }catch(Throwable t){
            return error(t);
        }
    }

    static Field field(Class<?> type, String name) throws Exception{
        Field f = type.getDeclaredField(name);
        f.setAccessible(true);
        return f;
    }

    /** Upstream's bundles: the tests run in core/assets. */
    static File bundleFolder(){
        File here = new File(System.getProperty("user.dir"), "bundles");
        return here.isDirectory() ? here : new File(System.getProperty("user.dir"), "../core/assets/bundles");
    }

    // java.text

    /** The locales of upstream's bundles, and the ones Java makes on the way: the root, a bare language, and "router". */
    static List<Locale> bundleLocales(){
        List<Locale> locales = new ArrayList<>();
        locales.add(new Locale("", "", ""));
        locales.add(new Locale("en"));
        locales.add(new Locale("router"));
        File[] files = bundleFolder().listFiles();
        if(files == null) throw new IllegalStateException("no bundles from " + System.getProperty("user.dir"));
        Arrays.sort(files);
        for(File file : files){
            String name = file.getName();
            if(!name.startsWith("bundle_")) continue;
            String[] split = name.substring("bundle_".length(), name.length() - ".properties".length()).split("_");
            locales.add(split.length == 1 ? new Locale(split[0]) : new Locale(split[0], split[1]));
        }
        return locales;
    }

    static List<Double> numbers(){
        List<Double> out = new ArrayList<>(Arrays.asList(0d, -0d, 1d, -1d, 0.5, 1.5, 2.5, 0.0005, 0.0015, 0.0025, 0.00049999, 0.001, -0.0004,
            -0.0006, 0.1, 0.12, 0.123, 0.1234, 0.1235, 0.1236, 999.9995, 999.9994, 999.99951, 1000d, 12345.678, 123456d, 1234567.891,
            1e9, 2147483647d, -2147483648d, 1e14, 123456789012345.67, 9007199254740992d, 9007199254740994d, 1e15, 1e16, 1e17, 1e18,
            1.2345678901234567e18, 1e21, 1e23, 1.7976931348623157e308, 4.9e-324, Double.NaN, Double.POSITIVE_INFINITY,
            Double.NEGATIVE_INFINITY, (double)0.1f, (double)33.3f, (double)1234.5678f, (double)Float.MAX_VALUE, (double)16777216f));
        java.util.Random r = new java.util.Random(7);
        for(int i = 0; i < 400; i++){
            double scale = Math.pow(10, r.nextInt(22) - 5);
            double v = (r.nextDouble() * 2 - 1) * scale;
            out.add(i % 4 == 0 ? (double)(float)v : i % 4 == 1 ? Math.rint(v * 10000) / 10000 : i % 4 == 2 ? Math.rint(v * 2000) / 2000 : v);
        }
        return out;
    }

    static String numberFormat(){
        StringJoiner locales = list();
        for(Locale locale : bundleLocales()){
            DecimalFormat f = (DecimalFormat)NumberFormat.getInstance(locale);
            DecimalFormatSymbols s = f.getDecimalFormatSymbols();
            StringJoiner results = inline();
            for(double d : numbers()) results.add(str(f.format(d)));
            locales.add("{\"locale\": " + str(locale.toString()) + ", \"language\": " + str(locale.getLanguage()) + ", \"country\": "
                + str(locale.getCountry()) + ", \"pattern\": " + str(f.toPattern()) + ", \"group\": " + str(s.getGroupingSeparator() + "")
                + ", \"decimal\": " + str(s.getDecimalSeparator() + "") + ", \"prefix\": " + str(f.getNegativePrefix()) + ", \"suffix\": "
                + str(f.getNegativeSuffix()) + ", \"nan\": " + str(s.getNaN()) + ", \"infinity\": " + str(s.getInfinity())
                + ", \"zero\": " + str(s.getZeroDigit() + "") + ", \"results\": " + results + "}");
        }
        StringJoiner values = inline();
        for(double d : numbers()) values.add(hex(d));

        // Large ones, where Java's digits (FloatingDecimal's) are neither the exact value's nor the shortest: English only.
        StringJoiner large = list();
        NumberFormat english = NumberFormat.getInstance(Locale.ENGLISH);
        java.util.Random r = new java.util.Random(13);
        for(int i = 0; i < 1200; i++){
            double v;
            if(i % 3 == 0) v = r.nextDouble() * Math.pow(2, 36 + r.nextInt(18)); // up to 2^53, with a fraction
            else if(i % 3 == 1) v = (0.5 + r.nextDouble() / 2) * Math.pow(2, 54 + r.nextInt(10)); // 2^53 to 2^63
            else v = i < 900 ? (0.5 + r.nextDouble() / 2) * Math.pow(2, 64 + r.nextInt(80)) : i < 1000 ? Math.pow(10, 18 + r.nextInt(60)) : i < 1100 ? Math.pow(2, 53 + r.nextInt(100))
                : (1 + r.nextInt(99)) * Math.pow(10, 18 + r.nextInt(30));
            if(i % 6 == 0) v = Math.rint(v * 1000) / 1000;
            large.add("[" + hex(v) + ", " + str(english.format(v)) + "]");
        }

        StringJoiner names = list();
        for(String[] l : new String[][]{{"EN", "us", ""}, {"in", "ID", ""}, {"id", "", ""}, {"iw", "", ""}, {"ji", "", ""}, {"", "de", ""},
            {"", "", "POSIX"}, {"de", "", "PRE"}, {"de", "DE", "PRE"}, {"", "DE", "PRE"}, {"", "", ""}, {"router", "", ""}}){
            Locale n = new Locale(l[0], l[1], l[2]);
            names.add("{\"args\": [" + str(l[0]) + ", " + str(l[1]) + ", " + str(l[2]) + "], \"language\": " + str(n.getLanguage())
                + ", \"country\": " + str(n.getCountry()) + ", \"variant\": " + str(n.getVariant()) + ", \"string\": " + str(n.toString()) + "}");
        }

        return "{\"values\": " + values + ",\n\"large\": " + large + ",\n\"locales\": " + locales + ",\n\"names\": " + names + "}";
    }

    // arc.util.TextFormatter

    static String textFormatter(){
        String[] patterns = {"", "plain", "{0}", "{0} of {1}", "{1}{0}{1}", "{2}", "{10}", "{0", "0}", "{", "}", "{}", "{ 0 }", "{ 0}", "{+1}", "{-1}", "{a}", "{0}}",
            "{{", "{{{", "{{{{", "{{{{{", "{{0}", "{{0}}", "{{{0}", "{{{0}}}", "x{{{{0}", "it's {0}", "it''s {0}'", "'{0}'", "'{{0}'", "a 'b' {0} 'c", "{0}'{1}",
            "{0'}", "{'0'}", "{0'}'}", "{0{", "{0{}", "{0{}}", "{{}", "\u00e9{0}\ud83d\ude00{1}\u4e2d", "[accent]{0}[] / {1}", "{00}", "{01}", "{99999999999}", "{\u0661}", "{0}{0}{0}",
            "Placeholder: \"{[accent]number 0-9[]}\"", "test {0}\nline"};
        Object[][] argLists = {{}, {"a"}, {"a", "b"}, {null, "b"}, {5, 1234567}, {1.5f, 1234.56789f}, {true, 'c'}, {"{0}", "'"}, {new Vec2(1f, 2f), Seq.with(1, 2)}};
        String[] argJson = {"[]", "[\"a\"]", "[\"a\", \"b\"]", "[null, \"b\"]", "[5, 1234567]", "[{\"f\": " + bits(1.5f) + "}, {\"f\": " + bits(1234.56789f) + "}]",
            "[true, \"c\"]", "[\"{0}\", \"'\"]", "[{\"vec\": [1, 2]}, {\"seq\": [1, 2]}]"};
        StringJoiner out = list();
        for(boolean full : new boolean[]{true, false}){
            TextFormatter f = new TextFormatter(Locale.ENGLISH, full);
            for(String pattern : patterns){
                for(int i = 0; i < argLists.length; i++){
                    Object[] args = argLists[i];
                    out.add("{\"full\": " + full + ", \"pattern\": " + str(pattern) + ", \"args\": " + argJson[i] + ", \"n\": " + args.length + ", "
                        + attempt(() -> str(f.format(pattern, args))) + "}");
                }
            }
        }
        return out.toString();
    }

    // arc.util.io.PropertiesUtils, and I18NBundle over upstream's bundles

    static String mapJson(ObjectMap<String, String> map){
        StringJoiner j = inline();
        for(ObjectMap.Entry<String, String> e : map) j.add("[" + str(e.key) + ", " + str(e.value) + "]");
        return j.toString();
    }

    /** A map's text, folded over its entries in the order it iterates. */
    static int digest(ObjectMap<String, String> map){
        int h = 1;
        for(ObjectMap.Entry<String, String> e : map) h = 31 * (31 * h + e.key.hashCode()) + e.value.hashCode();
        return h;
    }

    static String properties(){
        List<String> texts = new ArrayList<>(Arrays.asList("", "a", "a=b", "a=b\n", "a = b \n", "a b", "a:b", "a\tb", "  a = b", "a==b", "a = = b", "a :b=c", "=b", "=", " = \n", "a=\n", "a\nb\n",
            "a=b\r\nc=d\r\n", "a=b\rc=d", "#c\na=b", "!c\r\na=b", "a=#b", "a=b\n#c", "#", "  # c\na=b", "a=b\\\nc", "a=b\\\n   c", "a=b\\\r\n  c", "a=b\\\r  c", "a\\ b=c", "a\\=b=c", "a\\:b:c",
            "a=\\n\\t\\r\\f\\b\\\\\\q", "a=\\u0041", "a=\\u00e9\\ud83d\\ude00x", "a=\\u004", "a=\\u00g0", "a=\\u", "a=\\u0041\nb=c", "a=\\u0041b", "a=b\\", "a\\", "\\", "a=b\\\n", "a=b\\\n#c", "a=b\\\n\nc=d",
            "a   b   c", "a \\  b", "a \\\n b", "a\\\nb=c", "a=\u00a0b", "a=\u2003b", "a=\u3000b", "a=\u000bb", "a=\u001cb", "a=\u0085b", "\u00e9=\ud83d\ude00", "a=\ud83d", "dup=1\ndup=2", "a=b\n\n\nc=d\n",
            "a=0123456789012345678901234567890123456789012345678901234567890123456789", "a=b \\\n c", "\n\n a\\\n\n=b", "a = b\\u0020\\\n c", "a\\u003db=c", "a=\\\n", "a\\\r\nb"));
        java.util.Random r = new java.util.Random(11);
        String alphabet = "ab=: \t\\\\\\\n\n\r#!u0041nf\u00e9";
        for(int i = 0; i < 1500; i++){
            StringBuilder b = new StringBuilder();
            int n = 1 + r.nextInt(24);
            for(int k = 0; k < n; k++) b.append(alphabet.charAt(r.nextInt(alphabet.length())));
            texts.add(b.toString());
        }
        StringJoiner load = list();
        StringJoiner store = list();
        for(String text : texts){
            ObjectMap<String, String> map = new ObjectMap<>();
            load.add("{\"text\": " + str(text) + ", " + attempt(() -> {
                PropertiesUtils.load(map, new StringReader(text));
                return mapJson(map);
            }) + "}");
        }
        String[] parts = {"", " ", "a", " a b ", "a=b:c#d!e", "\n\r\t\f", "\\", "\u00e9\u4e2d\ud83d\ude00", "\u0001\u007f", "~}<=>;"};
        String[] comments = {null, "", "one", "one\ntwo", "one\r\ntwo\rthree", "#a\n#b\n!c", "x\n", "x\r\n", "\u00e9\u4e2d\u0100", "\n\n"};
        for(int i = 0; i < parts.length; i++){
            ObjectMap<String, String> map = new ObjectMap<>();
            map.put(parts[i], parts[parts.length - 1 - i]);
            map.put("k", parts[i]);
            for(boolean date : new boolean[]{false, true}){
                String comment = comments[i];
                store.add("{\"map\": " + mapJson(map) + ", \"comment\": " + str(comment) + ", \"date\": " + date + ", " + attempt(() -> {
                    StringWriter w = new StringWriter();
                    PropertiesUtils.store(map, w, comment, date);
                    return str(w.toString());
                }) + "}");
            }
        }

        // Upstream's own bundles, by a digest: their text stays upstream's.
        StringJoiner bundles = list();
        File assets = bundleFolder();
        Locale before = Locale.getDefault();
        for(String def : new String[]{"en", "fr"}){
            Locale.setDefault(new Locale(def));
            for(String name : new String[]{"", "en", "fr", "de_DE", "pt_BR", "pt", "id_ID", "in", "zh_TW", "nl_BE", "xx", "uk_UA", "de_CH_X"}){
                String[] split = name.split("_");
                Locale locale = split.length == 1 ? new Locale(split[0]) : split.length == 2 ? new Locale(split[0], split[1]) : new Locale(split[0], split[1], split[2]);
                I18NBundle b = I18NBundle.createBundle(new Fi(new File(assets, "bundle")), locale);
                StringJoiner chain = inline();
                for(I18NBundle at = b; at != null; at = at.getParent()){
                    chain.add("[" + str(at.getLocale().toString()) + ", " + at.getProperties().size + ", " + digest(at.getProperties()) + "]");
                }
                StringJoiner formats = inline();
                for(String key : new String[]{"wave", "wave.enemies", "stat.health", "no.such.key", "save.wave", "unit.seconds"}){
                    formats.add(Integer.toString(b.format(key, 1234567.5f, "x").hashCode()));
                    formats.add(Integer.toString(b.get(key, "?").hashCode()));
                }
                formats.add(str(b.formatFloat("no.such.key", 1.25f, 1)));
                formats.add(str(b.formatString("{0} {1}", 1234567, 0.25f)));
                bundles.add("{\"default\": " + str(def) + ", \"locale\": [" + str(locale.getLanguage()) + ", " + str(locale.getCountry()) + ", " + str(locale.getVariant())
                    + "], \"chain\": " + chain + ", \"formats\": " + formats + "}");
            }
        }
        Locale.setDefault(before);
        return "{\"load\": " + load + ",\n\"store\": " + store + ",\n\"bundles\": " + bundles + "}";
    }

    // java.io's readers

    static String chars(char[] c, int off, int len){
        return str(new String(c, off, len));
    }

    /** Scripts of reads and readLines over text, through each reader, a small buffer and a stream's bytes. */
    static String readers(){
        String[] texts = {"", "a", "\n", "\r", "\r\n", "a\nb", "a\r\nb\r\n", "a\rb\r", "\n\n\r\r\n\n", "abc\r\ndefgh\ni\rjk", "\u00e9\u4e2d\ud83d\ude00\r\nx", "\r\n\r\n", "ab\r"};
        StringJoiner out = list();
        java.util.Random r = new java.util.Random(17);
        for(String text : texts){
            for(int script = 0; script < 12; script++){
                int size = script % 4 == 0 ? 8192 : 1 + r.nextInt(4);
                String kind = script % 3 == 0 ? "string" : script % 3 == 1 ? "buffered" : "stream";
                StringJoiner steps = inline();
                try{
                    Reader in = kind.equals("string") ? new StringReader(text) : kind.equals("buffered") ? new BufferedReader(new StringReader(text), size)
                        : new BufferedReader(new InputStreamReader(new ByteArrayInputStream(text.getBytes(StandardCharsets.UTF_8)), StandardCharsets.UTF_8), size);
                    for(int step = 0; step < 14; step++){
                        int op = r.nextInt(kind.equals("string") ? 2 : 4);
                        if(op == 0){
                            steps.add("[\"read\", " + in.read() + "]");
                        }else if(op == 1){
                            char[] into = new char[5];
                            int off = r.nextInt(2), len = r.nextInt(4), got = in.read(into, off, len);
                            // a BufferedReader may stop short of len where its chunk ends, so only what it read counts
                            steps.add("[\"chars\", " + off + ", " + len + ", " + got + ", " + chars(into, off, Math.max(got, 0)) + "]");
                        }else{
                            steps.add("[\"line\", " + str(((BufferedReader)in).readLine()) + "]");
                        }
                    }
                }catch(IOException e){
                    throw new RuntimeException(e);
                }
                out.add("{\"text\": " + str(text) + ", \"kind\": " + str(kind) + ", \"size\": " + size + ", \"steps\": " + steps + "}");
            }
        }
        StringJoiner decoded = list();
        for(String charset : new String[]{"UTF-8", "US-ASCII", "ISO-8859-1", "utf8", "latin1", "ascii", "nope"}){
            byte[] bytes = {'a', (byte)0xc3, (byte)0xa9, (byte)0x80, (byte)0xff, '\n', (byte)0xe4, (byte)0xb8, (byte)0xad, (byte)0xe4};
            decoded.add("{\"charset\": " + str(charset) + ", " + attempt(() -> {
                StringBuilder b = new StringBuilder();
                Reader in = new InputStreamReader(new ByteArrayInputStream(bytes), charset);
                for(int c; (c = in.read()) != -1;) b.append((char)c);
                return str(b.toString());
            }) + "}");
        }
        return "{\"scripts\": " + out + ",\n\"decoded\": " + decoded + "}";
    }

    // arc.util.Scaling

    // arc.input, arc.Input, arc.Graphics

    static String ordinals(KeyCode... codes){
        StringJoiner out = inline();
        for(KeyCode code : codes) out.add(code == null ? "null" : code.ordinal() + "");
        return out.toString();
    }

    static String code(KeyBind.Axis a){
        return ordinals(a.key, a.min, a.max);
    }

    /** A pointer of the script's. */
    static class ScriptInput extends MockInput{
        int x, y;
        long time;
        boolean[] touched = new boolean[12];

        @Override
        public int mouseX(){
            return x;
        }

        @Override
        public int mouseY(){
            return y;
        }

        @Override
        public boolean isTouched(int pointer){
            return touched[pointer];
        }

        @Override
        public long getCurrentEventTime(){
            return time;
        }
    }

    static final KeyCode[] someKeys = {KeyCode.a, KeyCode.shiftLeft, KeyCode.shiftRight, KeyCode.controlLeft, KeyCode.controlRight, KeyCode.altLeft, KeyCode.altRight,
        KeyCode.sym, KeyCode.mouseLeft, KeyCode.mouseRight, KeyCode.scroll, KeyCode.anyKey};

    static String input() throws Exception{
        Settings settingsBefore = Core.settings;
        Input inputBefore = Core.input;
        Graphics graphicsBefore = Core.graphics;
        arc.graphics.Camera cameraBefore = Core.camera;
        Application appBefore = Core.app;
        arc.Files filesBefore = Core.files;
        Core.files = new MockFiles();
        Core.app = new MockApplication();
        try{
            return "{\"codes\": " + keyCodes() + ",\n\"keyboard\": " + keyboard() + ",\n\"binds\": " + keyBinds() + ",\n\"multiplexer\": " + multiplexer()
                + ",\n\"gestures\": " + gestures() + ",\n\"mouse\": " + mouse() + "}";
        }finally{
            Core.settings = settingsBefore;
            Core.input = inputBefore;
            Core.graphics = graphicsBefore;
            Core.camera = cameraBefore;
            Core.app = appBefore;
            Core.files = filesBefore;
        }
    }

    static String keyCodes(){
        Core.input = null;
        StringJoiner out = list();
        for(KeyCode code : KeyCode.all)
            out.add("[" + str(code.name()) + ", " + str(code.type.name()) + ", " + str(code.value) + ", " + code.axis + ", " + str(code.toString()) + "]");
        return "{\"all\": " + out + ", \"numbers\": " + ordinals(KeyCode.numbers) + "}";
    }

    /** [event..., what it returned, the keys down, tapped and released, the scroll axis, touches, [shift, ctrl, alt], each bind's [down, tap, release, axis, axisTap]] */
    static String keyboard(){
        Core.settings = null;
        java.util.Random r = new java.util.Random(31);
        KeyBind[] binds = {KeyBind.add("v1", KeyCode.a), KeyBind.add("v2", new KeyBind.Axis(KeyCode.shiftLeft, KeyCode.controlLeft)), KeyBind.add("v3", new KeyBind.Axis(KeyCode.scroll)),
            KeyBind.add("v4", new KeyBind.Axis(KeyCode.mouseLeft, KeyCode.a)), KeyBind.add("v5", KeyCode.anyKey)};
        StringJoiner out = list();
        for(int script = 0; script < 14; script++){
            ScriptInput in = new ScriptInput();
            StringJoiner steps = inline();
            for(int i = 0; i < 40; i++){
                KeyCode key = someKeys[r.nextInt(someKeys.length)];
                int kind = r.nextInt(7), pointer = r.nextInt(3) / 2;
                float amount = (r.nextInt(9) - 4) / 3f;
                boolean result = false;
                String event;
                if(kind <= 1){
                    result = in.getInputMultiplexer().keyDown(key);
                    event = "\"keyDown\", " + key.ordinal() + ", 0";
                }else if(kind == 2){
                    result = in.getInputMultiplexer().keyUp(key);
                    event = "\"keyUp\", " + key.ordinal() + ", 0";
                }else if(kind == 3){
                    in.touched[pointer] = true;
                    result = in.getInputMultiplexer().touchDown(1, 2, pointer, key);
                    event = "\"touchDown\", " + key.ordinal() + ", " + pointer;
                }else if(kind == 4){
                    in.touched[pointer] = false;
                    result = in.getInputMultiplexer().touchUp(1, 2, pointer, key);
                    event = "\"touchUp\", " + key.ordinal() + ", " + pointer;
                }else if(kind == 5){
                    result = in.getInputMultiplexer().scrolled(1f, amount);
                    event = "\"scrolled\", " + bits(amount) + ", 0";
                }else{
                    in.getKeyboard().postUpdate();
                    event = "\"postUpdate\", 0, 0";
                }
                StringJoiner down = inline(), tap = inline(), release = inline(), bind = inline();
                for(KeyCode k : someKeys){
                    down.add(in.keyDown(k) + "");
                    tap.add(in.keyTap(k) + "");
                    release.add(in.keyRelease(k) + "");
                }
                for(KeyBind b : binds) bind.add("[" + in.keyDown(b) + ", " + in.keyTap(b) + ", " + in.keyRelease(b) + ", " + bits(in.axis(b)) + ", " + bits(in.axisTap(b)) + "]");
                steps.add("[" + event + ", " + result + ", " + down + ", " + tap + ", " + release + ", " + bits(in.axis(KeyCode.scroll)) + ", " + in.getTouches()
                    + ", [" + in.shift() + ", " + in.ctrl() + ", " + in.alt() + "], " + bind + "]");
            }
            out.add(steps.toString());
        }
        for(KeyBind b : binds) KeyBind.all.remove(b);
        return "{\"keys\": " + ordinals(someKeys) + ", \"scripts\": " + out + "}";
    }

    /** [op, arguments..., the bind's value, isDefault, isUnset, the settings' four values] */
    static String keyBinds(){
        java.util.Random r = new java.util.Random(32);
        KeyBind.KeybindValue[] defaults = {KeyCode.q, new KeyBind.Axis(KeyCode.scroll), new KeyBind.Axis(KeyCode.left, KeyCode.right), KeyCode.unset};
        KeyCode[] keys = {KeyCode.q, KeyCode.scroll, KeyCode.left, KeyCode.right, KeyCode.unset, KeyCode.controllerA};
        StringJoiner out = list();
        for(int script = 0; script < 24; script++){
            Core.settings = new Settings();
            KeyBind bind = KeyBind.add("bind", defaults[script % 4], script % 2 == 0 ? null : "some");
            StringJoiner steps = inline();
            for(int i = 0; i < 25; i++){
                KeyCode a = keys[r.nextInt(keys.length)], b = keys[r.nextInt(keys.length)];
                String op;
                switch(r.nextInt(8)){
                    case 0: op = "\"key\", " + ordinals(a); bind.value = new KeyBind.Axis(a); break;
                    case 1: op = "\"axis\", " + ordinals(a, b); bind.value = new KeyBind.Axis(a, b); break;
                    case 2: case 3: op = "\"save\", []"; bind.save(); break;
                    case 4: case 5: op = "\"load\", []"; bind.load(); break;
                    case 6: op = "\"unset\", []"; bind.unset(); break;
                    default: op = "\"resetAll\", []"; KeyBind.resetAll();
                }
                StringJoiner saved = inline();
                for(String key : new String[]{"-single", "-key", "-min", "-max"}) saved.add(Core.settings.get("keybind-default-keyboard-bind" + key, null) + "");
                steps.add("[" + op + ", " + code(bind.value) + ", " + bind.isDefault() + ", " + bind.isUnset() + ", " + saved + "]");
            }
            KeyBind.all.remove(bind);
            out.add("[" + (script % 4) + ", " + steps + "]");
        }
        return out.toString();
    }

    /** Processors 0 to 5, whose answers and what they do to the multiplexer as they're called are the script's. */
    static String multiplexer(){
        java.util.Random r = new java.util.Random(33);
        String[] events = {"keyDown", "keyUp", "keyTyped", "touchDown", "touchUp", "touchDragged", "mouseMoved", "scrolled"};
        StringJoiner out = list();
        for(int script = 0; script < 30; script++){
            InputMultiplexer m = new InputMultiplexer();
            StringJoiner calls[] = {null};
            boolean[] answers = new boolean[6];
            int[] acts = new int[6];
            InputProcessor[] all = new InputProcessor[6];
            for(int i = 0; i < 6; i++){
                int id = i;
                all[i] = new InputProcessor(){
                    boolean called(String args){
                        calls[0].add("[" + id + ", " + args + "]");
                        if(acts[id] == 1) m.removeProcessor(this);
                        if(acts[id] == 2) m.addProcessor(0, all[(id + 1) % 6]);
                        if(acts[id] == 3) m.clear();
                        if(acts[id] == 4) throw new RuntimeException("called");
                        return answers[id];
                    }
                    @Override public boolean keyDown(KeyCode k){ return called(k.ordinal() + ""); }
                    @Override public boolean keyUp(KeyCode k){ return called(k.ordinal() + ""); }
                    @Override public boolean keyTyped(char c){ return called((int)c + ""); }
                    @Override public boolean touchDown(int x, int y, int pointer, KeyCode k){ return called(x + ", " + y + ", " + pointer + ", " + k.ordinal()); }
                    @Override public boolean touchUp(int x, int y, int pointer, KeyCode k){ return called(x + ", " + y + ", " + pointer + ", " + k.ordinal()); }
                    @Override public boolean touchDragged(int x, int y, int pointer){ return called(x + ", " + y + ", " + pointer); }
                    @Override public boolean mouseMoved(int x, int y){ return called(x + ", " + y); }
                    @Override public boolean scrolled(float x, float y){ return called((int)x + ", " + (int)y); }
                };
            }
            StringJoiner steps = inline();
            for(int i = 0; i < 40; i++){
                int id = r.nextInt(6), index = r.nextInt(3), kind = r.nextInt(12);
                String op, result;
                calls[0] = inline();
                if(kind < 3){
                    op = "\"add\", " + id;
                    m.addProcessor(all[id]);
                    result = "null";
                }else if(kind == 3){
                    op = "\"insert\", [" + index + ", " + id + "]";
                    result = attempted(() -> { m.addProcessor(index, all[id]); return "null"; });
                }else if(kind == 4){
                    op = "\"removeInt\", " + index;
                    result = attempted(() -> { m.removeProcessor(index); return "null"; });
                }else if(kind == 5){
                    op = "\"remove\", " + id;
                    m.removeProcessor(all[id]);
                    result = "null";
                }else if(kind == 6){
                    op = "\"set\", [" + id + ", " + index + "]";
                    if(i % 2 == 0) m.setProcessors(all[id], all[index]);
                    else m.setProcessors(Seq.with(all[id], all[index]));
                    result = "null";
                }else{
                    StringJoiner does = inline();
                    for(int j = 0; j < 6; j++){
                        answers[j] = r.nextInt(4) == 0;
                        acts[j] = r.nextInt(3) == 0 ? 1 + r.nextInt(4) : 0;
                        does.add("[" + answers[j] + ", " + acts[j] + "]");
                    }
                    int event = r.nextInt(events.length);
                    op = str(events[event]) + ", " + does;
                    result = attempted(() -> {
                        switch(event){
                            case 0: return m.keyDown(KeyCode.a) + "";
                            case 1: return m.keyUp(KeyCode.b) + "";
                            case 2: return m.keyTyped('c') + "";
                            case 3: return m.touchDown(1, 2, 3, KeyCode.mouseLeft) + "";
                            case 4: return m.touchUp(4, 5, 6, KeyCode.mouseRight) + "";
                            case 5: return m.touchDragged(7, 8, 9) + "";
                            case 6: return m.mouseMoved(10, 11) + "";
                            default: return m.scrolled(12, 13) + "";
                        }
                    });
                }
                StringJoiner order = inline();
                for(int j = 0; j < m.size(); j++) order.add(Arrays.asList(all).indexOf(m.getProcessors().get(j)) + "");
                steps.add("[" + op + ", " + result + ", " + calls[0] + ", " + order + "]");
            }
            out.add(steps.toString());
        }
        return out.toString();
    }

    /** What f returns, or its exception's name. */
    static String attempted(Attempt f){
        try{
            return f.get();
        }catch(Throwable t){
            return str(t.getClass().getSimpleName());
        }
    }

    /** Touches at made-up times: [op, arguments, what it returned, what the listener was told, isPanning, whether a long press is scheduled]. */
    static String gestures() throws Exception{
        java.util.Random r = new java.util.Random(34);
        java.lang.reflect.Field taskField = GestureDetector.class.getDeclaredField("longPressTask");
        taskField.setAccessible(true);
        KeyCode[] buttons = {KeyCode.mouseLeft, KeyCode.mouseRight};
        StringJoiner out = list();
        for(int script = 0; script < 54; script++){
            ScriptInput in = new ScriptInput();
            Core.input = in;
            in.time = 1000000000L;
            StringJoiner[] told = {null};
            boolean[] answers = new boolean[8];
            StringJoiner given = inline();
            for(int i = 0; i < 8; i++){
                answers[i] = r.nextInt(3) == 0;
                given.add(answers[i] + "");
            }
            GestureDetector.GestureListener listener = new GestureDetector.GestureListener(){
                boolean tell(int answer, String name, KeyCode button, float... values){
                    StringJoiner s = inline();
                    for(float f : values) s.add(bits(f));
                    told[0].add("[" + str(name) + ", " + (button == null ? "null" : button.ordinal() + "") + ", " + s + "]");
                    return answers[answer];
                }
                @Override public boolean touchDown(float x, float y, int pointer, KeyCode b){ return tell(0, "touchDown", b, x, y, pointer); }
                @Override public boolean tap(float x, float y, int count, KeyCode b){ return tell(1, "tap", b, x, y, count); }
                @Override public boolean longPress(float x, float y){ return tell(2, "longPress", null, x, y); }
                @Override public boolean fling(float x, float y, KeyCode b){ return tell(3, "fling", b, x, y); }
                @Override public boolean pan(float x, float y, float dx, float dy){ return tell(4, "pan", null, x, y, dx, dy); }
                @Override public boolean panStop(float x, float y, int pointer, KeyCode b){ return tell(5, "panStop", b, x, y, pointer); }
                @Override public boolean zoom(float a, float b){ return tell(6, "zoom", null, a, b); }
                @Override public boolean pinch(Vec2 a, Vec2 b, Vec2 c, Vec2 d){ return tell(7, "pinch", null, a.x, a.y, b.x, b.y, c.x, c.y, d.x, d.y); }
                @Override public void pinchStop(){ tell(0, "pinchStop", null); }
            };
            // the clock is real: an interval no wait reaches, or one every wait passes, and a long press that never comes
            GestureDetector d = script % 3 == 0 ? new GestureDetector(8, 1000000f, 1000000f, 0.15f, listener) : new GestureDetector(12.5f, 7.25f, 1000000f, 1000000f, 0.3f, listener);
            Timer.Task longPress = (Timer.Task)taskField.get(d);
            float x = 100, y = 100;
            StringJoiner steps = inline();
            for(int i = 0; i < 60; i++){
                // mostly what a finger can do next, sometimes anything
                // a third of the scripts drag long and far, half of those with the clock stopped
                boolean drag = script % 3 == 2;
                int kind = drag && r.nextInt(16) != 0 ? 4 : r.nextInt(20), pointer = r.nextInt(30) == 0 ? 2 : script % 3 == 1 ? r.nextInt(5) / 4 : 0;
                KeyCode button = buttons[r.nextInt(8) / 7];
                boolean far = r.nextInt(3) == 0, whole = r.nextInt(3) == 0;
                x += (r.nextFloat() - 0.5f) * (far ? drag ? 3000 : 60 : 4);
                y += (r.nextFloat() - 0.5f) * (far ? drag ? 3000 : 60 : 4);
                if(whole){
                    x = (int)x;
                    y = (int)y;
                }
                if(script % 6 != 5) in.time += r.nextInt(6) == 0 ? r.nextInt(600000000) : r.nextInt(30000000);
                String op, args = "[" + bits(x) + ", " + bits(y) + ", " + pointer + ", " + button.ordinal() + ", " + in.time + "]", result;
                told[0] = inline();
                if(kind < 14 && !in.touched[pointer]) kind = 0;
                if(kind < 4){
                    op = "touchDown";
                    in.touched[pointer] = true;
                    result = (whole ? d.touchDown((int)x, (int)y, pointer, button) : d.touchDown(x, y, pointer, button)) + "";
                }else if(kind < 11){
                    op = "touchDragged";
                    result = (whole ? d.touchDragged((int)x, (int)y, pointer) : d.touchDragged(x, y, pointer)) + "";
                }else if(kind < 15){
                    op = "touchUp";
                    in.touched[pointer] = false;
                    result = (whole ? d.touchUp((int)x, (int)y, pointer, button) : d.touchUp(x, y, pointer, button)) + "";
                }else if(kind == 15){
                    op = "longPress";
                    result = longPress.isScheduled() + "";
                    if(longPress.isScheduled()){
                        longPress.cancel();
                        longPress.run();
                    }
                }else if(kind == 16){
                    int which = r.nextInt(5);
                    op = new String[]{"cancel", "reset", "invalidateTapSquare", "reset", "invalidateTapSquare"}[which];
                    if(which == 0) d.cancel();
                    else if(which % 2 == 1) d.reset();
                    else d.invalidateTapSquare();
                    result = "null";
                }else if(kind == 17){
                    op = "setTapCountInterval";
                    float interval = r.nextBoolean() ? 1000000f : -1000000f;
                    args = "[" + bits(interval) + "]";
                    d.setTapCountInterval(interval);
                    result = "null";
                }else if(kind == 18){
                    op = "setTapRectangleSize";
                    float w = 5 + r.nextInt(20), h = 5 + r.nextInt(20);
                    args = "[" + bits(w) + ", " + bits(h) + "]";
                    if(w == h) d.setTapSquareSize(w);
                    else d.setTapRectangleSize(w, h);
                    result = "null";
                }else{
                    op = "setMaxFlingDelay";
                    int delay = r.nextInt(500000000);
                    args = "[" + delay + "]";
                    d.setMaxFlingDelay(delay);
                    result = "null";
                }
                steps.add("[" + str(op) + ", " + args + ", " + result + ", " + told[0] + ", " + d.isPanning() + ", " + longPress.isScheduled()
                    + ", " + d.isLongPressed(1e9f) + ", " + d.isLongPressed(-1e9f) + "]");
            }
            longPress.cancel();
            out.add("[" + (script % 3 == 0) + ", " + given + ", " + steps + "]");
        }
        return out.toString();
    }

    /** [camera x, y, width, height, the screen's width and height, mouse x and y, then mouseWorld, mouseScreen, mouseAngle, aspect, portrait, hidden] */
    static String mouse(){
        java.util.Random r = new java.util.Random(35);
        StringJoiner out = list();
        for(int i = 0; i < 60; i++){
            int w = i < 6 ? i % 3 : 1 + r.nextInt(2000), h = i < 6 ? 1 + i / 3 : 1 + r.nextInt(2000);
            Core.graphics = new MockGraphics(){
                @Override
                public int getWidth(){
                    return w;
                }

                @Override
                public int getHeight(){
                    return h;
                }
            };
            ScriptInput in = new ScriptInput();
            Core.input = in;
            in.x = r.nextInt(w + 1);
            in.y = r.nextInt(h + 1);
            Core.camera = new arc.graphics.Camera();
            Core.camera.position.set(r.nextFloat() * 4000, r.nextFloat() * 4000);
            Core.camera.width = 10 + r.nextFloat() * 900;
            Core.camera.height = 10 + r.nextFloat() * 900;
            Core.camera.update();
            float x = r.nextFloat() * 4000, y = r.nextFloat() * 4000;
            StringJoiner row = inline();
            for(float f : new float[]{Core.camera.position.x, Core.camera.position.y, Core.camera.width, Core.camera.height}) row.add(bits(f));
            row.add(w + "").add(h + "").add(in.x + "").add(in.y + "").add(bits(x)).add(bits(y));
            Vec2 at = in.mouseWorld();
            row.add(bits(at.x)).add(bits(at.y)).add(bits(in.mouseWorldX())).add(bits(in.mouseWorldY()));
            at = in.mouseWorld(x, y);
            row.add(bits(at.x)).add(bits(at.y));
            at = in.mouseScreen(x, y);
            row.add(bits(at.x)).add(bits(at.y));
            row.add(bits(Angles.mouseAngle(x, y))).add(bits(Core.graphics.getAspect())).add(Core.graphics.isPortrait() + "").add(Core.graphics.isHidden() + "");
            out.add(row.toString());
        }
        return out.toString();
    }

    static String scaling(){
        StringJoiner out = list();
        java.util.Random r = new java.util.Random(3);
        float[][] sizes = new float[120][];
        float[][] fixed = {{1, 1, 1, 1}, {2, 1, 1, 2}, {1, 2, 2, 1}, {0, 0, 1, 1}, {1, 1, 0, 0}, {3, 5, 30, 50}, {-2, 3, 4, 5}, {7, 7, 6, 8}, {5, 5, 5, 5}, {5, 6, 5, 5}, {6, 5, 5, 5}};
        for(int i = 0; i < sizes.length; i++){
            sizes[i] = i < fixed.length ? fixed[i] : new float[]{r.nextFloat() * 100, r.nextFloat() * 100, r.nextFloat() * 100, r.nextFloat() * 100};
            if(i >= 60){ // the same shape, or all but: which side sets the scale is up to the ratios' rounding
                float by = r.nextFloat() * 10;
                sizes[i][2] = sizes[i][0] * by;
                sizes[i][3] = sizes[i][1] * by;
            }
        }
        for(Scaling s : Scaling.values()){
            for(float[] f : sizes){
                Vec2 v = s.apply(f[0], f[1], f[2], f[3]);
                out.add("{\"scaling\": " + str(s.name()) + ", \"ordinal\": " + s.ordinal() + ", \"args\": [" + bits(f[0]) + ", " + bits(f[1]) + ", " + bits(f[2]) + ", " + bits(f[3])
                    + "], \"out\": [" + bits(v.x) + ", " + bits(v.y) + "]}");
            }
        }
        return out.toString();
    }

    // arc.util.CommandHandler

    static String commandHandler(){
        String[] params = {"", "<a>", "[a]", "<a> <b>", "<a> [b]", "[a] [b]", "<a> [b...]", "<a...>", "[a...]", "<a> <b> [c] [d...]", "<a> <b...>",
            " ", "a", "<>", "<a", "a>", "[a>", "[a] <b>", "<a...> <b>", "<a>  <b>", "<a> ", "<...>", "[\u00e9]"};
        StringJoiner commands = list();
        for(String p : params){
            commands.add("{\"params\": " + str(p) + ", " + attempt(() -> {
                CommandHandler.Command c = new CommandHandler("/").register("x", p, "d", args -> {});
                StringJoiner j = inline();
                for(CommandHandler.CommandParam q : c.params) j.add("[" + str(q.name) + ", " + q.optional + ", " + q.variadic + "]");
                return j.toString();
            }) + "}");
        }
        String[] messages = {"", "/", "x", "/x", "/x ", "/x  ", "/x a", "/x a b", "/x a b c", "/x a b c d e f", "/x  a", "/x a  b", "/x a ", "/x a b ", "/y", "/y a", "//x", "/ x", "/xa", "/X a", "/x \u00e9 \ud83d\ude00"};
        StringJoiner runs = list();
        for(String prefix : new String[]{"/", "", "/x"}){
            for(String p : params){
                CommandHandler h = new CommandHandler(prefix);
                List<String> log = new ArrayList<>();
                try{
                    h.<Object>register("x", p, "d", (args, extra) -> {
                        StringJoiner j = inline();
                        for(String a : args) j.add(str(a));
                        log.add("[" + j + ", " + str((String)extra) + "]");
                    });
                }catch(IllegalArgumentException e){
                    continue;
                }
                for(String message : messages){
                    log.clear();
                    String result = attempt(() -> {
                        CommandHandler.CommandResponse res = h.handleMessage(message, "extra");
                        return "[" + str(res.type.name()) + ", " + (res.command != null) + ", " + str(res.runCommand) + "]";
                    });
                    runs.add("{\"prefix\": " + str(prefix) + ", \"params\": " + str(p) + ", \"message\": " + str(message) + ", " + result + ", \"ran\": [" + String.join(", ", log) + "]}");
                }
            }
        }
        return "{\"commands\": " + commands + ",\n\"runs\": " + runs + "}";
    }

    // arc.util.Timer

    /**
     * Scripts over one Timer: tasks scheduled, cancelled and delayed, and updates at made-up times, since the timer's
     * own clock is the system's. Each task's times are set as if it had been scheduled at the script's time.
     */
    static String timer() throws Exception{
        arc.Files filesBefore = Core.files;
        List<Integer> posted = new ArrayList<>();
        Map<Runnable, Integer> ids = new IdentityHashMap<>();
        Core.app = new MockApplication(){
            @Override
            public boolean isDesktop(){
                return true;
            }

            @Override
            public void post(Runnable r){
                if(ids.containsKey(r)) posted.add(ids.get(r));
            }
        };
        Core.files = new MockFiles();
        Field execute = field(Timer.Task.class, "executeTimeMillis"), interval = field(Timer.Task.class, "intervalMillis"), repeat = field(Timer.Task.class, "repeatCount");
        Field tasksField = field(Timer.class, "tasks");
        Method update = Timer.class.getDeclaredMethod("update", long.class, long.class);
        update.setAccessible(true);

        StringJoiner scripts = list();
        java.util.Random r = new java.util.Random(5);
        for(int script = 0; script < 40; script++){
            Timer timer = new Timer();
            timer.stop(); // only the script's updates
            List<Timer.Task> tasks = new ArrayList<>();
            long now = 1000;
            StringJoiner steps = list();
            for(int step = 0; step < 40; step++){
                int choice = r.nextInt(10);
                String op;
                String result = "null";
                posted.clear();
                if(choice < 3 || tasks.isEmpty()){
                    int id = tasks.size();
                    Timer.Task task = new Timer.Task(){
                        @Override
                        public void run(){}
                    };
                    ids.put(task, id);
                    tasks.add(task);
                    // hundredths, some of which times 1000 round up to a whole number of milliseconds
                    float delay = r.nextInt(3) == 0 ? r.nextInt(50) / 100f : r.nextFloat() * 0.5f, every = r.nextInt(5) == 0 ? 0 : r.nextFloat() * 0.3f;
                    int count = r.nextInt(5) - 1;
                    timer.scheduleTask(task, delay, every, count);
                    execute.setLong(task, now + (long)(delay * 1000));
                    op = "\"op\": \"schedule\", \"args\": [" + bits(delay) + ", " + bits(every) + ", " + count + "]";
                }else if(choice == 3){
                    int id = r.nextInt(tasks.size());
                    tasks.get(id).cancel();
                    op = "\"op\": \"cancel\", \"args\": [" + id + "]";
                }else if(choice == 4 && r.nextInt(3) == 0){
                    timer.clear();
                    op = "\"op\": \"clear\", \"args\": []";
                }else if(choice == 5){
                    int by = r.nextInt(200);
                    timer.delay(by);
                    op = "\"op\": \"delay\", \"args\": [" + by + "]";
                }else{
                    now += r.nextInt(200);
                    result = Long.toString((Long)update.invoke(timer, now, 5000L));
                    op = "\"op\": \"update\", \"args\": [" + now + "]";
                }
                StringJoiner state = inline();
                for(Timer.Task t : tasks){
                    state.add("[" + t.isScheduled() + ", " + execute.getLong(t) + ", " + interval.getLong(t) + ", " + repeat.getInt(t) + "]");
                }
                StringJoiner order = inline();
                for(Object t : (Seq<?>)tasksField.get(timer)) order.add(ids.get(t).toString());
                steps.add("{" + op + ", \"now\": " + now + ", \"result\": " + result + ", \"posted\": " + posted + ", \"empty\": " + timer.isEmpty()
                    + ", \"tasks\": " + state + ", \"order\": " + order + "}");
            }
            scripts.add(steps.toString());
        }
        Core.files = filesBefore; // ends the timer's thread, which needs the app to do it
        return scripts.toString();
    }

    static String bytes(byte[] b){
        StringBuilder out = new StringBuilder("\"");
        for(byte x : b) out.append(String.format("%02x", x & 0xff));
        return out.append('"').toString();
    }

    // java.util.HashMap

    /** Scripts of puts, removes and clears, and the order the keys iterate in after some of them. */
    static String hashMap(){
        StringJoiner out = list();
        java.util.Random r = new java.util.Random(11);
        for(int script = 0; script < 30; script++){
            HashMap<String, Integer> map = new HashMap<>();
            StringJoiner ops = inline();
            int kinds = 5 + r.nextInt(script < 20 ? 60 : 900), steps = script < 20 ? 60 : 600;
            for(int i = 0; i < steps; i++){
                int kind = r.nextInt(100);
                // "Aa" and "BB" have one hash, so these fill buckets
                int k = r.nextInt(kinds);
                String key = script % 3 == 0 ? "setting-" + k : script % 3 == 1 ? (k % 2 == 0 ? "Aa" : "BB") + (k % 4 < 2 ? "Aa" : "BB") + "k" + k / 4 * 97 : "\u00e9\ud83d\ude00" + k * 31;
                String result;
                if(kind < 75){
                    result = "[\"put\", " + str(key) + ", " + i + ", " + map.put(key, i);
                }else if(kind < 95){
                    result = "[\"remove\", " + str(key) + ", 0, " + map.remove(key);
                }else if(kind < 96){
                    map.clear();
                    result = "[\"clear\", \"\", 0, null";
                }else{
                    result = "[\"get\", " + str(key) + ", 0, " + map.get(key);
                }
                if(i % 20 == 19){
                    StringJoiner keys = inline();
                    for(String s : map.keySet()) keys.add(str(s));
                    result += ", " + keys;
                }
                ops.add(result + "]");
            }
            out.add(ops.toString());
        }
        // ten keys of one hash among a few others: the ninth and the tenth in a bucket each double the table
        for(int script = 0; script < 6; script++){
            List<String> keys = new ArrayList<>(Arrays.asList("one", "setting-17"));
            for(int k = 0; k < 10; k++) keys.add((k % 2 == 0 ? "Aa" : "BB") + (k / 2 % 2 == 0 ? "Aa" : "BB") + (k / 4 % 2 == 0 ? "Aa" : "BB") + (k / 8 == 0 ? "Aa" : "BB"));
            Collections.shuffle(keys, r);
            HashMap<String, Integer> map = new HashMap<>();
            StringJoiner ops = inline();
            for(int i = 0; i < keys.size(); i++){
                map.put(keys.get(i), i);
                StringJoiner order = inline();
                for(String s : map.keySet()) order.add(str(s));
                ops.add("[\"put\", " + str(keys.get(i)) + ", " + i + ", null, " + order + "]");
            }
            out.add(ops.toString());
        }
        return out.toString();
    }

    // java.util.zip.InflaterInputStream

    /** Writes bits, lowest first, as deflate does. */
    static class Bits{
        final ByteArrayOutputStream out = new ByteArrayOutputStream();
        int hold, count;

        void put(int value, int bits){
            for(int i = 0; i < bits; i++){
                hold |= (value >> i & 1) << count++;
                if(count == 8){
                    out.write(hold);
                    hold = count = 0;
                }
            }
        }
    }

    /** Code lengths for some of n symbols: a whole code, or one with a length changed, taken out or put in. */
    static int[] codeLengths(java.util.Random r, int n, int codes, boolean change){
        int[] out = new int[n];
        List<Integer> lengths = new ArrayList<>();
        if(codes == 1) lengths.add(1 + (change ? r.nextInt(3) : 0));
        else if(codes > 1){
            lengths.add(1);
            lengths.add(1);
            while(lengths.size() < codes){
                int at = r.nextInt(lengths.size()), length = lengths.get(at);
                if(length == 15) continue;
                lengths.set(at, length + 1);
                lengths.add(length + 1);
            }
            if(change){
                int at = r.nextInt(lengths.size());
                lengths.set(at, Math.max(0, Math.min(15, lengths.get(at) + r.nextInt(3) - 1)));
            }
        }
        for(int length : lengths){
            int symbol;
            do symbol = r.nextInt(n); while(out[symbol] != 0);
            out[symbol] = length;
        }
        return out;
    }

    /** Dynamic blocks with every sort of code, good and bad, then noise: the bytes before the error, and the error. */
    static String codes(){
        StringJoiner out = list();
        java.util.Random r = new java.util.Random(23);
        for(int i = 0; i < 400; i++){
            Bits b = new Bits();
            b.put(0x78, 8);
            b.put(0x01, 8);
            b.put(1, 1);
            b.put(2, 2);
            int literals = i % 20 == 0 ? 287 + r.nextInt(2) : 257 + r.nextInt(30), distances = i % 20 == 1 ? 31 + r.nextInt(2) : 1 + r.nextInt(30);
            b.put(literals - 257, 5);
            b.put(distances - 1, 5);
            b.put(15, 4);
            // each length 0 to 15 as a code of four bits, and none of the repeats
            int[] order = {16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15};
            for(int symbol : order) b.put(symbol < 16 ? i % 20 == 2 && symbol == 3 ? 5 : i % 20 == 3 && symbol == 3 ? 3 : 4 : 0, 3);
            int[] lit = codeLengths(r, literals, i % 7 == 0 ? r.nextInt(3) : 2 + r.nextInt(20), i % 4 == 0);
            if(i % 9 != 0 && lit[256] == 0){
                // the end of the block takes some symbol's place
                int from;
                do from = r.nextInt(literals); while(lit[from] == 0 && i % 7 != 0);
                lit[256] = lit[from];
                if(from != 256) lit[from] = 0;
            }
            int[] dist = codeLengths(r, distances, Math.min(distances, i % 3 == 0 ? r.nextInt(3) : 2 + r.nextInt(10)), i % 4 == 1);
            for(int length : lit) b.put(Integer.reverse(length) >>> 28, 4);
            for(int length : dist) b.put(Integer.reverse(length) >>> 28, 4);
            for(int j = r.nextInt(12); j > 0; j--) b.put(r.nextInt(), 8);
            b.put(0, 7);
            byte[] data = b.out.toByteArray();
            InflaterInputStream in = new InflaterInputStream(new ByteArrayInputStream(data));
            int count = 0, sum = 0;
            String end = "end";
            try{
                for(int c; (c = in.read()) != -1; count++) sum = sum * 31 + c;
            }catch(IOException e){
                end = e.getClass().getSimpleName() + ": " + e.getMessage();
            }
            out.add("[" + bytes(data) + ", " + count + ", " + sum + ", " + str(end) + "]");
        }
        return out.toString();
    }

    /** Zlib streams, whole, cut short and with a byte changed: how many bytes each read gives, its sum, and the error. */
    static String inflater() throws Exception{
        StringJoiner out = list();
        java.util.Random r = new java.util.Random(17);
        for(int i = 0; i < 260; i++){
            byte[] raw = new byte[i % 5 == 4 ? 700 + r.nextInt(900) : r.nextInt(60)];
            int kinds = 1 + r.nextInt(i % 3 == 0 ? 256 : 6);
            for(int j = 0; j < raw.length; j++) raw[j] = (byte)(97 + r.nextInt(kinds));
            ByteArrayOutputStream bytes = new ByteArrayOutputStream();
            Deflater deflater = new Deflater(r.nextInt(10));
            try(DeflaterOutputStream zlib = new DeflaterOutputStream(bytes, deflater)){
                zlib.write(raw);
            }
            byte[] data = bytes.toByteArray();
            if(i >= 20){
                if(i % 2 == 0) data = Arrays.copyOf(data, i % 4 == 0 ? data.length - 1 - r.nextInt(5) : r.nextInt(data.length));
                else data[i % 4 == 1 ? r.nextInt(data.length) : data.length - 1 - r.nextInt(Math.min(data.length, 9))] ^= (byte)(1 << r.nextInt(8));
            }
            InflaterInputStream in = new InflaterInputStream(new ByteArrayInputStream(data));
            StringJoiner reads = inline();
            int size = 1 + r.nextInt(i % 5 == 4 ? 300 : 12);
            boolean skips = r.nextInt(6) == 0;
            for(int n = 0; n < 2000; n++){
                int ask = r.nextInt(4) == 0 ? 1 + r.nextInt(size) : size;
                int got;
                int sum = 0;
                try{
                    if(skips && data.length <= 512 && n % 2 == 1){
                        got = (int)in.skip(ask);
                        reads.add("[\"skip\", " + ask + ", " + got + ", 0, " + in.available() + "]");
                        continue;
                    }
                    byte[] b = new byte[ask];
                    // it inflates 512 bytes at a time, so one read of a longer stream can give less
                    got = data.length > 512 ? in.readNBytes(b, 0, ask) : in.read(b, 0, ask);
                    if(got == 0) got = -1;
                    for(int j = 0; j < got; j++) sum = sum * 31 + (b[j] & 0xff);
                    reads.add("[\"read\", " + ask + ", " + got + ", " + sum + ", " + in.available() + "]");
                    if(got == -1) break;
                }catch(IOException e){
                    reads.add("[\"" + (skips && data.length <= 512 && n % 2 == 1 ? "skip" : "read") + "\", " + ask + ", " + str(e.getClass().getSimpleName() + ": " + e.getMessage()) + "]");
                    break;
                }
            }
            out.add("{\"data\": " + bytes(data) + ", \"reads\": " + reads + "}");
        }
        return "{\"streams\": " + out + ",\n\"codes\": " + codes() + ",\n\"headers\": " + headers() + "}";
    }

    /** What the first read of a stream of nothing makes of the two bytes it starts with, half of them with a good check. */
    static String headers(){
        StringJoiner out = list();
        java.util.Random r = new java.util.Random(29);
        for(int i = 0; i < 300; i++){
            int first = i < 32 ? i * 8 : i < 64 ? (i - 32) * 16 + 8 : r.nextInt(256), second = r.nextInt(256);
            if(i % 2 == 0 || i < 64) second = second / 32 * 32 + 31 - (first * 256 + second / 32 * 32) % 31;
            byte[] data = {(byte)first, (byte)second, 3, 0, 0, 0, 0, 1};
            String end;
            try{
                end = "" + new InflaterInputStream(new ByteArrayInputStream(data)).read();
            }catch(IOException e){
                end = e.getClass().getSimpleName() + ": " + e.getMessage();
            }
            out.add("[" + bytes(data) + ", " + str(end) + "]");
        }
        return out.toString();
    }

    // java.io.File and arc.files.Fi

    static final String[] PATHS = {"", "/", "//", "///a", "a", "a/", "a//b///c/", "/a", "/a/b.txt", "a.b.c", ".hidden", "a.", ".", "..", "/..", "/../..", "./a", "../a/./b/../c",
        "/a/./b/../../c", "a b", "a\\b\\c.d", "a.b/c", "/a.b/c", "/x/y/z.TAR.gz", "\u00e9t\u00e9/\ud83d\ude00.png", "~/a", "C:/a", "/a/b/", "x.PNG", "x.\u0130", "x.\u00df"};

    static String filePaths(){
        StringJoiner out = list();
        for(String p : PATHS){
            File f = new File(p);
            StringJoiner row = inline();
            row.add(str(p)).add(str(f.getPath())).add(str(f.getName())).add(str(f.getParent())).add(String.valueOf(f.isAbsolute()));
            row.add(f.isAbsolute() ? str(f.getAbsolutePath()) : "null").add(f.isAbsolute() ? attemptBare(() -> str(f.getCanonicalPath())) : "null");
            row.add(Integer.toString(f.hashCode()));
            StringJoiner compare = inline(), children = inline(), fiChildren = inline();
            for(String q : PATHS){
                compare.add(Integer.toString(Integer.signum(f.compareTo(new File(q)))));
                children.add("[" + str(new File(p, q).getPath()) + ", " + str(new File(f, q).getPath()) + "]");
                Fi fi = new Fi(p);
                fiChildren.add("[" + str(fi.child(q).toString()) + ", " + attemptBare(() -> str(fi.sibling(q).toString())) + "]");
            }
            row.add(compare.toString()).add(children.toString()).add(fiChildren.toString());
            Fi fi = new Fi(p), internal = new Fi(p, arc.Files.FileType.internal);
            StringJoiner named = inline();
            for(String s : new String[]{fi.path(), fi.name(), fi.extension(), fi.nameWithoutExtension(), fi.pathWithoutExtension(), fi.parent().toString(), internal.parent().toString(), fi.toString()}) named.add(str(s));
            for(String ext : new String[]{"txt", "PNG", "png", "", "i\u0307", "i", "\u00df", "SS", "gZ"}) named.add(String.valueOf(fi.extEquals(ext)));
            named.add(String.valueOf(fi.equals(new Fi(p + "/")))).add(String.valueOf(fi.equals(internal)));
            out.add(row.add(named.toString()).toString());
        }
        return out.toString();
    }

    static String attemptBare(Attempt f){
        try{
            return f.get();
        }catch(Throwable t){
            return str("!" + t);
        }
    }

    static File root;

    static String clean(String s){
        return s == null ? null : s.replace(root.getPath(), "$");
    }

    /**
     * A file whose folder lists its children by name. Java leaves the order to the disk's, and a copy or a move of a folder
     * that fails partway shows it: in which file its error names, and which copies it leaves. The port's in-memory files list
     * by name.
     */
    static class ByName extends Fi{
        ByName(File file, arc.Files.FileType type){
            super(file, type);
        }

        @Override
        public Fi child(String name){
            Fi child = super.child(name);
            return new ByName(new File(child.path()), child.type());
        }

        @Override
        public Fi[] list(){
            Fi[] list = super.list();
            Arrays.sort(list, Comparator.comparing(Fi::name));
            return list;
        }
    }

    static Fi fi(String type, String path){
        return new ByName(new File(path.startsWith("$") ? root.getPath() + path.substring(1) : path), arc.Files.FileType.valueOf(type));
    }

    static String names(Fi[] list){
        StringJoiner out = new StringJoiner(" ");
        String[] names = new String[list.length];
        for(int i = 0; i < names.length; i++) names[i] = clean(list[i].toString()) + ":" + list[i].type();
        Arrays.sort(names);
        for(String name : names) out.add(name);
        return out.toString();
    }

    /** One call on a file: op, its type, its path, and arguments. What it returned, as text. */
    static String fileOp(String[] op) throws Exception{
        Fi f = fi(op[1], op[2]);
        String a = op.length > 3 ? op[3] : null, b = op.length > 4 ? op[4] : null;
        switch(op[0]){
            case "exists": return f.exists() + " " + f.isDirectory();
            case "length": return f.isDirectory() ? "directory" : Long.toString(f.length());
            case "lastModified": return Boolean.toString(f.lastModified() == 0);
            case "list": return names(f.list());
            case "listSuffix": return names(f.list(a));
            case "listFiles": return names(f.list(file -> file.isFile()));
            case "listNames": return names(f.list((folder, name) -> name.length() == 1 && folder.isDirectory()));
            case "seq": return Integer.toString(f.seq().size);
            case "findAll": return names(f.findAll().toArray(Fi.class));
            case "findSuffix": return names(f.findAll(file -> file.extEquals(a)).toArray(Fi.class));
            case "mkdirs": return Boolean.toString(f.mkdirs());
            case "fileMkdir": return Boolean.toString(f.file().mkdir());
            case "delete": return Boolean.toString(f.delete());
            case "deleteDirectory": return Boolean.toString(f.deleteDirectory());
            case "empty": f.emptyDirectory(); return null;
            case "emptyKeeping": f.emptyDirectory(true); return null;
            case "write": f.writeString(a); return null;
            case "append": f.writeString(a, true); return null;
            case "writeCharset": f.writeString(a, false, b); return null;
            case "writeBytes": f.writeBytes(a.getBytes(StandardCharsets.UTF_8)); return null;
            case "appendBytes": f.writeBytes(a.getBytes(StandardCharsets.UTF_8), true); return null;
            case "writePart": f.writeBytes(a.getBytes(StandardCharsets.UTF_8), 1, Integer.parseInt(b), true); return null;
            case "writeStream": f.write(new ByteArrayInputStream(a.getBytes(StandardCharsets.UTF_8)), b != null); return null;
            case "read": return f.readString();
            case "readCharset": return f.readString(a);
            case "readBytes": return new String(f.readBytes(), StandardCharsets.ISO_8859_1);
            case "readPart":{
                byte[] into = new byte[12];
                int n = f.readBytes(into, Integer.parseInt(a), Integer.parseInt(b));
                return n + ":" + new String(into, StandardCharsets.ISO_8859_1);
            }
            case "readLine": return f.reader(16).readLine();
            case "copyTo": f.copyTo(fi(a, b)); return null;
            case "copyFilesTo": f.copyFilesTo(fi(a, b)); return null;
            case "moveTo": f.moveTo(fi(a, b)); return null;
            case "rename": return Boolean.toString(f.file().renameTo(fi(a, b).file()));
            case "deflate":{
                try(Writes w = f.writesDeflate()){
                    w.str(a);
                    w.i(7);
                }
                try(Reads r = f.readsDeflate()){
                    return r.str() + r.i() + " " + f.length();
                }
            }
            case "writes":{
                try(Writes w = f.writes()){
                    w.i(3);
                }
                try(Writes w = f.writes(true)){
                    w.s(4);
                }
                try(Reads r = f.reads()){
                    return r.i() + " " + r.s() + " " + f.length();
                }
            }
            case "sha256": return f.sha256().length + ":" + (f.sha256()[0] & 0xff);
            default: throw new IllegalStateException(op[0]);
        }
    }

    static String fileScript(List<String[]> ops) throws Exception{
        root = java.nio.file.Files.createTempDirectory("arcfiles").toFile();
        StringJoiner out = list();
        for(String[] op : ops){
            String result;
            try{
                result = str(clean(fileOp(op)));
            }catch(Throwable t){
                result = str("!" + clean(t.toString()));
            }
            StringJoiner row = inline();
            for(String s : op) row.add(str(s));
            out.add("[" + row + ", " + result + "]");
        }
        out.add("[[\"findAll\", \"absolute\", \"$\"], " + str(names(new Fi(root).findAll().toArray(Fi.class))) + "]");
        new Fi(root).deleteDirectory();
        return out.toString();
    }

    static List<String[]> ops(String... lines){
        List<String[]> out = new ArrayList<>();
        for(String line : lines) out.add(line.split("\\|", -1));
        return out;
    }

    static String files() throws Exception{
        StringJoiner scripts = list();
        arc.Files before = Core.files;
        Core.files = new MockFiles(){
            @Override
            public String getExternalStoragePath(){
                return root.getPath() + "/external/";
            }
        };
        scripts.add(fileScript(ops(
            "exists|absolute|$/none", "length|absolute|$/none", "lastModified|absolute|$/none", "list|absolute|$/none", "read|absolute|$/none", "delete|absolute|$/none", "deleteDirectory|absolute|$/none",
            "write|absolute|$/a/b/c.txt|h\u00e9llo \ud83d\ude00\nline", "read|absolute|$/a/b/c.txt", "length|absolute|$/a/b/c.txt", "append|absolute|$/a/b/c.txt|!", "readBytes|absolute|$/a/b/c.txt",
            "readLine|absolute|$/a/b/c.txt", "readPart|absolute|$/a/b/c.txt|0|12", "readPart|absolute|$/a/b/c.txt|2|10", "readPart|absolute|$/a/b/c.txt|3|4", "readPart|absolute|$/a/b/c.txt|11|9",
            "lastModified|absolute|$/a/b/c.txt", "write|absolute|$/a/b/c.txt|short", "read|absolute|$/a/b/c.txt", "sha256|absolute|$/a/b/c.txt",
            "write|absolute|$/a/b|x", "append|absolute|$/a/b|x", "read|absolute|$/a/b", "write|absolute|$/a/b/c.txt/d|x", "read|absolute|$/a/b/c.txt/d", "mkdirs|absolute|$/a/b/c.txt/d", "exists|absolute|$/a/b/c.txt/d", "read|absolute|$/a/b/x/d", "writeBytes|absolute|$/a/b|x",
            "delete|absolute|$/a", "delete|absolute|$/a/b", "exists|absolute|$/a/b/../b/./c.txt", "mkdirs|absolute|$/d/e", "mkdirs|absolute|$/d/e", "fileMkdir|absolute|$/f/g", "fileMkdir|absolute|$/f", "mkdirs|absolute|$/h/../i/j", "exists|absolute|$/h",
            "listSuffix|absolute|$/a/b|.txt", "listSuffix|absolute|$/a/b|", "listSuffix|absolute|$/a/b|.png", "list|absolute|$", "listFiles|absolute|$/a/b", "listNames|absolute|$/a", "seq|absolute|$", "findAll|absolute|$", "findSuffix|absolute|$|TXT", "findAll|absolute|$/a/b/c.txt", "findAll|absolute|$/none",
            "deleteDirectory|absolute|$/a", "exists|absolute|$/a", "exists|absolute|")));
        scripts.add(fileScript(ops(
            // copies and moves of each kind of thing onto each other
            "write|absolute|$/f|file", "write|absolute|$/g|other", "write|absolute|$/d/x|dx", "write|absolute|$/d/s/y|dsy", "mkdirs|absolute|$/e", "mkdirs|absolute|$/d/empty",
            "copyTo|absolute|$/f|absolute|$/g", "read|absolute|$/g", "copyTo|absolute|$/f|absolute|$/e", "copyTo|absolute|$/f|absolute|$/n/m/f2", "copyTo|absolute|$/d|absolute|$/f", "copyTo|absolute|$/d|absolute|$/e", "copyTo|absolute|$/d|absolute|$/new/d2", "copyTo|absolute|$/none|absolute|$/g", "read|absolute|$/g", "copyTo|absolute|$/f|absolute|$/f", "read|absolute|$/f",
            "write|absolute|$/f|again", "copyFilesTo|absolute|$/d|absolute|$/c", "copyFilesTo|absolute|$/f|absolute|$/c", "copyFilesTo|absolute|$/d|absolute|$/f", "copyFilesTo|absolute|$/d|absolute|$/c", "copyTo|absolute|$/d|absolute|$/f/x",
            "findAll|absolute|$", "moveTo|absolute|$/f|absolute|$/m1", "moveTo|absolute|$/m1|absolute|$/e", "moveTo|absolute|$/d|absolute|$/d9", "moveTo|absolute|$/d9|absolute|$/e", "exists|absolute|$/d9", "moveTo|absolute|$/none|absolute|$/zz", "moveTo|absolute|$/g|absolute|$/q/r/s", "exists|absolute|$/g",
            "mkdirs|absolute|$/k", "rename|absolute|$/k|absolute|$/e", "rename|absolute|$/k|absolute|$/l", "rename|absolute|$/l|absolute|$/l", "rename|absolute|$/l|absolute|$/l/in", "rename|absolute|$/c|absolute|$/l", "rename|absolute|$/e/m1|absolute|$/l", "rename|absolute|$/l|absolute|$/e/m1", "rename|absolute|$/l|absolute|$/nope/x", "rename|absolute|$/nope|absolute|$/x", "findAll|absolute|$",
            "emptyKeeping|absolute|$/e", "findAll|absolute|$/e", "exists|absolute|$/e/d9/s", "exists|absolute|$/e/d/s", "empty|absolute|$/e", "list|absolute|$/e", "empty|absolute|$/none", "empty|absolute|$/l/x", "deleteDirectory|absolute|$/l")));
        scripts.add(fileScript(ops(
            // the other types
            "write|external|a/b|ext", "read|external|a/b", "exists|external|a", "list|external|a", "read|absolute|$/external/a/b", "moveTo|external|a/b|external|c", "list|external|", "copyTo|external|c|absolute|$/abs", "read|absolute|$/abs", "delete|external|c", "length|external|none", "read|external|none",
            "write|local|$/loc|local", "read|local|$/loc", "exists|local|$/loc", "read|local|$/none", "exists|local|$/none", "moveTo|local|$/loc|local|$/loc2", "exists|local|$/loc", "mkdirs|local|$/ld", "moveTo|local|$/ld|absolute|$/ld2", "exists|local|$/ld", "delete|local|$/loc2",
            "read|internal|$/abs", "length|internal|$/abs", "exists|internal|$/abs", "exists|internal|$/none", "read|internal|$/none", "length|internal|$/none", "list|internal|$", "list|internal|$/abs", "write|internal|$/abs|x", "writeBytes|internal|$/abs|x", "mkdirs|internal|$/x", "delete|internal|$/abs", "deleteDirectory|internal|$/abs", "empty|internal|$/abs", "emptyKeeping|internal|$/abs", "moveTo|internal|$/abs|absolute|$/x", "copyTo|internal|$/abs|absolute|$/x", "copyTo|absolute|$/abs|internal|$/x", "writeStream|internal|$/x|x",
            "exists|classpath|arc/Core.class", "exists|classpath|arc/none", "read|classpath|arc/none", "length|classpath|arc/none", "list|classpath|arc", "listSuffix|classpath|arc|x", "write|classpath|x|x", "mkdirs|classpath|x", "delete|classpath|x", "deleteDirectory|classpath|x", "empty|classpath|x", "moveTo|classpath|x|absolute|$/x", "lastModified|classpath|arc/none", "exists|internal|arc/Core.class", "copyTo|classpath|arc/none|absolute|$/x", "exists|absolute|$/x", "exists|local|arc/Core.class",
            // bytes and charsets
            "writeCharset|absolute|$/t|\u00e9\u4e2d\ud83d\ude00x|ISO-8859-1", "readBytes|absolute|$/t", "readCharset|absolute|$/t|ISO-8859-1", "read|absolute|$/t", "writeCharset|absolute|$/t|\u00e9\u4e2d\ud83d\ude00x|US-ASCII", "readBytes|absolute|$/t", "writeCharset|absolute|$/t|\u00e9\u4e2d\ud83d\ude00x|UTF-8", "readBytes|absolute|$/t",
            "writeCharset|absolute|$/t|a\ud83dz\ude00|UTF-8", "readBytes|absolute|$/t", "writeCharset|absolute|$/t|z\ud83d|UTF-8", "readBytes|absolute|$/t", "writeCharset|absolute|$/t|z\ud83d|latin1", "readBytes|absolute|$/t", "writeCharset|absolute|$/t|~\u007f\u0080\u00ff\u0100|latin1", "readBytes|absolute|$/t", "writeCharset|absolute|$/t|~\u007f\u0080\u00ff\u0100|ascii", "readBytes|absolute|$/t", "writeCharset|absolute|$/t|z|nope", "exists|absolute|$/t", "length|absolute|$/t", "readCharset|absolute|$/t|nope",
            "writePart|absolute|$/p|abcdef|3", "writePart|absolute|$/p|abcdef|9", "read|absolute|$/p", "appendBytes|absolute|$/p|zz", "writeStream|absolute|$/p|stream", "read|absolute|$/p", "writeStream|absolute|$/p|more|append", "read|absolute|$/p", "writeStream|absolute|$|x", "deflate|absolute|$/z|text", "writes|absolute|$/w")));
        // random scripts over few names, so they meet
        java.util.Random r = new java.util.Random(5);
        String[] names = {"a", "b", "a/b", "a/c", "b/a", "b/b/c", "c", "a/b/c", "c/a.txt", "b/a.txt"};
        String[] calls = {"exists", "length", "list", "findAll", "mkdirs", "fileMkdir", "delete", "deleteDirectory", "empty", "emptyKeeping", "write", "write", "write", "append", "read", "copyTo", "copyTo", "copyFilesTo", "moveTo", "moveTo", "rename", "listNames"};
        for(int script = 0; script < 60; script++){
            List<String[]> ops = new ArrayList<>();
            for(int i = 0; i < 40; i++){
                String call = calls[r.nextInt(calls.length)], path = "$/" + names[r.nextInt(names.length)], type = r.nextInt(5) == 0 ? "local" : "absolute";
                switch(call){
                    case "write": case "append": ops.add(new String[]{call, type, path, "t" + i}); break;
                    case "copyTo": case "copyFilesTo": case "moveTo": case "rename":
                        String to;
                        // into itself, Java copies until its stack ends
                        do to = "$/" + names[r.nextInt(names.length)]; while(to.startsWith(path) || path.startsWith(to));
                        ops.add(new String[]{call, type, path, "absolute", to});
                        break;
                    default: ops.add(new String[]{call, type, path});
                }
            }
            scripts.add(fileScript(ops));
        }
        Core.files = before;
        return "{\"paths\": " + filePaths() + ",\n\"scripts\": " + scripts + "}";
    }

    // arc.files.ZipFi

    static byte[] zip(java.util.Random r, String... names) throws Exception{
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        ZipOutputStream zip = new ZipOutputStream(bytes);
        for(String name : names){
            byte[] content = new byte[name.endsWith("/") ? 0 : r.nextInt(3) == 0 ? 0 : r.nextInt(400)];
            for(int i = 0; i < content.length; i++) content[i] = (byte)(97 + r.nextInt(3));
            ZipEntry e = new ZipEntry(name);
            e.setTime(1000000000000L);
            if(r.nextInt(3) == 0){
                e.setMethod(ZipEntry.STORED);
                e.setSize(content.length);
                CRC32 crc = new CRC32();
                crc.update(content);
                e.setCrc(crc.getValue());
            }
            if(r.nextInt(4) == 0) e.setComment("comment");
            zip.putNextEntry(e);
            zip.write(content);
            zip.closeEntry();
        }
        if(r.nextInt(2) == 0) zip.setComment("a zip");
        zip.close();
        return bytes.toByteArray();
    }

    static String zipDump(byte[] data) throws Exception{
        Fi file = Fi.tempFile("arczip");
        file.writeBytes(data);
        root = file.file();
        try{
            ZipFi zip = new ZipFi(file);
            StringJoiner all = inline();
            Seq<Fi> todo = Seq.with((Fi)zip);
            int guard = 0;
            for(int i = 0; i < todo.size && guard++ < 200; i++){
                Fi f = todo.get(i);
                StringJoiner children = inline();
                for(Fi child : f.list()){
                    children.add(str(child.path()));
                    if(!todo.contains(child, true)) todo.add(child);
                }
                Fi parent = f.parent();
                all.add("[" + str(f.path()) + ", " + str(f.name()) + ", " + str(f.toString()) + ", " + str(f.extension()) + ", " + f.isDirectory() + ", " + f.length() + ", " + (parent == null ? "null" : str(parent.path())) + ", "
                    + children + ", " + attemptBare(() -> str(f.readString())) + "]");
            }
            Fi found = zip.child("a.txt"), none = zip.child("nothing");
            String rest = str(found.path()) + ", " + found.exists() + ", " + str(none.path()) + ", " + none.exists() + ", " + zip.findAll().size + ", " + zip.delete();
            return "\"files\": " + all + ", \"rest\": [" + rest + "]";
        }catch(Throwable t){
            return "\"error\": " + str(t.toString().replace(root.getPath(), "$"));
        }finally{
            file.delete();
        }
    }

    static String zips() throws Exception{
        java.util.Random r = new java.util.Random(3);
        StringJoiner out = list();
        List<byte[]> datas = new ArrayList<>(Arrays.asList(
            zip(r, "a.txt"), zip(r, "a.txt", "d/", "d/b.txt", "d/e/f/g.png", "h/i"), zip(r, "x/a.txt", "x/y/b", "x/y/c", "z"),
            zip(r, "/", "/a.txt", "/d/b"), zip(r, "\u00e9/\ud83d\ude00.txt", "\u00e9/n"), zip(r, "ab/c", "a/b", "abc", "a/bc/d", "a/b/"), zip(r, "d\\w\\a.txt", "d/w/b"), zip(r, "p//q.txt", "p/r", "/", "//s"), zip(r)));
        for(int i = 0; i < 25; i++){
            Set<String> names = new LinkedHashSet<>();
            int count = 1 + r.nextInt(14);
            for(int j = 0; j < count; j++){
                StringBuilder name = new StringBuilder();
                for(int depth = r.nextInt(4); depth > 0; depth--) name.append("pqr".charAt(r.nextInt(3))).append('/');
                if(name.length() == 0 || r.nextInt(5) != 0) name.append("file").append(r.nextInt(6)).append(r.nextBoolean() ? ".txt" : "");
                names.add(name.toString());
            }
            datas.add(zip(r, names.toArray(new String[0])));
        }
        byte[] good = datas.get(1);
        // something before the zip, cut short, and a byte changed here and there
        byte[] shifted = new byte[good.length + 9];
        System.arraycopy(good, 0, shifted, 9, good.length);
        datas.add(shifted);
        datas.add(new byte[0]);
        datas.add(new byte[]{1, 2, 3});
        datas.add(Arrays.copyOf(good, good.length - 1));
        datas.add(Arrays.copyOfRange(good, 4, good.length));
        int end = good.length - 22;
        while(!(good[end] == 'P' && good[end + 1] == 'K' && good[end + 2] == 5 && good[end + 3] == 6)) end--;
        int cen = (good[end + 16] & 0xff) | (good[end + 17] & 0xff) << 8;
        int[][] changes = {{end + 12, 1}, {end + 12, 200}, {end + 14, 9}, {end + 16, 255}, {end + 18, 9}, {cen, 0}, {cen + 8, 9}, {cen + 10, 5}, {cen + 28, 255}, {cen + 29, 9}, {0, 0}, {cen + 30, 1}, {cen + 42, 1}};
        // the directory has five bytes too many
        byte[] longer = new byte[good.length + 5];
        System.arraycopy(good, 0, longer, 0, end);
        System.arraycopy(good, end, longer, end + 5, good.length - end);
        longer[end + 5 + 12] += 5;
        datas.add(longer);
        // a comment that looks like the end record
        byte[] comment = {'P', 'K', 5, 6, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 2, 3};
        byte[] commented = Arrays.copyOf(good, end + 22 + comment.length);
        System.arraycopy(comment, 0, commented, end + 22, comment.length);
        commented[end + 20] = (byte)comment.length;
        commented[end + 21] = 0;
        datas.add(commented);
        for(int[] change : changes){
            byte[] bad = good.clone();
            bad[change[0]] = (byte)change[1];
            datas.add(bad);
        }
        for(byte[] data : datas) out.add("{\"zip\": " + bytes(data) + ", " + zipDump(data) + "}");
        return out.toString();
    }

    // arc.Settings

    static String value(Object v){
        if(v == null) return "null";
        if(v instanceof String) return "[\"String\", " + str((String)v) + "]";
        if(v instanceof byte[]) return "[\"byte[]\", " + bytes((byte[])v) + "]";
        if(v instanceof Float) return "[\"Float\", " + bits((Float)v) + "]";
        if(v instanceof Long) return "[\"Long\", " + str(String.format("%016x", (Long)v)) + "]";
        return "[" + str(v.getClass().getSimpleName()) + ", " + v + "]";
    }

    static String settingsDump(Settings s){
        StringJoiner out = inline();
        for(String key : s.keys()) out.add("[" + str(key) + ", " + value(s.get(key, null)) + "]");
        return out.toString();
    }

    /** What loading `base`, and a backup if there is one, leaves: the values, the errors handled and the files. */
    static String settingsLoad(byte[] base, byte[] backup, byte[] older) throws Exception{
        Fi folder = Fi.tempDirectory("arcsettings");
        root = folder.file();
        Settings s = new Settings();
        s.setDataDirectory(folder);
        if(base != null) s.getSettingsFile().writeBytes(base);
        if(older != null){
            s.getBackupFolder().child("1.bin").writeBytes(older);
            s.getBackupFolder().child("1.bin").file().setLastModified(1000000000000L);
        }
        if(backup != null){
            s.getBackupSettingsFile().writeBytes(backup);
            s.getBackupSettingsFile().file().setLastModified(1100000000000L);
        }
        StringJoiner errors = inline();
        s.setErrorHandler(e -> errors.add(str(clean(e.toString()))));
        s.load();
        String after = settingsDump(s);
        String base2 = s.getSettingsFile().exists() ? bytes(s.getSettingsFile().readBytes()) : "null";
        String result = "{\"base\": " + (base == null ? "null" : bytes(base)) + ", \"backup\": " + (backup == null ? "null" : bytes(backup)) + ", \"older\": " + (older == null ? "null" : bytes(older))
            + ", \"values\": " + after + ", \"errors\": " + errors + ", \"after\": " + base2 + ", \"backed\": " + s.getBackupSettingsFile().exists() + "}";
        folder.deleteDirectory();
        return result;
    }

    static byte[] single(String s, Settings t) throws Exception{
        Fi folder = Fi.tempDirectory("arcsettings");
        t.setDataDirectory(folder);
        t.load();
        t.put(s, s);
        t.forceSave();
        byte[] out = t.getSettingsFile().readBytes();
        folder.deleteDirectory();
        return out;
    }

    static String settings() throws Exception{
        arc.util.Log.LogHandler log = Log.logger;
        Log.logger = (level, text) -> {};
        StringJoiner saves = list(), loads = list();
        java.util.Random r = new java.util.Random(21);
        List<byte[]> saved = new ArrayList<>();
        for(int i = 0; i < 24; i++){
            Fi folder = Fi.tempDirectory("arcsettings");
            Settings s = new Settings();
            s.setDataDirectory(folder);
            s.setCompressed(i % 4 == 3);
            s.load();
            StringJoiner puts = inline();
            int count = i == 0 ? 0 : 1 + r.nextInt(i * 5);
            for(int j = 0; j < count; j++){
                String key = (r.nextBoolean() ? "keybind-" : "s\u00e9t.") + r.nextInt(80);
                Object v;
                switch(r.nextInt(7)){
                    case 0: v = r.nextBoolean(); break;
                    case 1: v = r.nextInt(); break;
                    case 2: v = r.nextInt(10); break;
                    case 3: v = r.nextLong() >> r.nextInt(60); break;
                    case 4: v = r.nextBoolean() ? (float)r.nextInt(5) : r.nextFloat() * 1000; break;
                    case 5: v = "text \ud83d\ude00\u0000" + r.nextInt(); break;
                    default:{
                        byte[] b = new byte[r.nextInt(6)];
                        r.nextBytes(b);
                        v = b;
                    }
                }
                if(r.nextInt(8) == 0){
                    s.remove(key);
                    puts.add("[" + str(key) + ", null]");
                }else{
                    s.put(key, v);
                    puts.add("[" + str(key) + ", " + value(v) + "]");
                }
            }
            s.forceSave();
            byte[] data = s.getSettingsFile().readBytes();
            saved.add(data);
            saves.add("{\"compressed\": " + (i % 4 == 3) + ", \"puts\": " + puts + ", \"keys\": " + settingsDump(s) + ", \"data\": " + bytes(data) + "}");
            folder.deleteDirectory();
        }
        byte[] good = saved.get(6), packed = saved.get(7), other = single("other", new Settings()), third = single("third", new Settings());
        loads.add(settingsLoad(null, null, null));
        loads.add(settingsLoad(good, null, null));
        loads.add(settingsLoad(packed, null, null));
        loads.add(settingsLoad(good, other, third));
        loads.add(settingsLoad(null, other, null));
        loads.add(settingsLoad(null, null, third));
        loads.add(settingsLoad(new byte[0], other, third));
        loads.add(settingsLoad(new byte[0], new byte[]{0, 0, 0, 0}, third));
        loads.add(settingsLoad(new byte[0], new byte[]{0}, null));
        loads.add(settingsLoad(new byte[]{0, 0, 0, 0, 0, 0, 0}, null, null));
        loads.add(settingsLoad(Arrays.copyOf(other, other.length - 2), third, null));
        loads.add(settingsLoad(Arrays.copyOf(good, good.length + 1), third, null));
        loads.add(settingsLoad(Arrays.copyOf(good, good.length - 1), third, null));
        loads.add(settingsLoad(Arrays.copyOf(packed, packed.length / 2), third, null));
        // each bad file by itself, for its error
        StringJoiner bad = list();
        List<byte[]> bads = new ArrayList<>(Arrays.asList(new byte[0], new byte[]{0}, new byte[]{0x78, (byte)0x9c}, new byte[]{0x78, 0x01, 1, 2, 3}, new byte[]{0, 0, 0, 0}, new byte[]{-1, -1, -1, -1},
            new byte[]{0, 0, 0, 1}, new byte[]{0, 0, 0, 1, 0, 1, 'a'}, new byte[]{0, 0, 0, 1, 0, 1, 'a', 9}, new byte[]{0, 0, 0, 1, 0, 1, 'a', 5, -1, -1, -1, -1}, new byte[]{0, 0, 0, 1, 0, 1, 'a', 5, 0, 0, 0, 3, 1},
            new byte[]{0, 0, 0, 1, 0, 1, 'a', 0, 1, 7}, new byte[]{0, 0, 0, 1, 0, 1, 'a', 0, 2}, new byte[]{0, 0, 0, 1, 0, 1, (byte)0xff, 0, 2}, Arrays.copyOf(packed, packed.length - 1), Arrays.copyOf(packed, packed.length - 5)));
        for(byte[] data : bads){
            Fi file = Fi.tempFile("arcsettings");
            file.writeBytes(data);
            Settings s = new Settings();
            String error;
            try{
                s.loadValues(file);
                error = "null";
            }catch(Throwable t){
                error = str(t.toString());
            }
            bad.add("[" + bytes(data) + ", " + error + ", " + settingsDump(s) + "]");
            file.delete();
        }
        Log.logger = log;
        return "{\"saves\": " + saves + ",\n\"loads\": " + loads + ",\n\"bad\": " + bad + "}";
    }

    // arc.assets

    static StringBuilder assetLog = new StringBuilder();

    static void logAsset(String text){
        assetLog.append(text).append(";");
    }

    static class Asset{
        final String name;
        Asset(String name){ this.name = name; }
        @Override public String toString(){ return name; }
    }

    static class AssetA extends Asset implements Disposable{
        AssetA(String name){ super(name); }
        @Override public void dispose(){ logAsset("dispose " + name); }
    }

    static class AssetB extends Asset implements Disposable{
        AssetB(String name){ super(name); }
        @Override public void dispose(){ logAsset("dispose " + name); }
    }

    /** Not disposable. */
    static class AssetC extends Asset{
        AssetC(String name){ super(name); }
    }

    /** No loader. */
    static class AssetD extends Asset{
        AssetD(String name){ super(name); }
    }

    static class AssetR{
    }

    static class AssetL implements Loadable{
        AssetScript script;
        @Override public void loadAsync(){ logAsset("loadable async"); script.fail("AssetL", 1); }
        @Override public void loadSync(){ logAsset("loadable sync"); script.fail("AssetL", 2); }
        @Override public Seq<AssetDescriptor> getDependencies(){ return script.dependencies("AssetL"); }
        @Override public String toString(){ return "loadable"; }
    }

    static final Class<?>[] assetTypes = {AssetA.class, AssetB.class, AssetC.class, AssetD.class, AssetR.class, AssetL.class};
    static final String[] assetNames = {"a", "b.x", "c", "d\\e", "f.x", "g.y.x", "h", "i"};

    /** What a script's loaders do: the dependencies of each name, and the names that fail, at which step. */
    static class AssetScript{
        final Map<String, String[][]> deps = new TreeMap<>();
        final Map<String, Integer> fails = new TreeMap<>();
        final AssetManager manager = new AssetManager(name -> {
            logAsset("resolve " + name);
            return new Fi(name);
        }, false);

        void fail(String name, int step){
            if(fails.getOrDefault(name, -1) == step) throw new ArcRuntimeException("fail " + step + " " + name);
        }

        @SuppressWarnings({"unchecked", "rawtypes"})
        Seq<AssetDescriptor> dependencies(String name){
            logAsset("deps " + name);
            fail(name, 0);
            String[][] list = deps.get(name);
            if(list == null) return null;
            Seq<AssetDescriptor> out = new Seq<>(list.length % 2 == 0, 2);
            for(String[] dep : list) out.add(new AssetDescriptor(dep[0], assetTypes[Integer.parseInt(dep[1])]));
            return out;
        }

        static Asset make(int type, String name){
            return type == 0 ? new AssetA(name) : type == 1 ? new AssetB(name) : new AssetC(name);
        }

        @SuppressWarnings({"unchecked", "rawtypes"})
        AssetLoader sync(int type, String tag){
            return new SynchronousAssetLoader(manager.getFileHandleResolver()){
                @Override public Object load(AssetManager m, String fileName, Fi file, AssetLoaderParameters parameter){
                    logAsset(tag + " load " + fileName + " " + file.path());
                    fail(fileName, 1);
                    return make(type, fileName);
                }
                @Override public Seq<AssetDescriptor> getDependencies(String fileName, Fi file, AssetLoaderParameters parameter){
                    return dependencies(fileName);
                }
            };
        }

        @SuppressWarnings({"unchecked", "rawtypes"})
        AssetLoader async(int type, String tag){
            return new AsynchronousAssetLoader(manager.getFileHandleResolver()){
                @Override public void loadAsync(AssetManager m, String fileName, Fi file, AssetLoaderParameters parameter){
                    logAsset(tag + " async " + fileName + " " + file.path());
                    fail(fileName, 1);
                }
                @Override public Object loadSync(AssetManager m, String fileName, Fi file, AssetLoaderParameters parameter){
                    logAsset(tag + " sync " + fileName);
                    fail(fileName, 2);
                    return make(type, fileName);
                }
                @Override public Seq<AssetDescriptor> getDependencies(String fileName, Fi file, AssetLoaderParameters parameter){
                    return dependencies(fileName);
                }
            };
        }

        /** The port's executors run a task where it's submitted. */
        @SuppressWarnings({"unchecked", "rawtypes"})
        AssetScript() throws Exception{
            Field f = field(AssetManager.class, "executor");
            ((ExecutorService)f.get(manager)).shutdown();
            f.set(manager, new AbstractExecutorService(){
                boolean down;
                @Override public void execute(Runnable r){ r.run(); }
                @Override public void shutdown(){ down = true; }
                @Override public List<Runnable> shutdownNow(){ down = true; return new ArrayList<>(); }
                @Override public boolean isShutdown(){ return down; }
                @Override public boolean isTerminated(){ return down; }
                @Override public boolean awaitTermination(long time, TimeUnit unit){ return down; }
            });
            manager.setLoader((Class)AssetA.class, sync(0, "A"));
            manager.setLoader((Class)AssetB.class, async(1, "B"));
            manager.setLoader((Class)AssetC.class, ".x", async(2, "Cx"));
            manager.setLoader((Class)AssetC.class, sync(2, "C"));
            manager.setLoader((Class)AssetC.class, ".y.x", sync(2, "Cyx"));
        }
    }

    /** An exception and its causes. Java's text for a null pointer isn't Luau's. */
    static String causes(Throwable t){
        StringBuilder b = new StringBuilder();
        for(Throwable at = t; at != null; at = at.getCause()){
            if(b.length() > 0) b.append(" < ");
            b.append(at.toString().replaceAll("java\\.lang\\.NullPointerException.*", "NPE"));
        }
        return b.toString();
    }

    static AssetDescriptor<?> hook(AssetDescriptor<?> desc, boolean errored){
        desc.loaded = t -> logAsset("loaded " + (t instanceof CustomLoader ? "loader" : t));
        if(errored) desc.errored = t -> logAsset("errored " + causes(t));
        return desc;
    }

    @SuppressWarnings({"unchecked", "rawtypes"})
    static Object assetOp(AssetScript s, AssetL loadable, String op, String name, int type, int n) throws Exception{
        AssetManager m = s.manager;
        Class t = assetTypes[type];
        switch(op){
            case "load": return hook(m.load(name, t), n == 1).toString();
            case "loadParams": return hook(m.load(name, t, new AssetLoaderParameters((am, file, c) -> logAsset("callback " + file + " " + c.getSimpleName() + " " + (am == m)))), n == 1).toString();
            case "loadDesc": return hook(m.load(new AssetDescriptor(new Fi(name), t)), n == 1).toString();
            case "loadable": return hook(m.load(loadable), n == 1).toString();
            case "loadRun": return hook(m.loadRun(name, AssetR.class, () -> logAsset("run async"), () -> logAsset("run sync")), n == 1).toString().replaceAll("Asset[RL]@.*", "");
            case "update": return m.update();
            case "finish": m.finishLoading(); return null;
            case "finishAsset": m.finishLoadingAsset(name); return null;
            case "unload": m.unload(name); return null;
            case "contains": return m.contains(name);
            case "containsType": return m.contains(name, t);
            case "isLoaded": return m.isLoaded(name);
            case "isLoadedType": return m.isLoaded(name, t);
            case "get": return m.get(name).toString().replaceAll(".*CustomLoader.*|.*AssetManager.*", "loader");
            case "getType": return m.get(name, t).toString().replaceAll(".*AssetManager.*", "loader");
            case "getOrNull": return String.valueOf(m.getOrNull(name, t)).replaceAll(".*AssetManager.*", "loader");
            case "getAll": return m.getAll(t, new Seq<>()).toString().replaceAll("[^\\[ ]*AssetManager[^\\], ]*", "loader");
            case "entries": return m.getAllEntries(t, new Seq<>()).toString().replaceAll("[^=]*AssetManager[^\\], ]*", "loader");
            case "fileNameOf":{
                Object asset = m.getOrNull(name, t);
                return asset == null ? null : m.getAssetFileName(asset) + " " + m.containsAsset(asset);
            }
            case "getLoader": return m.getLoader(t, name) == null ? "none" : m.getLoader(t) == m.getLoader(t, name) ? "default" : "suffix";
            case "refs": return m.getReferenceCount(name);
            case "setRefs": m.setReferenceCount(name, n); return null;
            case "dependencies": return String.valueOf(m.getDependencies(name));
            case "assetType": return m.getAssetType(name) == null ? null : m.getAssetType(name).getSimpleName();
            case "add": m.addAsset(name, t, AssetScript.make(type, "added " + name)); return null;
            case "listener": m.setErrorListener(n == 1 ? (d, e) -> logAsset("listener " + d + " " + causes(e)) : null); return null;
            case "clear": m.clear(); return null;
            case "dispose": m.dispose(); return null;
            default: throw new IllegalStateException(op);
        }
    }

    static String assets() throws Exception{
        arc.Files before = Core.files;
        Core.files = new MockFiles();
        java.util.Random r = new java.util.Random(81);
        String[] reads = {"contains", "containsType", "isLoaded", "isLoadedType", "get", "getType", "getOrNull", "getAll", "entries", "fileNameOf", "getLoader", "refs", "dependencies", "assetType"};
        StringJoiner scripts = list();
        for(int i = 0; i < 100; i++){
            AssetScript s = new AssetScript();
            AssetL loadable = new AssetL();
            loadable.script = s;
            // A name depends on later ones only, so nothing depends on itself.
            StringJoiner deps = inline(), fails = inline(), ops = list();
            for(int j = -1; j < assetNames.length; j++){
                String name = j < 0 ? "AssetL" : assetNames[j].replace('\\', '/');
                if(r.nextInt(3) != 0 && j + 1 < assetNames.length){
                    String[][] to = new String[r.nextInt(4)][];
                    StringJoiner out = inline();
                    for(int k = 0; k < to.length; k++){
                        int at = j + 1 + r.nextInt(assetNames.length - j - 1);
                        to[k] = new String[]{assetNames[at], (r.nextInt(12) == 0 ? r.nextInt(4) : at % 3) + ""};
                        out.add("[" + str(to[k][0]) + ", " + to[k][1] + "]");
                    }
                    s.deps.put(name, to);
                    deps.add("[" + str(name) + ", " + out + "]");
                }
                if(i % 2 == 1 && r.nextInt(5) == 0){
                    int step = r.nextInt(3);
                    s.fails.put(name, step);
                    fails.add("[" + str(name) + ", " + step + "]");
                }
            }
            for(int j = 0; j < 45; j++){
                int at = r.nextInt(assetNames.length), type = r.nextInt(14) == 0 ? r.nextInt(6) : at % 3, n = r.nextInt(2);
                String name = assetNames[at], op;
                int pick = r.nextInt(40);
                if(pick < 8) op = pick < 5 ? "load" : pick < 7 ? "loadParams" : "loadDesc";
                else if(pick < 20) op = "update";
                else if(pick < 22) op = "finish";
                else if(pick < 25) op = "unload";
                else if(pick < 35) op = reads[r.nextInt(reads.length)];
                else if(pick == 35) op = r.nextBoolean() ? "loadable" : "loadRun";
                else if(pick == 36) op = r.nextInt(3) == 0 ? "clear" : "listener";
                else if(pick == 37){
                    op = "setRefs";
                    n = 1 + r.nextInt(3);
                }else if(pick == 38) op = "add";
                else op = "finishAsset";
                if(j == 44 && i % 8 == 0) op = "dispose";
                if(op.equals("add") && type > 2) type = at % 3;
                if(r.nextInt(3) == 0 && type < 3) name = name.replace('\\', '/');
                if(op.equals("finishAsset")){
                    // Java waits forever for an asset that never loads
                    Seq<?> tasks = (Seq<?>)field(AssetManager.class, "tasks").get(s.manager);
                    boolean cancelled = tasks.size > 0 && (boolean)field(Class.forName("arc.assets.AssetLoadingTask"), "cancel").get(tasks.first());
                    if(cancelled || !s.fails.isEmpty() || name.indexOf('\\') != -1 || !s.manager.contains(name)) op = "update";
                }
                assetLog.setLength(0);
                String out, of = op, called = name;
                int withType = type, withN = n;
                try{
                    Object v = assetOp(s, loadable, of, called, withType, withN);
                    out = v == null ? "null" : v instanceof String ? str((String)v) : v.toString();
                }catch(Throwable t){
                    out = "{\"error\": " + str(causes(t)) + "}";
                }
                AssetManager m = s.manager;
                AssetDescriptor<?> current = m.getCurrentLoading();
                ops.add("[" + str(op) + ", " + str(name) + ", " + type + ", " + n + ", " + out + ", " + str(assetLog.toString()) + ", "
                    + str(m.getDiagnostics() + m.getAssetNames()) + ", " + m.getLoadedAssets() + ", " + m.getQueuedAssets() + ", " + bits(m.getProgress()) + ", "
                    + m.isFinished() + ", " + str(current == null ? null : current.toString()) + "]");
            }
            scripts.add("{\"deps\": " + deps + ", \"fails\": " + fails + ", \"ops\": " + ops + "}");
        }
        Core.files = before;
        return "{\"names\": " + str(String.join("|", assetNames)) + ",\n\"scripts\": " + scripts + "}";
    }

    // arc.audio

    /**
     * Upstream's audio classes call Soloud's native methods, which need a sound engine. So they're loaded again, with all of
     * arc.* and AudioScripts, by a class loader that gives them a Soloud whose methods call a function instead.
     */
    static String audio() throws Exception{
        java.nio.file.Path work = java.nio.file.Files.createTempDirectory("arcaudio");
        StringBuilder b = new StringBuilder("package arc.audio;\npublic class Soloud{\npublic static java.util.function.Function<Object[], Object> engine;\n");
        for(Method m : Class.forName("arc.audio.Soloud", false, VectorsArc.class.getClassLoader()).getDeclaredMethods()){
            if(!Modifier.isNative(m.getModifiers())) continue;
            StringJoiner params = new StringJoiner(", ", "(", ")"), args = new StringJoiner(", ", "new Object[]{", "}");
            args.add("\"" + m.getName() + "\"");
            for(int i = 0; i < m.getParameterCount(); i++){
                params.add(m.getParameterTypes()[i].getSimpleName() + " p" + i);
                args.add("p" + i);
            }
            Class<?> type = m.getReturnType();
            b.append("static ").append(type.getSimpleName()).append(" ").append(m.getName()).append(params).append("{ ")
                .append(type == void.class ? "" : "return (" + type.getSimpleName() + ")").append("engine.apply(").append(args).append("); }\n");
        }
        java.nio.file.Path source = work.resolve("Soloud.java");
        java.nio.file.Files.write(source, b.append("}\n").toString().getBytes(StandardCharsets.UTF_8));
        int result = javax.tools.ToolProvider.getSystemJavaCompiler().run(null, null, null, "-d", work.toString(), source.toString());
        if(result != 0) throw new IllegalStateException("Soloud's stand-in doesn't compile");
        byte[] soloud = java.nio.file.Files.readAllBytes(work.resolve("arc/audio/Soloud.class"));
        new Fi(work.toFile()).deleteDirectory();

        ClassLoader loader = new ClassLoader(VectorsArc.class.getClassLoader()){
            @Override protected Class<?> loadClass(String name, boolean resolve) throws ClassNotFoundException{
                if(!name.startsWith("arc.") && !name.startsWith("rodustry.")) return super.loadClass(name, resolve);
                synchronized(getClassLoadingLock(name)){
                    Class<?> c = findLoadedClass(name);
                    if(c != null) return c;
                    try(InputStream in = getParent().getResourceAsStream(name.replace('.', '/') + ".class")){
                        if(in == null) throw new ClassNotFoundException(name);
                        byte[] data = name.equals("arc.audio.Soloud") ? soloud : in.readAllBytes();
                        return defineClass(name, data, 0, data.length);
                    }catch(IOException e){
                        throw new ClassNotFoundException(name, e);
                    }
                }
            }
        };
        Method run = Class.forName("rodustry.VectorsArc$AudioScripts", true, loader).getDeclaredMethod("run");
        run.setAccessible(true);
        try{
            return (String)run.invoke(null);
        }catch(InvocationTargetException e){
            throw new RuntimeException(e.getCause());
        }
    }

    static class AudioScripts{
        /** Which NaN arithmetic makes is the processor's choice, so every NaN is Java's own here. */
        static String bits(float f){
            return Long.toString(Float.floatToIntBits(f) & 0xffffffffL);
        }

        static StringJoiner calls;
        static int handles, voices;
        static Set<Integer> valid = new HashSet<>(), paused = new HashSet<>();
        static boolean initFails;
        static final List<Runnable> submitted = new ArrayList<>();
        static String folder = "\u0000";

        /** The engine: it notes each call, and its handles and voices count up. A sound without bytes, and a path with "bad" in it, don't load. */
        static Object engine(Object[] call){
            String name = (String)call[0];
            StringJoiner args = inline();
            args.add(str(name));
            for(int i = 1; i < call.length; i++){
                Object a = call[i];
                args.add(a instanceof Float ? bits((Float)a) : a instanceof byte[] ? ((byte[])a).length + "" : a instanceof String ? str(((String)a).replace(folder, "$")) : a.toString());
            }
            calls.add(args.toString());
            if(name.equals("init") && initFails) throw new RuntimeException("no engine");
            if(name.endsWith("LoadBytes") && ((byte[])call[1]).length == 0) throw new RuntimeException("no bytes");
            if(name.endsWith("LoadFile") && ((String)call[1]).contains("bad")) throw new RuntimeException("bad file");
            if(name.equals("backendString")) return "engine";
            if(name.equals("sourcePlay") || name.equals("sourcePlayBus")){
                valid.add(++voices);
                return voices;
            }
            if(name.equals("idValid")) return valid.contains(call[1]);
            if(name.equals("idGetPause")) return paused.contains(call[1]);
            if(name.equals("idStop")) valid.remove(call[1]);
            if(name.equals("idPause")){
                if((boolean)call[2]) paused.add((Integer)call[1]);
                else paused.remove(call[1]);
            }
            if(name.equals("idPosition")) return (int)call[1] * 0.3f;
            if(name.equals("streamLength") || name.equals("wavLength")) return (long)call[1] / 3d;
            if(name.equals("sourceCount")) return (int)(long)call[1] + 5;
            if(name.startsWith("backend") || name.equals("version") || name.equals("activeVoiceCount")) return name.length();
            if(name.equals("busNew") || name.contains("Load") || (name.startsWith("filter") && !name.equals("filterFade") && !name.equals("filterSet"))) return (long)++handles;
            return null;
        }

        static class App extends MockApplication{
            ApplicationType type = ApplicationType.desktop;
            final Seq<ApplicationListener> listeners = new Seq<>();
            @Override public ApplicationType getType(){ return type; }
            @Override public Seq<ApplicationListener> getListeners(){ return listeners; }
        }

        static class Memory extends Fi{
            final int size;
            Memory(String name, int size){
                super(name);
                this.size = size;
            }
            @Override public byte[] readBytes(){ return new byte[size]; }
        }

        static float f(java.util.Random r, float scale){
            switch(r.nextInt(16)){
                case 0: return Float.NaN;
                case 1: return Float.POSITIVE_INFINITY;
                case 2: return Float.NEGATIVE_INFINITY;
                case 3: return 0f;
                default: return (r.nextFloat() * 1.4f - 0.3f) * scale;
            }
        }

        static final String[] ops = {
            "play", "playVolume", "playPan", "playLoop", "playCheck", "playBus", "playAll", "playAll", "loop", "loopVolume", "loopPan", "at", "at", "atPitch", "atVolume", "atVolume", "atCheck", "atBus",
            "atPos", "atPosPitch", "atPosVolume", "calc", "calc", "calc", "setBus", "interval", "falloffOffset", "length", "toString", "isLazy", "check",
            "load", "loadStream", "loadLazy", "newSound", "priority", "maxConcurrent", "group", "interrupt", "interruptFraction", "single", "sourceFilter", "sourceFilterOff", "count", "valid", "stop", "dispose", "after",
            "audioPlay", "audioStop", "audioStopId", "audioPlaying", "audioProtect", "audioPaused", "audioLooping", "audioPitch", "audioVolume", "audioSet", "audioFade", "audioParam", "audioFilter", "audioFilterOff", "audioCount", "audioTotal",
            "globals", "camera", "update", "pauseApp", "resumeApp", "app", "valid1",
            "musicPlay", "musicPlay", "musicPause", "musicStop", "musicPlaying", "musicLooping", "musicVolume", "musicSet", "musicPosition", "musicSeek", "musicLength", "musicLoad", "musicState", "newMusic",
            "busPlay", "busStop", "busPlaying", "busVolume", "busFade", "busParam", "busNew", "filterSet",
        };

        static Audio audio;
        static Sound[] sounds;
        static Music[] musics;
        static AudioBus[] buses;
        static AudioFilter[] filters;
        static Object op(String op, int i, int n, float a, float b, float c, boolean x, boolean y) throws Exception{
            Sound s = sounds[i % sounds.length];
            Music m = musics[i % musics.length];
            AudioBus bus = buses[n % buses.length];
            AudioSource source = i % 3 == 0 ? m : i % 3 == 1 ? s : bus;
            AudioFilter filter = filters[n % filters.length];
            switch(op){
                case "play": return s.play();
                case "playVolume": return s.play(a);
                case "playPan": return s.play(a, b, c);
                case "playLoop": return s.play(a, b, c, x);
                case "playCheck": return s.play(a, b, c, x, y);
                case "playBus": return s.play(bus);
                case "playAll": return s.play(a, b, c, x, y, n == 7 ? null : bus);
                case "loop": return s.loop();
                case "loopVolume": return s.loop(a);
                case "loopPan": return s.loop(a, b, c);
                case "at": return s.at(a * 500, b * 500);
                case "atPitch": return s.at(a * 500, b * 500, c);
                case "atVolume": return s.at(a * 500, b * 500, c, n / 4f);
                case "atCheck": return s.at(a * 500, b * 500, c, n / 4f, x);
                case "atBus": return s.at(a * 500, b * 500, c, n / 4f, bus);
                case "atPos": return s.at(new Vec2(a * 500, b * 500));
                case "atPosPitch": return s.at(new Vec2(a * 500, b * 500), c);
                case "atPosVolume": return s.at(new Vec2(a * 500, b * 500), c, n / 4f);
                case "calc": return bits(s.calcPan(a * 500, b * 500)) + " " + bits(s.calcVolume(a * 500, b * 500)) + " " + bits(s.calcFalloff(a * 500, b * 500));
                case "setBus": s.setBus(n == 7 ? null : bus); return null;
                // never within the interval, or always: what the clock says between isn't the same twice
                case "interval": s.setMinInterval(x ? -1 : 1000000000000000L); return null;
                case "falloffOffset": s.setFalloffOffset(a * 100); return null;
                case "length": return s.getLength();
                case "toString": return s + " " + m;
                case "isLazy": return s.isLazy() + " " + bus.isLazy();
                case "check": s.checkLazyLoad(() -> calls.add("[\"complete\"]")); return null;
                case "load": s.load(new Memory("sound" + n, n)); return null;
                case "loadStream": s.load(new byte[n], x); return null;
                case "loadLazy": s.loadLazy(new Memory("lazy" + n, n)); return null;
                case "newSound": sounds[i % 3] = x ? audio.newSound(new Memory("new" + n, n)) : y ? Sound.createLazy(new Memory("lazy" + n, n)) : Sound.createStream(new Memory(n < 3 ? "bad" : "stream" + n, n)); sounds[i % 3].setMinInterval(-1); return null;
                case "priority": source.setPriority(a); return null;
                case "maxConcurrent": source.setMaxConcurrent(n); return null;
                case "group": source.setConcurrentGroup(n); return null;
                case "interrupt": source.setMinConcurrentInterrupt(a); return null;
                case "interruptFraction": source.setMinConcurrentInterruptFraction(a, b); return null;
                case "single": source.setSingleInstance(x); return null;
                case "sourceFilter": source.setFilter(n, filter); return null;
                case "sourceFilterOff": source.setFilter(null); return null;
                case "count": return source.countPlaying();
                case "valid": return source.valid();
                case "stop": source.stop(); return null;
                case "dispose": source.dispose(); return null;
                case "after":{
                    Method after = AudioSource.class.getDeclaredMethod("setParamsAfterLoad");
                    after.setAccessible(true);
                    after.invoke(source);
                    return null;
                }
                case "audioPlay": return audio.play(source, a, b, c, x);
                case "audioStop": audio.stop(source); return null;
                case "audioStopId": audio.stop(n); return null;
                case "audioPlaying": return audio.isPlaying(n);
                case "audioProtect": audio.protect(n, x); return null;
                case "audioPaused": audio.setPaused(n, x); return null;
                case "audioLooping": audio.setLooping(n, x); return null;
                case "audioPitch": audio.setPitch(n, a); return null;
                case "audioVolume": audio.setVolume(n, a); return null;
                case "audioSet": audio.set(n, a, b); return null;
                case "audioFade": audio.fadeFilterParam(n, i, 1, a, b); return null;
                case "audioParam": audio.setFilterParam(n, i, 1, a); return null;
                case "audioFilter": audio.setFilter(i, filter); return null;
                case "audioFilterOff": audio.setFilter(i, null); return null;
                case "audioCount": return audio.countPlaying(source);
                case "audioTotal": return audio.countTotalPlaying();
                case "globals": audio.globalPitch = n / 4f; audio.falloff = 1000 + n * 5000; audio.defaultSoundMaxConcurrent = i; return null;
                case "camera": Core.camera.position.set(n * 13.7f, i * -7.3f); Core.camera.width = 100 + n * 90; return null;
                case "update": Core.settings.put("sfxvol", n * 14); for(ApplicationListener l : ((App)Core.app).getListeners()) l.update(); return null;
                case "pauseApp": for(ApplicationListener l : ((App)Core.app).getListeners()) l.pause(); return null;
                case "resumeApp": for(ApplicationListener l : ((App)Core.app).getListeners()) l.resume(); return null;
                case "app": ((App)Core.app).type = n < 2 ? Application.ApplicationType.headless : n < 4 ? Application.ApplicationType.android : Application.ApplicationType.desktop; return null;
                case "valid1": if(x) valid.add(n); else valid.remove(n); return null;
                case "musicPlay": m.play(); return null;
                case "musicPause": m.pause(x); return null;
                case "musicStop": m.stop(); return null;
                case "musicPlaying": return m.isPlaying();
                case "musicLooping": m.setLooping(x); return m.isLooping();
                case "musicVolume": m.setVolume(a); return m.getVolume();
                case "musicSet": m.set(a, b); return null;
                case "musicPosition": return m.getPosition();
                case "musicSeek": m.setPosition(a); return null;
                case "musicLength": return m.getLength();
                case "musicLoad": m.load(new byte[n]); return null;
                case "musicState": return m.isPlaying() + " " + m.isLooping() + " " + bits(m.getVolume());
                case "newMusic": musics[i % musics.length] = Music.create(new Fi(n < 3 ? "bad" : "music" + n)); return null;
                case "busPlay": bus.play(); return null;
                case "busStop": bus.stop(); return null;
                case "busPlaying": return bus.playing();
                case "busVolume": bus.setVolume(a); return null;
                case "busFade": bus.fadeFilterParam(n, i, a, b); return null;
                case "busParam": bus.setFilterParam(n, i, a); return null;
                case "busNew": buses[2] = new AudioBus(); return bus.getLength();
                case "filterSet":
                    switch(n % filters.length){
                        case 0: ((Filters.BiquadFilter)filter).set(n, a, b); break;
                        case 1: ((Filters.EchoFilter)filter).set(a, b, c); break;
                        case 2: ((Filters.LofiFilter)filter).set(a, b); break;
                        case 3: ((Filters.FlangerFilter)filter).set(a, b); break;
                        case 4: ((Filters.WaveShaperFilter)filter).set(a); break;
                        case 5: ((Filters.BassBoostFilter)filter).set(a); break;
                        case 6: ((Filters.RobotizeFilter)filter).set(a, n); break;
                        case 7: ((Filters.FreeverbFilter)filter).set(a, b, c, n); break;
                    }
                    return null;
                default: throw new IllegalStateException(op);
            }
        }

        static String text(Throwable t){
            return t instanceof InvocationTargetException ? text(t.getCause()) : t.toString().replaceAll("java\\.lang\\.NullPointerException.*", "NPE");
        }

        static void start(boolean fails, boolean mock) throws Exception{
            calls = inline();
            handles = voices = 0;
            valid.clear();
            paused.clear();
            initFails = fails;
            Core.app = new App();
            Core.audio = null;
            Core.settings = new MockSettings();
            Core.camera = new arc.graphics.Camera();
            Core.camera.width = 400;
            // a lazy sound loads just after the call that asks for it, as a thread would
            Core.executor = new AbstractExecutorService(){
                @Override public void execute(Runnable r){ submitted.add(r); }
                @Override public void shutdown(){}
                @Override public List<Runnable> shutdownNow(){ return new ArrayList<>(); }
                @Override public boolean isShutdown(){ return false; }
                @Override public boolean isTerminated(){ return false; }
                @Override public boolean awaitTermination(long time, TimeUnit unit){ return false; }
            };
            Core.audio = audio = mock ? new MockAudio() : new Audio();
        }

        static String run() throws Exception{
            Class.forName("arc.audio.Soloud").getField("engine").set(null, (Function<Object[], Object>)AudioScripts::engine);
            StringBuilder logged = new StringBuilder();
            Log.logger = (level, text) -> logged.append(level).append(" ").append(text.split("\n")[0]).append(";");
            Log.useColors = false;
            java.util.Random r = new java.util.Random(82);
            StringJoiner scripts = list();
            for(int i = 0; i < 60; i++){
                boolean fails = i % 20 == 7, mock = i % 10 == 3;
                logged.setLength(0);
                start(fails, mock);
                Mathf.rand.setSeed(i);
                sounds = new Sound[]{new Sound(), new Sound(), new Sound(), null, new RandomSound()};
                // the default interval would ask the clock
                for(int j = 0; j < 3; j++) sounds[j].setMinInterval(-1);
                sounds[3] = new RandomSound(sounds[0], sounds[1], sounds[2]);
                musics = new Music[]{new Music(), new Music()};
                buses = new AudioBus[]{audio.soundBus, audio.musicBus, new AudioBus()};
                filters = new AudioFilter[]{new Filters.BiquadFilter(), new Filters.EchoFilter(), new Filters.LofiFilter(), new Filters.FlangerFilter(), new Filters.WaveShaperFilter(),
                    new Filters.BassBoostFilter(), new Filters.RobotizeFilter(), new Filters.FreeverbFilter()};
                String made = calls + ", " + str(logged.toString()) + ", " + audio.initialized();
                StringJoiner out = list();
                for(int j = 0; j < 150; j++){
                    String op = j < 5 ? new String[]{"load", "load", "musicLoad", "update", "interval"}[j] : ops[r.nextInt(ops.length)];
                    int at = j < 3 ? j : r.nextInt(6), n = j < 5 ? 3 + r.nextInt(5) : r.nextInt(8);
                    float a = f(r, 1), b = f(r, 1), c = f(r, 1);
                    boolean x = r.nextInt(3) != 0, y = r.nextBoolean();
                    calls = inline();
                    logged.setLength(0);
                    String result;
                    try{
                        Object v = op(op, at, n, a, b, c, x, y);
                        result = v == null ? "null" : v instanceof String ? str((String)v) : v instanceof Float ? bits((Float)v) : v.toString();
                    }catch(Throwable t){
                        result = "{\"error\": " + str(text(t)) + "}";
                    }
                    for(Runnable task : submitted) task.run();
                    submitted.clear();
                    out.add("[" + str(op) + ", " + at + ", " + n + ", " + bits(a) + ", " + bits(b) + ", " + bits(c) + ", " + x + ", " + y + ", " + result + ", " + calls + ", " + str(logged.toString()) + "]");
                }
                calls = inline();
                audio.dispose();
                scripts.add("{\"fails\": " + fails + ", \"mock\": " + mock + ", \"seed\": " + i + ", \"made\": [" + made + "], \"ops\": " + out + ", \"dispose\": " + calls + ", \"after\": " + audio.initialized() + "}");
            }
            return "{\"scripts\": " + scripts + ",\n\"files\": " + musicFiles(logged) + ",\n\"loaders\": " + loaders(logged) + "}";
        }

        /** Music from a file: which copies are made, and which one the engine is given. */
        static String musicFiles(StringBuilder logged) throws Exception{
            StringJoiner out = list();
            Fi root = Fi.tempDirectory("arcmusic");
            folder = root.file().getCanonicalPath();
            for(String[] c : new String[][]{{"song.ogg", "", "desktop"}, {"song.ogg", "copy", "desktop"}, {"song.ogg", "old", "desktop"}, {"song.ogg", "", "android"}, {"a.b.mp3", "", "desktop"}, {"bad.ogg", "", "desktop"}, {"bad.ogg", "", "android"}}){
                start(false, false);
                ((App)Core.app).type = Application.ApplicationType.valueOf(c[2]);
                Fi data = root.child("data"), file = root.child("in").child(c[0]);
                Core.files = new MockFiles(){
                    @Override public Fi cache(String path){ return root.child("cache").child(path); }
                    @Override public Fi absolute(String path){ return path.equals(System.getProperty("java.io.tmpdir")) ? root.child("tmp") : super.absolute(path); }
                };
                Core.settings.setDataDirectory(data);
                file.writeString("music of " + c[0]);
                String copied = file.nameWithoutExtension() + "__" + file.length() + "." + file.extension();
                if(c[1].equals("copy")) data.child("cache").child(copied).writeString("MUSIC OF " + c[0]);
                if(c[1].equals("old")) data.child("cache").child(copied).writeString("another length");
                calls = inline();
                logged.setLength(0);
                Music music = new Music();
                String result;
                try{
                    music.load(file);
                    result = music.valid() + "";
                }catch(Throwable t){
                    result = str(text(t).replace(folder, "$"));
                }
                Music made = audio.newMusic(file);
                StringJoiner found = inline();
                root.walk(f -> found.add(str(f.file().getAbsolutePath().replace(root.file().getAbsolutePath(), "$") + " " + f.readString())));
                List<String> names = new ArrayList<>(Arrays.asList(found.toString().substring(1, found.length() - 1).split(", ")));
                Collections.sort(names);
                out.add("[" + str(c[0]) + ", " + str(c[1]) + ", " + str(c[2]) + ", " + result + ", " + made.valid() + ", " + calls + ", " + str(logged.toString().replace(folder, "$")) + ", " + names + "]");
                root.emptyDirectory();
            }
            root.deleteDirectory();
            folder = "\u0000";
            return out.toString();
        }

        /** Sounds and music through an AssetManager with its default loaders. Its thread is real, so only the end is told. */
        static String loaders(StringBuilder logged) throws Exception{
            start(false, false);
            Core.files = new MockFiles();
            StringJoiner out = inline();
            AssetManager m = new AssetManager(name -> new Memory(name, name.length() - 1));
            logged.setLength(0);
            calls = inline();
            Sound into = new Sound();
            m.load("ab", Sound.class);
            m.load("abc", Sound.class, new SoundLoader.SoundParameter(into));
            m.load("abcd", Sound.class, new SoundLoader.SoundParameter((am, file, type) -> logged.append("callback ").append(file).append(";")));
            m.finishLoading();
            m.load("x", Sound.class); // no bytes: a dummy sound
            m.finishLoading();
            m.load("y", Sound.class, new SoundLoader.SoundParameter(new Sound())); // no bytes, and an error
            try{
                m.finishLoading();
                out.add("null");
            }catch(Throwable t){
                out.add(str(causes(t)));
            }
            out.add((m.get("abc", Sound.class) == into) + "").add(m.get("ab", Sound.class) + "").add(m.get("x", Sound.class).valid() + "").add(m.isLoaded("y") + "");
            out.add(str(logged.toString())).add(calls.toString());
            return out.toString().replace("Sound: ab", "\"Sound: ab\"");
        }
    }
}
