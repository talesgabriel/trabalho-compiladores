/* parser.y - analisador sintático (Bison, LALR(1)) do dart2py
 *
 * Gramática de um subconjunto amplo de Dart 3. Cada regra monta um nó da AST
 * (ast.h). As ambiguidades que exigiriam mais de um token de lookahead são
 * resolvidas antes, no pré-processamento de tokens (tokens.c).
 */
%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "ast.h"
#include "tokens.h"

void yyerror(const char *msg);

static Node *decl(int mods, Node *tipo, Node *lista) {
    /* aplica modificadores e tipo a cada declarador da lista */
    for (int i = 0; i < lista->n; i++) {
        Node *d = lista->c[i];
        d->flag |= mods;
        d->c[0] = tipo;
    }
    return lista;
}

static Node *param(int tipo_param, Node *tipo, const char *nome, int pp) {
    Node *p = mk(N_PARAM, nome);
    p->flag = tipo_param;
    p->flag2 = pp;
    add(p, tipo);
    add(p, NULL);
    return p;
}

static Node *com_tipo_param(Node *lista, int tipo_param) {
    for (int i = 0; i < lista->n; i++) {
        Node *p = lista->c[i];
        if (tipo_param == P_NOMEADO && p->flag == P_NOMEADO_REQ) continue;
        p->flag = tipo_param;
    }
    return lista;
}

static Node *func(Node *ret, const char *nome, Node *tparams, Node *params, Node *corpo, int flags) {
    Node *f = mk(N_FUNC, nome);
    add(f, ret); add(f, tparams); add(f, params); add(f, corpo);
    f->flag = flags;
    return f;
}

/* corpo: o nó N_FUNC parcial devolvido por fbody guarda (flags, corpo) */
static Node *corpo(int flags, Node *c) { Node *b = mk1(N_EMPTY, NULL, c); b->flag = flags; return b; }
%}

%define parse.error verbose
/* Os conflitos shift/reduce restantes são todos resolvidos por shift, que é o
   comportamento correto: o corpo de "=> expr" vai o mais longe possível,
   "a.b(c)" é uma chamada e "++x.y" incrementa x.y. */
%expect 70
%token-table

