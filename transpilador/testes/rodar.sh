#!/bin/sh
# Testes do dart2py:
#   1. testes/*.dart: transpila, executa o Python (com testes/*.entrada na entrada
#      padrão, se existir) e compara com testes/*.saida
#   2. testes/erros/*.dart: o transpilador deve rejeitar com mensagem de erro
cd "$(dirname "$0")/.." || exit 1
TMP=$(mktemp -d)
ok=0; falhou=0
for dart in testes/*.dart; do
    base=$(basename "$dart" .dart)
    entrada=/dev/null
    [ -f "testes/$base.entrada" ] && entrada="testes/$base.entrada"
    if ./dart2py "$dart" -o "$TMP/$base.py" && python3 "$TMP/$base.py" < "$entrada" > "$TMP/$base.out" 2>&1 \
       && diff -u "testes/$base.saida" "$TMP/$base.out" > /dev/null; then
        echo "ok      $dart"; ok=$((ok + 1))
    else
        echo "FALHOU  $dart"; diff -u "testes/$base.saida" "$TMP/$base.out" | head -20; falhou=$((falhou + 1))
    fi
done
for dart in testes/erros/*.dart; do
    if msg=$(./dart2py "$dart" --check 2>&1); then
        echo "FALHOU  $dart (deveria ser rejeitado)"; falhou=$((falhou + 1))
    else
        echo "ok      $dart -> $msg"; ok=$((ok + 1))
    fi
done
rm -rf "$TMP"
echo "$ok ok, $falhou falha(s)"
[ "$falhou" -eq 0 ]
