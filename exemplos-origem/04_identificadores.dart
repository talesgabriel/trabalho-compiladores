// 04_identificadores.dart
//
// Identificadores em Dart 3, usando como tema um sistema de biblioteca.
//
// Executar com:  dart run 04_identificadores.dart
//
// Regras léxicas de um identificador em Dart:
//   - começa com letra, _ ou $;
//   - depois pode ter letras, dígitos, _ e $;
//   - diferencia maiúsculas de minúsculas;
//   - não pode ser uma palavra reservada (ver seção 4).
//
// Convenções de estilo (Effective Dart):
//   - UpperCamelCase para tipos: classes, enums, typedefs, extensions
//     (Livro, Acervo, Bibliotecario);
//   - lowerCamelCase para variáveis, funções, parâmetros, membros e também
//     constantes (livro, totalEmprestimos, limitePorLeitor);
//   - lowercase_with_underscores para nomes de arquivos e bibliotecas.

void main() async {
  secaoMaiusculasMinusculas();
  secaoCaracteresValidos();
  secaoPrivacidade();
  secaoPalavrasReservadas();
  secaoContextuais();
  await secaoAsyncEGeradores();
}

// ---------------------------------------------------------------------------
// Tipos usados nos exemplos (UpperCamelCase)
// ---------------------------------------------------------------------------
class Livro {
  Livro(this.titulo, this.autor);

  final String titulo;
  final String autor;

  @override
  String toString() => '$titulo ($autor)';
}

/// O acervo esconde sua lista interna em membros que começam com _.
class Acervo {
  // _ no início torna o membro PRIVADO. Mas atenção: em Dart a privacidade é
  // por BIBLIOTECA (na prática, por arquivo .dart), não por classe. Qualquer
  // código DESTE arquivo enxerga _livros e _registrar, inclusive outras
  // classes e o main. Um arquivo que importasse este não conseguiria acessar
  // acervo._livros: o nome nem seria visível lá (erro de compilação).
  //
  // Não existem as palavras-chave public, private ou protected: a
  // visibilidade é decidida só pelo nome.
  final List<Livro> _livros = [];
  int _totalEmprestimos = 0;

  void adicionar(Livro livro) {
    _livros.add(livro);
    _registrar('adicionado: ${livro.titulo}');
  }

  void emprestar(String titulo) {
    _totalEmprestimos++;
    _registrar('emprestado: $titulo');
  }

  void _registrar(String mensagem) => print('  [log] $mensagem');

  int get quantidade => _livros.length;
}

/// Outra classe, no mesmo arquivo, lendo os membros privados de Acervo.
/// Isso compila porque as duas classes estão na mesma biblioteca.
class Bibliotecario {
  Bibliotecario(this.nome);

  final String nome;

  String inspecionar(Acervo acervo) =>
      '$nome vê ${acervo._livros.length} livro(s) e '
      '${acervo._totalEmprestimos} empréstimo(s)';
}

// Top-level também pode ser privado: visível só neste arquivo.
const int _limitePorLeitor = 3;

// ---------------------------------------------------------------------------
// 1. Maiúsculas e minúsculas são diferentes
// ---------------------------------------------------------------------------
void secaoMaiusculasMinusculas() {
  print('=== maiúsculas x minúsculas ===');

  // livro (variável) e Livro (classe) são identificadores DIFERENTES e
  // convivem no mesmo escopo. A convenção ajuda a distingui-los: tipo com
  // inicial maiúscula, valor com inicial minúscula.
  final livro = Livro('Dom Casmurro', 'Machado de Assis');

  print(livro); // Dom Casmurro (Machado de Assis)
  print(livro.runtimeType); // Livro
  print(livro.titulo); // Dom Casmurro

  // Da mesma forma, titulo, Titulo e TITULO seriam três nomes distintos.
  print('');
}

// ---------------------------------------------------------------------------
// 2. Caracteres válidos: _, $ e dígitos (fora da primeira posição)
// ---------------------------------------------------------------------------
void secaoCaracteresValidos() {
  print('=== _ e \$ em nomes ===');

  // $ é válido em qualquer posição do identificador.
  final $multaDiaria = 1.5;
  final valorEm$ = 4.5;

  // Dígitos são válidos depois do primeiro caractere.
  final isbn13 = '9780000000002';
  final volume2 = 'Memórias Póstumas';

  // Dentro de uma string, $ inicia interpolação. Como o nome começa com $,
  // usamos ${...} para delimitá-lo, e \$ para um cifrão literal.
  print('Multa diária: R\$ ${$multaDiaria}'); // Multa diária: R$ 1.5
  print(valorEm$); // 4.5
  print(isbn13.length); // 13
  print(volume2); // Memórias Póstumas

  // _ no início marca o identificador como privado (ver seção 3).
  print(_limitePorLeitor); // 3

  // Desde o Dart 3.7, _ sozinho é um "wildcard": não cria variável, apenas
  // descarta o valor. Útil para parâmetros que não serão usados.
  final situacoes = List.generate(3, (_) => 'disponível');
  print(situacoes); // [disponível, disponível, disponível]

  // Um identificador NÃO pode começar com dígito: o analisador léxico lê o
  // 2 como início de um literal numérico.
  // final 2aEdicao = true;
  //   ERRO de sintaxe: identificador não pode começar com dígito.
  final segundaEdicao = true;
  print(segundaEdicao); // true
  print('');
}

