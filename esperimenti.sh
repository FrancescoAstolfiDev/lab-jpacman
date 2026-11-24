#!/bin/bash
#
# Esegue lab-jpacman.sh una volta per ogni file di mosse scelto da mosse/set50 e aggiunge una riga per
# file al CSV di quel comando: comando usato, id del file e tutte le misure stampate da quella esecuzione.
#
# Ogni comando ha un proprio file in experiments/, con il nome ricavato dai parametri: per esempio
# gioco senza-fantasmi reset-lsh scrive in experiments/gioco_reset-lsh_senza-fantasmi.csv. L'ordine dei
# parametri non conta, mentre file= non fa parte del nome e paralleli= solo se diverso da 4.
#
#   ./esperimenti.sh [file=<1-50>] [paralleli=<n>] [jvm=distinte|unica] [ordine=numero|inverso|casuale[:<seme>]] [reset-lsh-unico] <gli stessi parametri di lab-jpacman.sh, senza mosse, tutto e debug>
#
#   ./esperimenti.sh gioco senza-fantasmi reset-lsh
#   ./esperimenti.sh gioco senza-fantasmi reset-lsh-unico
#   ./esperimenti.sh file=10 paralleli=4 gioco p=0.2 seed=42
#   ./esperimenti.sh file=20 paralleli=2 fantasmi p=1
#   ./esperimenti.sh file=50 paralleli=8 jvm=unica fantasmi p=0.2 seed=32 k=100
#   ./esperimenti.sh file=20 paralleli=4 jvm=unica fantasmi p=0.2 seed=42 k=10
#   ./esperimenti.sh file=50 paralleli=4 jvm=unica fantasmi reset-lsh ordine=casuale:7
#
# file=<n>       quanti file di mosse usare, predefinito 50. Sono presi a intervalli regolari, cosi'
#                anche pochi file coprono tutte le famiglie di mosse.
# ordine=<o>     in che ordine giocare i file scelti, cioe' quali partite trovano il server LSH ancora vuoto:
#                  numero         (predefinito) m01, m02, ...: copertura, regione, casuale, tunnel, muri,
#                                 fermo, giro. Le partite che esplorano di piu' vengono per prime
#                  inverso        dal numero piu' alto: giro, fermo, muri, tunnel, casuale, regione,
#                                 copertura. Prima i casi che esplorano pochi stati, poi quelli che
#                                 esplorano tutta la mappa
#                  casuale[:<s>]  mescolati con il seme <s>: lo stesso seme da' sempre lo stesso ordine.
#                                 Senza seme ne viene scelto uno e stampato, e finisce nel nome del CSV
#                                 (ordine=casuale:<s>): per riprendere una corsa interrotta va indicato
#                Con jvm=unica le partite partono in quest'ordine; con jvm=distinte e paralleli=1 vengono
#                giocate in quest'ordine. Fa parte del nome del CSV, tranne ordine=numero.
# paralleli=<n>  quante partite (thread di gioco) far girare insieme, predefinito 4; per esempio
#                paralleli=6 o paralleli=8. I tempi vengono alterati dalla concorrenza: il CSV registra il
#                valore, e conviene confrontare solo righe con lo stesso. Se diverso da 4 fa parte del nome
#                del CSV (..._paralleli=8.csv), cosi' corse con valori diversi non si mescolano e una corsa
#                con paralleli=8 non salta i file gia' giocati con 4. paralleli=1 gioca una partita alla volta.
# jvm=distinte   (predefinito) ogni partita gira in una propria JVM: fino a paralleli= JVM insieme, ognuna
#                con il proprio governance manager (una propria coda e una propria sessione alla volta).
# jvm=unica      tutte le partite girano in una sola JVM (lab-jpacman.sh mosse=<f1>:<f2>... paralleli=<n>),
#                al massimo paralleli= in gioco insieme: appena una finisce parte la successiva. Tutte
#                condividono il governance manager per l'intera esecuzione: una sola sessione alla volta,
#                una sola coda e, con p= e seed=, una sola sequenza di estrazioni. Il CSV ha comunque una
#                riga per file: stati, suite e test sono quelli della partita (le righe del log hanno il
#                prefisso della partita), e la durata e' quella dell'intera JVM.
#                Fa parte del nome del CSV (..._jvm=unica.csv). Non si usa con partite=.
#                Con LSH tutte le partite usano il server sulla porta 8080: reset-lsh lo azzera una volta
#                sola, prima della JVM, e da li' le partite condividono gli stati salvati.
#
# Con LSH (senza p=) si sceglie come azzerare il server:
#   reset-lsh        ogni file parte da un server vuoto. Con paralleli=1 viene azzerato il server sulla
#                    porta 8080 prima di ogni file; con piu' partite insieme ognuna ha un proprio server
#                    in una rete isolata, e il server sulla porta 8080 non viene toccato.
#   reset-lsh-unico  il server sulla porta 8080 viene azzerato una sola volta, prima del primo file, e i
#                    file successivi condividono gli stati salvati da quelli precedenti. Con piu'
#                    partite insieme usano tutte lo stesso server, quindi i risultati dipendono
#                    dall'ordine in cui lo interrogano e cambiano a ogni esecuzione. Richiede un CSV
#                    vuoto, perche' una corsa interrotta non puo' riprendere dallo stesso stato del server.
#   nessuno dei due  lo stato del server dipende da tutto cio' che e' stato eseguito prima.
#
# Rilanciando lo stesso comando riparte dai file mancanti: quelli gia' riusciti non vengono ripetuti
# (non con reset-lsh-unico).
# Si ferma subito se lab-jpacman.sh rifiuta i parametri o il server LSH non e' attivo, e dopo 3 errori di fila.
#
# Variabili d'ambiente (le usa misure.sh):
#   ESPERIMENTI_DIR        directory del CSV, predefinita experiments/
#   ESPERIMENTI_DATI_DIR   se indicata, il log e l'output di ogni partita restano in <dir>/<id del file>
#                          invece di essere cancellati. Con jvm=unica il log completo e i dati del profiler
#                          della JVM restano in <dir>/jvm-<id del primo file>; in <dir>/<id del file> vanno il
#                          log della partita e i CSV del profiler con i soli suoi thread, piu' quelli
#                          condivisi (main, AWT) con chiamate e tempi divisi per il numero di partite della JVM
#   ESPERIMENTI_JAVA_OPTS  opzioni aggiunte alla JVM di ogni partita; @DATI@ diventa la directory dei
#                          dati di quella partita

