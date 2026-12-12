# dart2py: transpilador Dart → Python

Transpilador de Dart 3 (linguagem de origem) para Python 3 (linguagem de destino), feito com **Flex** e **Bison** em **C**.

## Etapa 1: análise léxica

Nesta etapa o `dart2py` lê um programa Dart e mostra a sequência de tokens reconhecidos.

- `src/lexer.l` (Flex): reconhece palavras reservadas, identificadores (inclusive com `$`), literais inteiros, hexadecimais e reais, strings simples, raw (`r'...'`), multilinha (`'''...'''`) e interpoladas (`$x`, `${expr}`), operadores (`~/`, `??`, `?.`, `..`, `...`, `=>`, atribuições compostas) e comentários `//`, `///` e `/* */` aninhados.
- `src/tokens.c`: guarda os tokens num vetor e faz um **pré-processamento** que resolve ambiguidades olhando o contexto: palavras contextuais (`async`, `await`, `get`, `set`, `on`, `late`, `required`, `when`…) só viram palavra-chave onde funcionam como tal; `<` de argumentos de tipo vira `TLT`; `?` de tipo anulável vira `QT`; `(` de função anônima vira `LLP`; `{` de literal de Set/Map vira `LBL`; anotações (`@override`) e `import` são descartados.
- `src/parser.y`: por enquanto só declara os tokens (o Bison gera `parser.tab.h`).

## Como compilar e executar

Precisa de `flex`, `bison`, `gcc` e `make` (`sudo apt install flex bison gcc make`).

```bash
cd transpilador
make
./dart2py ../exemplos-origem/05_escopo_closures.dart            # tokens após o pré-processamento
./dart2py ../exemplos-origem/05_escopo_closures.dart --brutos   # tokens como o Flex leu
make test
```

Erros léxicos são mostrados com o arquivo e a linha:

```
testes/erros/02_caractere.dart:3: erro léxico: caractere inesperado '#'
```

## Próximas etapas

Análise sintática (Bison) e construção da árvore sintática; depois, a geração do código Python.
