// Comandos condicionais: if / else if / else, ternário e switch
String classificar(double nota) {
  if (nota >= 7) {
    return 'Aprovado';
  } else if (nota >= 5) {
    return 'Recuperação';
  } else {
    return 'Reprovado';
  }
}

String diaDaSemana(int d) {
  switch (d) {
    case 1:
      return 'domingo';
    case 6:
    case 7:
      return 'fim de semana';
    default:
      return 'dia útil';
  }
}

void main() {
  print(classificar(8.5));
  print(classificar(6));
  print(classificar(3.2));

  var nota = 7;
  final ok = nota >= 7 ? 'Sim' : 'Não';
  print(ok);

  print(diaDaSemana(1));
  print(diaDaSemana(7));
  print(diaDaSemana(3));

  var cor = 'verde';
  switch (cor) {
    case 'vermelho':
      print('pare');
      break;
    case 'verde':
      print('siga');
      break;
    default:
      print('atenção');
  }

  if (nota % 2 == 0) print('par'); else print('ímpar');
}
