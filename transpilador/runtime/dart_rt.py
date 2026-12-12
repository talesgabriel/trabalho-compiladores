"""dart_rt.py - biblioteca de suporte do código Python gerado pelo dart2py.

O transpilador traduz a sintaxe de Dart para a de Python. Esta biblioteca
cuida da semântica que não tem equivalente direto em Python:

  - print e interpolação mostram os valores como o Dart (true, null, 2.0, [a, b]);
  - ~/ trunca para zero, % nunca é negativo, 1 / 0 vale Infinity;
  - métodos da biblioteca padrão de Dart (length, where, toStringAsFixed...)
    sobre tipos nativos do Python (int, float, str, list, dict);
  - records, enums, Set ordenado, listas de tamanho fixo e constantes;
  - exceções de Dart (FormatException, RangeError, StateError...);
  - Iterable preguiçoso, geradores sync* / async* e Future / async / await.
"""
import asyncio
import builtins
import collections
import decimal
import math
import sys
import time
import traceback
import types as _types

_print = builtins.print

# =============================================================================
# Conversão para texto (toString de Dart)
# =============================================================================


def fmt_double(x):
    if x != x:
        return 'NaN'
    if x in (math.inf, -math.inf):
        return 'Infinity' if x > 0 else '-Infinity'
    if x == 0:
        return '-0.0' if math.copysign(1, x) < 0 else '0.0'
    ax = abs(x)
    d = decimal.Decimal(repr(x))
    sinal, digitos, exp = d.as_tuple()
    digitos = ''.join(map(str, digitos)).rstrip('0') or '0'
    # posição do ponto decimal em relação ao primeiro dígito
    exp10 = len(''.join(map(str, d.as_tuple()[1]))) + d.as_tuple()[2] - 1
    s = '-' if sinal else ''
    if 1e-6 <= ax < 1e21:
        if exp10 >= 0:
            inteira = digitos[:exp10 + 1].ljust(exp10 + 1, '0')
            frac = digitos[exp10 + 1:] or '0'
        else:
            inteira = '0'
            frac = '0' * (-exp10 - 1) + digitos
        return s + inteira + '.' + frac
    mant = digitos[0] + ('.' + digitos[1:] if len(digitos) > 1 else '')
    return s + mant + 'e' + ('+' if exp10 >= 0 else '-') + str(abs(exp10))


def dstr(v):
    """Texto de um valor, como o toString() de Dart."""
    if v is None:
        return 'null'
    if v is True:
        return 'true'
    if v is False:
        return 'false'
    t = type(v)
    if t is str:
        return v
    if t is int:
        return str(v)
    if t is float:
        return fmt_double(v)
    if isinstance(v, DartObject):
        return v.toString()
    if isinstance(v, list):
        return '[' + ', '.join(dstr(x) for x in v) + ']'
    if isinstance(v, dict):
        return '{' + ', '.join(dstr(k) + ': ' + dstr(x) for k, x in v.items()) + '}'
    if isinstance(v, tuple):
        return '(' + ', '.join(dstr(x) for x in v) + ')'
    if isinstance(v, (set, frozenset)):
        return '{' + ', '.join(dstr(x) for x in v) + '}'
    if isinstance(v, BaseException):
        return _texto_excecao(v)
    if isinstance(v, (_types.FunctionType, _types.BuiltinFunctionType, _types.MethodType)):
        return "Closure: (...) => dynamic"
    if isinstance(v, (_types.GeneratorType,)):
        return "Instance of '_SyncStarIterable'"
    return str(v)


def print(*valores):    # noqa: A001 - substitui o print do Python
    _print(*(dstr(v) for v in valores))
    sys.stdout.flush()


# =============================================================================
# Objetos de Dart
# =============================================================================


class DartObject:
    """Base de todas as classes traduzidas (toString, hashCode, runtimeType)."""

    def toString(self):
        return "Instance of '%s'" % type(self).__name__

    def __str__(self):
        return self.toString()

    def __repr__(self):
        return self.toString()

    @property
    def hashCode(self):
        return hash(self)

    @property
    def runtimeType(self):
        nome = type(self).__name__
        targs = self.__dict__.get('_targs')
        tps = getattr(type(self), '_tparams', None)
        if tps:
            targs = targs or {}
            nome += '<' + ', '.join(dstr(targs.get(t, 'dynamic')) for t in tps) + '>'
        return DartType(nome)

    def noSuchMethod(self, inv):
        raise NoSuchMethodError("Class '%s' has no instance method '%s'." % (type(self).__name__, inv))


class DartType(DartObject):
    def __init__(self, nome):
        self.nome = nome

    def toString(self):
        return self.nome

    def __eq__(self, o):
        return isinstance(o, DartType) and o.nome == self.nome

    def __hash__(self):
        return hash(self.nome)


class Late:
    """Campo 'late final x = expr': calculado no primeiro acesso."""

    def __init__(self, fn):
        self.fn = fn
        self.nome = None

    def __set_name__(self, dono, nome):
        self.nome = '_late_' + nome

    def __get__(self, obj, dono=None):
        if obj is None:
            return self
        if self.nome not in obj.__dict__:
            obj.__dict__[self.nome] = self.fn(obj)
        return obj.__dict__[self.nome]

    def __set__(self, obj, valor):
        obj.__dict__[self.nome] = valor


class Record(DartObject):
    """Record de Dart: (1, 'a') ou (nome: 'Ana', idade: 20)."""
    __slots__ = ('_pos', '_nom')

    def __reduce__(self):
        return (_novo_record, (self._pos, self._nom))

    def __init__(self, *pos, **nom):
        object.__setattr__(self, '_pos', pos)
        object.__setattr__(self, '_nom', nom)

    def __getattr__(self, nome):
        nom = object.__getattribute__(self, '_nom')
        if nome in nom:
            return nom[nome]
        if nome.startswith('S_') and nome[2:].isdigit():      # $1, $2 ...
            return object.__getattribute__(self, '_pos')[int(nome[2:]) - 1]
        raise AttributeError(nome)

    def __eq__(self, o):
        return isinstance(o, Record) and self._pos == o._pos and self._nom == o._nom

    def __hash__(self):
        return hash((self._pos, tuple(sorted(self._nom.items()))))

    def __iter__(self):
        return iter(self._pos)

    def __len__(self):
        return len(self._pos)

    def __getitem__(self, i):
        return self._pos[i]

    def toString(self):
        partes = [dstr(x) for x in self._pos] + ['%s: %s' % (k, dstr(v)) for k, v in self._nom.items()]
        return '(' + ', '.join(partes) + ')'

    @property
    def runtimeType(self):
        partes = [_nome_tipo(x) for x in self._pos]
        if self._nom:
            partes.append('{' + ', '.join('%s %s' % (_nome_tipo(v), k) for k, v in self._nom.items()) + '}')
        return DartType('(' + ', '.join(partes) + ')')


def _novo_record(pos, nom):
    return Record(*pos, **nom)


class DartEnum(DartObject):
    """Base dos enums traduzidos."""

    def __init__(self, nome, indice):
        self.name = nome
        self.index = indice

    def toString(self):
        return '%s.%s' % (type(self).__name__, self.name)

    def compareTo(self, o):
        return self.index - o.index


class MapEntry(DartObject):
    __match_args__ = ('key', 'value')

    def __init__(self, key, value):
        self.key = key
        self.value = value

    def toString(self):
        return 'MapEntry(%s: %s)' % (dstr(self.key), dstr(self.value))


# =============================================================================
# Exceções
# =============================================================================


class DartThrowable(Exception, DartObject):
    """Base de exceções e erros: pode ser lançada pelo raise do Python."""

    def __init__(self, *args):
        Exception.__init__(self, *args)

    def __str__(self):
        return self.toString()

    __hash__ = object.__hash__
    __eq__ = object.__eq__


class DartExceptionBase(DartThrowable):
    """Classes que implementam Exception."""


class ErrorBase(DartThrowable):
    """Classes que estendem Error."""

    @property
    def stackTrace(self):
        return StackTrace(self)


class DException(DartExceptionBase):
    """Exception('mensagem') de Dart."""

    def __init__(self, message=None):
        DartExceptionBase.__init__(self)
        self.message = message

    def toString(self):
        return 'Exception' if self.message is None else 'Exception: %s' % dstr(self.message)


class FormatException(DartExceptionBase):
    def __init__(self, message='', source=None, offset=None):
        DartExceptionBase.__init__(self)
        self.message, self.source, self.offset = message, source, offset

    def toString(self):
        s = 'FormatException' + (': %s' % self.message if self.message else '')
        if self.source is not None:
            s += '\n' + dstr(self.source)
        return s


