# dart2py: transpilador Dart → Python

Transpilador de Dart 3 (linguagem de origem) para Python 3 (linguagem de destino), feito com **Flex** e **Bison** em **C**.

## Etapa 2: análise sintática e árvore sintática (AST)

| Etapa | Arquivo | Situação |
|---|---|---|
| Análise léxica (Flex) | `src/lexer.l`, `src/tokens.c` | pronta |
| Análise sintática (Bison, LALR(1)) | `src/parser.y` | pronta |
| Árvore sintática | `src/ast.h`, `src/ast.c` | pronta |
| Geração de código Python | — | próxima etapa |

A gramática (`src/parser.y`) cobre declarações de variáveis (`var`, `final`, `const`, `late`, tipos genéricos e anuláveis), funções com parâmetros posicionais, opcionais e nomeados, funções anônimas, classes, construtores, getters/setters, operadores, enums, records, expressões com a precedência de Dart, cascatas (`..`), coleções com `if`/`for`/spread, `if`, `switch` (comando e expressão), `for`, `for-in`, `while`, `do-while`, `try`/`catch`/`finally`, `async`/`await`, `sync*`/`async*`/`yield` e os padrões de Dart 3 (records, objetos, listas, mapas, relacionais, `when`).

Os conflitos shift/reduce que sobram estão declarados com `%expect` e são todos resolvidos por shift, que é o comportamento correto (o corpo de `=> expr` vai o mais longe possível, `a.b(c)` é uma chamada).

## Como compilar e executar

```bash
cd transpilador
make
./dart2py ../exemplos-origem/07_condicionais.dart           # verifica a sintaxe
./dart2py ../exemplos-origem/07_condicionais.dart --ast     # mostra a árvore sintática
./dart2py ../exemplos-origem/07_condicionais.dart --tokens  # mostra os tokens
make test       # os 18 exemplos devem ser aceitos e testes/erros, rejeitados
```

Erros são mostrados com o arquivo e a linha:

```
testes/erros/01_parentese.dart:4: erro sintático: syntax error, unexpected '{', expecting CASE or ')'
```
