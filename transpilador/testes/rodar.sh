#!/bin/sh
# Testes das análises léxica e sintática:
#   1. os 18 exemplos da 1ª unidade (../exemplos-origem) devem ser aceitos;
#   2. os arquivos de testes/erros devem ser rejeitados com mensagem de erro e linha.
cd "$(dirname "$0")/.." || exit 1
ok=0; falhou=0
for dart in ../exemplos-origem/*.dart; do
    if ./dart2py "$dart" --check > /dev/null 2>&1; then
        echo "ok      $(basename "$dart")"; ok=$((ok + 1))
    else
        echo "FALHOU  $(basename "$dart"): $(./dart2py "$dart" --check 2>&1)"; falhou=$((falhou + 1))
    fi
done
for dart in testes/erros/*.dart; do
    if msg=$(./dart2py "$dart" --check 2>&1); then
        echo "FALHOU  $dart (deveria ser rejeitado)"; falhou=$((falhou + 1))
    else
        echo "ok      $dart -> $msg"; ok=$((ok + 1))
    fi
done
echo "$ok ok, $falhou falha(s)"
[ "$falhou" -eq 0 ]
