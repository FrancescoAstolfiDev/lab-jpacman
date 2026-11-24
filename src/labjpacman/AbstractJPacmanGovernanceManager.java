package labjpacman;

import java.lang.reflect.Field;

import it.cnr.iasi.saks.groucho.common.Context;
import it.cnr.iasi.saks.groucho.gm_history.GovernanceManagerQueuedByHistory;
import nl.tudelft.jpacman.board.Board;
import nl.tudelft.jpacman.board.Square;
import nl.tudelft.jpacman.level.Level;

/**
 * Base dei governance manager di JPacman. Le sottoclassi costruiscono lo stato; il resto viene
 * da GovernanceManagerQueuedByHistory di groucho-lab:
 *  - attivazione: di default solo se groucho-lsh-rest considera nuovo lo stato; con una
 *    probabilita' p, invece, con probabilita' p a ogni chiamata valutata, senza contattare il server;
 *  - coda: le richieste che arrivano mentre e' in corso una sessione vengono accodate (al massimo k)
 *    invece di essere scartate.
 * I parametri arrivano da lab-jpacman.sh come proprieta' di sistema:
 * groucho.lab.governance.activation.probability, groucho.lab.governance.activation.seed,
 * groucho.lab.governance.queue.size.
 *
 * Lo stato non viene dallo StateCarver perche' le coordinate non sono un campo: Square non conosce
 * la propria posizione.
 *
 * La sessione gira senza attendere la pausa degli altri thread, perche' CrochetMethodVisitor
 * crea il Context sempre con pauseOtherThreads=true ignorando il JSON. Tiene invece il moveLock
 * di Level: i metodi agganciati non lo possiedono ancora, e senza di esso il rollback di CROCHET
 * potrebbe annullare le mosse fatte da altri thread durante la sessione.
 *
 * Le suite possono chiamare i metodi agganciati: quelle chiamate non aprono un'altra sessione,
 * perche' GovernanceManagerQueuedByHistory ignora le richieste del thread che sta servendo la coda.
 */
public abstract class AbstractJPacmanGovernanceManager extends GovernanceManagerQueuedByHistory {

	protected AbstractJPacmanGovernanceManager() {
		super();
	}

	/** @return il prefisso delle righe stampate da questo manager. */
	@Override
	protected abstract String tag();

	/** @return il livello del metodo intercettato. */
	protected abstract Level level(Context context);

	/** @return lo stato da valutare, oppure null se questa chiamata non va valutata. */
	@Override
	protected abstract String carveState(Context context);

	@Override
	protected void executeSession(Context context) {
		if (context == null) {
			super.executeSession(context);
			return;
		}
		Context noPause = new Context(context.getInstrumentedObject(), context.getInstrumentedClassName(),
				context.getInstrumentedMethodName(), context.getInvivoTestClass(), context.getInvivoTest(),
				false, context.getMaxCarvingDepth());
		noPause.setOtherReferencesInContext(context.getOtherReferencesInContext());

		// Con piu' partite nella stessa JVM l'output della sessione va alla partita che l'ha chiesta,
		// anche se a servirla e' il thread di un'altra partita
		Level level = level(context);
		Integer previous = Partite.sessionStart(level);
		try {
			synchronized (moveLock(level)) {
				super.executeSession(noPause);
			}
		} finally {
			Partite.sessionEnd(previous);
		}
	}

	/**
	 * Punto d'ingresso della callback di GROUCHO (CrochetMethodVisitor.invokeCallback), eseguito dal
	 * thread che chiama il metodo annotato prima del corpo del metodo. GovernanceManagerQueuedByHistory
	 * accoda qui ogni richiesta e la valuta solo quando la serve: il filtro di shouldEvaluate va quindi
	 * applicato prima, altrimenti le invocazioni escluse (per esempio le mosse di Pac-Man) entrano
	 * comunque nella coda e aspettano dietro le sessioni.
	 * Una chiamata scartata qui prosegue direttamente nel metodo annotato.
	 */
	@Override
	public void runInvivoTestingSession(Context context) {
		if (context != null && !shouldEvaluate(context)) {
			return;
		}
		super.runInvivoTestingSession(context);
	}

	/**
	 * @return false se questa invocazione non va valutata, indipendentemente dallo stato.
	 * Chiamato prima della coda (runInvivoTestingSession): un false lascia proseguire la chiamata
	 * senza accodarla. Il default e' true; le sottoclassi che devono filtrare per tipo di invocatore
	 * lo sovrascrivono.
	 */
	protected boolean shouldEvaluate(Context context) {
		return true;
	}

	@Override
	public boolean evaluateActivation(Context context) {
		// Le mosse vengono richieste anche a gioco fermo, quando non hanno alcun effetto
		if (context == null || !level(context).isInProgress() || !shouldEvaluate(context)) {
			return false;
		}
		return super.evaluateActivation(context);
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
