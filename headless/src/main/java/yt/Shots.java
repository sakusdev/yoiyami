package yt;

import java.lang.reflect.Method;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Optional;
import java.util.Properties;
import net.fabricmc.fabric.api.client.gametest.v1.FabricClientGameTest;
import net.fabricmc.fabric.api.client.gametest.v1.context.ClientGameTestContext;
import net.fabricmc.fabric.api.client.gametest.v1.context.TestSingleplayerContext;
import net.fabricmc.fabric.api.client.gametest.v1.screenshot.TestScreenshotOptions;
import net.minecraft.core.BlockPos;
import net.minecraft.server.level.ServerLevel;
import net.minecraft.world.level.levelgen.Heightmap;

/** Loads the pack in the real game, walks through a few scenes and saves what it sees. */
@SuppressWarnings("UnstableApiUsage")
public class Shots implements FabricClientGameTest {
	private ClientGameTestContext ctx;
	private TestSingleplayerContext sp;
	private final Path run = Path.of("").toAbsolutePath();
	private final StringBuilder report = new StringBuilder();
	private int x0, y0, z0;

	@Override
	public void runTest(ClientGameTestContext context) {
		ctx = context;
		String only = System.getenv().getOrDefault("SCENES", "all");
		try {
			Files.createDirectories(run.resolve("out"));
			boolean lake = only.equals("lake");
			ctx.getInput().resizeWindow(lake ? 1920 : 1280, lake ? 1080 : 720);
			ctx.runOnClient(mc -> { mc.options.hideGui = true; mc.options.renderDistance().set(7); mc.options.simulationDistance().set(5); });
			say("GL " + ctx.computeOnClient(mc -> org.lwjgl.opengl.GL11.glGetString(org.lwjgl.opengl.GL11.GL_RENDERER) + " | " + org.lwjgl.opengl.GL11.glGetString(org.lwjgl.opengl.GL11.GL_VERSION)));
			sp = lake || only.equals("smoke") || only.equals("debug") ? ctx.worldBuilder().create() : ctx.worldBuilder().setUseConsistentSettings(false).adjustSettings(c -> c.setSeed("yoiyami")).create();
			try {
				rules();
				if (lake) lake(); else if (only.equals("debug")) debug(); else scenes(only.equals("smoke"));
			} finally {
				sp.close();
			}
		} catch (Throwable t) {
			say("STOPPED " + t);
			java.io.StringWriter w = new java.io.StringWriter();
			t.printStackTrace(new java.io.PrintWriter(w));
			say(w.toString());
		}
		save();
	}

