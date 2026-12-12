// 14_async_future.dart
//
// Programação assíncrona com Future em Dart 3, simulando o download de
// arquivos de um servidor.
//
// Executar com:  dart run 14_async_future.dart
//
// MODELO DE EXECUÇÃO DO DART
//
// Um programa Dart roda dentro de um ISOLATE: uma única thread de execução,
// com a sua própria memória, e um EVENT LOOP. O event loop tem duas filas:
//
//   - fila de MICROTASKS: tarefas curtas e urgentes (scheduleMicrotask,
//     Future.microtask, continuações de Futures já completos);
//   - fila de EVENTOS: timers (Future(), Future.delayed), I/O, mensagens
//     de outros isolates, eventos de interface.
//
// O laço funciona assim:
//   1. executa o código síncrono atual até o fim;
//   2. ESVAZIA a fila de microtasks (inclusive microtasks agendadas por
//      outras microtasks);
//   3. pega UM evento da fila de eventos, executa, e volta ao passo 2.
//
// Consequência: enquanto houver microtasks, nenhum evento é processado.

import 'dart:async';
import 'dart:isolate';

Future<void> main() async {
  await secaoAsyncAwait();
  await secaoThenCatchError();
  await secaoEventLoop();
  await secaoBloqueio();
}

// ---------------------------------------------------------------------------
// "Servidor" de arquivos simulado
// ---------------------------------------------------------------------------

/// Arquivos disponíveis e seus tamanhos em KB.
const servidor = {'relatorio.pdf': 820, 'foto.png': 2400, 'musica.mp3': 5100};

class FalhaDeDownload implements Exception {
  const FalhaDeDownload(this.arquivo, this.codigo);
  final String arquivo;
  final int codigo;

  @override
  String toString() => 'FalhaDeDownload($codigo): $arquivo';
}

/// Simula um download: espera a "latência da rede" e devolve uma descrição
/// do arquivo, ou falha se ele não existir.
///
/// Uma função async SEMPRE devolve um Future. O return 'texto' completa o
/// Future com esse valor; o throw completa o Future com um ERRO.
Future<String> baixarArquivo(String nome, {int latenciaMs = 300}) async {
  await Future.delayed(Duration(milliseconds: latenciaMs));
  final tamanho = servidor[nome];
  if (tamanho == null) throw FalhaDeDownload(nome, 404);
  return '$nome ($tamanho KB)';
}

// ---------------------------------------------------------------------------
// 1. Future<T> com async/await e Future.delayed
// ---------------------------------------------------------------------------
Future<void> secaoAsyncAwait() async {
  print('=== Future<T>, async/await ===');

  // Um Future<String> é a PROMESSA de uma String que ficará pronta no futuro.
  // await suspende ESTA função (sem bloquear o isolate) até o Future
  // completar, e então entrega o valor já "desembrulhado" (String).
  print('iniciando download de relatorio.pdf...');
  final conteudo = await baixarArquivo('relatorio.pdf');
  print('baixado: $conteudo');
  // iniciando download de relatorio.pdf...
  // baixado: relatorio.pdf (820 KB)        (~300 ms depois)

  // Sequencial: o segundo download só começa quando o primeiro termina.
  final cronometro = Stopwatch()..start();
  final foto = await baixarArquivo('foto.png');
  final musica = await baixarArquivo('musica.mp3');
  final tempoSequencial = cronometro.elapsedMilliseconds; // ~600 ms
  print([foto, musica]); // [foto.png (2400 KB), musica.mp3 (5100 KB)]

  // Concorrente: os dois downloads são INICIADOS juntos e esperados juntos.
  // Não há duas threads: as duas esperas (timers) estão pendentes ao mesmo
  // tempo no event loop, e o isolate fica livre enquanto isso.
  cronometro.reset();
  final ambos = await Future.wait([
    baixarArquivo('foto.png'),
    baixarArquivo('musica.mp3'),
  ]);
  final tempoConcorrente = cronometro.elapsedMilliseconds; // ~300 ms
  print(ambos); // [foto.png (2400 KB), musica.mp3 (5100 KB)]
  print(tempoConcorrente < tempoSequencial); // true
  print('');
}

