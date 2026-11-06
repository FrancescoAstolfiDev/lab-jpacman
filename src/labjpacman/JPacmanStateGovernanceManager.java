package labjpacman;

import it.cnr.iasi.saks.groucho.common.Context;
import nl.tudelft.jpacman.game.Game;
import nl.tudelft.jpacman.level.Level;
import nl.tudelft.jpacman.level.Player;

/**
 * Governance manager per Game.move: lo stato e' quello di Pac-Man (tile, direzione).
 */
public class JPacmanStateGovernanceManager extends AbstractJPacmanGovernanceManager {

	@Override
	protected String tag() {
		return "[JPacmanState] ";
	}

	@Override
	protected Level level(Context context) {
		return ((Game) context.getInstrumentedObject()).getLevel();
	}

	@Override
	protected String carveState(Context context) {
		Game game = (Game) context.getInstrumentedObject();
		Player player = game.getPlayers().get(0);
		int[] tile = findTile(game.getLevel().getBoard(), player.getSquare());
		return "{direction-->" + player.getDirection()
				+ "%tileX-->" + tile[0] + "%tileY-->" + tile[1] + "}";
	}
}