class TimeoutException(DartExceptionBase):
    def __init__(self, message=None, duration=None):
        DartExceptionBase.__init__(self)
        self.message, self.duration = message, duration

    def toString(self):
        return 'TimeoutException' + (': %s' % self.message if self.message else '')


class IntegerDivisionByZeroException(DartExceptionBase):
    def toString(self):
        return 'IntegerDivisionByZeroException'


class Error(ErrorBase):
    def toString(self):
        return "Instance of '%s'" % type(self).__name__


class ArgumentError(ErrorBase):
    def __init__(self, message=None, name=None):
        ErrorBase.__init__(self)
        self.message, self.name, self.invalidValue = message, name, None

    def toString(self):
        return 'Invalid argument(s)' + (': %s' % dstr(self.message) if self.message is not None else '')


class RangeError(ArgumentError):
    def __init__(self, message=None, invalidValue=None, start=None, end=None, name=None):
        ArgumentError.__init__(self, message, name)
        self.invalidValue, self.start, self.end = invalidValue, start, end

    @staticmethod
    def index(indice, obj, name=None):
        n = length(obj)
        e = RangeError('Index out of range: ' + ('index must not be negative: %d' % indice if indice < 0
                       else 'index should be less than %d: %d' % (n, indice)), indice, 0, n - 1, name)
        e._index = True
        return e

    def toString(self):
        if getattr(self, '_index', False):
            return 'RangeError (%s): %s' % (self.name or 'index', self.message)
        return 'RangeError' + (': %s' % dstr(self.message) if self.message is not None else '')


class StateError(ErrorBase):
    def __init__(self, message=''):
        ErrorBase.__init__(self)
        self.message = message

    def toString(self):
        return 'Bad state: %s' % self.message


class UnsupportedError(ErrorBase):
    def __init__(self, message=''):
        ErrorBase.__init__(self)
        self.message = message

    def toString(self):
        return 'Unsupported operation: %s' % self.message


class UnimplementedError(UnsupportedError):
    def toString(self):
        return 'UnimplementedError' + (': %s' % self.message if self.message else '')


class DTypeError(ErrorBase):
    def __init__(self, message=''):
        ErrorBase.__init__(self)
        self.message = message

    def toString(self):
        return self.message or "Instance of 'TypeError'"


class NoSuchMethodError(ErrorBase):
    def __init__(self, message=''):
        ErrorBase.__init__(self)
        self.message = message

    def toString(self):
        return 'NoSuchMethodError: %s' % self.message


class DAssertionError(ErrorBase):
    def __init__(self, message=None):
        ErrorBase.__init__(self)
        self.message = message

    def toString(self):
        return 'Assertion failed' + (': "%s"' % dstr(self.message) if self.message is not None else '')


class ConcurrentModificationError(ErrorBase):
    def toString(self):
        return 'Concurrent modification during iteration.'


class DartThrown(Exception):
    """Envolve um valor qualquer lançado com throw (Dart lança qualquer objeto)."""

    def __init__(self, valor):
        Exception.__init__(self)
        self.valor = valor

    def __str__(self):
        return dstr(self.valor)


def raise_(valor):
    """throw valor: começa um stack trace novo a partir daqui."""
    if isinstance(valor, BaseException):
        raise valor.with_traceback(None)
    raise DartThrown(valor)


def dart_exc(e):
    """Converte a exceção capturada pelo Python no objeto que o Dart veria."""
    if isinstance(e, DartThrown):
        return e.valor
    if isinstance(e, DartThrowable):
        return e
    if isinstance(e, ZeroDivisionError):
        return UnsupportedError('Result of truncating division is Infinity')
    if isinstance(e, IndexError):
        return RangeError(str(e))
    if isinstance(e, AttributeError):
        return NoSuchMethodError(str(e))
    if isinstance(e, TypeError):
        return DTypeError(str(e))
    if isinstance(e, RecursionError):
        return StackOverflowError()
    if isinstance(e, AssertionError):
        return DAssertionError(str(e) or None)
    if isinstance(e, ValueError):
        return FormatException(str(e))
    if isinstance(e, asyncio.TimeoutError):
        return TimeoutException(str(e) or None)
    return e


class StackOverflowError(ErrorBase):
    def toString(self):
        return 'Stack Overflow'


def _texto_excecao(e):
    if isinstance(e, DartThrowable):
        return e.toString()
    d = dart_exc(e)
    if d is e:
        return '%s: %s' % (type(e).__name__, e)
    return dstr(d)


class StackTrace(DartObject):
    def __init__(self, excecao=None):
        self.excecao = excecao

    def toString(self):
        tb = self.excecao.__traceback__ if self.excecao is not None else None
        quadros = traceback.extract_tb(tb) if tb else traceback.extract_stack()[:-1]
        quadros = [q for q in quadros if not q.filename.endswith('dart_rt.py')]
        linhas = []
        for i, q in enumerate(reversed(quadros)):
            linhas.append('#%-6d %s (%s:%d)' % (i, q.name, q.filename, q.lineno))
        return '\n'.join(linhas)

    @staticmethod
    def get_current():
        return StackTrace()


# =============================================================================
# Operações numéricas e de igualdade com a semântica de Dart
# =============================================================================


def idiv(a, b):
    """a ~/ b: divisão inteira truncada em direção ao zero."""
    if not isinstance(a, (int, float)):
        return a // b
    if isinstance(a, int) and isinstance(b, int):
        if b == 0:
            raise UnsupportedError('Result of truncating division is Infinity')
        q = abs(a) // abs(b)
        return q if (a >= 0) == (b >= 0) else -q
    r = a / b if b != 0 else (math.inf if a > 0 else -math.inf if a < 0 else math.nan)
    if r != r or r in (math.inf, -math.inf):
        raise UnsupportedError('Result of truncating division is %s' % fmt_double(r))
    return int(r)


def mod(a, b):
    """a % b de Dart: o resto nunca é negativo."""
    if not isinstance(a, (int, float)):
        return a % b
    if isinstance(a, int) and isinstance(b, int):
        if b == 0:
            raise UnsupportedError('Result of modulo operation is NaN')
        return a % abs(b)
    r = math.fmod(a, b)
    return r + abs(b) if r < 0 else r + 0.0


def div(a, b):
    """a / b de Dart: dividir por zero dá Infinity ou NaN em vez de erro."""
    if not isinstance(a, (int, float)):
        return a / b
    if b == 0:
        if a == 0 or a != a:
            return math.nan
        return math.inf if (a > 0) == (math.copysign(1, b) > 0) else -math.inf
    return a / b


def eq(a, b):
    """== de Dart: listas, mapas e conjuntos comparam identidade."""
    if isinstance(a, (list, dict)) or isinstance(b, (list, dict)):
        return a is b
    if type(a) is bool or type(b) is bool:
        return type(a) is type(b) and a == b
    return a == b


def identical(a, b):
    if a is b:
        return True
    if type(a) in (int, float, bool, str) and type(a) is type(b):
        return a == b
    return False


def nn(v):
    """v! : falha se v for null."""
    if v is None:
        raise DTypeError('Null check operator used on a null value')
    return v


def dbl(v):
    """Converte para double (int -> float) mantendo null."""
    return float(v) if type(v) is int else v


def assert_(cond, msg=None):
    if not cond:
        raise DAssertionError(msg)


def hash_all(*vals):
    return hash(tuple(vals))


def no_match(v):
    raise StateError('No pattern matched the value: %s' % dstr(v))


def rec_shape(v, npos, nomes=()):
    """O valor é um record com npos campos posicionais e esses campos nomeados?"""
    return isinstance(v, Record) and len(v._pos) == npos and set(v._nom) == set(nomes)


def set_attr(obj, nome, valor):
    setattr(obj, nome, valor)
    return valor


def set_item(obj, chave, valor):
    obj[chave] = valor
    return valor


def inc_attr(obj, nome, d, pos=False):
    antes = getattr(obj, nome)
    setattr(obj, nome, antes + d)
    return antes if pos else antes + d


def inc_item(obj, chave, d, pos=False):
    antes = obj[chave]
    obj[chave] = antes + d
    return antes if pos else antes + d


class classproperty:
    def __init__(self, f):
        self.f = f

    def __get__(self, obj, dono):
        return self.f(dono)


double_infinity = math.inf
double_negativeInfinity = -math.inf
double_nan = math.nan
double_maxFinite = sys.float_info.max
double_minPositive = 5e-324


# ---------------- testes de tipo (is) ----------------

