#!/bin/bash
#
# Esegue lab-jpacman.sh una volta per ogni file di mosse scelto da mosse/set50 e aggiunge una riga per
# file al CSV di quel comando: comando usato, id del file e tutte le misure stampate da quella esecuzione.
#
# Ogni comando ha un proprio file in experiments/, con il nome ricavato dai parametri: per esempio
# gioco senza-fantasmi reset-lsh scrive in experiments/gioco_reset-lsh_senza-fantasmi.csv. L'ordine dei
# parametri non conta, mentre file= e paralleli= non fanno parte del nome.
#
#   ./esperimenti.sh [file=<1-50>] [paralleli=<n>] <gli stessi parametri di lab-jpacman.sh, senza mosse, tutto e debug>
#
#   ./esperimenti.sh gioco senza-fantasmi reset-lsh
#   ./esperimenti.sh file=10 paralleli=4 gioco p=0.2 seed=42
#   ./esperimenti.sh file=20 paralleli=2 fantasmi p=1
#
# file=<n>       quanti file di mosse usare, predefinito 50. Sono presi a intervalli regolari, cosi'
#                anche pochi file coprono tutte le famiglie di mosse.
# paralleli=<n>  quante partite far girare insieme, predefinito 1. I tempi vengono alterati dalla
#                concorrenza: il CSV registra il valore, e conviene confrontare solo righe con lo stesso.
#
# Con LSH (senza p=) e piu' partite insieme, ogni partita ha un proprio server in una rete isolata, cosi'
# non si mescolano gli stati e il server sulla porta 8080 non viene toccato. Serve reset-lsh.
#
# Rilanciando lo stesso comando riparte dai file mancanti: quelli gia' riusciti non vengono ripetuti.
# Si ferma subito se lab-jpacman.sh rifiuta i parametri o il server LSH non e' attivo, e dopo 3 errori di fila.

HERE="$(cd "$(dirname "$0")" && pwd)"
cd "$HERE" || exit 1
SET="${ESPERIMENTI_SET:-mosse/set50}"
DIR="${ESPERIMENTI_DIR:-$HERE/experiments}"
LSH_SERVER="$(dirname "$HERE")/groucho/groucho-lab/lsh-rest-server.sh"
MAX_SECONDI=600
MAX_FILE=50
TESTS=(nonSuMuro neiLimiti mangiaPuntino conservazione muroDavanti spostamentoLimitato wrapTunnel allineamentoCorridoio nessunDoppioConteggio)

# Esiti di una partita, visti dal ciclo principale
RC_OK=0
RC_ERRORE=2
RC_FATALE=3

USAGE="Uso: $0 [file=<1-$MAX_FILE>] [paralleli=<n>] <gioco|fantasmi> [p=<0-1>] [seed=<intero>] [senza-fantasmi] [reset-lsh]"
QUANTI_FILE=$MAX_FILE
PARALLELI=1
SESSION=""
ARGS=()
LSH="si"
RESET=""
for arg in "$@"; do
	case "$arg" in
		file=*)         QUANTI_FILE="${arg#file=}" ;;
		paralleli=*)    PARALLELI="${arg#paralleli=}" ;;
		gioco|fantasmi) SESSION="$arg" ;;
		mosse|mosse=*|tutto|debug) echo "'$arg' non si usa qui: i file di mosse sono scelti dallo script" >&2; exit 1 ;;
		*)
			case "$arg" in
				p=*)       LSH="" ;;
				reset-lsh) RESET="si" ;;
			esac
			ARGS+=("$arg")
			;;
	esac
done

