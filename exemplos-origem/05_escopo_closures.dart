// 05_escopo_closures.dart
//
// Escopo léxico, sombreamento e closures em Dart 3, usando como cenário um
// gerador de senhas de atendimento (como os de bancos e clínicas).
//
// Executar com:  dart run 05_escopo_closures.dart
//
// Dois conceitos que costumam ser confundidos:
//
//   ESCOPO é uma propriedade do TEXTO do programa: a região do código-fonte
//   onde um nome pode ser usado. Em Dart o escopo é léxico (estático): é
//   decidido pela posição das chaves { }, em tempo de compilação.
//
//   TEMPO DE VIDA é uma propriedade da EXECUÇÃO: o intervalo em que o
//   armazenamento da variável existe na memória. Uma variável local comum
//   vive no registro de ativação (stack frame) da função e some quando a
//   função retorna. Mas se uma closure captura essa variável, o compilador a
//   coloca em um "contexto" alocado no heap, que vive enquanto alguma
//   closure ainda o referenciar.

void main() {
  secaoEscopoLexico();
  secaoEscopoVersusTempoDeVida();
  secaoContador();
  secaoCapturaDeVariavel();
  secaoForComClosures();
}

// Variável top-level: escopo = a biblioteca inteira (este arquivo);
// tempo de vida = toda a execução do programa.
const String guiche = 'Guichê central';

// ---------------------------------------------------------------------------
// 1. Escopo léxico com blocos aninhados e sombreamento
// ---------------------------------------------------------------------------
void secaoEscopoLexico() {
  print('=== escopo léxico e sombreamento ===');

  // Aqui nenhum nome local "guiche" foi declarado neste bloco, então o nome
  // é resolvido no escopo envolvente: o top-level.
  print(guiche); // Guichê central

  {
    // Este bloco declara um NOVO guiche, que sombreia (shadowing) o
    // top-level. Dentro deste bloco o nome se refere à variável local.
    final guiche = 'Guichê 1';
    final fila = 'normal';
    print(guiche); // Guichê 1

    {
      // Um bloco mais interno pode sombrear de novo. A busca de um nome vai
      // do bloco mais interno para fora, parando no primeiro que o declara.
      final guiche = 'Guichê 1-B';
      final senhaInterna = 'N007';
      print('$guiche | fila $fila | $senhaInterna');
      // Guichê 1-B | fila normal | N007
      // (fila não foi sombreada, então vem do bloco de fora)
    }

    // O bloco interno terminou: o guiche dele saiu de escopo e volta a
    // valer o deste bloco. senhaInterna também não existe mais aqui.
    print(guiche); // Guichê 1
    // print(senhaInterna);
    //   ERRO: Undefined name 'senhaInterna'.
  }

  // De volta ao corpo da função: vale novamente o top-level.
  print(guiche); // Guichê central

  // Dois erros comuns relacionados a escopo:
  //
  // a) Declarar o mesmo nome duas vezes no MESMO bloco:
  //      final senha = 'N001';
  //      final senha = 'N002';
  //    ERRO: The name 'senha' is already defined.
  //
  // b) Usar o nome antes da declaração local que o sombreia, no mesmo bloco.
  //    O escopo da variável local é o bloco INTEIRO, não só as linhas depois
  //    dela; então o print abaixo não enxerga o top-level:
  //      {
  //        print(guiche);
  //        final guiche = 'Guichê 2';
  //      }
  //    ERRO: Local variable 'guiche' can't be referenced before it is
  //    declared.
  print('');
}

// ---------------------------------------------------------------------------
// 2. Escopo terminou, mas o armazenamento continua vivo
// ---------------------------------------------------------------------------
void secaoEscopoVersusTempoDeVida() {
  print('=== escopo x tempo de vida ===');

  final String Function() lembrete;

  {
    final ultimaSenha = 'N042';
    // A closure captura ultimaSenha. Isso obriga o compilador a guardar a
    // variável num contexto no heap, e não só no stack frame.
    lembrete = () => 'Última chamada: $ultimaSenha';
  }

  // ultimaSenha está FORA DE ESCOPO aqui: o nome não pode ser escrito.
  // print(ultimaSenha);
  //   ERRO: Undefined name 'ultimaSenha'.

  // Mas o ARMAZENAMENTO continua vivo, porque a closure ainda o referencia.
  print(lembrete()); // Última chamada: N042
  print('');
}

