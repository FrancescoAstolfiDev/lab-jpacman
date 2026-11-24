package labprofiler;

import java.io.FileNotFoundException;
import java.io.PrintWriter;
import java.io.UnsupportedEncodingException;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ConcurrentLinkedQueue;

/**
 * Raccoglie, per ogni thread, quante volte viene invocato ogni metodo di JPacman e quanto tempo
 * passa al suo interno (tempo inclusivo: comprende i metodi chiamati). Le chiamate a enter/exit
 * sono inserite da ProfilerAgent all'ingresso e prima di ogni uscita dei metodi.
 *
 * Le chiamate fatte durante una sessione in-vivo (dentro InVivoLiveGameSuite.runAll) non vengono
 * contate come chiamate del gioco: sono contate a parte in chiamateInSessione.
 *
 * Alla chiusura della JVM scrive nella directory indicata da -Dlabprofiler.out:
 *   metodi.csv  thread,metodo,chiamate,tempoTotaleNs
 *   flusso.csv  thread,secondo,chiamate
 *   thread.csv  thread,chiamate,chiamateInSessione,primaMs,ultimaMs
 * I tempi di thread.csv sono in millisecondi dall'avvio dell'agent.
 */
public final class Profiler {

	static final long START = System.nanoTime();

	private static final List<String> NAMES = new ArrayList<String>();
	private static final ConcurrentLinkedQueue<ThreadStats> ALL = new ConcurrentLinkedQueue<ThreadStats>();

	private static final ThreadLocal<ThreadStats> LOCAL = new ThreadLocal<ThreadStats>() {
		@Override
		protected ThreadStats initialValue() {
			ThreadStats stats = new ThreadStats(Thread.currentThread().getName());
			ALL.add(stats);
			return stats;
		}
	};

	private Profiler() {
	}

	/** Registra un metodo e restituisce il suo identificativo. Chiamato dal transformer. */
	static synchronized int register(String name) {
		NAMES.add(name);
		return NAMES.size() - 1;
	}

	public static void enter(int id) {
		ThreadStats stats = LOCAL.get();
		long now = System.nanoTime();
		if (stats.inSession > 0) {
			stats.callsInSession++;
			return;
		}
		stats.push(id, now);
		stats.count(id, now);
	}

	public static void exit(int id) {
		long now = System.nanoTime();
		ThreadStats stats = LOCAL.get();
		if (stats.inSession > 0) {
			return;
		}
		stats.pop(id, now);
	}

	public static void sessionEnter() {
		LOCAL.get().inSession++;
	}

	public static void sessionExit() {
		ThreadStats stats = LOCAL.get();
		if (stats.inSession > 0) {
			stats.inSession--;
		}
	}

	/** Scrive i CSV. Registrato come shutdown hook da ProfilerAgent. */
	static void dump(String dir) {
		List<String> names;
		synchronized (Profiler.class) {
			names = new ArrayList<String>(NAMES);
		}
		try {
			PrintWriter methods = new PrintWriter(dir + "/metodi.csv", "UTF-8");
			PrintWriter flow = new PrintWriter(dir + "/flusso.csv", "UTF-8");
			PrintWriter threads = new PrintWriter(dir + "/thread.csv", "UTF-8");
			methods.println("thread,metodo,chiamate,tempoTotaleNs");
			flow.println("thread,secondo,chiamate");
			threads.println("thread,chiamate,chiamateInSessione,primaMs,ultimaMs");
			for (ThreadStats stats : ALL) {
				String thread = stats.name.replace(',', ';');
				long total = 0;
				long[] calls = stats.calls;
				long[] nanos = stats.nanos;
				for (int id = 0; id < calls.length && id < names.size(); id++) {
					if (calls[id] > 0) {
						methods.println(thread + "," + names.get(id) + "," + calls[id] + "," + nanos[id]);
						total += calls[id];
					}
				}
				long[] perSecond = stats.perSecond;
				for (int second = 0; second < perSecond.length; second++) {
					if (perSecond[second] > 0) {
						flow.println(thread + "," + second + "," + perSecond[second]);
					}
				}
				threads.println(thread + "," + total + "," + stats.callsInSession + ","
						+ (stats.first < 0 ? "" : String.format("%.3f", (stats.first - START) / 1e6)) + ","
						+ (stats.first < 0 ? "" : String.format("%.3f", (stats.last - START) / 1e6)));
			}
			methods.close();
			flow.close();
			threads.close();
		} catch (FileNotFoundException | UnsupportedEncodingException e) {
			System.err.println("[Profiler] impossibile scrivere in " + dir + ": " + e);
		}
	}

	/** Dati di un thread: scritti solo dal thread stesso, letti alla chiusura della JVM. */
	static final class ThreadStats {
		final String name;
		long[] calls = new long[512];
		long[] nanos = new long[512];
		long[] perSecond = new long[128];
		int[] stackIds = new int[64];
		long[] stackStarts = new long[64];
		int depth = 0;
		int inSession = 0;
		long callsInSession = 0;
		long first = -1;
		long last = -1;

		ThreadStats(String name) {
			this.name = name;
		}

		void count(int id, long now) {
			if (id >= calls.length) {
				int size = Math.max(id + 1, calls.length * 2);
				calls = java.util.Arrays.copyOf(calls, size);
				nanos = java.util.Arrays.copyOf(nanos, size);
			}
			calls[id]++;
			int second = (int) ((now - START) / 1000000000L);
			if (second >= perSecond.length) {
				perSecond = java.util.Arrays.copyOf(perSecond, Math.max(second + 1, perSecond.length * 2));
			}
			perSecond[second]++;
			if (first < 0) {
				first = now;
			}
			last = now;
		}

		void push(int id, long now) {
			if (depth == stackIds.length) {
				stackIds = java.util.Arrays.copyOf(stackIds, depth * 2);
				stackStarts = java.util.Arrays.copyOf(stackStarts, depth * 2);
			}
			stackIds[depth] = id;
			stackStarts[depth] = now;
			depth++;
		}

		/**
		 * Chiude l'invocazione piu' recente del metodo. Le invocazioni sopra di essa sono uscite con
		 * un'eccezione (exit non e' stato chiamato) e vengono scartate senza tempo.
		 */
		void pop(int id, long now) {
			for (int i = depth - 1; i >= 0; i--) {
				if (stackIds[i] == id) {
					if (id >= nanos.length) {
						return;
					}
					nanos[id] += now - stackStarts[i];
					depth = i;
					return;
				}
			}
		}
	}
}
