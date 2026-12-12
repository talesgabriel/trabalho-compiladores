# Exemplos em Dart 3

Esta pasta reúne 18 programas curtos em Dart 3. Cada um demonstra um conceito de linguagens de programação dentro de um cenário do dia a dia, como conversão de unidades, reserva de assentos ou leitura de sensores.

Todos os arquivos:

- rodam sozinhos, com um `main()` executável;
- não usam pacotes externos, só as bibliotecas do SDK (`dart:core`, `dart:async`, `dart:typed_data`, `dart:isolate`);
- trazem comentários em português explicando cada conceito;
- mostram a saída esperada em um comentário ao lado de cada `print`.

O arquivo [`prompts.txt`](prompts.txt) registra os prompts usados para gerar cada exemplo.

## Arquivos

| Arquivo | Tópico | Cenário |
|---|---|---|
| `01_tipos_basicos.dart` | Tipos básicos: `int` de 64 bits e overflow, `double` IEEE 754, `num`, `String` UTF-16, `bool` sem truthiness, tipos como objetos | Calculadora de conversão de unidades |
| `02_colecoes.dart` | `List` fixa e expansível, `Set`, `Map`, records, enum aprimorado, `Uint8List` e `Float64List` | Estoque de uma loja |
| `03_variaveis_referencias.dart` | `var` e inferência, `dynamic`, tipos anuláveis (`?.`, `??`, `!`), `final` x `const`, canonicalização, `late`, aliasing de referências | Cadastro de usuários |
| `04_identificadores.dart` | Regras de identificadores, privacidade com `_`, palavras reservadas, built-in identifiers e palavras contextuais, convenções de nomes | Sistema de biblioteca |
| `05_escopo_closures.dart` | Escopo léxico, sombreamento, closures, escopo x tempo de vida, variável nova a cada volta do `for` | Gerador de senhas de atendimento |
| `06_operadores.dart` | Precedência, associatividade, `/` x `~/`, `%` com negativos, curto-circuito, `??=`, cascata, sobrecarga de operadores | Física 2D |
| `07_condicionais.dart` | `if`/`else`, ternário, `switch` expression com padrões, if-case, `switch` sem fall-through, sealed class e exaustividade | Resultado de alunos |
| `08_repeticao.dart` | `for`, `while`, `do-while`, `for-in` e `Iterator`, `continue`, `break`, `break` rotulado, collection-for/if | Fila de pedidos de um restaurante |
| `09_funcoes.dart` | Funções de topo e com seta, funções locais recursivas, métodos de instância e estáticos, getters e setters, tear-offs | Conta bancária |
| `10_parametros.dart` | Parâmetros posicionais, opcionais e nomeados, passagem por valor da referência, ausência de `ref`/`out` | Agendamento de consultas |
| `11_lambdas_callbacks.dart` | `typedef`, callbacks, lambdas, funções que devolvem funções, composição, `map`/`where`/`fold`/`reduce` | Pipeline de filtros de imagem |
| `12_genericos.dart` | Funções e classes genéricas, `T extends num`, inferência de argumentos de tipo, genéricos reificados (em contraste com o type erasure do Java) | Repositório genérico de dados |
| `13_geradores.dart` | Geradores `sync*` e `async*`, avaliação preguiçosa, `yield*`, geradores como co-rotinas | Leitura de sensores |
| `14_async_future.dart` | `Future`, `async`/`await`, `then`/`catchError`, ordem do event loop (microtasks x eventos), bloqueio do isolate | Download de arquivos |
| `15_isolates.dart` | `Isolate.run`, `Isolate.spawn` com `SendPort`/`ReceivePort`, isolates sem memória compartilhada | Contagem de números primos |
| `16_sincronizacao.dart` | Condição de corrida lógica, lock com fila de Futures, `Future.wait`, `Completer` | Reservas de assentos em um cinema |
| `17_excecoes.dart` | `Exception` x `Error`, exceção personalizada, `try`/`on`/`catch`, stack trace, `rethrow`, `finally`, propagação, erros assíncronos | Formulário de matrícula |
| `18_streams_eventos.dart` | `StreamController`, `listen`, `pause`/`resume`/`cancel`, streams single-subscription x broadcast, `where`/`map`, `Stream.periodic` | Monitoramento de servidores |

## Instalação do Dart SDK

Os exemplos usam recursos do Dart 3, como records, padrões, sealed classes e `Isolate.run`. Instale o Dart 3.0 ou mais recente.

### Windows

Com o **winget**:

```powershell
winget install --id Google.DartSDK -e
```

Se o comando não encontrar o pacote, confira o identificador com `winget search Dart`.

Com o **Chocolatey** (em um terminal aberto como administrador):

```powershell
choco install dart-sdk
```

Feche e abra o terminal depois da instalação para que o `dart` entre no `PATH`.

### Linux (Debian/Ubuntu, com apt)

Adicione o repositório oficial do Dart e instale o pacote:

```bash
sudo apt-get update
sudo apt-get install apt-transport-https
wget -qO- https://dl-ssl.google.com/linux/linux_signing_key.pub \
  | sudo gpg --dearmor -o /usr/share/keyrings/dart.gpg
echo 'deb [signed-by=/usr/share/keyrings/dart.gpg arch=amd64] https://storage.googleapis.com/download.dartlang.org/linux/debian stable main' \
  | sudo tee /etc/apt/sources.list.d/dart_stable.list
sudo apt-get update
sudo apt-get install dart
```

O SDK fica em `/usr/lib/dart`. Se o comando `dart` não for encontrado, adicione esta linha ao `~/.bashrc` (ou ao arquivo de configuração do seu shell):

```bash
export PATH="$PATH:/usr/lib/dart/bin"
```

### macOS (Homebrew)

```bash
brew tap dart-lang/dart
brew install dart
```

## Verificação

Confira se o SDK está instalado e se a versão é 3.x:

```bash
dart --version
```

A saída deve ser parecida com `Dart SDK version: 3.x.y (stable) ...`.

## Execução

Dentro desta pasta, rode qualquer exemplo com:

```bash
dart run <arquivo>.dart
```

Por exemplo:

```bash
dart run 01_tipos_basicos.dart
dart run 14_async_future.dart
```

Compare o que aparece no terminal com os comentários ao lado de cada `print`. Algumas saídas variam de uma execução para outra, como tempos medidos em milissegundos e caminhos em stack traces. Nesses casos, o comentário avisa.

Alguns exemplos esperam de propósito antes de terminar, porque simulam latência de rede, temporizadores ou cálculos pesados. É o caso de `13_geradores.dart`, `14_async_future.dart`, `15_isolates.dart`, `16_sincronizacao.dart` e `18_streams_eventos.dart`.

## Observação sobre `15_isolates.dart`

O `15_isolates.dart` usa a biblioteca `dart:isolate`, que só existe nas **plataformas nativas**: a Dart VM (`dart run`), executáveis compilados com `dart compile exe` e aplicativos Flutter para celular e desktop.

Ele **não funciona na web**, ou seja, compilado com `dart compile js`, `dart compile wasm` ou rodado no DartPad. No navegador, o paralelismo é feito com Web Workers.

Todos os outros exemplos funcionam nas plataformas nativas. O `01_tipos_basicos.dart` também explica, em comentário, como o `int` se comporta de forma diferente quando o código é compilado para JavaScript.
