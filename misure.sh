#!/bin/bash
#
# Gioca le partite di esperimenti.sh sotto un profiler e calcola, su tutte le partite riuscite:
#   1. il flusso di invocazione dei metodi di ogni thread durante una partita (chiamate, finestra di
#      attivita', chiamate al secondo) e quanti thread invocano metodi in parallelo, secondo per secondo;
#   2. la durata media di una sessione in-vivo (dalla decisione di attivare alla fine del rollback);
#   3. il tempo medio di esecuzione di un metodo qualsiasi di JPacman;
#   4. la probabilita' che un metodo sia annotato = metodi annotati / metodi totali * 100;
#   5. fractested pesato: la frazione delle richieste di sessione in-vivo che cadono su uno stato gia'
#      testato. 1 - fractested e' la probabilita' che la prossima richiesta cada su uno stato mai
#      testato.
#
#   ./misure.sh <gli stessi parametri di esperimenti.sh>
#
#   ./misure.sh file=1 gioco p=0.2 seed=42 senza-fantasmi
#   ./misure.sh file=10 paralleli=4 gioco p=0.2 seed=42
#   ./misure.sh file=5 fantasmi p=1 partite=2 k=10
#   ./misure.sh file=8 paralleli=4 jvm=unica fantasmi p=0.2 seed=42 k=10
#   ./misure.sh file=10 gioco senza-fantasmi reset-lsh
#   ./misure.sh file=50 paralleli=4 jvm=unica fantasmi reset-lsh ordine=inverso
#
# I parametri (file=, paralleli=, jvm=, ordine=, reset-lsh, reset-lsh-unico e quelli di lab-jpacman.sh) hanno lo
# stesso significato che in esperimenti.sh, che viene usato per giocare le partite. Con paralleli=
# maggiore di 1 le partite si contendono i core: tempi e durate misurati crescono.
# Con jvm=unica tutte le partite girano in una sola JVM, al massimo paralleli= insieme. Le misure restano
# per partita: il log e i thread di ogni partita sono separati da esperimenti.sh, e i thread condivisi
# della JVM (main, AWT) contano per 1/(numero di partite) in ogni partita.
# Con p= "gia' testato" resta per partita (stato con una sessione prima nella stessa partita).
#
# I risultati vanno in misure/<data>_<parametri>/:
#   report.txt              il riepilogo
#   <comando>.csv           il CSV di esperimenti.sh (una riga per file di mosse)
#   partite/<id>/           per ogni partita: CSV del profiler, log e output
#   partite.csv             le misure 1-3 e 5 di ogni partita, per vedere quanto variano tra i file
#   tutti-fractested.csv    le richieste di sessione una per una, con fractested cumulato e su finestra
#   tutti-*.csv             i CSV del profiler di tutte le partite riuscite, con l'id della partita
#
# Come si misura:
#   - Metodi di JPacman: tutti quelli delle classi nl.tudelft.jpacman.*, esclusi costruttori,
#     inizializzatori statici, metodi astratti e sintetici (lambda), i metodi aggiunti da CROCHET
#     ($$crijAccess, crijGET$$..., usati per checkpoint e rollback) e la suite in-vivo. Un agent
#     (src/profiler) inserisce un contatore all'ingresso e all'uscita di ogni metodo.
#   - Le chiamate fatte dalla suite in-vivo durante una sessione non sono chiamate del gioco: non
#     entrano nelle misure 1 e 3 (sono riportate a parte).
#   - Il tempo di un metodo e' inclusivo: comprende i metodi che chiama. Il metodo annotato
#     comprende anche le sessioni in-vivo che parte, per questo la misura 3 e' data anche senza di lui.
#   - Il contatore stesso costa qualche decina di nanosecondi per chiamata: per i metodi molto
#     brevi (getter) il tempo misurato e' dominato da questo costo.
#   - Metodi totali: quelli dichiarati nelle classi nl.tudelft.jpacman del jar di jpacman-framework
#     (il jar contiene anche Guava e altre dipendenze, escluse), con le stesse esclusioni.
#     Metodi annotati: quelli che groucho-lab ha annotato nelle partite (righe "Annotating as").
#   - fractested: una richiesta e' una chiamata a un metodo annotato che il governance manager ha
#     valutato (riga "stato: ... -> attivata|nuovo: ..." del log). Con p= lo stato e' gia' testato se
#     lo stesso stato catturato, identico, ha avuto una sessione prima nella stessa JVM. Con LSH e'
#     gia' testato se il server lo considera simile a uno gia' testato (nuovo: false), anche in partite
#     precedenti se il server non e' stato azzerato. Le richieste scartate dalla coda non vengono
#     valutate e non entrano nel conto. Il valore cresce durante la partita: per questo e' dato anche
#     sull'ultimo quarto delle richieste di ogni partita e su una finestra mobile di 20 richieste (FINESTRA).
#   - Entrano nelle misure solo le partite con esito ok nel CSV di esperimenti.sh.

