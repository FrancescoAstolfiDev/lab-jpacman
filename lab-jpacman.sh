#!/bin/bash
#
# Lancia JPacman sulla JRE di CROCHET con gli agent di GROUCHO. L'annotazione @TestableInVivo
# viene aggiunta a runtime dall'agent di groucho-lab leggendo il JSON della sessione scelta.
#
# Ordine degli agent (come in groucho-lab/invivo-demo-json.sh):
#   1. CROCHET       checkpoint/rollback
#   2. groucho-lab   legge il JSON e aggiunge @TestableInVivo
#   3. groucho-core  vede l'annotazione e inietta la chiamata al test in-vivo
#
#   ./lab-jpacman.sh <sessione> [p=<probabilita'> [seed=<intero>]] [k=<intero>] [attesa=si|no] [mosse[=<file>[:<file>...]] [partite=<n>] [paralleli=<n>] [senza-fantasmi] [reset-lsh]] [tutto|debug]
#
# Sessione (obbligatoria), cioe' l'oggetto della sessione in-vivo:
#   gioco      stato di Pac-Man (tile, direzione), catturato a ogni mossa del giocatore
#   fantasmi   posizione di tutti i fantasmi, catturata a ogni loro tentativo di mossa
#   fantasma   solo il fantasma che sta per muoversi (nome e cella), catturato a ogni suo tentativo di
#              mossa; la suite controlla il giocatore e solo quel fantasma
#
# Attivazione (facoltativa):
#   niente     la suite parte solo se il server LSH considera nuovo lo stato (server necessario)
#   p=0.2      la suite parte con probabilita' 0.2 a ogni chiamata valutata (server non necessario)
#
#   seed=42    con p=, rende riproducibile la sequenza delle estrazioni casuali
#
# I parametri arrivano a GovernanceManagerQueuedByHistory (groucho-lab), da cui derivano i manager
# di questo laboratorio, come proprieta' di sistema groucho.lab.governance.*.
#
# Coda delle sessioni (facoltativa):
#   k=5        le richieste che arrivano mentre e' in corso una sessione vengono accodate, al massimo 5;
#              oltre vengono scartate. Senza k= la coda ha 10 posti. Conta solo con piu' thread che
#              chiedono sessioni: le sessioni fantasmi e fantasma, oppure piu' partite con partite=.
#   attesa=si  (predefinito) chi chiede una sessione resta fermo finche' la sua richiesta non e' stata
#              servita, quindi la sessione vede lo stato del momento della richiesta.
#   attesa=no  chi chiede una sessione accoda e prosegue: la sessione vedra' uno stato successivo.
#
# Misurazioni (facoltative): il gioco esegue da solo un elenco fisso di mosse, poi si chiude e
# stampa un riepilogo. A ogni esecuzione riproduce le stesse mosse, ma non la stessa partita:
# i fantasmi restano casuali. Per una partita identica serve senza-fantasmi.
#   mosse            usa mosse/percorso-completo.txt
#   mosse=<file>     usa un altro elenco di mosse
#   mosse=<f1>:<f2>  gioca una partita per file nella stessa JVM. Condividono il governance manager:
#                    una sessione alla volta e una sola coda per tutte
#   partite=3        gioca 3 partite nella stessa JVM per ogni file di mosse, con le stesse mosse
#   paralleli=4      con piu' partite, al massimo 4 in gioco insieme: appena una finisce parte la
#                    successiva (nell'ordine dei file). Senza paralleli= partono tutte insieme
#   senza-fantasmi   usa board-senza-fantasmi.txt, solo con la sessione gioco
#   reset-lsh        azzera gli stati salvati dal server LSH prima di iniziare
#
# Output (facoltativo):
#   niente     mostra solo stati catturati, attivazioni della suite ed errori
#   tutto      mostra tutto l'output degli agent
#   debug      come niente, ma attende un debugger su localhost:5005
#
# L'output completo finisce sempre in lab-jpacman.log, in questa directory, o nel file indicato da LAB_JPACMAN_LOG.
# Con piu' partite nella stessa JVM le righe di ogni partita cominciano con "@p<n> " (n da 1, nell'ordine
# dei file); a fine esecuzione il log viene diviso anche in <log senza .log>.<n>.log, uno per partita,
# con le righe della partita senza prefisso e quelle condivise (senza prefisso, per esempio "Annotating
# as"), e compare una riga [Riepilogo] partita=<n> ... per partita oltre a quella con i totali.
# LAB_JPACMAN_JAVA_OPTS aggiunge opzioni alla JVM dopo gli agent di GROUCHO (lo usa misure.sh per il profiler).
#
# Prerequisiti:
#   - groucho:          mvn install -pl groucho-core,lsh-invivo,groucho-lsh-rest,groucho-lab -DskipTests
#   - jpacman-framework: mvn clean install -DskipTests
#   - server LSH attivo: groucho/groucho-lab/lsh-rest-server.sh

