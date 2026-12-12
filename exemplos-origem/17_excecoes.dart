// 17_excecoes.dart
//
// Tratamento de exceções em Dart 3, validando um formulário de matrícula.
//
// Executar com:  dart run 17_excecoes.dart
//
// EXCEPTION x ERROR
//
// Dart separa duas famílias de objetos lançáveis:
//
//   Exception -> falha ESPERADA e RECUPERÁVEL, causada por algo externo ao
//                programa: entrada inválida do usuário, arquivo inexistente,
//                rede fora do ar. Faz parte do funcionamento normal e DEVE
//                ser tratada (FormatException, TimeoutException, IOException,
//                e as nossas, como NotaInvalida).
//
//   Error     -> DEFEITO DE PROGRAMAÇÃO: índice fora da lista, argumento
//                inválido, null onde não podia, estado impossível. Não se
//                "trata" um Error: corrige-se o código. (RangeError,
//                ArgumentError, StateError, TypeError...)
//
// SEM EXCEÇÕES VERIFICADAS
//
// Em Java, um método precisa declarar "throws IOException" e quem o chama é
// obrigado a tratar ou repassar. Dart NÃO tem exceções verificadas: não
// existe cláusula throws, e o compilador não obriga ninguém a usar try. As
// exceções que uma função pode lançar são documentadas em comentários
// (/// Lança [NotaInvalida] se ...).
//
// Qualquer objeto não nulo pode ser lançado com throw, mas por convenção
// lançam-se apenas subtipos de Exception ou Error.

import 'dart:async';

Future<void> main() async {
  secaoTiposEspecificos();
  secaoPilha();
  secaoRethrow();
  secaoFinally();
  secaoPropagacao();
  await secaoAssincrona();
}

// ---------------------------------------------------------------------------
// Exceção personalizada
// ---------------------------------------------------------------------------

/// Nota fora do intervalo permitido. "implements Exception" a identifica
/// como falha recuperável (Exception é uma interface sem membros).
class NotaInvalida implements Exception {
  const NotaInvalida(this.nota, [this.mensagem = 'a nota deve estar entre 0 e 10']);

  final double nota;
  final String mensagem;

  @override
  String toString() => 'NotaInvalida: $mensagem (recebido: $nota)';
}

/// Lança [NotaInvalida] se [nota] estiver fora de 0..10.
/// (Note que a assinatura não declara isso: não existe "throws" em Dart.)
void validarNota(double nota) {
  if (nota < 0 || nota > 10) {
    throw NotaInvalida(nota);
  }
}

/// Primeira linha de um stack trace (o quadro onde a exceção foi lançada).
String primeiraLinha(StackTrace s) => s.toString().split('\n').first;

// ---------------------------------------------------------------------------
// 1. try / on / catch com tipos específicos
// ---------------------------------------------------------------------------

/// Cada cláusula "on Tipo" trata só aquele tipo (e subtipos). As cláusulas
/// são testadas em ordem; a primeira compatível vence. "catch (e)" dá nome
/// ao objeto lançado; "on X" sem catch trata sem precisar dele.
void processarCampo(String campo, String valor) {
  try {
    final nota = double.parse(valor);
    validarNota(nota);
    print('$campo ok: $nota');
  } on NotaInvalida catch (e) {
    print('$campo -> $e');
  } on FormatException {
    print('$campo -> não numérico: "$valor"');
  }
}

void secaoTiposEspecificos() {
  print('=== try / on / catch ===');

  // FormatException: int.parse com texto que não é número.
  for (final entrada in ['19', 'dezenove']) {
    try {
      final idade = int.parse(entrada);
      print('idade: $idade');
    } on FormatException catch (e) {
      print('FormatException: "${e.source}" não é um número inteiro');
    }
  }
  // idade: 19
  // FormatException: "dezenove" não é um número inteiro

  // Várias cláusulas on no mesmo try, incluindo a exceção personalizada.
  processarCampo('nota1', '8.5'); // nota1 ok: 8.5
  processarCampo('nota2', '11'); // nota2 -> NotaInvalida: a nota deve estar entre 0 e 10 (recebido: 11.0)
  processarCampo('nota3', 'dez'); // nota3 -> não numérico: "dez"

  // RangeError: acesso fora dos limites da lista. É um Error (defeito):
  // capturamos aqui só para demonstrar; no código real, o certo é verificar
  // o índice antes (ou corrigir a lógica que gerou o índice errado).
  const disciplinas = ['Cálculo', 'Física', 'Algoritmos'];
  final escolha = 5;
  try {
    print(disciplinas[escolha]);
  } on RangeError catch (e) {
    print('RangeError: índice ${e.invalidValue} fora dos limites '
        '(válidos: ${e.start}..${e.end})');
  }
  // RangeError: índice 5 fora dos limites (válidos: 0..2)

  // catch sem on captura QUALQUER objeto lançado, até uma String.
  try {
    throw 'campo "nome" é obrigatório';
  } catch (e) {
    print('capturado um ${e.runtimeType}: $e');
  }
  // capturado um String: campo "nome" é obrigatório
  print('');
}