%union {
    char *s;
    struct Node *n;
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

%type <n> program top typedef_decl func_decl fbody tparams_opt tparam_list tparam
%type <n> type type_base type_list ftype_params ftype_param ftype_plist rtype_fields rtype_field
%type <n> params plist param oparam_list oparam nparam_list nparam
%type <n> class_decl class_mods extends_opt with_opt impl_opt members member mods field_decl
%type <n> ctor ctor_head inits_opt inits init ctor_body enum_decl enum_vals enum_val enum_members
%type <n> extension_decl
%type <n> block stmts stmt local_decl declarators declarator local_func for_init for_upd_opt
%type <n> for_in_var catch_parts catch_part finally_opt cases case_clause guard_opt
%type <n> expr cascade csec cchain cexpr postfix primary strings args arglist arg
%type <n> elems_opt elems elem rec_items rec_item lambda lbody
%type <n> arms arm pattern lor_pat land_pat rel_pat unary_pat prim_pat pconst
%type <n> pfields_opt pfields pfield lpat_items lpat_item map_pat_entries map_pat_entry
%type <n> expr_list opt_expr

%right ARROW
%right '=' COMPOUND THROW
%left DOTDOT QDOTDOT
%right '?' ':'
%left QQ
%left OR
%left AND
%left EQ NE
%left '<' '>' LE GE IS AS
%left '|'
%left '^'
%left '&'
%left SHL SHR USHR
%left '+' '-'
%left '*' '/' '%' IDIV
%right UNARIO '!' '~' INC DEC AWAIT
%left POSFIXO

%nonassoc SEM_ELSE
%nonassoc ELSE

%%

start
    : program                   { raiz = $1; }
    | START_EXPR expr           { raiz = $2; }
    ;

program
    : %empty                    { $$ = mk(N_PROGRAM, NULL); }
    | program top               { $$ = $2 ? add($1, $2) : $1; }
    ;

top
    : func_decl                 { $$ = $1; }
    | local_decl ';'            { $$ = $1; }
    | class_decl                { $$ = $1; }
    | enum_decl                 { $$ = $1; }
    | extension_decl            { $$ = $1; }
    | typedef_decl              { $$ = $1; }
    | ';'                       { $$ = NULL; }
    ;

typedef_decl
    : TYPEDEF ID tparams_opt '=' type ';'   { $$ = mk1(N_TYPEDEF, $2, $5); }
    ;

/* ================= funções ================= */

func_decl
    : type ID tparams_opt '(' params ')' fbody  { $$ = func($1, $2, $3, $5, $7->c[0], $7->flag); }
    | ID '(' params ')' fbody                   { $$ = func(NULL, $1, NULL, $3, $5->c[0], $5->flag); }
    ;

fbody
    : block                     { $$ = corpo(0, $1); }
    | ARROW expr ';'            { $$ = corpo(F_ARROW, $2); }
    | ASYNC block               { $$ = corpo(F_ASYNC, $2); }
    | ASYNC ARROW expr ';'      { $$ = corpo(F_ASYNC | F_ARROW, $3); }
    | ASYNC_STAR block          { $$ = corpo(F_ASYNC_STAR, $2); }
    | SYNC_STAR block           { $$ = corpo(F_SYNC_STAR, $2); }
    | ';'                       { $$ = corpo(F_ABSTRACT, NULL); }
    ;

tparams_opt
    : %empty                    { $$ = NULL; }
    | TLT tparam_list '>'       { $$ = $2; }
    ;

tparam_list
    : tparam                    { $$ = add(mk(N_TPARAMS, NULL), $1); }
    | tparam_list ',' tparam    { $$ = add($1, $3); }
    ;

tparam
    : ID                        { $$ = mk(N_TPARAM, $1); }
    | ID EXTENDS type           { $$ = mk1(N_TPARAM, $1, $3); }
    ;

/* ================= tipos ================= */

type
    : type_base                 { $$ = $1; }
    | type_base QT              { $$ = $1; $$->flag = 1; }
    | type FUNCTION '(' ftype_params ')'      { $$ = mk2(N_FTYPE, NULL, $1, $4); }
    | type FUNCTION '(' ftype_params ')' QT   { $$ = mk2(N_FTYPE, NULL, $1, $4); $$->flag = 1; }
    | RLP rtype_fields ')'      { $$ = $2; }
    | RLP rtype_fields ')' QT   { $$ = $2; $$->flag = 1; }
    ;

type_base
    : ID                        { $$ = mk(N_TYPE, $1); }
    | ID TLT type_list '>'      { $$ = junta(mk(N_TYPE, $1), $3); }
    | VOID                      { $$ = mk(N_TYPE, "void"); }
    | FUNCTION                  { $$ = mk(N_TYPE, "Function"); }
    ;

type_list
    : type                      { $$ = add(mk(N_TYPES, NULL), $1); }
    | type_list ',' type        { $$ = add($1, $3); }
    ;

ftype_params
    : %empty                    { $$ = mk(N_TYPES, NULL); }
    | ftype_plist               { $$ = $1; }
    | ftype_plist ','           { $$ = $1; }
    | ftype_plist ',' '{' ftype_plist '}'   { $$ = junta($1, $4); }
    | ftype_plist ',' '[' ftype_plist ']'   { $$ = junta($1, $4); }
    | '{' ftype_plist '}'       { $$ = $2; }
    | '[' ftype_plist ']'       { $$ = $2; }
    ;

ftype_plist
    : ftype_param               { $$ = add(mk(N_TYPES, NULL), $1); }
    | ftype_plist ',' ftype_param { $$ = add($1, $3); }
    ;

ftype_param
    : type                      { $$ = $1; }
    | type ID                   { $$ = $1; }
    | REQUIRED type ID          { $$ = $2; }
    ;

rtype_fields
    : rtype_field               { $$ = add(mk(N_RTYPE, NULL), $1); }
    | rtype_fields ',' rtype_field { $$ = add($1, $3); }
    | rtype_fields ','          { $$ = $1; }
    | '{' rtype_fields '}'      { $$ = $2; }
    | rtype_fields ',' '{' rtype_fields '}'  { $$ = junta($1, $4); }
    ;

rtype_field
    : type                      { $$ = $1; }
    | type ID                   { $$ = $1; }
    ;

/* ================= parâmetros ================= */

params
    : %empty                    { $$ = mk(N_PARAMS, NULL); }
    | plist                     { $$ = $1; }
    | plist ','                 { $$ = $1; }
    | plist ',' '[' oparam_list ']'        { $$ = junta($1, com_tipo_param($4, P_OPCIONAL)); }
    | plist ',' '[' oparam_list ',' ']'    { $$ = junta($1, com_tipo_param($4, P_OPCIONAL)); }
    | plist ',' '{' nparam_list '}'        { $$ = junta($1, com_tipo_param($4, P_NOMEADO)); }
    | plist ',' '{' nparam_list ',' '}'    { $$ = junta($1, com_tipo_param($4, P_NOMEADO)); }
    | '[' oparam_list ']'                  { $$ = com_tipo_param($2, P_OPCIONAL); }
    | '[' oparam_list ',' ']'              { $$ = com_tipo_param($2, P_OPCIONAL); }
    | '{' nparam_list '}'                  { $$ = com_tipo_param($2, P_NOMEADO); }
    | '{' nparam_list ',' '}'              { $$ = com_tipo_param($2, P_NOMEADO); }
    ;

plist
    : param                     { $$ = add(mk(N_PARAMS, NULL), $1); }
    | plist ',' param           { $$ = add($1, $3); }
    ;

param
    : ID                        { $$ = param(P_POSICIONAL, NULL, $1, PP_NORMAL); }
    | type ID                   { $$ = param(P_POSICIONAL, $1, $2, PP_NORMAL); }
    | FINAL ID                  { $$ = param(P_POSICIONAL, NULL, $2, PP_NORMAL); }
    | FINAL type ID             { $$ = param(P_POSICIONAL, $2, $3, PP_NORMAL); }
    | VAR ID                    { $$ = param(P_POSICIONAL, NULL, $2, PP_NORMAL); }
    | COVARIANT type ID         { $$ = param(P_POSICIONAL, $2, $3, PP_NORMAL); }
    | THIS '.' ID               { $$ = param(P_POSICIONAL, NULL, $3, PP_THIS); }
    | type THIS '.' ID          { $$ = param(P_POSICIONAL, $1, $4, PP_THIS); }
    | SUPER '.' ID              { $$ = param(P_POSICIONAL, NULL, $3, PP_SUPER); }
    | type SUPER '.' ID         { $$ = param(P_POSICIONAL, $1, $4, PP_SUPER); }
    | type ID '(' ftype_params ')'  { $$ = param(P_POSICIONAL, mk2(N_FTYPE, NULL, $1, $4), $2, PP_NORMAL); }
    ;

oparam_list
    : oparam                    { $$ = add(mk(N_PARAMS, NULL), $1); }
    | oparam_list ',' oparam    { $$ = add($1, $3); }
    ;

oparam
    : param                     { $$ = $1; }
    | param '=' expr            { $$ = $1; $$->c[1] = $3; }
    ;

nparam_list
    : nparam                    { $$ = add(mk(N_PARAMS, NULL), $1); }
    | nparam_list ',' nparam    { $$ = add($1, $3); }
    ;

nparam
    : oparam                    { $$ = $1; $$->flag = P_NOMEADO; }
    | REQUIRED param            { $$ = $2; $$->flag = P_NOMEADO_REQ; }
    ;

/* ================= classes ================= */

class_decl
    : class_mods CLASS ID tparams_opt extends_opt with_opt impl_opt '{' members '}' {
          $$ = mk4(N_CLASS, $3, $5, $7, $6, $9); add($$, $4); $$->flag = $1 ? $1->flag : 0; }
    | MIXIN ID tparams_opt impl_opt '{' members '}' {
          $$ = mk4(N_CLASS, $2, NULL, $4, NULL, $6); add($$, $3); $$->flag = C_MIXIN; }
    | MIXIN ID tparams_opt ON type_list impl_opt '{' members '}' {
          $$ = mk4(N_CLASS, $2, NULL, $6, NULL, $8); add($$, $3); $$->flag = C_MIXIN; }
    ;

class_mods
    : %empty                    { $$ = NULL; }
    | class_mods ABSTRACT       { $$ = $1 ? $1 : mk(N_EMPTY, NULL); $$->flag |= C_ABSTRACT; }
    | class_mods SEALED         { $$ = $1 ? $1 : mk(N_EMPTY, NULL); $$->flag |= C_SEALED | C_ABSTRACT; }
    ;

extends_opt
    : %empty                    { $$ = NULL; }
    | EXTENDS type              { $$ = $2; }
    ;

with_opt
    : %empty                    { $$ = NULL; }
    | WITH type_list            { $$ = $2; }
    ;

impl_opt
    : %empty                    { $$ = NULL; }
    | IMPLEMENTS type_list      { $$ = $2; }
    ;

members
    : %empty                    { $$ = mk(N_BLOCK, NULL); }
    | members member            { $$ = $2 ? add($1, $2) : $1; }
    ;

mods
    : %empty                    { $$ = mk(N_EMPTY, NULL); }
    | mods STATIC               { $$ = $1; $$->flag |= D_STATIC; }
    | mods LATE                 { $$ = $1; $$->flag |= D_LATE; }
    | mods COVARIANT            { $$ = $1; }
    ;

member
    : field_decl ';'            { $$ = $1; }
    | mods type ID tparams_opt '(' params ')' fbody {
          $$ = func($2, $3, $4, $6, $8->c[0], $8->flag | ($1->flag & D_STATIC ? F_STATIC : 0)); }
    | mods type GET ID fbody    {
          $$ = func($2, $4, NULL, mk(N_PARAMS, NULL), $5->c[0], $5->flag | F_GETTER | ($1->flag & D_STATIC ? F_STATIC : 0)); }
    | mods GET ID fbody         {
          $$ = func(NULL, $3, NULL, mk(N_PARAMS, NULL), $4->c[0], $4->flag | F_GETTER | ($1->flag & D_STATIC ? F_STATIC : 0)); }
    | mods type SET ID '(' params ')' fbody {
          $$ = func($2, $4, NULL, $6, $8->c[0], $8->flag | F_SETTER | ($1->flag & D_STATIC ? F_STATIC : 0)); }
    | mods SET ID '(' params ')' fbody {
          $$ = func(NULL, $3, NULL, $5, $7->c[0], $7->flag | F_SETTER | ($1->flag & D_STATIC ? F_STATIC : 0)); }
    | mods type OPERATOR '[' ']' '(' params ')' fbody {
          $$ = func($2, "[]", NULL, $7, $9->c[0], $9->flag | F_OPERATOR); }
    | mods type OPERATOR '[' ']' '=' '(' params ')' fbody {
          $$ = func($2, "[]=", NULL, $8, $10->c[0], $10->flag | F_OPERATOR); }
    | mods type OPERATOR '+' '(' params ')' fbody { $$ = func($2, "+", NULL, $6, $8->c[0], $8->flag | F_OPERATOR); }
    | mods type OPERATOR '-' '(' params ')' fbody { $$ = func($2, "-", NULL, $6, $8->c[0], $8->flag | F_OPERATOR); }
    | mods type OPERATOR '*' '(' params ')' fbody { $$ = func($2, "*", NULL, $6, $8->c[0], $8->flag | F_OPERATOR); }
    | mods type OPERATOR '/' '(' params ')' fbody { $$ = func($2, "/", NULL, $6, $8->c[0], $8->flag | F_OPERATOR); }
    | mods type OPERATOR '%' '(' params ')' fbody { $$ = func($2, "%", NULL, $6, $8->c[0], $8->flag | F_OPERATOR); }
    | mods type OPERATOR IDIV '(' params ')' fbody { $$ = func($2, "~/", NULL, $6, $8->c[0], $8->flag | F_OPERATOR); }
    | mods type OPERATOR EQ '(' params ')' fbody { $$ = func($2, "==", NULL, $6, $8->c[0], $8->flag | F_OPERATOR); }
    | mods type OPERATOR '<' '(' params ')' fbody { $$ = func($2, "<", NULL, $6, $8->c[0], $8->flag | F_OPERATOR); }
    | mods type OPERATOR '>' '(' params ')' fbody { $$ = func($2, ">", NULL, $6, $8->c[0], $8->flag | F_OPERATOR); }
    | mods type OPERATOR LE '(' params ')' fbody { $$ = func($2, "<=", NULL, $6, $8->c[0], $8->flag | F_OPERATOR); }
    | mods type OPERATOR GE '(' params ')' fbody { $$ = func($2, ">=", NULL, $6, $8->c[0], $8->flag | F_OPERATOR); }
    | mods type OPERATOR '~' '(' params ')' fbody { $$ = func($2, "~", NULL, $6, $8->c[0], $8->flag | F_OPERATOR); }
    | ctor                      { $$ = $1; }
    | ';'                       { $$ = NULL; }
    ;

field_decl
    : mods VAR declarators          { $$ = decl($1->flag | D_VAR, NULL, $3); }
    | mods FINAL declarators        { $$ = decl($1->flag | D_FINAL, NULL, $3); }
    | mods FINAL type declarators   { $$ = decl($1->flag | D_FINAL, $3, $4); }
    | mods CONST declarators        { $$ = decl($1->flag | D_CONST, NULL, $3); }
    | mods CONST type declarators   { $$ = decl($1->flag | D_CONST, $3, $4); }
    | mods type declarators         { $$ = decl($1->flag, $2, $3); }
    ;

ctor
    : mods ctor_head '(' params ')' inits_opt ctor_body {
          $$ = $2; add($$, $4); add($$, $6); add($$, $7 ? $7->c[0] : NULL);
          if ($7) $$->flag |= $7->flag; }
    ;

ctor_head
    : ID                        { $$ = mk(N_CTOR, $1); }
    | ID '.' ID                 { $$ = mk(N_CTOR, $1); $$->s2 = strdup($3); }
    | CONST ID                  { $$ = mk(N_CTOR, $2); $$->flag = F_CONST; }
    | CONST ID '.' ID           { $$ = mk(N_CTOR, $2); $$->s2 = strdup($4); $$->flag = F_CONST; }
    | FACTORY ID                { $$ = mk(N_CTOR, $2); $$->flag = F_FACTORY; }
    | FACTORY ID '.' ID         { $$ = mk(N_CTOR, $2); $$->s2 = strdup($4); $$->flag = F_FACTORY; }
    ;

inits_opt
    : %empty                    { $$ = NULL; }
    | ':' inits                 { $$ = $2; }
    ;

inits
    : init                      { $$ = add(mk(N_INITS, NULL), $1); }
    | inits ',' init            { $$ = add($1, $3); }
    ;

init
    : ID '=' cexpr              { $$ = mk1(N_INIT_FIELD, $1, $3); }
    | THIS '.' ID '=' cexpr     { $$ = mk1(N_INIT_FIELD, $3, $5); }
    | SUPER '(' args ')'        { $$ = mk1(N_INIT_SUPER, NULL, $3); }
    | SUPER '.' ID '(' args ')' { $$ = mk1(N_INIT_SUPER, $3, $5); }
    | THIS '(' args ')'         { $$ = mk1(N_INIT_THIS, NULL, $3); }
    | THIS '.' ID '(' args ')'  { $$ = mk1(N_INIT_THIS, $3, $5); }
    | ASSERT '(' args ')'       { $$ = mk1(N_INIT_ASSERT, NULL, $3); }
    ;

ctor_body
    : ';'                       { $$ = NULL; }
    | block                     { $$ = corpo(0, $1); }
    | ARROW expr ';'            { $$ = corpo(F_ARROW, $2); }
    ;

enum_decl
    : ENUM ID impl_opt '{' enum_vals enum_members '}' { $$ = mk3(N_ENUM, $2, $5, $6, $3); }
    ;

enum_vals
    : enum_val                  { $$ = add(mk(N_BLOCK, NULL), $1); }
    | enum_vals ',' enum_val    { $$ = add($1, $3); }
    ;

enum_val
    : ID                        { $$ = mk(N_ENUMVAL, $1); }
    | ID '(' args ')'           { $$ = mk1(N_ENUMVAL, $1, $3); }
    ;

enum_members
    : %empty                    { $$ = mk(N_BLOCK, NULL); }
    | ','                       { $$ = mk(N_BLOCK, NULL); }
    | ';' members               { $$ = $2; }
    | ',' ';' members           { $$ = $3; }
    ;

extension_decl
    : EXTENSION ID ON type '{' members '}'  { $$ = mk2(N_EXTENSION, $2, $4, $6); }
    ;

/* ================= comandos ================= */

block
    : '{' stmts '}'             { $$ = $2; }
    ;

stmts
    : %empty                    { $$ = mk(N_BLOCK, NULL); }
    | stmts stmt                { $$ = add($1, $2); }
    ;

stmt
    : block                     { $$ = $1; }
    | local_decl ';'            { $$ = $1; }
    | local_func                { $$ = $1; }
    | expr ';'                  { $$ = mk1(N_EXPRSTMT, NULL, $1); }
    | ';'                       { $$ = mk(N_EMPTY, NULL); }
    | IF '(' expr ')' stmt %prec SEM_ELSE           { $$ = mk3(N_IF, NULL, $3, $5, NULL); }
    | IF '(' expr ')' stmt ELSE stmt                { $$ = mk3(N_IF, NULL, $3, $5, $7); }
    | IF '(' expr CASE pattern guard_opt ')' stmt %prec SEM_ELSE {
          $$ = mk5(N_IFCASE, NULL, $3, $5, $6, $8, NULL); }
    | IF '(' expr CASE pattern guard_opt ')' stmt ELSE stmt {
          $$ = mk5(N_IFCASE, NULL, $3, $5, $6, $8, $10); }
    | WHILE '(' expr ')' stmt   { $$ = mk2(N_WHILE, NULL, $3, $5); }
    | DO stmt WHILE '(' expr ')' ';'  { $$ = mk2(N_DOWHILE, NULL, $2, $5); }
    | FOR '(' for_init ';' opt_expr ';' for_upd_opt ')' stmt { $$ = mk4(N_FOR, NULL, $3, $5, $7, $9); }
    | FOR '(' for_in_var IN expr ')' stmt           { $$ = mk3(N_FORIN, NULL, $3, $5, $7); }
    | AWAIT FOR '(' for_in_var IN expr ')' stmt     { $$ = mk3(N_FORIN, NULL, $4, $6, $8); $$->flag = 1; }
    | SWITCH '(' expr ')' '{' cases '}'             { $$ = junta(mk1(N_SWITCH, NULL, $3), $6); }
    | BREAK ';'                 { $$ = mk(N_BREAK, NULL); }
    | BREAK ID ';'              { $$ = mk(N_BREAK, $2); }
    | CONTINUE ';'              { $$ = mk(N_CONTINUE, NULL); }
    | CONTINUE ID ';'           { $$ = mk(N_CONTINUE, $2); }
    | RETURN ';'                { $$ = mk(N_RETURN, NULL); }
    | RETURN expr ';'           { $$ = mk1(N_RETURN, NULL, $2); }
    | TRY block catch_parts finally_opt { $$ = mk3(N_TRY, NULL, $2, $3, $4); }
    | TRY block FINALLY block   { $$ = mk3(N_TRY, NULL, $2, mk(N_BLOCK, NULL), $4); }
    | RETHROW ';'               { $$ = mk(N_RETHROW, NULL); }
    | YIELD expr ';'            { $$ = mk1(N_YIELD, NULL, $2); }
    | YIELD '*' expr ';'        { $$ = mk1(N_YIELD, NULL, $3); $$->flag = 1; }
    | LABEL stmt                { $$ = mk1(N_LABELED, $1, $2); }
    | ASSERT '(' args ')' ';'   { $$ = mk1(N_ASSERT, NULL, $3); }
    ;

local_decl
    : VAR declarators               { $$ = decl(D_VAR, NULL, $2); }
    | FINAL declarators             { $$ = decl(D_FINAL, NULL, $2); }
    | FINAL type declarators        { $$ = decl(D_FINAL, $2, $3); }
    | CONST declarators             { $$ = decl(D_CONST, NULL, $2); }
    | CONST type declarators        { $$ = decl(D_CONST, $2, $3); }
    | LATE VAR declarators          { $$ = decl(D_LATE | D_VAR, NULL, $3); }
    | LATE FINAL declarators        { $$ = decl(D_LATE | D_FINAL, NULL, $3); }
    | LATE FINAL type declarators   { $$ = decl(D_LATE | D_FINAL, $3, $4); }
    | LATE type declarators         { $$ = decl(D_LATE, $2, $3); }
    | type declarators              { $$ = decl(0, $1, $2); }
    | VAR '(' pfields_opt ')' '=' expr     { $$ = mk2(N_PATDECL, NULL, $3, $6); }
    | FINAL '(' pfields_opt ')' '=' expr   { $$ = mk2(N_PATDECL, NULL, $3, $6); }
    | VAR '[' lpat_items ']' '=' expr      { $$ = mk2(N_PATDECL, NULL, $3, $6); }
    | FINAL '[' lpat_items ']' '=' expr    { $$ = mk2(N_PATDECL, NULL, $3, $6); }
    ;

declarators
    : declarator                { $$ = add(mk(N_DECLS, NULL), $1); }
    | declarators ',' declarator { $$ = add($1, $3); }
    ;

declarator
    : ID                        { $$ = mk2(N_VARDECL, $1, NULL, NULL); }
    | ID '=' expr               { $$ = mk2(N_VARDECL, $1, NULL, $3); }
    ;

local_func
    : type ID tparams_opt '(' params ')' fbody   { $$ = func($1, $2, $3, $5, $7->c[0], $7->flag); }
    ;

for_init
    : %empty                    { $$ = NULL; }
    | local_decl                { $$ = $1; }
    | expr_list                 { $$ = $1; }
    ;

opt_expr
    : %empty                    { $$ = NULL; }
    | expr                      { $$ = $1; }
    ;

for_upd_opt
    : %empty                    { $$ = NULL; }
    | expr_list                 { $$ = $1; }
    ;

expr_list
    : expr                      { $$ = add(mk(N_BLOCK, NULL), mk1(N_EXPRSTMT, NULL, $1)); }
    | expr_list ',' expr        { $$ = add($1, mk1(N_EXPRSTMT, NULL, $3)); }
    ;

for_in_var
    : VAR ID                    { $$ = mk1(N_FORVAR, $2, NULL); }
    | FINAL ID                  { $$ = mk1(N_FORVAR, $2, NULL); }
    | type ID                   { $$ = mk1(N_FORVAR, $2, $1); }
    | FINAL type ID             { $$ = mk1(N_FORVAR, $3, $2); }
    | ID                        { $$ = mk1(N_FORVAR, $1, NULL); $$->flag = 1; }
    | VAR '(' pfields_opt ')'   { $$ = $3; }
    | FINAL '(' pfields_opt ')' { $$ = $3; }
    | FINAL ID '(' pfields_opt ')'  { $$ = $4; $$->k = P_OBJECT; $$->s = strdup($2); }
    | VAR ID '(' pfields_opt ')'    { $$ = $4; $$->k = P_OBJECT; $$->s = strdup($2); }
    ;

catch_parts
    : catch_part                { $$ = add(mk(N_BLOCK, NULL), $1); }
    | catch_parts catch_part    { $$ = add($1, $2); }
    ;

catch_part
    : ON type block                             { $$ = mk2(N_CATCH, NULL, $2, $3); }
    | ON type CATCH '(' ID ')' block            { $$ = mk2(N_CATCH, $5, $2, $7); }
    | ON type CATCH '(' ID ',' ID ')' block     { $$ = mk2(N_CATCH, $5, $2, $9); $$->s2 = strdup($7); }
    | CATCH '(' ID ')' block                    { $$ = mk2(N_CATCH, $3, NULL, $5); }
    | CATCH '(' ID ',' ID ')' block             { $$ = mk2(N_CATCH, $3, NULL, $7); $$->s2 = strdup($5); }
    ;

finally_opt
    : %empty                    { $$ = NULL; }
    | FINALLY block             { $$ = $2; }
    ;

cases
    : %empty                    { $$ = mk(N_BLOCK, NULL); }
    | cases case_clause         { $$ = add($1, $2); }
    ;

case_clause
    : CASE pattern guard_opt CASE_COLON stmts   { $$ = mk3(N_CASE, NULL, $2, $3, $5); }
    | DEFAULT CASE_COLON stmts                  { $$ = mk1(N_DEFAULT, NULL, $3); }
    ;

guard_opt
    : %empty                    { $$ = NULL; }
    | WHEN expr                 { $$ = $2; }
    ;

/* ================= expressões ================= */

expr
    : cascade                   { $$ = $1; }
    | postfix '=' expr          { $$ = mk2(N_ASSIGN, "=", $1, $3); }
    | postfix COMPOUND expr     { $$ = mk2(N_ASSIGN, $2, $1, $3); }
    | THROW expr                { $$ = mk1(N_THROW, NULL, $2); }
    ;

cascade
    : cexpr                     { $$ = $1; }
    | cascade DOTDOT csec       {
          if ($1->k == N_CASCADE) $$ = add($1, $3);
          else $$ = mk2(N_CASCADE, NULL, $1, $3); }
    | cascade QDOTDOT csec      {
          if ($1->k == N_CASCADE) $$ = add($1, $3);
          else { $$ = mk2(N_CASCADE, NULL, $1, $3); $$->flag = 1; } }
    ;

csec
    : cchain                    { $$ = $1; }
    | cchain '=' cexpr          { $$ = mk2(N_ASSIGN, "=", $1, $3); }
    | cchain COMPOUND cexpr     { $$ = mk2(N_ASSIGN, $2, $1, $3); }
    ;

cchain
    : ID                        { $$ = mk1(N_MEMBER, $1, mk(N_CSELF, NULL)); }
    | '[' expr ']'              { $$ = mk2(N_INDEX, NULL, mk(N_CSELF, NULL), $2); }
    | cchain '.' ID             { $$ = mk1(N_MEMBER, $3, $1); }
    | cchain QDOT ID            { $$ = mk1(N_MEMBER, $3, $1); $$->flag = 1; }
    | cchain '(' args ')'       { $$ = mk2(N_CALL, NULL, $1, $3); }
    | cchain '[' expr ']'       { $$ = mk2(N_INDEX, NULL, $1, $3); }
    ;

cexpr
    : cexpr '?' cexpr ':' cexpr { $$ = mk3(N_TERNARY, NULL, $1, $3, $5); }
    | cexpr QQ cexpr            { $$ = mk2(N_BINOP, "??", $1, $3); }
    | cexpr OR cexpr            { $$ = mk2(N_BINOP, "||", $1, $3); }
    | cexpr AND cexpr           { $$ = mk2(N_BINOP, "&&", $1, $3); }
    | cexpr EQ cexpr            { $$ = mk2(N_BINOP, "==", $1, $3); }
    | cexpr NE cexpr            { $$ = mk2(N_BINOP, "!=", $1, $3); }
    | cexpr '<' cexpr           { $$ = mk2(N_BINOP, "<", $1, $3); }
    | cexpr '>' cexpr           { $$ = mk2(N_BINOP, ">", $1, $3); }
    | cexpr LE cexpr            { $$ = mk2(N_BINOP, "<=", $1, $3); }
    | cexpr GE cexpr            { $$ = mk2(N_BINOP, ">=", $1, $3); }
    | cexpr IS type             { $$ = mk2(N_IS, NULL, $1, $3); }
    | cexpr IS '!' type         { $$ = mk2(N_IS, NULL, $1, $4); $$->flag = 1; }
    | cexpr AS type             { $$ = mk2(N_AS, NULL, $1, $3); }
    | cexpr '|' cexpr           { $$ = mk2(N_BINOP, "|", $1, $3); }
    | cexpr '^' cexpr           { $$ = mk2(N_BINOP, "^", $1, $3); }
    | cexpr '&' cexpr           { $$ = mk2(N_BINOP, "&", $1, $3); }
    | cexpr SHL cexpr           { $$ = mk2(N_BINOP, "<<", $1, $3); }
    | cexpr SHR cexpr           { $$ = mk2(N_BINOP, ">>", $1, $3); }
    | cexpr USHR cexpr          { $$ = mk2(N_BINOP, ">>>", $1, $3); }
    | cexpr '+' cexpr           { $$ = mk2(N_BINOP, "+", $1, $3); }
    | cexpr '-' cexpr           { $$ = mk2(N_BINOP, "-", $1, $3); }
    | cexpr '*' cexpr           { $$ = mk2(N_BINOP, "*", $1, $3); }
    | cexpr '/' cexpr           { $$ = mk2(N_BINOP, "/", $1, $3); }
    | cexpr '%' cexpr           { $$ = mk2(N_BINOP, "%", $1, $3); }
    | cexpr IDIV cexpr          { $$ = mk2(N_BINOP, "~/", $1, $3); }
    | '-' cexpr %prec UNARIO    { $$ = mk1(N_UNOP, "-", $2); }
    | '!' cexpr                 { $$ = mk1(N_UNOP, "!", $2); }
    | '~' cexpr                 { $$ = mk1(N_UNOP, "~", $2); }
    | AWAIT cexpr               { $$ = mk1(N_UNOP, "await", $2); }
    | INC postfix               { $$ = mk1(N_PREINC, "++", $2); }
    | DEC postfix               { $$ = mk1(N_PREINC, "--", $2); }
    | postfix INC %prec POSFIXO { $$ = mk1(N_POSTINC, "++", $1); }
    | postfix DEC %prec POSFIXO { $$ = mk1(N_POSTINC, "--", $1); }
    | postfix                   { $$ = $1; }
    ;

postfix
    : primary                   { $$ = $1; }
    | postfix '.' ID            { $$ = mk1(N_MEMBER, $3, $1); }
    | postfix QDOT ID           { $$ = mk1(N_MEMBER, $3, $1); $$->flag = 1; }
    | postfix '(' args ')'      { $$ = mk2(N_CALL, NULL, $1, $3); }
    | postfix '[' expr ']'      { $$ = mk2(N_INDEX, NULL, $1, $3); }
    | postfix QDOT '[' expr ']' { $$ = mk2(N_INDEX, NULL, $1, $4); $$->flag = 1; }
    | postfix '!'               { $$ = mk1(N_NOTNULL, NULL, $1); }
    | postfix TLT type_list '>' { $$ = mk2(N_TYPEINST, NULL, $1, $3); }
    ;

primary
    : ID                        { $$ = mk(N_ID, $1); }
    | THIS                      { $$ = mk(N_THIS, NULL); }
    | SUPER                     { $$ = mk(N_SUPER, NULL); }
    | INT_LIT                   { $$ = mk(N_INT, $1); }
    | DBL_LIT                   { $$ = mk(N_DOUBLE, $1); }
    | strings                   { $$ = $1; }
    | TRUE                      { $$ = mk(N_BOOL, "True"); }
    | FALSE                     { $$ = mk(N_BOOL, "False"); }
    | NUL                       { $$ = mk(N_NULL, NULL); }
    | '(' expr ')'              { $$ = $2; }
    | '(' expr ',' ')'          { $$ = add(mk(N_RECORD, NULL), $2); }
    | '(' expr ',' rec_items ')'        { $$ = junta(add(mk(N_RECORD, NULL), $2), $4); }
    | '(' expr ',' rec_items ',' ')'    { $$ = junta(add(mk(N_RECORD, NULL), $2), $4); }
    | '(' ID ':' expr ')'               { $$ = add(mk(N_RECORD, NULL), mk1(N_NAMEDARG, $2, $4)); }
    | '(' ID ':' expr ',' ')'           { $$ = add(mk(N_RECORD, NULL), mk1(N_NAMEDARG, $2, $4)); }
    | '(' ID ':' expr ',' rec_items ')'     { $$ = junta(add(mk(N_RECORD, NULL), mk1(N_NAMEDARG, $2, $4)), $6); }
    | '(' ID ':' expr ',' rec_items ',' ')' { $$ = junta(add(mk(N_RECORD, NULL), mk1(N_NAMEDARG, $2, $4)), $6); }
    | '[' elems_opt ']'         { $$ = $2; $$->k = N_LIST; }
    | TLT type_list '>' '[' elems_opt ']'   { $$ = $5; $$->k = N_LIST; }
    | LBL elems_opt '}'         { $$ = $2; $$->k = N_BRACE; }
    | TLT type_list '>' LBL elems_opt '}'   { $$ = $5; $$->k = N_BRACE; $$->flag2 = $2->n; }
    | CONST_E postfix           { $$ = mk1(N_CONST, NULL, $2); }
    | lambda                    { $$ = $1; }
    | SWITCH_E '(' expr ')' '{' arms '}'    { $$ = junta(mk1(N_SWITCHE, NULL, $3), $6); }
    ;

strings
    : STRING                    { $$ = mk(N_STRING, $1); }
    | strings STRING            {
          if ($1->k == N_STRING) $$ = add(mk(N_STRCAT, NULL), $1); else $$ = $1;
          add($$, mk(N_STRING, $2)); }
    ;

rec_items
    : rec_item                  { $$ = add(mk(N_BLOCK, NULL), $1); }
    | rec_items ',' rec_item    { $$ = add($1, $3); }
    ;

rec_item
    : expr                      { $$ = $1; }
    | ID ':' expr               { $$ = mk1(N_NAMEDARG, $1, $3); }
    ;

elems_opt
    : %empty                    { $$ = mk(N_LIST, NULL); }
    | elems                     { $$ = $1; }
    | elems ','                 { $$ = $1; }
    ;

elems
    : elem                      { $$ = add(mk(N_LIST, NULL), $1); }
    | elems ',' elem            { $$ = add($1, $3); }
    ;

elem
    : expr                      { $$ = $1; }
    | expr ':' expr             { $$ = mk2(N_PAIR, NULL, $1, $3); }
    | SPREAD expr               { $$ = mk1(N_SPREAD, NULL, $2); }
    | QSPREAD expr              { $$ = mk1(N_SPREAD, NULL, $2); $$->flag = 1; }
    | IF '(' expr ')' elem %prec SEM_ELSE   { $$ = mk3(N_CIF, NULL, $3, $5, NULL); }
    | IF '(' expr ')' elem ELSE elem        { $$ = mk3(N_CIF, NULL, $3, $5, $7); }
    | FOR '(' for_in_var IN expr ')' elem   { $$ = mk3(N_CFOR, NULL, $3, $5, $7); }
    | FOR '(' for_init ';' opt_expr ';' for_upd_opt ')' elem {
          $$ = mk3(N_CFOR, NULL, $3, $5, $9); add($$, $7); $$->flag = 1; }
    ;

args
    : %empty                    { $$ = mk(N_ARGS, NULL); }
    | arglist                   { $$ = $1; }
    | arglist ','               { $$ = $1; }
    ;

arglist
    : arg                       { $$ = add(mk(N_ARGS, NULL), $1); }
    | arglist ',' arg           { $$ = add($1, $3); }
    ;

arg
    : expr                      { $$ = $1; }
    | ID ':' expr               { $$ = mk1(N_NAMEDARG, $1, $3); }
    ;

lambda
    : LLP params ')' lbody      { $$ = mk2(N_LAMBDA, NULL, $2, $4->c[0]); $$->flag = $4->flag; }
    ;

lbody
    : ARROW expr %prec ARROW    { $$ = corpo(F_ARROW, $2); }
    | block                     { $$ = corpo(0, $1); }
    | ASYNC block               { $$ = corpo(F_ASYNC, $2); }
    | ASYNC ARROW expr %prec ARROW { $$ = corpo(F_ASYNC | F_ARROW, $3); }
    | ASYNC_STAR block          { $$ = corpo(F_ASYNC_STAR, $2); }
    | SYNC_STAR block           { $$ = corpo(F_SYNC_STAR, $2); }
    ;

arms
    : arm                       { $$ = add(mk(N_BLOCK, NULL), $1); }
    | arms ',' arm              { $$ = add($1, $3); }
    | arms ','                  { $$ = $1; }
    ;

arm
    : pattern guard_opt ARROW expr  { $$ = mk3(N_ARM, NULL, $1, $2, $4); }
    ;

/* ================= padrões ================= */

pattern
    : lor_pat                   { $$ = $1; }
    ;

lor_pat
    : land_pat                  { $$ = $1; }
    | lor_pat OR land_pat       { $$ = mk2(P_OR, NULL, $1, $3); }
    ;

land_pat
    : rel_pat                   { $$ = $1; }
    | land_pat AND rel_pat      { $$ = mk2(P_AND, NULL, $1, $3); }
    ;

rel_pat
    : unary_pat                 { $$ = $1; }
    | EQ pconst                 { $$ = mk1(P_REL, "==", $2); }
    | NE pconst                 { $$ = mk1(P_REL, "!=", $2); }
    | '<' pconst                { $$ = mk1(P_REL, "<", $2); }
    | '>' pconst                { $$ = mk1(P_REL, ">", $2); }
    | LE pconst                 { $$ = mk1(P_REL, "<=", $2); }
    | GE pconst                 { $$ = mk1(P_REL, ">=", $2); }
    ;

unary_pat
    : prim_pat                  { $$ = $1; }
    | prim_pat AS type          { $$ = mk2(P_CAST, NULL, $1, $3); }
    | prim_pat '?'              { $$ = mk1(P_NULLCHECK, NULL, $1); }
    | prim_pat '!'              { $$ = mk1(P_NULLASSERT, NULL, $1); }
    ;

prim_pat
    : pconst                    { $$ = ($1->k == N_ID) ? mk(P_IDENT, $1->s) : mk1(P_CONST, NULL, $1); }
    | type_base ID              { $$ = mk1(P_VAR, $2, $1); }
    | type_base QT ID           { $$ = mk1(P_VAR, $3, $1); }
    | VAR ID                    { $$ = mk1(P_VAR, $2, NULL); }
    | FINAL ID                  { $$ = mk1(P_VAR, $2, NULL); }
    | FINAL type_base ID        { $$ = mk1(P_VAR, $3, $2); }
    | '(' pfields_opt ')'       { $$ = $2; if ($$->n == 1 && !$$->c[0]->s && !$$->s2) $$ = $$->c[0]->c[0]; }
    | '[' lpat_items ']'        { $$ = $2; }
    | '[' ']'                   { $$ = mk(P_LIST, NULL); }
    | LBL map_pat_entries '}'   { $$ = $2; }
    | LBL map_pat_entries ',' '}'   { $$ = $2; }
    | ID '(' pfields_opt ')'    { $$ = $3; $$->k = P_OBJECT; $$->s = strdup($1); }
    | ID TLT type_list '>' '(' pfields_opt ')'  { $$ = $6; $$->k = P_OBJECT; $$->s = strdup($1); }
    ;

pconst
    : INT_LIT                   { $$ = mk(N_INT, $1); }
    | DBL_LIT                   { $$ = mk(N_DOUBLE, $1); }
    | '-' INT_LIT               { $$ = mk1(N_UNOP, "-", mk(N_INT, $2)); }
    | '-' DBL_LIT               { $$ = mk1(N_UNOP, "-", mk(N_DOUBLE, $2)); }
    | strings                   { $$ = $1; }
    | TRUE                      { $$ = mk(N_BOOL, "True"); }
    | FALSE                     { $$ = mk(N_BOOL, "False"); }
    | NUL                       { $$ = mk(N_NULL, NULL); }
    | ID                        { $$ = mk(N_ID, $1); }
    | ID '.' ID                 { $$ = mk1(N_MEMBER, $3, mk(N_ID, $1)); }
    | CONST_E postfix           { $$ = $2; }
    ;

pfields_opt
    : %empty                    { $$ = mk(P_RECORD, NULL); }
    | pfields                   { $$ = $1; }
    | pfields ','               { $$ = $1; $$->s2 = strdup(","); }
    ;

pfields
    : pfield                    { $$ = add(mk(P_RECORD, NULL), $1); }
    | pfields ',' pfield        { $$ = add($1, $3); }
    ;

pfield
    : pattern                   { $$ = mk1(P_FIELD, NULL, $1); }
    | ID ':' pattern            { $$ = mk1(P_FIELD, $1, $3); }
    | ':' pattern               { $$ = mk1(P_FIELD, "", $2); }
    ;

lpat_items
    : lpat_item                 { $$ = add(mk(P_LIST, NULL), $1); }
    | lpat_items ',' lpat_item  { $$ = add($1, $3); }
    ;

lpat_item
    : pattern                   { $$ = $1; }
    | SPREAD                    { $$ = mk(P_REST, NULL); }
    | SPREAD pattern            { $$ = mk1(P_REST, NULL, $2); }
    ;

map_pat_entries
    : map_pat_entry             { $$ = add(mk(P_MAP, NULL), $1); }
    | map_pat_entries ',' map_pat_entry { $$ = add($1, $3); }
    ;

map_pat_entry
    : pconst ':' pattern        { $$ = mk2(P_ENTRY, NULL, $1, $3); }
    ;

%%

void yyerror(const char *msg) {
    fprintf(stderr, "%s:%d: erro sintático: %s\n", arquivo_atual, linha_atual, msg);
    exit(1);
}

const char *nome_token(int t) {
    static char c[4];
    if (t == 0) return "EOF";
    if (t > 0 && t < 256) { snprintf(c, sizeof c, "'%c'", t); return c; }
    return yytname[YYTRANSLATE(t)];
}