HERE="$(cd "$(dirname "$0")" && pwd)"
TESI="$(dirname "$HERE")"
ROOT="$TESI/groucho"
JPACMAN="$TESI/jpacman-framework/target"
CROCHET="$ROOT/groucho-crochet/target"
CORE="$ROOT/groucho-core/target"
LAB="$ROOT/groucho-lab/target"
CRIJ_JAR="$CROCHET/CRIJ-0.0.1-SNAPSHOT.jar"
CORE_JAR="$CORE/groucho-core-1.0-SNAPSHOT.jar"
LAB_JAR="$LAB/groucho-lab-1.0-SNAPSHOT.jar"
JPACMAN_JAR="$JPACMAN/jpacman-framework-8.1.1.jar"
JACKSON="$LAB/dependency/jackson-databind-2.11.0.jar:$LAB/dependency/jackson-core-2.11.0.jar:$LAB/dependency/jackson-annotations-2.11.0.jar"
# Client REST di groucho-lsh-rest e sue dipendenze, usati da GovernanceManagerQueuedByHistory
LSH_CLIENT="$ROOT/groucho-lsh-rest/target/groucho-lsh-rest-1.0-SNAPSHOT.jar:$ROOT/lsh-invivo/target/lsh-invivo-1.0-SNAPSHOT.jar"
for dep in spring-web-5.2.5.RELEASE spring-core-5.2.5.RELEASE spring-beans-5.2.5.RELEASE spring-jcl-5.2.5.RELEASE threetenbp-1.3.1 jackson-datatype-threetenbp-2.6.4; do
	LSH_CLIENT="$LSH_CLIENT:$LAB/dependency/$dep.jar"
done

USAGE="Uso: $0 <gioco|fantasmi|fantasma> [p=<0-1>] [seed=<intero>] [k=<intero>] [attesa=si|no] [mosse[=<file>[:<file>...]]] [partite=<n>] [paralleli=<n>] [senza-fantasmi] [reset-lsh] [tutto|debug]"
case "$1" in
	gioco)    SESSION="gioco"; CONFIG="$HERE/lab-jpacman.properties" ;;
	fantasmi) SESSION="fantasmi"; CONFIG="$HERE/lab-jpacman-fantasmi.properties" ;;
	fantasma) SESSION="fantasma"; CONFIG="$HERE/lab-jpacman-fantasma.properties" ;;
	"")       echo "$USAGE" >&2; exit 1 ;;
	*)        echo "Sessione non riconosciuta: '$1'" >&2; echo "$USAGE" >&2; exit 1 ;;
esac
shift

