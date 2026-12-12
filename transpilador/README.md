# dart2py: transpilador Dart → Python

Transpilador de **Dart 3** (linguagem de origem) para **Python 3** (linguagem de destino), feito com **Flex** (análise léxica), **Bison** (análise sintática LALR(1)) e **C** (pré-processamento de tokens, árvore sintática e geração de código).

Trabalho da disciplina de Compiladores (UERN, 2026.2).

## Pipeline

```
programa.dart
   │  Flex (src/lexer.l)                    análise léxica: texto → tokens
   ▼
vetor de tokens
   │  pré-processamento (src/tokens.c)      desambiguação pelo contexto
   ▼
   │  Bison (src/parser.y)                  análise sintática LALR(1)
   ▼
árvore sintática (src/ast.c)
   │  gerador (src/codegen.c)               escopos, tipos e tradução
   ▼
programa.py  +  dart_rt.py (biblioteca de suporte)
```

## Requisitos

- `flex`, `bison`, `gcc` e `make` para compilar o transpilador;
- **Python 3.12 ou mais novo** para executar o código gerado (o suporte a `async` usa as tarefas "ansiosas" do asyncio, que rodam até o primeiro `await`, como em Dart).

```bash
sudo apt install flex bison gcc make python3
```

## Como compilar e executar

```bash
cd transpilador
make                                              # gera o executável ./dart2py

./dart2py programa.dart                           # escreve o Python na tela
./dart2py programa.dart -o saida/programa.py      # grava o .py e o dart_rt.py na pasta
python3 saida/programa.py

./dart2py programa.dart --tokens                  # só a análise léxica
./dart2py programa.dart --ast                     # mostra a árvore sintática
./dart2py programa.dart --check                   # só verifica a sintaxe

make test        # testes/*.dart (compara com .saida) e testes/erros (devem ser rejeitados)
make exemplos    # os 18 exemplos da 1ª unidade, conferidos com os comentários
```

Erros léxicos, sintáticos e de tradução são mostrados com o arquivo e a linha:

```
testes/erros/02_caractere.dart:3: erro léxico: caractere inesperado '#'
testes/erros/03_ponto_virgula.dart:4: erro sintático: syntax error, unexpected ID, expecting ';'
```

## Estrutura

```
transpilador/
├── Makefile
├── src/
│   ├── lexer.l        análise léxica (Flex)
│   ├── tokens.c/.h    vetor de tokens e pré-processamento (desambiguação)
│   ├── parser.y       gramática de Dart 3 (Bison) e construção da AST
│   ├── ast.c/.h       nós da árvore sintática e impressão (--ast)
│   ├── codegen.c/.h   geração do código Python
│   └── main.c         linha de comando
├── runtime/
│   └── dart_rt.py     biblioteca de suporte (embutida no executável)
└── testes/
    ├── *.dart, *.saida         programas de teste e saídas esperadas
    ├── erros/                  programas com erro léxico ou sintático
    ├── rodar.sh                make test
    ├── rodar_exemplos.sh       make exemplos
    └── conferir_comentarios.py compara a saída com os comentários dos exemplos
```

## O que é traduzido

