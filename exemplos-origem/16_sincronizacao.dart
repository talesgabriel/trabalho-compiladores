// 16_sincronizacao.dart
//
// Sincronização em código assíncrono com Dart 3, no cenário de reservas de
// assentos em um cinema.
//
// Executar com:  dart run 16_sincronizacao.dart
//
// DART TEM CONDIÇÃO DE CORRIDA?
//
// Dentro de um isolate há uma única thread, então nunca acontece de duas
// linhas de código rodarem AO MESMO TEMPO sobre a mesma variável (não há
// "data race" de memória, como entre threads em Java ou C++).
//
// Mas há CONDIÇÃO DE CORRIDA LÓGICA. Um isolate usa escalonamento
// COOPERATIVO: uma função async só cede a vez em um await. Se uma operação
// lê um estado, faz um await e depois escreve com base no que leu, outras
// operações podem rodar durante o await e mudar esse estado. Quando a
// primeira volta, ela escreve com base num valor VELHO. É o padrão
// "verificar e depois agir" (check-then-act) quebrado por um ponto de
// suspensão no meio.

import 'dart:async';

Future<void> main() async {
  await secaoCondicaoDeCorrida();
  await secaoComLock();
  await secaoFutureWait();
  await secaoCompleter();
}

// ---------------------------------------------------------------------------
// Modelo
// ---------------------------------------------------------------------------
class Sessao {
  Sessao(this.filme, this.capacidade) : assentosLivres = capacidade;

  final String filme;
  final int capacidade;
  int assentosLivres;
  final List<String> reservas = [];
}

/// Reserva um assento. A "seção crítica" é o trecho entre a LEITURA de
/// assentosLivres e a ESCRITA; o await no meio simula a consulta a um
/// sistema externo (pagamento, banco de dados) e é o ponto onde outras
/// reservas podem se intercalar.
Future<bool> reservar(Sessao sessao, String cliente) async {
  final livres = sessao.assentosLivres; // 1) lê
  print('  $cliente leu $livres assento(s) livre(s)');

  await Future.delayed(const Duration(milliseconds: 100)); // 2) cede a vez

  if (livres > 0) {
    sessao.assentosLivres = livres - 1; // 3) escreve com base na leitura
    sessao.reservas.add(cliente);
    print('  $cliente reservou; livres agora: ${sessao.assentosLivres}');
    return true;
  }
  print('  $cliente: esgotado');
  return false;
}

void relatorio(Sessao sessao) {
  print('reservas: ${sessao.reservas} para ${sessao.capacidade} assentos');
  print('assentos livres segundo o sistema: ${sessao.assentosLivres}');
}

// ---------------------------------------------------------------------------
// 1. Condição de corrida: overbooking
// ---------------------------------------------------------------------------
Future<void> secaoCondicaoDeCorrida() async {
  print('=== condição de corrida ===');

  final sessao = Sessao('Central do Brasil', 2);

  // Três clientes tentam reservar "ao mesmo tempo". Cada chamada roda até o
  // seu primeiro await e cede a vez: as três leituras acontecem ANTES de
  // qualquer escrita, e as três veem 2 assentos livres.
  final resultados = await Future.wait([
    reservar(sessao, 'Ana'),
    reservar(sessao, 'Bruno'),
    reservar(sessao, 'Carla'),
  ]);
  //   Ana leu 2 assento(s) livre(s)
  //   Bruno leu 2 assento(s) livre(s)
  //   Carla leu 2 assento(s) livre(s)
  //   Ana reservou; livres agora: 1
  //   Bruno reservou; livres agora: 1
  //   Carla reservou; livres agora: 1

  print('resultados: $resultados'); // resultados: [true, true, true]
  relatorio(sessao);
  // reservas: [Ana, Bruno, Carla] para 2 assentos
  // assentos livres segundo o sistema: 1
  //
  // Dois problemas de uma vez:
  //   - OVERBOOKING: 3 reservas para 2 assentos;
  //   - ATUALIZAÇÃO PERDIDA (lost update): cada cliente gravou 2 - 1 = 1,
  //     sobrescrevendo a escrita do anterior; o contador diz que ainda
  //     sobra 1 assento.
  print('');
}

// ---------------------------------------------------------------------------
// 2. Correção: serializar com uma fila de Futures (lock feito à mão)
// ---------------------------------------------------------------------------

/// Um "lock" assíncrono simples. Cada chamada a sincronizar entra numa FILA:
/// só começa quando a anterior terminar. A fila é apenas uma corrente de
/// Futures, em que cada operação espera o Future da operação anterior.
///
/// Não há threads nem bloqueio de verdade: quem está esperando a vez fica
/// suspenso num await, e o event loop continua livre para outras tarefas.
class Lock {
  /// Future que completa quando a ÚLTIMA operação da fila terminar.
  Future<void> _fimDaFila = Future.value();

  Future<T> sincronizar<T>(Future<T> Function() acao) async {
    // Estas três linhas rodam SINCRONAMENTE na chamada (antes do primeiro
    // await), então a ordem na fila é a ordem das chamadas.
    final anterior = _fimDaFila;
    final minhaVez = Completer<void>();
    _fimDaFila = minhaVez.future; // a próxima chamada vai esperar por mim

    try {
      await anterior; // espera a operação anterior terminar
      return await acao(); // seção crítica, sozinha
    } finally {
      minhaVez.complete(); // libera o próximo da fila, mesmo se houver erro
    }
  }
}

