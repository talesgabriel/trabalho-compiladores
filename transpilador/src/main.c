/* main.c - linha de comando do dart2py (etapa 1: análise léxica)
 *
 *   dart2py entrada.dart          mostra os tokens reconhecidos (linha, tipo, texto)
 *   dart2py entrada.dart --brutos mostra os tokens antes do pré-processamento
 */
#include <stdio.h>
#include <string.h>
#include "tokens.h"

int main(int argc, char **argv) {
    const char *entrada = NULL;
    int brutos = 0;
    for (int i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "--brutos")) brutos = 1;
        else if (!strcmp(argv[i], "--tokens")) continue;
        else entrada = argv[i];
    }
    if (!entrada) {
        fprintf(stderr, "uso: %s entrada.dart [--brutos]\n", argv[0]);
        return 2;
    }
    FILE *f = fopen(entrada, "r");
    if (!f) { perror(entrada); return 1; }
    arquivo_atual = entrada;
    tokens_reset();
    lexer_ler_arquivo(f);
    fclose(f);
    if (!brutos) tokens_preprocessar();
    tokens_imprimir();
    return 0;
}
