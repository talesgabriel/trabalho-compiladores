#!/bin/sh
# Testes da análise léxica:
#   1. os exemplos da 1ª unidade (../exemplos-origem) devem ser lidos sem erro léxico;
#   2. os arquivos de testes/erros devem ser rejeitados com mensagem de erro e linha.
cd "$(dirname "$0")/.." || exit 1
ok=0; falhou=0
for dart in ../exemplos-origem/*.dart; do
    if n=$(./dart2py "$dart" 2>/dev/null | wc -l) && [ "$n" -gt 0 ]; then
        echo "ok      $(basename "$dart") ($n tokens)"; ok=$((ok + 1))
    else
        echo "FALHOU  $dart"; ./dart2py "$dart" > /dev/null; falhou=$((falhou + 1))
    fi
done
for dart in testes/erros/*.dart; do
    if msg=$(./dart2py "$dart" 2>&1 >/dev/null) && [ -z "$msg" ]; then
        echo "FALHOU  $dart (deveria ser rejeitado)"; falhou=$((falhou + 1))
    else
        echo "ok      $dart -> $msg"; ok=$((ok + 1))
    fi
done
echo "$ok ok, $falhou falha(s)"
[ "$falhou" -eq 0 ]
