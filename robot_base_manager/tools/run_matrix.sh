#!/bin/sh
# run_matrix.sh - Lancia balance_sim.gd in parallelo, un processo per Tesi, e unisce i CSV.
# Uso: tools/run_matrix.sh <cartella_risultati> [altre opzioni per balance_sim.gd]
# Esempio: tools/run_matrix.sh /tmp/bilanciamento runs=3 base=all
GODOT=${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}
OUT=$1
shift
mkdir -p "$OUT"
cd "$(dirname "$0")/.." || exit 1
for E in NUCLEARE PSICOTRONICA XENOBIOLOGIA FOTONICA QUANTISTICA MAGNETICA; do
	"$GODOT" --headless --path . -s tools/balance_sim.gd -- energy=$E out="$OUT/$E.csv" "$@" > "$OUT/$E.log" 2>&1 &
done
wait
head -1 "$OUT/NUCLEARE.csv" > "$OUT/all.csv"
for E in NUCLEARE PSICOTRONICA XENOBIOLOGIA FOTONICA QUANTISTICA MAGNETICA; do
	tail -n +2 "$OUT/$E.csv" >> "$OUT/all.csv"
done
echo "Risultati in $OUT/all.csv"
