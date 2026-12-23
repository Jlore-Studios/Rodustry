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
import arc.files.*;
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
        StringJoiner whitespace = inline();
        for(int c = 0; c <= 0xffff; c++) if(Character.isWhitespace((char)c)) whitespace.add(Integer.toString(c));

        return "{\"whitespace\": " + whitespace + ",\n\"values\": " + values + ",\n\"large\": " + large + ",\n\"locales\": " + locales + ",\n\"names\": " + names + "}";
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
}