// ---------------------------------------------------------------------------
// 2. Capturando a pilha: catch (e, s)
// ---------------------------------------------------------------------------
void secaoPilha() {
  print('=== catch (e, s) ===');

  // O segundo parâmetro do catch é o StackTrace: a sequência de chamadas
  // ativas no momento do throw, do quadro mais recente para o mais antigo.
  try {
    validarNota(-2);
  } catch (e, s) {
    print('capturado: $e');
    print('lançada em: ${primeiraLinha(s)}');
  }
  // capturado: NotaInvalida: a nota deve estar entre 0 e 10 (recebido: -2.0)
  // lançada em: #0      validarNota (file:///.../17_excecoes.dart:LINHA:COLUNA)
  //             (o caminho e a posição variam)
  print('');
}

// ---------------------------------------------------------------------------
// 3. rethrow preserva o stack trace original
// ---------------------------------------------------------------------------

/// Registra a falha e repassa a MESMA exceção com rethrow. O stack trace
/// continua apontando para onde ela nasceu (validarNota).
void registrarComRethrow(double nota) {
  try {
    validarNota(nota);
  } catch (e) {
    print('  [log] falha registrada: $e');
    rethrow;
  }
}

/// Versão INCORRETA: "throw e" lança o objeto de novo como se fosse uma
/// exceção nova, e o stack trace passa a começar AQUI, perdendo a origem.
void registrarComThrow(double nota) {
  try {
    validarNota(nota);
  } on NotaInvalida catch (e) {
    print('  [log] falha registrada: $e');
    throw e;
  }
}

void secaoRethrow() {
  print('=== rethrow ===');

  try {
    registrarComRethrow(12);
  } catch (e, s) {
    print('rethrow: a pilha começa em validarNota? '
        '${primeiraLinha(s).contains('validarNota')}');
  }
  //   [log] falha registrada: NotaInvalida: a nota deve estar entre 0 e 10 (recebido: 12.0)
  // rethrow: a pilha começa em validarNota? true

  try {
    registrarComThrow(12);
  } catch (e, s) {
    print('throw e: a pilha começa em validarNota? '
        '${primeiraLinha(s).contains('validarNota')}');
  }
  //   [log] falha registrada: NotaInvalida: a nota deve estar entre 0 e 10 (recebido: 12.0)
  // throw e: a pilha começa em validarNota? false
  //
  // Para relançar com uma pilha guardada (por exemplo, após trocar o tipo da
  // exceção), existe Error.throwWithStackTrace(novoErro, pilhaOriginal).
  print('');
}

// ---------------------------------------------------------------------------
// 4. finally: executa na saída normal E na excepcional
// ---------------------------------------------------------------------------

/// O bloco finally SEMPRE executa ao sair do try: depois de um return,
/// depois de uma exceção (antes de ela continuar subindo) ou no fim normal.
/// Lugar certo para liberar recursos (fechar arquivo, conexão, etc.).
int lerIdade(String texto) {
  print('  abrindo leitura de "$texto"');
  try {
    return int.parse(texto);
  } finally {
    print('  finally: leitura de "$texto" encerrada');
  }
}

void secaoFinally() {
  print('=== finally ===');

  // Saída normal (pelo return):
  print(lerIdade('19'));
  //   abrindo leitura de "19"
  //   finally: leitura de "19" encerrada
  // 19

  // Saída excepcional: o finally roda e a exceção continua subindo até o
  // try daqui.
  try {
    print(lerIdade('vinte'));
  } on FormatException {
    print('idade inválida; usando o valor padrão 18');
  }
  //   abrindo leitura de "vinte"
  //   finally: leitura de "vinte" encerrada
  // idade inválida; usando o valor padrão 18
  print('');
}