FILTER='^(@p[0-9]+ )?(\[Replay|\[Coda\]|\[JPacmanState\]|\[GhostState\]|\[SingleGhostState\]|\[InvivoSuite\]|Exception in|Caused by|java\.)|Listening for transport'
DEBUG_OPTS=""
ACTIVATION_OPTS=()
MOVES_FILE=""
MAP="/board.txt"
NO_GHOSTS=""
RESET_LSH=""
SEED=""
MATCHES=1
PARALLEL=""
for arg in "$@"; do
	case "$arg" in
		tutto) FILTER='' ;;
		debug) DEBUG_OPTS="-agentlib:jdwp=transport=dt_socket,server=y,suspend=y,address=5005" ;;
		p=*)
			P="${arg#p=}"
			if ! [[ "$P" =~ ^(0(\.[0-9]+)?|\.[0-9]+|1(\.0+)?)$ ]]; then
				echo "Probabilita' non valida: '$P' (deve essere tra 0 e 1, per esempio 0.2)" >&2
				exit 1
			fi
			ACTIVATION_OPTS+=("-Dgroucho.lab.governance.activation.probability=$P")
			;;
		seed=*)
			SEED="${arg#seed=}"
			if ! [[ "$SEED" =~ ^-?[0-9]+$ ]]; then
				echo "Seed non valido: '$SEED' (deve essere un intero)" >&2
				exit 1
			fi
			ACTIVATION_OPTS+=("-Dgroucho.lab.governance.activation.seed=$SEED")
			;;
		k=*)
			K="${arg#k=}"
			if ! [[ "$K" =~ ^[0-9]+$ ]] || [ "$K" -lt 1 ]; then
				echo "Dimensione della coda non valida: '$K' (deve essere un intero >= 1)" >&2
				exit 1
			fi
			ACTIVATION_OPTS+=("-Dgroucho.lab.governance.queue.size=$K")
			;;
		attesa=si) ACTIVATION_OPTS+=("-Dgroucho.lab.governance.queue.wait=true") ;;
		attesa=no) ACTIVATION_OPTS+=("-Dgroucho.lab.governance.queue.wait=false") ;;
		attesa=*)  echo "Valore non valido: '$arg' (attesa=si oppure attesa=no)" >&2; exit 1 ;;
		partite=*)
			MATCHES="${arg#partite=}"
			if ! [[ "$MATCHES" =~ ^[0-9]+$ ]] || [ "$MATCHES" -lt 1 ]; then
				echo "Numero di partite non valido: '$MATCHES' (deve essere un intero >= 1)" >&2
				exit 1
			fi
			;;
		paralleli=*)
			PARALLEL="${arg#paralleli=}"
			if ! [[ "$PARALLEL" =~ ^[0-9]+$ ]] || [ "$PARALLEL" -lt 1 ]; then
				echo "Numero di partite in parallelo non valido: '$PARALLEL' (deve essere un intero >= 1)" >&2
				exit 1
			fi
			;;
		mosse)          MOVES_FILE="$HERE/mosse/percorso-completo.txt" ;;
		mosse=*)        MOVES_FILE="${arg#mosse=}" ;;
		senza-fantasmi) NO_GHOSTS="si"; MAP="/board-senza-fantasmi.txt" ;;
		reset-lsh)      RESET_LSH="si" ;;
		*)     echo "Argomento non riconosciuto: '$arg'" >&2; echo "$USAGE" >&2; exit 1 ;;
	esac
done

if [ -n "$SEED" ] && [ -z "$P" ]; then
	echo "seed= ha effetto solo insieme a p=" >&2
	exit 1
fi
if { [ -n "$NO_GHOSTS" ] || [ -n "$RESET_LSH" ]; } && [ -z "$MOVES_FILE" ]; then
	echo "senza-fantasmi e reset-lsh richiedono mosse" >&2
	exit 1
fi
if [ "$MATCHES" -gt 1 ] && [ -z "$MOVES_FILE" ]; then
	echo "partite= richiede mosse: con la tastiera si comanda una partita sola" >&2
	exit 1
fi
if [ -n "$PARALLEL" ] && [ -z "$MOVES_FILE" ]; then
	echo "paralleli= richiede mosse" >&2
	exit 1
fi
if [ -n "$NO_GHOSTS" ] && [ "$SESSION" != "gioco" ]; then
	echo "senza-fantasmi non e' compatibile con la sessione $SESSION" >&2
	exit 1
fi
# Piu' file separati da ':', una partita (o partite= partite) per file, tutte nella stessa JVM
MOVES_LIST=()
if [ -n "$MOVES_FILE" ]; then
	IFS=':' read -r -a MOVES_LIST <<< "$MOVES_FILE"
	for f in "${MOVES_LIST[@]}"; do
		if [ ! -f "$f" ]; then
			echo "File delle mosse non trovato: '$f'" >&2
			exit 1
		fi
	done
