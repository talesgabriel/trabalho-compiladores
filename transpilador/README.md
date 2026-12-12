# dart2py: transpilador Dart → Python

Transpilador de Dart 3 (linguagem de origem) para Python 3 (linguagem de destino), feito com **Flex** e **Bison** em **C**.

## Etapa 4: classes, coleções, records e exceções

Além do núcleo da linguagem (etapa 3), o gerador agora traduz:

- **classes**: campos, construtores (com `this.x`, `super.x`, lista de inicialização, construtores nomeados e `factory`), métodos, membros `static`, getters e setters (`property`), sobrecarga de operadores (`+` vira `__add__`, `==` vira `__eq__`...), herança e mixins, campos `late` (calculados no primeiro acesso);
- **enums**, inclusive com campos, construtor e métodos (`Categoria.alimento.taxa`);
- **records** (`(nome: 'Ana', idade: 20)`, `(1, 2)`), com igualdade por valor;
- **cascatas** (`obj..a = 1..m()`);
- **coleções**: `Set` com ordem de inserção, `Map`, spread (`...`), `if` e `for` dentro de literais, `const` (objetos e listas constantes iguais são o mesmo objeto);
- **exceções**: `throw`, `try`/`on`/`catch (e, s)`/`finally`, `rethrow`, exceções da biblioteca de Dart (`FormatException`, `RangeError`, `StateError`...) e exceções do próprio programa;
- `break` com rótulo.

Ainda não traduzidos: padrões de Dart 3 (switch expression, if-case, desestruturação), genéricos reificados, `async`/`await`, geradores e streams.

## Como compilar e executar

```bash
cd transpilador
make
./dart2py ../exemplos-origem/09_funcoes.dart -o saida/funcoes.py
python3 saida/funcoes.py
make test
make exemplos
```
