import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { createRequire } from 'node:module';
import { resolve } from 'node:path';

const require = createRequire(import.meta.url);
const { chromium } = require(process.env.PLAYWRIGHT_MODULE || 'playwright');
const navegador = await chromium.launch({
    headless: true,
    ...(process.env.EDGE_BIN ? { executablePath: process.env.EDGE_BIN } : {})
});

try {
    const pagina = await navegador.newPage();
    await pagina.route('http://rosario.test/**', async ruta => {
        const url = new URL(ruta.request().url());
        const base = '/rosario-web/';
        assert.ok(url.pathname.startsWith(base));
        const archivo = url.pathname.slice(base.length) || 'index.html';
        await ruta.fulfill({ path: resolve('dist', archivo), body: await readFile(resolve('dist', archivo)) });
    });
    const grupos = { Gozosos: 153, Dolorosos: 158, Gloriosos: 153, Luminosos: 158 };
    for (const [width, height] of [[320, 568], [844, 390], [1366, 625], [1536, 720]]) {
        await pagina.setViewportSize({ width, height });
        await pagina.goto('http://rosario.test/rosario-web/');
        for (const [grupo, cantidad] of Object.entries(grupos)) {
            await pagina.locator('#inicio summary').click();
            await pagina.locator(`[data-grupo="${grupo}"]`).click();
            await pagina.locator('#lienzo').waitFor();
            const hallazgo = await pagina.evaluate(async cantidad => {
                const lienzo = document.querySelector('#lienzo');
                const siguiente = document.querySelector('#siguiente');
                const nav = document.querySelector('#visor nav');
                await document.fonts.ready;
                for (let numero = 1; numero <= cantidad; numero++) {
                    const caja = lienzo.getBoundingClientRect();
                    if (caja.width <= 0 || caja.height <= 0 || caja.top < 0 ||
                        caja.right > innerWidth + 1 || caja.left < -1 ||
                        caja.bottom > nav.getBoundingClientRect().top + 1 ||
                        nav.getBoundingClientRect().bottom > innerHeight + 1) return { numero, problema: 'visor' };
                    for (const bloque of lienzo.querySelectorAll('.texto')) {
                        if (/^(Petición:|Por el Papa\b|Ave, Ave)/iu.test(bloque.textContent) &&
                            getComputedStyle(bloque).backgroundColor !== 'rgb(255, 255, 255)') {
                            return { numero, problema: 'fondo oscuro en una peticion o canto' };
                        }
                        const texto = bloque.firstElementChild.getBoundingClientRect();
                        const limite = bloque.getBoundingClientRect();
                        if (texto.top < limite.top - 1 || texto.bottom > limite.bottom + 1 ||
                            texto.top < caja.top - 1 || texto.bottom > caja.bottom + 1) {
                            return { numero, problema: 'texto', contenido: bloque.textContent };
                        }
                    }
                    if (numero < cantidad) siguiente.click();
                }
                return null;
            }, cantidad);
            assert.equal(hallazgo, null, `${grupo} ${width}x${height}: ${JSON.stringify(hallazgo)}`);
            await pagina.locator('#salir').click();
            if (await pagina.locator('#inicio details').getAttribute('open') !== null) {
                await pagina.locator('#inicio summary').click();
            }
        }
        console.log(`${width}x${height}: 622 diapositivas verificadas`);
    }
} finally {
    await navegador.close();
}