_TIPOS = {
    'int': lambda v: type(v) is int,
    'double': lambda v: type(v) is float,
    'num': lambda v: type(v) in (int, float),
    'String': lambda v: type(v) is str,
    'bool': lambda v: type(v) is bool,
    'Null': lambda v: v is None,
    'Object': lambda v: v is not None,
    'dynamic': lambda v: True,
    'Function': lambda v: callable(v) and not isinstance(v, type),
    'List': lambda v: isinstance(v, list),
    'Map': lambda v: isinstance(v, dict),
    'Set': lambda v: isinstance(v, DartSet),
    'Iterable': lambda v: isinstance(v, (list, DartSet, DartIterable)),
    'Record': lambda v: isinstance(v, Record),
    'Exception': lambda v: isinstance(v, DartExceptionBase),
    'Error': lambda v: isinstance(v, ErrorBase),
    'Type': lambda v: isinstance(v, DartType),
    'Future': lambda v: isinstance(v, Future),
    'Stream': lambda v: isinstance(v, Stream),
    'Comparable': lambda v: type(v) in (int, float, str),
}


def com_targs(obj, *tipos):
    """Classe<T>(...): guarda os argumentos de tipo (genéricos reificados)."""
    tps = getattr(type(obj), '_tparams', ())
    obj._targs = {t: (x if isinstance(x, DartType) else DartType(x)) for t, x in zip(tps, tipos)}
    return obj


def targ(obj, nome):
    t = obj.__dict__.get('_targs', {}).get(nome)
    return t if t is not None else DartType('dynamic')


def elem_type(xs):
    t = _nome_tipo(xs)
    return DartType(t[t.index('<') + 1:-1] if '<' in t else 'dynamic')


def is_(v, tipo, anulavel=False):
    if v is None and anulavel:
        return True
    if isinstance(tipo, DartType):
        tipo = tipo.nome
    if isinstance(tipo, str):
        if '<' in tipo:
            base, arg = tipo[:tipo.index('<')], tipo[tipo.index('<') + 1:-1]
            if not is_(v, base):
                return False
            if base in ('List', 'Iterable') and isinstance(v, list):
                el = _nome_tipo(v)
                el = el[el.index('<') + 1:-1]
                return el == arg or arg in ('dynamic', 'Object') or (arg == 'num' and el in ('int', 'double'))
            targs = getattr(v, '__dict__', {}).get('_targs')
            if targs:
                return any(dstr(x) == arg for x in targs.values()) or arg in ('dynamic', 'Object')
            return True
        teste = _TIPOS.get(tipo)
        if teste is None:
            if tipo == 'dynamic':
                return True
            return any(c.__name__ == tipo for c in type(v).__mro__)
        return teste(v)
    if isinstance(tipo, type):
        if issubclass(tipo, DartThrowable) and isinstance(v, BaseException):
            return isinstance(dart_exc(v), tipo)
        return isinstance(v, tipo)
    return True


def _nome_tipo(v):
    if v is None:
        return 'Null'
    t = type(v)
    if t is bool:
        return 'bool'
    if t is int:
        return 'int'
    if t is float:
        return 'double'
    if t is str:
        return 'String'
    if isinstance(v, list):
        tipos = {_nome_tipo(x) for x in v}
        if len(tipos) == 1:
            el = tipos.pop()
        elif tipos and tipos <= {'int', 'double'}:
            el = 'num'
        elif tipos:
            el = 'Object'
        else:
            el = 'dynamic'
        return 'List<%s>' % el
    if isinstance(v, dict):
        return '_Map<dynamic, dynamic>'
    if isinstance(v, DartObject):
        return v.runtimeType.toString()
    if callable(v):
        return 'Function'
    return t.__name__


def runtimeType(v):
    return DartType(_nome_tipo(v))


# =============================================================================
# Coleções
# =============================================================================


class FixedList(list):
    """List.filled(n, v): tamanho fixo."""

    def _erro(self, *a, **k):
        raise UnsupportedError('Cannot add to a fixed-length list')

    append = extend = insert = _erro

    def pop(self, *a):
        raise UnsupportedError('Cannot remove from a fixed-length list')

    remove = clear = pop


class ConstList(list):
    """const [...] e List.unmodifiable: não pode ser alterada."""

    def _erro(self, *a, **k):
        raise UnsupportedError('Cannot add to an unmodifiable list')

    def _erro_mod(self, *a, **k):
        raise UnsupportedError('Cannot modify an unmodifiable list')

    append = extend = insert = _erro
    pop = remove = clear = __setitem__ = __delitem__ = sort = reverse = _erro_mod

    def __hash__(self):
        return id(self)


class ConstMap(dict):
    def _erro(self, *a, **k):
        raise UnsupportedError('Cannot modify unmodifiable map')

    __setitem__ = __delitem__ = pop = clear = update = setdefault = _erro

    def __hash__(self):
        return id(self)


class DartSet(DartObject):
    """Set de Dart: mantém a ordem de inserção."""

    def __init__(self, itens=()):
        self._d = dict.fromkeys(itens)

    def add(self, x):
        if x in self._d:
            return False
        self._d[x] = None
        return True

    def addAll(self, xs):
        for x in xs:
            self._d[x] = None

    def contains(self, x):
        return x in self._d

    def remove(self, x):
        if x in self._d:
            del self._d[x]
            return True
        return False

    def __contains__(self, x):
        return x in self._d

    def __iter__(self):
        return iter(list(self._d))

    def __len__(self):
        return len(self._d)

    @property
    def length(self):
        return len(self._d)

    @property
    def isEmpty(self):
        return not self._d

    @property
    def isNotEmpty(self):
        return bool(self._d)

    def intersection(self, o):
        return DartSet(x for x in self._d if x in o)

    def union(self, o):
        return DartSet(list(self._d) + list(o))

    def difference(self, o):
        return DartSet(x for x in self._d if x not in o)

    def containsAll(self, o):
        return all(x in self._d for x in o)

    def clear(self):
        self._d.clear()

    def toString(self):
        return '{' + ', '.join(dstr(x) for x in self._d) + '}'

    @property
    def runtimeType(self):
        return DartType('_Set<dynamic>')

    def __getattr__(self, nome):          # where, map, toList... de Iterable
        f = _METODOS.get(nome) or _GETTERS.get(nome)
        if f is None:
            raise AttributeError(nome)
        if nome in _GETTERS:
            return f(self)
        return lambda *a, **k: f(self, *a, **k)


class ConstSet(DartSet):
    def add(self, x):
        raise UnsupportedError('Cannot change an unmodifiable set')


class DartIterable(DartObject):
    """Iterable preguiçoso: cada iteração recomeça do início, como em Dart."""

    def __init__(self, fonte):
        self._fonte = fonte          # função sem argumentos que devolve um iterador

    def __iter__(self):
        return iter(self._fonte())

    def toString(self):
        itens = []
        for i, x in enumerate(self):
            if i >= 100:
                itens.append('...')
                break
            itens.append(dstr(x))
        return '(' + ', '.join(itens) + ')'

    def __getattr__(self, nome):
        f = _METODOS.get(nome) or _GETTERS.get(nome)
        if f is None:
            raise AttributeError(nome)
        if nome in _GETTERS:
            return f(self)
        return lambda *a, **k: f(self, *a, **k)


class DartIterator(DartObject):
    def __init__(self, it):
        self._it = iter(it)
        self.current = None

    def moveNext(self):
        try:
            self.current = next(self._it)
            return True
        except StopIteration:
            self.current = None
            return False


def sync_gen(fn):
    """Função sync* : devolve um Iterable que reexecuta o corpo a cada iteração."""
    def envoltorio(*a, **k):
        return DartIterable(lambda: fn(*a, **k))
    envoltorio.__name__ = fn.__name__
    return envoltorio


def const_list(itens):
    chave = ('L',) + tuple(_chave_const(x) for x in itens)
    if chave not in _CONST:
        _CONST[chave] = ConstList(itens)
    return _CONST[chave]


def const_map(pares):
    if isinstance(pares, dict):
        pares = list(pares.items())
    chave = ('M',) + tuple((_chave_const(k), _chave_const(v)) for k, v in pares)
    if chave not in _CONST:
        _CONST[chave] = ConstMap(pares)
    return _CONST[chave]


def const_set(itens):
    chave = ('S',) + tuple(_chave_const(x) for x in itens)
    if chave not in _CONST:
        _CONST[chave] = ConstSet(itens)
    return _CONST[chave]


def const_obj(classe, *a, **k):
    """const Classe(...): objetos constantes iguais são o mesmo objeto."""
    chave = ('O', classe) + tuple(_chave_const(x) for x in a) + tuple(
        (n, _chave_const(v)) for n, v in sorted(k.items()))
    if chave not in _CONST:
        _CONST[chave] = classe(*a, **k)
    return _CONST[chave]


_CONST = {}


