// Rodustry: original file (GPL-3.0).
// Test vectors for the api lane, written to RODUSTRY_OUT/vectors: headless-application.json is the order in which Arc's
// HeadlessApplication calls its listeners and the tasks posted to it, from init() to dispose().
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsApi.java
//
// tests/api/HeadlessApplication.spec.luau runs the same listeners in the port and holds its log to this one.
package rodustry;

import arc.*;
import arc.backend.headless.*;
import arc.struct.*;
import org.junit.jupiter.api.*;

import java.nio.charset.*;
import java.nio.file.Files;
import java.nio.file.*;

public class VectorsApi{
    static final Seq<String> log = new Seq<>();

    @Test
    public void write() throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        Files.createDirectories(dir);
        Files.write(dir.resolve("headless-application.json"), application().getBytes(StandardCharsets.UTF_8));
    }

    static void note(String what){
        log.add(what + " " + Core.graphics.getFrameId());
    }

    static class Named implements ApplicationListener{
        final String name;

        Named(String name){
            this.name = name;
        }

        @Override
        public void init(){
            note(name + ".init");
        }

        @Override
        public void update(){
            note(name + ".update");
        }

        @Override
        public void pause(){
            note(name + ".pause");
        }

        @Override
        public void dispose(){
            note(name + ".dispose");
        }
    }

    /** Listener a adds b as it starts, c in its second update, drops b in its third and exits in its fifth. */
    static String application() throws Exception{
        Throwable[] error = {null};
        Named b = new Named("b");
        // The application's thread starts before its constructor returns, so listeners reach it through Core.app.
        Application app = new HeadlessApplication(new Named("a"){
            int updates = 0;

            @Override
            public void init(){
                super.init();
                note("type " + Core.app.getType() + " headless " + Core.app.isHeadless() + " mobile " + Core.app.isMobile()
                    + " clipboard " + Core.app.getClipboardText() + " size " + Core.graphics.getWidth());
                Core.app.post(() -> note("posted by init"));
                Core.app.addListener(b);
            }

            @Override
            public void update(){
                super.update();
                updates++;
                if(updates == 1){
                    Core.app.post(() -> {
                        note("first");
                        Core.app.post(() -> note("posted by first"));
                    });
                    Core.app.post(() -> note("second"));
                }else if(updates == 2){
                    Core.app.addListener(new Named("c"));
                }else if(updates == 3){
                    Core.app.removeListener(b);
                }else if(updates == 5){
                    Core.app.exit();
                    Core.app.post(() -> note("posted after exit"));
                }else if(updates == 6){
                    Core.app.post(() -> note("never run"));
                }
            }
        }, t -> error[0] = t);
        app.getMainThread().join();
        if(error[0] != null) throw new RuntimeException(error[0]);

        StringBuilder json = new StringBuilder("[");
        for(int i = 0; i < log.size; i++){
            json.append(i == 0 ? "\n\"" : ",\n\"").append(log.get(i)).append("\"");
        }
        return json.append("\n]\n").toString();
    }
}