// ---------------------------------------------------------------------------
// 2. then/catchError versus try/await
// ---------------------------------------------------------------------------

/// Estilo com CALLBACKS: then registra o que fazer com o valor, catchError
/// o que fazer com o erro, whenComplete o que fazer em qualquer caso.
Future<void> baixarComThen(String nome) {
  return baixarArquivo(nome)
      .then((conteudo) => print('  then: $conteudo'))
      .catchError((Object erro) => print('  catchError: $erro'))
      .whenComplete(() => print('  whenComplete: conexão fechada'));
}

/// O MESMO comportamento com async/await: o código fica com cara de código
/// síncrono, e os erros do Future são tratados com try/catch comum.
///   then          <->  o código depois do await
///   catchError    <->  catch
///   whenComplete  <->  finally
Future<void> baixarComAwait(String nome) async {
  try {
    final conteudo = await baixarArquivo(nome);
    print('  await: $conteudo');
  } on FalhaDeDownload catch (erro) {
    print('  catch: $erro');
  } finally {
    print('  finally: conexão fechada');
  }
}

Future<void> secaoThenCatchError() async {
  print('=== then/catchError x try/await ===');

  print('com then:');
  await baixarComThen('foto.png');
  await baixarComThen('video.mp4');
  // com then:
  //   then: foto.png (2400 KB)
  //   whenComplete: conexão fechada
  //   catchError: FalhaDeDownload(404): video.mp4
  //   whenComplete: conexão fechada

  print('com await:');
  await baixarComAwait('foto.png');
  await baixarComAwait('video.mp4');
  // com await:
  //   await: foto.png (2400 KB)
  //   finally: conexão fechada
  //   catch: FalhaDeDownload(404): video.mp4
  //   finally: conexão fechada
  print('');
}

// ---------------------------------------------------------------------------
// 3. Ordem de execução no event loop (parte principal)
// ---------------------------------------------------------------------------

/// Uma função async executa SINCRONAMENTE até o primeiro await. Só a parte
/// depois do await é que fica para "mais tarde".
Future<void> processarFila() async {
  print('2. síncrono: processarFila() roda até o primeiro await');
  await Future.delayed(const Duration(milliseconds: 5));
  print('9. evento: processarFila() retomada (timer de 5 ms)');
}

Future<void> secaoEventLoop() async {
  print('=== ordem no event loop ===');

  // Os números nos textos indicam a ORDEM em que as linhas aparecem, não a
  // ordem em que foram escritas no código.

  print('1. síncrono: início');

  // Future(() {...}) agenda a função como um EVENTO (um timer de 0 ms).
  Future(() {
    print('6. evento: Future(() {})');
    // Uma microtask agendada DENTRO de um evento roda logo após esse
    // evento, ANTES do próximo evento da fila.
    scheduleMicrotask(() => print('7. microtask: agendada dentro do evento 6'));
  });

  // Future.delayed(Duration.zero) também é um EVENTO (timer de 0 ms),
  // enfileirado depois do anterior.
  Future.delayed(Duration.zero, () => print('8. evento: Future.delayed(Duration.zero)'));

  // scheduleMicrotask e Future.microtask vão para a fila de MICROTASKS.
  scheduleMicrotask(() => print('4. microtask: scheduleMicrotask'));
  Future.microtask(() => print('5. microtask: Future.microtask'));

  // Chamada sem await: o corpo até o primeiro await roda agora, na hora.
  processarFila();

  print('3. síncrono: fim');

  // Espera tudo acontecer antes de seguir para a próxima seção.
  await Future.delayed(const Duration(milliseconds: 50));

  // Saída:
  // 1. síncrono: início
  // 2. síncrono: processarFila() roda até o primeiro await
  // 3. síncrono: fim
  // 4. microtask: scheduleMicrotask
  // 5. microtask: Future.microtask
  // 6. evento: Future(() {})
  // 7. microtask: agendada dentro do evento 6
  // 8. evento: Future.delayed(Duration.zero)
  // 9. evento: processarFila() retomada (timer de 5 ms)
  //
  // Por quê:
  //   1-3: todo o código síncrono roda primeiro, sem interrupção. Nada
  //        agendado (microtask ou evento) pode "furar" o código síncrono.
  //   4-5: terminado o síncrono, a fila de microtasks é ESVAZIADA, em ordem
  //        FIFO, antes de qualquer evento, embora os eventos 6 e 8 tenham
  //        sido agendados ANTES delas no código.
  //   6:   só então o primeiro evento da fila é processado.
  //   7:   esse evento agendou uma microtask; antes de pegar o próximo
  //        evento, o loop esvazia de novo a fila de microtasks.
  //   8:   próximo evento (timer de 0 ms, agendado depois do 6).
  //   9:   o timer de 5 ms vence por último.
  print('');
}

