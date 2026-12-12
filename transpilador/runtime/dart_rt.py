"""dart_rt.py - biblioteca de suporte do código Python gerado pelo dart2py.

O transpilador traduz a sintaxe de Dart para a de Python. Esta biblioteca
cuida da semântica que não tem equivalente direto em Python:

  - print e interpolação mostram os valores como o Dart (true, null, 2.0, [a, b]);
  - ~/ trunca para zero, % nunca é negativo, 1 / 0 vale Infinity;
  - métodos da biblioteca padrão de Dart (length, where, toStringAsFixed...)
    sobre tipos nativos do Python (int, float, str, list, dict);
  - records, enums, Set ordenado, listas de tamanho fixo e constantes;
  - exceções de Dart (FormatException, RangeError, StateError...);
  - Iterable preguiçoso.
"""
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
    'Comparable': lambda v: type(v) in (int, float, str),
}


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
            or isinstance(obj, BaseException)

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
# Execução do main
# =============================================================================


def run_main(main, *args):
    """Roda main() e mostra exceções não tratadas como o Dart."""
    try:
        main(*args)
    except Exception as e:
        sys.stdout.flush()
        _print('Unhandled exception:', file=sys.stderr)
        _print(_texto_excecao(e), file=sys.stderr)
        sys.exit(255)