def _chave_const(x):
    if isinstance(x, (list, dict, DartObject)):
        return id(x)
    return (type(x), x)


class List(DartObject):
    """Construtores de List: List.filled, List.generate, List.unmodifiable..."""

    @staticmethod
    def filled(n, valor, growable=False):
        return [valor] * n if growable else FixedList([valor] * n)

    @staticmethod
    def generate(n, f, growable=True):
        r = [f(i) for i in range(n)]
        return r if growable else FixedList(r)

    @staticmethod
    def unmodifiable(xs):
        return ConstList(xs)

    @staticmethod
    def of(xs, growable=True):
        return list(xs) if growable else FixedList(xs)

    @staticmethod
    def empty(growable=False):
        return [] if growable else FixedList()

    from_ = of


class Map(DartObject):
    @staticmethod
    def fromEntries(entradas):
        return {e.key: e.value for e in entradas}

    @staticmethod
    def of(m):
        return dict(m)

    @staticmethod
    def unmodifiable(m):
        return ConstMap(m)

    from_ = of


class Set(DartObject):
    @staticmethod
    def of(xs):
        return DartSet(xs)

    from_ = of


class Iterable(DartObject):
    @staticmethod
    def generate(n, f=None):
        return DartIterable(lambda: (f(i) if f else i for i in range(n)))

    @staticmethod
    def empty():
        return DartIterable(lambda: iter(()))


class _TypedList(list):
    def __init__(self, n=0):
        list.__init__(self, [self._zero] * (n if isinstance(n, int) else 0))
        if not isinstance(n, int):
            for x in n:
                list.append(self, self._conv(x))

    def __setitem__(self, i, v):
        list.__setitem__(self, i, self._conv(v))

    def _erro(self, *a):
        raise UnsupportedError('Cannot add to a fixed-length list')

    append = extend = insert = _erro

    @property
    def lengthInBytes(self):
        return len(self) * self._bytes


class Uint8List(_TypedList):
    _zero, _bytes = 0, 1

    def _conv(self, v):
        return v & 0xFF


class Int32List(_TypedList):
    _zero, _bytes = 0, 4

    def _conv(self, v):
        v &= 0xFFFFFFFF
        return v - (1 << 32) if v >= (1 << 31) else v


class Float64List(_TypedList):
    _zero, _bytes = 0.0, 8

    def _conv(self, v):
        return float(v)


class Float32List(Float64List):
    _bytes = 4


# =============================================================================
# Métodos e propriedades da biblioteca padrão de Dart sobre tipos do Python
#
# dc.length(x), dc.where(xs, f) ... : se x for um objeto de uma classe traduzida,
# usa o membro dele; senão aplica a implementação de Dart para o tipo nativo.
# =============================================================================


def _utf16(s):
    return len(s.encode('utf-16-le')) // 2


def length(x):
    if isinstance(x, str):
        return _utf16(x)
    if isinstance(x, (list, tuple, dict, DartSet)):
        return len(x)
    if isinstance(x, DartIterable):
        return sum(1 for _ in x)
    if isinstance(x, DartObject):
        return x.length
    raise NoSuchMethodError("Class '%s' has no instance getter 'length'." % _nome_tipo(x))


def _iter(x):
    if isinstance(x, dict):
        return iter(x.keys())
    return iter(x)


def _lazy(fonte):
    return DartIterable(fonte)


def _first(xs):
    for x in _iter(xs):
        return x
    raise StateError('No element')


def _last(xs):
    if isinstance(xs, list):
        if not xs:
            raise StateError('No element')
        return xs[-1]
    vazio, ult = True, None
    for x in _iter(xs):
        vazio, ult = False, x
    if vazio:
        raise StateError('No element')
    return ult


def _single(xs):
    itens = list(_iter(xs))
    if len(itens) != 1:
        raise StateError('No element' if not itens else 'Too many elements')
    return itens[0]


def _is_empty(x):
    if isinstance(x, str):
        return x == ''
    if isinstance(x, (list, dict, DartSet, tuple)):
        return len(x) == 0
    for _ in x:
        return False
    return True


def _reduce(xs, f):
    it = _iter(xs)
    try:
        acc = next(it)
    except StopIteration:
        raise StateError('No element')
    for x in it:
        acc = f(acc, x)
    return acc


def _fold(xs, inicial, f):
    acc = inicial
    for x in _iter(xs):
        acc = f(acc, x)
    return acc


def _first_where(xs, f, orElse=None):
    for x in _iter(xs):
        if f(x):
            return x
    if orElse is not None:
        return orElse()
    raise StateError('No element')


def _last_where(xs, f, orElse=None):
    achou, r = False, None
    for x in _iter(xs):
        if f(x):
            achou, r = True, x
    if achou:
        return r
    if orElse is not None:
        return orElse()
    raise StateError('No element')


def _join(xs, sep=''):
    return sep.join(dstr(x) for x in _iter(xs))


def _contains(x, v):
    if isinstance(x, str):
        return (v.pattern.search(x) is not None) if isinstance(v, RegExp) else v in x
    if isinstance(x, list):
        return any(eq(e, v) for e in x)
    return v in x


def _element_at(xs, i):
    if isinstance(xs, list):
        return at(xs, i)
    for j, x in enumerate(_iter(xs)):
        if j == i:
            return x
    raise RangeError.index(i, xs)


def _to_list(xs, growable=True):
    r = list(_iter(xs))
    return r if growable else FixedList(r)


def _sort(xs, cmp=None):
    import functools
    if cmp is None:
        xs.sort(key=functools.cmp_to_key(_compare))
    else:
        xs.sort(key=functools.cmp_to_key(cmp))


def _compare(a, b):
    if isinstance(a, DartObject):
        return a.compareTo(b)
    return (a > b) - (a < b)


def _remove_at(xs, i):
    if not 0 <= i < len(xs):
        raise RangeError.index(i, xs)
    return xs.pop(i)


def _remove(x, v):
    if isinstance(x, dict):
        return x.pop(v, None)
    if isinstance(x, list):
        for i, e in enumerate(x):
            if eq(e, v):
                x.pop(i)
                return True
        return False
    return x.remove(v)


def _remove_last(xs):
    if not xs:
        raise RangeError('Value not in range: -1')
    return xs.pop()


def _add(x, v):
    if isinstance(x, list):
        x.append(v)
        return None
    return x.add(v)


def _update(m, k, f, ifAbsent=None):
    if k in m:
        m[k] = f(m[k])
    elif ifAbsent is not None:
        m[k] = ifAbsent()
    else:
        raise ArgumentError('Key not in map.', k)
    return m[k]


def _put_if_absent(m, k, f):
    if k not in m:
        m[k] = f()
    return m[k]


def _entries(m):
    return DartIterable(lambda: (MapEntry(k, v) for k, v in m.items()))


def _map(x, f):
    if isinstance(x, dict):
        return dict((e.key, e.value) for e in (f(k, v) for k, v in x.items()))
    return _lazy(lambda: (f(e) for e in _iter(x)))


def _for_each(x, f):
    if isinstance(x, dict):
        for k, v in list(x.items()):
            f(k, v)
    else:
        for e in _iter(x):
            f(e)


def _split(s, sep):
    if sep == '':
        return list(s)
    if isinstance(sep, RegExp):
        return sep.pattern.split(s)
    return s.split(sep)


def _substring(s, a, b=None):
    n = len(s)
    if b is None:
        b = n
    if not (0 <= a <= b <= n):
        raise RangeError('Value not in range: %s' % a)
    return s[a:b]


def _pad_left(s, w, c=' '):
    return c * max(0, w - _utf16(s)) + s


def _pad_right(s, w, c=' '):
    return s + c * max(0, w - _utf16(s))


def _code_units(s):
    b = s.encode('utf-16-le')
    return ConstList(int.from_bytes(b[i:i + 2], 'little') for i in range(0, len(b), 2))


def _runes(s):
    return DartIterable(lambda: (ord(c) for c in s))


def _round(x):
    if isinstance(x, int):
        return x
    if x != x or x in (math.inf, -math.inf):
        raise UnsupportedError(fmt_double(x))
    return int(math.floor(abs(x) + 0.5)) * (1 if x >= 0 else -1)


def _to_int(x):
    if isinstance(x, float) and (x != x or x in (math.inf, -math.inf)):
        raise UnsupportedError(fmt_double(x))
    return int(x)


def _to_string_as_fixed(x, n):
    if abs(x) >= 1e21:
        return fmt_double(float(x))
    d = decimal.Decimal(float(x)).quantize(decimal.Decimal(1).scaleb(-n), rounding=decimal.ROUND_HALF_UP)
    s = format(d, 'f')
    if s.startswith('-') and float(d) == 0:
        s = s  # Dart mantém o sinal: (-0.001).toStringAsFixed(2) == '-0.00'
    return s


