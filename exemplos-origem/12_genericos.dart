// 12_genericos.dart
//
// Genéricos em Dart 3, implementando um repositório genérico de dados (como
// os de uma camada de persistência simplificada).
//
// Executar com:  dart run 12_genericos.dart
//
// Genéricos permitem escrever código parametrizado por TIPOS: a mesma classe
// Repositorio<T> serve para clientes, produtos ou qualquer outro tipo, sem
// perder a verificação estática. T é um PARÂMETRO DE TIPO; em
// Repositorio<Cliente>, Cliente é o ARGUMENTO DE TIPO.

void main() {
  secaoFuncaoGenerica();
  secaoRepositorio();
  secaoRestricao();
  secaoInferencia();
  secaoPar();
  secaoReificacao();
}

/// Devolve o tipo ESTÁTICO inferido para o argumento. Útil para "ver" o que
/// o compilador inferiu, já que T é conhecido em tempo de execução (ver
/// seção 6).
Type tipoEstatico<T>(T valor) => T;

// ---------------------------------------------------------------------------
// Entidades usadas nos exemplos
// ---------------------------------------------------------------------------
class Cliente {
  const Cliente(this.nome, this.cidade);
  final String nome;
  final String cidade;

  @override
  String toString() => '$nome ($cidade)';
}

typedef Produto = ({String nome, double preco});

// ---------------------------------------------------------------------------
// 1. Função genérica: T primeiro<T>(List<T> xs)
// ---------------------------------------------------------------------------

/// O <T> logo após o nome declara o parâmetro de tipo da FUNÇÃO. O retorno
/// tem o mesmo tipo dos elementos da lista: se a lista é List<String>, o
/// resultado é String, sem casts.
/// (Lança StateError se a lista estiver vazia.)
T primeiro<T>(List<T> xs) => xs.first;

void secaoFuncaoGenerica() {
  print('=== função genérica ===');

  // Argumento de tipo explícito:
  final int n = primeiro<int>([10, 20, 30]);
  print(n); // 10

  // Argumento de tipo inferido a partir da lista (ver seção 4):
  final nome = primeiro(['Ana', 'Bruno']);
  print(nome.toUpperCase()); // ANA   (o compilador sabe que é String)
  print(tipoEstatico(nome)); // String

  // final int errado = primeiro(['Ana']);
  //   ERRO: A value of type 'String' can't be assigned to a variable of
  //   type 'int'.
  print('');
}

// ---------------------------------------------------------------------------
// 2. Classe genérica Repositorio<T>
// ---------------------------------------------------------------------------

/// Repositório em memória para itens de um tipo T qualquer. Cada item
/// recebe um id sequencial.
class Repositorio<T> {
  final Map<int, T> _itens = {};
  int _proximoId = 1;

  /// Guarda o item e devolve o id gerado. Só aceita valores do tipo T.
  int add(T item) {
    final id = _proximoId++;
    _itens[id] = item;
    return id;
  }

  /// Devolve o item com o id, ou null se não existir (por isso T?).
  T? buscar(int id) => _itens[id];

  /// Devolve todos os itens numa lista que não pode ser modificada por fora.
  List<T> listar() => List.unmodifiable(_itens.values);

  /// Filtra com um predicado sobre T.
  List<T> listarOnde(bool Function(T item) criterio) =>
      _itens.values.where(criterio).toList();

  int get tamanho => _itens.length;

  /// T existe em tempo de execução (genéricos reificados), então pode ser
  /// devolvido e usado em testes "is". Em Java isso não seria possível.
  Type get tipoDosItens => T;
  bool aceita(Object? valor) => valor is T;
}