	/** Looks into the volumes and uniforms of the lamp light. */
	private void debug() throws Exception {
		y0 = 63; x0 = z0 = 0;
		look(x0 - 14, y0 + 9, z0 - 18, x0, y0 + 2, z0);
		bare(); chunks(40); build(); time(14200);
		look(x0 - 8, y0 + 4.2, z0 - 11, x0 + 1, y0 + 2, z0);
		shot("d1_night", "MEDIUM", Map.of(), 25);
		ctx.runOnClient(mc -> dump());
		shot("d2_photo", "PHOTO", Map.of(), 25);
		ctx.runOnClient(mc -> dump());
	}
	private static Object field(Object o, String n) throws Exception {
		for (Class<?> c = o.getClass(); c != null; c = c.getSuperclass()) try { var f = c.getDeclaredField(n); f.setAccessible(true); return f.get(o); } catch (NoSuchFieldException e) { }
		throw new NoSuchFieldException(n + " in " + o.getClass());
	}
	private void dump() {
		try {
			Object pm = iris("getPipelineManager"), pl = pm.getClass().getMethod("getPipelineNullable").invoke(pm);
			for (Object im : (Iterable<?>) field(pl, "customImages")) {
				String n = (String) field(im, "name");
				int id = (Integer) im.getClass().getMethod("getId").invoke(im);
				boolean list = n.equals("lightListImg"), vox = n.equals("voxelMap"), vol = n.equals("lightVolumeImg");
				if (!list && !vox && !vol) continue;
				int d = vox ? 128 : 256;
				java.nio.ByteBuffer b = org.lwjgl.system.MemoryUtil.memCalloc(128 * 64 * d * (vox ? 4 : 8));
				org.lwjgl.opengl.GL15.glBindBuffer(0x88EB, 0);
				for (int st : new int[] {0x0D02, 0x0D03, 0x0D04, 0x806B, 0x806C}) org.lwjgl.opengl.GL11.glPixelStorei(st, 0);
				org.lwjgl.opengl.GL11.glPixelStorei(org.lwjgl.opengl.GL11.GL_PACK_ALIGNMENT, 1);
				org.lwjgl.opengl.GL45.glGetTextureImage(id, 0, vox ? 0x8D94 : list ? 0x8D99 : 0x1908, vox ? 0x1405 : list ? 0x1403 : 0x140B, b);
				int[] c = new int[2]; int emit = 0;
				for (int k = 0; k < 128 * 64 * d; k++) {
					if (vox) { int q = b.getInt(k * 4); if (q != 0) c[0]++; int m = q & 255; if (m >= 100 && m < 200) emit++; }
					else if ((b.getLong(k * 8) & 0xFFFFFFFFFFFFL) != 0) c[k / (128 * 64 * 128)]++;
				}
				org.lwjgl.system.MemoryUtil.memFree(b);
				say("  " + n + " id " + id + " filled " + c[0] + " / " + c[1] + (vox ? " emitters " + emit : ""));
			}
			Object sc = field(pl, "shadowCompositeRenderer");
			for (Object p : (Iterable<?>) field(sc, "passes")) for (Object cp : (Object[]) field(p, "computes")) if (cp != null) {
				int id = (Integer) cp.getClass().getMethod("getProgramId").invoke(cp);
				StringBuilder o = new StringBuilder("  compute " + id + " groups " + cp.getClass().getMethod("getWorkGroups", float.class, float.class).invoke(cp, 1280f, 720f));
				for (String u : new String[] {"cameraPosition", "previousCameraPosition", "frameCounter", "voxelIds", "lightListImg", "lightVolumeImg", "bounceImg", "voxelColorImg"}) {
					int l = org.lwjgl.opengl.GL20.glGetUniformLocation(id, u);
					if (l < 0) { o.append(' ').append(u).append(" -"); continue; }
					if (u.endsWith("Position")) { float[] v = new float[3]; org.lwjgl.opengl.GL20.glGetUniformfv(id, l, v); o.append(' ').append(u).append(' ').append(java.util.Arrays.toString(v)); }
					else o.append(' ').append(u).append(' ').append(org.lwjgl.opengl.GL20.glGetUniformi(id, l));
				}
				say(o.toString());
			}
			say("  gl " + org.lwjgl.opengl.GL11.glGetError());
			// integer textures on the units whose sampler objects Iris 1.10 sets behind its own back
			int seen = 0;
			var size = org.lwjgl.system.MemoryUtil.memAllocInt(1); var type = org.lwjgl.system.MemoryUtil.memAllocInt(1);
			{
				for (int id = 1; id < 4000; id++) if (org.lwjgl.opengl.GL20.glIsProgram(id)) {
					seen++;
					int n = org.lwjgl.opengl.GL20.glGetProgrami(id, 0x8B86), on0 = 0;
					StringBuilder o = new StringBuilder();
					for (int k = 0; k < n; k++) {
						String u = org.lwjgl.opengl.GL20.glGetActiveUniform(id, k, 128, size, type);
						int t = type.get(0), l = org.lwjgl.opengl.GL20.glGetUniformLocation(id, u);
						boolean whole = t >= 0x8DC9 && t <= 0x8DD7;
						if (l < 0 || !(whole || t >= 0x8B5D && t <= 0x8B64)) continue;
						int unit = org.lwjgl.opengl.GL20.glGetUniformi(id, l);
						if (unit == 0) on0++;
						if (whole && unit < 3) o.append(' ').append(u).append('@').append(unit);
					}
					// several textures on unit 0: this program has not run yet, its units are not set
					if (o.length() > 0 && on0 < 2) say("  program " + id + " reads integer textures" + o);
				}
			}
			say("  programs looked at: " + seen);
		} catch (Throwable t) { say("dump: " + t); }
	}
	private void rules() {
		for (String c : new String[] {"gamerule doDaylightCycle false", "gamerule doWeatherCycle false", "gamerule doMobSpawning false", "gamerule sendCommandFeedback false", "gamerule randomTickSpeed 0", "gamerule doFireTick false",
			"gamerule advance_time false", "gamerule advance_weather false", "gamerule spawn_mobs false", "gamerule send_command_feedback false", "gamerule random_tick_speed 0",
			"gamemode spectator @a", "weather clear", "time set 1500"}) cmd(c);
	}

