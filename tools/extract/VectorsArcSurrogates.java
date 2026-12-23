// Rodustry: original file (GPL-3.0).
// The arc lane's vectors for what Java does with a surrogate that isn't half of a pair, among other text: a String's length,
// hashCode, compareTo, toLowerCase and toUpperCase, Integer.parseInt of it, and what a Pattern finds in it. Written to
// RODUSTRY_OUT/vectors/surrogates.json for tests/core/java/Surrogates.spec.luau. Run it alone:
// RODUSTRY_OUT=/tmp/v sh tools/upstream-test.sh tools/extract/VectorsArcSurrogates.java
//
// {"texts": [[text, length, hashCode, lower, upper, compareTo the text before, parseInt or its error]],
//  "finds": [[regex, text, [what it finds in turn]]]}
package rodustry;

import org.junit.jupiter.api.*;

import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;
import java.util.regex.*;

public class VectorsArcSurrogates{
    static final String[] PIECES = {"a", "B", "z", "1", "-", " ", "\u00c9", "\u00df", "\u0130", "\u03a3", "\u4e2d", "\uffff",
        "\ud83d\ude00", "\ud800", "\udbff", "\ud83d", "\udc00", "\udfff", "\ude00"};
    static final String[] REGEXES = {".", "[^a]", "[^a]+", "a.", "\ud83d", "[\ud800\udfff]", "[\ud800-\udbff]+", "(.)\\1", "$", "\ude00", "[\udc00-\udfff]", "a?\ude00"};

    static String quote(String s){
        StringBuilder b = new StringBuilder("\"");
        for(char c : s.toCharArray()){
            if(c == '"' || c == '\\') b.append('\\').append(c);
            else if(c < 0x20 || c > 0x7e) b.append(String.format("\\u%04x", (int)c));
            else b.append(c);
        }
        return b.append('"').toString();
    }

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        Path dir = Paths.get(out, "vectors");
        Files.createDirectories(dir);

        Random rand = new Random(18);
        List<String> texts = new ArrayList<>(List.of("", "\ud800", "\udc00", "\ude00\ud83d", "\ud83d\ud83d\ude00", "\ud8001", "1\ud800", "-\udfff"));
        for(int i = 0; i < 600; i++){
            StringBuilder b = new StringBuilder();
            for(int n = 1 + rand.nextInt(6); n > 0; n--) b.append(PIECES[rand.nextInt(PIECES.length)]);
            texts.add(b.toString());
        }

        StringJoiner rows = new StringJoiner(",\n", "{\"texts\": [\n", "\n],\n");
        String before = "";
        for(String s : texts){
            String parsed;
            try{
                parsed = String.valueOf(Integer.parseInt(s));
            }catch(NumberFormatException e){
                parsed = quote(e.getMessage());
            }
            rows.add("[" + quote(s) + ", " + s.length() + ", " + s.hashCode() + ", " + quote(s.toLowerCase(Locale.ROOT)) + ", "
                + quote(s.toUpperCase(Locale.ROOT)) + ", " + s.compareTo(before) + ", " + parsed + "]");
            before = s;
        }

        StringJoiner finds = new StringJoiner(",\n", "\"finds\": [\n", "\n]}\n");
        for(String regex : REGEXES){
            for(String s : texts.subList(0, 200)){
                StringJoiner found = new StringJoiner(", ", "[", "]");
                Matcher m = Pattern.compile(regex).matcher(s);
                while(m.find()) found.add(quote(m.group()));
                finds.add("[" + quote(regex) + ", " + quote(s) + ", " + found + "]");
            }
        }
        Files.write(dir.resolve("surrogates.json"), (rows.toString() + finds).getBytes(StandardCharsets.UTF_8));
    }
}
