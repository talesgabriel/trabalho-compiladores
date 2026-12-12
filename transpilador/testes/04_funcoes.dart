// Funções com parâmetros posicionais, opcionais e nomeados
int somar(int a, int b) {
  return a + b;
}

int dobro(int x) => x * 2;

void log(String msg, [int nivel = 1]) {
  print('[$nivel] $msg');
}

String agendar({required String paciente, int hora = 8, String? medico}) {
  return '$paciente às ${hora}h com ${medico ?? "qualquer médico"}';
}

int fatorial(int n) => n <= 1 ? 1 : n * fatorial(n - 1);

var total = 0;

void registrar(int valor) {
  total += valor;
}

Function contador() {
  var n = 0;
  int proximo() {
    n++;
    return n;
  }
  return proximo;
}

void main() {
  print(somar(2, 3));
  print(dobro(4));
  log('início');
  log('falha', 3);
  print(agendar(paciente: 'Ana'));
  print(agendar(hora: 14, paciente: 'Rui', medico: 'Dra. Lia'));
  print(fatorial(5));

  registrar(10);
  registrar(5);
  print('total = $total');

  final c = contador();
  c();
  print(c());
}
