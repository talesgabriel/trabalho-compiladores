// 15_isolates.dart
//
// Paralelismo com isolates em Dart 3 (plataforma nativa: dart run, AOT,
// Flutter mobile/desktop), contando números primos.
//
// Executar com:  dart run 15_isolates.dart
//
// O QUE É UM ISOLATE
//
// Um isolate é uma unidade de execução com:
//   - a sua própria thread de execução e o seu próprio event loop;
//   - a sua própria MEMÓRIA (heap) e o seu próprio coletor de lixo.
//
// Isolates NÃO COMPARTILHAM MEMÓRIA: um isolate não consegue ler nem alterar
// variáveis de outro. Até as variáveis globais (top-level e static) existem
// numa cópia separada em cada isolate. A única forma de comunicação é a
// troca de MENSAGENS por portas (SendPort -> ReceivePort), e as mensagens são
// COPIADAS: quem recebe ganha uma cópia, não uma referência ao objeto
// original. (Objetos imutáveis, como Strings, podem ser compartilhados
// internamente pela VM sem cópia, mas isso é invisível ao programa.)
//
// Como não há memória compartilhada, não há condições de corrida sobre
// variáveis nem necessidade de locks/mutex, ao contrário das threads de
// Java ou C++.
//
// PLATAFORMA: dart:isolate só existe nas plataformas nativas. Na web (Dart
// compilado para JavaScript ou WebAssembly) a biblioteca não está
// disponível; lá o paralelismo é feito com Web Workers.

import 'dart:async';
import 'dart:isolate';

Future<void> main() async {
  await secaoIsolateRun();
  await secaoWorkerComPortas();
}

const limite = 2000000;

// ---------------------------------------------------------------------------
// Funções de cálculo (CPU pura, sem I/O)
// ---------------------------------------------------------------------------

/// Teste de primalidade por divisão por ímpares até a raiz quadrada.
/// Propositalmente simples, para que o cálculo leve um tempo perceptível.
bool ehPrimo(int n) {
  if (n < 2) return false;
  if (n % 2 == 0) return n == 2;
  for (var d = 3; d * d <= n; d += 2) {
    if (n % d == 0) return false;
  }
  return true;
}

/// Quantidade de primos no intervalo [inicio, fim].
int contarPrimosEntre(int inicio, int fim) {
  var quantidade = 0;
  for (var n = inicio; n <= fim; n++) {
    if (ehPrimo(n)) quantidade++;
  }
  return quantidade;
}

// ---------------------------------------------------------------------------
// 1. Isolate.run: uma tarefa pontual em outro isolate
// ---------------------------------------------------------------------------

/// Executa [calculo] medindo o tempo e contando quantas vezes um timer
/// periódico do isolate PRINCIPAL conseguiu rodar enquanto isso.
Future<void> medir(String descricao, FutureOr<int> Function() calculo) async {
  print(descricao);

  var ticks = 0;
  final timer = Timer.periodic(const Duration(milliseconds: 20), (_) => ticks++);
  final cronometro = Stopwatch()..start();

  final primos = await calculo();

  cronometro.stop();
  timer.cancel();
  print('  primos até $limite: $primos (${cronometro.elapsedMilliseconds} ms)');
  print('  o isolate principal ficou livre durante o cálculo? ${ticks > 0}');
}

Future<void> secaoIsolateRun() async {
  print('=== Isolate.run ===');

  // a) No PRÓPRIO isolate principal: o laço ocupa a única thread dele. O
  //    timer periódico não consegue disparar nenhuma vez até o fim.
  await medir(
    'a) no isolate principal:',
    () => contarPrimosEntre(1, limite),
  );
  // a) no isolate principal:
  //   primos até 2000000: 148933 (N ms)           <- N varia com a máquina
  //   o isolate principal ficou livre durante o cálculo? false

  // b) Com Isolate.run: a função roda num isolate NOVO (outra thread). O
  //    principal só espera o Future, e o event loop dele continua girando:
  //    o timer dispara normalmente durante o cálculo.
  //
  //    Isolate.run cria o isolate, executa a função, devolve o resultado e
  //    encerra o isolate. O resultado volta por Isolate.exit, que TRANSFERE
  //    o objeto ao isolate principal em vez de copiá-lo.
  await medir(
    'b) com Isolate.run:',
    () => Isolate.run(() => contarPrimosEntre(1, limite)),
  );
  // b) com Isolate.run:
  //   primos até 2000000: 148933 (N ms)
  //   o isolate principal ficou livre durante o cálculo? true

  // c) Paralelismo de verdade: dividir o intervalo em 4 faixas e calcular
  //    cada uma num isolate diferente, AO MESMO TEMPO. Em uma máquina com
  //    vários núcleos, o tempo total cai em relação a (b).
  await medir('c) 4 isolates em paralelo:', () async {
    const faixas = [
      (1, 500000),
      (500001, 1000000),
      (1000001, 1500000),
      (1500001, 2000000),
    ];
    final parciais = await Future.wait([
      for (final (inicio, fim) in faixas)
        Isolate.run(() => contarPrimosEntre(inicio, fim)),
    ]);
    return parciais.fold<int>(0, (soma, parcial) => soma + parcial);
  });
  // c) 4 isolates em paralelo:
  //   primos até 2000000: 148933 (N ms)           <- em geral menor que (b)
  //   o isolate principal ficou livre durante o cálculo? true
  print('');
}

