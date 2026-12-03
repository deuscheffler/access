"""
Convierte las nóminas de Excel (formato del Ministerio de Educación) en
assets/nomina.json, el archivo de datos que viaja dentro de la app.

Uso:
    pip install openpyxl
    python tool/convertir_nominas.py carpeta_con_los_xlsx [carpeta_nueva ...]

Si se pasan varias carpetas, los cursos de las últimas reemplazan a los de
las primeras. Así se puede actualizar solo algunos paralelos: primero la
carpeta con todas las nóminas anteriores y después la de los archivos nuevos.

Nombres reconocidos: 1RO_A_MAT.xlsx, 7MO_DE_EGB_C-mat.xlsx,
INICIAL_3_AÑOS_A_MAT.xlsx, 3_a_osB-mat.xlsx (Inicial 3 años B),
4a_osC-mat.xlsx (Inicial 4 años C), etc.
Se toleran sufijos como "__3_" o "_1" y prefijos como "1792812506442_" o
"83b9424b-".

Privacidad: la cédula solo se usa para crear un identificador estable del
estudiante (un hash). Ni la cédula ni el correo se guardan en la app.

La clave de firma de los QR se crea la primera vez y se conserva en las
siguientes ejecuciones; si cambiara, los pases ya entregados dejarían de
ser válidos.
"""

import hashlib
import hmac
import json
import re
import secrets
import sys
import unicodedata
from pathlib import Path

from openpyxl import load_workbook

RAIZ = Path(__file__).resolve().parent.parent
SALIDA = RAIZ / "assets" / "nomina.json"
PATRON_BASICA = re.compile(
    r"^(\d+)[A-Z]*_(?:DE_EGB_)?([A-Z])[-_](MAT|VESP)", re.I)
PATRON_INICIAL = re.compile(
    r"^(?:INICIAL_)?([34])_?A\w*?OS_?([A-Z])[-_](MAT|VESP)", re.I)
# Código de grado: Inicial 3 años = -2, Inicial 4 años = -1, Básica = 1..10.
GRADO_INICIAL = {3: -2, 4: -1}
PARTICULAS = {"de", "del", "la", "las", "los", "y"}


def titulo(nombre: str) -> str:
    palabras = nombre.strip().lower().split()
    salida = []
    for i, p in enumerate(palabras):
        salida.append(p if (i > 0 and p in PARTICULAS) else p.capitalize())
    return " ".join(salida)


def texto(c) -> str:
    return "" if c is None else str(c).strip()


