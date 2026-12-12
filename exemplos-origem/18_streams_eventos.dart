// 18_streams_eventos.dart
//
// Streams e programação orientada a eventos em Dart 3, simulando os eventos
// de um sistema de monitoramento de servidores.
//
// Executar com:  dart run 18_streams_eventos.dart
//
// FUTURE x STREAM
//
//   Future<T> -> UM valor (ou um erro) que chega no futuro.
//   Stream<T> -> uma SEQUÊNCIA de eventos assíncronos ao longo do tempo:
//                zero ou mais dados, possivelmente erros, e um evento final
//                de "fim" (done).
//
// Quem produz eventos usa um StreamController (add, addError, close).
// Quem consome registra callbacks com listen e recebe uma StreamSubscription,
// com a qual pode pausar, retomar ou cancelar o recebimento.
//
// EVENTOS DE INTERFACE
//
// Cliques, teclas, toques e redimensionamentos de janela vêm de APIs de
// interface (dart:html / package:web no navegador, Flutter no celular), mas
// seguem exatamente este modelo: botao.onClick é um Stream<MouseEvent>,
// document.onKeyDown é um Stream<KeyboardEvent>, e o programa reage a eles
// com listen. O sistema operacional entrega os eventos ao event loop, que os
// repassa aos ouvintes registrados.

import 'dart:async';

Future<void> main() async {
  await secaoListen();
  await secaoPauseResumeCancel();
  await secaoSingleVsBroadcast();
  await secaoTransformacoes();
  await secaoPeriodic();
}

/// Por padrão, um StreamController entrega os eventos de forma ASSÍNCRONA
/// (em microtasks), e não no momento do add. Esperar um timer de 0 ms
/// garante que todas as entregas pendentes já aconteceram.
Future<void> entregarPendentes() => Future.delayed(Duration.zero);

class FalhaDeSensor implements Exception {
  const FalhaDeSensor(this.descricao);
  final String descricao;

  @override
  String toString() => 'FalhaDeSensor: $descricao';
}

// ---------------------------------------------------------------------------
// 1. StreamController + listen(onData, onError, onDone)
// ---------------------------------------------------------------------------
Future<void> secaoListen() async {
  print('=== listen: onData, onError, onDone ===');

  final controller = StreamController<String>();

  // Registra três callbacks, um para cada tipo de evento:
  //   onData  -> cada dado emitido com add;
  //   onError -> cada erro emitido com addError;
  //   onDone  -> o fim do stream, emitido com close.
  controller.stream.listen(
    (evento) => print('  onData: $evento'),
    onError: (Object erro) => print('  onError: $erro'),
    onDone: () => print('  onDone: stream encerrado'),
  );

  controller.add('CPU 45%');
  controller.add('memória 3.2 GB');
  controller.addError(const FalhaDeSensor('disco 2 sem resposta'));
  controller.add('CPU 47%'); // o erro não encerra o stream
  controller.close(); // depois disso, add lançaria StateError

  // Esta linha aparece ANTES das entregas: add apenas enfileira o evento.
  print('eventos emitidos; nenhum entregue ainda');
  await entregarPendentes();
  // eventos emitidos; nenhum entregue ainda
  //   onData: CPU 45%
  //   onData: memória 3.2 GB
  //   onError: FalhaDeSensor: disco 2 sem resposta
  //   onData: CPU 47%
  //   onDone: stream encerrado
  //
  // (Com listen(..., cancelOnError: true), a assinatura seria cancelada no
  // primeiro erro e "CPU 47%" não chegaria.)
  print('');
}

// ---------------------------------------------------------------------------
// 2. StreamSubscription: pause, resume e cancel
// ---------------------------------------------------------------------------
Future<void> secaoPauseResumeCancel() async {
  print('=== pause, resume, cancel ===');

  final controller = StreamController<String>();

  // listen devolve a ASSINATURA: o "contrato" entre ouvinte e stream.
  final assinatura = controller.stream.listen((e) => print('  recebido: $e'));

  controller.add('alerta 1');
  await entregarPendentes();
  //   recebido: alerta 1

  // pause: os eventos continuam sendo emitidos, mas ficam num BUFFER em vez
  // de serem entregues.
  assinatura.pause();
  print('  [pausado]');
  controller.add('alerta 2');
  controller.add('alerta 3');
  await entregarPendentes(); // nada é entregue enquanto pausado
  print('  [retomando]');

  // resume: o buffer é entregue, na ordem original.
  assinatura.resume();
  await entregarPendentes();
  //   [pausado]
  //   [retomando]
  //   recebido: alerta 2
  //   recebido: alerta 3

  // cancel: encerra a assinatura de vez. Eventos posteriores não chegam.
  await assinatura.cancel();
  print('  [cancelado]');
  controller.add('alerta 4');
  await entregarPendentes();
  print('  ainda há ouvinte? ${controller.hasListener}');
  //   [cancelado]
  //   ainda há ouvinte? false        ("alerta 4" nunca é entregue)

  controller.close();
  print('');
}

