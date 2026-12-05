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

Haz doble clic en `iniciar.cmd`. Requiere Node.js 24 o superior y pnpm o npm disponibles en el PATH. En el primer arranque instala las dependencias del lockfile, ejecuta las pruebas, compila y abre el navegador en `http://127.0.0.1:4321/` cuando el servidor responde. Presiona Enter para detenerlo.

```powershell
.\iniciar.cmd -Puerto 4330
.\iniciar.cmd -Modo Verificar
```

`-SinAbrir` omite la apertura del navegador. Si PowerShell bloquea scripts, ejecuta el archivo con la política aprobada para tu equipo.

## Publicar en GitHub Pages

Instala Git y GitHub CLI. Crea en GitHub un repositorio vacío sin README inicial. Para Pages con GitHub Free, elige un repositorio público si tienes permiso para compartir el material.

```powershell
gh auth login --hostname github.com --git-protocol https --scopes workflow
.\iniciar.cmd -Modo Publicar -Repositorio TU_USUARIO/rosario-web
```

Este modo prueba y compila localmente, inicializa Git si hace falta, registra los archivos del proyecto, sube `main` y habilita Pages con GitHub Actions. Luego solicita el despliegue, espera el resultado y abre la URL publicada. Usa un repositorio dedicado y deja limpio el índice de Git antes de publicar. Si el remoto ya usa otra fuente, cambia **Settings → Pages → Source** a **GitHub Actions**. También puedes disparar **Publicar Rosario** manualmente desde Actions. Cada publicación es explícita.

Una vez abierto el enlace publicado en el celular, agrega un acceso desde el menú del navegador a la pantalla de inicio. Para revertir una actualización, usa `git revert` para su commit y vuelve a ejecutar el modo Publicar.

## Regenerar el contenido

Se requiere Python y Pillow con soporte WebP. Desde esta carpeta:

```powershell
python -m pip install Pillow
python scripts/extraer.py ..
pnpm test
```

El argumento apunta a la carpeta que contiene los cuatro `Misterios … - CEMI.pptx` originales. El extractor lee el orden declarado en Open XML, copia las capas de imágenes y los párrafos editables, y genera WebP a calidad 92 con resolución y transparencia conservadas. La deduplicación usa el SHA-256 del recurso fuente. Las ejecuciones reutilizan los recursos existentes.

La transcripción comprende el texto editable. Las oraciones rasterizadas se leen dentro de su imagen y no están disponibles como texto para lectores de pantalla. El visor reproduce el encuadre y las capas principales, con tipografía web aproximada para cajas editables. Animaciones, transiciones y efectos de PowerPoint quedan fuera de este visor estático.
