// 09_funcoes.dart
//
// Funções e métodos em Dart 3, com o tema de uma conta bancária.
//
// Executar com:  dart run 09_funcoes.dart
//
// Em Dart, funções são OBJETOS: toda função (de topo, local, método,
// anônima) é uma instância de um tipo de função, como
// void Function(double), e todos esses tipos são subtipos de Function.
// Por isso uma função pode ser guardada em variável, passada como argumento,
// devolvida por outra função e colocada em coleções.

void main() {
  secaoFuncoesDeTopo();
  secaoFuncaoLocalRecursiva();

  final conta = ContaBancaria('Marina', saldoInicial: 1000);
  secaoMetodosDeInstancia(conta);
  secaoGettersSetters(conta);
  secaoVoidVersusRetorno(conta);
  secaoMetodosEstaticos();
  secaoTearOff(conta);
}

// ---------------------------------------------------------------------------
// 1. Funções de topo: corpo em bloco e sintaxe de seta
// ---------------------------------------------------------------------------

/// Função de topo (top-level) com CORPO EM BLOCO: pode ter vários comandos
/// e devolve o valor com return.
double calcularJurosCompostos(double capital, double taxaMensal, int meses) {
  var montante = capital;
  for (var i = 0; i < meses; i++) {
    montante *= 1 + taxaMensal;
  }
  return montante;
}

/// Função com SINTAXE DE SETA: => expr é abreviação de { return expr; }.
/// Só serve quando o corpo é uma única EXPRESSÃO (não um comando).
String formatarReais(double valor) => 'R\$ ${valor.toStringAsFixed(2)}';

void secaoFuncoesDeTopo() {
  print('=== funções de topo ===');

  print(formatarReais(1234.5)); // R$ 1234.50

  // R$ 1000 a 1% ao mês durante 12 meses.
  final montante = calcularJurosCompostos(1000, 0.01, 12);
  print(formatarReais(montante)); // R$ 1126.83
  print('');
}

// ---------------------------------------------------------------------------
// 2. Função local recursiva
// ---------------------------------------------------------------------------

/// Juros compostos CONTÍNUOS: montante = capital * e^(taxa * anos).
/// Calculamos e^x pela série de Taylor: e^x = soma de x^n / n!, para n >= 0.
double jurosContinuos(double capital, double taxaAnual, double anos) {
  // Função LOCAL: declarada dentro de outra função, só é visível aqui
  // dentro. O nome fatorial já está em escopo no próprio corpo, então ela
  // pode chamar a si mesma (recursão).
  int fatorial(int n) => n <= 1 ? 1 : n * fatorial(n - 1);

  final x = taxaAnual * anos;
  var exponencial = 0.0;
  var potencia = 1.0; // x^0
  for (var n = 0; n < 15; n++) {
    exponencial += potencia / fatorial(n);
    potencia *= x;
  }
  return capital * exponencial;
}

void secaoFuncaoLocalRecursiva() {
  print('=== função local recursiva ===');

  print(formatarReais(jurosContinuos(1000, 0.12, 1))); // R$ 1127.50
  print(formatarReais(jurosContinuos(1000, 0.12, 5))); // R$ 1822.12

  // fatorial(5);
  //   ERRO: Undefined name 'fatorial'.  (só existe dentro de jurosContinuos)
  print('');
}

// ---------------------------------------------------------------------------
// A classe usada nas próximas seções
// ---------------------------------------------------------------------------
class ContaBancaria {
  ContaBancaria(this.titular, {double saldoInicial = 0})
      : _saldo = saldoInicial {
    _contasAbertas++;
  }

  final String titular;
  double _saldo;
  double _limite = 500;

  // Membros ESTÁTICOS pertencem à classe, não a cada conta. Existe uma única
  // cópia de _contasAbertas, compartilhada por todas as instâncias.
  static int _contasAbertas = 0;
  static const double tarifaTransferencia = 2.5;

  // ---- getters e setters ----

  // Getter: parece um campo para quem usa (conta.saldo), mas é um método
  // sem parâmetros executado a cada leitura. Sem setter correspondente,
  // saldo é somente leitura de fora da classe.
  double get saldo => _saldo;

  // Getter CALCULADO: não há campo "disponivel" guardado; o valor é
  // recalculado a cada acesso.
  double get disponivel => _saldo + _limite;

  double get limite => _limite;

  // Setter: executado em conta.limite = valor. Permite validar antes de
  // alterar o estado interno.
  set limite(double novoLimite) {
    if (novoLimite < 0) {
      throw ArgumentError('o limite não pode ser negativo');
    }
    _limite = novoLimite;
  }

  // ---- métodos de instância ----

  // Método void: executa uma ação e não devolve valor útil.
  // Dentro do método, this é o objeto receptor (quem está antes do ponto).
  void depositar(double valor) {
    _saldo += valor; // o mesmo que this._saldo += valor
  }

  // Método que DEVOLVE um valor: informa se o saque foi possível.
  bool sacar(double valor) {
    if (valor > disponivel) return false;
    _saldo -= valor;
    return true;
  }

  String extrato() => '$titular: ${formatarReais(_saldo)}';

  // ---- métodos estáticos ----

  // Método estático: chamado pela classe (ContaBancaria.contasAbertas()),
  // sem receptor. Não existe this aqui, então não acessa _saldo nem titular.
  static int contasAbertas() => _contasAbertas;