fi
TOTAL_MATCHES=$(( ${#MOVES_LIST[@]} * MATCHES ))

if [ -n "$RESET_LSH" ]; then
	if ! curl -fsS -o /dev/null -X PUT http://localhost:8080/groucho-state-observer/reset; then
		echo "Reset del server LSH non riuscito: il server e' attivo?" >&2
		exit 1
	fi
fi

for f in "$CROCHET/jre-inst/bin/java" "$CRIJ_JAR" "$CORE_JAR" "$LAB_JAR" "$JPACMAN_JAR" "$JPACMAN/test-classes/nl/tudelft/jpacman/invivo/InVivoLiveGameSuite.class"; do
	if [ ! -e "$f" ]; then
		echo "File mancante: $f (vedi i prerequisiti in testa allo script)" >&2
		exit 1
	fi
done

# Le partite in parallelo di esperimenti.sh usano ciascuna un proprio log
LOG="${LAB_JPACMAN_LOG:-$HERE/lab-jpacman.log}"
MAIN=(nl.tudelft.jpacman.Launcher)
if [ -n "$MOVES_FILE" ]; then
	MAIN=(labjpacman.ReplayMoves "$MOVES_FILE" "$MAP" "$MATCHES" $PARALLEL)
fi

# Le classi di questo laboratorio si ricompilano solo se un sorgente e' cambiato. Il lock evita che
# piu' partite avviate insieme le scrivano nello stesso momento.
mkdir -p "$HERE/classes"
(
	flock 9
	# Si ricompila anche se e' cambiato il manager di groucho-lab da cui derivano
	MANAGER_CLASS="$HERE/classes/labjpacman/AbstractJPacmanGovernanceManager.class"
	if [ ! -e "$MANAGER_CLASS" ] || [ -n "$(find "$HERE/src" -name '*.java' -newer "$MANAGER_CLASS")" ] \
		|| [ "$LAB_JAR" -nt "$MANAGER_CLASS" ]; then
		"${JAVA8_HOME:-/usr/lib/jvm/java-8-openjdk-amd64}/bin/javac" -nowarn -cp "$CORE/classes:$LAB_JAR:$JPACMAN_JAR:$LSH_CLIENT" \
			-d "$HERE/classes" "$HERE"/src/labjpacman/*.java || exit 1
	fi
) 9> "$HERE/classes/.lock" || exit 1

"$CROCHET/jre-inst/bin/java" $DEBUG_OPTS \
	-Xmx4G -agentpath:"$CROCHET/libtagging.so" \
	-javaagent:"$CRIJ_JAR" \
	-Xbootclasspath/p:"$CRIJ_JAR" \
	-javaagent:"$LAB_JAR" \
	-javaagent:"$CORE_JAR" \
	-Xbootclasspath/p:"$CORE_JAR:$CORE/asm-all-5.0.3.jar:$CRIJ_JAR" \
	$LAB_JPACMAN_JAVA_OPTS \
	-Dgroucho.config.file.location="$CONFIG" "${ACTIVATION_OPTS[@]}" \
	-cp "$HERE:$HERE/classes:$JPACMAN_JAR:$JPACMAN/test-classes:$LAB/test-classes:$LAB/classes:$JACKSON:$LSH_CLIENT" \
	"${MAIN[@]}" 2>&1 \
	| tee "$LOG" \
	| grep --line-buffered -E "$FILTER"

# $1 log, $2 prefisso delle righe (vuoto per i totali): conteggi di stati, suite, test ed errori
riepilogo() {
	echo "[Riepilogo] ${2}stati=$(grep -cE '^\[(JPacmanState|GhostState|SingleGhostState)\] (stato|state):' "$1")" \
		"suite=$(grep -cE '^\[InvivoSuite\] suite invocata' "$1")" \
		"test-falliti=$(grep -cE '^\[InvivoSuite\] FAIL ' "$1")" \
		"errori=$(grep -cE '^Exception in|errore verso il server|server error' "$1")"
	grep -E '^\[InvivoSuite\] (PASS|SKIP|FAIL) ' "$1" | awk -v pre="$2" '
		{ count[$3, $2]++; tests[$3] = 1 }
		END { for (t in tests) printf "[Riepilogo] %s%-22s pass=%d skip=%d fail=%d\n", pre, t, count[t, "PASS"], count[t, "SKIP"], count[t, "FAIL"] }' | sort
}

if [ -n "$MOVES_FILE" ]; then
	if [ "$TOTAL_MATCHES" -gt 1 ]; then
		# Un log per partita: le sue righe senza prefisso, piu' quelle condivise
		awk -v n="$TOTAL_MATCHES" -v base="${LOG%.log}" '
			match($0, /^@p[0-9]+ /) {
				i = substr($0, 3, RLENGTH - 3) + 0
				print substr($0, RLENGTH + 1) > (base "." i ".log")
				next
			}
			{ for (i = 1; i <= n; i++) print > (base "." i ".log") }' "$LOG"
		for ((i = 1; i <= TOTAL_MATCHES; i++)); do
			riepilogo "${LOG%.log}.$i.log" "partita=$i "
		done
		TUTTE="$(mktemp)"
		sed -E 's/^@p[0-9]+ //' "$LOG" > "$TUTTE"
		riepilogo "$TUTTE" ""
		rm -f "$TUTTE"
	else
		riepilogo "$LOG" ""
	fi
fi