HERE="$(cd "$(dirname "$0")" && pwd)"
cd "$HERE" || exit 1
SET="${ESPERIMENTI_SET:-mosse/set50}"
DATI_DIR="${ESPERIMENTI_DATI_DIR:-}"
DIR="${ESPERIMENTI_DIR:-$HERE/experiments}"
LSH_SERVER="$(dirname "$HERE")/groucho/groucho-lab/lsh-rest-server.sh"
MAX_SECONDI=600
MAX_FILE=50
TESTS=(nonSuMuro neiLimiti mangiaPuntino conservazione muroDavanti spostamentoLimitato wrapTunnel allineamentoCorridoio nessunDoppioConteggio unitaUniche)

# Esiti di una partita, visti dal ciclo principale
RC_OK=0
RC_ERRORE=2
RC_FATALE=3

USAGE="Uso: $0 [file=<1-$MAX_FILE>] [paralleli=<n>] [jvm=distinte|unica] [ordine=numero|inverso|casuale[:<seme>]] <gioco|fantasmi|fantasma> [p=<0-1>] [seed=<intero>] [senza-fantasmi] [reset-lsh|reset-lsh-unico]"
QUANTI_FILE=$MAX_FILE
PARALLELI_PREDEFINITO=4
PARALLELI=$PARALLELI_PREDEFINITO
JVM="distinte"
ORDINE="numero"
SESSION=""
ARGS=()
LSH="si"
RESET=""
RESET_UNICO=""
for arg in "$@"; do
	case "$arg" in
		file=*)         QUANTI_FILE="${arg#file=}" ;;
		paralleli=*)    PARALLELI="${arg#paralleli=}" ;;
		jvm=distinte|jvm=unica) JVM="${arg#jvm=}" ;;
		jvm=*)          echo "Valore non valido: '$arg' (jvm=distinte oppure jvm=unica)" >&2; exit 1 ;;
		ordine=numero|ordine=inverso|ordine=casuale) ORDINE="${arg#ordine=}" ;;
		ordine=casuale:*)
			if ! [[ "${arg#ordine=casuale:}" =~ ^[0-9]+$ ]]; then
				echo "Seme non valido: '$arg' (ordine=casuale:<intero>)" >&2
				exit 1
			fi
			ORDINE="${arg#ordine=}"
			;;
		ordine=*)       echo "Valore non valido: '$arg' (ordine=numero, ordine=inverso oppure ordine=casuale[:<seme>])" >&2; exit 1 ;;
		gioco|fantasmi|fantasma) SESSION="$arg" ;;
		reset-lsh-unico) RESET_UNICO="si" ;;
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
if [ "$JVM" = "unica" ] && printf '%s\n' "${ARGS[@]}" | grep -q '^partite='; then
	echo "jvm=unica e partite= sono alternativi: con jvm=unica ogni partita ha il proprio file di mosse" >&2
	exit 1
