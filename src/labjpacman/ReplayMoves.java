package labjpacman;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.List;

import nl.tudelft.jpacman.Launcher;
import nl.tudelft.jpacman.board.Direction;
import nl.tudelft.jpacman.game.Game;
import nl.tudelft.jpacman.level.Player;

/**
 * Avvia JPacman ed esegue un elenco fisso di mosse a intervallo costante, poi stampa un riepilogo
 * e chiude il gioco. Il tempo totale della partita dipende dall'intervallo: per confrontare il costo
 * delle sessioni va usato il tempo passato dentro Game.move, che include le sessioni in-vivo.
 *
 * Argomenti: file delle mosse, mappa da caricare dal classpath.
 */
public final class ReplayMoves {

	private static final long MOVE_INTERVAL_MILLIS = 100;

	private ReplayMoves() {
	}

	public static void main(String[] args) throws IOException, InterruptedException {
		List<Direction> moves = readMoves(args[0]);

		Launcher launcher = new Launcher().withMapFile(args[1]);
		launcher.launch();
		Game game = launcher.getGame();
		Player player = game.getPlayers().get(0);
		game.start();

		int done = 0;
		long moveNanos = 0;
		for (Direction move : moves) {
			if (!game.isInProgress()) {
				break;
			}
			long start = System.nanoTime();
			game.move(player, move);
			moveNanos += System.nanoTime() - start;
			done++;
			Thread.sleep(MOVE_INTERVAL_MILLIS);
		}

		System.out.printf("[Replay] mosse=%d/%d score=%d vivo=%b tempoInMoveMs=%.1f mediaPerMossaMs=%.2f%n",
				done, moves.size(), player.getScore(), player.isAlive(),
				moveNanos / 1e6, done == 0 ? 0 : moveNanos / 1e6 / done);
		System.exit(0);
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
