# -*- coding: utf-8 -*-
"""Copia y restauración del historial, con el sistema en marcha.

    python -m core.respaldo crear     > copia.sqlite
    python -m core.respaldo restaurar < copia.sqlite     (reemplaza TODO el historial actual)
"""
import sqlite3
import sys

from . import historial


def crear():
    """Copia coherente (bytes de un archivo SQLite) aunque alguien esté registrando en ese momento."""
    con, mem = historial._conectar(), sqlite3.connect(':memory:')
    try:
        con.backup(mem)
        return mem.serialize()
    finally:
        con.close()
        mem.close()


def contar(datos):
    """Comprueba la copia y devuelve cuántos registros trae. ValueError si no es un historial sano."""
    mem = sqlite3.connect(':memory:')
    try:
        if not datos.startswith(b'SQLite format 3\0'):
            raise ValueError('el archivo no es una base SQLite')
        mem.deserialize(datos)
        if mem.execute('PRAGMA integrity_check').fetchone()[0] != 'ok':
            raise ValueError('la copia está dañada')
        mem.execute('SELECT valor FROM meta LIMIT 1')
        return mem.execute('SELECT count(*) FROM eventos').fetchone()[0]
    except sqlite3.Error as e:
        raise ValueError(f'no es una copia del historial ({e})')
    finally:
        mem.close()


def cargas_propias():
    """Registros que no son la siembra: 0 significa que el historial aún no tiene nada que se pueda perder."""
    con = historial._conectar()
    try:
        return con.execute('SELECT count(*) FROM eventos WHERE reconstruido = 0').fetchone()[0]
    finally:
        con.close()


def restaurar(datos):
    n = contar(datos)                      # nada se toca si la copia no sirve
    mem, con = sqlite3.connect(':memory:'), historial._conectar()
    try:
        mem.deserialize(datos)
        mem.backup(con)
    finally:
        con.close()
        mem.close()
    return n


if __name__ == '__main__':
    orden = sys.argv[1] if len(sys.argv) > 1 else ''
    try:
        if orden == 'crear':
            copia = crear()
            contar(copia)
            sys.stdout.buffer.write(copia)
        elif orden == 'propias':
            print(cargas_propias())
        elif orden in ('contar', 'restaurar'):
            print((contar if orden == 'contar' else restaurar)(sys.stdin.buffer.read()))
        else:
            sys.exit(__doc__)
    except ValueError as e:
        sys.exit(f'ERROR: {e}')