fi
if [ -n "$RESET_UNICO" ]; then
	if [ -n "$RESET" ]; then
		echo "reset-lsh e reset-lsh-unico sono alternativi: scegline uno" >&2
		exit 1
	fi
	if [ -z "$LSH" ]; then
		echo "reset-lsh-unico ha senso solo con LSH, non con p=" >&2
		exit 1
	fi
	if [ "$PARALLELI" -gt 1 ]; then
		echo "Attenzione: con reset-lsh-unico e $PARALLELI partite insieme lo stato condiviso dipende dall'ordine in cui le partite interrogano il server, che cambia a ogni esecuzione" >&2
	fi
fi
SERVER_ISOLATO=""
# Con jvm=unica gira una sola JVM, quindi basta il server sulla porta 8080
if [ -n "$LSH" ] && [ "$PARALLELI" -gt 1 ] && [ -z "$RESET_UNICO" ] && [ "$JVM" = "distinte" ]; then
	if [ -z "$RESET" ]; then
		echo "Con LSH e piu' partite insieme ($PARALLELI) serve reset-lsh o reset-lsh-unico, oppure paralleli=1: senza reset i risultati dipendono anche dalle esecuzioni precedenti" >&2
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
# L'ordine si applica ai file gia' scelti: file= decide quali, ordine= in che sequenza
case "$ORDINE" in
	inverso)
		mapfile -t FILES < <(printf '%s\n' "${FILES[@]}" | sort -r)
		;;
	casuale*)
		if [ "$ORDINE" = "casuale" ]; then
			ORDINE="casuale:$((RANDOM * 32768 + RANDOM))"
			echo "Ordine casuale con seme ${ORDINE#casuale:}: per ripeterlo o riprenderlo usa ordine=$ORDINE"
		fi
		# Mescolamento deterministico: a ogni file una chiave casuale dal seme, poi si ordina per chiave
		mapfile -t FILES < <(printf '%s\n' "${FILES[@]}" \
			| awk -v seme="${ORDINE#casuale:}" 'BEGIN { srand(seme) } { printf "%.12f\t%s\n", rand(), $0 }' \
			| sort -n | cut -f2-)
		;;
esac

HEADER="comando,id_mosse,file_mosse,esito,inizio,durata_s,paralleli,mosse_eseguite,mosse_totali,score,vivo,tempoInMoveMs,mediaPerMossaMs,stati,suite,test_falliti,errori"
for t in "${TESTS[@]}"; do
	HEADER="$HEADER,${t}_pass,${t}_skip,${t}_fail"
done
# reset-lsh-unico non va a lab-jpacman.sh, ma fa parte del nome
NOME="$SESSION"
while read -r arg; do
	NOME="${NOME}_$arg"
