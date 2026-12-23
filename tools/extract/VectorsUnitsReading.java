// Rodustry: original file (GPL-3.0).
// What the second readings of src/core/{ai,game,input,maps,type}, entities/abilities and world/blocks/{campaign,payloads}
// next to upstream's Java found to differ,
// written to RODUSTRY_OUT/vectors/units-reading.json: one named case for each. Run it as Vectors.java is run:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUnitsReading.java
//
// tests/core/Reading.spec.luau does the same in the port. A float is written as its bits.
package rodustry;

import arc.*;
import arc.backend.headless.*;
import arc.files.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.game.*;
import mindustry.game.MapObjectives.*;
import mindustry.gen.*;
import mindustry.mod.*;
import mindustry.net.Net;
import mindustry.type.*;
import mindustry.world.blocks.payloads.*;
import mindustry.world.modules.*;
import org.junit.jupiter.api.*;

import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

public class VectorsUnitsReading{
    static final Map<String, String> cases = new LinkedHashMap<>();

    @Test
    public void write() throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        boolean[] done = {false};
        Throwable[] error = {null};

        ApplicationCore core = new ApplicationCore(){
            @Override
            public void setup(){
                try{
                    java.nio.file.Path data = java.nio.file.Files.createTempDirectory("rodustry-units-reading");
                    Core.settings.setDataDirectory(new Fi(data.toFile()));
                    Vars.headless = true;
                    Vars.net = new Net(null);
                    Vars.tree = new FileTree();
                    Vars.init();
                    Vars.world = new World();
                    Vars.content.createBaseContent();
                    add(Vars.logic = new Logic());
                    add(Vars.netServer = new NetServer());
                    Vars.content.init();

                    types();
                    markerTexts(data);
                    rounding();
                    clusters();
                    sums();
                    modUnit();
                    payloadLayers();

                    StringBuilder json = new StringBuilder("{");
                    for(var entry : cases.entrySet()){
                        json.append(json.length() == 1 ? "\n" : ",\n").append(quote(entry.getKey())).append(": ").append(entry.getValue());
                    }
                    java.nio.file.Files.write(dir.resolve("units-reading.json"), json.append("\n}\n").toString().getBytes(StandardCharsets.UTF_8));
                }catch(Throwable t){
                    error[0] = t;
                }
                done[0] = true;
            }
        };
        new HeadlessApplication(core, t -> error[0] = t);
        while(!done[0] && error[0] == null) Thread.sleep(10);
        if(error[0] != null) throw error[0];
    }

    static String quote(String s){
        return "\"" + s.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n") + "\"";
    }

    /** The characters' codes. */
    static String codes(String s){
        StringBuilder out = new StringBuilder("[");
        for(int i = 0; i < s.length(); i++) out.append(i == 0 ? "" : ", ").append((int)s.charAt(i));
        return out.append("]").toString();
    }

    static String names(Seq<Item> items){
        StringBuilder out = new StringBuilder("[");
        for(int i = 0; i < items.size; i++) out.append(i == 0 ? "" : ", ").append(quote(items.get(i).name));
        return out.append("]").toString();
    }

    static void types(){
        Sector sector = Planets.serpulo.sectors.get(3);
        sector.info.icon = "power";
        cases.put("sector icon", codes(sector.iconChar()));
        // An icon that this version doesn't have, as a mod's or a later version's save can name.
        sector.info.icon = "no-such-icon";
        cases.put("sector icon unknown", codes(sector.iconChar()));
        cases.put("item ores", names(Item.getAllOres()));
    }

    /**
     * What a marker's "@key" becomes. A text is in the map's locales as key.mobile (1), there as key (2), in the bundle as
     * key.mobile (4) and there as key (8): sixteen ways, first on a computer, then on a phone.
     */
    static void markerTexts(java.nio.file.Path data) throws Exception{
        I18NBundle before = Core.bundle;
        MapLocales locales = Vars.state.mapLocales;
        Core.settings.put("locale", "en");
        StringBuilder out = new StringBuilder("[");
        for(int phone = 0; phone < 2; phone++){
            for(int has = 0; has < 16; has++){
                java.nio.file.Files.write(data.resolve("reading.properties"),
                    (((has & 4) != 0 ? "key.mobile = bundle mobile\n" : "") + ((has & 8) != 0 ? "key = bundle\n" : "")).getBytes(StandardCharsets.UTF_8));
                Core.bundle = I18NBundle.createBundle(new Fi(data.resolve("reading").toFile()), Locale.ENGLISH);
                StringMap map = new StringMap();
                if((has & 1) != 0) map.put("key.mobile", "map mobile");
                if((has & 2) != 0) map.put("key", "map");
                Vars.state.mapLocales = new MapLocales();
                Vars.state.mapLocales.put("en", map);
                Vars.mobile = phone == 1;
                out.append(phone + has == 0 ? "" : ", ").append(quote(ObjectiveMarker.fetchText("@key")));
            }
        }
        Vars.mobile = false;
        Core.bundle = before;
        Vars.state.mapLocales = locales;
        cases.put("marker texts", out.append("]").toString());
    }

    /** What a float product rounds to: a cost of 1 to 60 of an item, times 0.1 to 1.9. */
    static void rounding(){
        StringBuilder has = new StringBuilder("["), research = new StringBuilder("[");
        ItemStack[] stacks = {new ItemStack(Items.copper, 0)};
        for(int tenths = 1; tenths < 20; tenths++){
            float multiplier = tenths / 10f;
            has.append(tenths == 1 ? "" : ", ").append("[");
            research.append(tenths == 1 ? "" : ", ").append("[");
            for(int amount = 1; amount <= 60; amount++){
                stacks[0].amount = amount;
                // the fewest that are enough
                ItemModule items = new ItemModule();
                while(!items.has(stacks, multiplier)) items.add(Items.copper, 1);
                has.append(amount == 1 ? "" : ", ").append(items.get(Items.copper));

                int cost = amount * 10;
                UnitType type = new UnitType("reading-" + tenths + "-" + amount){
                    @Override
                    public ItemStack[] getRequirements(UnitType[] prevReturn, float[] timeReturn){
                        return ItemStack.with(Items.copper, cost);
                    }
                };
                type.researchCostMultiplier = multiplier;
                ItemStack[] out = type.researchRequirements();
                research.append(amount == 1 ? "" : ", ").append(out.length == 0 ? 0 : out[0].amount);
            }
            has.append("]");
            research.append("]");
        }
        cases.put("stacks enough", has.append("]").toString());
        cases.put("research cost", research.append("]").toString());
    }

    /**
     * A team counts its ground units by place, and again when more than ten ticks have passed. The counts at a unit's new
     * place, ten ticks after they were made. Adding ten to these times passes 1024, where a float loses a bit.
     */
    static void clusters(){
        Unit unit = UnitTypes.dagger.create(Team.sharded);
        float before = Time.time;
        StringBuilder out = new StringBuilder("[");
        for(int i = 0; i < 60; i++){
            Teams.TeamData data = new Teams.TeamData(Team.sharded);
            data.units.add(unit);
            Time.time = 1014f + i / 7f;
            unit.set(0f, 0f);
            data.getClustered(0f, 0f);
            Time.time += 10f;
            unit.set(4000f, 4000f);
            out.append(i == 0 ? "" : ", ").append(data.getClustered(4000f, 4000f));
        }
        Time.time = before;
        cases.put("clustered", out.append("]").toString());
    }

    /** The sum over a module's items of a tenth, 1.3 tenths and so on of each, as its float's bits. */
    static void sums(){
        StringBuilder out = new StringBuilder("[");
        for(int i = 0; i < 40; i++){
            ItemModule items = new ItemModule();
            for(Item item : Vars.content.items()){
                items.add(item, (i * 13 + item.id * 7) % 97);
            }
            out.append(i == 0 ? "" : ", ").append(Float.floatToIntBits(items.sum((item, amount) -> amount * (0.1f + item.id * 0.03f))));
        }
        cases.put("item sums", out.append("]").toString());
    }

    /** The entity of a type named "dagger", which is the base game's, and of one that a mod gives that name. */
    static void modUnit(){
        String base = UnitTypes.dagger.constructor.get().getClass().getSimpleName();
        Mods.ModMeta meta = new Mods.ModMeta();
        meta.name = "reading";
        Vars.content.setCurrentMod(new Mods.LoadedMod(null, null, null, null, meta));
        UnitType type = new UnitType("dagger");
        Vars.content.setCurrentMod(null);
        cases.put("dagger entities", "[" + quote(base) + ", " + quote(type.name) + ", " + quote(type.constructor.get().getClass().getSimpleName()) + "]");
    }

    /** A batch that writes down the layers it is given. */
    static class Layers extends Batch{
        final StringBuilder out = new StringBuilder("[");

        @Override
        protected void z(float z){
            out.append(out.length() == 1 ? "" : ", ").append(Float.floatToIntBits(z));
        }

        @Override
        protected void draw(Texture texture, float[] vertices, int offset, int count){}

        @Override
        protected void draw(TextureRegion region, float x, float y, float originX, float originY, float width, float height, float rotation){}

        @Override
        protected void flush(){}
    }

    /**
     * The layers that a carried building's shadow and drawing land in, as their floats' bits: what carries it draws at each
     * of these layers, and the building asks for each of them.
     */
    static void payloadLayers(){
        float[] layers = {20f, 29f, 29.8f, 30f, 30.1f, 30.5f, 31f, 34f, 35f, 35.0001f, 35.1f, 35.2f, 40f, 49.5f, 50f, 60f, 85f, 89f, 89.5f, 90f, 90.9f, 91f, 110f};
        Batch before = Core.batch;
        float beforeZ = Draw.z();
        StringBuilder out = new StringBuilder("[");
        for(float at : layers){
            Layers batch = new Layers();
            Core.batch = batch;
            Draw.z(at);
            new BuildPayload(new Building(){
                @Override
                public void payloadDraw(){
                    for(float z : layers) Draw.z(z);
                }
            }){
                @Override
                public void drawShadow(float alpha){}
            }.draw();
            out.append(at == layers[0] ? "" : ",\n  ").append(batch.out).append("]");
        }
        // Core.batch is null in a game with no screen.
        Core.batch = new Layers();
        Draw.z(beforeZ);
        Core.batch = before;
        cases.put("payload layers", out.append("]").toString());
    }
}