HERE="$(cd "$(dirname "$0")" && pwd)"
cd "$HERE" || exit 1
TESI="$(dirname "$HERE")"
JAVA8="${JAVA8_HOME:-/usr/lib/jvm/java-8-openjdk-amd64}"
ASM_JAR="$TESI/groucho/groucho-core/target/asm-all-5.0.3.jar"
JPACMAN_JAR="$TESI/jpacman-framework/target/jpacman-framework-8.1.1.jar"
PROFILER_SRC="$HERE/src/profiler"
PROFILER_CLASSES="$HERE/classes-profiler"
PROFILER_JAR="$PROFILER_CLASSES/labprofiler.jar"
FINESTRA=20

if [ $# -eq 0 ]; then
	echo "Uso: $0 <gli stessi parametri di esperimenti.sh>" >&2
	echo "     $0 [file=<1-50>] [paralleli=<n>] [jvm=distinte|unica] [ordine=numero|inverso|casuale[:<seme>]] <gioco|fantasmi|fantasma> [p=<0-1>] [seed=<intero>] [k=<intero>] [attesa=si|no] [partite=<n>] [senza-fantasmi] [reset-lsh|reset-lsh-unico]" >&2
	exit 1
fi
PARALLELI=4
JVM="distinte"
for arg in "$@"; do
	case "$arg" in
		paralleli=*) PARALLELI="${arg#paralleli=}" ;;
		jvm=*)       JVM="${arg#jvm=}" ;;
	esac
done

for f in "$ASM_JAR" "$JPACMAN_JAR" "$JAVA8/bin/javac" "$JAVA8/bin/javap"; do
	if [ ! -e "$f" ]; then
		echo "File mancante: $f" >&2
		exit 1
	fi
done

