package labjpacman;

import java.io.IOException;
import java.lang.reflect.Field;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Semaphore;

import javax.swing.SwingUtilities;

import it.cnr.iasi.saks.groucho.callback.AbstractGovernanceManager;
import it.cnr.iasi.saks.groucho.callback.GovernanceManagerFactory;
import it.cnr.iasi.saks.groucho.gm_history.GovernanceManagerQueuedByHistory;
import nl.tudelft.jpacman.Launcher;
import nl.tudelft.jpacman.board.Direction;
import nl.tudelft.jpacman.game.Game;
import nl.tudelft.jpacman.level.Player;

/**
 * Gioca una o piu' partite di JPacman nella stessa JVM. Ogni partita esegue un elenco fisso di mosse
 * a intervallo costante, sul proprio thread; alla fine stampa un riepilogo e chiude il gioco.
 * Il tempo totale della partita dipende dall'intervallo: per confrontare il costo delle sessioni va
 * usato il tempo passato dentro Game.move, che include le sessioni in-vivo (anche quelle chieste da
 * altre partite, se la richiesta e' servita dal thread di questa).
 *
 * Le partite condividono il governance manager, quindi la coda e il lock della sessione: una sola
 * sessione alla volta in tutta la JVM, per tutta l'esecuzione.
 *
 * Argomenti: file delle mosse (piu' file separati da ':'), mappa da caricare dal classpath, numero
 * di partite per ogni file (predefinito 1), numero massimo di partite in gioco insieme (predefinito:
 * tutte). Le partite sono numerate da 1 nell'ordine dei file e partono in quell'ordine: appena una
 * finisce ne parte un'altra, finche' non sono state giocate tutte. Ogni partita viene creata solo
 * quando parte, e alla fine viene fermata (fantasmi e ridisegno) e la sua finestra chiusa, cosi' le
 * partite finite non chiedono piu' sessioni e non invocano piu' metodi del gioco.
 *
 * Righe stampate: una [ReplayPartita] per partita e una [Replay] con i totali (mosse, score e tempo
 * sommati, vivo=true solo se tutte le partite sono finite vive, media sul totale delle mosse).
 * Con una sola partita la riga [Replay] e' quella di sempre.
 *
 * Con piu' partite ogni riga di output di una partita comincia con "@p<partita> " (vedi Partite),
 * e prima di [Replay] compare una riga [ReplayThread] per ogni thread di una partita.
 */
public final class ReplayMoves {

	private static final long MOVE_INTERVAL_MILLIS = 100;

	private ReplayMoves() {
	}

	/** Una partita e le sue misure. */
	private static final class Match implements Runnable {
		private final int id;
		private final Launcher launcher;
		private final Game game;
		private final Player player;
		private final String file;
		private final List<Direction> moves;
		/** I thread nati con questa partita (ridisegno e fantasmi), da fermare alla fine. */
		private final List<Thread> ownThreads;
		private final Semaphore slots;
		private int done = 0;
		private long moveNanos = 0;

		Match(int id, Launcher launcher, String file, List<Direction> moves, List<Thread> ownThreads, Semaphore slots) {
			this.id = id;
			this.launcher = launcher;
			this.game = launcher.getGame();
			this.player = game.getPlayers().get(0);
			this.file = file;
			this.moves = moves;
			this.ownThreads = ownThreads;
			this.slots = slots;
		}

		@Override
		public void run() {
			try {
				for (Direction move : moves) {
					if (!game.isInProgress()) {
						break;
					}
					long t0 = System.nanoTime();
					game.move(player, move);
					moveNanos += System.nanoTime() - t0;
					done++;
					Thread.sleep(MOVE_INTERVAL_MILLIS);
				}
			} catch (InterruptedException e) {
				Thread.currentThread().interrupt();
			} finally {
				finish();
				slots.release();
			}
		}

		/** Ferma i fantasmi e il ridisegno della partita e ne chiude la finestra. */
		private void finish() {
			game.stop();
			for (Thread thread : ownThreads) {
				shutdownExecutorOf(thread);
			}
			SwingUtilities.invokeLater(launcher::dispose);
		}
	}