  // Um uso comum de método estático: um "construtor com nome de negócio".
  static ContaBancaria abrirComBonus(String titular) =>
      ContaBancaria(titular, saldoInicial: 50);
}

// ---------------------------------------------------------------------------
// 3. Métodos de instância: chamados com um receptor
// ---------------------------------------------------------------------------
void secaoMetodosDeInstancia(ContaBancaria conta) {
  print('=== métodos de instância ===');

  print(conta.saldo); // 1000.0

  // conta é o RECEPTOR: o método depositar roda com this == conta.
  conta.depositar(250);
  print(conta.saldo); // 1250.0

  // Outro receptor, outro estado: o mesmo método age sobre outro objeto.
  final outra = ContaBancaria('Rafael');
  outra.depositar(80);
  print(outra.saldo); // 80.0
  print(conta.saldo); // 1250.0   (não foi afetada)

  print(conta.extrato()); // Marina: R$ 1250.00
  print(outra.extrato()); // Rafael: R$ 80.00
  print('');
}

// ---------------------------------------------------------------------------
// 4. Getters e setters
// ---------------------------------------------------------------------------
void secaoGettersSetters(ContaBancaria conta) {
  print('=== getters e setters ===');

  // Leitura via getter: sem parênteses, como se fosse um campo.
  print(conta.saldo); // 1250.0
  // conta.saldo = 1000000;
  //   ERRO: não existe setter chamado 'saldo' (somente leitura).

  print(conta.limite); // 500.0
  print(conta.disponivel); // 1750.0   (1250 + 500, calculado na hora)

  // Escrita via setter: parece uma atribuição, mas chama "set limite".
  conta.limite = 1500;
  print(conta.disponivel); // 2750.0

  // O setter valida o valor e rejeita o inválido.
  try {
    conta.limite = -10;
  } on ArgumentError catch (e) {
    print('ArgumentError: ${e.message}');
    // ArgumentError: o limite não pode ser negativo
  }
  print(conta.limite); // 1500.0   (inalterado)
  print('');
}

// ---------------------------------------------------------------------------
// 5. Funções void x funções que devolvem valor
// ---------------------------------------------------------------------------
void secaoVoidVersusRetorno(ContaBancaria conta) {
  print('=== void x retorno ===');

  // depositar é void: chamamos pelo efeito (mudar o saldo), não pelo valor.
  conta.depositar(100);
  print(conta.saldo); // 1350.0

  // O compilador impede usar o "resultado" de uma função void:
  // print(conta.depositar(100));
  //   ERRO: This expression has a type of 'void' so its value can't be used.

  // sacar devolve bool: o valor pode ser usado numa condição.
  for (final valor in [400.0, 5000.0]) {
    if (conta.sacar(valor)) {
      print('Saque de ${formatarReais(valor)} aprovado');
    } else {
      print('Saque de ${formatarReais(valor)} negado');
    }
  }
  // Saque de R$ 400.00 aprovado
  // Saque de R$ 5000.00 negado

  print(conta.saldo); // 950.0
  print('');
}

// ---------------------------------------------------------------------------
// 6. Métodos estáticos
// ---------------------------------------------------------------------------
void secaoMetodosEstaticos() {
  print('=== métodos estáticos ===');

  // Até aqui foram criadas 2 contas: Marina e Rafael.
  print(ContaBancaria.contasAbertas()); // 2

  final lia = ContaBancaria.abrirComBonus('Lia');
  print(lia.extrato()); // Lia: R$ 50.00
  print(ContaBancaria.contasAbertas()); // 3

  print(ContaBancaria.tarifaTransferencia); // 2.5

  // Membros estáticos não são acessados por uma instância:
  // lia.contasAbertas();
  //   ERRO: The static method 'contasAbertas' can't be accessed through an
  //   instance.
  print('');
}

// ---------------------------------------------------------------------------
// 7. Tear-off: a função como valor, sem chamá-la
// ---------------------------------------------------------------------------
void secaoTearOff(ContaBancaria conta) {
  print('=== tear-off e funções como objetos ===');

  // conta.depositar SEM parênteses não chama o método: "destaca" (tear-off)
  // o método e produz um objeto função ligado ao receptor conta.
  final depositarNaConta = conta.depositar;

  depositarNaConta(50); // chama depositar com this == conta
  print(conta.saldo); // 1000.0

  // O tear-off pode ser passado a funções de ordem superior. forEach chama
  // conta.depositar(100.0) e depois conta.depositar(200.0).
  [100.0, 200.0].forEach(conta.depositar);
  print(conta.saldo); // 1300.0

  // Funções de topo também podem ser destacadas e passadas adiante.
  final emReais = [1000.0, 250.0].map(formatarReais).toList();
  print(emReais); // [R$ 1000.00, R$ 250.00]

  // Funções são objetos: têm tipo, podem ser comparadas e guardadas.
  final Object comoObjeto = conta.depositar;
  print(comoObjeto is Function); // true
  print(comoObjeto is void Function(double)); // true
  print(conta.depositar == conta.depositar); // true  (mesmo método, mesmo receptor)

  // Uma variável do tipo Function aceita qualquer função, mas a chamada
  // por ela é dinâmica: os argumentos só são verificados na execução.
  final Function qualquer = formatarReais;
  print(qualquer(42.0)); // R$ 42.00

  // Funções anônimas (lambdas) também são objetos função.
  final double Function(double) comTarifa =
      (valor) => valor + ContaBancaria.tarifaTransferencia;
  print(comTarifa(100)); // 102.5
}
