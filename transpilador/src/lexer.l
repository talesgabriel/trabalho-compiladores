/* lexer.l - analisador léxico (Flex) do dart2py
 *
 * Reconhece os tokens de Dart 3: palavras reservadas, identificadores,
 * literais numéricos, strings (simples, raw, multilinha e interpoladas),
 * operadores, delimitadores e comentários.
 *
 * Palavras "contextuais" de Dart (async, await, get, set, on, late, required,
 * when, ...) são devolvidas como ID; o pré-processamento em tokens.c decide,
 * pelo contexto, quando elas funcionam como palavra-chave. Assim, um programa
 * pode ter uma variável chamada "async" ou "abstract", como Dart permite.
 */
%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "ast.h"
#include "parser.tab.h"
#include "tokens.h"

static int input(void);
static void yyunput(int c, char *buf_ptr);

static void erro_lexico(const char *msg) {
    fprintf(stderr, "%s:%d: erro léxico: %s\n", arquivo_atual, yylineno, msg);
    exit(1);
}

/* ---- buffer para montar o texto de strings ---- */
static char *sbuf = NULL;
static size_t slen = 0, scap = 0;
static void sput(int c) {
    if (slen + 2 > scap) { scap = scap ? scap * 2 : 256; sbuf = realloc(sbuf, scap); }
    sbuf[slen++] = (char)c; sbuf[slen] = 0;
}
static int sget(void) {
    int c = input();
    if (c == EOF || c == 0) erro_lexico("string sem aspas de fechamento");
    return c;     /* input() já atualiza yylineno */
}
static void scan_string(int q, int tripla, int raw);

/* Lê o conteúdo de ${ ... } até a chave correspondente,
   pulando strings aninhadas (que podem conter chaves). */
static void scan_interp(void) {
    int prof = 1;
    while (prof > 0) {
        int c = sget();
        if (c == '\'' || c == '"') {
            int tripla = 0;
            int c2 = input();
            if (c2 == c) {
                int c3 = input();
                if (c3 == c) tripla = 1;
                else { unput(c3); sput(c); sput(c); continue; }   /* string vazia '' */
            } else unput(c2);
            sput(c); if (tripla) { sput(c); sput(c); }
            scan_string(c, tripla, 0);
            continue;
        }
        if (c == '{') prof++;
        else if (c == '}') prof--;
        sput(c);
    }
}

/* Lê o corpo de uma string já aberta (a aspa de abertura já foi copiada) */
static void scan_string(int q, int tripla, int raw) {
    for (;;) {
        int c = sget();
        if (c == '\n' && !tripla) { yylineno--; erro_lexico("string sem aspas de fechamento"); }
        if (c == '\\' && !raw) { sput(c); sput(sget()); continue; }
        if (c == '$' && !raw) {
            int c2 = input();
            if (c2 == '{') { sput('$'); sput('{'); scan_interp(); continue; }
            unput(c2);
        }
        if (c == q) {
            if (!tripla) { sput(c); return; }
            int c2 = input();
            if (c2 == q) {
                int c3 = input();
                if (c3 == q) { sput(q); sput(q); sput(q); return; }
                unput(c3);
            }
            unput(c2);
        }
        sput(c);
    }
}

/* Comentário de bloco: em Dart, comentários de bloco podem ser aninhados */
static void scan_comentario(void) {
    int prof = 1, c, ant = 0;
    while (prof > 0) {
        c = input();
        if (c == EOF || c == 0) erro_lexico("comentário de bloco sem */");
        if (ant == '/' && c == '*') { prof++; c = 0; }
        else if (ant == '*' && c == '/') { prof--; c = 0; }
        ant = c;
    }
}

#define TK(t) return (t)
#define TKS(t) do { yylval.s = strdup(yytext); return (t); } while (0)
%}

%option noyywrap yylineno prefix="flx"