// ---------------------------------------------------------------------------
// 3. contador(): uma closure que mantém n vivo
// ---------------------------------------------------------------------------

/// Devolve uma função que, a cada chamada, gera o próximo número de senha.
///
/// n é uma variável local de contador(). Normalmente ela deixaria de existir
/// quando contador() retornasse. Como a closure devolvida usa n, a variável
/// sobrevive ao retorno: cada chamada de contador() cria um NOVO n, e a
/// closure criada naquela chamada fica presa a ele.
int Function() contador() {
  var n = 0;
  return () {
    n++;
    return n;
  };
}

/// Formata o número da senha com prefixo e três dígitos: N001, P002...
String formatarSenha(String prefixo, int numero) =>
    '$prefixo${numero.toString().padLeft(3, '0')}';

void secaoContador() {
  print('=== contador() e closures independentes ===');

  // Duas chamadas de contador() = dois ambientes separados, cada um com seu
  // próprio n. Avançar um não afeta o outro.
  final proximaNormal = contador();
  final proximaPreferencial = contador();

  print(formatarSenha('N', proximaNormal())); // N001
  print(formatarSenha('N', proximaNormal())); // N002
  print(formatarSenha('P', proximaPreferencial())); // P001
  print(formatarSenha('N', proximaNormal())); // N003
  print(formatarSenha('P', proximaPreferencial())); // P002

  // contador() já retornou há muito tempo, e ainda assim cada n continua
  // existindo e guardando o seu valor.
  print('');
}

// ---------------------------------------------------------------------------
// 4. A closure captura a VARIÁVEL, não uma cópia do valor
// ---------------------------------------------------------------------------
void secaoCapturaDeVariavel() {
  print('=== captura da variável ===');

  var aviso = 'Aguarde ser chamado';
  final mostrarAviso = () => aviso;

  // Alterar a variável depois de criar a closure muda o que ela devolve:
  // a closure lê o valor ATUAL de aviso no momento em que é chamada.
  aviso = 'Dirija-se ao guichê';
  print(mostrarAviso()); // Dirija-se ao guichê

  // É por isso que importa SE o laço cria ou não uma variável nova por
  // iteração (próxima seção).
  print('');
}

// ---------------------------------------------------------------------------
// 5. for cria uma nova variável a cada iteração
// ---------------------------------------------------------------------------
void secaoForComClosures() {
  print('=== for e closures ===');

  // No for do Dart, a variável declarada no cabeçalho (var i) é NOVA a cada
  // iteração: antes de cada volta, o valor atual é copiado para uma variável
  // fresca, e o i++ atua sobre essa nova cópia. Cada closure captura,
  // portanto, um i diferente.
  final chamadas = <int Function()>[];
  for (var i = 0; i < 3; i++) {
    chamadas.add(() => i);
  }

  for (final chamar in chamadas) {
    print(chamar());
  }
  // 0
  // 1
  // 2

  // Diferença para o JavaScript: com var, o i é UM só para a função inteira
  // (var tem escopo de função, não de bloco). Todas as closures compartilham
  // esse i, que vale 3 quando o laço termina, então o equivalente em JS
  // imprimiria 3, 3, 3:
  //
  //   const fs = [];
  //   for (var i = 0; i < 3; i++) fs.push(() => i);
  //   fs.forEach(f => console.log(f()));   // 3 3 3
  //
  // Com let, o JS cria um i por iteração e se comporta como o Dart (0 1 2).

  // Para ver o efeito do "i compartilhado" em Dart, basta declarar a
  // variável FORA do laço: aí existe uma única variável para todas as
  // closures.
  final chamadasCompartilhadas = <int Function()>[];
  var j = 0;
  while (j < 3) {
    chamadasCompartilhadas.add(() => j);
    j++;
  }

  for (final chamar in chamadasCompartilhadas) {
    print(chamar());
  }
  // 3
  // 3
  // 3
}