def _to_radix_string(x, r):
    dig = '0123456789abcdefghijklmnopqrstuvwxyz'
    if x == 0:
        return '0'
    s, n = '', abs(x)
    while n:
        s = dig[n % r] + s
        n //= r
    return ('-' if x < 0 else '') + s


def _clamp(x, a, b):
    return a if x < a else b if x > b else x


def _remainder(a, b):
    if isinstance(a, int) and isinstance(b, int):
        q = abs(a) // abs(b)
        q = q if (a >= 0) == (b >= 0) else -q
        return a - b * q
    return math.fmod(a, b)


def _compare_to(a, b):
    if isinstance(a, DartObject):
        return a.compareTo(b)
    return (a > b) - (a < b)


def _to_string(x):
    return dstr(x)


def _replace_all(s, de, para):
    if isinstance(de, RegExp):
        return de.pattern.sub(para, s)
    return s.replace(de, para)


def _hash_code(x):
    if isinstance(x, DartObject):
        return x.hashCode
    return hash(x) & 0x3FFFFFFF


def _call(f, *a, **k):
    return f(*a, **k)


def _iterator(xs):
    return DartIterator(_iter(xs))


def _skip(xs, n):
    return _lazy(lambda: (x for i, x in enumerate(_iter(xs)) if i >= n))


def _take(xs, n):
    def g():
        if n <= 0:
            return
        for i, x in enumerate(_iter(xs)):
            yield x
            if i + 1 >= n:
                return
    return _lazy(g)


def _take_while(xs, f):
    def g():
        for x in _iter(xs):
            if not f(x):
                return
            yield x
    return _lazy(g)


def _skip_while(xs, f):
    def g():
        pulando = True
        for x in _iter(xs):
            if pulando and f(x):
                continue
            pulando = False
            yield x
    return _lazy(g)


def _expand(xs, f):
    return _lazy(lambda: (y for x in _iter(xs) for y in f(x)))


def _where_type(xs, tipo):
    return _lazy(lambda: (x for x in _iter(xs) if is_(x, tipo)))


def _sublist(xs, a, b=None):
    return xs[a:b if b is not None else len(xs)]


def _index_of(x, v, inicio=0):
    if isinstance(x, str):
        return x.find(v, inicio)
    for i in range(inicio, len(x)):
        if eq(x[i], v):
            return i
    return -1


def _last_index_of(x, v, inicio=None):
    if isinstance(x, str):
        return x.rfind(v) if inicio is None else x.rfind(v, 0, inicio + 1)
    for i in range(len(x) - 1 if inicio is None else inicio, -1, -1):
        if eq(x[i], v):
            return i
    return -1


def _insert(xs, i, v):
    xs.insert(i, v)


def _add_all(x, ys):
    if isinstance(x, dict):
        x.update(ys)
    elif isinstance(x, list):
        x.extend(list(_iter(ys)))
    else:
        x.addAll(ys)


def _contains_key(m, k):
    return k in m


def _contains_value(m, v):
    return any(eq(x, v) for x in m.values())


def _abs(x):
    return abs(x)


def _code_unit_at(s, i):
    return _code_units(s)[i]


def _reversed(xs):
    return _lazy(lambda: reversed(list(_iter(xs))))


def _every(xs, f):
    return all(f(x) for x in _iter(xs))


def _any(xs, f):
    return any(f(x) for x in _iter(xs))


def _cast(xs):
    return xs


def _followed_by(xs, ys):
    return _lazy(lambda: (z for p in (xs, ys) for z in _iter(p)))


def _to_set(xs):
    return DartSet(_iter(xs))


def _bit_length(x):
    return x.bit_length() if x >= 0 else (~x).bit_length()


def _sign(x):
    if isinstance(x, float):
        return math.copysign(1.0, x) if x != 0 and x == x else x
    return (x > 0) - (x < 0)


def _trim(s):
    return s.strip()


def _to_upper(s):
    return s.upper()


def _to_lower(s):
    return s.lower()


def _starts_with(s, p):
    return s.startswith(p)


def _ends_with(s, p):
    return s.endswith(p)


def _replace_first(s, de, para):
    return s.replace(de, para, 1)


def _to_double(x):
    return float(x)


def _floor(x):
    return int(math.floor(x))


def _ceil(x):
    return int(math.ceil(x))


def _truncate(x):
    return _to_int(x)


def _round_to_double(x):
    return float(_round(x))


def _floor_to_double(x):
    return float(math.floor(x))


def _gcd(a, b):
    return math.gcd(a, b)


def _clear(x):
    x.clear()


def _keys(m):
    return _lazy(lambda: iter(list(m.keys())))


def _values(m):
    return _lazy(lambda: iter(list(m.values())))


def _remove_where(xs, f):
    if isinstance(xs, dict):
        for k in [k for k, v in xs.items() if f(k, v)]:
            del xs[k]
        return
    xs[:] = [x for x in xs if not f(x)]


def _retain_where(xs, f):
    xs[:] = [x for x in xs if f(x)]


def _fill_range(xs, a, b, v=None):
    for i in range(a, b):
        xs[i] = v


def _as_map(xs):
    return {i: x for i, x in enumerate(xs)}


def _to_string_as_precision(x, p):
    return '%.*g' % (p, x)


_GETTERS = {
    'length': length, 'isEmpty': _is_empty, 'isNotEmpty': lambda x: not _is_empty(x),
    'first': _first, 'last': _last, 'single': _single, 'iterator': _iterator,
    'keys': _keys, 'values': _values, 'entries': _entries, 'reversed': _reversed,
    'isEven': lambda x: x % 2 == 0, 'isOdd': lambda x: x % 2 != 0,
    'isNaN': lambda x: x != x, 'isInfinite': lambda x: x in (math.inf, -math.inf),
    'isFinite': lambda x: not (x != x or x in (math.inf, -math.inf)),
    'isNegative': lambda x: x < 0 or (x == 0 and math.copysign(1, x) < 0),
    'hashCode': _hash_code, 'runtimeType': runtimeType, 'codeUnits': _code_units,
    'runes': _runes, 'bitLength': _bit_length, 'sign': _sign,
}

_METODOS = {
    'toString': _to_string, 'toUpperCase': _to_upper, 'toLowerCase': _to_lower, 'trim': _trim,
    'trimLeft': lambda s: s.lstrip(), 'trimRight': lambda s: s.rstrip(),
    'split': _split, 'substring': _substring, 'contains': _contains, 'startsWith': _starts_with,
    'endsWith': _ends_with, 'indexOf': _index_of, 'lastIndexOf': _last_index_of,
    'replaceAll': _replace_all, 'replaceFirst': _replace_first, 'padLeft': _pad_left,
    'padRight': _pad_right, 'codeUnitAt': _code_unit_at, 'compareTo': _compare_to,
    'abs': _abs, 'round': _round, 'floor': _floor, 'ceil': _ceil, 'truncate': _truncate,
    'roundToDouble': _round_to_double, 'floorToDouble': _floor_to_double,
    'toInt': _to_int, 'toDouble': _to_double, 'toStringAsFixed': _to_string_as_fixed,
    'toStringAsPrecision': _to_string_as_precision,
    'toRadixString': _to_radix_string, 'clamp': _clamp, 'remainder': _remainder, 'gcd': _gcd,
    'add': _add, 'addAll': _add_all, 'insert': _insert, 'remove': _remove, 'removeAt': _remove_at,
    'removeLast': _remove_last, 'removeWhere': _remove_where, 'retainWhere': _retain_where,
    'clear': _clear, 'sort': _sort, 'sublist': _sublist, 'fillRange': _fill_range,
    'map': _map, 'where': lambda xs, f: _lazy(lambda: (x for x in _iter(xs) if f(x))),
    'expand': _expand, 'whereType': _where_type,
    'fold': _fold, 'reduce': _reduce, 'every': _every, 'any': _any, 'join': _join,
    'forEach': _for_each, 'firstWhere': _first_where, 'lastWhere': _last_where,
    'elementAt': _element_at, 'toList': _to_list, 'toSet': _to_set, 'take': _take, 'skip': _skip,
    'takeWhile': _take_while, 'skipWhile': _skip_while, 'followedBy': _followed_by,
    'cast': _cast, 'asMap': _as_map,
    'containsKey': _contains_key, 'containsValue': _contains_value, 'update': _update,
    'putIfAbsent': _put_if_absent, 'call': _call,
}


_NADA = object()