def leer_archivo(ruta: Path):
    # Quita prefijos numéricos largos que agregan algunos navegadores
    # (ej. 1792812506442_7MO_C_VESP.xlsx).
    nombre = unicodedata.normalize("NFC", ruta.stem)
    nombre = re.sub(r"^\d{6,}_", "", nombre)
    nombre = re.sub(r"^[0-9a-f]{8}-", "", nombre, flags=re.I)
    m = PATRON_INICIAL.match(nombre)
    if m and int(m.group(1)) in GRADO_INICIAL:
        grado = GRADO_INICIAL[int(m.group(1))]
    else:
        m = PATRON_BASICA.match(nombre)
        if not m:
            print(f"  Omitido (nombre no reconocido): {ruta.name}")
            return None
        grado = int(m.group(1))
    paralelo, jornada = m.group(2).upper(), m.group(3).upper()

    wb = load_workbook(ruta, data_only=True)
    ws = wb[wb.sheetnames[0]]
    institucion, periodo, filas = "", "", []
    for fila in ws.iter_rows(values_only=True):
        celdas = [texto(c) for c in fila if texto(c)]
        if not celdas:
            continue
        if "ESCUELA" in celdas[0].upper() or "UNIDAD EDUCATIVA" in celdas[0].upper():
            institucion = celdas[0]
        elif re.fullmatch(r"\d{4}\s*-\s*\d{4}", celdas[0]):
            periodo = celdas[0]
        elif re.fullmatch(r"\d+", celdas[0]) and len(celdas) >= 3:
            filas.append((celdas[1], celdas[2]))
    return grado, paralelo, "M" if jornada == "MAT" else "V", institucion, periodo, filas


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)
    carpetas = [Path(c) for c in sys.argv[1:]]

    anterior, clave = {}, None
    if SALIDA.exists():
        previo = json.loads(SALIDA.read_text(encoding="utf-8"))
        clave = previo.get("clave")
        anterior = {e["id"]: e for e in previo.get("estudiantes", [])}
    clave = clave or secrets.token_hex(32)

    # Las carpetas posteriores reemplazan los cursos de las anteriores.
    cursos, origen, institucion, periodo = {}, {}, "", ""
    for n, carpeta in enumerate(carpetas):
        vistos_aqui = {}
        for ruta in sorted(carpeta.glob("*.xlsx")):
            datos = leer_archivo(ruta)
            if not datos:
                continue
            grado, paralelo, jornada, inst, per, filas = datos
            institucion = inst or institucion
            periodo = per or periodo
            k = f"{grado}{paralelo}{jornada}"
            if k in vistos_aqui:
                if vistos_aqui[k] == filas:
                    continue
                print(f"  Aviso: dos archivos traen {k} con datos distintos; "
                      f"se usa {ruta.name}.")
            vistos_aqui[k] = filas
            cursos[k] = filas
            origen[k] = n

    # Un estudiante solo puede estar en un curso. Si aparece en dos (por
    # ejemplo, cambió de jornada y la lista anterior aún lo incluye), se
    # queda en el curso de la lista más reciente.
    por_id = {}
    for k, filas in cursos.items():
        m = re.match(r"(-?\d+)([A-Z])([MV])", k)
        grado, paralelo, jornada = int(m.group(1)), m.group(2), m.group(3)
        for cedula, nombre in filas:
            ident = hmac.new(clave.encode(), cedula.encode(),
                             hashlib.sha256).hexdigest()[:10]
            e = {"id": ident, "n": titulo(nombre),
                 "g": grado, "p": paralelo, "j": jornada}
            previo = por_id.get(ident)
            if previo is None or origen[k] > previo[1]:
                if previo is not None:
                    print(f"  {e['n']}: estaba en {previo[2]}, queda en {k}.")
                por_id[ident] = (e, origen[k], k)
            elif origen[k] == previo[1]:
                print(f"  Aviso: {e['n']} aparece en {previo[2]} y en {k}; "
                      f"se deja en {previo[2]}.")
            else:
                print(f"  {e['n']}: estaba en {k}, queda en {previo[2]}.")
    estudiantes = [v[0] for v in por_id.values()]

    nombre_inst = re.sub(r"\s*-\s*\w*\d+\w*\s*$", "", institucion).strip()
    nombre_inst = unicodedata.normalize(
        "NFC", nombre_inst.replace("“", "«").replace("”", "»"))

    SALIDA.parent.mkdir(parents=True, exist_ok=True)
    SALIDA.write_text(json.dumps({
        "institucion": titulo(nombre_inst).replace("«república", "«República"),
        "periodo": periodo,
        "clave": clave,
        "estudiantes": estudiantes,
    }, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")

    nuevos = {e["id"]: e for e in estudiantes}
    print(f"\n{len(estudiantes)} estudiantes en {len(cursos)} cursos -> {SALIDA}")
    if anterior:
        altas = [e for i, e in nuevos.items() if i not in anterior]
        bajas = [e for i, e in anterior.items() if i not in nuevos]
        cambios = [e for i, e in nuevos.items() if i in anterior and
                   (anterior[i]["g"], anterior[i]["p"], anterior[i]["j"]) !=
                   (e["g"], e["p"], e["j"])]
        print(f"Altas: {len(altas)}  Bajas: {len(bajas)}  "
              f"Cambios de curso: {len(cambios)}")
    orden = sorted(cursos, key=lambda c: (
        c[-1], int(re.match(r"-?\d+", c).group()), c))
    for k in orden:
        marca = " (actualizado)" if origen[k] > 0 else ""
        n = sum(1 for e in estudiantes if f"{e['g']}{e['p']}{e['j']}" == k)
        print(f"  {k}: {n}{marca}")


if __name__ == "__main__":
    main()