# Lo stesso comando deve avere lo stesso file in qualsiasi ordine siano scritti i parametri
if [ ${#ARGS[@]} -gt 0 ]; then
	mapfile -t ARGS < <(printf '%s\n' "${ARGS[@]}" | sort)
fi

if [ -z "$SESSION" ]; then
	echo "$USAGE" >&2
	exit 1
fi
if ! [[ "$QUANTI_FILE" =~ ^[0-9]+$ ]] || [ "$QUANTI_FILE" -lt 1 ] || [ "$QUANTI_FILE" -gt "$MAX_FILE" ]; then
	echo "Numero di file non valido: '$QUANTI_FILE' (deve essere tra 1 e $MAX_FILE)" >&2
	exit 1
fi
if ! [[ "$PARALLELI" =~ ^[0-9]+$ ]] || [ "$PARALLELI" -lt 1 ]; then
	echo "Numero di partite in parallelo non valido: '$PARALLELI'" >&2
	exit 1
fi
SERVER_ISOLATO=""
if [ -n "$LSH" ] && [ "$PARALLELI" -gt 1 ]; then
	if [ -z "$RESET" ]; then
		echo "Con LSH e piu' partite insieme serve reset-lsh: i risultati non possono dipendere dall'ordine di esecuzione" >&2
		exit 1
	fi
	SERVER_ISOLATO="si"
fi
if [ "$PARALLELI" -gt "$(nproc)" ]; then
	echo "Attenzione: $PARALLELI partite insieme su $(nproc) core" >&2
fi

shopt -s nullglob
TUTTI=("$SET"/m*.txt)
if [ ${#TUTTI[@]} -eq 0 ]; then
	echo "Nessun file di mosse in $SET (generali con mosse/genera-set50.py)" >&2
	exit 1
fi
if [ "$QUANTI_FILE" -gt ${#TUTTI[@]} ]; then
	echo "Richiesti $QUANTI_FILE file, ma in $SET ce ne sono ${#TUTTI[@]}" >&2
	exit 1
fi
FILES=()
for ((i = 0; i < QUANTI_FILE; i++)); do
	FILES+=("${TUTTI[i * ${#TUTTI[@]} / QUANTI_FILE]}")
done

HEADER="comando,id_mosse,file_mosse,esito,inizio,durata_s,paralleli,mosse_eseguite,mosse_totali,score,vivo,tempoInMoveMs,mediaPerMossaMs,stati,suite,test_falliti,errori"
for t in "${TESTS[@]}"; do
	HEADER="$HEADER,${t}_pass,${t}_skip,${t}_fail"
done
NOME="$SESSION"
for arg in "${ARGS[@]}"; do
	NOME="${NOME}_$arg"
done
CSV="$DIR/$NOME.csv"
mkdir -p "$DIR" || exit 1
if [ ! -s "$CSV" ]; then
	echo "$HEADER" > "$CSV"
elif [ "$(head -1 "$CSV")" != "$HEADER" ]; then
	echo "Le colonne di $CSV non sono quelle attese: spostalo o rinominalo prima di continuare" >&2
	exit 1
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# I processi in background ignorano Ctrl-C: a un'interruzione vanno chiusi tutti, partite e server compresi
chiudi_discendenti() {
	local figlio
	for figlio in $(pgrep -P "$1"); do
		chiudi_discendenti "$figlio"
		kill "$figlio" 2>/dev/null
	done
}
trap 'trap - INT TERM; chiudi_discendenti $$; exit 130' INT TERM

# $1 chiave, $2 riga: il valore di chiave=valore
value() {
	echo "$2" | grep -oE "(^| )$1=[^ ]*" | head -1 | cut -d= -f2
}

# Una partita con il proprio server LSH, in una rete dove la porta 8080 e' libera. Eseguita da unshare.
lancia_con_server() {
	ip link set lo up || exit 1
	LSH_DATA_DIR="$1" setsid "$LSH_SERVER" > "$1/server.log" 2>&1 &
	local server=$!
	local secondi=0
	until curl -fsS -o /dev/null -X PUT http://localhost:8080/groucho-state-observer/reset 2>/dev/null; do
		secondi=$((secondi + 1))
		if [ "$secondi" -gt 120 ]; then
			kill -- -"$server" 2>/dev/null
			echo "Il server LSH isolato non e' partito" >&2
			exit 1
		fi
		sleep 1
	done
	shift
	./lab-jpacman.sh "$@"
	local rc=$?
	kill -- -"$server" 2>/dev/null
	exit $rc
}

# Esegue una partita e scrive la sua riga nel CSV. Una sola scrittura breve in append non si mescola
# con quelle delle altre partite.
partita() {
	local n="$1" file="$2"
	local id comando dati inizio t0 output rc durata replay riepilogo esito mosse riga conti t p k f sconosciuti
	id="$(basename "$file" .txt)"
	id="${id%%-*}"
	comando="./lab-jpacman.sh $SESSION mosse=$file${ARGS[*]:+ ${ARGS[*]}}"
	dati="$TMP/$id"
	mkdir -p "$dati"
	export LAB_JPACMAN_LOG="$dati/partita.log"

	inizio="$(date -Iseconds)"
	t0=$SECONDS
	if [ -n "$SERVER_ISOLATO" ]; then
		output="$(timeout "$MAX_SECONDI" unshare -rn bash -c "$(declare -f lancia_con_server); LSH_SERVER='$LSH_SERVER'; lancia_con_server \"\$@\"" _ "$dati" "$SESSION" "mosse=$file" "${ARGS[@]}" 2>&1)"
	else
		output="$(timeout "$MAX_SECONDI" ./lab-jpacman.sh "$SESSION" "mosse=$file" "${ARGS[@]}" 2>&1)"
	fi
	rc=$?
	durata=$((SECONDS - t0))

	# lab-jpacman.sh esce con 1 solo se rifiuta i parametri o non riesce a partire: nessuna misura da registrare
	if [ "$rc" -eq 1 ]; then
		echo "$output" >&2
		return $RC_FATALE
	fi

	replay="$(echo "$output" | grep -m1 '^\[Replay\]')"
	riepilogo="$(echo "$output" | grep -m1 '^\[Riepilogo\] stati=')"
	if [ "$rc" -eq 124 ]; then
		esito="tempo-scaduto"
	elif [ -n "$replay" ] && [ -n "$riepilogo" ]; then
		esito="ok"
	else
		esito="errore"
	fi

	mosse="$(value mosse "$replay")"
	riga="$comando,$id,$file,$esito,$inizio,$durata,$PARALLELI,${mosse%%/*},${mosse##*/},$(value score "$replay"),$(value vivo "$replay")"
	riga="$riga,$(value tempoInMoveMs "$replay"),$(value mediaPerMossaMs "$replay")"
	riga="$riga,$(value stati "$riepilogo"),$(value suite "$riepilogo"),$(value test-falliti "$riepilogo"),$(value errori "$riepilogo")"
	for t in "${TESTS[@]}"; do
		conti="$(echo "$output" | grep -E "^\[Riepilogo\] $t +pass=")"
		p="$(value pass "$conti")"
		k="$(value skip "$conti")"
		f="$(value fail "$conti")"
		riga="$riga,${p:-0},${k:-0},${f:-0}"
	done
	echo "$riga" >> "$CSV"

	sconosciuti="$(echo "$output" | grep -E '^\[Riepilogo\] [A-Za-z]+ +pass=' | awk '{print $2}' | grep -vxF -f <(printf '%s\n' "${TESTS[@]}"))"
	if [ -n "$sconosciuti" ]; then
		echo "Attenzione: test non presenti nelle colonne del CSV: $sconosciuti" >&2
	fi

	echo "[$n/${#FILES[@]}] $id $esito ${durata}s ${replay#\[Replay\] } ${riepilogo#\[Riepilogo\] }"
	rm -rf "$dati"
	if [ "$esito" = "ok" ]; then
		return $RC_OK
	fi
	echo "$output" | tail -3 >&2
	return $RC_ERRORE
}

echo "Comando: ./lab-jpacman.sh $SESSION mosse=<file>${ARGS[*]:+ ${ARGS[*]}}"
echo "File: ${#FILES[@]}, partite in parallelo: $PARALLELI. Risultati in: $CSV"
if [ -n "$SERVER_ISOLATO" ]; then
	echo "Ogni partita usa un proprio server LSH isolato"
fi

fatti=0
saltati=0
errori_di_fila=0
in_corso=0
fermati=""

# $1 stato di uscita di una partita
registra() {
	case "$1" in
		"$RC_OK") fatti=$((fatti + 1)); errori_di_fila=0 ;;
		"$RC_FATALE") fermati="parametri rifiutati o server non attivo" ;;
		*)
			errori_di_fila=$((errori_di_fila + 1))
			if [ "$errori_di_fila" -ge 3 ]; then
				fermati="3 errori di fila"
			fi
			;;
	esac
}

n=0
for file in "${FILES[@]}"; do
	n=$((n + 1))
	id="$(basename "$file" .txt)"
	id="${id%%-*}"
	if grep -qF -- "./lab-jpacman.sh $SESSION mosse=$file${ARGS[*]:+ ${ARGS[*]}},$id,$file,ok," "$CSV"; then
		saltati=$((saltati + 1))
		continue
	fi
	if [ "$in_corso" -ge "$PARALLELI" ]; then
		wait -n
		registra $?
		in_corso=$((in_corso - 1))
	fi
	if [ -n "$fermati" ]; then
		break
	fi
	partita "$n" "$file" &
	in_corso=$((in_corso + 1))
done
while [ "$in_corso" -gt 0 ]; do
	wait -n
	registra $?
	in_corso=$((in_corso - 1))
done

if [ -n "$fermati" ]; then
	# Un comando rifiutato non deve lasciare un file con la sola intestazione
	if [ "$(wc -l < "$CSV")" -le 1 ]; then
		rm -f "$CSV"
	fi
	echo "Interrotto: $fermati. Eseguiti $fatti, $saltati gia' presenti" >&2
	exit 1
fi
echo "Finito: $fatti eseguiti, $saltati gia' presenti"
