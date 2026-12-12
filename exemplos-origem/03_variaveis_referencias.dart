// 03_variaveis_referencias.dart
//
// Variáveis, tipos anuláveis e referências em Dart 3 (sound null safety),
// simulando o cadastro de usuários de um app.
//
// Executar com:  dart run 03_variaveis_referencias.dart
//
// "Sound" null safety significa que o compilador GARANTE que uma variável de
// tipo não anulável (String, int, Usuario...) nunca contém null em tempo de
// execução. Para permitir null é preciso declarar isso no tipo: String?.

void main() {
  secaoVar();
  secaoDynamic();
  secaoAnulaveis();
  secaoFinalConst();
  secaoCanonicalizacao();
  secaoLate();
  secaoAliasing();
}

// ---------------------------------------------------------------------------
// Modelo usado nos exemplos
// ---------------------------------------------------------------------------
class Usuario {
  Usuario(this.nome, {this.apelido});

  final String nome; // obrigatório: nunca é null
  final String? apelido; // opcional: pode ser null

  // late com inicializador: a expressão à direita NÃO roda na construção do
  // objeto, só no primeiro acesso ao campo. O resultado fica guardado e os
  // acessos seguintes apenas leem o valor (inicialização preguiçosa).
  // Por ser late, o inicializador pode usar this (nome, apelido).
  late final String saudacao = _montarSaudacao();

  String _montarSaudacao() {
    print('  (montando a saudação de $nome...)');
    return 'Olá, ${apelido ?? nome}!';
  }

  @override
  String toString() => nome;
}

/// "Banco de dados" do app: id -> usuário.
final Map<int, Usuario> cadastros = {
  1: Usuario('Ana Souza', apelido: 'Aninha'),
  2: Usuario('Bruno Lima'),
};

/// Pode não encontrar o usuário, por isso o retorno é Usuario? (anulável).
Usuario? buscarUsuario(int id) => cadastros[id];

// ---------------------------------------------------------------------------
// 1. var: inferência de tipo, e o tipo fica fixo
// ---------------------------------------------------------------------------
void secaoVar() {
  print('=== var ===');

  // var NÃO significa "qualquer tipo". O compilador infere o tipo a partir
  // do inicializador, e esse tipo estático vale para sempre.
  var nome = 'Carla Dias'; // inferido como String
  var idade = 29; // inferido como int

  print(nome.runtimeType); // String
  print(idade.runtimeType); // int

  // Atribuir outro valor do MESMO tipo é permitido:
  nome = 'Carla D.';
  print(nome); // Carla D.

  // Atribuir um valor de outro tipo não compila:
  // nome = 42;
  //   ERRO: A value of type 'int' can't be assigned to a variable of type
  //   'String'.

  // Como idade é int, idade * 12 também é int (verificado em compilação).
  var idadeEmMeses = idade * 12;
  print(idadeEmMeses); // 348

  // Observação: var sem inicializador (var x;) é inferido como dynamic,
  // e aí sim aceita qualquer coisa. Ver a próxima seção.
  print('');
}

// ---------------------------------------------------------------------------
// 2. dynamic: a verificação de tipos é adiada para a execução
// ---------------------------------------------------------------------------
void secaoDynamic() {
  print('=== dynamic ===');

  // Com dynamic o compilador desliga a checagem estática: qualquer
  // atribuição e qualquer chamada de método compilam. A busca pelo membro
  // acontece em tempo de execução (despacho dinâmico).
  //
  // Cenário: um "campo extra" de cadastro vindo de um JSON sem esquema.
  dynamic campoExtra = 'carla@exemplo.com';
  print(campoExtra.length); // 17

  campoExtra = 29; // agora é um int; o compilador não reclama
  print(campoExtra.runtimeType); // int

  // campoExtra.length compila, mas int não tem o getter length. O erro só
  // aparece ao executar, como NoSuchMethodError.
  try {
    print(campoExtra.length);
  } on NoSuchMethodError {
    print('NoSuchMethodError: int não tem "length"');
    // NoSuchMethodError: int não tem "length"
  }

  // Compare com Object, que também aceita qualquer valor, mas mantém a
  // checagem estática: só deixa chamar membros de Object.
  Object campoSeguro = 29;
  // campoSeguro.length;
  //   ERRO: The getter 'length' isn't defined for the type 'Object'.
  if (campoSeguro is int) {
    print(campoSeguro + 1); // 30   (promovido para int pelo "is")
  }
  print('');
}

// ---------------------------------------------------------------------------
// 3. Tipos anuláveis: String?, ?., ?? e !
// ---------------------------------------------------------------------------
void secaoAnulaveis() {
  print('=== tipos anuláveis ===');

  // Usuario? pode ser um Usuario ou null. Acessar um membro direto não
  // compila, porque o valor pode ser null:
  // buscarUsuario(1).nome;
  //   ERRO: The property 'nome' can't be unconditionally accessed because
  //   the receiver can be 'null'.

  // ?. (acesso condicional): se o receptor for null, a expressão inteira
  // vira null em vez de lançar erro.
  print(buscarUsuario(1)?.nome); // Ana Souza
  print(buscarUsuario(3)?.nome); // null      (id 3 não existe)
  print(buscarUsuario(1)?.apelido?.length); // 6   ('Aninha')
  print(buscarUsuario(2)?.apelido?.length); // null (Bruno não tem apelido)

  // ?? (coalescência): usa o valor da direita quando a esquerda é null.
  final String exibicao = buscarUsuario(2)?.apelido ?? 'sem apelido';
  print(exibicao); // sem apelido

  // Promoção de tipo: depois de testar != null, o compilador trata a
  // variável local como Usuario (não anulável) dentro do if.
  final usuario = buscarUsuario(1);
  if (usuario != null) {
    print(usuario.nome.length); // 9
  }

  // ! (asserção de não nulo): converte Usuario? em Usuario. É uma promessa
  // do programador ao compilador: "confie, aqui não é null". Se a promessa
  // for quebrada, a falha acontece em tempo de execução.
  print(buscarUsuario(1)!.nome); // Ana Souza

  try {
    print(buscarUsuario(3)!.nome);
  } on TypeError catch (e) {
    print('TypeError: $e');
    // TypeError: Null check operator used on a null value
  }
  print('');
}

