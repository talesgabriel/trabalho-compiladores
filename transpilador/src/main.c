/* main.c - linha de comando do dart2py (etapa 2: análise sintática)
 *
 *   dart2py entrada.dart --tokens      mostra os tokens (análise léxica)
 *   dart2py entrada.dart --ast         mostra a árvore sintática
 *   dart2py entrada.dart               verifica a sintaxe (o mesmo que --check)
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "ast.h"
#include "tokens.h"

int yyparse(void);

int main(int argc, char **argv) {
    const char *entrada = NULL;
    int tokens = 0, ast = 0;
    for (int i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "--tokens")) tokens = 1;
        else if (!strcmp(argv[i], "--ast")) ast = 1;
        else if (!strcmp(argv[i], "--check")) continue;
        else entrada = argv[i];
    }
    if (!entrada) {
        fprintf(stderr, "uso: %s entrada.dart [--tokens | --ast | --check]\n", argv[0]);
        return 2;
    }
    FILE *f = fopen(entrada, "r");
    if (!f) { perror(entrada); return 1; }
    arquivo_atual = entrada;

    tokens_reset();
    lexer_ler_arquivo(f);
    fclose(f);
    tokens_preprocessar();
    if (tokens) { tokens_imprimir(); return 0; }

    yyparse();
    if (ast) { ast_print(raiz, 0); return 0; }
    printf("OK: %s é sintaticamente válido\n", entrada);
    return 0;
}