	public static void main(String[] args) throws IOException, InterruptedException {
		String[] files = args[0].split(":");
		int copies = args.length > 2 ? Integer.parseInt(args[2]) : 1;
		int matchCount = files.length * copies;
		int parallel = args.length > 3 ? Math.min(Integer.parseInt(args[3]), matchCount) : matchCount;
		if (matchCount > 1) {
			Partite.install();
			System.out.println("[ReplayPool] partite=" + matchCount + " insieme=" + parallel);
		}

		// Al massimo "parallel" partite in gioco: ognuna prende un posto quando parte e lo libera alla fine
		Semaphore slots = new Semaphore(parallel);
		List<Match> matches = new ArrayList<>();
		List<Thread> threads = new ArrayList<>();
		int id = 0;
		for (String file : files) {
			List<Direction> moves = readMoves(file);
			for (int c = 0; c < copies; c++) {
				id++;
				slots.acquire();
				// Le partite vengono create solo da questo thread, una alla volta: i thread nuovi dopo il
				// launch sono quindi tutti di questa partita
				Set<Thread> before = new HashSet<>(Thread.getAllStackTraces().keySet());
				Launcher launcher = new Launcher().withMapFile(args[1]);
				launcher.launch();
				Game game = launcher.getGame();
				Partite.register(id, game.getLevel());
				game.start();
				// I thread nati con questa partita: ridisegno e fantasmi (gli executor di JPacman).
				// Quelli condivisi, come l'AWT, nascono con la prima partita ma non sono pool-*
				List<Thread> own = new ArrayList<>();
				for (Thread thread : Thread.getAllStackTraces().keySet()) {
					if (!before.contains(thread) && thread.getName().startsWith("pool-")) {
						Partite.registerThread(id, thread);
						own.add(thread);
					}
				}
				Match match = new Match(id, launcher, file, moves, own, slots);
				matches.add(match);
				Thread thread = new Thread(match, "partita-" + id);
				Partite.registerThread(id, thread);
				threads.add(thread);
				thread.start();
			}
		}
		for (Thread thread : threads) {
			thread.join();
		}

		int done = 0;
		int score = 0;
		boolean alive = true;
		int total = 0;
		long moveNanos = 0;
		for (Match match : matches) {
			if (matchCount > 1) {
				System.out.printf("[ReplayPartita] partita=%d mosse=%d/%d score=%d vivo=%b tempoInMoveMs=%.1f mediaPerMossaMs=%.2f file=%s%n",
						match.id, match.done, match.moves.size(), match.player.getScore(), match.player.isAlive(),
						match.moveNanos / 1e6, match.done == 0 ? 0 : match.moveNanos / 1e6 / match.done, match.file);
			}
			total += match.moves.size();
			done += match.done;
			score += match.player.getScore();
			alive &= match.player.isAlive();
			moveNanos += match.moveNanos;
		}
		if (matchCount > 1) {
			System.out.print(Partite.threadLines());
		}
		System.out.printf("[Replay] mosse=%d/%d score=%d vivo=%b tempoInMoveMs=%.1f mediaPerMossaMs=%.2f%s%n",
				done, total, score, alive,
				moveNanos / 1e6, done == 0 ? 0 : moveNanos / 1e6 / done,
				matchCount > 1 ? " partite=" + matchCount : "");
		AbstractGovernanceManager manager = GovernanceManagerFactory.getInstance().getGovernanceManager();
		if (manager instanceof GovernanceManagerQueuedByHistory) {
			System.out.println("[Coda] " + ((GovernanceManagerQueuedByHistory) manager).queueSummary());
		}
		System.exit(0);
	}

	/**
	 * Ferma l'executor che ha creato il thread. JPacman non tiene il riferimento all'executor del
	 * ridisegno (PacManUI.start), quindi lo si ricava dal thread: in Java 8 il Runnable di un thread
	 * di un ThreadPoolExecutor e' un suo Worker, classe interna che punta all'executor (this$0).
	 * shutdown annulla le esecuzioni periodiche future senza interrompere quella in corso: un'interruzione
	 * a meta' di un ridisegno farebbe fallire le chiamate in attesa sul thread di Swing.
	 * Gli executor dei fantasmi sono gia' fermati da Game.stop: rifermarli non ha effetto.
	 */
	private static void shutdownExecutorOf(Thread thread) {
		try {
			Field target = Thread.class.getDeclaredField("target");
			target.setAccessible(true);
			Object worker = target.get(thread);
			if (worker == null) {
				return;
			}
			Field outer = worker.getClass().getDeclaredField("this$0");
			outer.setAccessible(true);
			Object executor = outer.get(worker);
			if (executor instanceof ExecutorService) {
				((ExecutorService) executor).shutdown();
			}
		} catch (ReflectiveOperationException | RuntimeException e) {
			System.out.println("[ReplayPool] executor di " + thread.getName() + " non fermato: " + e);
		}
	}

	private static List<Direction> readMoves(String file) throws IOException {
		List<Direction> moves = new ArrayList<>();
		for (String line : Files.readAllLines(Paths.get(file), StandardCharsets.UTF_8)) {
			String trimmed = line.trim();
			if (trimmed.isEmpty() || trimmed.startsWith("#")) {
				continue;
			}
			String[] parts = trimmed.split("\\s+");
			int times = parts.length > 1 ? Integer.parseInt(parts[1]) : 1;
			for (int i = 0; i < times; i++) {
				moves.add(Direction.valueOf(parts[0]));
			}
		}
		return moves;
	}
}
