package yt;

import java.nio.file.Files;
import java.nio.file.Path;
import java.util.LinkedHashMap;
import java.util.Locale;
import java.util.Map;
import java.util.Optional;
import java.util.Properties;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.function.Supplier;
import net.minecraft.client.Minecraft;
import net.minecraft.client.Screenshot;
import net.minecraft.client.server.IntegratedServer;
import net.minecraft.core.registries.Registries;
import net.minecraft.server.level.ServerLevel;
import net.minecraft.world.Difficulty;
import net.minecraft.world.level.GameRules;
import net.minecraft.world.level.GameType;
import net.minecraft.world.level.LevelSettings;
import net.minecraft.world.level.WorldDataConfiguration;
import net.minecraft.world.level.levelgen.WorldOptions;
import net.minecraft.world.level.levelgen.presets.WorldPresets;
import net.neoforged.api.distmarker.Dist;
import net.neoforged.fml.common.Mod;
import net.neoforged.neoforge.client.event.RenderFrameEvent;
import net.neoforged.neoforge.common.NeoForge;

/** A short walk through the pack on NeoForge, driven from its own thread. */
@Mod(value = "yoiyami_headless", dist = Dist.CLIENT)
public class NeoShots {
	private final AtomicInteger ticks = new AtomicInteger();
	private final Path run = Path.of("").toAbsolutePath();
	private final StringBuilder report = new StringBuilder();
	private final int y0 = 63;

	public NeoShots() {
		NeoForge.EVENT_BUS.addListener((RenderFrameEvent.Post e) -> { synchronized (ticks) { ticks.incrementAndGet(); ticks.notifyAll(); } });
		Thread t = new Thread(this::go, "yoiyami");
		t.setDaemon(true);
		t.start();
	}
	private Minecraft mc() { return Minecraft.getInstance(); }
	private void wait(int n) throws InterruptedException { synchronized (ticks) { int e = ticks.get() + n; while (ticks.get() < e) ticks.wait(); } }
	private void until(String what, int max, Supplier<Boolean> c) throws Exception {
		for (int i = 0; i < max; i++) { wait(2); if (mc().submit(c::get).get()) return; }
		say("gave up waiting: " + what + " | screen " + mc().screen);
	}
	private void client(Runnable r) { mc().submit(r).join(); }
	private void cmd(String c) { IntegratedServer s = mc().getSingleplayerServer(); s.submit(() -> s.getCommands().performPrefixedCommand(s.createCommandSourceStack().withSuppressedOutput(), c)).join(); }
	private void fill(int a, int b, int c, int d, int e, int f, String s) { cmd("fill " + a + " " + (y0 + b) + " " + c + " " + d + " " + (y0 + e) + " " + f + " minecraft:" + s); }
	private void set(int a, int b, int c, String s) { cmd("setblock " + a + " " + (y0 + b) + " " + c + " minecraft:" + s); }
	private void look(double x, double y, double z, double tx, double ty, double tz) throws Exception {
		double dx = tx - x, dy = ty - y, dz = tz - z;
		cmd(String.format(Locale.ROOT, "tp @a %.3f %.3f %.3f %.2f %.2f", x, y0 + y - 1.62, z, Math.toDegrees(Math.atan2(-dx, dz)), -Math.toDegrees(Math.atan2(dy, Math.hypot(dx, dz)))));
		wait(4);
	}
	private static Object iris(String m) throws Exception { return Class.forName("net.irisshaders.iris.Iris").getMethod(m).invoke(null); }
	private void reload() { client(() -> { try { iris("reload"); } catch (Exception e) { say("reload: " + e); } }); }

