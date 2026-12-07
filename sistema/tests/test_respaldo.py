# -*- coding: utf-8 -*-
"""Copia y restauración del historial (mudanza al servidor)."""
import os
import sys

import pytest

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from core import historial, respaldo  # noqa: E402


@pytest.fixture(autouse=True)
def db(tmp_path, monkeypatch):
    monkeypatch.setenv('HISTORIAL_DB', str(tmp_path / 'origen.sqlite'))
    monkeypatch.delenv('HISTORIAL', raising=False)
    return tmp_path


def test_mudanza_conserva_todo_y_reemplaza_el_destino(db, monkeypatch):
    historial.sembrar()
    a = historial.registrar('silabos', 'Publicado: Momento 2', 'ok', archivos=['ñandú.pdf'])
    historial.corregir(a, 'avisos', 'nota')
    antes = historial.listar()
    copia = respaldo.crear()
    assert respaldo.contar(copia) == len(antes)
    monkeypatch.setenv('HISTORIAL_DB', str(db / 'destino.sqlite'))
    historial.sembrar()                                  # el servidor nuevo arranca con su propia siembra
    historial.registrar('guias', 'prueba del servidor', 'ok')
    assert respaldo.restaurar(copia) == len(antes)
    assert historial.listar() == antes
    assert historial.sembrar() == 0                      # al reiniciar no se duplican las filas reconstruidas


def test_cargas_propias_no_cuenta_la_siembra():
    historial.sembrar()
    assert respaldo.cargas_propias() == 0
    historial.registrar('silabos', 'Analizado', 'ok')
    assert respaldo.cargas_propias() == 1


@pytest.mark.parametrize('mala', [b'', b'hola', b'SQLite format 3\0' + b'x' * 5000])
def test_copia_invalida_no_toca_el_historial(mala):
    historial.registrar('silabos', 'Analizado', 'ok')
    antes = historial.listar()
    with pytest.raises(ValueError):
        respaldo.restaurar(mala)
    assert historial.listar() == antes
