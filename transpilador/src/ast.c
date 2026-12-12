/* ast.c - construção e impressão da AST */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "ast.h"

int linha_atual = 1;
Node *raiz = NULL;

Node *mk(Kind k, const char *s) {
    Node *n = calloc(1, sizeof(Node));
    n->k = k;
    n->s = s ? strdup(s) : NULL;
    n->line = linha_atual;
    return n;
}

Node *add(Node *pai, Node *f) {
    if (pai->n == pai->cap) {
        pai->cap = pai->cap ? pai->cap * 2 : 4;
        pai->c = realloc(pai->c, pai->cap * sizeof(Node *));
    }
    pai->c[pai->n++] = f;
    return pai;
}

Node *mk1(Kind k, const char *s, Node *a) { return add(mk(k, s), a); }
Node *mk2(Kind k, const char *s, Node *a, Node *b) { return add(mk1(k, s, a), b); }
Node *mk3(Kind k, const char *s, Node *a, Node *b, Node *c) { return add(mk2(k, s, a, b), c); }
Node *mk4(Kind k, const char *s, Node *a, Node *b, Node *c, Node *d) { return add(mk3(k, s, a, b, c), d); }
Node *mk5(Kind k, const char *s, Node *a, Node *b, Node *c, Node *d, Node *e) {
    return add(mk4(k, s, a, b, c, d), e);
}

Node *junta(Node *destino, Node *origem) {
    if (origem) for (int i = 0; i < origem->n; i++) add(destino, origem->c[i]);
    return destino;
}

Node *filho(Node *n, int i) { return (n && i < n->n) ? n->c[i] : NULL; }

static const char *nomes[] = {
    "Program", "Typedef", "Func", "Params", "Param", "TypeParams", "TypeParam",
    "Class", "Ctor", "Inits", "InitField", "InitSuper", "InitThis", "InitAssert",
    "Enum", "EnumValue", "Extension", "Field",
    "Type", "FunctionType", "RecordType", "Types",
    "Block", "Decls", "VarDecl", "PatternDecl", "ExprStmt", "Empty",
    "If", "IfCase", "While", "DoWhile", "For", "ForIn", "ForVar",
    "Switch", "Case", "Default", "Break", "Continue", "Return",
    "Try", "Catch", "Rethrow", "Yield", "Labeled", "Assert",
    "Int", "Double", "String", "StringConcat", "Bool", "Null", "Id", "This", "Super",
    "List", "SetOrMap", "Pair", "Spread", "CollectionFor", "CollectionIf", "Record",
    "Lambda", "BinOp", "UnOp", "PreInc", "PostInc", "Assign", "Ternary",
    "Is", "As", "Call", "Args", "NamedArg", "Member", "Index", "NotNull",
    "Cascade", "CascadeSelf", "Throw", "SwitchExpr", "Arm", "TypeInst", "Const",
    "PConst", "PIdent", "PVar", "PWildcard", "PRelational", "POr", "PAnd", "PCast",
    "PNullCheck", "PNullAssert", "PRecord", "PField", "PList", "PRest", "PMap",
    "PEntry", "PObject"
};

const char *nome_kind(Kind k) { return k < N__FIM ? nomes[k] : "?"; }

void ast_print(Node *n, int nivel) {
    for (int i = 0; i < nivel; i++) printf("  ");
    if (!n) { printf("-\n"); return; }
    printf("%s", nome_kind(n->k));
    if (n->s) printf(" %s", n->s);
    if (n->s2) printf(" (%s)", n->s2);
    if (n->flag) printf(" [%#x]", n->flag);
    printf("\n");
    for (int i = 0; i < n->n; i++) ast_print(n->c[i], nivel + 1);
}