done < <(printf '%s\n' "${ARGS[@]}" ${RESET_UNICO:+reset-lsh-unico} $([ "$JVM" = "unica" ] && echo jvm=unica) \
	$([ "$ORDINE" != "numero" ] && echo "ordine=$ORDINE") \
	$([ "$PARALLELI" != "$PARALLELI_PREDEFINITO" ] && echo "paralleli=$PARALLELI") | grep -v '^$' | sort)
CSV="$DIR/$NOME.csv"
mkdir -p "$DIR" || exit 1
if [ ! -s "$CSV" ]; then
	echo "$HEADER" > "$CSV"
elif [ "$(head -1 "$CSV")" != "$HEADER" ]; then
	echo "Le colonne di $CSV non sono quelle attese: spostalo o rinominalo prima di continuare" >&2
	exit 1
elif [ -n "$RESET_UNICO" ] && [ "$(wc -l < "$CSV")" -gt 1 ]; then
	echo "Con reset-lsh-unico $CSV deve essere vuoto: una corsa interrotta non puo' riprendere dallo stesso stato del server. Spostalo o rinominalo" >&2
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

# Scrive la riga di una partita nel CSV. Una sola scrittura breve in append non si mescola con quelle
# delle altre partite.
# $1 comando, $2 id, $3 file, $4 esito, $5 inizio, $6 durata, $7 riga [Replay], $8 riga [Riepilogo] stati=,
# $9 righe [Riepilogo] <test> pass=... della partita
scrivi_riga() {
	local mosse riga conti t p k f sconosciuti
	mosse="$(value mosse "$7")"
	riga="$1,$2,$3,$4,$5,$6,$PARALLELI,${mosse%%/*},${mosse##*/},$(value score "$7"),$(value vivo "$7")"
	riga="$riga,$(value tempoInMoveMs "$7"),$(value mediaPerMossaMs "$7")"
	riga="$riga,$(value stati "$8"),$(value suite "$8"),$(value test-falliti "$8"),$(value errori "$8")"
	for t in "${TESTS[@]}"; do
		conti="$(echo "$9" | grep -E "^\[Riepilogo\] $t +pass=")"
		p="$(value pass "$conti")"
		k="$(value skip "$conti")"
		f="$(value fail "$conti")"
		riga="$riga,${p:-0},${k:-0},${f:-0}"
	done
	echo "$riga" >> "$CSV"

	sconosciuti="$(echo "$9" | grep -E '^\[Riepilogo\] [A-Za-z]+ +pass=' | awk '{print $2}' | grep -vxF -f <(printf '%s\n' "${TESTS[@]}"))"
	if [ -n "$sconosciuti" ]; then
		echo "Attenzione: test non presenti nelle colonne del CSV: $sconosciuti" >&2
	fi
}

# Esegue una partita e scrive la sua riga nel CSV.
partita() {
	local n="$1" file="$2"
	local id comando dati inizio t0 output rc durata replay riepilogo esito
	id="$(basename "$file" .txt)"
	id="${id%%-*}"
	comando="./lab-jpacman.sh $SESSION mosse=$file${ARGS[*]:+ ${ARGS[*]}}"
	dati="${DATI_DIR:-$TMP}/$id"
	mkdir -p "$dati"
	export LAB_JPACMAN_LOG="$dati/partita.log"
	if [ -n "${ESPERIMENTI_JAVA_OPTS:-}" ]; then
		export LAB_JPACMAN_JAVA_OPTS="${ESPERIMENTI_JAVA_OPTS//@DATI@/$dati}"
	fi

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

	scrivi_riga "$comando" "$id" "$file" "$esito" "$inizio" "$durata" "$replay" "$riepilogo" \
		"$(echo "$output" | grep -E '^\[Riepilogo\] [A-Za-z]+ +pass=')"

	echo "[$n/${#FILES[@]}] $id $esito ${durata}s ${replay#\[Replay\] } ${riepilogo#\[Riepilogo\] }"
	if [ -n "$DATI_DIR" ]; then
		echo "$output" > "$dati/output.txt"
	else
		rm -rf "$dati"
	fi
	if [ "$esito" = "ok" ]; then
		return $RC_OK
	fi
	echo "$output" | tail -3 >&2
	return $RC_ERRORE
}