	/** The lakeside cabin of the promotional pictures, built in the game. */
	private void lake() throws Exception {
		byte[] v;
		try (var in = new java.util.zip.GZIPInputStream(Files.newInputStream(run.resolve("../scene/lake.bin.gz")))) { v = in.readAllBytes(); }
		String[] parts = Files.readString(run.resolve("../scene/lake.txt")).split("---\n");
		String[] names = parts[0].trim().split("\n"), extra = parts[1].trim().split("\n");
		bare();
		cmd("tp @a 4000 120 4000 0 20");          // build out of sight, so that the client gets finished chunks
		ctx.waitTicks(60);
		long t0 = System.currentTimeMillis();
		for (int part = 0; part < 17; part++) {
			final int cz = part;
			sp.getServer().runOnServer(s -> {
				ServerLevel l = s.overworld();
				var look = s.registryAccess().lookupOrThrow(net.minecraft.core.registries.Registries.BLOCK);
				var st = new net.minecraft.world.level.block.state.BlockState[names.length];
				for (int i = 0; i < names.length; i++) st[i] = net.minecraft.commands.arguments.blocks.BlockStateParser.parseForBlock(look, names[i], false).blockState();
				BlockPos.MutableBlockPos p = new BlockPos.MutableBlockPos();
				for (int z = cz * 16; z < cz * 16 + 16; z++) for (int x = 0; x < 272; x++) for (int y = 0; y < 104; y++) {
					int b = v[(y * 272 + z) * 272 + x];
					if (b != 0) l.setBlock(p.set(x - 136, y + 24, z - 136), st[b], 18);
				}
			});
			ctx.waitTicks(1);
		}
		for (String e : extra) { String[] q = e.split(" "); cmd("setblock " + (Integer.parseInt(q[0]) - 136) + " " + (Integer.parseInt(q[1]) + 24) + " " + (Integer.parseInt(q[2]) - 136) + " " + "minecraft:" + q[3]); }
		say("lake built in " + (System.currentTimeMillis() - t0) / 1000 + " s");
		ctx.waitTicks(40);
		cmd("tp @a 27 90 0 0 20");
		ctx.waitTicks(20);
		chunks(200);
		ctx.waitTicks(500);
		boolean photo = !"0".equals(System.getenv("PHOTO"));
		String P = photo ? "PHOTO" : "HIGH";
		int n = 24;
		view(30, 68.4, 8, -14, 1); time(700); shot("lake_1_morning", P, Map.of("CLOUD_SPEED", "0.0"), n);
		time(4500); view(34, 68.5, 16, 150, -2); shot("lake_2_day", null, Map.of(), n);
		time(12350); view(29, 67.9, 12, 84, -4); shot("lake_3_sunset", null, Map.of(), n);
		time(13800); view(31, 67.6, 14, -12, 1); shot("lake_4_fireflies", P, Map.of("CLOUD_SPEED", "0.0", "SEASONS", "3", "FIREFLIES", "1.5"), n);
		time(18000); view(24, 67.9, 23, 176, -15); shot("lake_5_aurora", P, Map.of("CLOUD_SPEED", "0.0", "AURORA", "2"), n);
		time(12700); rain(1f); view(23.45, 67.85, 34.9, 97, 1); shot("lake_6_rain", P, Map.of("CLOUD_SPEED", "0.0"), n);
		view(30, 67.8, 22, -8, 0); shot("lake_7_rain_out", null, Map.of(), n);
		rain(0f); time(2500); view(16, 69, 24, -78, 3); shot("lake_8_autumn", P, Map.of("CLOUD_SPEED", "0.0", "SEASONS", "4"), n);
	}
	private void view(double x, double y, double z, double yaw, double pitch) {
		cmd(String.format(java.util.Locale.ROOT, "tp @a %.3f %.3f %.3f %.2f %.2f", x, y - 1.62, z, yaw, pitch));
		ctx.waitTicks(4);
	}