// ---------------------------------------------------------------------------
// 2. Isolate.spawn + SendPort/ReceivePort: worker de longa duração
// ---------------------------------------------------------------------------
//
// Isolate.run serve para UMA tarefa. Para um worker que fica vivo recebendo
// várias tarefas, usamos Isolate.spawn e montamos o canal de comunicação:
//
//   main                                       worker
//   ----                                       ------
//   cria ReceivePort (portaDoMain)
//   spawn(worker, portaDoMain.sendPort) ---->  recebe o SendPort do main
//                                              cria ReceivePort (portaDoWorker)
//   recebe o SendPort do worker  <-----------  envia portaDoWorker.sendPort
//   envia tarefas  ------------------------->  processa cada tarefa
//   recebe resultados  <---------------------  envia resultados
//   envia null (encerrar)  ----------------->  fecha a porta e termina
//
// Protocolo de mensagens (records):
//   ('contar', id, inicio, fim)  ->  ('contagem', id, quantidade)
//   ('modificar', lista)         ->  ('modificada', lista)
//   'status'                     ->  ('status', tarefasFeitas)
//   null                         ->  (encerra o worker)

/// Variável GLOBAL. Cada isolate tem a sua própria cópia, inicializada do
/// zero: o worker incrementa a dele, e a do main continua 0.
var tarefasFeitas = 0;

/// Ponto de entrada do worker. Roda dentro do NOVO isolate. Precisa ser uma
/// função de topo ou estática (ou uma closure que capture apenas valores
/// enviáveis).
void workerDePrimos(SendPort portaDoMain) {
  final portaDoWorker = ReceivePort();

  // Primeira mensagem: o "endereço" para o main falar com o worker.
  portaDoMain.send(portaDoWorker.sendPort);

  // O worker fica vivo enquanto a sua ReceivePort estiver aberta.
  portaDoWorker.listen((mensagem) {
    switch (mensagem) {
      case ('contar', int id, int inicio, int fim):
        tarefasFeitas++;
        portaDoMain.send(('contagem', id, contarPrimosEntre(inicio, fim)));
      case ('modificar', List<int> lista):
        // lista é uma CÓPIA da lista do main: alterá-la não afeta o original.
        lista.add(7);
        portaDoMain.send(('modificada', lista));
      case 'status':
        portaDoMain.send(('status', tarefasFeitas));
      case null:
        print('  [worker] recebi null, encerrando');
        portaDoWorker.close(); // sem portas abertas, o isolate termina
    }
  });
}

Future<void> secaoWorkerComPortas() async {
  print('=== Isolate.spawn + portas ===');

  final portaDoMain = ReceivePort();
  final portaDeSaida = ReceivePort(); // avisa quando o worker terminar
  await Isolate.spawn(
    workerDePrimos,
    portaDoMain.sendPort,
    onExit: portaDeSaida.sendPort,
  );

  // StreamIterator permite ler as mensagens uma de cada vez, com await.
  final mensagens = StreamIterator(portaDoMain);
  Future<Object?> proximaMensagem() async {
    await mensagens.moveNext();
    return mensagens.current;
  }

  final portaDoWorker = await proximaMensagem() as SendPort;
  print('canal estabelecido com o worker'); // canal estabelecido com o worker

  // Envia várias tarefas. O worker as processa uma por vez, em ordem (cada
  // isolate também tem um único event loop), então as respostas chegam na
  // mesma ordem.
  const tarefas = [
    (1, 1, 100),
    (2, 1, 10000),
    (3, 1, 1000000),
    (4, 1000001, 2000000),
  ];
  for (final (id, inicio, fim) in tarefas) {
    portaDoWorker.send(('contar', id, inicio, fim));
  }
  for (final (_, inicio, fim) in tarefas) {
    if (await proximaMensagem() case ('contagem', int id, int quantidade)) {
      print('tarefa $id: $quantidade primos entre $inicio e $fim');
    }
  }
  // tarefa 1: 25 primos entre 1 e 100
  // tarefa 2: 1229 primos entre 1 e 10000
  // tarefa 3: 78498 primos entre 1 e 1000000
  // tarefa 4: 70435 primos entre 1000001 e 2000000

  // Mensagens são COPIADAS: o worker adiciona 7 à lista que recebeu, mas a
  // lista do main não muda. O que volta é outra cópia.
  final primosPequenos = [2, 3, 5];
  portaDoWorker.send(('modificar', primosPequenos));
  if (await proximaMensagem() case ('modificada', List<int> devolvida)) {
    print('lista do main:      $primosPequenos'); // lista do main:      [2, 3, 5]
    print('lista devolvida:    $devolvida'); // lista devolvida:    [2, 3, 5, 7]
    print('mesmo objeto? ${identical(primosPequenos, devolvida)}'); // mesmo objeto? false
  }

  // Variáveis globais NÃO são compartilhadas: cada isolate tem a sua.
  portaDoWorker.send('status');
  if (await proximaMensagem() case ('status', int noWorker)) {
    print('tarefasFeitas no worker: $noWorker'); // tarefasFeitas no worker: 4
    print('tarefasFeitas no main:   $tarefasFeitas'); // tarefasFeitas no main:   0
  }

  // Encerramento: pede ao worker que feche a porta e espera o aviso de saída.
  portaDoWorker.send(null);
  await portaDeSaida.first;
  print('worker encerrado');
  //   [worker] recebi null, encerrando
  // worker encerrado

  // Fecha a porta do main; portas abertas manteriam o programa rodando.
  await mensagens.cancel();
}
