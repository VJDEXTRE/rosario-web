# Rosario de hoy

Web estática en Astro. **Comenzar Rosario** abre el grupo según la fecha local del dispositivo. También hay selección manual, botones grandes para avanzar y retroceder y navegación con las flechas del teclado dentro de la presentación.

| Día | Misterios |
| --- | --- |
| Lunes y sábado | Gozosos |
| Martes y viernes | Dolorosos |
| Miércoles y domingo | Gloriosos |
| Jueves | Luminosos |

## Ejecutar

Desde esta carpeta, con Node.js 24 y pnpm 11.25.0:

```powershell
pnpm install --frozen-lockfile
pnpm test
pnpm dev
pnpm build
```

Astro genera el sitio en `dist/`. Los cuatro manifiestos y sus imágenes generadas viven en `public/`. El navegador descarga únicamente el manifiesto elegido y las imágenes de la diapositiva visible.

## Iniciar en Windows

Todos los cuadros de texto editable usan fondo blanco y texto oscuro, aunque se cambie su redacción. Los fondos que forman parte de las imágenes originales se conservan. El visor separa el canto de la petición cuando sus cajas se cruzan. La prueba del visor comprueba el fondo de cada cuadro editable en las 622 diapositivas. Para llevar esta corrección a Internet, ejecuta el modo Publicar y verifica Gozosos 40 en una ventana privada al terminar.

El visor ajusta la diapositiva al ancho y al alto disponibles, con espacio reservado para los controles. El texto editable se mide dentro de su caja al cambiar de diapositiva o de tamaño de ventana. **Leer el texto de la diapositiva** abre una transcripción ampliable cuando el original contiene texto editable.

Para repetir la comprobación de recortes, compila con `node node_modules/astro/astro.js build --base /rosario-web/` y ejecuta `node scripts/probar-visor.mjs` con Playwright y Chromium disponibles. Si usas una instalación externa, indica su módulo con `PLAYWRIGHT_MODULE` y, opcionalmente, la ruta de Edge con `EDGE_BIN`. La prueba sirve el contenido de `dist/` dentro del navegador y visita las 622 diapositivas en cuatro tamaños de ventana.

Haz doble clic en `iniciar.cmd`. El iniciador busca Node.js 24 o superior en el PATH de Windows y en el runtime local de Codex, igual que Inventario. Si falta, instala Node.js LTS con WinGet y actualiza el PATH de la ejecución actual. Prepara las dependencias con el lockfile, ejecuta las pruebas, compila y abre `http://127.0.0.1:4321/` cuando el servidor responde. Presiona Enter para detenerlo.

Para instalar requisitos por primera vez se necesita Internet y WinGet, incluido en **App Installer** de Windows. Acepta el aviso de permisos de Windows si aparece.

```powershell
.\iniciar.cmd -Puerto 4330
.\iniciar.cmd -Modo Verificar
```

`-SinAbrir` omite la apertura del navegador. Si PowerShell bloquea scripts, ejecuta el archivo con la política aprobada para tu equipo.

## Publicar en GitHub Pages

Usa el repositorio de GitHub que ya creaste. El iniciador instala Git y GitHub CLI con WinGet si faltan. Si GitHub CLI todavía no tiene sesión, sigue el inicio de sesión que abre el comando. Para Pages con GitHub Free, usa un repositorio público.

```powershell
.\iniciar.cmd -Modo Publicar -Repositorio VJDEXTRE/rosario-web
```

Este modo prueba y compila localmente, inicializa Git si hace falta, registra los archivos del proyecto, sube `main` y habilita Pages con GitHub Actions. Luego solicita el despliegue, espera el resultado y abre la URL publicada. Usa un repositorio dedicado y deja limpio el índice de Git antes de publicar. Si el remoto ya usa otra fuente, cambia **Settings → Pages → Source** a **GitHub Actions**. También puedes disparar **Publicar Rosario** manualmente desde Actions. Cada publicación es explícita.

Una vez abierto el enlace publicado en el celular, agrega un acceso desde el menú del navegador a la pantalla de inicio. Para revertir una actualización, usa `git revert` para su commit y vuelve a ejecutar el modo Publicar.

## Diagnóstico de publicación

Si la compilación y la carga del artefacto pasan, pero `actions/deploy-pages` devuelve `Deployment failed, try again later.`, el CMD reintenta una sola vez los trabajos fallidos de la misma ejecución de Actions. Reutiliza el commit que ya subiste. Si vuelve a fallar o el error es distinto, el CMD muestra el enlace de la ejecución para revisar el detalle.

El mensaje `function not defined: pages/0` correspondía a un filtro que Windows PowerShell 5.1 pasaba a GitHub CLI sin las comillas internas. El iniciador ahora lee el JSON paginado y selecciona el flujo activo en PowerShell. Si un intento anterior ya habilitó Pages, el siguiente reutiliza esa configuración.

El HTTP 404 de la consulta de Pages significa que el sitio está ausente tras despublicarlo. El iniciador captura ese resultado en PowerShell 5.1 y 7. Puedes ejecutar `powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\scripts\probar-pages.ps1` para probar el manejo de 404 y 403 y la despublicación repetida con respuestas simuladas.

Para retirar el sitio de Internet, desde esta carpeta ejecuta:

```powershell
.\iniciar.cmd -Modo Despublicar -Repositorio VJDEXTRE/rosario-web
```

Este modo deshabilita GitHub Pages en el repositorio indicado y comprueba el resultado con la API. Conserva el repositorio, su visibilidad, los commits y los archivos. Repetirlo con Pages deshabilitado devuelve un aviso de éxito. Requiere acceso de administrador y GitHub CLI. El iniciador instala GitHub CLI si falta. Para recuperar el sitio, vuelve a ejecutar el modo `Publicar`.

El iniciador revisa permisos, rama predeterminada y fuente de Pages antes del push. Un 404 al consultar Pages, con acceso de administrador confirmado, hace que intente habilitar el sitio. Si GitHub rechaza esa operación, abre Settings → Pages, selecciona GitHub Actions como fuente y vuelve a ejecutar el CMD. El iniciador espera que el workflow figure como activo antes de lanzarlo y luego verifica el resultado de Actions.

## Regenerar el contenido

Se requiere Python y Pillow con soporte WebP. Desde esta carpeta:

```powershell
python -m pip install Pillow
python scripts/extraer.py ..
pnpm test
```

El argumento apunta a la carpeta que contiene los cuatro `Misterios … - CEMI.pptx` originales. El extractor lee el orden declarado en Open XML, copia las capas de imágenes y los párrafos editables, y genera WebP a calidad 92 con resolución y transparencia conservadas. La deduplicación usa el SHA-256 del recurso fuente. Las ejecuciones reutilizan los recursos existentes.

La transcripción comprende el texto editable. Las oraciones rasterizadas se leen dentro de su imagen y no están disponibles como texto para lectores de pantalla. El visor reproduce el encuadre y las capas principales, con tipografía web aproximada para cajas editables. Animaciones, transiciones y efectos de PowerPoint quedan fuera de este visor estático.
