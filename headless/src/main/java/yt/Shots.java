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
			boolean big = lake || only.startsWith("naturephoto");
			ctx.getInput().resizeWindow(big ? 1920 : 1280, big ? 1080 : 720);
			ctx.runOnClient(mc -> { mc.options.hideGui = true; mc.options.renderDistance().set(only.startsWith("nature") ? 10 : 7); mc.options.simulationDistance().set(5); });
			say("GL " + ctx.computeOnClient(mc -> org.lwjgl.opengl.GL11.glGetString(org.lwjgl.opengl.GL11.GL_RENDERER) + " | " + org.lwjgl.opengl.GL11.glGetString(org.lwjgl.opengl.GL11.GL_VERSION)));
			sp = lake || only.equals("smoke") || only.equals("debug") || only.equals("things") ? ctx.worldBuilder().create() : ctx.worldBuilder().setUseConsistentSettings(false).adjustSettings(c -> c.setSeed("yoiyami")).create();
			try {
				rules();
				if (lake) lake(); else if (only.equals("debug")) debug(); else if (only.startsWith("nature")) nature(only); else if (only.equals("things")) things(); else scenes(only.equals("smoke"));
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
	// ── the natural world ──
	/** place, time, weather, profile, extra height, wants water */
	private void nature(String which) throws Exception {
		String[][] A = {
			{"forest", "2500", "", "MEDIUM", "0", ""}, {"plains", "11900", "", "MEDIUM", "1", ""}, {"beach", "12300", "", "MEDIUM", "1", "w"},
			{"desert", "6000", "", "MEDIUM", "1", ""}, {"desert", "12200", "rain", "MEDIUM", "1", ""}, {"swamp", "300", "", "MEDIUM", "0", "w"}, {"jungle", "4000", "", "MEDIUM", "0", ""},
			{"snowy_taiga", "2500", "", "MEDIUM", "0", ""}, {"snowy_plains", "5000", "rain", "MEDIUM", "0", ""}, {"dark_forest", "7000", "rain", "MEDIUM", "0", ""}};
		String[][] B = {
			{"cherry_grove", "1000", "", "MEDIUM", "2", ""}, {"jagged_peaks", "1500", "", "MEDIUM", "2", ""}, {"badlands", "12000", "", "MEDIUM", "2", ""}, {"river", "9000", "", "MEDIUM", "1", "w"},
			{"warm_ocean", "5000", "under", "MEDIUM", "0", "w"}, {"ocean", "3000", "under", "MEDIUM", "0", "w"}, {"lush_caves", "5000", "cave", "MEDIUM", "0", ""}, {"dripstone_caves", "5000", "cave", "MEDIUM", "0", ""},
			{"village", "13300", "", "MEDIUM", "5", ""}, {"village", "18000", "", "MEDIUM", "1", ""}, {"village", "4000", "", "HIGH", "3", ""}, {"savanna", "10500", "", "MEDIUM", "1", ""}};
		String[][] C = {
			{"forest", "2500", "", "MEDIUM", "0", "", "SEASONS=4"}, {"forest", "1200", "after", "MEDIUM", "0", ""}, {"meadow", "3500", "", "MEDIUM", "0", ""}, {"snowy_plains", "1200", "", "MEDIUM", "0", ""},
			{"mangrove_swamp", "800", "", "MEDIUM", "0", "w"}, {"windswept_hills", "10800", "", "MEDIUM", "1", ""}, {"sunflower_plains", "2000", "", "LOW", "0", ""}, {"sunflower_plains", "2000", "", "MEDIUM", "0", ""}, {"sunflower_plains", "2000", "", "ULTRA", "0", ""},
			{"badlands", "5000", "", "MEDIUM", "1", ""}, {"badlands", "5000", "rain", "MEDIUM", "1", ""}, {"taiga", "300", "", "MEDIUM", "0", ""}, {"deep_ocean", "12600", "", "MEDIUM", "14", "w"}};
		String[][] D = {
			{"beach", "12300", "", "PHOTO", "1", "w"}, {"cherry_grove", "1000", "", "PHOTO", "2", ""}, {"warm_ocean", "5000", "under", "PHOTO", "0", "w"}, {"forest", "2500", "", "PHOTO", "0", "", "SEASONS=4"}};
		String[][] G = {
			{"jagged_peaks", "1500", "", "PHOTO", "2", ""}, {"river", "9000", "", "PHOTO", "1", "w"}, {"taiga", "300", "", "PHOTO", "0", ""}, {"village", "13300", "", "PHOTO", "1", ""}, {"badlands", "5000", "rain", "PHOTO", "1", ""}};
		if (which.startsWith("naturephoto")) { A = which.endsWith("2") ? G : D; }
		int n = 0; String last = "";
		for (String[] q : which.equals("nature3") ? C : which.equals("nature2") ? B : A) {
			n++;
			String name = String.format("n%s%02d_%s", which.startsWith("naturephoto") ? "p" + which.substring(11) : which.equals("nature3") ? "c" : which.equals("nature2") ? "b" : "a", n, q[0]);
			Map<String, String> more = new LinkedHashMap<>(Map.of("CLOUD_SPEED", "0.0"));
			for (int i = 6; i < q.length; i++) more.put(q[i].split("=")[0], q[i].split("=")[1]);
			try {
				if (!q[0].equals(last)) {
					bare();
					if (!travel(q[0], q[2])) { say(name + ": no such place nearby"); continue; }
					last = q[0];
				}
				time(Integer.parseInt(q[1]));
				if (q[2].equals("after")) { rain(1f); ctx.waitTicks(260); }
				rain(q[2].equals("rain") ? 1f : 0f);
				double[] v = vantage(q[0], q[2], Double.parseDouble(q[4]), q[5].equals("w"));
				say(String.format(java.util.Locale.ROOT, "%s at %.1f %.1f %.1f yaw %.0f score %.1f", name, v[0], v[1], v[2], v[3], v[5]));
				cmd(String.format(java.util.Locale.ROOT, "tp @a %.2f %.2f %.2f %.1f %.1f", v[0], v[1] - 1.62, v[2], v[3], v[4]));
				boolean cave = q[2].equals("cave");
				if (cave) { cmd("gamemode creative @a"); hand("torch", "air"); cmd(String.format(java.util.Locale.ROOT, "tp @a %.2f %.2f %.2f %.1f %.1f", v[0], v[1] - 1.62, v[2], v[3], v[4])); }
				ctx.waitTicks(10);
				shot(name, q[3], more, 30);
				if (cave) { hand("air", "air"); cmd("gamemode spectator @a"); }
			} catch (Throwable t) { say(name + " FAILED " + t); }
		}
	}
	private int px, py, pz;
	private boolean travel(String place, String how) throws Exception {
		int[] p = sp.getServer().computeOnServer(s -> {
			ServerLevel l = s.overworld();
			if (place.equals("village")) { BlockPos b = l.findNearestMapStructure(net.minecraft.tags.StructureTags.VILLAGE, new BlockPos(0, 64, 0), 60, false); return b == null ? null : new int[] {b.getX(), 70, b.getZ()}; }
			var f = l.findClosestBiome3d(h -> h.unwrapKey().map(k -> k.toString().endsWith("minecraft:" + place + "]")).orElse(false), new BlockPos(0, how.equals("cave") ? 20 : 80, 0), 6400, 32, 64);
			return f == null ? null : new int[] {f.getFirst().getX(), f.getFirst().getY(), f.getFirst().getZ()};
		});
		if (p == null) return false;
		px = p[0]; py = p[1]; pz = p[2];
		cmd("tp @a " + px + " 160 " + pz);
		generate("overworld", px, pz, 11);
		chunks(130);
		return true;
	}
	/** Looks for a spot with a view, the way somebody would who wants to take a picture. */
	private double[] vantage(String place, String how, double lift, boolean water) throws Exception {
		return sp.getServer().computeOnServer(s -> {
			ServerLevel l = s.overworld();
			double[] best = {px, 120, pz, 0, 10, -1e9};
			BlockPos.MutableBlockPos m = new BlockPos.MutableBlockPos();
			boolean cave = how.equals("cave"), under = how.equals("under");
			for (int dx = -48; dx <= 48; dx += 6) for (int dz = -48; dz <= 48; dz += 6) for (int lev = 0; lev < (cave ? 14 : 1); lev++) {
				int x = px + dx, z = pz + dz, y;
				if (cave) {
					y = py - 28 + lev * 4;
					if (!l.getBlockState(m.set(x, y, z)).isAir()) continue;
					while (y > l.getMinY() + 2 && l.getBlockState(m.set(x, y - 1, z)).isAir()) y--;
					if (!l.getBlockState(m.set(x, y + 1, z)).isAir() || !l.getBlockState(m.set(x, y + 2, z)).isAir()) continue;
				} else if (under) {
					int top = l.getHeight(Heightmap.Types.WORLD_SURFACE, x, z), fl = l.getHeight(Heightmap.Types.OCEAN_FLOOR, x, z);
					if (top - fl < 7) continue;
					y = fl + 2;
				} else {
					y = l.getHeight(Heightmap.Types.MOTION_BLOCKING, x, z);
					var g = l.getBlockState(m.set(x, y - 1, z));
					if (g.is(net.minecraft.tags.BlockTags.LEAVES) || g.is(net.minecraft.tags.BlockTags.LOGS) || !g.getFluidState().isEmpty()) continue;
				}
				double home = place.equals("village") || l.getBiome(m.set(x, y, z)).unwrapKey().map(Object::toString).orElse("").endsWith("minecraft:" + place + "]") ? 0 : -70;
				double ex = x + .5, ey = y + 1.62 + lift, ez = z + .5;
				if (!cave && !under && !l.getBlockState(m.set(x, (int) Math.floor(ey), z)).isAir()) continue;
				for (int a = 0; a < 16; a++) {
					double yaw = a * 22.5, sum = 0, sq = 0, near = 1e9; int wet = 0, n = 0, own = 0;
					for (int k = -3; k <= 3; k++) for (int j = 0; j < 2; j++) {
						double t = Math.toRadians(yaw + k * 12), pit = Math.toRadians(j == 0 ? 0 : 9), cx = -Math.sin(t) * Math.cos(pit), cy = -Math.sin(pit), cz = Math.cos(t) * Math.cos(pit), d = 1;
						for (; d < 80; d += 1) {
							m.set((int) Math.floor(ex + cx * d), (int) Math.floor(ey + cy * d), (int) Math.floor(ez + cz * d));
							var b = l.getBlockState(m);
							if (!b.getFluidState().isEmpty() && !under) { wet++; break; }
							if (b.isAir() || !b.getFluidState().isEmpty()) continue;
							if (b.canOcclude() || b.is(net.minecraft.tags.BlockTags.LEAVES)) break;
						}
						double c = Math.min(d, cave ? 30 : under ? 40 : 60); sum += c; sq += c * c; n++; near = Math.min(near, d);
						String key = l.getBiome(m).unwrapKey().map(Object::toString).orElse("");
						if (place.equals("village") || key.endsWith("minecraft:" + place + "]")) own++;
					}
					double mean = sum / n, dev = Math.sqrt(Math.max(sq / n - mean * mean, 0));
					double score = home + mean * .6 + dev * 1.6 + own * 3 - (near < 5 ? 25 : 0) + (water ? Math.min(wet, 7) * 6 : -wet * 2);
					if (place.equals("village")) { double t = Math.toRadians(yaw), dd = Math.hypot(ex - px, ez - pz), dot = (-Math.sin(t) * (px - ex) + Math.cos(t) * (pz - ez)) / Math.max(dd, 1); score += dot * 40 - Math.abs(dd - 26); }
					if (score > best[5]) best = new double[] {ex, ey, ez, yaw, cave ? 2 : lift > 3 ? 9 : 3, score};
				}
			}
			return best;
		});
	}

	// ── creatures, things in the hand, effects ──
	private void client(String what, java.util.function.Consumer<net.minecraft.client.Minecraft> f) { try { ctx.runOnClient(f::accept); } catch (Throwable t) { say(what + ": " + t); } }
	private void mob(String type, double x, double z, int yaw, String nbt) { cmd(String.format(java.util.Locale.ROOT, "summon minecraft:%s %.2f %d %.2f {NoAI:1b,Silent:1b,PersistenceRequired:1b,Rotation:[%df,0f]%s}", type, x0 + x, y0, z0 + z, yaw, nbt)); }
	private void stand(double x, double z, double tx, double ty, double tz, String mode) {
		cmd("gamemode " + mode + " @a");
		double ex = x0 + x, ez = z0 + z, dx = x0 + tx - ex, dy = ty - 1.62, dz = z0 + tz - ez;
		cmd(String.format(java.util.Locale.ROOT, "tp @a %.3f %d %.3f %.2f %.2f", ex, y0, ez, Math.toDegrees(Math.atan2(-dx, dz)), -Math.toDegrees(Math.atan2(dy, Math.hypot(dx, dz)))));
		ctx.waitTicks(6);
	}
	private void hand(String main, String off) { cmd("item replace entity @a weapon.mainhand with minecraft:" + main); cmd("item replace entity @a weapon.offhand with minecraft:" + off); ctx.waitTicks(12); }
	private void clearMobs() { cmd("execute as @e[type=!minecraft:player] at @s run tp @s ~ ~-80 ~"); cmd("kill @e[type=!minecraft:player]"); ctx.waitTicks(3); }

	private void things() throws Exception {
		x0 = z0 = 0; y0 = 63;
		sp.getServer().runOnServer(s -> s.overworld().getChunk(0, 0));
		look(x0, y0 + 9, z0 - 18, x0, y0 + 2, z0);
		bare(); generate("overworld", 0, 0, 8); chunks(60);
		build();
		// a street of things behind the house
		int W = 20;
		fill(-24, -1, 16, 24, -1, 60, "smooth_stone"); fill(-24, 0, 16, 24, 14, 60, "air");
		time(3000);
		for (int i = 0; i < 2; i++) {
			mob("cow", -7, 26, 160, ""); mob("sheep", -5, 25, 190, ",Color:14b"); mob("pig", -3, 26, 170, ""); mob("villager", -1, 25, 180, ",VillagerData:{type:\"minecraft:plains\",profession:\"minecraft:librarian\",level:3}");
			mob("iron_golem", 1.4, 26.4, 180, ""); mob("horse", 4, 26, 150, ""); mob("wolf", 5.6, 24.6, 200, ""); mob("slime", 7.4, 25.6, 180, ",Size:2");
			mob("zombie", -6, 29, 180, ""); mob("skeleton", -4, 29, 180, ""); mob("creeper", -2, 29, 180, ",powered:1b"); mob("enderman", 0, 30, 180, ""); mob("spider", 3, 29.5, 180, ""); mob("blaze", 5.4, 29, 180, ""); mob("allay", 7, 29, 180, ""); mob("glow_squid", 9, 28, 180, "");
			if (i == 0) clearMobs();
		}
		cmd("summon minecraft:armor_stand " + (x0 - 9) + " " + y0 + " " + (z0 + 26) + " {Rotation:[180f,0f],ShowArms:1b}");
		for (String[] e : new String[][] {{"head", "diamond_helmet"}, {"chest", "diamond_chestplate"}, {"legs", "netherite_leggings"}, {"feet", "golden_boots"}}) cmd("item replace entity @e[type=minecraft:armor_stand] armor." + e[0] + " with minecraft:" + e[1] + "[enchantments={\"minecraft:protection\":4}]");
		stand(0, 17.5, 0, 1.2, 28, "spectator");
		shot("t01_mobs_day", "MEDIUM", Map.of(), 25);
		time(15000);
		shot("t02_mobs_night", "MEDIUM", Map.of(), 25);
		cmd("effect give @e[type=!minecraft:player] minecraft:glowing 1000"); time(3000);
		shot("t03_mobs_glowing", null, Map.of(), 8);
		clearMobs();

		// special blocks
		fill(-16, -1, 20, 16, -1, 40, "smooth_stone");
		String[] row1 = {"chest[facing=north]", "ender_chest[facing=north]", "enchanting_table", "anvil[facing=west]", "brewing_stand", "bell[facing=north]", "lectern[facing=north]", "decorated_pot", "shulker_box[facing=up]", "conduit[waterlogged=false]", "end_rod", "campfire", "soul_campfire", "candle[candles=4,lit=true]", "oak_sign[rotation=8]{front_text:{has_glowing_text:1b,color:\"cyan\",messages:[\"Yoiyami\",\"glow\",\"\",\"\"]}}", "white_banner[rotation=8]", "skeleton_skull[rotation=8]", "flower_pot", "amethyst_cluster", "sculk_sensor"};
		for (int i = 0; i < row1.length; i++) set(-10 + i, 0, 25, row1[i]);
		String[] row2 = {"ice", "blue_ice", "slime_block", "honey_block", "tinted_glass", "red_stained_glass", "yellow_stained_glass", "green_stained_glass", "blue_stained_glass", "purple_stained_glass", "glass", "sea_lantern", "glowstone", "shroomlight", "magma_block", "crying_obsidian", "copper_bulb[lit=true]", "redstone_block", "diamond_block", "lapis_block"};
		for (int i = 0; i < row2.length; i++) set(-10 + i, 0, 28, row2[i]);
		String[] row3 = {"gold_block", "iron_block", "copper_block", "netherite_block", "emerald_block", "quartz_block", "polished_andesite", "bookshelf", "bricks", "white_wool", "snow_block", "sand", "gravel", "hay_block", "pumpkin", "jack_o_lantern[facing=north]", "furnace[facing=north,lit=true]", "tnt", "white_concrete", "black_concrete"};
		for (int i = 0; i < row3.length; i++) set(-10 + i, 1, 31, row3[i]);
		cmd("summon minecraft:glow_item_frame " + (x0 - 6) + " " + (y0 + 1) + " " + (z0 + 30) + " {Facing:2b,Item:{id:\"minecraft:clock\",count:1}}");
		cmd("summon minecraft:item " + (x0 + 2) + " " + (y0 + 0.2) + " " + (z0 + 23) + " {Item:{id:\"minecraft:diamond_sword\",count:1,components:{\"minecraft:enchantments\":{\"minecraft:sharpness\":5}}},PickupDelay:32767,Age:-32768}");
		cmd("summon minecraft:item " + (x0 - 2) + " " + (y0 + 0.2) + " " + (z0 + 23) + " {Item:{id:\"minecraft:lantern\",count:3},PickupDelay:32767,Age:-32768}");
		time(3000);
		stand(-4.5, 20.5, -4.5, 0.8, 27, "spectator"); shot("t04_blocks_left", "MEDIUM", Map.of(), 25);
		stand(5, 20.5, 5, 0.8, 27, "spectator"); shot("t05_blocks_right", null, Map.of(), 10);
		time(15000);
		stand(-4.5, 20.5, -4.5, 0.8, 27, "spectator"); shot("t06_blocks_left_night", null, Map.of(), 12);
		stand(5, 20.5, 5, 0.8, 27, "spectator"); shot("t07_blocks_right_night", null, Map.of(), 10);

		// portals and a beacon
		fill(-16, 0, 40, 16, 12, 58, "air");
		fill(-8, 0, 50, -5, 4, 50, "obsidian"); fill(-7, 1, 50, -6, 3, 50, "nether_portal[axis=x]");
		fill(2, -2, 46, 4, -2, 48, "iron_block"); set(3, -1, 47, "beacon"); set(3, 0, 47, "air");
		for (int i = 0; i < 3; i++) { set(8 + i, 0, 44, "end_portal_frame[facing=south,eye=true]"); set(8 + i, 0, 48, "end_portal_frame[facing=north,eye=true]"); set(7, 0, 45 + i, "end_portal_frame[facing=east,eye=true]"); set(11, 0, 45 + i, "end_portal_frame[facing=west,eye=true]"); }
		fill(8, 0, 45, 10, 0, 47, "end_portal");
		stand(0, 39, 0.5, 2.2, 48, "spectator"); ctx.waitTicks(100); shot("t08_portals_night", "MEDIUM", Map.of(), 25);
		view(x0 + 9.5, y0 + 4.5, z0 + 41, 0, 40); shot("t08b_end_portal", null, Map.of(), 10);
		stand(0, 39, 0.5, 2.2, 48, "spectator"); time(4000); shot("t09_portals_day", null, Map.of(), 10);

		// the hand, on foot, with the hotbar showing
		client("hud", mc -> mc.options.hideGui = false);
		time(16500);
		stand(-9, -9, 0, 1.0, 0, "creative");
		hand("torch", "air"); shot("t10_hand_torch_night", "MEDIUM", Map.of(), 25);
		hand("diamond_sword[enchantments={\"minecraft:sharpness\":5}]", "shield"); time(3000); shot("t11_hand_sword_day", null, Map.of(), 12);
		hand("filled_map", "red_stained_glass"); shot("t12_hand_map_glass", null, Map.of(), 12);
		hand("lantern", "soul_torch"); time(16500); stand(5, -5, -6, 1, -8, "creative"); shot("t13_hand_two_lamps", null, Map.of(), 12);
		// somebody with armour, from outside
		hand("diamond_sword[enchantments={\"minecraft:sharpness\":5}]", "torch");
		cmd("item replace entity @a armor.chest with minecraft:iron_chestplate"); cmd("item replace entity @a armor.head with minecraft:golden_helmet");
		client("camera", mc -> mc.options.setCameraType(net.minecraft.client.CameraType.THIRD_PERSON_FRONT)); shot("t14_third_person_night", null, Map.of(), 12);
		time(2500); shot("t15_third_person_day", null, Map.of(), 12);
		// light that moves: a player with a torch behind the house corner, burning and glowing creatures, a dropped lantern
		hand("torch", "air"); time(16500); client("hud", mc -> mc.options.hideGui = true);
		client("camera", mc -> mc.options.setCameraType(net.minecraft.client.CameraType.THIRD_PERSON_BACK)); stand(-6.5, 4, -3, 1.0, -8, "creative"); shot("t30_live_player", null, Map.of(), 30);
		client("camera", mc -> mc.options.setCameraType(net.minecraft.client.CameraType.FIRST_PERSON)); hand("air", "air"); cmd("gamemode spectator @a");
		set(-6, 0, -6, "air"); set(6, 0, -7, "air"); set(0, 3, 0, "air");
		mob("zombie", -4.5, -5.5, 160, ",Fire:32000s,HasVisualFire:1b"); mob("blaze", 5, -6, 200, "");
		cmd("summon minecraft:item " + (x0 + 0.5) + " " + (y0 + 0.1) + " " + (z0 - 7.5) + " {Item:{id:\"minecraft:soul_lantern\",count:1},PickupDelay:32767,Age:-32768}");
		view(x0 + 0.5, y0 + 3.4, z0 - 13.5, 0, 14); shot("t31_live_creatures", null, Map.of(), 30);
		clearMobs(); ctx.waitTicks(20); shot("t32_live_gone", null, Map.of(), 20);
		set(-6, 0, -6, "torch"); set(6, 0, -7, "soul_torch"); set(0, 3, 0, "lantern[hanging=true]"); client("hud", mc -> mc.options.hideGui = false);

		// water: from above, on it, and below
		fill(-12, -9, -40, 12, -1, -16, "sandstone"); fill(-11, -8, -39, 11, -1, -17, "water"); fill(-12, 0, -40, 12, 6, -16, "air");
		for (int i = 0; i < 12; i++) set(-8 + i * 7 % 17, -8, -36 + i * 5 % 17, i % 3 == 0 ? "sea_pickle[pickles=4,waterlogged=true]" : "seagrass");
		set(4, -7, -30, "sea_lantern"); set(-3, -1, -20, "lily_pad"); set(-3, 0, -20, "lily_pad"); set(-2, 0, -21, "lily_pad");
		hand("air", "air");
		cmd("summon minecraft:oak_boat " + (x0 + 1) + " " + y0 + " " + (z0 - 22)); mob("cod", 3, -26, 0, ""); mob("dolphin", -4, -27, 60, ""); mob("glow_squid", 0, -26, 0, "");
		ctx.waitTicks(20);
		client("hud", mc -> mc.options.hideGui = true);
		stand(-1, -14.5, 1, -1.0, -24, "spectator"); shot("t16_water_boat", "MEDIUM", Map.of(), 25);
		cmd("gamemode spectator @a"); view(x0 - 6, y0 - 4, z0 - 20, 205, -8); shot("t17_under_water", null, Map.of(), 14);
		view(x0 + 0, y0 - 6, z0 - 34, 0, -48); shot("t18_under_water_up", null, Map.of(), 8);
		time(15000); view(x0 - 6, y0 - 4, z0 - 20, 205, 8); shot("t19_under_water_night", null, Map.of(), 14);
		clearMobs();

		// what happens to the eyes
		time(16500); cmd("gamemode creative @a"); stand(-9, -9, 0, 1.0, 0, "creative");
		for (String[] e : new String[][] {{"night_vision", "t20"}, {"blindness", "t21"}, {"darkness", "t22"}}) { cmd("effect give @a minecraft:" + e[0] + " 60 0 true"); ctx.waitTicks(24); shot(e[1] + "_" + e[0], null, Map.of(), 8); cmd("effect clear @a"); ctx.waitTicks(24); }
		time(3000);
		set(-9, 0, -9, "powder_snow"); set(-9, 1, -9, "powder_snow"); stand(-8.5, -8.5, 0, 1.0, 0, "spectator"); shot("t23_powder_snow", null, Map.of(), 8);
		set(-9, 0, -9, "lava"); set(-9, 1, -9, "lava"); shot("t24_in_lava", null, Map.of(), 8);
		set(-9, 0, -9, "air"); set(-9, 1, -9, "air");

		// particles, lightning, outline, screens
		stand(-9, -9, 0, 1.0, 0, "creative"); client("hud", mc -> mc.options.hideGui = false);
		for (int i = 0; i < 2; i++) { cmd("particle minecraft:explosion " + (x0 - 2) + " " + (y0 + 1) + " " + (z0 - 6) + " 0.5 0.5 0.5 0 4 force"); cmd("particle minecraft:witch " + (x0 - 6) + " " + (y0 + 1) + " " + (z0 - 5) + " 0.4 0.4 0.4 0 40 force"); cmd("particle minecraft:campfire_signal_smoke " + (x0 - 4) + " " + (y0 + 1) + " " + (z0 - 7) + " 0.3 0.5 0.3 0.01 14 force"); cmd("particle minecraft:end_rod " + (x0 - 7) + " " + (y0 + 1) + " " + (z0 - 3) + " 0.4 0.4 0.4 0.02 30 force"); cmd("particle minecraft:flame " + (x0 - 5) + " " + (y0 + 1) + " " + (z0 - 6) + " 0.4 0.4 0.4 0.02 30 force"); ctx.waitTicks(3); }
		shot("t25_particles_day", null, Map.of(), 1);
		time(16500); ctx.waitTicks(60);
		for (int i = 0; i < 2; i++) { cmd("particle minecraft:witch " + (x0 - 6) + " " + (y0 + 1) + " " + (z0 - 5) + " 0.4 0.4 0.4 0 40 force"); cmd("particle minecraft:campfire_signal_smoke " + (x0 - 4) + " " + (y0 + 1) + " " + (z0 - 7) + " 0.3 0.5 0.3 0.01 14 force"); cmd("particle minecraft:end_rod " + (x0 - 7) + " " + (y0 + 1) + " " + (z0 - 3) + " 0.4 0.4 0.4 0.02 30 force"); cmd("particle minecraft:flame " + (x0 - 5) + " " + (y0 + 1) + " " + (z0 - 6) + " 0.4 0.4 0.4 0.02 30 force"); ctx.waitTicks(3); }
		shot("t26_particles_night", null, Map.of(), 1);
		cmd("weather thunder 100000"); sp.getServer().runOnServer(s -> { s.overworld().setRainLevel(1f); s.overworld().setThunderLevel(1f); }); client("rain", mc -> { mc.level.setRainLevel(1f); mc.level.setThunderLevel(1f); });
		ctx.waitTicks(20); cmd("summon minecraft:lightning_bolt " + (x0 + 14) + " " + y0 + " " + (z0 + 12)); ctx.waitTicks(2); shot("t27_lightning", null, Map.of(), 1);
		rain(0f); client("thunder", mc -> mc.level.setThunderLevel(0f)); sp.getServer().runOnServer(s -> s.overworld().setThunderLevel(0f)); time(3000);
		stand(-3, -6, -2, 0.5, -3, "creative"); shot("t28_block_outline", null, Map.of(), 20);
		client("screen", mc -> mc.setScreen(new net.minecraft.client.gui.screens.PauseScreen(true))); ctx.waitTicks(4); shot("t29_menu", null, Map.of(), 6);
		client("screen", mc -> mc.setScreen(null));
		client("hud", mc -> mc.options.hideGui = true); cmd("gamemode spectator @a");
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
