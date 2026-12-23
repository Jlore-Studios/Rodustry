// Rodustry: original file (GPL-3.0).
// The arc lane's vectors for java.util.zip.ZipOutputStream, which exports a player's data. Written to
// RODUSTRY_OUT/vectors/zipwrites.json for tests/core/java/ZipOutputStream.spec.luau. Run it alone:
// RODUSTRY_OUT=/tmp/v sh tools/upstream-test.sh tools/extract/VectorsArcZip.java
//
// Each is [steps, errors, the zip's bytes in hex]. A step is ["put", name, time], ["write", text, times], ["byte", number],
// ["close"], ["finish"] or ["end"], and errors has each step's, or null. The local time is UTC.
package rodustry;

import org.junit.jupiter.api.*;

import java.io.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;
import java.util.zip.*;

public class VectorsArcZip{
    static final java.util.Random r = new java.util.Random(171);

    static String str(String s){
        StringBuilder b = new StringBuilder("\"");
        for(char ch : s.toCharArray()){
            if(ch == '"' || ch == '\\') b.append('\\').append(ch);
            else if(ch < 0x20 || ch > 0x7e) b.append(String.format("\\u%04x", (int)ch));
            else b.append(ch);
        }
        return b.append('"').toString();
    }

    static final long[] TIMES = {0, 999, 2592000000L, 315532799999L, 315532800000L, 315532801999L, 951782400000L, 951868799000L, 1078012800000L, 1766448000000L, 1798761599000L, 4036607999999L, 4036608000000L, 4036608001000L, 4102444799000L, -1, -1000, -86400001};
    static final String[] NAMES = {"a", "settings.bin", "saves/", "saves/a.msav", "maps/\u00e9\u4e2d.msav", "\ud83d\ude00", ""};

    static long time(){
        return switch(r.nextInt(3)){
            case 0 -> TIMES[r.nextInt(TIMES.length)];
            case 1 -> (long)(r.nextDouble() * 4102444800000L);
            default -> 1700000000000L + r.nextInt(1000000000);
        };
    }

    static String zip(int n) throws Exception{
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        ZipOutputStream zip = new ZipOutputStream(bytes);
        StringJoiner steps = new StringJoiner(", ", "[", "]"), errors = new StringJoiner(", ", "[", "]");
        List<Object[]> todo = new ArrayList<>();
        if(n < TIMES.length){
            todo.add(new Object[]{"put", "a", TIMES[n]});
            todo.add(new Object[]{"write", "abc", 1});
        }else for(int i = r.nextInt(12); i > 0; i--){
            switch(r.nextInt(8)){
                case 0, 1, 2 -> todo.add(new Object[]{"put", NAMES[r.nextInt(NAMES.length)] + (r.nextInt(3) == 0 ? "" : "" + i), time()});
                case 3, 4 -> todo.add(new Object[]{"write", "ab c\u00e9".substring(r.nextInt(5)), r.nextInt(r.nextInt(4) == 0 ? 3000 : 5)});
                case 5 -> todo.add(new Object[]{"byte", r.nextInt(600) - 300});
                case 6 -> todo.add(new Object[]{"close"});
                default -> todo.add(new Object[]{r.nextInt(5) == 0 ? "end" : r.nextInt(4) == 0 ? "finish" : "close"});
            }
        }
        todo.add(new Object[]{"end"});
        todo.add(new Object[]{"end"});
        if(n % 5 == 0) todo.add(new Object[]{"put", "z", 0L});
        for(Object[] step : todo){
            StringJoiner s = new StringJoiner(", ", "[", "]");
            for(Object x : step) s.add(x instanceof String t ? str(t) : "" + x);
            steps.add(s.toString());
            try{
                switch((String)step[0]){
                    case "put" -> {
                        ZipEntry e = new ZipEntry((String)step[1]);
                        e.setTime((Long)step[2]);
                        zip.putNextEntry(e);
                    }
                    case "write" -> zip.write(((String)step[1]).repeat((Integer)step[2]).getBytes(StandardCharsets.UTF_8));
                    case "byte" -> zip.write((Integer)step[1]);
                    case "close" -> zip.closeEntry();
                    case "finish" -> zip.finish();
                    case "end" -> zip.close();
                }
                errors.add("null");
            }catch(Throwable t){
                errors.add(str(t.getClass().getSimpleName() + ": " + t.getMessage()));
            }
        }
        StringBuilder hex = new StringBuilder();
        for(byte b : bytes.toByteArray()) hex.append(String.format("%02x", b & 0xff));
        return "[" + steps + ", " + errors + ", \"" + hex + "\"]";
    }

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path to = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(to);
        TimeZone zone = TimeZone.getDefault();
        TimeZone.setDefault(TimeZone.getTimeZone("UTC"));
        try{
            StringJoiner zips = new StringJoiner(",\n", "[\n", "\n]\n");
            for(int n = 0; n < 300; n++) zips.add(zip(n));
            java.nio.file.Files.write(to.resolve("zipwrites.json"), zips.toString().getBytes(StandardCharsets.UTF_8));
        }finally{
            TimeZone.setDefault(zone);
        }
    }
}
