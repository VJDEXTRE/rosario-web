"""Extrae las capas de los PPTX originales, en orden de presentación."""
import hashlib
import io
import json
import posixpath
import sys
import xml.etree.ElementTree as ET
from pathlib import Path
from urllib.parse import unquote
from zipfile import ZipFile

from PIL import Image

RAIZ = Path(__file__).resolve().parents[1]
PUBLICO = RAIZ / "public"
NS = {
    "p": "http://schemas.openxmlformats.org/presentationml/2006/main",
    "a": "http://schemas.openxmlformats.org/drawingml/2006/main",
    "r": "http://schemas.openxmlformats.org/officeDocument/2006/relationships",
}
GRUPOS = ("Gozosos", "Dolorosos", "Gloriosos", "Luminosos")


def xml(zip_, parte):
    return ET.fromstring(zip_.read(parte))


def relaciones(zip_, parte):
    carpeta, nombre = posixpath.split(parte)
    return {
        r.get("Id"): posixpath.normpath(posixpath.join(carpeta, unquote(r.get("Target")))).lstrip("/")
        for r in xml(zip_, f"{carpeta}/_rels/{nombre}.rels")
        if r.get("TargetMode") != "External"
    }


def coordenadas(transformacion, etiqueta, atributos):
    nodo = transformacion.find(f"a:{etiqueta}", NS)
    return tuple(int(nodo.get(a)) for a in atributos)


def capas(zip_, arbol, destinos, medios, lienzo, marco=(0, 0, 1, 1)):
    ancho, alto = lienzo
    ox, oy, sx, sy = marco
    for nodo in arbol:
        tipo = nodo.tag.rsplit("}", 1)[-1]
        ruta = "p:grpSpPr/a:xfrm" if tipo == "grpSp" else "p:spPr/a:xfrm"
        xf = nodo.find(ruta, NS)
        parrafos = [
            "".join(t.text or "" for t in p.findall(".//a:t", NS))
            for p in nodo.findall("p:txBody/a:p", NS)
        ]
        texto = "\n".join(parrafos).strip()
        if xf is None:
            if texto:
                yield {"texto": texto}
            continue
        x, y = coordenadas(xf, "off", ("x", "y"))
        w, h = coordenadas(xf, "ext", ("cx", "cy"))
        x, y, w, h = ox + x * sx, oy + y * sy, w * sx, h * sy
        if tipo == "grpSp":
            cx, cy = coordenadas(xf, "chOff", ("x", "y"))
            cw, ch = coordenadas(xf, "chExt", ("cx", "cy"))
            yield from capas(zip_, nodo, destinos, medios, lienzo,
                             (x - cx*w/cw, y - cy*h/ch, w/cw, h/ch))
            continue
        caja = [round(100*v/d, 5) for v, d in zip((x, y, w, h), (ancho, alto, ancho, alto))]
        blip = nodo.find("p:blipFill/a:blip", NS)
        if blip is not None and blip.get(f'{{{NS["r"]}}}embed'):
            parte = destinos[blip.get(f'{{{NS["r"]}}}embed')]
            if parte not in medios:
                datos = zip_.read(parte)
                nombre = hashlib.sha256(datos).hexdigest() + ".webp"
                salida = PUBLICO / "imagenes" / nombre
                if not salida.exists():
                    with Image.open(io.BytesIO(datos)) as imagen:
                        imagen.save(salida, "WEBP", quality=92, method=4,
                                    icc_profile=imagen.info.get("icc_profile"))
                medios[parte] = nombre
            recorte = nodo.find("p:blipFill/a:srcRect", NS)
            margen = [int(recorte.get(lado, 0))/1000 if recorte is not None else 0 for lado in "ltrb"]
            yield {"imagen": medios[parte], "caja": caja, "recorte": margen,
                   "rotacion": int(xf.get("rot", 0))/60000}
        elif texto:
            estilo = nodo.find(".//a:rPr", NS)
            tamano = int(estilo.get("sz", 2800)) if estilo is not None else 2800
            yield {"texto": texto, "caja": caja, "tamano": tamano * 127 / ancho * 100}


def extraer(carpeta):
    (PUBLICO / "imagenes").mkdir(parents=True, exist_ok=True)
    for grupo in GRUPOS:
        origen = carpeta / f"Misterios {grupo} - CEMI.pptx"
        with ZipFile(origen) as zip_:
            parte = "ppt/presentation.xml"
            presentacion = xml(zip_, parte)
            destinos = relaciones(zip_, parte)
            medida = presentacion.find("p:sldSz", NS)
            ancho, alto = (int(medida.get(k)) for k in ("cx", "cy"))
            diapositivas, medios = [], {}
            for nodo in presentacion.findall("p:sldIdLst/p:sldId", NS):
                parte = destinos[nodo.get(f'{{{NS["r"]}}}id')]
                arbol = xml(zip_, parte).find("p:cSld/p:spTree", NS)
                diapositivas.append(list(capas(zip_, arbol, relaciones(zip_, parte), medios, (ancho, alto))))
            resultado = {"grupo": grupo, "ancho": ancho, "alto": alto, "diapositivas": diapositivas}
            (PUBLICO / f"{grupo.lower()}.json").write_text(
                json.dumps(resultado, ensure_ascii=False, separators=(",", ":")), encoding="utf8"
            )
            print(grupo, len(diapositivas), "diapositivas,", len(medios), "imagenes", flush=True)


if __name__ == "__main__":
    extraer(Path(sys.argv[1]) if len(sys.argv) > 1 else RAIZ.parent)
