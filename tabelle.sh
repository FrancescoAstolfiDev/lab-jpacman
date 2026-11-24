#!/bin/bash
#
# Lancia con misure.sh tutte le sessioni necessarie e compila le tre tabelle del foglio:
#
#   costanti      (con thread=<n> partite in parallelo, aggregando tutte le corse della tabella p)
#                 numero metodi annotati, numero totale di metodi invocati, probabilita' di invocazione
#                 di un metodo annotato, lambda = frequenza metodi/s, frequenza metodi annotati/s,
#                 E(Tesecuzione) = tempo medio di esecuzione di un metodo
#   probabilita'  una colonna per ogni p di p=: tempo sessione in-vivo, numero di sessioni in-vivo
#                 lanciate, porzione di stati nuovi esplorati. Partite in parallelo: thread=
#   thread        una colonna per ogni N di n=, tutte con p=<pt>: frequenza metodi/s, frequenza
#                 metodi annotati/s, tempo di sessione in-vivo. Partite in parallelo: N
#
#   ./tabelle.sh partite=<n> thread=<n> p="<p1 p2 ...>" n="<N1 N2 ...>" pt=<p> [altri parametri di misure.sh]
#
#   ./tabelle.sh partite=10 thread=4 p="1e-4 1e-3 1e-2 0.1 0.2 0.5 0.6 0.7 0.8 0.9 1" n="1 2 3 4" pt=0.2 seed=42
#   ./tabelle.sh partite=10 thread=4 p="0.1 0.5 1" n="1 2" pt=0.5 gioco senza-fantasmi seed=42 k=10
#   ./tabelle.sh partite=50 thread=4 p="0.1 0.2 0.5 1" n="1 2 3 4" pt=0.2 fantasmi seed=42 k=10 jvm=unica
#   ./tabelle.sh rifai=tabelle/<data>        ricompila le tabelle da corse gia' fatte, senza rilanciarle
#
# partite=  numero di partite (file di mosse) per ogni corsa, passato come file= a misure.sh
# thread=   partite in parallelo per le corse della tabella probabilita' (paralleli= di misure.sh)
# p=        le probabilita' delle colonne della tabella probabilita'. Si possono scrivere come 1e-4
# n=        i numeri di partite in parallelo delle colonne della tabella thread
# pt=       la probabilita' usata per la tabella thread (il caso migliore degli esperimenti precedenti)
# jvm=      distinte (predefinito): le partite in parallelo girano in JVM separate. unica: tutte le
#           partite di una corsa in una sola JVM, al massimo thread= (tabella probabilita') o N (tabella
#           thread) insieme, con un solo governance manager (una sessione alla volta e una coda per
#           tutte, per l'intera corsa). Vedi esperimenti.sh
# Gli altri parametri (gioco|fantasmi|fantasma, seed=, k=, attesa=, senza-fantasmi, partite= di lab-jpacman.sh
# no: qui partite= e' il numero di file) vanno uguali a tutte le corse. Senza sessione si usa gioco.
#
# Se una corsa e' gia' stata fatta nella stessa invocazione (per esempio p=pt con N=thread) non viene
# ripetuta. Una corsa fallita lascia vuote le sue celle e lo script prosegue.
#
# Risultati in tabelle/<data>/:
#   costanti.csv, probabilita.csv, thread.csv   le tabelle, con la prima colonna come etichetta
#   tabelle.txt                                  le stesse tabelle allineate, come stampate a terminale
#   corse.txt                                    per ogni corsa: chiave, directory di misure/ e comando
#
# Come si calcolano le celle (dagli output di misure.sh, solo partite riuscite):
#   frequenza metodi/s          per ogni partita, somma sui thread di chiamate / finestra di attivita'
#                               del thread (prima-ultima chiamata); media sulle partite. Le chiamate
#                               fatte dalla suite in-vivo non sono contate
#   frequenza metodi annotati/s come sopra, contando solo le chiamate ai metodi annotati
#   E(Tesecuzione)              tempo totale / chiamate totali, in microsecondi (tempo inclusivo)
#   prob. invocazione annotato  metodi annotati / metodi diversi invocati * 100
#   tempo sessione in-vivo      media delle durate di tutte le sessioni (decisione -> fine rollback), ms
#   sessioni lanciate           totale sulla corsa e media per partita
#   stati nuovi esplorati       stati distinti che hanno avuto una sessione / stati distinti richiesti
#                               (fractested uniforme di misure.sh). E' riportata anche la frazione di
#                               richieste cadute su uno stato non ancora testato (1 - fractested pesato)