void secaoRepositorio() {
  print('=== Repositorio<T> ===');

  final clientes = Repositorio<Cliente>();
  print(clientes.add(const Cliente('Ana', 'Recife'))); // 1
  print(clientes.add(const Cliente('Bruno', 'Natal'))); // 2
  print(clientes.add(const Cliente('Carla', 'Recife'))); // 3

  // clientes.add(42);
  //   ERRO: The argument type 'int' can't be assigned to the parameter type
  //   'Cliente'.

  print(clientes.listar()); // [Ana (Recife), Bruno (Natal), Carla (Recife)]
  print(clientes.buscar(2)?.nome); // Bruno
  print(clientes.buscar(99)); // null
  print(clientes.listarOnde((c) => c.cidade == 'Recife'));
  // [Ana (Recife), Carla (Recife)]
  print(clientes.tamanho); // 3

  // A MESMA classe, agora para records do tipo Produto.
  final produtos = Repositorio<Produto>();
  produtos.add((nome: 'Teclado', preco: 199.9));
  produtos.add((nome: 'Mouse', preco: 89.9));
  produtos.add((nome: 'Monitor', preco: 1299.0));
  print(produtos.buscar(1)); // (nome: Teclado, preco: 199.9)
  print(produtos.listarOnde((p) => p.preco < 200).map((p) => p.nome).toList());
  // [Teclado, Mouse]
  print('');
}

// ---------------------------------------------------------------------------
// 3. Restrição de tipo: T extends num
// ---------------------------------------------------------------------------

/// T extends num limita T a num ou subtipos (int, double). Em troca, dentro
/// da função o compilador sabe que cada elemento é um num, então permite usar
/// +, >, toDouble() etc. Sem a restrição, T poderia ser String ou Cliente, e
/// "total += v" não compilaria.
num somar<T extends num>(Iterable<T> valores) {
  num total = 0;
  for (final v in valores) {
    total += v;
  }
  return total;
}

double media<T extends num>(Iterable<T> valores) =>
    somar(valores) / valores.length;

/// Aqui a restrição e o genérico trabalham juntos: o retorno é T, não num.
/// maximo([3, 9, 4]) devolve int; maximo([1.5, 0.5]) devolve double.
T maximo<T extends num>(List<T> valores) =>
    valores.reduce((a, b) => a > b ? a : b);

void secaoRestricao() {
  print('=== restrição T extends num ===');

  print(somar([1, 2, 3])); // 6
  print(somar([1.5, 2.5])); // 4.0
  print(media([7, 8, 10]).toStringAsFixed(2)); // 8.33
  print(media([8.5, 6.0, 9.0]).toStringAsFixed(2)); // 7.83

  final maiorInt = maximo([3, 9, 4]);
  final maiorDouble = maximo([1.5, 0.5]);
  print('$maiorInt ${tipoEstatico(maiorInt)}'); // 9 int
  print('$maiorDouble ${tipoEstatico(maiorDouble)}'); // 1.5 double

  // somar(['a', 'b']);
  //   ERRO: String não satisfaz o limite "extends num" (o analisador acusa
  //   que List<String> não pode ser passado onde se espera Iterable<num>).

  // Combinando com o repositório: preço médio dos produtos.
  final precos = [199.9, 89.9, 1299.0];
  print(media(precos).toStringAsFixed(2)); // 529.60
  print('');
}

// ---------------------------------------------------------------------------
// 4. Inferência de argumentos de tipo
// ---------------------------------------------------------------------------
void secaoInferencia() {
  print('=== inferência ===');

  // Inferência a partir dos ARGUMENTOS: chamamos sem <int>, e o compilador
  // deduz T = int a partir de List<int>.
  print(tipoEstatico(primeiro([1, 2, 3]))); // int
  print(tipoEstatico(somar([1, 2, 3]))); // num   (o retorno declarado é num)

  // Inferência a partir dos ELEMENTOS de um literal.
  final notas = [7.5, 9.0]; // List<double>
  print(tipoEstatico(notas)); // List<double>

  // Inferência a partir do CONTEXTO (tipo esperado à esquerda):
  final Repositorio<Cliente> porContexto = Repositorio();
  print(porContexto.tipoDosItens); // Cliente

  // Cuidado: sem argumentos e sem contexto, não há de onde inferir, e T vira
  // dynamic, perdendo a verificação de tipos.
  final semPista = Repositorio();
  print(semPista.tipoDosItens); // dynamic
  semPista.add(42);
  semPista.add('texto'); // aceita qualquer coisa
  print(semPista.listar()); // [42, texto]
  print('');
}

