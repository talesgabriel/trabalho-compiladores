// 10_parametros.dart
//
// Parâmetros e passagem de argumentos em Dart 3, usando uma API fictícia de
// agendamento de consultas médicas.
//
// Executar com:  dart run 10_parametros.dart
//
// Tipos de parâmetro em Dart:
//   - posicionais obrigatórios:  f(a, b)
//   - posicionais opcionais:     f(a, [b = 1, c])
//   - nomeados:                  f(a, {required b, c = 1, d})
// Uma mesma função pode ter posicionais opcionais OU nomeados, nunca os dois.

void main() {
  secaoPosicionaisObrigatorios();
  secaoPosicionaisOpcionais();
  secaoNomeados();
  secaoPassagemPorValorDaReferencia();
  secaoSemRefOut();
  secaoNomeadoNaoEPorNome();
}

// ---------------------------------------------------------------------------
// 1. Posicionais obrigatórios
// ---------------------------------------------------------------------------

/// Os argumentos são associados aos parâmetros pela POSIÇÃO: o 1º argumento
/// vai para paciente, o 2º para medico.
String confirmar(String paciente, String medico) =>
    'Consulta de $paciente com Dr(a). $medico';

void secaoPosicionaisObrigatorios() {
  print('=== posicionais obrigatórios ===');

  print(confirmar('Lucas', 'Helena'));
  // Consulta de Lucas com Dr(a). Helena

  // Como os dois são String, inverter a ordem compila, mas troca o sentido.
  // Esse é o principal risco dos parâmetros posicionais.
  print(confirmar('Helena', 'Lucas'));
  // Consulta de Helena com Dr(a). Lucas

  // confirmar('Lucas');
  //   ERRO: 2 positional arguments expected by 'confirmar', but 1 found.
  print('');
}

// ---------------------------------------------------------------------------
// 2. Posicionais opcionais [ ] com valor padrão
// ---------------------------------------------------------------------------

const horarioPadrao = '08:00';

/// Os parâmetros entre [ ] podem ser omitidos, mas só a partir do FIM: para
/// informar duracao é preciso informar horario antes.
///
/// O valor padrão precisa ser uma CONSTANTE de compilação (literal, const,
/// ou expressão constante), porque ele é fixado na declaração da função, e
/// não recalculado a cada chamada:
///   [String horario = horarioPadrao]       // ok: é const
///   [DateTime quando = DateTime.now()]     // ERRO: The default value of an
///                                          // optional parameter must be
///                                          // constant.
///
/// Sem valor padrão, o parâmetro precisa ser anulável (String? sala) e vale
/// null quando omitido.
String agendarConsulta(
  String paciente,
  String data, [
  String horario = horarioPadrao,
  int duracaoMin = 30,
  String? sala,
]) {
  final local = sala == null ? '' : ' | sala $sala';
  return '$paciente | $data às $horario | $duracaoMin min$local';
}

void secaoPosicionaisOpcionais() {
  print('=== posicionais opcionais [ ] ===');

  print(agendarConsulta('Lucas', '03/11'));
  // Lucas | 03/11 às 08:00 | 30 min
  print(agendarConsulta('Marta', '03/11', '14:30'));
  // Marta | 03/11 às 14:30 | 30 min
  print(agendarConsulta('Caio', '04/11', '10:00', 60));
  // Caio | 04/11 às 10:00 | 60 min
  print(agendarConsulta('Lia', '05/11', '09:00', 30, '2B'));
  // Lia | 05/11 às 09:00 | 30 min | sala 2B

  // Não dá para "pular" horario e informar só a sala: os argumentos opcionais
  // continuam sendo posicionais.
  print('');
}

// ---------------------------------------------------------------------------
// 3. Nomeados { } com required e com valor padrão
// ---------------------------------------------------------------------------

/// Parâmetros nomeados são associados pelo NOME no ponto de chamada, em
/// qualquer ordem. Por padrão são opcionais; required os torna obrigatórios.
/// Os demais precisam de valor padrão (constante) ou de um tipo anulável.
String marcarRetorno({
  required String paciente,
  required String especialidade,
  bool online = false,
  int lembreteHoras = 24,
  String? convenio,
}) {
  final modo = online ? 'online' : 'presencial';
  final plano = convenio ?? 'particular';
  return 'Retorno de $paciente ($especialidade), $modo, $plano, '
      'lembrete ${lembreteHoras}h antes';
}

/// Posicional obrigatório combinado com nomeados opcionais.
String cancelar(String codigo, {String motivo = 'não informado', bool reembolso = false}) =>
    '$codigo cancelada (motivo: $motivo, reembolso: ${reembolso ? 'sim' : 'não'})';

void secaoNomeados() {
  print('=== nomeados { } ===');

  print(marcarRetorno(paciente: 'Lucas', especialidade: 'cardiologia'));
  // Retorno de Lucas (cardiologia), presencial, particular, lembrete 24h antes

  // A ordem dos argumentos nomeados não importa, e o nome deixa a chamada
  // autoexplicativa (compare com f('Marta', 'dermatologia', true, ...)).
  print(marcarRetorno(
    especialidade: 'dermatologia',
    online: true,
    paciente: 'Marta',
    convenio: 'SaúdeMais',
  ));
  // Retorno de Marta (dermatologia), online, SaúdeMais, lembrete 24h antes

  // Dá para informar só um parâmetro "do meio", ao contrário dos [ ].
  print(marcarRetorno(paciente: 'Caio', especialidade: 'ortopedia', lembreteHoras: 2));
  // Retorno de Caio (ortopedia), presencial, particular, lembrete 2h antes

  // marcarRetorno(paciente: 'Lia');
  //   ERRO: The named parameter 'especialidade' is required, but there's no
  //   corresponding argument.

  print(cancelar('C-17', reembolso: true));
  // C-17 cancelada (motivo: não informado, reembolso: sim)

  // Desde o Dart 2.17, argumentos nomeados podem vir antes dos posicionais.
  print(cancelar(motivo: 'viagem', 'C-18'));
  // C-18 cancelada (motivo: viagem, reembolso: não)
  print('');
}

