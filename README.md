# Trabalho de Compiladores — 2026.2

Repositório do trabalho da disciplina de Compiladores (semestre 2026.2): o **dart2py**, um transpilador de **Dart 3** para **Python 3** feito com **Flex** e **Bison** em **C**.

O repositório reúne o transpilador e os programas de exemplo na linguagem de origem, que demonstram conceitos de linguagens de programação: tipos, escopo, operadores, controle de fluxo, subprogramas, genéricos, concorrência, exceções e eventos.

Situação atual do transpilador: **léxico, sintático e geração de Python com classes, enums, records, coleções e exceções**.

## Estrutura

```
.
├── README.md                 este arquivo
├── transpilador/             o transpilador dart2py (Flex + Bison + C)
│   └── README.md             como compilar, usar e testar
└── exemplos-origem/          exemplos na linguagem de origem (Dart 3)
    ├── README.md             tabela de tópicos, instalação do Dart SDK e execução
    ├── prompts.txt           prompts usados na geração dos exemplos
    ├── 01_tipos_basicos.dart
    ├── ...
    └── 18_streams_eventos.dart
```

## Como usar o transpilador

```bash
cd transpilador
make
./dart2py ../exemplos-origem/01_tipos_basicos.dart -o saida/tipos.py
python3 saida/tipos.py
```

Mais detalhes em [`transpilador/README.md`](transpilador/README.md).

## Como executar os exemplos em Dart

Instale o Dart SDK 3.x e rode qualquer exemplo de dentro da pasta `exemplos-origem`:

```bash
cd exemplos-origem
dart run 01_tipos_basicos.dart
```

As instruções completas de instalação (Windows, Linux e macOS) e a lista de tópicos de cada arquivo estão em [`exemplos-origem/README.md`](exemplos-origem/README.md).
