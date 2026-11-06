package labjpacman;

import java.lang.reflect.Field;
import java.util.Random;

import it.cnr.iasi.saks.groucho.callback.SimpleGovernanceManager;
import it.cnr.iasi.saks.groucho.common.Context;
import it.cnr.iasi.saks.groucho.lsh.StateObserverLSH;
import it.cnr.iasi.saks.groucho.lsh.rest_client.StateObserverRestClientFactory;
import nl.tudelft.jpacman.board.Board;
import nl.tudelft.jpacman.board.Square;
import nl.tudelft.jpacman.level.Level;

/**
 * Base dei governance manager di JPacman: le sottoclassi costruiscono lo stato, e la suite si
 * attiva in uno di due modi. Di default solo se groucho-lsh-rest considera nuovo lo stato; con la
 * proprieta' di sistema labjpacman.activation.probability, invece, con quella probabilita' a ogni
 * chiamata valutata, indipendentemente dallo stato e senza contattare il server.
 * Lo stato non viene dallo StateCarver perche' le coordinate non sono un campo: Square non conosce
 * la propria posizione.
 *
 * La sessione gira senza attendere la pausa degli altri thread, perche' CrochetMethodVisitor
 * crea il Context sempre con pauseOtherThreads=true ignorando il JSON. Tiene invece il moveLock
 * di Level: i metodi agganciati non lo possiedono ancora, e senza di esso il rollback di CROCHET
 * potrebbe annullare le mosse fatte da altri thread durante la sessione.
 *
 * Le suite possono chiamare i metodi agganciati: quelle chiamate non aprono un'altra sessione.
 * GROUCHO non le esclude da solo: il blocco della sessione e' rientrante, e la chiamata annidata
 * lo rilascerebbe uscendo.
 */
public abstract class AbstractJPacmanGovernanceManager extends SimpleGovernanceManager {

	private static final String PROBABILITY_PROPERTY = "labjpacman.activation.probability";
	private static final String SEED_PROPERTY = "labjpacman.activation.seed";

	private static final ThreadLocal<Boolean> IN_SESSION = ThreadLocal.withInitial(() -> false);

	private final Double probability;
	private final Random random;
	private final StateObserverLSH obsLSH;
	private String state;

	protected AbstractJPacmanGovernanceManager() {
		String value = System.getProperty(PROBABILITY_PROPERTY);
		this.probability = value == null ? null : Double.valueOf(value);
		String seed = System.getProperty(SEED_PROPERTY);
		this.random = seed == null ? new Random() : new Random(Long.parseLong(seed));
		this.obsLSH = value == null ? new StateObserverRestClientFactory().getStateObserverLSH() : null;
	}

	/** @return il prefisso delle righe stampate da questo manager. */
	protected abstract String tag();

	/** @return il livello del metodo intercettato. */
	protected abstract Level level(Context context);

	/** @return lo stato da valutare, oppure null se questa chiamata non va valutata. */
	protected abstract String carveState(Context context);

	@Override
	public void runInvivoTestingSession(Context context) {
		if (context == null) {
			super.runInvivoTestingSession(context);
			return;
		}
		if (IN_SESSION.get()) {
			return;
		}
		Context noPause = new Context(context.getInstrumentedObject(), context.getInstrumentedClassName(),
				context.getInstrumentedMethodName(), context.getInvivoTestClass(), context.getInvivoTest(),
				false, context.getMaxCarvingDepth());
		noPause.setOtherReferencesInContext(context.getOtherReferencesInContext());

		IN_SESSION.set(true);
		try {
			synchronized (moveLock(level(context))) {
				super.runInvivoTestingSession(noPause);
			}
		} finally {
			IN_SESSION.set(false);
		}
	}

	@Override
	public boolean evaluateActivation(Context context) {
		// Le mosse vengono richieste anche a gioco fermo, quando non hanno alcun effetto
		if (context == null || !level(context).isInProgress()) {
			return false;
		}
		try {
			this.state = carveState(context);
			if (this.state == null) {
				return false;
			}
			if (this.probability != null) {
				boolean activated = this.random.nextDouble() < this.probability;
				System.out.println(tag() + "stato: " + this.state + " -> attivata: " + activated
						+ " (p=" + this.probability + ")");
				return activated;
			}
			boolean isUnknown = this.obsLSH.isStateUnknown(this.state);
			System.out.println(tag() + "stato: " + this.state + " -> nuovo: " + isUnknown);
			return isUnknown;
		} catch (Exception e) {
			// server non raggiungibile o errore: nessuna sessione in-vivo
			System.out.println(tag() + "errore verso il server: " + e);
			return false;
		}
	}

	@Override
	protected void doInvivoTestingSession(Context context) {
		super.doInvivoTestingSession(context);
		if (this.obsLSH == null) {
			return;
		}
		try {
			this.obsLSH.markState(this.state);
		} catch (Exception e) {
			throw new RuntimeException(e);
		}
	}

	protected int[] findTile(Board board, Square square) {
		for (int x = 0; x < board.getWidth(); x++) {
			for (int y = 0; y < board.getHeight(); y++) {
				if (board.squareAt(x, y) == square) {
					return new int[] { x, y };
				}
			}
		}
		throw new IllegalStateException("Casella non presente nella board");
	}

	private Object moveLock(Level level) {
		try {
			Field field = Level.class.getDeclaredField("moveLock");
			field.setAccessible(true);
			return field.get(level);
		} catch (ReflectiveOperationException e) {
			throw new IllegalStateException(e);
		}
	}
}