// ---------------------------------------------------------------------------
// 3. Privacidade por biblioteca, não por classe
// ---------------------------------------------------------------------------
void secaoPrivacidade() {
  print('=== privacidade com _ ===');

  final acervo = Acervo();
  acervo.adicionar(Livro('Dom Casmurro', 'Machado de Assis'));
  //   [log] adicionado: Dom Casmurro
  acervo.adicionar(Livro('Iracema', 'José de Alencar'));
  //   [log] adicionado: Iracema
  acervo.emprestar('Iracema');
  //   [log] emprestado: Iracema

  print(acervo.quantidade); // 2   (via getter público)

  // main não pertence à classe Acervo, mas está no mesmo arquivo, então
  // pode acessar membros privados diretamente.
  print(acervo._livros.first.titulo); // Dom Casmurro
  print(acervo._totalEmprestimos); // 1

  // E uma OUTRA classe do mesmo arquivo também pode.
  print(Bibliotecario('Rita').inspecionar(acervo));
  // Rita vê 2 livro(s) e 1 empréstimo(s)
  print('');
}

// ---------------------------------------------------------------------------
// 4. Palavras reservadas x built-in identifiers
// ---------------------------------------------------------------------------
void secaoPalavrasReservadas() {
  print('=== palavras reservadas e built-in identifiers ===');

  // PALAVRAS RESERVADAS: nunca podem ser identificadores, em nenhum lugar.
  //   assert, break, case, catch, class, const, continue, default, do, else,
  //   enum, extends, false, final, finally, for, if, in, is, new, null,
  //   rethrow, return, super, switch, this, throw, true, try, var, void,
  //   while, with
  //
  // final class = 'Romance';     // ERRO: 'class' é palavra reservada.
  // final if = 1;                // ERRO: 'if' é palavra reservada.
  // void return() {}             // ERRO: 'return' é palavra reservada.

  // BUILT-IN IDENTIFIERS: podem nomear variáveis, funções e membros, mas
  // NÃO podem nomear tipos (classes, enums, typedefs, mixins...), parâmetros
  // de tipo nem prefixos de import. Existem por compatibilidade: viraram
  // palavras-chave depois que já havia código usando esses nomes.
  //   abstract, as, covariant, deferred, dynamic, export, extension,
  //   external, factory, Function, get, implements, import, interface, late,
  //   library, mixin, operator, part, required, set, static, typedef
  //
  // class late {}                // ERRO: The built-in identifier 'late'
  //                              //       can't be used as a type name.
  // class abstract {}            // ERRO: idem.
  // typedef dynamic = int;       // ERRO: idem.

  // Como nome de variável, porém, é permitido (embora pouco legível):
  final abstract = 'Romance narrado por Bentinho';
  print(abstract); // Romance narrado por Bentinho
  print('');
}

// ---------------------------------------------------------------------------
// 5. Palavras contextuais: async como nome de variável
// ---------------------------------------------------------------------------
void secaoContextuais() {
  print('=== palavras contextuais ===');

  // PALAVRAS CONTEXTUAIS só têm significado especial em certas posições da
  // gramática; fora delas são identificadores comuns. Exemplos:
  //   async, await, yield, sync, hide, show, on, of, when, base, sealed
  //
  // async só é palavra-chave logo após a lista de parâmetros, marcando o
  // corpo da função (async, async*). Aqui, dentro de uma função comum, é um
  // nome de variável válido.
  final async = 'reserva agendada para amanhã';
  print(async); // reserva agendada para amanhã
  print('');
}

// ---------------------------------------------------------------------------
// 6. await e yield em funções async e geradoras
// ---------------------------------------------------------------------------

/// Função geradora síncrona (sync*): produz valores sob demanda com yield.
Iterable<String> titulosDoAcervo(List<Livro> livros) sync* {
  // final yield = 0;
  //   ERRO: dentro de async, async* ou sync*, await e yield não podem ser
  //   usados como identificadores.
  for (final livro in livros) {
    yield livro.titulo;
  }
}

Future<void> secaoAsyncEGeradores() async {
  print('=== await e yield ===');

  // Dentro de uma função marcada com async, async* ou sync*, as palavras
  // await e yield viram OPERADORES. Se pudessem ser nomes, uma linha como
  //   await (x);
  // seria ambígua: chamada da função "await" com argumento x, ou espera do
  // Future x? Para evitar isso, a linguagem proíbe await e yield como
  // identificadores nesses corpos. Em funções comuns elas continuam sendo
  // identificadores, por compatibilidade com código anterior a async.
  //
  // final await = 1;
  //   ERRO: await não pode ser identificador dentro de uma função async.

  // Aqui await é operador: suspende a função até o Future completar.
  final titulo = await Future.value('O Guarani');
  print(titulo); // O Guarani

  final livros = [
    Livro('Dom Casmurro', 'Machado de Assis'),
    Livro('Iracema', 'José de Alencar'),
  ];
  for (final t in titulosDoAcervo(livros)) {
    print(t);
  }
  // Dom Casmurro
  // Iracema
}