// ---------------------------------------------------------------------------
// 4. Código síncrono pesado bloqueia o isolate
// ---------------------------------------------------------------------------

/// Cálculo puramente síncrono e demorado (centenas de milissegundos).
int calculoPesado() {
  var soma = 0;
  for (var i = 0; i < 200000000; i++) {
    soma += i;
  }
  return soma;
}

/// Marcar a função como async NÃO a coloca em outra thread. Como não há
/// nenhum await, o corpo inteiro roda sincronamente no momento da chamada;
/// o async só faz o resultado vir embrulhado num Future.
Future<int> calculoPesadoAsync() async {
  print('  calculoPesadoAsync: início do laço');
  final resultado = calculoPesado();
  print('  calculoPesadoAsync: fim do laço');
  return resultado;
}

Future<void> secaoBloqueio() async {
  print('=== laço síncrono bloqueia o isolate ===');

  // Agenda um timer de 0 ms ANTES do cálculo. Mesmo com 0 ms, ele não pode
  // rodar enquanto o laço ocupa a única thread do isolate: o event loop só
  // pega o próximo evento quando o código síncrono atual termina.
  var calculoTerminou = false;
  final timer = Future.delayed(Duration.zero, () {
    print('timer de 0 ms rodou; o cálculo já tinha terminado? $calculoTerminou');
  });

  final cronometro = Stopwatch()..start();
  final soma = calculoPesado();
  calculoTerminou = true;
  print('soma = $soma (levou ${cronometro.elapsedMilliseconds} ms)');
  await timer;
  // soma = 19999999900000000 (levou N ms)     <- N varia com a máquina
  // timer de 0 ms rodou; o cálculo já tinha terminado? true

  // Mesmo marcada como async, a função bloqueia: o laço inteiro roda ANTES
  // de a chamada devolver o Future.
  final futuro = calculoPesadoAsync();
  print('a chamada a calculoPesadoAsync() acabou de retornar');
  await futuro;
  //   calculoPesadoAsync: início do laço
  //   calculoPesadoAsync: fim do laço
  // a chamada a calculoPesadoAsync() acabou de retornar

  // Para paralelismo de verdade, é preciso OUTRO ISOLATE (outra thread, com
  // memória separada, comunicando-se por mensagens). Isolate.run executa a
  // função em um isolate novo e devolve o resultado como Future. Enquanto
  // isso, o isolate principal continua livre e o timer consegue rodar.
  final outroTimer = Future.delayed(const Duration(milliseconds: 1), () {
    print('timer rodou ENQUANTO o outro isolate calculava');
  });
  final somaParalela = await Isolate.run(calculoPesado);
  await outroTimer;
  print('outro isolate devolveu $somaParalela');
  // timer rodou ENQUANTO o outro isolate calculava
  // outro isolate devolveu 19999999900000000
}