// ---------------------------------------------------------------------------
// 5. Propagação por várias funções
// ---------------------------------------------------------------------------
//
// Uma exceção sem tratamento local interrompe a função atual e "sobe" para
// quem a chamou, depois para quem chamou esta, e assim por diante
// (desempilhamento, ou stack unwinding), até encontrar um try com cláusula
// compatível. As linhas que viriam depois da chamada, em cada função
// atravessada, não executam. Se nenhum try a tratar, o programa termina com
// "Unhandled exception".

void processarFormulario(Map<String, String> formulario) {
  print('  processarFormulario: início');
  validarAluno(formulario);
  print('  processarFormulario: fim');
}

void validarAluno(Map<String, String> formulario) {
  print('  validarAluno: início');
  final notas = formulario['notas']!.split(';').map(double.parse).toList();
  validarNotas(notas);
  print('  validarAluno: fim');
}

void validarNotas(List<double> notas) {
  for (final nota in notas) {
    print('  validarNotas: conferindo $nota');
    validarNota(nota); // pode lançar NotaInvalida; aqui não há try
  }
}

void secaoPropagacao() {
  print('=== propagação ===');

  const valido = {'nome': 'Joana Lima', 'notas': '8.5;7;9.5'};
  const invalido = {'nome': 'Rui Costa', 'notas': '8.5;7;11'};

  for (final formulario in [valido, invalido]) {
    try {
      processarFormulario(formulario);
      print('matrícula de ${formulario['nome']} aceita');
    } on NotaInvalida catch (e) {
      print('matrícula de ${formulario['nome']} recusada: $e');
    }
  }
  //   processarFormulario: início
  //   validarAluno: início
  //   validarNotas: conferindo 8.5
  //   validarNotas: conferindo 7.0
  //   validarNotas: conferindo 9.5
  //   validarAluno: fim
  //   processarFormulario: fim
  // matrícula de Joana Lima aceita
  //   processarFormulario: início
  //   validarAluno: início
  //   validarNotas: conferindo 8.5
  //   validarNotas: conferindo 7.0
  //   validarNotas: conferindo 11.0
  // matrícula de Rui Costa recusada: NotaInvalida: a nota deve estar entre 0 e 10 (recebido: 11.0)
  //
  // No segundo formulário, "validarAluno: fim" e "processarFormulario: fim"
  // não aparecem: a exceção atravessou as três funções sem que o resto delas
  // executasse.
  print('');
}

// ---------------------------------------------------------------------------
// 6. Erros assíncronos com try/await
// ---------------------------------------------------------------------------

/// Envia a matrícula ao servidor. Lança [TimeoutException] se o servidor
/// estiver fora do ar. Por ser async, o throw não escapa da chamada: ele
/// completa o Future devolvido com ERRO.
Future<String> enviarMatricula(String nome, {required bool servidorOnline}) async {
  await Future.delayed(const Duration(milliseconds: 100));
  if (!servidorOnline) {
    throw TimeoutException('servidor de matrículas não respondeu');
  }
  return 'MAT-2026-0042';
}

Future<void> secaoAssincrona() async {
  print('=== erros assíncronos ===');

  // Com await, um Future com erro se comporta como um throw naquele ponto,
  // e o try/catch/finally funciona exatamente como no código síncrono.
  for (final online in [true, false]) {
    try {
      final protocolo = await enviarMatricula('Joana Lima', servidorOnline: online);
      print('protocolo: $protocolo');
    } on TimeoutException catch (e) {
      print('falha assíncrona: ${e.message}');
    } finally {
      print('  finally: tentativa de envio encerrada');
    }
  }
  // protocolo: MAT-2026-0042
  //   finally: tentativa de envio encerrada
  // falha assíncrona: servidor de matrículas não respondeu
  //   finally: tentativa de envio encerrada

  // Sem await, a chamada em si NÃO lança nada: o erro fica guardado no
  // Future e só aparece quando alguém o espera. Um try em volta apenas da
  // chamada (sem await) não capturaria esse erro.
  final pendente = enviarMatricula('Rui Costa', servidorOnline: false);
  print('chamada feita; nenhuma exceção até aqui');
  try {
    await pendente;
  } on TimeoutException {
    print('o erro apareceu só no await');
  }
  // chamada feita; nenhuma exceção até aqui
  // o erro apareceu só no await
}
