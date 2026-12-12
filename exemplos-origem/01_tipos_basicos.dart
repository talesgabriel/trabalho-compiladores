// 01_tipos_basicos.dart
//
// Tipos básicos de Dart 3, usando como cenário uma calculadora de conversão
// de unidades (distância, temperatura, dados).
//
// Executar com:  dart run 01_tipos_basicos.dart
//
// Em Dart, TODO valor é um objeto: não existem "tipos primitivos" separados
// como em Java. int, double, num, String e bool são classes, e os literais
// (5, 3.14, 'km', true) são instâncias delas.

void main() {
  secaoInt();
  secaoDouble();
  secaoNum();
  secaoString();
  secaoBool();
  secaoTiposSaoObjetos();
}

// ---------------------------------------------------------------------------
// 1. int: inteiro nativo de 64 bits com sinal (complemento de dois)
// ---------------------------------------------------------------------------
void secaoInt() {
  print('=== int ===');

  // Na Dart VM (dart run) e em compilação AOT, int é um inteiro de 64 bits
  // com sinal. O intervalo é [-2^63, 2^63 - 1].
  //
  // 1 << 63 coloca o bit 1 na posição do bit de sinal, o que já dá -2^63.
  // Negar esse valor dá overflow e volta para ele mesmo, então
  // -(1 << 63) == 1 << 63 == menor int possível.
  const int menorInt = -(1 << 63);
  const int maiorInt = (1 << 63) - 1;

  print(menorInt); // -9223372036854775808
  print(maiorInt); // 9223372036854775807
  print(maiorInt.bitLength); // 63  (bits necessários, sem contar o sinal)

  // Overflow com wraparound: a aritmética de int é módulo 2^64.
  // Passar do maior valor "dá a volta" para o menor, sem erro e sem exceção.
  print(maiorInt + 1); // -9223372036854775808
  print(menorInt - 1); // 9223372036854775807
  print(maiorInt * 2); // -2

  // Observação: o literal 9223372036854775808 (2^63) nem compila na VM,
  // porque não cabe em int; o compilador rejeita na análise.

  // ATENÇÃO: compilado para JavaScript (dart compile js / Flutter Web),
  // int vira o Number do JS, que é um double IEEE 754. Inteiros só são
  // representados com exatidão até 2^53 (9007199254740992). Acima disso há
  // perda de precisão: 2^53 + 1 == 2^53 no navegador. Os operadores de bits
  // (<<, >>, &, |) também se comportam como no JS (32 bits), então os
  // limites acima e o wraparound valem para a VM nativa, não para a web.

  // Uso no cenário: converter gigabytes em bytes, uma conta com int exato.
  const int gigabytes = 16;
  final int bytes = gigabytes * 1024 * 1024 * 1024;
  print('$gigabytes GB = $bytes bytes'); // 16 GB = 17179869184 bytes

  // Divisão inteira usa ~/ ; o operador / sempre devolve double.
  const int metros = 2500;
  print(metros ~/ 1000); // 2     (quilômetros inteiros)
  print(metros % 1000); // 500    (metros restantes)
  print(metros / 1000); // 2.5    (double!)
  print('');
}

// ---------------------------------------------------------------------------
// 2. double: ponto flutuante IEEE 754 de 64 bits (precisão dupla)
// ---------------------------------------------------------------------------
void secaoDouble() {
  print('=== double ===');

  // double segue o padrão IEEE 754 binary64: 1 bit de sinal, 11 de expoente,
  // 52 de mantissa. Frações decimais como 0.1 e 0.2 não têm representação
  // binária exata, então o resultado da soma sai ligeiramente "errado".
  const double a = 0.1;
  const double b = 0.2;
  print(a + b); // 0.30000000000000004
  print(a + b == 0.3); // false

  // Para exibir ao usuário, formate com um número fixo de casas decimais.
  // toStringAsFixed arredonda e devolve uma String.
  print((a + b).toStringAsFixed(2)); // 0.30

  // Para comparar doubles, use uma tolerância (epsilon) em vez de ==.
  print(((a + b) - 0.3).abs() < 1e-9); // true

  // Uso no cenário: Celsius -> Fahrenheit.
  const double celsius = 25.0;
  final double fahrenheit = celsius * 9 / 5 + 32;
  print('$celsius °C = $fahrenheit °F'); // 25.0 °C = 77.0 °F

  // Quilômetros -> milhas: o fator não é exato em binário, então formatamos.
  const double fatorKmParaMilha = 0.621371;
  const double km = 42.195; // uma maratona
  final double milhas = km * fatorKmParaMilha;
  print('$km km = ${milhas.toStringAsFixed(3)} mi'); // 42.195 km = 26.219 mi

  // Valores especiais do IEEE 754: divisão por zero não lança exceção.
  print(1 / 0); // Infinity
  print((0 / 0).isNaN); // true
  print('');
}