DIG     [0-9]
HEX     [0-9a-fA-F]
ID      [A-Za-z_$][A-Za-z0-9_$]*
EXP     [eE][+-]?{DIG}+

%%

[ \t\r\n]+                  { }
"//"[^\n]*                  { }
"/*"                        { scan_comentario(); }
"#!"[^\n]*                  { }

"assert"        TK(ASSERT);
"break"         TK(BREAK);
"case"          TK(CASE);
"catch"         TK(CATCH);
"class"         TK(CLASS);
"const"         TK(CONST);
"continue"      TK(CONTINUE);
"default"       TK(DEFAULT);
"do"            TK(DO);
"else"          TK(ELSE);
"enum"          TK(ENUM);
"extends"       TK(EXTENDS);
"false"         TK(FALSE);
"final"         TK(FINAL);
"finally"       TK(FINALLY);
"for"           TK(FOR);
"if"            TK(IF);
"in"            TK(IN);
"is"            TK(IS);
"new"           TK(NEW);
"null"          TK(NUL);
"rethrow"       TK(RETHROW);
"return"        TK(RETURN);
"super"         TK(SUPER);
"switch"        TK(SWITCH);
"this"          TK(THIS);
"throw"         TK(THROW);
"true"          TK(TRUE);
"try"           TK(TRY);
"var"           TK(VAR);
"void"          TK(VOID);
"while"         TK(WHILE);
"with"          TK(WITH);
"Function"      TK(FUNCTION);

"=>"            TK(ARROW);
"=="            TK(EQ);
"!="            TK(NE);
"<="            TK(LE);
">="            TK(GE);
"&&"            TK(AND);
"||"            TK(OR);
"??="|"+="|"-="|"*="|"/="|"%="|"~/="|"<<="|">>="|">>>="|"&="|"|="|"^=" TKS(COMPOUND);
"??"            TK(QQ);
"?.."           TK(QDOTDOT);
"?."            TK(QDOT);
"..."           TK(SPREAD);
"...?"          TK(QSPREAD);
".."            TK(DOTDOT);
"++"            TK(INC);
"--"            TK(DEC);
"~/"            TK(IDIV);
"<<"            TK(SHL);
">>>"           TK(USHR);
">>"            TK(SHR);

0[xX]{HEX}+                         TKS(INT_LIT);
{DIG}+                              TKS(INT_LIT);
{DIG}+"."{DIG}+{EXP}?               TKS(DBL_LIT);
"."{DIG}+{EXP}?                     TKS(DBL_LIT);
{DIG}+{EXP}                         TKS(DBL_LIT);

r?(\'\'\'|\"\"\"|\'|\")    {
        int raw = yytext[0] == 'r';
        int q = yytext[raw];
        int tripla = (int)strlen(yytext) - raw == 3;
        slen = 0; sput(0); slen = 0;
        for (char *p = yytext; *p; p++) sput(*p);
        scan_string(q, tripla, raw);
        yylval.s = strdup(sbuf);
        return STRING;
    }

{ID}            TKS(ID);

[-+*/%<>=!?:;,.(){}\[\]~&|^@]   { return yytext[0]; }

.               { char m[64]; snprintf(m, sizeof m, "caractere inesperado '%s'", yytext); erro_lexico(m); }

%%

/* Lê todos os tokens de um arquivo (ou de um texto) para o vetor de tokens */
void lexer_ler_arquivo(FILE *f) {
    yyin = f;
    yylineno = 1;
    yyrestart(f);
    int t;
    while ((t = yylex()) != 0) tokens_add(t, yylval.s, yylineno);
}

void lexer_ler_texto(const char *texto, int linha) {
    YY_BUFFER_STATE b = yy_scan_string(texto);
    yylineno = linha;
    int t;
    yylval.s = NULL;
    while ((t = yylex()) != 0) { tokens_add(t, yylval.s, yylineno); yylval.s = NULL; }
    yy_delete_buffer(b);
}
