package labjpacman;

import java.util.Map;
import java.util.Set;
import java.util.TreeMap;
import java.util.WeakHashMap;

import it.cnr.iasi.saks.groucho.common.Context;
import nl.tudelft.jpacman.board.Board;
import nl.tudelft.jpacman.board.Unit;
import nl.tudelft.jpacman.level.Level;
import nl.tudelft.jpacman.npc.Ghost;

/**
 * Governance manager per Level.move: lo stato e' la posizione di tutti i fantasmi.
 * Le mosse del giocatore non vengono valutate.
 *
 * Ogni chiamata e' un tentativo di mossa del fantasma che la esegue, e il manager segnala:
 *  - "fermo": piu' tentativi consecutivi dalla stessa cella, cioe' il fantasma prova a muoversi
 *    ma non ci riesce;
 *  - "senza tentativi": il fantasma non prova piu' a muoversi, cioe' il suo task non gira.
 *
 * Il tracciamento e' per oggetto Ghost, non per nome: con piu' partite nella stessa JVM ci sono
 * piu' Blinky. Le chiavi deboli lasciano raccogliere i fantasmi delle partite finite.
 */
public class GhostStateGovernanceManager extends AbstractJPacmanGovernanceManager {

	private static final int STUCK_ATTEMPTS = 3;
	private static final long SILENCE_MILLIS = 2000;

	private final Map<Ghost, String> lastPosition = new WeakHashMap<>();
	private final Map<Ghost, Integer> stuckAttempts = new WeakHashMap<>();
	private final Map<Ghost, Long> lastAttempt = new WeakHashMap<>();
	private final Set<Ghost> silent = java.util.Collections.newSetFromMap(new WeakHashMap<Ghost, Boolean>());

	@Override
	protected String tag() {
		return "[GhostState] ";
	}

	@Override
	protected Level level(Context context) {
		return (Level) context.getInstrumentedObject();
	}

	@Override
	protected boolean shouldEvaluate(Context context) {
		return context.getOtherReferencesInContext().get(0) instanceof Ghost;
	}

	@Override
	protected String carveState(Context context) {
		Ghost mover = (Ghost) context.getOtherReferencesInContext().get(0);
		Map<String, String> positions = ghostPositions(level(context).getBoard());
		track(mover, positions);
		return state(mover, positions);
	}

	/**
	 * @param mover il fantasma che sta per muoversi
	 * @param positions la cella di ogni fantasma, per nome, letta prima della mossa
	 * @return lo stato: qui la posizione di tutti i fantasmi, ordinati per nome
	 */
	protected String state(Ghost mover, Map<String, String> positions) {
		StringBuilder state = new StringBuilder();
		for (Map.Entry<String, String> ghost : positions.entrySet()) {
			state.append(state.length() == 0 ? "{" : "%")
					.append(ghost.getKey()).append("-->").append(ghost.getValue());
		}
		return state.append("}").toString();
	}

	private Map<String, String> ghostPositions(Board board) {
		Map<String, String> positions = new TreeMap<>();
		for (int x = 0; x < board.getWidth(); x++) {
			for (int y = 0; y < board.getHeight(); y++) {
				for (Unit unit : board.squareAt(x, y).getOccupants()) {
					if (unit instanceof Ghost) {
						positions.put(unit.getClass().getSimpleName(), "(" + x + "," + y + ")");
					}
				}
			}
		}
		return positions;
	}

	private void track(Ghost ghost, Map<String, String> positions) {
		long now = System.currentTimeMillis();
		lastAttempt.put(ghost, now);
		silent.remove(ghost);

		String name = name(ghost);
		String position = positions.get(name);
		int attempts = position.equals(lastPosition.get(ghost)) ? stuckAttempts.getOrDefault(ghost, 0) + 1 : 0;
		if (attempts == STUCK_ATTEMPTS) {
			System.out.println(tag() + name + " fermo in " + position + " da " + attempts + " tentativi");
		} else if (attempts == 0 && stuckAttempts.getOrDefault(ghost, 0) >= STUCK_ATTEMPTS) {
			System.out.println(tag() + name + " ripartito verso " + position + " dopo "
					+ stuckAttempts.get(ghost) + " tentativi");
		}
		lastPosition.put(ghost, position);
		stuckAttempts.put(ghost, attempts);

		for (Map.Entry<Ghost, Long> other : lastAttempt.entrySet()) {
			if (now - other.getValue() > SILENCE_MILLIS && silent.add(other.getKey())) {
				System.out.println(tag() + name(other.getKey()) + " senza tentativi da " + (now - other.getValue()) + " ms");
			}
		}
	}

	protected static String name(Ghost ghost) {
		return ghost.getClass().getSimpleName();
	}
}