	private void scenes(boolean smoke) throws Exception {
		int[] p = sp.getServer().computeOnServer(s -> {
			ServerLevel l = s.overworld();
			l.getChunk(0, 0);
			return new int[] {0, l.getHeight(Heightmap.Types.MOTION_BLOCKING_NO_LEAVES, 0, 0), 0};
		});
		x0 = p[0]; y0 = Math.max(p[1], 63); z0 = p[2];
		say("spawn " + x0 + " " + y0 + " " + z0);
		look(x0 - 14, y0 + 9, z0 - 18, x0, y0 + 2, z0);
		bare();
		generate("overworld", 0, 0, 8);
		chunks(110);
		build();
		look(x0 - 8, y0 + 4.2, z0 - 11, x0 + 1, y0 + 2, z0);
		shot("01_day_medium", "MEDIUM", Map.of(), 40);
		shot("02_day_low", "LOW", Map.of(), 25);

		time(14200);
		shot("03_night_medium", "MEDIUM", Map.of(), 40);
		look(x0 + 7, y0 + 1.7, z0 - 12, x0 - 6, y0 + 1.5, z0 - 2);
		if (!smoke) shot("04_fireflies", "MEDIUM", Map.of("SEASONS", "3", "FIREFLIES", "1.0"), 40);

		// lamps: once with every block listed, once with a pack that has never heard of them
		set(0, 3, 0, "air");
		set(-1, 0, 1, "sea_lantern"); set(1, 0, 2, "torch");
		look(x0 + 1.9, y0 + 1.9, z0 - 1.9, x0 - 2, y0 + 0.9, z0 + 2.2);
		if (!smoke) shot("05_lamp_listed", "MEDIUM", Map.of(), 35);
		shot("06_lamp_unlisted", "YoiyamiModTest.zip", "MEDIUM", Map.of(), 35);
		set(-1, 0, 1, "redstone_lamp[lit=true]");
		if (!smoke) shot("07_lamp2_unlisted", "YoiyamiModTest.zip", null, Map.of(), 30);
		set(-1, 0, 1, "air"); set(1, 0, 2, "air"); set(0, 3, 0, "lantern[hanging=true]");

		// rain on the windows
		time(12700); rain(1.0f);
		look(x0 - 1.0, y0 + 1.75, z0 - 1.6, x0 - 1.6, y0 + 1.35, z0 - 6);
		shot("08_rain_inside", "HIGH", Map.of(), 45);
		look(x0 - 1.2, y0 + 1.8, z0 - 5.0, x0 - 1.0, y0 + 1.6, z0);
		if (!smoke) shot("09_rain_outside", null, Map.of(), 30);
		rain(0.0f);

		// seasons, looking over the lawn into the forest
		time(2500);
		look(x0 + 9, y0 + 7, z0 + 9, x0 - 14, y0 + 2.5, z0 - 16);
		if (!smoke) shot("10_autumn", "MEDIUM", Map.of("SEASONS", "4"), 35);
		shot("11_winter", "MEDIUM", Map.of("SEASONS", "5"), 35);

		time(18000);
		look(x0 + 1, y0 + 2.2, z0 + 11, x0 - 3, y0 + 9, z0 - 12);
		if (!smoke) shot("12_aurora", "MEDIUM", Map.of("AURORA", "2"), 45);

		// footprints: a cold place, a snow cover, and somebody who walked through it
		time(1300);
		cmd("fillbiome " + (x0 - 14) + " " + (y0 - 4) + " " + (z0 - 14) + " " + (x0 + 14) + " " + (y0 + 12) + " " + (z0 + 14) + " minecraft:snowy_plains");
		cmd("fill " + (x0 - 13) + " " + y0 + " " + (z0 - 13) + " " + (x0 + 13) + " " + y0 + " " + (z0 + 13) + " minecraft:snow replace minecraft:air");
		fill(-2, 0, -2, 2, 0, 2, "air");
		look(x0 - 9.5, y0 + 2.6, z0 - 11.5, x0 - 4, y0 + 0.1, z0 - 6.5);
		shot("13_snow_before", "MEDIUM", Map.of(), smoke ? 4 : 25);
		for (int i = 0; i < 9; i++) cmd(String.format(java.util.Locale.ROOT, "summon minecraft:%s %.2f %.3f %.2f {NoAI:1b,Silent:1b,Rotation:[%df,0f]}", i % 3 == 2 ? "horse" : "zombie", x0 - 9.0 + i * 0.95, y0 + 0.125, z0 - 9.2 + i * 0.60, -57));
		ctx.waitTicks(8);
		shot("14_snow_walkers", null, Map.of(), 4);
		cmd("execute as @e[type=!minecraft:player] run tp @s ~ ~-60 ~"); cmd("kill @e[type=!minecraft:player]");
		ctx.waitTicks(25);
		shot("15_snow_prints", null, Map.of(), 12);

		// other dimensions
		for (String d : new String[] {"the_nether", "the_end"}) {
			bare();
			generate(d, d.equals("the_end") ? 0 : 60, 0, 7);
			int[] q = open(d);
			cmd("execute in minecraft:" + d + " run tp @a " + q[0] + " " + q[1] + " " + q[2] + " " + (d.equals("the_end") ? "48 4" : "45 8"));
			waitFor(d);
			chunks(60);
			shot(d.equals("the_nether") ? "16_nether" : "17_end", smoke ? "PHOTO" : "HIGH", Map.of(), 30);
		}
	}
	/** Somewhere with room to look around. */
	private int[] open(String d) {
		if (d.equals("the_end")) return new int[] {52, 72, -46};
		return sp.getServer().computeOnServer(s -> {
			ServerLevel l = s.getLevel(net.minecraft.world.level.Level.NETHER);
			for (int x = 8; x < 200; x += 12) for (int z = 8; z < 60; z += 12) for (int y = 38; y < 90; y += 6) {
				boolean ok = true;
				for (int i = -10; i <= 2 && ok; i += 2) for (int k = -2; k <= 10 && ok; k += 2) for (int j = 0; j < 6 && ok; j += 2) ok = l.getBlockState(new BlockPos(x + i, y + j, z + k)).isAir();
				if (ok) return new int[] {x, y, z};
			}
			return new int[] {8, 60, 8};
		});
	}
	private void time(int t) { cmd("time set " + t); ctx.waitTicks(2); }
	private void rain(float r) {
		cmd(r > 0 ? "weather rain 100000" : "weather clear 100000");
		ctx.waitTicks(2);
		sp.getServer().runOnServer(s -> s.overworld().setRainLevel(r));
		ctx.runOnClient(mc -> mc.level.setRainLevel(r));
		ctx.waitTicks(2);
	}

