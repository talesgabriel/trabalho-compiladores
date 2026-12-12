/* parser.y - declaração dos tokens do dart2py
 *
 * Nesta primeira etapa só o analisador léxico está pronto. O Bison é usado
 * aqui apenas para gerar parser.tab.h, com os códigos dos tokens que o Flex
 * devolve. A gramática de Dart entra na próxima etapa.
 */
%{
#include <stdio.h>
#include <stdlib.h>
#include "tokens.h"

void yyerror(const char *msg);
%}

%define parse.error verbose
%token-table

%union {
    char *s;
}

%token <s> ID INT_LIT DBL_LIT STRING COMPOUND LABEL
%token ASSERT BREAK CASE CATCH CLASS CONST CONTINUE DEFAULT DO ELSE ENUM EXTENDS FALSE FINAL
%token FINALLY FOR IF IN IS NEW NUL RETHROW RETURN SUPER SWITCH THIS THROW TRUE TRY VAR VOID
%token WHILE WITH FUNCTION
%token ABSTRACT AS ASYNC ASYNC_STAR SYNC_STAR AWAIT EXTENSION FACTORY GET IMPLEMENTS LATE MIXIN
%token ON OPERATOR REQUIRED SET STATIC TYPEDEF YIELD WHEN SEALED COVARIANT
%token TLT QT LLP RLP LBL SWITCH_E CASE_COLON CONST_E
%token ARROW EQ NE LE GE AND OR QQ QDOT QDOTDOT DOTDOT SPREAD QSPREAD INC DEC IDIV SHL SHR USHR
%token START_EXPR

%%

programa
    : %empty
    ;

%%

void yyerror(const char *msg) {
    fprintf(stderr, "erro: %s\n", msg);
    exit(1);
}

const char *nome_token(int t) {
    static char c[4];
    if (t == 0) return "EOF";
    if (t > 0 && t < 256) { snprintf(c, sizeof c, "'%c'", t); return c; }
    return yytname[YYTRANSLATE(t)];
}