| Dart | Python gerado |
|---|---|
| `var x = 1;` / `int x = 1;` / `String? s;` | `x = 1` / `x = 1` / `s = None` |
| `double v = 0;` | `v = 0.0` (int literal vira double quando o tipo é double) |
| `print('Olá, $nome ${a + b}')` | `print(f'Olá, {dstr(nome)} {dstr(a + b)}')` (`{nome}` direto quando o tipo é `String` ou `int`) |
| `stdin.readLineSync()`, `stdout.write(x)`, `int.parse(s)` | `stdin.readLineSync()` e `stdout.write(x)` de `dart_rt` (`null` no fim da entrada), `int_parse(s)` |
| `a ~/ b`, `a % b`, `a ?? b`, `x ??= v` | `idiv(a, b)`, `a % b` / `mod(a, b)`, `a if a is not None else b`, `if x is None: x = v` |
| `&& \|\| !` | `and or not` |
| `if / else if / else` | `if / elif / else` |
| `switch` (comando e expressão), padrões de Dart 3 | cadeia `if/elif` ou expressão condicional, com `:=` para ligar variáveis |
| `for (var i = 0; i < n; i++)` | `for i in range(n)` (ou `while` quando não cabe em `range`) |
| `for (final x in xs)`, `while`, `do-while`, `break rotulo` | `for x in xs`, `while`, `while True ... break`, flag de saída |
| funções, `=>`, parâmetros `[opcionais]` e `{nomeados}` | `def`, valores padrão e parâmetros keyword-only (após `*`) |
| funções anônimas e closures | `lambda` ou `def` auxiliar; `nonlocal`/`global`; captura por volta de laço |
| classes, construtores, getters/setters, operadores, `static`, `late` | `class`, `__init__`, `property`, `__add__`/`__eq__`..., `@staticmethod`, descritor `Late` |
| enums, records, cascatas, `const` | `DartEnum`, `Record`, expressão com `:=`, objetos canônicos |
| `try`/`on`/`catch (e, s)`/`finally`, `throw`, `rethrow` | `try`/`except` + teste de tipo, `raise_()`, `raise` |
| `sync*`/`yield`, `async`/`await`, `async*`/`await for` | gerador Python reexecutável, `async def` + asyncio, gerador assíncrono |
| `Future`, `Completer`, `Timer`, `Stream`, `StreamController` | classes de `dart_rt.py` sobre o asyncio |
| `Isolate.run`, `Isolate.spawn`, `SendPort`/`ReceivePort` | processos (`fork`), com mensagens copiadas por filas |

A biblioteca `dart_rt.py` reproduz a semântica de Dart onde o Python é diferente: `print(true)` mostra `true`, `print(2.0)` mostra `2.0`, `1 / 0` vale `Infinity`, listas comparam identidade com `==`, `length` de String conta unidades UTF-16, `Set` mantém a ordem de inserção, `Iterable.map` é preguiçoso, microtarefas rodam antes dos eventos do laço, etc.

## Resultados com os exemplos da 1ª unidade

Os 18 exemplos de `exemplos-origem` são transpilados e executados sem erro. A tabela compara a saída com os valores esperados que os exemplos trazem em comentários (`print(x); // valor`):

| Exemplo | Valores conferidos |
|---|---|
| 01_tipos_basicos | 47 de 50 |
| 02_colecoes | 43 de 43 |
| 03_variaveis_referencias | 30 de 30 |
| 04_identificadores | 16 de 16 |
| 05_escopo_closures | 11 de 11 |
| 06_operadores | 38 de 38 |
| 07_condicionais | 4 de 4 |
| 08_repeticao | 4 de 4 |
| 09_funcoes | 29 de 29 |
| 10_parametros | 6 de 6 |
| 11_lambdas_callbacks | 23 de 23 |
| 12_genericos | 31 de 39 |
| 13_geradores | 3 de 4 |
| 14_async_future | 3 de 3 |
| 15_isolates | 6 de 6 |
| 16_sincronizacao | 7 de 7 |
| 17_excecoes | sem comentários de saída; conferido manualmente |
| 18_streams_eventos | 1 de 1 |

As diferenças vêm de limitações conhecidas (abaixo). No exemplo 13, o item que não confere é um comentário explicativo, não uma saída.

## Limitações conhecidas

- **Inteiros de 64 bits**: em Python, `int` não tem limite, então `maiorInt + 1` não "dá a volta" como em Dart (exemplo 01).
- **Genéricos reificados**: o Python apaga os tipos. O `dart2py` aproxima `T` pelo tipo do argumento e guarda os argumentos de tipo explícitos (`Repositorio<Cliente>()`), mas casos como `numeros.add(1.5)` em uma `List<int>` não geram erro (exemplo 12).
- **Extension methods** não são suportados.
- Strings com `${...}` que repetem as próprias aspas funcionam, mas exigem Python 3.12+.
- O código gerado para `isolates` usa `fork` (Linux/macOS).