# Con jvm=unica: copia in $2 i CSV del profiler scritti in $1 dalla JVM, tenendo i thread della partita $3
# (righe [ReplayThread] del log) e quelli condivisi da tutte, con chiamate e tempi divisi per $4 partite
dividi_profiler() {
	local g="$1" dati="$2" i="$3" quante="$4" f
	[ -s "$g/thread.csv" ] || return 0
	sed -nE 's/^\[ReplayThread\] partita=([0-9]+) thread=(.*)$/\1\t\2/p' "$g/partita.log" > "$g/thread-partite.tsv"
	# file:colonne da dividere per i thread condivisi
	for f in thread.csv:2,3 metodi.csv:3,4 flusso.csv:3; do
		awk -F, -v OFS=, -v i="$i" -v n="$quante" -v cols="${f#*:}" '
			FNR == NR { split($0, a, "\t"); owner[a[2]] = a[1]; next }
			FNR == 1 { print; next }
			($1 in owner) { if (owner[$1] == i) print; next }
			{
				m = split(cols, c, ",")
				for (j = 1; j <= m; j++) if ($c[j] != "") $c[j] = sprintf("%.3f", $c[j] / n)
				print
			}' "$g/thread-partite.tsv" "$g/${f%%:*}" > "$dati/${f%%:*}"
	done
}

