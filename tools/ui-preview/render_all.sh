#!/bin/sh
# Renders every scene at desktop and phone size into OUT (default: ./out).
#   ./render_all.sh [OUT] [scene ...]
cd "$(dirname "$0")"
OUT=${1:-out}
shift 2>/dev/null
SCENES=${*:-"hud shop shop_balls pets index quests daily worlds zones store swing swing_aim toasts reveal_drop reveal_shake reveal_open reveal"}
LUNE=${LUNE:-$(command -v lune || echo "$HOME/.cargo/bin/lune")}
mkdir -p "$OUT"
for s in $SCENES; do
  for size in "desktop 1586 768" "phone 844 390 touch"; do
    set -- $size
    name=$1; w=$2; h=$3; t=$4
    if "$LUNE" run scene.luau "$s" "$w" "$h" $t > "$OUT/$s-$name.json" 2> "$OUT/$s-$name.err"; then
      python3 render.py "$OUT/$s-$name.json" "$OUT/$s-$name.png" --ratio ${RATIO:-1} && rm -f "$OUT/$s-$name.err"
    else
      echo "FAILED: $s $name"; head -5 "$OUT/$s-$name.err"
    fi
  done
done