// ---------------------------------------------------------------------------
// 4. Passagem por valor da referência
// ---------------------------------------------------------------------------
//
// Dart sempre passa argumentos POR VALOR. Mas o "valor" de uma variável de
// objeto é uma REFERÊNCIA ao objeto. Ao chamar f(agenda), a referência é
// copiada para o parâmetro: chamador e função passam a apontar para o MESMO
// objeto, mas por meio de duas variáveis distintas.
//
//   - Mexer no OBJETO (agenda.add) é visível para o chamador.
//   - Mexer na VARIÁVEL parâmetro (agenda = [...]) só muda a cópia local.

void adicionarHorario(List<String> agenda, String horario) {
  agenda.add(horario); // altera o objeto compartilhado
}

void substituirAgenda(List<String> agenda) {
  agenda = ['13:00']; // o parâmetro passa a apontar para OUTRA lista
  print('  dentro da função: $agenda');
}

void estenderDuracao(int duracaoMin) {
  // int é imutável: não existe método que altere o valor 30 "no lugar".
  // += calcula um NOVO int (45) e o atribui ao parâmetro local.
  duracaoMin += 15;
  print('  dentro da função: $duracaoMin');
}

void secaoPassagemPorValorDaReferencia() {
  print('=== passagem por valor da referência ===');

  final agendaDoDia = ['08:00', '09:30'];

  adicionarHorario(agendaDoDia, '11:00');
  print(agendaDoDia); // [08:00, 09:30, 11:00]   (o chamador vê a mudança)

  substituirAgenda(agendaDoDia);
  //   dentro da função: [13:00]
  print(agendaDoDia); // [08:00, 09:30, 11:00]   (o original não mudou)

  // Com int: como o objeto é imutável, a única coisa que a função pode
  // fazer é reatribuir o próprio parâmetro, o que não afeta o chamador.
  var duracao = 30;
  estenderDuracao(duracao);
  //   dentro da função: 45
  print(duracao); // 30

  // O mesmo vale para String, double, bool e records: são imutáveis, então
  // uma função nunca consegue alterar o valor visto pelo chamador.
  print('');
}

// ---------------------------------------------------------------------------
// 5. Não existem parâmetros ref/out
// ---------------------------------------------------------------------------
//
// Dart não tem ref/out (C#), var (Pascal) nem & (C++): uma função não tem
// como fazer a variável DO CHAMADOR apontar para outro objeto. As
// alternativas idiomáticas são:
//   - devolver o novo valor (e o chamador reatribui);
//   - devolver vários valores em um record;
//   - receber um objeto mutável e alterar seus campos.

int duracaoEstendida(int duracaoMin, {int extra = 15}) => duracaoMin + extra;

/// "Dois resultados" sem parâmetro out: um record (bool, String).
(bool, String) verificarDisponibilidade(String horario) => switch (horario) {
      '12:00' => (false, 'horário de almoço'),
      _ => (true, 'livre'),
    };

void secaoSemRefOut() {
  print('=== sem ref/out ===');

  var duracao = 30;
  duracao = duracaoEstendida(duracao); // o chamador decide reatribuir
  print(duracao); // 45

  final (disponivel, motivo) = verificarDisponibilidade('12:00');
  print('$disponivel - $motivo'); // false - horário de almoço

  final (ok, situacao) = verificarDisponibilidade('15:00');
  print('$ok - $situacao'); // true - livre
  print('');
}

// ---------------------------------------------------------------------------
// 6. "Nomeado" não é passagem por nome
// ---------------------------------------------------------------------------
//
// "Parâmetro nomeado" é só uma forma de ASSOCIAR argumento a parâmetro (pelo
// rótulo, em vez da posição). O mecanismo de passagem continua o mesmo:
// por valor. O argumento é avaliado UMA vez, ANTES da chamada.
//
// Passagem POR NOME (call-by-name, como no Algol 60) seria outra coisa: a
// expressão do argumento seria reavaliada a CADA uso do parâmetro dentro da
// função, e nunca avaliada se o parâmetro não fosse usado.

String lerRelogioDoSistema() {
  print('  (argumento avaliado)');
  return '15:00';
}

void registrarAtendimento({required String horario, bool detalhado = false}) {
  print('  registrarAtendimento() começou');
  if (detalhado) {
    print('  horário: $horario');
    print('  conferindo: $horario');
  }
}

void secaoNomeadoNaoEPorNome() {
  print('=== nomeado não é por nome ===');

  // horario não é usado no corpo (detalhado = false), mas o argumento é
  // avaliado mesmo assim, antes de a função começar.
  registrarAtendimento(horario: lerRelogioDoSistema());
  //   (argumento avaliado)
  //   registrarAtendimento() começou

  // horario é usado DUAS vezes, mas o argumento é avaliado UMA vez só.
  registrarAtendimento(horario: lerRelogioDoSistema(), detalhado: true);
  //   (argumento avaliado)
  //   registrarAtendimento() começou
  //   horário: 15:00
  //   conferindo: 15:00

  // Para adiar a avaliação de verdade, passa-se uma FUNÇÃO
  // (String Function() horario) e a chamada fica explícita: horario().
}
