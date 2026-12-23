// Rodustry: original file (GPL-3.0).
// What Control.init asks about an interface scale that was changed, written to RODUSTRY_OUT/vectors/liquids-question.json
// for tests/core/core/ControlQuestion.spec.luau. VectorsUiStyles makes the fonts and the atlas, and VectorsUiScreens takes
// the steps:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java tools/extract/VectorsLiquidsQuestion.java
//
// Every case's own steps: delta, the frame's length from here on; press, the button with that number among the buttons;
// settings, which tells the two settings it changes. What it tells besides is that it updated the platform, and exits.
package rodustry;

import arc.*;
import arc.backend.headless.*;
import arc.scene.*;
import arc.scene.ui.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.core.*;
import org.junit.jupiter.api.*;
import sun.misc.Unsafe;

import java.lang.reflect.*;
import java.util.*;

import static rodustry.VectorsUiScreens.*;

public class VectorsLiquidsQuestion{
    static StringBuilder told;

    /** An application that tells of its end and goes on. */
    static class Staying extends HeadlessApplication{
        Staying(){
            super(null);
        }
        @Override public void exit(){
            told.append("exit ");
        }
    }

    static Object bare(Class<?> type) throws Exception{
        Field field = Unsafe.class.getDeclaredField("theUnsafe");
        field.setAccessible(true);
        return ((Unsafe)field.get(null)).allocateInstance(type);
    }

    static Case question(boolean changed, Object... steps){
        Case c = new Case();
        c.whole = true;
        c.steps = steps;
        c.build = root -> {
            told = c.told;
            Time.delta = 1.5f;
            Core.settings.put("uiscale", 125);
            Core.settings.put("uiscalechanged", changed);
            Vars.platform = new Platform(){
                @Override public void updateRPC(){
                    told.append("rpc ");
                }
            };
        };
        // Neither its saves nor its sound nor its input has a part in this, so it is made without them.
        c.ops.put("init", v -> {
            try{
                ((Control)bare(Control.class)).init();
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        });
        c.ops.put("delta", v -> Time.delta = v);
        c.ops.put("press", v -> {
            int at = 0;
            for(int i = 0; i < VectorsUiScreens.count; i++) if(order[i] instanceof Button b && at++ == (int)v){
                b.fireClick();
                return;
            }
            throw new IllegalArgumentException("no button " + v);
        });
        c.ops.put("settings", v -> told.append(Core.settings.getInt("uiscale")).append(' ').append(Core.settings.getBool("uiscalechanged")).append(' '));
        return c;
    }

    @Test
    public void write() throws Exception{
        record("liquids-question", ObjectMap.of("confirm", "cab", "uiscale.reset", "abc {0} [scarlet]cab[]\nbca", "uiscale.cancel", "ac b", "ok", "ba"), out -> {
            Application app = Core.app;
            Platform platform = Vars.platform;
            Staying staying = (Staying)bare(Staying.class);
            Field queue = HeadlessApplication.class.getDeclaredField("runnables");
            queue.setAccessible(true);
            queue.set(staying, new TaskQueue());
            // VectorsUiScreens runs what was posted to its own app.
            Core.app = VectorsUiScreens.app = staying;

            StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}");
            // It comes once what was posted while posted things ran is run.
            cases.add("\"kept\": " + play(question(true, "init", 0, "settings", 0, "act", 0.1f, "act", 0.1f, "draw", 0, "act", 1, "act", 1, "draw", 0, "delta", 45, "act", 0.5f, "press", 1, "settings", 0, "act", 0.1f, "act", 2, "act", 1, "draw", 0)));
            cases.add("\"cancelled\": " + play(question(true, "init", 0, "act", 0, "act", 0.5f, "press", 0, "settings", 0, "act", 0.1f, "act", 2, "settings", 0, "act", 1)));
            // As it runs out it goes on telling the application to exit until it is gone.
            cases.add("\"left\": " + play(question(true, "init", 0, "act", 0, "act", 0.5f, "delta", 200, "act", 0.5f, "act", 0.5f, "act", 0.5f, "settings", 0, "act", 0.01f, "act", 0.01f, "settings", 0, "act", 0.01f, "act", 0.01f, "act", 2, "act", 1)));
            // It is up exactly, then with half a frame to go.
            cases.add("\"exact\": " + play(question(true, "init", 0, "act", 0, "delta", 220, "act", 0.5f, "act", 0.5f, "act", 0.5f, "act", 0.5f)));
            cases.add("\"nearly\": " + play(question(true, "init", 0, "act", 0, "delta", 219.75, "act", 0.5f, "act", 0.5f, "act", 0.5f, "act", 0.5f, "act", 0.5f)));
            cases.add("\"unchanged\": " + play(question(false, "init", 0, "act", 0.1f, "act", 0.1f, "settings", 0)));
            out.add("\"cases\": " + cases);
            Core.app = VectorsUiScreens.app = app;
            Vars.platform = platform;
        });
    }
}