// ---------------------------------------------------------------------------
// 5. Classe com dois parâmetros de tipo: Par<A, B>
// ---------------------------------------------------------------------------
class Par<A, B> {
  const Par(this.esquerdo, this.direito);

  final A esquerdo;
  final B direito;

  /// Os parâmetros de tipo podem aparecer trocados no retorno.
  Par<B, A> trocar() => Par(direito, esquerdo);

  /// Método genérico dentro de classe genérica: C é um parâmetro de tipo
  /// do MÉTODO, A e B são da CLASSE.
  Par<A, C> mapearDireito<C>(C Function(B valor) f) => Par(esquerdo, f(direito));

  @override
  String toString() => '($esquerdo, $direito)';
}

void secaoPar() {
  print('=== Par<A, B> ===');

  // A = Cliente e B = int, ambos inferidos dos argumentos.
  final pedidosDaAna = Par(const Cliente('Ana', 'Recife'), 3);
  print(pedidosDaAna); // (Ana (Recife), 3)
  print(pedidosDaAna.runtimeType); // Par<Cliente, int>

  final trocado = pedidosDaAna.trocar();
  print(trocado); // (3, Ana (Recife))
  print(trocado.runtimeType); // Par<int, Cliente>

  final comTexto = pedidosDaAna.mapearDireito((n) => '$n pedido(s)');
  print(comTexto); // (Ana (Recife), 3 pedido(s))
  print(comTexto.runtimeType); // Par<Cliente, String>
  print('');
}

// ---------------------------------------------------------------------------
// 6. Genéricos reificados
// ---------------------------------------------------------------------------
//
// Em Dart os argumentos de tipo são REIFICADOS: cada objeto genérico carrega,
// em tempo de execução, os seus argumentos de tipo. Uma <int>[] "sabe" que é
// uma List<int>, e não apenas uma List.
//
// Em Java acontece o contrário: TYPE ERASURE. O compilador verifica os tipos
// e depois APAGA os argumentos; em tempo de execução, ArrayList<Integer> e
// ArrayList<String> são a mesma classe ArrayList. Por isso, em Java:
//   - obj instanceof List<String>  não compila (não há como testar);
//   - dentro de uma classe genérica, T.class e "x instanceof T" são ilegais;
//   - new ArrayList<Integer>().getClass() == new ArrayList<String>().getClass()
//     é true.
void secaoReificacao() {
  print('=== genéricos reificados ===');

  // Guardamos em Object para que o teste aconteça de fato em tempo de
  // execução (com o tipo estático exato, o analisador já saberia a resposta).
  final Object pixels = <int>[];
  print(pixels is List<int>); // true
  print(pixels is List<String>); // false
  print(pixels is List<num>); // true   (List<int> é subtipo de List<num>)

  final Object repo = Repositorio<Cliente>();
  print(repo is Repositorio<Cliente>); // true
  print(repo is Repositorio<String>); // false

  // O próprio T pode ser consultado e usado em "is" dentro da classe.
  final clientes = Repositorio<Cliente>();
  print(clientes.tipoDosItens); // Cliente
  print(clientes.aceita(const Cliente('Davi', 'Natal'))); // true
  print(clientes.aceita('Davi')); // false

  // Consequência prática: o tempo de execução verifica os elementos.
  // Uma List<int> vista como List<num> (permitido pela covariância) ainda
  // recusa um double, porque o objeto sabe que é List<int>.
  final List<num> numeros = <int>[1, 2];
  try {
    numeros.add(1.5);
  } on TypeError {
    print('TypeError: o objeto é List<int> em tempo de execução');
    // TypeError: o objeto é List<int> em tempo de execução
  }
  print(numeros); // [1, 2]
}