// ---------------------------------------------------------------------------
// 4. final versus const
// ---------------------------------------------------------------------------
void secaoFinalConst() {
  print('=== final x const ===');

  // final: a VARIÁVEL só pode ser atribuída uma vez, mas o valor pode ser
  // calculado em tempo de execução. Final protege a referência, não o
  // objeto: a lista apontada continua mutável.
  final List<String> papeis = ['leitor'];
  papeis.add('editor'); // permitido: mexe no objeto, não na variável
  print(papeis); // [leitor, editor]
  // papeis = ['admin'];
  //   ERRO: The final variable 'papeis' can only be set once.

  final DateTime criadoEm = DateTime.now(); // ok: valor de execução
  print(criadoEm.year >= 2023); // true
  // const DateTime agora = DateTime.now();
  //   ERRO: DateTime.now() não é uma expressão constante.

  // const: o valor é calculado em TEMPO DE COMPILAÇÃO e o objeto é
  // profundamente imutável. Uma lista const não aceita add, remove nem
  // atribuição por índice.
  const List<String> papeisPadrao = ['leitor'];
  try {
    papeisPadrao.add('admin');
  } on UnsupportedError catch (e) {
    print('UnsupportedError: ${e.message}');
    // UnsupportedError: Cannot add to an unmodifiable list
  }
  print(papeisPadrao); // [leitor]
  print('');
}

// ---------------------------------------------------------------------------
// 5. Canonicalização de const
// ---------------------------------------------------------------------------

/// Uma classe com construtor const pode ter instâncias constantes.
class Configuracao {
  const Configuracao(this.tema);
  final String tema;
}

void secaoCanonicalizacao() {
  print('=== canonicalização ===');

  // O compilador mantém uma única cópia de cada valor constante: duas
  // expressões const com o mesmo conteúdo resultam no MESMO objeto na
  // memória. identical() compara identidade (mesmo endereço).
  const papeisA = ['leitor', 'editor'];
  const papeisB = ['leitor', 'editor'];
  print(identical(papeisA, papeisB)); // true   (um só objeto)

  // Listas criadas sem const são objetos novos a cada avaliação.
  final papeisC = ['leitor', 'editor'];
  final papeisD = ['leitor', 'editor'];
  print(identical(papeisC, papeisD)); // false
  print(papeisC == papeisD); // false  (== de List também compara identidade)

  // O mesmo vale para objetos de classes com construtor const.
  const configA = Configuracao('escuro');
  const configB = Configuracao('escuro');
  print(identical(configA, configB)); // true

  // Sem const, o construtor const se comporta como um construtor comum.
  final configC = Configuracao('escuro');
  print(identical(configA, configC)); // false
  print('');
}

// ---------------------------------------------------------------------------
// 6. late com inicializador preguiçoso
// ---------------------------------------------------------------------------
void secaoLate() {
  print('=== late ===');

  // Criar o usuário NÃO executa o inicializador de saudacao.
  final carla = Usuario('Carla Dias', apelido: 'Carlinha');
  print('usuário criado'); // usuário criado

  // Primeiro acesso: o inicializador roda (aparece a linha entre parênteses)
  // e o resultado é guardado.
  print(carla.saudacao);
  //   (montando a saudação de Carla Dias...)
  // Olá, Carlinha!

  // Segundo acesso: só lê o valor guardado; o inicializador não roda de novo.
  print(carla.saudacao); // Olá, Carlinha!

  // Observação: um campo late SEM inicializador lido antes de receber valor
  // lança LateInitializationError em tempo de execução.
  print('');
}

// ---------------------------------------------------------------------------
// 7. Aliasing de referências
// ---------------------------------------------------------------------------
void secaoAliasing() {
  print('=== aliasing ===');

  // Variáveis de objetos guardam REFERÊNCIAS. "final b = a" não copia a
  // lista: copia a referência. a e b passam a ser dois nomes (aliases) para
  // o mesmo objeto na memória.
  final a = <Usuario>[buscarUsuario(1)!];
  final b = a;

  b.add(buscarUsuario(2)!); // altera o objeto apontado por a e por b

  print(a); // [Ana Souza, Bruno Lima]
  print(b); // [Ana Souza, Bruno Lima]
  print(identical(a, b)); // true

  // Para ter uma lista independente, é preciso copiar explicitamente.
  // (A cópia é rasa: os objetos Usuario continuam compartilhados.)
  final copia = [...a];
  copia.add(Usuario('Carla Dias'));
  print(a); // [Ana Souza, Bruno Lima]          (inalterada)
  print(copia); // [Ana Souza, Bruno Lima, Carla Dias]
  print(identical(a[0], copia[0])); // true      (mesmo Usuario)
}