	/** A small house with windows and lamps, on a lawn. */
	private void build() {
		fill(-13, -4, -13, 13, -2, 13, "dirt");
		fill(-13, -1, -13, 13, -1, 13, "grass_block");
		fill(-13, 0, -13, 13, 38, 13, "air");
		fill(-3, -1, -3, 3, -1, 3, "oak_planks");
		fill(-3, 0, -3, 3, 3, 3, "spruce_planks");
		fill(-3, 0, -3, 3, 0, 3, "cobblestone");
		fill(-2, 0, -2, 2, 3, 2, "air");
		fill(-4, 4, -4, 4, 4, 4, "dark_oak_planks");
		fill(-3, 5, -3, 3, 5, 3, "dark_oak_planks");
		fill(-2, 1, -3, -1, 2, -3, "glass");
		fill(1, 1, -3, 2, 2, -3, "orange_stained_glass");
		fill(-3, 1, -1, -3, 2, 1, "glass_pane[north=true,south=true]");
		fill(3, 0, 0, 3, 1, 0, "air");
		set(0, 3, 0, "lantern[hanging=true]");
		set(-2, 0, 2, "crafting_table");
		set(-6, 0, -6, "torch");
		set(6, 0, -7, "soul_torch");
		set(5, 0, 2, "copper_block"); set(6, 0, 2, "gold_block"); set(7, 0, 2, "iron_block");
	}

