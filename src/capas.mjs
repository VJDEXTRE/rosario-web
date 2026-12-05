const esPeticion = texto => /^(?:Petición:|Por el Papa\b)/iu.test(texto || '');

export function prepararCapas(capas) {
    const peticion = capas.find(capa => esPeticion(capa.texto) && capa.caja);
    return capas.flatMap(capa => {
        if (peticion && capa.texto === 'Por' && /^Por\b/u.test(peticion.texto)) return [];
        const clara = esPeticion(capa.texto) || /^Ave, Ave|^QUINTO MISTERIO/iu.test(capa.texto || '') ||
            Boolean(capa.texto && /\n\nPETICIÓN:/u.test(capa.texto));
        if (!capa.texto) return [capa];

        const titulo = /^QUINTO MISTERIO/iu.test(capa.texto);
        const caja = [...(capa.caja ?? (titulo ? [5, 4, 90, 17] : [5, 23, 90, 73]))];
        if (peticion && /^Ave, Ave/iu.test(capa.texto)) {
            caja[3] = Math.min(caja[3], peticion.caja[1] - caja[1]);
        }
        return [{ ...capa, caja, clara }];
    });
}
