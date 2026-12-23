// Rodustry: original file (GPL-3.0).
// The arc lane's vectors for Java's String.toLowerCase of a capital sigma, which is a final sigma or not by the word around
// it, as java.text's word BreakIterator breaks words. Written to RODUSTRY_OUT/vectors/sigma.json for
// tests/core/java/WordBreak.spec.luau. Run it alone:
// RODUSTRY_OUT=/tmp/v sh tools/upstream-test.sh tools/extract/VectorsArcSigma.java
//
// {"classes": {name: runs}, "lower": [[text, lowercase]]}. The classes are what the iterator and toLowerCase tell apart,
// read from what they do with each code point among others. Runs are "gap,length" in base 36, a gap from the end of the run
// before, and a length of 1 left out.
package rodustry;

import org.junit.jupiter.api.*;

import java.nio.charset.*;
import java.nio.file.*;
import java.text.*;
import java.util.*;
import java.util.function.*;

public class VectorsArcSigma{
    static final BreakIterator words = BreakIterator.getWordInstance(Locale.ROOT);

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        Path dir = Paths.get(out, "vectors");
        Files.createDirectories(dir);
        Files.write(dir.resolve("sigma.json"), ("{" + classes() + ",\n" + lower() + "}\n").getBytes(StandardCharsets.UTF_8));
    }

    /** Whether nothing in the text breaks it. */
    static boolean whole(String text){
        words.setText(text);
        return words.next() == text.length();
    }

    static String at(int c){
        return new String(Character.toChars(c));
    }

    static final Map<String, List<Integer>> members = new LinkedHashMap<>();

    static String classes(){
        Map<String, IntPredicate> tests = new LinkedHashMap<>();
        // what goes along with the character before it, even one that is no word's, and what is as good as not there
        IntPredicate clings = c -> whole("!" + at(c)), nothing = c -> clings.test(c) && whole("a." + at(c) + "a");
        IntPredicate letter = c -> !clings.test(c) && whole("a." + at(c)), digit = c -> !clings.test(c) && !letter.test(c) && whole("1," + at(c));
        tests.put("letter", letter);
        tests.put("digit", digit);
        tests.put("mark", c -> clings.test(c) && !nothing.test(c));
        tests.put("ignored", nothing);
        tests.put("midLetter", c -> !whole("a" + at(c)) && whole("a" + at(c) + "a"));
        tests.put("midDigit", c -> !whole("1" + at(c)) && whole("1" + at(c) + "1"));
        tests.put("danda", c -> whole("a" + at(c) + "1") && !whole("a" + at(c) + "a"));
        // of what can be in a word with a sigma: after one it keeps it from being the final one
        tests.put("cased", c -> ("a\u03a3" + at(c)).toLowerCase(Locale.ROOT).charAt(1) == '\u03c3');
        StringJoiner out = new StringJoiner(",\n", "\"classes\": {\n", "\n}");
        tests.forEach((name, test) -> {
            List<Integer> all = new ArrayList<>();
            StringJoiner runs = new StringJoiner(" ");
            int end = 0, start = -1;
            for(int c = 0; c <= 0x110000; c++){
                boolean in = c < 0x110000 && (c < 0xd800 || c > 0xdfff) && test.test(c);
                if(in) all.add(c);
                if(in && start == -1) start = c;
                if(!in && start != -1){
                    runs.add(Integer.toString(start - end, 36) + (c - start == 1 ? "" : "," + Integer.toString(c - start, 36)));
                    end = c;
                    start = -1;
                }
            }
            members.put(name, all);
            out.add("\"" + name + "\": \"" + runs + "\"");
        });
        return out.toString();
    }

    static String str(String s){
        StringBuilder b = new StringBuilder("\"");
        for(char ch : s.toCharArray()){
            if(ch == '"' || ch == '\\') b.append('\\').append(ch);
            else if(ch < 0x20 || ch > 0x7e) b.append(String.format("\\u%04x", (int)ch));
            else b.append(ch);
        }
        return b.append('"').toString();
    }

    static String lower(){
        java.util.Random r = new java.util.Random(117);
        String[] common = {"\u03a3", "\u03a3", "\u03a3", "\u03a3", "a", "B", "\u05d0", "1", "7", ".", "'", "\"", ",", "-", "_", "$", "%", "#", " ", "\t", "\n", "\r", "!", "\u0301", "\u0345", "\u200d", "\u00ad", "\u0964", "\u4e00", "\u30a2", "\u3042", "\u30fc", "\u3099", "\u2160", "\u24d0", "\u02b0", "\u0130", "\ud801\udc00", "\ud835\udfd8", "\ud83d\ude00", "\u0000"};
        List<List<Integer>> pools = new ArrayList<>(members.values());
        StringJoiner out = new StringJoiner(",\n", "\"lower\": [\n", "\n]");
        for(int i = 0; i < 6000; i++){
            StringBuilder b = new StringBuilder();
            int n = 1 + r.nextInt(9), kinds = i % 3 == 0 ? common.length : 19;
            for(int k = 0; k < n; k++){
                if(i % 3 == 2 && r.nextInt(3) == 0){
                    List<Integer> pool = pools.get(r.nextInt(pools.size()));
                    b.append(at(pool.get(r.nextInt(pool.size()))));
                }else{
                    b.append(common[r.nextInt(kinds)]);
                }
                // more of what is part of a word, so that some are long
                if(r.nextInt(6) == 0) b.append(common[23 + r.nextInt(3)]);
            }
            if(b.indexOf("\u03a3") == -1) b.insert(r.nextInt(2) == 0 ? 0 : b.length(), '\u03a3');
            out.add("[" + str(b.toString()) + ", " + str(b.toString().toLowerCase(Locale.ROOT)) + "]");
        }
        return out.toString();
    }
}
