package labjpacman;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.OutputStream;
import java.io.PrintStream;
import java.nio.charset.StandardCharsets;
import java.util.Collections;
import java.util.IdentityHashMap;
import java.util.Map;
import java.util.WeakHashMap;

import nl.tudelft.jpacman.level.Level;

/**
 * Con piu' partite nella stessa JVM, dice a quale partita appartiene una riga di output.
 *
 * Ogni partita registra il proprio Level e i propri thread (quello che esegue le mosse, quelli
 * dei fantasmi e quello del ridisegno). Una sessione in-vivo appartiene alla partita del Level
 * su cui e' stata chiesta, qualunque sia il thread che la serve: il governance manager lo indica
 * con sessionStart/sessionEnd.
 *
 * Dopo install(), ogni riga stampata su System.out e System.err da un thread che appartiene a una
 * partita (o che sta servendo una sua sessione) comincia con "@p<partita> ". Le righe dei thread
 * condivisi (main, AWT, agent) restano senza prefisso. lab-jpacman.sh usa il prefisso per dividere
 * il log in un log per partita.
 */
public final class Partite {

	private static final Map<Level, Integer> LEVELS = Collections.synchronizedMap(new IdentityHashMap<Level, Integer>());
	private static final Map<Thread, Integer> THREADS = Collections.synchronizedMap(new WeakHashMap<Thread, Integer>());
	private static final ThreadLocal<Integer> SESSION = new ThreadLocal<>();

	private Partite() {
	}

	static void register(int match, Level level) {
		LEVELS.put(level, match);
	}

	static void registerThread(int match, Thread thread) {
		THREADS.put(thread, match);
	}

	/** @return la partita della sessione precedente su questo thread, da passare a sessionEnd. */
	static Integer sessionStart(Level level) {
		Integer previous = SESSION.get();
		Integer match = level == null ? null : LEVELS.get(level);
		if (match != null) {
			SESSION.set(match);
		}
		return previous;
	}

	static void sessionEnd(Integer previous) {
		if (previous == null) {
			SESSION.remove();
		} else {
			SESSION.set(previous);
		}
	}

	/** @return la partita a cui appartiene il thread corrente, oppure null se e' condiviso. */
	static Integer current() {
		Integer session = SESSION.get();
		return session != null ? session : THREADS.get(Thread.currentThread());
	}

	/** @return i thread registrati, come righe "[ReplayThread] partita=<n> thread=<nome>". */
	static String threadLines() {
		StringBuilder lines = new StringBuilder();
		synchronized (THREADS) {
			for (Map.Entry<Thread, Integer> entry : THREADS.entrySet()) {
				lines.append("[ReplayThread] partita=").append(entry.getValue())
						.append(" thread=").append(entry.getKey().getName().replace(',', ';')).append('\n');
			}
		}
		return lines.toString();
	}

	static void install() {
		Object lock = new Object();
		System.setOut(new PrintStream(new Prefixer(System.out, lock), true));
		System.setErr(new PrintStream(new Prefixer(System.err, lock), true));
	}

	/** Raccoglie i byte di ogni thread fino alla fine della riga, poi la scrive tutta insieme. */
	private static final class Prefixer extends OutputStream {
		private final OutputStream out;
		private final Object lock;
		private final ThreadLocal<ByteArrayOutputStream> line = new ThreadLocal<ByteArrayOutputStream>() {
			@Override
			protected ByteArrayOutputStream initialValue() {
				return new ByteArrayOutputStream(256);
			}
		};

		Prefixer(OutputStream out, Object lock) {
			this.out = out;
			this.lock = lock;
		}

		@Override
		public void write(int b) throws IOException {
			ByteArrayOutputStream buffer = line.get();
			buffer.write(b);
			if (b == '\n') {
				emit(buffer);
			}
		}

		@Override
		public void write(byte[] b, int off, int len) throws IOException {
			ByteArrayOutputStream buffer = line.get();
			int start = off;
			for (int i = off; i < off + len; i++) {
				if (b[i] == '\n') {
					buffer.write(b, start, i + 1 - start);
					emit(buffer);
					start = i + 1;
				}
			}
			buffer.write(b, start, off + len - start);
		}

		private void emit(ByteArrayOutputStream buffer) throws IOException {
			Integer match = current();
			synchronized (lock) {
				if (match != null) {
					out.write(("@p" + match + " ").getBytes(StandardCharsets.UTF_8));
				}
				buffer.writeTo(out);
				out.flush();
			}
			buffer.reset();
		}

		@Override
		public void flush() throws IOException {
			// Le righe incomplete restano nel buffer del loro thread fino al prossimo a capo
			synchronized (lock) {
				out.flush();
			}
		}
	}
}
