// 13_geradores.dart
//
// Geradores em Dart 3 (sync* e async*), simulando a leitura de sensores de
// uma estação meteorológica.
//
// Executar com:  dart run 13_geradores.dart
//
// GERADORES SÃO CO-ROTINAS
//
// Uma função comum roda do início ao fim de uma vez e, ao retornar, seu
// registro de ativação (variáveis locais, ponto de execução) é descartado.
// Um gerador é uma CO-ROTINA: ele pode SUSPENDER a execução no meio do corpo
// (em cada yield), devolver um valor a quem pediu, e depois RETOMAR
// exatamente de onde parou, com as variáveis locais intactas, quando o
// próximo valor for pedido.
//
//   sync*  -> devolve um Iterable<T>. Modelo "pull": o consumidor puxa cada
//             valor chamando moveNext() (o for-in faz isso por baixo).
//   async* -> devolve um Stream<T>. Modelo "push": o gerador emite valores
//             de forma assíncrona e também pode suspender em await.
//
// Como o compilador implementa isso? Ele transforma o corpo do gerador numa
// MÁQUINA DE ESTADOS: cada yield (e cada await) vira um ponto de retomada
// numerado, e as variáveis locais que precisam sobreviver entre as
// suspensões passam a ser campos de um objeto no heap, em vez de ficarem na
// pilha. Cada chamada a moveNext() executa o corpo até o próximo yield.

Future<void> main() async {
  secaoFibonacci();
  secaoAvaliacaoPreguicosa();
  await secaoAsyncStar();
  await secaoYieldStar();
}

// ---------------------------------------------------------------------------
// 1. sync*: Fibonacci infinito
// ---------------------------------------------------------------------------

/// Sequência de Fibonacci INFINITA. O while (true) não trava o programa,
/// porque o gerador suspende em cada yield e só continua se alguém pedir o
/// próximo valor.
Iterable<int> fibonacci() sync* {
  var (a, b) = (0, 1);
  while (true) {
    yield a;
    (a, b) = (b, a + b);
  }
}

void secaoFibonacci() {
  print('=== sync*: Fibonacci infinito ===');

  // take(10) pede só 10 valores; depois disso o gerador nunca é retomado.
  print(fibonacci().take(10).toList());
  // [0, 1, 1, 2, 3, 5, 8, 13, 21, 34]

  // Outras operações preguiçosas também funcionam com a sequência infinita.
  print(fibonacci().where((n) => n.isEven).take(5).toList());
  // [0, 2, 8, 34, 144]
  print(fibonacci().firstWhere((n) => n > 1000)); // 1597

  // fibonacci().toList() NUNCA terminaria: toList consome tudo, e "tudo"
  // é infinito.
  print('');
}

// ---------------------------------------------------------------------------
// 2. Prova da avaliação preguiçosa
// ---------------------------------------------------------------------------

/// Simula um termômetro. Os prints mostram em que momento cada trecho do
/// corpo realmente executa.
Iterable<int> leiturasDoTermometro() sync* {
  print('  [gerador] corpo iniciado');
  for (var i = 1;; i++) {
    print('  [gerador] lendo sensor #$i');
    yield 20 + i; // SUSPENDE aqui e entrega o valor
    print('  [gerador] retomado depois do #$i'); // só roda no PRÓXIMO pedido
  }
}

void secaoAvaliacaoPreguicosa() {
  print('=== avaliação preguiçosa ===');

  // Chamar a função NÃO executa o corpo: apenas cria o Iterable.
  final leituras = leiturasDoTermometro();
  print('gerador criado; nenhuma linha do corpo rodou ainda');

  for (final temperatura in leituras.take(3)) {
    print('consumidor recebeu $temperatura °C');
  }
  // gerador criado; nenhuma linha do corpo rodou ainda
  //   [gerador] corpo iniciado
  //   [gerador] lendo sensor #1
  // consumidor recebeu 21 °C
  //   [gerador] retomado depois do #1
  //   [gerador] lendo sensor #2
  // consumidor recebeu 22 °C
  //   [gerador] retomado depois do #2
  //   [gerador] lendo sensor #3
  // consumidor recebeu 23 °C
  //
  // Repare na alternância: gerador e consumidor se revezam, um valor por vez.
  // E "retomado depois do #3" NUNCA aparece: take(3) não pede um 4º valor,
  // então o gerador fica suspenso no yield para sempre (e é coletado pelo
  // garbage collector).

  // Percorrer o mesmo Iterable de novo reinicia o corpo do zero: cada
  // iterador ganha a sua própria execução da co-rotina.
  print(leituras.first);
  //   [gerador] corpo iniciado
  //   [gerador] lendo sensor #1
  // 21
  print('');
}

// ---------------------------------------------------------------------------
// 3. async*: leituras assíncronas consumidas com await for
// ---------------------------------------------------------------------------

/// Emite [quantidade] leituras de umidade, uma a cada 300 ms. Além de
/// suspender em yield, um gerador async* pode suspender em await, liberando
/// o event loop enquanto o "sensor" não responde.
Stream<double> sensorUmidade(int quantidade) async* {
  for (var i = 1; i <= quantidade; i++) {
    await Future.delayed(const Duration(milliseconds: 300));
    yield 40.0 + i * 2.5;
  }
}

Future<void> secaoAsyncStar() async {
  print('=== async* e await for ===');

  // Como no sync*, chamar a função não inicia o corpo; ele só começa quando
  // alguém escuta o Stream (o await for faz isso).
  final umidade = sensorUmidade(3);
  print('aguardando leituras...'); // aguardando leituras...

  // await for: a cada volta, main suspende até o Stream emitir o próximo
  // valor (aqui, ~300 ms entre uma leitura e outra). O laço termina quando
  // o gerador chega ao fim do corpo e o Stream é fechado.
  await for (final valor in umidade) {
    print('umidade: $valor%');
  }
  // umidade: 42.5%
  // umidade: 45.0%
  // umidade: 47.5%
  print('stream encerrado'); // stream encerrado
  print('');
}

// ---------------------------------------------------------------------------
// 4. yield*: delegar a outro gerador
// ---------------------------------------------------------------------------

Stream<String> sensorPressao() async* {
  for (final hPa in [1013, 1011]) {
    await Future.delayed(const Duration(milliseconds: 200));
    yield 'pressão $hPa hPa';
  }
}

/// yield* recebe um Stream (ou, num sync*, um Iterable) e emite TODOS os
/// valores dele, um por um, antes de continuar. É a delegação para outro
/// gerador: o gerador externo fica suspenso enquanto o interno produz.
/// Sem yield*, seria preciso escrever: await for (x in s) { yield x; }
Stream<String> coletaDaEstacao() async* {
  yield 'início da coleta';
  yield* sensorUmidade(2).map((u) => 'umidade $u%');
  yield* sensorPressao();
  yield 'fim da coleta';
}

Future<void> secaoYieldStar() async {
  print('=== yield* ===');

  await for (final linha in coletaDaEstacao()) {
    print(linha);
  }
  // início da coleta
  // umidade 42.5%
  // umidade 45.0%
  // pressão 1013 hPa
  // pressão 1011 hPa
  // fim da coleta
}