class _Despachante:
    """dc.<membro>(obj, ...): membro da biblioteca padrão de Dart."""

    def __init__(self):
        for nome, f in _GETTERS.items():
            setattr(self, nome, self._getter(nome, f))
        for nome, f in _METODOS.items():
            setattr(self, nome, self._metodo(nome, f))

    @staticmethod
    def _proprio(obj, nome):
        return isinstance(obj, DartObject) and not isinstance(obj, (DartIterable, DartSet)) \
            or (isinstance(obj, (DartIterable, DartSet)) and nome in type(obj).__dict__) \
            or isinstance(obj, (Future, Stream)) or isinstance(obj, BaseException)

    def _getter(self, nome, f):
        def g(obj):
            if obj is None and nome not in ('hashCode', 'runtimeType'):
                raise NoSuchMethodError("The getter '%s' was called on null." % nome)
            if self._proprio(obj, nome):
                v = getattr(obj, nome, _NADA)
                if v is not _NADA:
                    return v
            if nome == 'length' or isinstance(obj, (str, int, float, bool, list, dict, tuple, DartSet,
                                                    DartIterable, _types.GeneratorType)) or obj is None:
                return f(obj)
            return getattr(obj, nome)
        g.__name__ = nome
        return g

    def _metodo(self, nome, f):
        def m(obj, *a, **k):
            if obj is None and nome not in ('toString',):
                raise NoSuchMethodError("The method '%s' was called on null." % nome)
            if self._proprio(obj, nome):
                v = getattr(obj, nome, _NADA)
                if v is not _NADA:
                    return v(*a, **k)
            if isinstance(obj, (str, int, float, bool, list, dict, tuple, DartSet, DartIterable)) \
                    or obj is None or (nome == 'call' and callable(obj)):
                return f(obj, *a, **k)
            return getattr(obj, nome)(*a, **k)
        m.__name__ = nome
        return m

    def tearoff(self, obj, nome):
        return lambda *a, **k: getattr(self, nome)(obj, *a, **k)


dc = _Despachante()


def at(x, i):
    """x[i] de Dart: Map devolve null se a chave não existir; List confere os limites."""
    if isinstance(x, dict):
        return x.get(i)
    if isinstance(x, list):
        if not isinstance(i, int) or not 0 <= i < len(x):
            raise RangeError.index(i, x)
        return x[i]
    if isinstance(x, str):
        return x[i]
    if x is None:
        raise NoSuchMethodError("The method '[]' was called on null.")
    return x[i]


# ---------------- int / double / num / String estáticos ----------------

def int_parse(s, radix=10):
    try:
        t = s.strip()
        if radix == 10 and t[:2].lower() == '0x':
            return int(t, 16)
        if not t or t != s.strip() or ' ' in t:
            raise ValueError
        return int(t, radix)
    except (ValueError, AttributeError):
        raise FormatException('Invalid radix-%d number' % radix if radix != 10 else 'Invalid number', s, 0)


def int_tryParse(s, radix=10):
    try:
        return int_parse(s, radix)
    except FormatException:
        return None


def double_parse(s):
    try:
        t = s.strip()
        if t in ('NaN',):
            return math.nan
        if t in ('Infinity', '+Infinity'):
            return math.inf
        if t == '-Infinity':
            return -math.inf
        if not t or any(c.isalpha() and c not in 'eE' for c in t):
            raise ValueError
        return float(t)
    except (ValueError, AttributeError):
        raise FormatException('Invalid double', s, 0)


def double_tryParse(s):
    try:
        return double_parse(s)
    except FormatException:
        return None


def num_parse(s):
    try:
        return int_parse(s)
    except FormatException:
        return double_parse(s)


def num_tryParse(s):
    try:
        return num_parse(s)
    except FormatException:
        return None


def String_fromCharCode(c):
    return chr(c)


def String_fromCharCodes(cs):
    return ''.join(map(chr, cs))


class _Stdin(DartObject):
    """stdin de dart:io."""

    def readLineSync(self, encoding=None, retainNewlines=False):
        linha = sys.stdin.readline()
        if linha == '':
            return None                   # fim da entrada: Dart devolve null
        return linha if retainNewlines else linha.rstrip('\n').rstrip('\r')


class _Stdout(DartObject):
    """stdout de dart:io."""

    def write(self, obj):
        sys.stdout.write(dstr(obj))

    def writeln(self, obj=''):
        sys.stdout.write(dstr(obj) + '\n')

    def writeAll(self, objs, sep=''):
        sys.stdout.write(sep.join(dstr(o) for o in objs))


stdin = _Stdin()
stdout = _Stdout()
stderr = _Stdout()
stderr.write = lambda obj: sys.stderr.write(dstr(obj))


class RegExp(DartObject):
    def __init__(self, padrao):
        import re
        self.pattern = re.compile(padrao)

    def hasMatch(self, s):
        return self.pattern.search(s) is not None


# =============================================================================
# Tempo: Duration, Stopwatch, DateTime
# =============================================================================


