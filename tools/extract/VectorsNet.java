// Rodustry: original file (GPL-3.0).
// The mod lane's test vectors for net/ (docs/LANES.md), written to RODUSTRY_OUT/vectors/net-<name>.json:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsNet.java
//
// net-regex.json is java.util.regex's work, for tests/core/java/Pattern.spec.luau: [[regex, flags, result], ...]. The
// result is the message of the PatternSyntaxException, or [[text, matches(), [[group 0, group 1, ...], ...]], ...], the
// groups of each find(). The last ones are random: parts strung together, so many are broken.
package rodustry;

import org.junit.jupiter.api.*;

import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;
import java.util.regex.*;

public class VectorsNet{
    static Path dir;

    @Test
    public void write() throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        dir = Paths.get(out, "vectors");
        Files.createDirectories(dir);
        save("regex", regex());
    }

    static void save(String name, String text) throws Exception{
        Files.write(dir.resolve("net-" + name + ".json"), text.getBytes(StandardCharsets.UTF_8));
    }

    static String quote(String s){
        if(s == null) return "null";
        StringBuilder b = new StringBuilder("\"");
        for(int i = 0; i < s.length(); i++){
            char ch = s.charAt(i);
            if(ch == '"' || ch == '\\') b.append('\\').append(ch);
            else if(ch < 0x20 || ch > 0x7e) b.append(String.format("\\u%04x", (int)ch));
            else b.append(ch);
        }
        return b.append('"').toString();
    }

    // Regex --------------------------------------------------------------------------------------------------------

    static final String[] TEXTS = {"", "a", "abc", "ABC", "Admin", "xx admin 42", "aaa\nbbb", "a.b*c", "\r\n", "a\r\nb", "]-^&\\", "\u00e9t\u00e9", "\u0430\u0434\u043c\u0438\u043d", "\ud83d\ude00!", "[red]Bob[]", "a b\tc_d-e", "foobar", "barfoo", "abab", "aabb"};

    static final String[] REGEXES = {
        "", "a", "abc", "admin", "ADMIN", "^admin$", "adm(i|1)n", "a.c", ".", ".*", ".+?", "a*", "a+b", "(a+)+b", "(a*)*", "(a*)+", "(?:a|b)*c", "a{2}", "a{2,}", "a{1,2}b", "a{0}", "a{2,3}?", "a{1,2}+a",
        "a++a", "a*+", "a?+a", "(?>a+)a", "(?>a|ab)c", "[abc]", "[^abc]", "[a-z]+", "[A-Z]+", "[a-]", "[-a]", "[]a]", "[^]a]", "[a\\]]", "[a-c-e]", "[a&&b]", "[a-z&&[^bc]]+", "[a-z&&b-d]", "[a-z&&[b-d]x]", "[ab[cd]]+", "[&&a]",
        "[a&b]", "[a&&]", "[^a&&b]", "[^a-c&&[b-z]]", "[a&&b&&c]", "[a-c&&b-d&&c-e]", "[.*+]", "[$^]", "[\\d\\s]", "[\\w-]", "[\\D]", "[^\\W\\d]+", "[\\Qa-c\\E]", "[\\x41-\\x43]", "[\\t]", "[ \\p{Punct}]", "[\\P{Alpha}]",
        "\\d+", "\\D+", "\\w+", "\\W+", "\\s", "\\S+", "\\h", "\\H", "\\v", "\\V+", "\\R", "\\R\\n", "\\bad", "\\Ba", "\\b", "\\B", "\\bfoo\\b", "\\Aa", "a\\z", "b\\Z", "$", "^", "^$", "\\Z", "\\z", "c$", "\\n$", "\\r$",
        "\\.", "\\*", "\\\\", "\\[red\\]", "\\/", "\\-", "\\_", "\\ ", "\\t", "\\n", "\\r", "\\f", "\\a", "\\e", "\\x61", "\\x{61}", "\\x{1F600}", "\\u0061", "\\u00e9", "\\uD83D\\uDE00", "\\060", "\\0141", "\\0777", "\\cA", "\\Qa.b*c\\E", "\\Qa.b", "x\\Qx a\\Ed",
        "(a)(b)?", "(a)\\1", "(ab)\\1", "(a)|(b)", "(a|ab)(c|bcd)?", "((a)(b))c", "(a)\\2", "\\1", "\\1(a)", "(a)\\10", "(?<x>a)\\k<x>", "(?<name>b+)", "(?<x>a)|(?<y>b)", "(?i)admin", "(?i:A)b", "(?i)a(?-i)b", "((?i)a)b", "(?i)[a-c]+", "(?i)(a)\\1", "(?i)\\p{Lower}+", "(?i)\\p{Upper}+", "(?i)[^a]", "(?i)[^A-C]", "(?i)\\u00c9", "(?s).+", "(?m)^b+$", "(?m)^", "(?m)$", "(?d).+", "(?d)$", "(?md)$", "(?md)^", "(?is-m)A.B", "(?-i)a", "(?i-)a", "a(?i)|b", "(?i)|A",
        "foo(?=bar)", "foo(?!bar)", "(?<=foo)bar", "(?<!foo)bar", "(?<=a|bar)f", "(?<=a{1,2})b", "(?<!^)b", "(?=(a+))a", "(?!a)\\w", "(?<=(a))b", "(?=a)*b", "(?:)", "(|a)+", "(a|)+b", "a||b", "|a", "a|", "(a?)*?b", "(a|b)*?b", "(?:a{1,2}){2}", "(a{0,2}){1,2}b", "^*a", "$+", "\\b+a", "(a)*", "(a)+?b", "([ab])*\\1", "(?:(a)|b)*", "(?:(a)|(b))+",
        "\\p{Alpha}+", "\\p{Digit}", "\\p{Alnum}+", "\\p{Punct}", "\\p{Graph}+", "\\p{Print}+", "\\p{Blank}", "\\p{Cntrl}", "\\p{XDigit}+", "\\p{Space}", "\\p{ASCII}+", "\\P{ASCII}+", "\\p{Lower}+", "\\p{Upper}+", "\u00e9", "\ud83d\ude00", "[\ud83d\ude00]", "[\u0430-\u044f]+", "a]", "a}", "}", "]",
        // broken ones
        "(", ")", "a)", "(a", "((a)", "(?", "(?:", "(?:a", "(?z)a", "(?z", "(?iz)", "(?i", "(?i:a", "(?<", "(?<>a)", "(?<1>a)", "(?<a", "(?<a-b>c)", "(?<a>b)(?<a>c)", "(?<=a*)b", "(?<=a+)b", "(?<=(a|b*))c", "(?=", "(?!a", "(?$a)", "(?@a)", "(?'a)", "[", "[a", "[^", "[]", "[^]", "[a-", "[b-a]", "[a[b]", "[a&&", "[&&]", "[&&&&]", "[a&&&]", "[a-\\d]", "[\\", "[\\y]", "[\\Q]\\E", "*", "+a", "?", "a**", "a+*", "a?+?", "a{", "a{x}", "a{,2}", "a{1", "a{1,", "a{1,x}", "a{2,1}", "a{99999999999}", "a{1,99999999999}", "{", "{1}", "(*a)", "|*", "a|*", "(?i)*", "^{", "\\", "a\\", "\\y", "\\q", "\\i", "\\x", "\\x1", "\\xg1", "\\x{", "\\x{61", "\\x{}", "\\x{110000}", "\\x{fffffffff}", "\\u", "\\u12", "\\u12g4", "\\c", "\\0", "\\08", "\\09a", "\\k", "\\kx", "\\k<", "\\k<a", "\\k<a>", "\\k<1>", "\\p", "\\p{", "\\p{Alpha", "\\p{}", "\\8", "\\9", "(a)\\9", "\\E", "a\\E", "\\Qa\\Eb\\E", "\\E\\Qa"};

    static final String[] PARTS = {"a", "b", "c", "a", "b", "A", ".", "[ab]", "[^a]", "[a-c&&[^b]]", "\\w", "\\d", "\\b", "^", "$", "\\1", "\\2", "*", "+", "?", "*?", "+?", "??", "*+", "++", "{2}", "{1,2}", "{0,2}?", "{1,}", "(", "(", "(", "(?:", "(?:", ")", ")", ")", ")", "|", "|", "(?=", "(?!", "(?<=", "(?<!", "(?>", "(?i)", "(?i:", "[", "]", "\\", "{", "&&", "-"};

    static final String[] SHORT = {"", "a", "b", "ab", "aab", "abc", "ABa", "abab", "cab b", "aaaa", "bca\n"};

    static String regex(){
        List<String> cases = new ArrayList<>();
        for(String regex : REGEXES) for(int flags : new int[]{0, Pattern.CASE_INSENSITIVE}) cases.add(regex(regex, flags, TEXTS));
        for(String regex : new String[]{"^.b$", "a.+b", "b$"}) for(int flags : new int[]{Pattern.MULTILINE, Pattern.DOTALL, Pattern.UNIX_LINES, Pattern.MULTILINE | Pattern.DOTALL}) cases.add(regex(regex, flags, TEXTS));
        Random random = new Random(5);
        Set<String> seen = new HashSet<>();
        while(seen.size() < 4000){
            StringBuilder b = new StringBuilder();
            int open = 0;
            for(int i = 1 + random.nextInt(8); i > 0; i--){
                String part = PARTS[random.nextInt(PARTS.length)];
                // most broken ones say little, so few are kept
                if(random.nextInt(12) != 0){
                    if(part.equals(")") && open == 0) continue;
                    if(part.length() == 1 && "[]\\{-".contains(part)) continue;
                    if("*+?{".indexOf(part.charAt(0)) >= 0 && (b.length() == 0 || "*+?{(|:=!>})".indexOf(b.charAt(b.length() - 1)) >= 0)) continue;
                }
                if(part.startsWith("(") && !part.equals("(?i)")) open++;
                if(part.equals(")")) open--;
                b.append(part);
            }
            if(random.nextInt(12) != 0) while(open-- > 0) b.append(")");
            if(seen.add(b.toString())) cases.add(regex(b.toString(), 0, SHORT));
        }
        return "[\n" + String.join(",\n", cases) + "\n]\n";
    }

    static String regex(String regex, int flags, String[] texts){
        String start = "[" + quote(regex) + ", " + flags + ", ";
        Pattern pattern;
        try{
            pattern = Pattern.compile(regex, flags);
        }catch(PatternSyntaxException e){
            return start + quote(e.getMessage()) + "]";
        }
        List<String> results = new ArrayList<>();
        for(String text : texts){
            Matcher matcher = pattern.matcher(text);
            List<String> finds = new ArrayList<>();
            while(matcher.find()){
                // nothing, found between the halves of a surrogate pair: the port's strings have no such place
                int at = matcher.start();
                if(at > 0 && at < text.length() && Character.isSurrogatePair(text.charAt(at - 1), text.charAt(at))) continue;
                List<String> groups = new ArrayList<>();
                for(int i = 0; i <= matcher.groupCount(); i++) groups.add(quote(matcher.group(i)));
                finds.add("[" + String.join(", ", groups) + "]");
            }
            results.add("[" + quote(text) + ", " + pattern.matcher(text).matches() + ", [" + String.join(", ", finds) + "]]");
        }
        return start + "[" + String.join(", ", results) + "]]";
    }
}