HERE="$(cd "$(dirname "$0")" && pwd)"
cd "$HERE" || exit 1

USAGE="Uso: $0 partite=<n> thread=<n> p=\"<p1 p2 ...>\" n=\"<N1 N2 ...>\" pt=<p> [gioco|fantasmi|fantasma] [seed=..] [k=..] [senza-fantasmi] ...
     $0 rifai=tabelle/<data>"

PARTITE=""
THREAD=""
PS=""
NS=""
PT=""
RIFAI=""
EXTRA=()
SESSION=""
for arg in "$@"; do
	case "$arg" in
		partite=*) PARTITE="${arg#partite=}" ;;
		thread=*)  THREAD="${arg#thread=}" ;;
		p=*)       PS="${arg#p=}" ;;
		n=*)       NS="${arg#n=}" ;;
		pt=*)      PT="${arg#pt=}" ;;
		rifai=*)   RIFAI="${arg#rifai=}" ;;
		file=*|paralleli=*) echo "'$arg' non si usa qui: usa partite= e thread=/n=" >&2; exit 1 ;;
		reset-lsh|reset-lsh-unico) echo "'$arg' non si usa qui: le tabelle sono con p=" >&2; exit 1 ;;
		gioco|fantasmi|fantasma) SESSION="$arg" ;;
		jvm=distinte|jvm=unica) EXTRA+=("$arg") ;;
		jvm=*) echo "Valore non valido: '$arg' (jvm=distinte oppure jvm=unica)" >&2; exit 1 ;;
		*) EXTRA+=("$arg") ;;
	esac
done

# 1e-4 -> 0.0001, come lo accetta lab-jpacman.sh
decimale() {
	awk -v x="$1" 'BEGIN {
		if (x !~ /^[0-9.eE+-]+$/ || x + 0 < 0 || x + 0 > 1) exit 1
		s = sprintf("%.10f", x + 0); sub(/0+$/, "", s); sub(/\.$/, "", s); print s
	}'
}

intero_positivo() {
	[[ "$1" =~ ^[0-9]+$ ]] && [ "$1" -ge 1 ]
}

if [ -n "$RIFAI" ]; then
	OUT="$(cd "$RIFAI" 2>/dev/null && pwd)"
	if [ -z "$OUT" ] || [ ! -s "$OUT/corse.txt" ] || [ ! -s "$OUT/parametri.txt" ]; then
		echo "Nessuna corsa da ricompilare in '$RIFAI'" >&2
		exit 1
	fi
	# shellcheck disable=SC1091
	source "$OUT/parametri.txt"
else
	if [ -z "$PARTITE" ] || [ -z "$THREAD" ] || [ -z "$PS" ] || [ -z "$NS" ] || [ -z "$PT" ]; then
		echo "$USAGE" >&2
		exit 1
	fi
	intero_positivo "$PARTITE" || { echo "partite= non valido: '$PARTITE'" >&2; exit 1; }
	intero_positivo "$THREAD" || { echo "thread= non valido: '$THREAD'" >&2; exit 1; }
	LISTA_P=()
	for p in $PS; do
		d="$(decimale "$p")" || { echo "Probabilita' non valida: '$p'" >&2; exit 1; }
		LISTA_P+=("$d")
	done
	LISTA_N=()
	for n in $NS; do
		intero_positivo "$n" || { echo "Numero di thread non valido: '$n'" >&2; exit 1; }
		LISTA_N+=("$n")
		if [ "$n" -gt "$PARTITE" ]; then
			echo "Attenzione: N=$n maggiore di partite=$PARTITE, in parallelo ne girano al massimo $PARTITE" >&2
		fi
	done
	PT="$(decimale "$PT")" || { echo "pt= non valido" >&2; exit 1; }
	SESSION="${SESSION:-gioco}"

	OUT="$HERE/tabelle/$(date +%Y%m%d-%H%M%S)"
	mkdir -p "$OUT" || exit 1
	{
		printf 'PARTITE=%q\nTHREAD=%q\nPT=%q\nSESSION=%q\n' "$PARTITE" "$THREAD" "$PT" "$SESSION"
		printf 'LISTA_P=(%s)\n' "$(printf '%q ' "${LISTA_P[@]}")"
		printf 'LISTA_N=(%s)\n' "$(printf '%q ' "${LISTA_N[@]}")"
		printf 'EXTRA=(%s)\n' "$(printf '%q ' "${EXTRA[@]}")"
	} > "$OUT/parametri.txt"
	: > "$OUT/corse.txt"