class Duration(DartObject):
    def __init__(self, days=0, hours=0, minutes=0, seconds=0, milliseconds=0, microseconds=0):
        self._us = ((((days * 24 + hours) * 60 + minutes) * 60 + seconds) * 1000 + milliseconds) * 1000 + microseconds

    @property
    def inMilliseconds(self):
        return int(self._us // 1000)

    @property
    def inMicroseconds(self):
        return self._us

    @property
    def inSeconds(self):
        return int(self._us // 1_000_000)

    @property
    def inMinutes(self):
        return int(self._us // 60_000_000)

    def _segundos(self):
        return self._us / 1_000_000

    def __eq__(self, o):
        return isinstance(o, Duration) and o._us == self._us

    def __hash__(self):
        return hash(self._us)

    def __lt__(self, o):
        return self._us < o._us

    def __add__(self, o):
        return Duration(microseconds=self._us + o._us)

    def toString(self):
        us = abs(self._us)
        h, us = divmod(us, 3_600_000_000)
        m, us = divmod(us, 60_000_000)
        s, us = divmod(us, 1_000_000)
        return '%s%d:%02d:%02d.%06d' % ('-' if self._us < 0 else '', h, m, s, us)


Duration.zero = Duration()


class Stopwatch(DartObject):
    def __init__(self):
        self._inicio = None
        self._acumulado = 0.0

    def start(self):
        if self._inicio is None:
            self._inicio = time.perf_counter()

    def stop(self):
        if self._inicio is not None:
            self._acumulado += time.perf_counter() - self._inicio
            self._inicio = None

    def reset(self):
        self._acumulado = 0.0
        if self._inicio is not None:
            self._inicio = time.perf_counter()

    def _total(self):
        t = self._acumulado
        if self._inicio is not None:
            t += time.perf_counter() - self._inicio
        return t

    @property
    def elapsedMilliseconds(self):
        return int(self._total() * 1000)

    @property
    def elapsedMicroseconds(self):
        return int(self._total() * 1_000_000)

    @property
    def isRunning(self):
        return self._inicio is not None

    @property
    def elapsed(self):
        return Duration(microseconds=self.elapsedMicroseconds)


class DateTime(DartObject):
    def __init__(self, year=1970, month=1, day=1, hour=0, minute=0, second=0):
        import datetime
        self._dt = datetime.datetime(year, month, day, hour, minute, second)

    @staticmethod
    def now():
        import datetime
        d = DateTime()
        d._dt = datetime.datetime.now()
        return d

    def __getattr__(self, nome):
        mapa = {'year': 'year', 'month': 'month', 'day': 'day', 'hour': 'hour', 'minute': 'minute',
                'second': 'second'}
        if nome in mapa:
            return getattr(self._dt, mapa[nome])
        if nome == 'millisecondsSinceEpoch':
            return int(self._dt.timestamp() * 1000)
        raise AttributeError(nome)

    def toString(self):
        return self._dt.isoformat(' ', 'milliseconds')


class DObject(DartObject):
    @staticmethod
    def hash(*vals):
        return hash_all(*vals)


# =============================================================================
# Assincronia: Future, async/await, Completer, Timer, Stream
#
# O laço de eventos do asyncio faz o papel do event loop de Dart. Funções
# async viram tarefas "ansiosas" (rodam até o primeiro await, como em Dart).
# Microtarefas usam call_soon; eventos (Future(), Timer) passam por uma fila
# própria, para que todas as microtarefas rodem antes do próximo evento.
# =============================================================================

_loop = None
_eventos = collections.deque()
_bomba_agendada = False


def _laco():
    global _loop
    if _loop is None:
        _loop = asyncio.new_event_loop()
        _loop.set_task_factory(asyncio.eager_task_factory)
        asyncio.set_event_loop(_loop)
    return _loop


def _bomba():
    global _bomba_agendada
    _bomba_agendada = False
    if _eventos:
        f = _eventos.popleft()
        f()
    if _eventos:
        _agendar_bomba()


def _agendar_bomba():
    global _bomba_agendada
    if not _bomba_agendada:
        _bomba_agendada = True
        _laco().call_later(0, _bomba)


def _evento(f, atraso=0.0):
    if atraso <= 0:
        _eventos.append(f)
        _agendar_bomba()
    else:
        _laco().call_later(atraso, lambda: (_eventos.append(f), _agendar_bomba()))


def scheduleMicrotask(f):
    _laco().call_soon(f)


class Future(DartObject):
    """Future de Dart sobre um asyncio.Future."""

    def __init__(self, computacao=None, _fut=None):
        self._fut = _fut if _fut is not None else _laco().create_future()
        if computacao is not None:
            def rodar():
                _completar_com(self, computacao)
            _evento(rodar)

    def __await__(self):
        return self._fut.__await__()

    # ---- construtores nomeados ----
    @staticmethod
    def value(v=None):
        f = Future()
        if isinstance(v, Future):
            _encadear(v, f)
        else:
            f._fut.set_result(v)
        return f

    @staticmethod
    def error(e, st=None):
        f = Future()
        f._fut.set_exception(_excecao(e))
        f._fut.add_done_callback(lambda x: x.exception())
        return f

    @staticmethod
    def delayed(duracao, computacao=None):
        f = Future()
        segundos = duracao._segundos() if isinstance(duracao, Duration) else 0

        def rodar():
            if computacao is None:
                f._fut.set_result(None)
            else:
                _completar_com(f, computacao)
        _evento(rodar, segundos)
        return f

    @staticmethod
    def microtask(computacao):
        f = Future()
        scheduleMicrotask(lambda: _completar_com(f, computacao))
        return f

    @staticmethod
    def sync(computacao):
        f = Future()
        _completar_com(f, computacao)
        return f

    @staticmethod
    def wait(futuros, eagerError=False):
        lista = [_como_future(x) for x in futuros]

        async def esperar():
            return [await x for x in lista]
        return Future._de_coro(esperar())

    @staticmethod
    def _de_coro(coro):
        tarefa = _laco().create_task(coro)
        f = Future(_fut=tarefa)
        tarefa.add_done_callback(lambda t: t.cancelled() or t.exception())
        return f

    # ---- encadeamento ----
    def then(self, onValue, onError=None):
        async def cont():
            try:
                v = await self._fut
            except BaseException as e:
                if onError is None:
                    raise
                r = _chamar_erro(onError, e)
            else:
                r = onValue(v)
            if isinstance(r, (Future, asyncio.Future)):
                r = await r
            return r
        return Future._de_coro(cont())

    def catchError(self, onError, test=None):
        async def cont():
            try:
                return await self._fut
            except BaseException as e:
                if test is not None and not test(dart_exc(e)):
                    raise
                r = _chamar_erro(onError, e)
                if isinstance(r, (Future, asyncio.Future)):
                    r = await r
                return r
        return Future._de_coro(cont())

    def whenComplete(self, acao):
        async def cont():
            try:
                return await self._fut
            finally:
                r = acao()
                if isinstance(r, (Future, asyncio.Future)):
                    await r
        return Future._de_coro(cont())

    def timeout(self, duracao, onTimeout=None):
        async def cont():
            try:
                return await asyncio.wait_for(asyncio.shield(self._fut), duracao._segundos())
            except asyncio.TimeoutError:
                if onTimeout is not None:
                    return onTimeout()
                raise TimeoutException('Future not completed', duracao)
        return Future._de_coro(cont())

    def toString(self):
        return "Instance of 'Future<dynamic>'"


def _excecao(e):
    return e if isinstance(e, BaseException) else DartThrown(e)


def _chamar_erro(onError, e):
    v = dart_exc(e)
    try:
        return onError(v, StackTrace(e))
    except TypeError:
        return onError(v)


def _completar_com(f, computacao):
    try:
        r = computacao()
    except BaseException as e:
        f._fut.set_exception(e)
        return
    if isinstance(r, (Future, asyncio.Future)):
        _encadear(r, f)
    else:
        f._fut.set_result(r)


def _encadear(origem, destino):
    fo = origem._fut if isinstance(origem, Future) else origem

    def pronto(x):
        if destino._fut.done():
            return
        if x.exception() is not None:
            destino._fut.set_exception(x.exception())
        else:
            destino._fut.set_result(x.result())
    fo.add_done_callback(pronto)


def _como_future(x):
    if isinstance(x, Future):
        return x
    if asyncio.iscoroutine(x):
        return Future._de_coro(x)
    return Future.value(x)


def aw(x):
    """await x: em Dart, pode-se esperar qualquer valor (FutureOr)."""
    if isinstance(x, (Future, asyncio.Future)) or hasattr(x, '__await__'):
        return x
    return Future.value(x)


def dart_async(fn):
    """Função async: devolve um Future e começa a rodar imediatamente."""
    async def executar(*a, **k):
        r = await fn(*a, **k)
        if isinstance(r, Future):      # return de um Future: Dart espera por ele
            r = await r
        return r

    def envoltorio(*a, **k):
        return Future._de_coro(executar(*a, **k))
    envoltorio.__name__ = fn.__name__
    return envoltorio


class Completer(DartObject):
    def __init__(self):
        self.future = Future()

    @property
    def isCompleted(self):
        return self.future._fut.done()

    def complete(self, valor=None):
        if self.isCompleted:
            raise StateError('Future already completed')
        if isinstance(valor, Future):
            _encadear(valor, self.future)
        else:
            self.future._fut.set_result(valor)

    def completeError(self, erro, st=None):
        if self.isCompleted:
            raise StateError('Future already completed')
        self.future._fut.set_exception(_excecao(erro))


class Timer(DartObject):
    def __init__(self, duracao, callback, _periodico=False):
        self._ativo = True
        self._callback = callback
        self._periodico = _periodico
        self._duracao = duracao._segundos()
        self.tick = 0
        self._agendar()

    def _agendar(self):
        def disparar():
            if not self._ativo:
                return
            self.tick += 1
            if self._periodico:
                self._callback(self)
                if self._ativo:
                    self._agendar()
            else:
                self._ativo = False
                self._callback()
        _evento(disparar, self._duracao)

    @staticmethod
    def periodic(duracao, callback):
        return Timer(duracao, callback, True)

    @staticmethod
    def run(callback):
        return Timer(Duration.zero, callback)

    def cancel(self):
        self._ativo = False

    @property
    def isActive(self):
        return self._ativo


# ---------------- Stream ----------------

class StreamSubscription(DartObject):
    def __init__(self, stream, onData, onError, onDone, cancelOnError):
        self._stream = stream
        self._onData, self._onError, self._onDone = onData, onError, onDone
        self._pausado = 0
        self._cancelado = False
        self._pendentes = collections.deque()

    def pause(self, resumeSignal=None):
        self._pausado += 1
        if resumeSignal is not None:
            resumeSignal.then(lambda _: self.resume())

    def resume(self):
        if self._pausado:
            self._pausado -= 1
        if not self._pausado:
            while self._pendentes and not self._pausado and not self._cancelado:
                self._entregar(*self._pendentes.popleft())

    @property
    def isPaused(self):
        return self._pausado > 0

    def cancel(self):
        self._cancelado = True
        self._stream._remover(self)
        return Future.value(None)

    def onData(self, f):
        self._onData = f

    def _receber(self, tipo, valor=None):
        if self._cancelado:
            return
        if self._pausado:
            self._pendentes.append((tipo, valor))
        else:
            self._entregar(tipo, valor)

    def _entregar(self, tipo, valor):
        if tipo == 'dado':
            if self._onData:
                self._onData(valor)
        elif tipo == 'erro':
            if self._onError:
                _chamar_erro(self._onError, valor)
        elif tipo == 'fim':
            if self._onDone:
                self._onDone()

    def asFuture(self, valor=None):
        c = Completer()
        antigo = self._onDone
        self._onDone = lambda: (antigo and antigo(), c.complete(valor))
        return c.future


class Stream(DartObject):
    """Stream de Dart (single-subscription ou broadcast)."""

    def __init__(self, fonte=None, broadcast=False):
        self._fonte = fonte                      # gerador assíncrono, se houver
        self._assinantes = []
        self.isBroadcast = broadcast
        self._escutado = False

    def listen(self, onData=None, onError=None, onDone=None, cancelOnError=False):
        if self._escutado and not self.isBroadcast:
            raise StateError('Stream has already been listened to.')
        self._escutado = True
        s = StreamSubscription(self, onData, onError, onDone, cancelOnError)
        self._assinantes.append(s)
        ctrl = getattr(self, '_controller', None)
        if ctrl is not None:
            for tipo, valor in ctrl._buffer:
                scheduleMicrotask(lambda t=tipo, v=valor: s._receber(t, v))
            ctrl._buffer = []
            if ctrl.onListen:
                ctrl.onListen()
        if self._fonte is not None:
            async def bombear():
                try:
                    async for x in self._fonte:
                        while s._pausado and not s._cancelado:
                            await asyncio.sleep(0.001)
                        if s._cancelado:
                            return
                        s._receber('dado', x)
                except BaseException as e:
                    s._receber('erro', e)
                s._receber('fim')
            Future._de_coro(bombear())
        return s

    def _remover(self, s):
        if s in self._assinantes:
            self._assinantes.remove(s)

    def __aiter__(self):
        if self._fonte is not None and not self._assinantes:
            self._escutado = True
            return self._fonte.__aiter__()
        fila = asyncio.Queue()
        self.listen(lambda v: fila.put_nowait(('dado', v)), onError=lambda e: fila.put_nowait(('erro', e)),
                    onDone=lambda: fila.put_nowait(('fim', None)))

        async def gen():
            while True:
                tipo, v = await fila.get()
                if tipo == 'fim':
                    return
                if tipo == 'erro':
                    raise _excecao(v)
                yield v
        return gen().__aiter__()

    # ---- transformações ----
    def map(self, f):
        origem = self

        async def g():
            async for x in origem:
                yield f(x)
        return Stream(g(), self.isBroadcast)

    def where(self, f):
        origem = self

        async def g():
            async for x in origem:
                if f(x):
                    yield x
        return Stream(g(), self.isBroadcast)

    def take(self, n):
        origem = self

        async def g():
            if n <= 0:
                return
            i = 0
            async for x in origem:
                yield x
                i += 1
                if i >= n:
                    return
        return Stream(g(), self.isBroadcast)

    def asBroadcastStream(self):
        return Stream(self._fonte, True)

    @property
    def first(self):
        async def f():
            async for x in self:
                return x
            raise StateError('No element')
        return Future._de_coro(f())

    def toList(self):
        async def f():
            return [x async for x in self]
        return Future._de_coro(f())

    def forEach(self, acao):
        async def f():
            async for x in self:
                acao(x)
        return Future._de_coro(f())

    @staticmethod
    def fromIterable(xs):
        async def g():
            for x in xs:
                yield x
        return Stream(g())

    @staticmethod
    def value(v):
        return Stream.fromIterable([v])

    @staticmethod
    def periodic(duracao, computacao=None):
        async def g():
            i = 0
            while True:
                await asyncio.sleep(duracao._segundos())
                yield computacao(i) if computacao else None
                i += 1
        return Stream(g())


class StreamController(DartObject):
    def __init__(self, onListen=None, onCancel=None, sync=False, _broadcast=False):
        self._stream = Stream(broadcast=_broadcast)
        self._stream._controller = self
        self._fechado = False
        self._buffer = []
        self.onListen, self.onCancel = onListen, onCancel

    @staticmethod
    def broadcast(onListen=None, onCancel=None, sync=False):
        return StreamController(onListen, onCancel, sync, True)

    @property
    def stream(self):
        return self._stream

    @property
    def hasListener(self):
        return bool(self._stream._assinantes)

    @property
    def isClosed(self):
        return self._fechado

    def _enviar(self, tipo, valor=None):
        if not self._stream._assinantes and not self._stream.isBroadcast:
            self._buffer.append((tipo, valor))      # single-subscription guarda até o listen
            return
        for s in list(self._stream._assinantes):
            scheduleMicrotask(lambda s=s: s._receber(tipo, valor))

    def add(self, valor):
        if self._fechado:
            raise StateError('Cannot add event after closing')
        self._enviar('dado', valor)

    def addError(self, erro, st=None):
        self._enviar('erro', erro)

    def close(self):
        if not self._fechado:
            self._fechado = True
            self._enviar('fim')
        return Future.value(None)

    @property
    def sink(self):
        return self


def async_gen(fn):
    """Função async* : devolve um Stream."""
    def envoltorio(*a, **k):
        return Stream(fn(*a, **k))
    envoltorio.__name__ = fn.__name__
    return envoltorio


def stream_iter(s):
    """Objeto de 'await for': aceita Stream ou gerador assíncrono."""
    return s


# ---------------- Isolates (aproximação com processos) ----------------
#
# Cada isolate vira um processo (fork): a memória não é compartilhada, como
# em Dart. Mensagens entre portas são copiadas (pickle) por filas.

_gerente = None
_FIM_PORTA = '__dart_rt_fim_da_porta__'


def _fila():
    global _gerente
    if _gerente is None:
        import multiprocessing as mp
        _gerente = mp.get_context('fork').Manager()
    return _gerente.Queue()


class SendPort(DartObject):
    def __init__(self, fila):
        self._fila = fila

    def send(self, msg):
        self._fila.put(msg)


class ReceivePort(Stream):
    def __init__(self):
        self._q = _fila()
        self._aberta = True
        _portas_abertas.append(self)

        async def fonte():
            import queue as _queue
            while True:
                try:
                    msg = self._q.get_nowait()
                except _queue.Empty:
                    await asyncio.sleep(0.002)
                    continue
                if isinstance(msg, str) and msg == _FIM_PORTA:
                    return
                yield msg
        Stream.__init__(self, fonte())

    @property
    def sendPort(self):
        return SendPort(self._q)

    def close(self):
        if self._aberta:
            self._aberta = False
            self._q.put(_FIM_PORTA)
            if self in _portas_abertas:
                _portas_abertas.remove(self)


_portas_abertas = []


class StreamIterator(DartObject):
    def __init__(self, stream):
        self._it = stream.__aiter__()
        self.current = None

    async def _mover(self):
        try:
            self.current = await self._it.__anext__()
            return True
        except StopAsyncIteration:
            self.current = None
            return False

    def moveNext(self):
        return Future._de_coro(self._mover())

    def cancel(self):
        return Future.value(None)

class Isolate(DartObject):
    @staticmethod
    def spawn(entrada, mensagem, onExit=None, onError=None, paused=False, errorsAreFatal=True):
        """Isolate.spawn: roda entrada(mensagem) em outro processo."""
        import multiprocessing as mp
        ctx = mp.get_context('fork')

        def alvo():
            global _loop, _eventos, _bomba_agendada
            _loop, _eventos, _bomba_agendada = None, collections.deque(), False
            _portas_abertas.clear()

            def principal():
                entrada(mensagem)
            run_main(principal)
            if onExit is not None:
                onExit.send(None)

        p = ctx.Process(target=alvo)
        p.start()
        return Future.value(Isolate())

    @staticmethod
    def run(computacao):
        """Isolate.run: roda a função em outro processo, com memória separada."""
        import multiprocessing as mp
        ctx = mp.get_context('fork')
        pai, filho = ctx.Pipe(False)

        def alvo():
            try:
                r = computacao()
                if isinstance(r, Future):
                    r = asyncio.new_event_loop().run_until_complete(r._fut)
                filho.send(('ok', r))
            except BaseException as e:
                filho.send(('erro', e))

        p = ctx.Process(target=alvo)
        p.start()

        async def esperar():
            while not pai.poll():
                await asyncio.sleep(0.002)
            tipo, valor = pai.recv()
            p.join()
            if tipo == 'erro':
                raise valor
            return valor
        return Future._de_coro(esperar())


# =============================================================================
# Execução do main
# =============================================================================


def run_main(main, *args):
    """Roda main() dentro do laço de eventos e espera os eventos pendentes."""
    loop = _laco()

    async def principal():
        r = main(*args)
        if isinstance(r, Future) or asyncio.isfuture(r) or asyncio.iscoroutine(r):
            await r
        # o programa Dart só termina quando não há mais eventos pendentes
        while True:
            pendentes = [t for t in asyncio.all_tasks(loop) if t is not asyncio.current_task() and not t.done()]
            if pendentes:
                await asyncio.wait(pendentes, timeout=0.05)
                continue
            if _eventos or _tem_timers(loop) or any(p._assinantes for p in _portas_abertas):
                await asyncio.sleep(0.005)
                continue
            break

    try:
        loop.run_until_complete(principal())
    except BaseException as e:
        if isinstance(e, KeyboardInterrupt):
            raise
        sys.stdout.flush()
        import os
        if os.environ.get('DART_RT_DEBUG'):
            traceback.print_exc()
        _print('Unhandled exception:', file=sys.stderr)
        _print(_texto_excecao(e), file=sys.stderr)
        sys.exit(255)


def _tem_timers(loop):
    return any(not h.cancelled() for h in getattr(loop, '_scheduled', []))
