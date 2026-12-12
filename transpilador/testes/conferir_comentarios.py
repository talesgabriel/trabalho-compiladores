"""Confere a saída de um programa com as saídas esperadas escritas nos
comentários dos exemplos Dart (ex.: print(x); // 42).

Uso: python3 conferir_comentarios.py exemplo.dart saida.txt
Mostra cada valor esperado que não aparece na saída, na ordem.
"""
import re
import sys


def esperados(caminho):
    res = []
    for n, linha in enumerate(open(caminho, encoding='utf-8'), 1):
        m = re.match(r"\s*print\(.*\);\s*//\s?(.*)$", linha)
        if not m:
            continue
        txt = re.split(r"\s{2,}", m.group(1).rstrip())[0].strip()
        if not txt or txt.startswith('~') or 'depende' in txt:
            continue
        res.append((n, txt))
    return res


def main():
    exp = esperados(sys.argv[1])
    saida = open(sys.argv[2], encoding='utf-8').read().splitlines()
    pos, faltas = 0, 0
    for n, txt in exp:
        achou = None
        alternativas = [txt]
        m = re.match(r"^(.*\S)\s+\(.*\)$", txt)
        if m:
            alternativas.append(m.group(1))
        for i in range(pos, min(len(saida), pos + 60)):
            if any(saida[i].strip() == t or saida[i].strip().startswith(t) for t in alternativas):
                achou = i
                break
        if achou is None:
            faltas += 1
            print('  linha %d: esperado %r' % (n, txt))
        else:
            pos = achou + 1
    print('%d de %d valores esperados conferem' % (len(exp) - faltas, len(exp)))
    sys.exit(1 if faltas else 0)


if __name__ == '__main__':
    main()
