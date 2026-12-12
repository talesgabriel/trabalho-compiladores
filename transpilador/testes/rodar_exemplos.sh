#!/bin/sh
# Transpila e executa os 18 exemplos da 1ª unidade (pasta exemplos-origem) e
# confere a saída com os valores esperados escritos nos comentários.
#   ./testes/rodar_exemplos.sh            todos os exemplos
#   ./testes/rodar_exemplos.sh 07         só os que começam com 07
cd "$(dirname "$0")/.." || exit 1
EXEMPLOS=${EXEMPLOS:-../exemplos-origem}
SAIDA=${SAIDA:-saida-exemplos}
mkdir -p "$SAIDA"
for dart in "$EXEMPLOS"/*.dart; do
    base=$(basename "$dart" .dart)
    [ -n "$1" ] && case "$base" in "$1"*) ;; *) continue ;; esac
    if ! ./dart2py "$dart" -o "$SAIDA/$base.py" 2> "$SAIDA/$base.err"; then
        printf "%-28s ERRO DE TRADUÇÃO: %s\n" "$base" "$(cat "$SAIDA/$base.err")"; continue
    fi
    python3 "$SAIDA/$base.py" > "$SAIDA/$base.out" 2>&1
    st=$?
    r=$(python3 testes/conferir_comentarios.py "$dart" "$SAIDA/$base.out" | tail -1)
    printf "%-28s saída=%-3s %s\n" "$base" "$st" "$r"
done
