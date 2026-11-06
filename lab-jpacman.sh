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
#   ./lab-jpacman.sh <sessione> [p=<probabilita'> [seed=<intero>]] [mosse[=<file>] [senza-fantasmi] [reset-lsh]] [tutto|debug]
#
# Sessione (obbligatoria), cioe' l'oggetto della sessione in-vivo:
#   gioco      stato di Pac-Man (tile, direzione), catturato a ogni mossa del giocatore
#   fantasmi   posizione di tutti i fantasmi, catturata a ogni loro tentativo di mossa
#
# Attivazione (facoltativa):
#   niente     la suite parte solo se il server LSH considera nuovo lo stato (server necessario)
#   p=0.2      la suite parte con probabilita' 0.2 a ogni chiamata valutata (server non necessario)
#
#   seed=42    con p=, rende riproducibile la sequenza delle estrazioni casuali
#
# Misurazioni (facoltative): il gioco esegue da solo un elenco fisso di mosse, poi si chiude e
# stampa un riepilogo. A ogni esecuzione riproduce le stesse mosse, ma non la stessa partita:
# i fantasmi restano casuali. Per una partita identica serve senza-fantasmi.
#   mosse            usa mosse/percorso-completo.txt
#   mosse=<file>     usa un altro elenco di mosse
#   senza-fantasmi   usa board-senza-fantasmi.txt, solo con la sessione gioco
#   reset-lsh        azzera gli stati salvati dal server LSH prima di iniziare
#
# Output (facoltativo):
#   niente     mostra solo stati catturati, attivazioni della suite ed errori
#   tutto      mostra tutto l'output degli agent
#   debug      come niente, ma attende un debugger su localhost:5005
#
# L'output completo finisce sempre in lab-jpacman.log, in questa directory, o nel file indicato da LAB_JPACMAN_LOG.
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
# Client REST di groucho-lsh-rest e sue dipendenze, usati da LSHGovernanceManager
LSH_CLIENT="$ROOT/groucho-lsh-rest/target/groucho-lsh-rest-1.0-SNAPSHOT.jar:$ROOT/lsh-invivo/target/lsh-invivo-1.0-SNAPSHOT.jar"
for dep in spring-web-5.2.5.RELEASE spring-core-5.2.5.RELEASE spring-beans-5.2.5.RELEASE spring-jcl-5.2.5.RELEASE threetenbp-1.3.1 jackson-datatype-threetenbp-2.6.4; do
	LSH_CLIENT="$LSH_CLIENT:$LAB/dependency/$dep.jar"
done

USAGE="Uso: $0 <gioco|fantasmi> [p=<0-1>] [seed=<intero>] [mosse[=<file>]] [senza-fantasmi] [reset-lsh] [tutto|debug]"
case "$1" in
	gioco)    SESSION="gioco"; CONFIG="$HERE/lab-jpacman.properties" ;;
	fantasmi) SESSION="fantasmi"; CONFIG="$HERE/lab-jpacman-fantasmi.properties" ;;
	"")       echo "$USAGE" >&2; exit 1 ;;
	*)        echo "Sessione non riconosciuta: '$1'" >&2; echo "$USAGE" >&2; exit 1 ;;
esac
shift

FILTER='^\[Replay\]|^\[JPacmanState\]|^\[GhostState\]|^\[InvivoSuite\]|^Exception in|^Caused by|^java\.|Listening for transport'
DEBUG_OPTS=""
ACTIVATION_OPTS=()
MOVES_FILE=""
MAP="/board.txt"
NO_GHOSTS=""
RESET_LSH=""
SEED=""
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
			ACTIVATION_OPTS+=("-Dlabjpacman.activation.probability=$P")
			;;
		seed=*)
			SEED="${arg#seed=}"
			if ! [[ "$SEED" =~ ^-?[0-9]+$ ]]; then
				echo "Seed non valido: '$SEED' (deve essere un intero)" >&2
				exit 1
			fi
			ACTIVATION_OPTS+=("-Dlabjpacman.activation.seed=$SEED")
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
if [ -n "$NO_GHOSTS" ] && [ "$SESSION" == "fantasmi" ]; then
	echo "senza-fantasmi non e' compatibile con la sessione fantasmi" >&2
	exit 1
fi
if [ -n "$MOVES_FILE" ] && [ ! -f "$MOVES_FILE" ]; then
	echo "File delle mosse non trovato: $MOVES_FILE" >&2
	exit 1
fi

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
	MAIN=(labjpacman.ReplayMoves "$MOVES_FILE" "$MAP")
fi

# Le classi di questo laboratorio si ricompilano solo se un sorgente e' cambiato. Il lock evita che
# piu' partite avviate insieme le scrivano nello stesso momento.
mkdir -p "$HERE/classes"
(
	flock 9
	MANAGER_CLASS="$HERE/classes/labjpacman/AbstractJPacmanGovernanceManager.class"
	if [ ! -e "$MANAGER_CLASS" ] || [ -n "$(find "$HERE/src" -name '*.java' -newer "$MANAGER_CLASS")" ]; then
		"${JAVA8_HOME:-/usr/lib/jvm/java-8-openjdk-amd64}/bin/javac" -nowarn -cp "$CORE/classes:$JPACMAN_JAR:$LSH_CLIENT" \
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
	-Dgroucho.config.file.location="$CONFIG" "${ACTIVATION_OPTS[@]}" \
	-cp "$HERE:$HERE/classes:$JPACMAN_JAR:$JPACMAN/test-classes:$LAB/test-classes:$LAB/classes:$JACKSON:$LSH_CLIENT" \
	"${MAIN[@]}" 2>&1 \
	| tee "$LOG" \
	| grep --line-buffered -E "$FILTER"

if [ -n "$MOVES_FILE" ]; then
	echo "[Riepilogo] stati=$(grep -cE '^\[(JPacmanState|GhostState)\] stato:' "$LOG")" \
		"suite=$(grep -cE '^\[InvivoSuite\] suite invocata' "$LOG")" \
		"test-falliti=$(grep -cE '^\[InvivoSuite\] FAIL ' "$LOG")" \
		"errori=$(grep -cE '^Exception in|errore verso il server' "$LOG")"
	grep -E '^\[InvivoSuite\] (PASS|SKIP|FAIL) ' "$LOG" | awk '
		{ count[$3, $2]++; tests[$3] = 1 }
		END { for (t in tests) printf "[Riepilogo] %-22s pass=%d skip=%d fail=%d\n", t, count[t, "PASS"], count[t, "SKIP"], count[t, "FAIL"] }' | sort
fi