// ---------------------------------------------------------------------------
// 3. Single-subscription x broadcast
// ---------------------------------------------------------------------------
Future<void> secaoSingleVsBroadcast() async {
  print('=== single-subscription x broadcast ===');

  // SINGLE-SUBSCRIPTION (o padrão): aceita UM ouvinte só. Eventos emitidos
  // antes do listen ficam guardados até alguém ouvir. Bom para sequências
  // que precisam chegar completas e em ordem (leitura de arquivo, resposta
  // HTTP).
  final unico = StreamController<String>();
  unico.add('evento emitido antes do listen'); // fica no buffer
  unico.stream.listen((e) => print('  ouvinte A: $e'));
  await entregarPendentes();
  //   ouvinte A: evento emitido antes do listen

  try {
    unico.stream.listen((e) => print('  ouvinte B: $e'));
  } on StateError catch (e) {
    print('  segundo ouvinte -> StateError: ${e.message}');
  }
  //   segundo ouvinte -> StateError: Stream has already been listened to.
  unico.close();

  // BROADCAST: aceita VÁRIOS ouvintes; cada evento vai para todos os que
  // estiverem ouvindo NAQUELE momento. Não há buffer: evento sem ouvinte é
  // descartado, e quem chega depois não recebe o que já passou. Bom para
  // notificações (cliques, mudanças de estado).
  final difusao = StreamController<String>.broadcast();
  difusao.add('ninguém ouvindo'); // descartado

  difusao.stream.listen((e) => print('  painel: $e'));
  difusao.stream.listen((e) => print('  log: $e'));
  difusao.add('servidor web reiniciado');
  await entregarPendentes();
  //   painel: servidor web reiniciado
  //   log: servidor web reiniciado

  // Um terceiro ouvinte, que chega atrasado: recebe só os próximos eventos.
  difusao.stream.listen((e) => print('  auditoria: $e'));
  difusao.add('backup concluído');
  await entregarPendentes();
  //   painel: backup concluído
  //   log: backup concluído
  //   auditoria: backup concluído

  difusao.close();
  print('');
}

// ---------------------------------------------------------------------------
// 4. Transformações: where e map
// ---------------------------------------------------------------------------
Future<void> secaoTransformacoes() async {
  print('=== where e map ===');

  // Leituras brutas no formato "métrica:valor".
  final bruto = Stream.fromIterable([
    'cpu:45',
    'mem:70',
    'cpu:92',
    'cpu:67',
    'mem:95',
    'cpu:98',
  ]);

  // Cada operação devolve um NOVO Stream, que transforma os eventos do
  // anterior à medida que eles passam (nada é calculado antecipadamente).
  final alertasDeCpu = bruto
      .map((linha) => linha.split(':'))
      .where((partes) => partes[0] == 'cpu')
      .map((partes) => int.parse(partes[1]))
      .where((uso) => uso > 90)
      .map((uso) => 'ALERTA: CPU em $uso%');

  // await for também consome Streams (equivale a um listen que espera o
  // onDone para continuar).
  await for (final alerta in alertasDeCpu) {
    print(alerta);
  }
  // ALERTA: CPU em 92%
  // ALERTA: CPU em 98%
  print('');
}

// ---------------------------------------------------------------------------
// 5. Stream.periodic: eventos de temporizador
// ---------------------------------------------------------------------------
Future<void> secaoPeriodic() async {
  print('=== Stream.periodic ===');

  // Emite um evento a cada 200 ms; o callback recebe o número do tick
  // (0, 1, 2, ...). O stream é infinito: take(3) pega três eventos e cancela
  // a assinatura, o que também desliga o timer interno.
  final batimentos = Stream.periodic(
    const Duration(milliseconds: 200),
    (tick) => 'heartbeat #${tick + 1} do servidor',
  ).take(3);

  await for (final batimento in batimentos) {
    print(batimento);
  }
  // heartbeat #1 do servidor      (~200 ms)
  // heartbeat #2 do servidor      (~400 ms)
  // heartbeat #3 do servidor      (~600 ms)
  print('monitoramento encerrado'); // monitoramento encerrado
}