	private void go() {
		try {
			Files.createDirectories(run.resolve("screenshots"));
			while (mc() == null) Thread.sleep(200);
			until("title", 4000, () -> mc().getOverlay() == null && mc().screen instanceof net.minecraft.client.gui.screens.TitleScreen);
			client(() -> { mc().options.hideGui = true; mc().options.renderDistance().set(7); mc().options.simulationDistance().set(5); mc().getWindow().setWindowed(1280, 720);
				say("GL " + org.lwjgl.opengl.GL11.glGetString(org.lwjgl.opengl.GL11.GL_RENDERER) + " | " + org.lwjgl.opengl.GL11.glGetString(org.lwjgl.opengl.GL11.GL_VERSION));
				mc().createWorldOpenFlows().createFreshLevel("yt" + System.currentTimeMillis(), new LevelSettings("yt", GameType.CREATIVE, false, Difficulty.PEACEFUL, true, new GameRules(), WorldDataConfiguration.DEFAULT),
					new WorldOptions(7L, false, false), r -> r.registryOrThrow(Registries.WORLD_PRESET).getHolderOrThrow(WorldPresets.FLAT).value().createWorldDimensions(), mc().screen); });
			until("world", 6000, () -> mc().level != null && mc().player != null && mc().screen == null);
			for (String c : new String[] {"gamerule doDaylightCycle false", "gamerule doWeatherCycle false", "gamerule doMobSpawning false", "gamerule sendCommandFeedback false", "gamemode spectator @a", "weather clear"}) cmd(c);
			look(-8, 4.2, -11, 1, 2, 0);
			IntegratedServer s = mc().getSingleplayerServer();
			s.submit(() -> { ServerLevel l = s.overworld(); for (int i = -8; i <= 8; i++) for (int k = -8; k <= 8; k++) l.getChunk(i, k); }).join();
			for (int i = 0; i < 80; i++) { s.submit(() -> s.getPlayerList().getPlayers().forEach(q -> q.connection.chunkSender.onChunkBatchReceivedByClient(64f))).join(); wait(3); }
			fill(-13, -1, -13, 13, -1, 13, "grass_block"); fill(-3, -1, -3, 3, -1, 3, "oak_planks"); fill(-3, 0, -3, 3, 3, 3, "spruce_planks"); fill(-3, 0, -3, 3, 0, 3, "cobblestone");
			fill(-2, 0, -2, 2, 3, 2, "air"); fill(-4, 4, -4, 4, 4, 4, "dark_oak_planks"); fill(-2, 1, -3, -1, 2, -3, "glass"); fill(1, 1, -3, 2, 2, -3, "orange_stained_glass"); fill(3, 0, 0, 3, 1, 0, "air");
			set(0, 3, 0, "lantern[hanging=true]"); set(-6, 0, -6, "torch"); set(6, 0, -7, "soul_torch"); set(5, 0, 2, "copper_block"); set(6, 0, 2, "gold_block");
			fill(-13, -2, 14, 13, -2, 26, "stone"); fill(-13, -1, 14, 13, -1, 26, "water");
			wait(80);
			cmd("time set 1500"); shot("e01_day_medium", "MEDIUM", Map.of(), 40);
			shot("e02_day_low", "LOW", Map.of(), 25);
			cmd("time set 14200"); shot("e03_night_medium", "MEDIUM", Map.of(), 40);
			shot("e04_night_photo", "PHOTO", Map.of(), 25);
			cmd("time set 12300"); look(3, 3.5, 11, -6, -1, 24); shot("e05_water_dusk", "HIGH", Map.of(), 30);
			cmd("time set 12700"); cmd("weather rain 100000"); wait(120); look(-1.0, 1.75, -1.6, -1.6, 1.35, -6); shot("e06_rain_window", "HIGH", Map.of(), 40);
			cmd("weather clear 100000"); wait(60);
			for (String d : new String[] {"the_nether", "the_end"}) {
				cmd("execute in minecraft:" + d + " run tp @a " + (d.equals("the_end") ? "52 72 -46 48 4" : "8 60 8 45 8"));
				until(d, 400, () -> mc().level != null && mc().screen == null && mc().level.dimension().toString().contains(d));
				for (int i = 0; i < 50; i++) { s.submit(() -> s.getPlayerList().getPlayers().forEach(q -> q.connection.chunkSender.onChunkBatchReceivedByClient(64f))).join(); wait(3); }
				wait(60); shot("e07_" + d, "MEDIUM", Map.of(), 25);
			}
		} catch (Throwable t) {
			java.io.StringWriter w = new java.io.StringWriter(); t.printStackTrace(new java.io.PrintWriter(w)); say("STOPPED " + w);
		}
		try { Thread.sleep(4000); } catch (InterruptedException e) { }
		mc().execute(() -> mc().stop());
		try { Thread.sleep(30000); } catch (InterruptedException e) { }
		Runtime.getRuntime().halt(0);
	}
	private void say(String s) { System.out.println("[yoiyami] " + s); report.append(s).append('\n'); try { Files.writeString(run.resolve("screenshots/report.txt"), report.toString()); } catch (Exception e) { e.printStackTrace(); } }
	private void shot(String name, String profile, Map<String, String> extra, int n) {
		try {
			Map<String, String> o = new LinkedHashMap<>();
			Properties q = new Properties();
			try (var r = Files.newBufferedReader(run.resolve("profiles/" + profile + ".properties"))) { q.load(r); }
			for (String k : q.stringPropertyNames()) o.put(k, q.getProperty(k));
			o.putAll(extra);
			StringBuilder b = new StringBuilder();
			o.forEach((k, v) -> b.append(k).append('=').append(v).append('\n'));
			Files.writeString(run.resolve("shaderpacks/Yoiyami.zip.txt"), b.toString());
			Files.writeString(run.resolve("config/iris.properties"), "enableShaders=true\nshaderPack=Yoiyami.zip\ndisableUpdateMessage=true\nmaxShadowRenderDistance=32\n");
			reload();
			long t = System.currentTimeMillis();
			wait(n);
			long ms = (System.currentTimeMillis() - t) / n;
			client(() -> {
				try {
					Object pm = iris("getPipelineManager"), pl = pm.getClass().getMethod("getPipelineNullable").invoke(pm);
					Optional<?> err = (Optional<?>) iris("getStoredError");
					say(name + ": " + (pl == null ? "none" : pl.getClass().getSimpleName()) + " pack=" + iris("getCurrentPackName") + " error=" + err.map(Object::toString).orElse("no") + " gl=" + org.lwjgl.opengl.GL11.glGetError() + " | " + ms + " ms per tick");
				} catch (Exception e) { say(name + ": " + e); }
				Screenshot.grab(mc().gameDirectory, name + ".png", mc().getMainRenderTarget(), c -> { });
			});
			wait(6);
		} catch (Throwable e) { say(name + " FAILED " + e); }
	}
}
