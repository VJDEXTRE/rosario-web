import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, statSync } from 'node:fs';
import { misterioDelDia } from '../src/dias.mjs';

test('calendario de domingo a sábado', () => {
    const semana = ['Gloriosos', 'Gozosos', 'Dolorosos', 'Gloriosos', 'Luminosos', 'Dolorosos', 'Gozosos'];
    semana.forEach((grupo, dia) => {
        assert.equal(misterioDelDia(new Date(2026, 10, 8 + dia, 12)), grupo);
    });
});

for (const [grupo, cantidad] of Object.entries({gozosos: 153, dolorosos: 158, gloriosos: 153, luminosos: 158})) {
    test(`${grupo}: orden y recursos del manifiesto`, () => {
        const datos = JSON.parse(readFileSync(new URL(`../public/${grupo}.json`, import.meta.url)));
        assert.equal(datos.diapositivas.length, cantidad);
        for (const capas of datos.diapositivas) {
            assert.ok(capas.length > 0);
            for (const capa of capas) {
                if (capa.imagen) {
                    assert.match(capa.imagen, /^[a-f0-9]{64}\.webp$/);
                    assert.ok(statSync(new URL(`../public/imagenes/${capa.imagen}`, import.meta.url)).size > 0);
                }
            }
        }
    });
}