# Il profiler si ricompila solo se un suo sorgente e' cambiato
if [ ! -e "$PROFILER_JAR" ] || [ -n "$(find "$PROFILER_SRC" -name '*.java' -newer "$PROFILER_JAR")" ]; then
	rm -rf "$PROFILER_CLASSES" && mkdir -p "$PROFILER_CLASSES" || exit 1
	"$JAVA8/bin/javac" -nowarn -cp "$ASM_JAR" -d "$PROFILER_CLASSES" "$PROFILER_SRC"/labprofiler/*.java || exit 1
	printf 'Premain-Class: labprofiler.ProfilerAgent\n' > "$PROFILER_CLASSES/manifest.txt"
	"$JAVA8/bin/jar" cfm "$PROFILER_JAR" "$PROFILER_CLASSES/manifest.txt" -C "$PROFILER_CLASSES" labprofiler || exit 1
fi

NAME="$(date +%Y%m%d-%H%M%S)_$(printf '%s_' "$@" | tr '/=' '-' | sed 's/_$//')"
OUT="$HERE/misure/$NAME"
mkdir -p "$OUT/partite" || exit 1

echo "Risultati in: $OUT"
ESPERIMENTI_DIR="$OUT" ESPERIMENTI_DATI_DIR="$OUT/partite" \
	ESPERIMENTI_JAVA_OPTS="-javaagent:$PROFILER_JAR=@DATI@" \
	./esperimenti.sh "$@"
RC=$?

# Partite riuscite: esito ok nel CSV di esperimenti.sh e dati del profiler scritti
CSV="$(ls "$OUT"/*.csv 2>/dev/null | head -1)"
IDS=()
if [ -n "$CSV" ]; then
	while read -r id; do
		if [ -s "$OUT/partite/$id/thread.csv" ]; then
			IDS+=("$id")
		fi
	done < <(awk -F, 'NR > 1 && $4 == "ok" { print $2 }' "$CSV" | sort -u)
fi
if [ ${#IDS[@]} -eq 0 ]; then
	echo "Nessuna partita riuscita da misurare (esperimenti.sh: codice $RC)" >&2
	if [ -z "$CSV" ]; then
		rm -rf "$OUT"
	fi
	exit 1
fi
if [ "$RC" -ne 0 ]; then
	echo "Attenzione: esperimenti.sh si e' interrotto, le misure riguardano solo le ${#IDS[@]} partite riuscite" >&2
fi

# CSV del profiler di tutte le partite, con l'id della partita come prima colonna
echo "partita,thread,metodo,chiamate,tempoTotaleNs" > "$OUT/tutti-metodi.csv"
echo "partita,thread,chiamate,chiamateInSessione,primaMs,ultimaMs" > "$OUT/tutti-thread.csv"
echo "partita,thread,secondo,chiamate" > "$OUT/tutti-flusso.csv"
echo "partita,thread,chiamate,sessioni,durataMediaSessioneMs,tempoMedioMetodoUs,richieste,giaTestate,richiesteUltimoQuarto,giaTestateUltimoQuarto,statiDistinti,statiCoperti,statiVistiUnaVolta,scartate,fractestedPesato,fractestedPesatoUltimoQuarto" > "$OUT/partite.csv"
echo "partita,richiesta,stato,testata,giaTestato,fractestedCumulato,fractestedFinestra$FINESTRA" > "$OUT/tutti-fractested.csv"
: > "$OUT/durate.txt"
: > "$OUT/annotati.txt"
for id in "${IDS[@]}"; do
	d="$OUT/partite/$id"
	tail -n +2 "$d/metodi.csv" | sed "s/^/$id,/" >> "$OUT/tutti-metodi.csv"
	tail -n +2 "$d/thread.csv" | sed "s/^/$id,/" >> "$OUT/tutti-thread.csv"
	tail -n +2 "$d/flusso.csv" | sed "s/^/$id,/" >> "$OUT/tutti-flusso.csv"
	grep -oE '(sessione in-vivo: durataMs|in-vivo session: durationMs)=[0-9.]+' "$d/partita.log" | sed 's/.*=//' > "$d/durate.txt"
	cat "$d/durate.txt" >> "$OUT/durate.txt"
	# Metodi annotati, nel formato del profiler: nl.tudelft.jpacman.game.Game.move
	grep -oE 'Annotating as [^ ]+ - [^(]+' "$d/partita.log" | sed -E 's/.* - //; s#/#.#g' >> "$OUT/annotati.txt"
	# Richieste valutate dal governance manager: esito (attivata con p=, nuovo con LSH) e stato.
	# GROUCHO da feature/history-gm scrive i messaggi in inglese (state: ... -> activated|new: ...):
	# si accettano entrambe le forme e si riportano alla forma italiana
	sed -nE 's/.*(stato|state): (.*) -> (attivata|nuovo|activated|new): (true|false).*/\3\t\4\t\2/p' "$d/partita.log" \
		| sed -E 's/^activated\t/attivata\t/; s/^new\t/nuovo\t/' > "$d/richieste.tsv"
	# Righe "richiesta scartata" ("request dropped") della partita: con jvm=unica la riga [Coda] ha i totali della JVM
	scartate="$(grep -cE 'richiesta scartata|request dropped' "$d/partita.log")"
	awk -F'\t' -v id="$id" -v w="$FINESTRA" -v serie="$OUT/tutti-fractested.csv" '
		{
			n++; s = $3
			# testata: la richiesta ha avuto la sessione. giaTestato: lo stato era gia coperto
			if ($1 == "nuovo") {
				hit[n] = ($2 == "false")
				covered[s] = 1
			} else {
				hit[n] = (s in covered)
				if ($2 == "true") covered[s] = 1
			}
			seen[s]++; hits += hit[n]; win += hit[n]
			if (n > w) win -= hit[n - w]
			gsub(/,/, ";", s)
			printf "%s,%d,%s,%d,%d,%.4f,%.4f\n", id, n, s, ($2 == "true"), hit[n], hits / n, win / (n < w ? n : w) >> serie
		}
		END {
			from = n >= 4 ? int(n * 3 / 4) + 1 : 1
			for (i = from; i <= n; i++) { lastN++; lastHit += hit[i] }
			for (s in seen) { distinct++; if (seen[s] == 1) n1++; if (s in covered) cov++ }
			printf "%d,%d,%d,%d,%d,%d,%d", n, hits, lastN, lastHit, distinct, cov, n1
		}' "$d/richieste.tsv" > "$d/fractested.txt"
	awk -F, -v id="$id" -v ft="$(cat "$d/fractested.txt")" -v scartate="${scartate:-0}" '
		FILENAME ~ /durate.txt$/ { sessions++; ms += $1; next }
		FILENAME ~ /thread.csv$/ && FNR > 1 && $2 > 0 { threads++; next }
		FILENAME ~ /metodi.csv$/ && FNR > 1 { calls += $3; nanos += $4 }
		END {
			split(ft, f, ",")
			printf "%s,%d,%d,%d,%.3f,%.3f,%s,%d,%.4f,%.4f\n", id, threads, calls, sessions, (sessions ? ms / sessions : 0), (calls ? nanos / calls / 1000 : 0),
				ft, scartate, (f[1] ? f[2] / f[1] : 0), (f[3] ? f[4] / f[3] : 0)
		}
	' "$d/durate.txt" "$d/thread.csv" "$d/metodi.csv" >> "$OUT/partite.csv"