fi

# $1 p, $2 partite in parallelo: la directory di misure/ della corsa, lanciandola se manca
corsa() {
	local chiave="p=$1 paralleli=$2" dir
	dir="$(awk -F'\t' -v k="$chiave" '$1 == k { print $2 }' "$OUT/corse.txt" | tail -1)"
	if [ -n "$dir" ] || [ -n "$RIFAI" ]; then
		echo "$dir"
		return
	fi
	local args=(file="$PARTITE" paralleli="$2" "$SESSION" p="$1" "${EXTRA[@]}")
	echo ">>> ./misure.sh ${args[*]}" >&2
	local log="$OUT/corsa_p-$1_paralleli-$2.log"
	./misure.sh "${args[@]}" 2>&1 | tee "$log" >&2
	dir="$(sed -n 's/^Risultati in: //p' "$log" | head -1)"
	if [ -z "$dir" ] || [ ! -s "$dir/partite.csv" ]; then
		echo "Corsa fallita: $chiave (log in $log)" >&2
		dir=""
	fi
	printf '%s\t%s\t%s\n' "$chiave" "$dir" "./misure.sh ${args[*]}" >> "$OUT/corse.txt"
	echo "$dir"
}

# Misure di una corsa, come righe chiave=valore. $1 directory di misure/ (vuota: niente)
misura() {
	local d="$1"
	[ -n "$d" ] && [ -s "$d/partite.csv" ] || return
	echo "partite=$(($(wc -l < "$d/partite.csv") - 1))"
	echo "annotati=$(wc -l < "$d/annotati.txt")"
	echo "invocati=$(($(wc -l < "$d/metodi-riepilogo.csv") - 1))"
	awk -F, '
		FNR == NR { ann[$0] = 1; next }
		FILENAME ~ /tutti-thread.csv$/ {
			if (FNR == 1) next
			w = ($6 - $5) / 1000
			if (w > 0) { win[$1 SUBSEP $2] = w; rate[$1] += $3 / w }
			games[$1] = 1; next
		}
		FNR == 1 { next }
		{
			calls += $4; nanos += $5
			m = $3; sub(/\(.*/, "", m)
			if (m in ann) { annCalls += $4; if (($1 SUBSEP $2) in win) annRate[$1] += $4 / win[$1 SUBSEP $2] }
		}
		END {
			for (g in games) { n++; r += rate[g]; ar += annRate[g] }
			printf "freq=%.1f\nfreqAnnotati=%.3f\ntempoMetodoUs=%.3f\nchiamate=%d\nchiamateAnnotati=%d\n", (n ? r / n : 0), (n ? ar / n : 0), (calls ? nanos / calls / 1000 : 0), calls, annCalls
		}
	' "$d/annotati.txt" "$d/tutti-thread.csv" "$d/tutti-metodi.csv"
	# Tempo di risposta dei metodi annotati (Level.move): tempo totale / chiamate, separando il thread
	# di gioco della partita (partita-*: Pac-Man) dagli altri (pool-*: fantasmi)
	awk -F, '
		FNR == NR { ann[$0] = 1; next }
		FNR == 1 { next }
		{
			m = $3; sub(/\(.*/, "", m)
			if (!(m in ann)) next
			if ($2 ~ /^partita-/) { pc += $4; pt += $5 } else { gc += $4; gt += $5 }
		}
		END {
			if (pc) printf "rispostaPacMs=%.3f\n", pt / pc / 1e6
			if (gc) printf "rispostaFantasmiMs=%.3f\n", gt / gc / 1e6
			if (pc + gc) printf "rispostaMs=%.3f\n", (pt + gt) / (pc + gc) / 1e6
		}
	' "$d/annotati.txt" "$d/tutti-metodi.csv"
	awk -v g="$(($(wc -l < "$d/partite.csv") - 1))" '{ n++; s += $1 }
		END { printf "sessioni=%d\nsessioniPerPartita=%.2f\n", n, n / g; if (n) printf "durataSessioneMs=%.3f\n", s / n }' "$d/durate.txt"
	awk -F, 'NR > 1 { req += $7; hit += $8; dist += $11; cov += $12 }
		END {
			if (dist) printf "statiNuovi=%.4f\n", cov / dist
			if (req) printf "richiesteNuove=%.4f\n", 1 - hit / req
			printf "statiDistinti=%d\nstatiCoperti=%d\nrichieste=%d\n", dist, cov, req
		}' "$d/partite.csv"
}

# $1 file delle misure, $2 chiave
val() {
	[ -f "$1" ] && sed -n "s/^$2=//p" "$1" | head -1
}

MODO_JVM="JVM distinte"
for a in "${EXTRA[@]}"; do
	if [ "$a" = "jvm=unica" ]; then
		MODO_JVM="stessa JVM"
	fi
done

M="$OUT/misure"
mkdir -p "$M"

# ---------------------------------------------------------------- corse
DIRS_P=()
for p in "${LISTA_P[@]}"; do
	d="$(corsa "$p" "$THREAD")"
	[ -n "$d" ] && DIRS_P+=("$d")
	misura "$d" > "$M/p=${p},paralleli=${THREAD}.txt"
done
for n in "${LISTA_N[@]}"; do
	misura "$(corsa "$PT" "$n")" > "$M/p=${PT},paralleli=${n}.txt"
done

# ---------------------------------------------------------------- tabelle
# $1 csv di uscita, $2 titolo, $3 intestazione colonne (separate da |), poi righe "etichetta|v1|v2..."
scrivi() {
	local csv="$1" titolo="$2"
	shift 2
	printf '%s\n' "$@" | sed 's/|/,/g' > "$csv"
	echo "== $titolo"
	printf '%s\n' "$@" | awk -F'|' '
		{ for (i = 1; i <= NF; i++) { c[NR, i] = $i; if (length($i) > w[i]) w[i] = length($i) } if (NF > nf) nf = NF }
		END { for (r = 1; r <= NR; r++) { line = ""; for (i = 1; i <= nf; i++) line = line sprintf(i == 1 ? "%-" w[i] "s" : "  %" w[i] "s", c[r, i]); print line } }'
	echo
}

# Costanti: aggregando le corse della tabella probabilita' (stesso numero di partite in parallelo)
# Frequenze pesate sul numero di partite, tempo del metodo pesato sulle chiamate. Metodi annotati e
# invocati: unione su tutte le corse
COSTANTI="$(for p in "${LISTA_P[@]}"; do
	f="$M/p=${p},paralleli=${THREAD}.txt"
	[ -s "$f" ] && echo "$(val "$f" partite) $(val "$f" freq) $(val "$f" freqAnnotati) $(val "$f" chiamate) $(val "$f" tempoMetodoUs)"
done | awk '
	{ runs++; g += $1; freq += $1 * $2; freqA += $1 * $3; calls += $4; t += $4 * $5 }
	END { if (runs && g) printf "%d|%d|%.1f|%.3f|%.3f us\n", runs, g, freq / g, freqA / g, (calls ? t / calls : 0) }')"
IFS='|' read -r C_CORSE C_PARTITE C_FREQ C_FREQA C_TEMPO <<< "$COSTANTI"
C_ANN=""; C_INV=""; C_PROB=""
if [ ${#DIRS_P[@]} -gt 0 ]; then
	C_ANN="$(cat "${DIRS_P[@]/%//annotati.txt}" | sort -u | grep -c .)"
	C_INV="$(for d in "${DIRS_P[@]}"; do tail -n +2 "$d/metodi-riepilogo.csv"; done | sed 's/,[^,]*,[^,]*,[^,]*$//' | sort -u | grep -c .)"
	C_PROB="$(awk -v a="$C_ANN" -v i="$C_INV" 'BEGIN { if (i) printf "%.3f%%", a / i * 100 }')"
fi

{
scrivi "$OUT/costanti.csv" "Costanti (thread in parallelo $THREAD, $MODO_JVM, $PARTITE partite per corsa, ${C_CORSE:-0} corse, ${C_PARTITE:-0} partite riuscite)" \
	"grandezza|valore" \
	"Thread in parallelo|$THREAD" \
	"Numero partite|$PARTITE" \
	"Numero metodi annotati|$C_ANN" \
	"Numero totale di metodi invocati|$C_INV" \
	"Prob invocazione metodo annotato|$C_PROB" \
	"lambda: Frequenza metodi/s|$C_FREQ" \
	"Frequenza metodi annotati/s|$C_FREQA" \
	"E(Tesecuzione): Tempo esecuzione metodo|$C_TEMPO" \
	"Pt (tabella thread)|$PT"

intest="Pt / p"; r1="Tempo sessione invivo (ms)"; r2="Numero di sessioni Invivo lanciate"; r3="Sessioni per partita"
r4="Porzione di stati nuovi esplorati"; r5="Richieste su stati nuovi (1-fractested pesato)"; r6="Partite riuscite"
r7="Tempo di risposta metodo annotato (ms)"; r8="  di Pac-Man (ms)"; r9="  dei fantasmi (ms)"
for p in "${LISTA_P[@]}"; do
	f="$M/p=${p},paralleli=${THREAD}.txt"
	intest="$intest|p=$p"
	r1="$r1|$(val "$f" durataSessioneMs)"; r2="$r2|$(val "$f" sessioni)"; r3="$r3|$(val "$f" sessioniPerPartita)"
	r4="$r4|$(val "$f" statiNuovi)"; r5="$r5|$(val "$f" richiesteNuove)"; r6="$r6|$(val "$f" partite)"
	r7="$r7|$(val "$f" rispostaMs)"; r8="$r8|$(val "$f" rispostaPacMs)"; r9="$r9|$(val "$f" rispostaFantasmiMs)"
done
scrivi "$OUT/probabilita.csv" "Probabilita' (thread in parallelo $THREAD, $MODO_JVM, $PARTITE partite)" "$intest" "$r1" "$r7" "$r8" "$r9" "$r2" "$r3" "$r4" "$r5" "$r6"

intest="p=$PT"; r1="Frequenza metodi/s"; r2="Frequenza metodi annotati/s"; r3="Tempo di sessione invivo (ms)"; r4="Partite riuscite"
r5="Tempo di risposta metodo annotato (ms)"; r6="  di Pac-Man (ms)"; r7="  dei fantasmi (ms)"
for n in "${LISTA_N[@]}"; do
	f="$M/p=${PT},paralleli=${n}.txt"
	intest="$intest|N=$n"
	r1="$r1|$(val "$f" freq)"; r2="$r2|$(val "$f" freqAnnotati)"; r3="$r3|$(val "$f" durataSessioneMs)"; r4="$r4|$(val "$f" partite)"
	r5="$r5|$(val "$f" rispostaMs)"; r6="$r6|$(val "$f" rispostaPacMs)"; r7="$r7|$(val "$f" rispostaFantasmiMs)"
done
scrivi "$OUT/thread.csv" "Thread in parallelo (Pt=$PT, $MODO_JVM, $PARTITE partite)" "$intest" "$r1" "$r5" "$r6" "$r7" "$r2" "$r3" "$r4"

echo "Corse usate (chiave, directory di misure/, comando): $OUT/corse.txt"
} | tee "$OUT/tabelle.txt"
