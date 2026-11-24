package labjpacman;

import java.util.Map;

import nl.tudelft.jpacman.npc.Ghost;

/**
 * Governance manager per Level.move: lo stato e' il solo fantasma che sta per muoversi, cioe' il suo
 * nome e la sua cella, letti prima della mossa. Le mosse del giocatore non vengono valutate.
 *
 * Va usato con la suite InVivoLiveGameSuite.runOnMover (model-fantasma.json), che controlla il
 * giocatore e solo il fantasma che si muove: cosi' l'esito della sessione dipende dallo stesso
 * fantasma descritto dallo stato. Gli stati possibili sono al piu' 4 x le celle percorribili.
 *
 * Il controllo dei fantasmi fermi o senza tentativi e' quello di GhostStateGovernanceManager.
 */
public class SingleGhostStateGovernanceManager extends GhostStateGovernanceManager {

	@Override
	protected String tag() {
		return "[SingleGhostState] ";
	}

	@Override
	protected String state(Ghost mover, Map<String, String> positions) {
		String name = name(mover);
		return "{ghost-->" + name + "%tile-->" + positions.get(name) + "}";
	}
}