done
sort -u -o "$OUT/annotati.txt" "$OUT/annotati.txt"

{
echo "Misure: ./esperimenti.sh $*"
echo "Partite misurate: ${#IDS[@]} (${IDS[*]})"
if [ "$PARALLELI" -gt 1 ]; then
	echo "Partite in parallelo: $PARALLELI ($([ "$JVM" = "unica" ] && echo "nella stessa JVM" || echo "in JVM distinte")), tempi e durate alterati dalla concorrenza"
fi
echo "Misure di ogni partita: $OUT/partite.csv"
echo

# ---------------------------------------------------------------- 1. flusso per thread
echo "== 1. Flusso di invocazione dei metodi per thread (medie per partita)"
echo
printf "%-28s %7s %12s %9s %12s %10s  %s\n" "thread" "partite" "chiamate" "attivo_s" "chiamate/s" "inSessione" "metodo piu' chiamato"
awk -F, '
	FNR == 1 { next }
	FILENAME ~ /tutti-metodi.csv$/ { mc[$2 SUBSEP $3] += $4; next }
	$3 > 0 { t = $2; games[t]++; calls[t] += $3; sess[t] += $4; win[t] += ($6 - $5) / 1000 }
	END {
		for (k in mc) {
			split(k, p, SUBSEP)
			if (mc[k] > best[p[1]]) { best[p[1]] = mc[k]; bestName[p[1]] = p[2] }
		}
		for (t in games) {
			printf "%-28s %7d %12.0f %9.1f %12.1f %10.0f  %s\n", t, games[t], calls[t] / games[t], win[t] / games[t], (win[t] > 0 ? calls[t] / win[t] : 0), sess[t] / games[t], bestName[t]
		}
	}
' "$OUT/tutti-metodi.csv" "$OUT/tutti-thread.csv" | sort -k3 -nr
echo
awk -F, 'NR > 1 { n++; t += $2 } END { printf "Thread che hanno invocato metodi del gioco: %.1f per partita\n", t / n }' "$OUT/partite.csv"
awk -F, '
	NR == 1 { next }
	{
		active[$1 SUBSEP $3]++
		if (!($1 in first) || $3 < first[$1]) first[$1] = $3
		if ($3 > last[$1]) last[$1] = $3
	}
	END {
		for (g in first) for (s = first[g]; s <= last[g]; s++) {
			a = active[g SUBSEP s] + 0; seconds++; sum += a
			if (a > max) max = a
		}
		printf "Thread attivi in parallelo, per secondo di partita: media %.2f, massimo %d (su %d secondi)\n", sum / seconds, max, seconds
	}
' "$OUT/tutti-flusso.csv"
echo "Serie per secondo (partita,thread,secondo,chiamate): $OUT/tutti-flusso.csv"
echo

# ---------------------------------------------------------------- 2. durata sessioni
echo "== 2. Durata delle sessioni in-vivo"
echo
awk -v games=${#IDS[@]} '
	{ n++; sum += $1; if (n == 1 || $1 < min) min = $1; if ($1 > max) max = $1 }
	END {
		if (n == 0) { print "Nessuna sessione in-vivo eseguita"; exit }
		printf "Sessioni: %d (%.1f per partita)  media: %.3f ms  minima: %.3f ms  massima: %.3f ms\n", n, n / games, sum / n, min, max
	}' "$OUT/durate.txt"
echo

# ---------------------------------------------------------------- 3. tempo medio di un metodo
echo "== 3. Tempo medio di esecuzione di un metodo di JPacman"
echo
awk -F, '
	FNR == NR { annotated[$0] = 1; next }
	FNR == 1 { next }
	{
		method = $3; sub(/\(.*/, "", method)
		calls += $4; nanos += $5
		if (!(method in annotated)) { callsNo += $4; nanosNo += $5 }
		mc[$3] += $4; mn[$3] += $5
	}
	END {
		printf "Su tutte le invocazioni:              %.3f us  (%d invocazioni, %d metodi diversi)\n", nanos / calls / 1000, calls, length(mc)
		printf "Escludendo i metodi annotati:         %.3f us  (%d invocazioni)\n", (callsNo ? nanosNo / callsNo / 1000 : 0), callsNo
		for (m in mc) printf "%s,%d,%d,%.3f\n", m, mc[m], mn[m], mn[m] / mc[m] / 1000 > "'"$OUT"'/metodi-riepilogo.csv"
	}
' "$OUT/annotati.txt" "$OUT/tutti-metodi.csv"
sort -t, -k4 -n "$OUT/metodi-riepilogo.csv" | awk -F, '{ v[NR] = $4 } END {
	m = (NR % 2) ? v[(NR + 1) / 2] : (v[NR / 2] + v[NR / 2 + 1]) / 2
	printf "Mediana dei tempi medi dei metodi:    %.3f us  (meta'\'' dei metodi dura in media meno di cosi'\'')\n", m
}'
echo
echo "Metodi piu' invocati (chiamate, tempo medio):"
sort -t, -k2 -nr "$OUT/metodi-riepilogo.csv" | head -10 | awk -F, '{ printf "  %10d %10.3f us  %s\n", $2, $4, $1 }'
sed -i '1i metodo,chiamate,tempoTotaleNs,tempoMedioUs' "$OUT/metodi-riepilogo.csv"
echo

# ---------------------------------------------------------------- 4. probabilita' di annotazione
echo "== 4. Probabilita' che un metodo sia annotato"
echo
"$JAVA8/bin/jar" tf "$JPACMAN_JAR" | grep '^nl/tudelft/jpacman/.*\.class$' | sed 's/\.class$//; s#/#.#g' > "$OUT/classi.txt"
TOTALE="$("$JAVA8/bin/javap" -p -cp "$JPACMAN_JAR" $(cat "$OUT/classi.txt") 2>/dev/null | awk '
	/\);$/ && /\(/ && !/ abstract / && !/^ *abstract / {
		head = $0; sub(/\(.*/, "", head); n = split(head, words, " "); name = words[n]
		if (name ~ /\./ || name ~ /^lambda\$/ || name ~ /^access\$/) next
		count++
	}
	END { print count + 0 }')"
ANNOTATI="$(wc -l < "$OUT/annotati.txt")"
INVOCATI="$(($(wc -l < "$OUT/metodi-riepilogo.csv") - 1))"
echo "Metodi annotati nelle partite:     $ANNOTATI"
sed 's/^/  /' "$OUT/annotati.txt"
echo "Metodi totali di JPacman:          $TOTALE  ($(wc -l < "$OUT/classi.txt") classi nl.tudelft.jpacman)"
awk -v a="$ANNOTATI" -v t="$TOTALE" -v i="$INVOCATI" 'BEGIN {
	printf "Probabilita'\'' = %d / %d * 100 = %.3f%%\n", a, t, (t ? a / t * 100 : 0)
	printf "Rispetto ai soli metodi invocati nelle partite (%d): %.3f%%\n", i, (i ? a / i * 100 : 0)
}'
echo

# ---------------------------------------------------------------- 5. fractested pesato
echo "== 5. fractested pesato: richieste di sessione su uno stato gia' testato"
echo
if grep -qP '^nuovo\t' "$OUT"/partite/*/richieste.tsv 2>/dev/null; then
	echo "Modalita' LSH: gia' testato = il server LSH lo considera simile a uno stato gia' testato"
else
	echo "Modalita' probabilita': gia' testato = lo stesso stato catturato ha gia' avuto una sessione prima nella stessa partita"
fi
awk -F, '
	NR == 1 { next }
	{
		games++; n += $7; hit += $8; lastN += $9; lastHit += $10; distinct += $11; cov += $12; n1 += $13; drop += $14
		rows[games] = sprintf("%-10s %9d %11d %10.3f %14.3f %8d %8d", $1, $7, $8, $15, $16, $11, $12)
		if ($7) { sumFrac += $15; withReq++ }
	}
	END {
		if (n == 0) { print "Nessuna richiesta di sessione valutata"; exit }
		printf "Richieste valutate: %d (%.1f per partita), scartate dalla coda: %d\n", n, n / games, drop
		printf "fractested pesato, su tutte le richieste:         %.4f   (1 - fractested = %.4f)\n", hit / n, 1 - hit / n
		printf "fractested pesato, sull'\''ultimo quarto di ogni partita: %.4f   (1 - fractested = %.4f)\n", (lastN ? lastHit / lastN : 0), (lastN ? 1 - lastHit / lastN : 0)
		printf "Media dei fractested pesati delle partite:        %.4f\n", sumFrac / withReq
		printf "fractested uniforme (stati coperti / stati distinti, somma sulle partite): %.4f\n", cov / distinct
		printf "Good-Turing, probabilita'\'' che la prossima richiesta sia su uno stato mai visto: %.4f\n", n1 / n
		print ""
		printf "%-10s %9s %11s %10s %14s %8s %8s\n", "partita", "richieste", "giaTestate", "fractested", "ultimoQuarto", "stati", "coperti"
		for (i = 1; i <= games; i++) print rows[i]
	}
' "$OUT/partite.csv"
echo "Richieste una per una, con fractested cumulato e su $FINESTRA richieste: $OUT/tutti-fractested.csv"
} | tee "$OUT/report.txt"