# Con jvm=unica: esegue i file $2... come partite della stessa JVM, al massimo PARALLELI insieme, e scrive
# una riga per file nel CSV. $1 numero d'ordine del primo file
gruppo() {
	local n="$1"
	shift
	local files=("$@") ids=() f id g lista comando limite inizio t0 output rc durata i dati replay riepilogo esito esito_gruppo=$RC_OK
	for f in "${files[@]}"; do
		id="$(basename "$f" .txt)"
		ids+=("${id%%-*}")
	done
	g="${DATI_DIR:-$TMP}/jvm-${ids[0]}"
	mkdir -p "$g"
	lista="$(IFS=:; echo "${files[*]}")"
	comando="./lab-jpacman.sh $SESSION mosse=$lista paralleli=$PARALLELI${ARGS[*]:+ ${ARGS[*]}}"
	# Il limite di tempo vale per ogni turno di PARALLELI partite
	limite=$((MAX_SECONDI * ((${#files[@]} + PARALLELI - 1) / PARALLELI)))
	export LAB_JPACMAN_LOG="$g/partita.log"
	if [ -n "${ESPERIMENTI_JAVA_OPTS:-}" ]; then
		export LAB_JPACMAN_JAVA_OPTS="${ESPERIMENTI_JAVA_OPTS//@DATI@/$g}"
	fi

	inizio="$(date -Iseconds)"
	t0=$SECONDS
	output="$(timeout "$limite" ./lab-jpacman.sh "$SESSION" "mosse=$lista" "paralleli=$PARALLELI" "${ARGS[@]}" 2>&1)"
	rc=$?
	durata=$((SECONDS - t0))
	if [ "$rc" -eq 1 ]; then
		echo "$output" >&2
		return $RC_FATALE
	fi
	if [ -n "$DATI_DIR" ]; then
		echo "$output" > "$g/output.txt"
	fi

	for ((i = 1; i <= ${#files[@]}; i++)); do
		f="${files[i - 1]}"
		id="${ids[i - 1]}"
		dati="${DATI_DIR:-$TMP}/$id"
		mkdir -p "$dati"
		if [ -f "$g/partita.$i.log" ]; then
			mv "$g/partita.$i.log" "$dati/partita.log"
		fi
		dividi_profiler "$g" "$dati" "$i" "${#files[@]}"

		replay="$(echo "$output" | grep -m1 "^\[ReplayPartita\] partita=$i ")"
		riepilogo="$(echo "$output" | grep -m1 "^\[Riepilogo\] partita=$i stati=")"
		if [ "$rc" -eq 124 ]; then
			esito="tempo-scaduto"
		elif [ -n "$replay" ] && [ -n "$riepilogo" ]; then
			esito="ok"
		else
			esito="errore"
		fi
		scrivi_riga "$comando" "$id" "$f" "$esito" "$inizio" "$durata" "$replay" "$riepilogo" \
			"$(echo "$output" | grep -E "^\[Riepilogo\] partita=$i [A-Za-z]+ +pass=" | sed "s/ partita=$i / /")"
		echo "[$((n + i - 1))/${#FILES[@]}] $id $esito ${durata}s (JVM con ${#files[@]} partite) ${replay#\[ReplayPartita\] } ${riepilogo#\[Riepilogo\] }"
		if [ -n "$DATI_DIR" ]; then
			echo "$output" | grep -E "^\[(ReplayPartita|Riepilogo)\] partita=$i " > "$dati/output.txt"
		else
			rm -rf "$dati"
		fi
		if [ "$esito" != "ok" ]; then
			esito_gruppo=$RC_ERRORE
		fi
	done
	if [ -z "$DATI_DIR" ]; then
		rm -rf "$g"
	fi
	if [ "$esito_gruppo" -ne "$RC_OK" ]; then
		echo "$output" | tail -3 >&2
	fi
	return $esito_gruppo
}

echo "Comando: ./lab-jpacman.sh $SESSION mosse=<file>${ARGS[*]:+ ${ARGS[*]}}"
echo "File: ${#FILES[@]}, partite in parallelo: $PARALLELI, JVM: $JVM, ordine: $ORDINE. Risultati in: $CSV"
echo "Sequenza: $(printf '%s\n' "${FILES[@]}" | xargs -n1 basename | cut -d- -f1 | tr '\n' ' ')"
if [ -n "$SERVER_ISOLATO" ]; then
	echo "Ogni partita usa un proprio server LSH isolato"
fi
if [ -n "$RESET_UNICO" ]; then
	if ! curl -fsS -o /dev/null -X PUT http://localhost:8080/groucho-state-observer/reset; then
		echo "Reset del server LSH non riuscito: il server e' attivo?" >&2
		rm -f "$CSV"
		exit 1
	fi
	echo "Server LSH azzerato una sola volta: i file condividono lo stato"
fi

fatti=0
saltati=0
errori_di_fila=0
in_corso=0
fermati=""

# $1 stato di uscita di una partita (o della JVM con jvm=unica), $2 quante partite (predefinito 1)
registra() {
	case "$1" in
		"$RC_OK") fatti=$((fatti + ${2:-1})); errori_di_fila=0 ;;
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
if [ "$JVM" = "unica" ]; then
	# I file non ancora riusciti, tutti nella stessa JVM, al massimo PARALLELI partite insieme
	DA_FARE=()
	NUMERI=()
	for file in "${FILES[@]}"; do
		n=$((n + 1))
		id="$(basename "$file" .txt)"
		id="${id%%-*}"
		if grep -qF -- ",$id,$file,ok," "$CSV"; then
			saltati=$((saltati + 1))
			continue
		fi
		DA_FARE+=("$file")
		NUMERI+=("$n")
	done
	if [ ${#DA_FARE[@]} -eq 1 ]; then
		partita "${NUMERI[0]}" "${DA_FARE[0]}"
		registra $?
	elif [ ${#DA_FARE[@]} -gt 1 ]; then
		gruppo "${NUMERI[0]}" "${DA_FARE[@]}"
		registra $? ${#DA_FARE[@]}
	fi
else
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
fi

if [ -n "$fermati" ]; then
	# Un comando rifiutato non deve lasciare un file con la sola intestazione
	if [ "$(wc -l < "$CSV")" -le 1 ]; then
		rm -f "$CSV"
	fi
	echo "Interrotto: $fermati. Eseguiti $fatti, $saltati gia' presenti" >&2
	exit 1
fi
echo "Finito: $fatti eseguiti, $saltati gia' presenti"