	// ── helpers ──
	private void cmd(String c) { sp.getServer().runCommand(c); }
	private void fill(int a, int b, int c, int d, int e, int f, String s) { cmd("fill " + (x0 + a) + " " + (y0 + b) + " " + (z0 + c) + " " + (x0 + d) + " " + (y0 + e) + " " + (z0 + f) + " minecraft:" + s); }
	private void set(int a, int b, int c, String s) { cmd("setblock " + (x0 + a) + " " + (y0 + b) + " " + (z0 + c) + " minecraft:" + s); }
	private void look(double x, double y, double z, double tx, double ty, double tz) {
		double dx = tx - x, dy = ty - y, dz = tz - z;
		double yaw = Math.toDegrees(Math.atan2(-dx, dz)), pitch = -Math.toDegrees(Math.atan2(dy, Math.hypot(dx, dz)));
		cmd(String.format(java.util.Locale.ROOT, "tp @a %.3f %.3f %.3f %.2f %.2f", x, y - 1.62, z, yaw, pitch));
		ctx.waitTicks(3);
	}
	/** Fast frames while the world loads. */
	private void bare() {
		try {
			Files.writeString(run.resolve("config/iris.properties"), "enableShaders=false\ndisableUpdateMessage=true\n");
			ctx.runOnClient(mc -> iris("reload"));
		} catch (Throwable t) { say("bare: " + t); }
	}
	/** Makes the server finish every chunk around a place. */
	private void generate(String dim, int x, int z, int radius) {
		long t0 = System.currentTimeMillis();
		sp.getServer().runOnServer(s -> {
			for (ServerLevel l : s.getAllLevels()) if (l.dimension().toString().contains(dim))
				for (int i = -radius; i <= radius; i++) for (int k = -radius; k <= radius; k++) l.getChunk((x >> 4) + i, (z >> 4) + k);
		});
		say(dim + " generated in " + (System.currentTimeMillis() - t0) / 1000 + " s");
	}
	private void waitFor(String d) {
		try {
			for (int i = 0; i < 200; i++) {
				if (ctx.computeOnClient(mc -> mc.level != null && mc.player != null && mc.screen == null && mc.level.dimension().toString().contains(d))) return;
				ctx.waitTicks(2);
			}
			say("still not in " + d);
		} catch (Throwable t) { say("waitFor: " + t); }
	}
	private void chunks(int rounds) {
		// a slow client only asks for a chunk now and then: answer for it
		try {
			for (int i = 0; i < rounds; i++) {
				sp.getServer().runOnServer(s -> s.getPlayerList().getPlayers().forEach(q -> q.connection.chunkSender.onChunkBatchReceivedByClient(64f)));
				ctx.waitTicks(3);
			}
			ctx.waitTicks(250);
			say("chunks loaded: " + ctx.computeOnClient(mc -> mc.level.getChunkSource().getLoadedChunksCount()));
		} catch (Throwable t) { say("chunks: " + t); }
	}
	private void say(String s) { System.out.println("[yoiyami] " + s); report.append(s).append('\n'); save(); }
	private void save() { try { Files.writeString(run.resolve("out/report.txt"), report.toString()); } catch (Exception e) { e.printStackTrace(); } }

	private static Object iris(String m) throws Exception { Method f = Class.forName("net.irisshaders.iris.Iris").getMethod(m); return f.invoke(null); }

	private void shot(String name, String profile, Map<String, String> extra, int ticks) { shot(name, "Yoiyami.zip", profile, extra, ticks); }
	private void shot(String name, String pack, String profile, Map<String, String> extra, int ticks) {
		try {
			long t0 = System.currentTimeMillis();
			if (profile != null) {
				Map<String, String> o = new LinkedHashMap<>();
				Properties q = new Properties();
				try (var r = Files.newBufferedReader(run.resolve("profiles/" + profile + ".properties"))) { q.load(r); }
				for (String k : q.stringPropertyNames()) o.put(k, q.getProperty(k));
				o.putAll(extra);
				StringBuilder b = new StringBuilder();
				o.forEach((k, v) -> b.append(k).append('=').append(v).append('\n'));
				Files.writeString(run.resolve("shaderpacks/" + pack + ".txt"), b.toString());
				Files.writeString(run.resolve("config/iris.properties"), "enableShaders=true\nshaderPack=" + pack + "\ndisableUpdateMessage=true\nmaxShadowRenderDistance=32\n");
				ctx.runOnClient(mc -> iris("reload"));
			}
			long t1 = System.currentTimeMillis();
			ctx.waitTicks(ticks);
			long t2 = System.currentTimeMillis();
			String state = ctx.computeOnClient(mc -> {
				Object pm = iris("getPipelineManager");
				Object pl = pm.getClass().getMethod("getPipelineNullable").invoke(pm);
				Optional<?> err = (Optional<?>) iris("getStoredError");
				int gl = org.lwjgl.opengl.GL11.glGetError();
				return (pl == null ? "none" : pl.getClass().getSimpleName()) + " pack=" + iris("getCurrentPackName") + " error=" + err.map(Object::toString).orElse("no") + " gl=" + gl;
			});
			ctx.takeScreenshot(TestScreenshotOptions.of(name).disableCounterPrefix().withDestinationDir(run.resolve("out")));
			say(name + ": " + state + " | load " + (t1 - t0) / 1000 + " s, " + (t2 - t1) / Math.max(ticks, 1) + " ms per tick");
		} catch (Throwable t) {
			say(name + " FAILED: " + t);
		}
	}
}
