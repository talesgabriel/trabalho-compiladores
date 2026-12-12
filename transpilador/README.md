# dart2py: transpilador Dart → Python

Transpilador de Dart 3 (linguagem de origem) para Python 3 (linguagem de destino), feito com **Flex** e **Bison** em **C**.

## Etapa 3: geração de código Python (núcleo da linguagem)

```
programa.dart → Flex → pré-processamento → Bison → AST → gerador (C) → programa.py + dart_rt.py
```

O gerador (`src/codegen.c`) já traduz:

- tipos básicos, declarações e atribuições (`var`, `final`, `const`, tipos explícitos e anuláveis);
- entrada e saída padrão: `print`, `stdin.readLineSync()`, `stdout.write`, e interpolação de strings (`'$x'`, `'${expr}'` viram f-strings);
- operadores aritméticos, relacionais e lógicos, `??`, `??=`, `++`, `--`, atribuições compostas, ternário;
- `if`/`else if`/`else`, `switch` com constantes, `for`, `for-in`, `while`, `do-while`, `break`, `continue`;
- funções com parâmetros posicionais, opcionais (`[ ]`) e nomeados (`{ }`, `required`), funções locais, funções anônimas e closures (com `nonlocal`/`global` quando necessário).

O código gerado importa `dart_rt.py`, uma biblioteca de suporte que o `dart2py` grava ao lado da saída. Ela reproduz o comportamento de Dart onde o Python é diferente: `print(true)` mostra `true`, `~/` trunca para zero, `%` nunca é negativo, `1 / 0` vale `Infinity`, `length` conta unidades UTF-16, e métodos como `where`, `map`, `fold`, `toStringAsFixed` e `padLeft` funcionam sobre os tipos do Python.

Ainda não traduzidos (o `dart2py` avisa com erro de tradução): classes, enums, records, exceções, cascatas, padrões de Dart 3, `async`/`await` e geradores.

## Como compilar e executar

Precisa de `flex`, `bison`, `gcc`, `make` e Python 3.10 ou mais novo.

```bash
cd transpilador
make
./dart2py ../exemplos-origem/05_escopo_closures.dart -o saida/escopo.py
python3 saida/escopo.py
make test        # testes/*.dart: transpila, executa (com testes/*.entrada na entrada) e compara com .saida
make exemplos    # tenta os 18 exemplos da 1ª unidade e confere com os comentários
```