// ---------------------------------------------------------------------------
// 3. num: supertipo comum de int e double
// ---------------------------------------------------------------------------
void secaoNum() {
  print('=== num ===');

  // num é a superclasse de int e double. Uma variável num aceita os dois,
  // e o tipo real (em tempo de execução) é preservado.
  num valor = 10; // recebe um int
  print(valor is int); // true
  print(valor.runtimeType); // int

  valor = 10.5; // agora recebe um double, na mesma variável
  print(valor is double); // true
  print(valor.runtimeType); // double

  // Útil para funções que aceitam qualquer número, como um fator de conversão.
  print(converter(3, 1000)); // 3000       (int * int -> int)
  print(converter(1.5, 1000)); // 1500.0   (double * int -> double)
  print(converter(2, 0.5)); // 1.0         (int * double -> double)
  print('');
}

/// Multiplica um valor por um fator de conversão. Aceita int ou double.
num converter(num valor, num fator) => valor * fator;

// ---------------------------------------------------------------------------
// 4. String: sequência imutável de unidades de código UTF-16
// ---------------------------------------------------------------------------
void secaoString() {
  print('=== String ===');

  // Uma String em Dart é uma sequência IMUTÁVEL de unidades de código UTF-16.
  // Caracteres fora do BMP (como a maioria dos emojis) ocupam DUAS unidades
  // (um "par substituto"), então .length conta unidades, não caracteres.
  const String rotulo = '10 km 🚀';

  print(rotulo.length); // 8   ('1','0',' ','k','m',' ' + 2 unidades do 🚀)
  print(rotulo.runes.length); // 7   (runes = code points Unicode)
  print('🚀'.codeUnits); // [55357, 56960]  (par substituto 0xD83D 0xDE80)
  print('🚀'.runes.first.toRadixString(16)); // 1f680  (U+1F680)

  // Imutabilidade: métodos como toUpperCase devolvem uma NOVA String;
  // a original não muda. Não há como alterar um caractere "no lugar".
  final String unidade = 'km';
  final String maiuscula = unidade.toUpperCase();
  print(unidade); // km
  print(maiuscula); // KM

  // Interpolação: $variavel ou ${expressao}.
  const int litros = 3;
  print('$litros L = ${litros * 1000} mL'); // 3 L = 3000 mL

  // Conversão entre String e números (útil ao ler a entrada do usuário).
  final int entradaInt = int.parse('42');
  final double entradaDouble = double.parse('1.75');
  print(entradaInt + 1); // 43
  print(entradaDouble * 100); // 175.0  (metros -> centímetros)
  print(int.tryParse('abc')); // null  (tryParse não lança exceção)
  print('');
}

// ---------------------------------------------------------------------------
// 5. bool: apenas true e false, sem "truthiness"
// ---------------------------------------------------------------------------
void secaoBool() {
  print('=== bool ===');

  // Em Dart, condições de if, while, &&, || e ?: precisam ser do tipo bool.
  // Não existe conversão implícita: 0, '', null ou listas vazias NÃO são
  // "falsos", e 1 ou 'abc' NÃO são "verdadeiros".
  //
  //   if (1) { }        // ERRO DE COMPILAÇÃO: Conditions must have a static
  //                     // type of 'bool'.
  //   if ('km') { }     // ERRO DE COMPILAÇÃO, pelo mesmo motivo.
  //
  // É preciso escrever a comparação explicitamente.
  const int quantidade = 1;
  if (quantidade != 0) {
    print('quantidade diferente de zero'); // quantidade diferente de zero
  }

  const String unidadeEntrada = '';
  print(unidadeEntrada.isEmpty); // true

  // Uso no cenário: validar se a temperatura em Kelvin é fisicamente possível.
  const double kelvin = -5.0;
  final bool temperaturaValida = kelvin >= 0;
  print(temperaturaValida); // false
  print(temperaturaValida ? 'ok' : 'abaixo do zero absoluto'); // abaixo do zero absoluto
  print('');
}

// ---------------------------------------------------------------------------
// 6. Tipos básicos são objetos
// ---------------------------------------------------------------------------
void secaoTiposSaoObjetos() {
  print('=== tipos básicos são objetos ===');

  // Como tudo é objeto, é possível chamar métodos e getters direto no literal.
  print(5.isEven); // false
  print(4.isEven); // true
  print(3.14.round()); // 3
  print(2.5.round()); // 3      (arredonda o .5 para longe do zero)
  print(3.7.toInt()); // 3      (trunca)
  print(10.toDouble()); // 10.0
  print((-7).abs()); // 7       (parênteses: o - é operador, não parte do literal)
  print(255.toRadixString(16)); // ff
  print(1024.toString().length); // 4
  print('km'.toUpperCase()); // KM
  print(true.toString()); // true

  // Todos herdam de Object, a raiz da hierarquia. (A lista é dynamic para o
  // analisador não avisar que o teste "is Object" é sempre verdadeiro.)
  final List<dynamic> valores = [42, 3.14, 'm', false];
  for (final v in valores) {
    print('$v -> ${v.runtimeType}, is Object: ${v is Object}');
  }
  // 42 -> int, is Object: true
  // 3.14 -> double, is Object: true
  // m -> String, is Object: true
  // false -> bool, is Object: true
}