Future<void> secaoComLock() async {
  print('=== com lock (fila de Futures) ===');

  final sessao = Sessao('Central do Brasil', 2);
  final lock = Lock();

  // A MESMA função reservar, agora envolvida pelo lock. As chamadas são
  // feitas juntas, mas as seções críticas executam uma depois da outra.
  final resultados = await Future.wait([
    lock.sincronizar(() => reservar(sessao, 'Ana')),
    lock.sincronizar(() => reservar(sessao, 'Bruno')),
    lock.sincronizar(() => reservar(sessao, 'Carla')),
  ]);
  //   Ana leu 2 assento(s) livre(s)
  //   Ana reservou; livres agora: 1
  //   Bruno leu 1 assento(s) livre(s)
  //   Bruno reservou; livres agora: 0
  //   Carla leu 0 assento(s) livre(s)
  //   Carla: esgotado

  print('resultados: $resultados'); // resultados: [true, true, false]
  relatorio(sessao);
  // reservas: [Ana, Bruno] para 2 assentos
  // assentos livres segundo o sistema: 0
  //
  // Preço da correção: as reservas agora levam ~300 ms no total em vez de
  // ~100 ms, porque deixaram de se sobrepor. (Outra correção possível seria
  // eliminar o await entre a leitura e a escrita.)
  print('');
}

// ---------------------------------------------------------------------------
// 3. Future.wait: várias consultas em paralelo (e por que NÃO é um mutex)
// ---------------------------------------------------------------------------

/// Consulta a ocupação de uma sala; cada sala demora um tempo diferente.
Future<String> consultarSala(int sala, int latenciaMs, int ocupados) async {
  await Future.delayed(Duration(milliseconds: latenciaMs));
  print('  sala $sala respondeu (após $latenciaMs ms)');
  return 'sala $sala: $ocupados ocupados';
}

Future<void> secaoFutureWait() async {
  print('=== Future.wait ===');

  // As três consultas são iniciadas juntas e ficam pendentes ao mesmo tempo.
  // O tempo total é o da MAIS LENTA (~300 ms), não a soma (~600 ms).
  final ocupacao = await Future.wait([
    consultarSala(1, 300, 80),
    consultarSala(2, 100, 45),
    consultarSala(3, 200, 120),
  ]);
  //   sala 2 respondeu (após 100 ms)
  //   sala 3 respondeu (após 200 ms)
  //   sala 1 respondeu (após 300 ms)

  // As respostas chegam em ordem de CONCLUSÃO, mas a lista de resultados
  // segue a ordem em que os Futures foram PASSADOS.
  print(ocupacao); // [sala 1: 80 ocupados, sala 2: 45 ocupados, sala 3: 120 ocupados]

  // Future.wait NÃO é um mutex: ele não impede que as operações se
  // intercalem; apenas espera TODAS terminarem. Foi justamente com
  // Future.wait que provocamos o overbooking da seção 1. Exclusão mútua
  // exige algo como o Lock da seção 2.
  //
  // Se algum Future falhar, o Future.wait falha com o primeiro erro.
  print('');
}

// ---------------------------------------------------------------------------
// 4. Completer<T>: de callback para Future
// ---------------------------------------------------------------------------

class FalhaPagamento implements Exception {
  const FalhaPagamento(this.motivo);
  final String motivo;

  @override
  String toString() => 'FalhaPagamento: $motivo';
}

/// API LEGADA baseada em callback: em vez de devolver um Future, ela chama
/// aoTerminar(codigo, erro) quando o processamento acaba.
void processarPagamentoLegado(
  String cliente,
  double valor,
  void Function(String? codigo, String? erro) aoTerminar,
) {
  Timer(const Duration(milliseconds: 150), () {
    if (valor > 50) {
      aoTerminar(null, 'limite do cartão excedido');
    } else {
      aoTerminar('PAG-${cliente.toUpperCase()}', null);
    }
  });
}

/// Adaptador: um Completer cria um Future "manual" e oferece dois botões:
///   complete(valor)      -> o Future completa com sucesso;
///   completeError(erro)  -> o Future completa com erro.
/// Quem chama pagar recebe completer.future e pode usar await normalmente.
Future<String> pagar(String cliente, double valor) {
  final completer = Completer<String>();
  processarPagamentoLegado(cliente, valor, (codigo, erro) {
    if (erro != null) {
      completer.completeError(FalhaPagamento(erro));
    } else {
      completer.complete(codigo!);
    }
  });
  return completer.future; // devolvido AGORA, completado mais tarde
}

Future<void> secaoCompleter() async {
  print('=== Completer<T> ===');

  final codigo = await pagar('Ana', 32.0);
  print('pagamento aprovado: $codigo'); // pagamento aprovado: PAG-ANA

  try {
    await pagar('Bruno', 80.0);
  } on FalhaPagamento catch (e) {
    print('pagamento recusado: $e');
    // pagamento recusado: FalhaPagamento: limite do cartão excedido
  }

  // Um Completer só pode ser completado UMA vez.
  final completer = Completer<String>();
  completer.complete('primeira');
  print(completer.isCompleted); // true
  try {
    completer.complete('segunda');
  } on StateError catch (e) {
    print('StateError: ${e.message}'); // StateError: Future already completed
  }
  print(await completer.future); // primeira
}
