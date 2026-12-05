[CmdletBinding()]
param(
    [ValidateSet('Local', 'Publicar', 'Despublicar', 'Verificar')]
    [string] $Modo = 'Local',
    [ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9_.-]+$')]
    [string] $Repositorio,
    [ValidateRange(1024, 65535)]
    [int] $Puerto = 4321,
    [switch] $SinAbrir
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Ejecutar {
    param([string] $Programa, [string[]] $Argumentos)
    & $Programa @Argumentos
    if ($LASTEXITCODE -ne 0) {
        $operacion = ($Argumentos | Select-Object -First 3) -join ' '
        throw "$Programa $operacion termino con codigo $LASTEXITCODE."
    }
}

function Actualizar-Path {
    $rutas = @(
        $env:Path
        [Environment]::GetEnvironmentVariable('Path', 'Machine')
        [Environment]::GetEnvironmentVariable('Path', 'User')
        "$env:ProgramFiles\nodejs"
        "$env:ProgramFiles\Git\cmd"
        "$env:ProgramFiles\GitHub CLI"
        "$env:LOCALAPPDATA\Programs\Git\cmd"
        "$env:LOCALAPPDATA\Microsoft\WinGet\Links"
        "$env:APPDATA\npm"
        (Join-Path $env:USERPROFILE '.cache\codex-runtimes\codex-primary-runtime\dependencies\bin\fallback')
    )
    $env:Path = (($rutas -join ';') -split ';' | Where-Object { $_ } | Select-Object -Unique) -join ';'
}

function Instalar-Requisito {
    param([string] $Id)
    if (-not (Get-Command winget.exe -ErrorAction SilentlyContinue)) {
        throw 'Windows necesita App Installer (WinGet). Actualizalo desde Microsoft Store y repite el CMD.'
    }
    Write-Host "Instalando $Id con WinGet..."
    Ejecutar winget.exe @('install', '--id', $Id, '--exact', '--source', 'winget',
        '--accept-package-agreements', '--accept-source-agreements')
    Actualizar-Path
}

function Conectar-GitHub {
    if (-not (Get-Command gh.exe -ErrorAction SilentlyContinue)) { Instalar-Requisito 'GitHub.cli' }
    gh auth status --hostname github.com
    if ($LASTEXITCODE -ne 0) {
        Ejecutar gh @('auth', 'login', '--hostname', 'github.com', '--git-protocol', 'https', '--web', '--scopes', 'workflow')
    }
}

function Consultar-Pages {
    param([string] $Endpoint)

    # Windows PowerShell 5.1 convierte stderr de programas nativos en ErrorRecord.
    # Capturarlo antes de decidir si el codigo de salida representa un fallo.
    $ErrorActionPreference = 'Continue'
    $PSNativeCommandUseErrorActionPreference = $false
    $respuesta = @(& gh api $Endpoint 2>&1)
    $codigo = $LASTEXITCODE

    if ($codigo -eq 0) {
        return ($respuesta -join "`n" | ConvertFrom-Json)
    }
    if (($respuesta -join ' ') -match 'HTTP 404\b') { return $null }
    throw "No se pudo consultar Pages ($codigo): $($respuesta -join ' ')"
}

function Esperar-DesplieguePages {
    param([string] $Destino, [string] $Id)

    $url = "https://github.com/$Destino/actions/runs/$Id"
    gh run watch $Id --repo $Destino --exit-status
    if ($LASTEXITCODE -eq 0) { return }

    $estado = Ejecutar gh @('run', 'view', $Id, '--repo', $Destino, '--json', 'conclusion') |
        ConvertFrom-Json
    if ($estado.conclusion -eq 'failure') {
        $registro = Ejecutar gh @('run', 'view', $Id, '--repo', $Destino, '--log-failed')
        if (($registro -join "`n") -match '(?im)Run actions/deploy-pages@[^\t\r\n]+\t[^\r\n]*##\[error\]Deployment failed, try again later\.') {
            Write-Host "GitHub Pages pidio reintentar. Repitiendo una vez la ejecucion $Id."
            Ejecutar gh @('run', 'rerun', $Id, '--repo', $Destino, '--failed')
            gh run watch $Id --repo $Destino --exit-status
            if ($LASTEXITCODE -eq 0) { return }
        }
    }
    throw "GitHub Actions no confirmo la publicacion. Revisa $url"
}

function Buscar-FlujoPages {
    param([string] $Destino)

    # --slurp entrega todas las paginas como un unico arreglo JSON.
    $paginas = Ejecutar gh @('api', '--paginate', '--slurp', "repos/$Destino/actions/workflows") |
        ConvertFrom-Json
    foreach ($pagina in $paginas) {
        foreach ($flujo in $pagina.workflows) {
            if ($flujo.path -eq '.github/workflows/pages.yml' -and $flujo.state -eq 'active') {
                return [string]$flujo.id
            }
        }
    }
}

function Despublicar-Pages {
    param([string] $Destino)
    $permiso = Ejecutar gh @('repo', 'view', $Destino, '--json', 'viewerPermission', '--jq', '.viewerPermission')
    if ($permiso -ne 'ADMIN') { throw 'La cuenta necesita acceso de administrador al repositorio.' }
    $endpoint = "repos/$Destino/pages"
    if ($null -eq (Consultar-Pages $endpoint)) {
        Write-Host "GitHub Pages ya esta deshabilitado en $Destino."
        return
    }
    Ejecutar gh @('api', '--method', 'DELETE', $endpoint)
    if ($null -ne (Consultar-Pages $endpoint)) {
        throw 'GitHub no confirmo que Pages quedo deshabilitado.'
    }
    Write-Host "GitHub Pages despublicado en $Destino."
}

function Buscar-Node {
    $runtime = Join-Path $env:USERPROFILE '.cache\codex-runtimes\codex-primary-runtime\dependencies'
    $rutas = @(
        Get-Command node.exe -All -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source
        Join-Path $runtime 'node\bin\node.exe'
    )
    foreach ($ruta in ($rutas | Select-Object -Unique)) {
        if ((Test-Path -LiteralPath $ruta -PathType Leaf) -and
            (& $ruta --version) -match '^v(\d+)\.' -and [int]$Matches[1] -ge 24) {
            return $ruta
        }
    }
}

Push-Location -LiteralPath $PSScriptRoot
$pathAnterior = $env:Path
$telemetriaAnterior = $env:ASTRO_TELEMETRY_DISABLED
$env:ASTRO_TELEMETRY_DISABLED = '1'
try {
    if ($Modo -in @('Publicar', 'Despublicar') -and -not $Repositorio) {
        throw 'Indica -Repositorio USUARIO/REPOSITORIO.'
    }
    Actualizar-Path
    if ($Modo -eq 'Despublicar') {
        Conectar-GitHub
        Despublicar-Pages $Repositorio
        return
    }
    $node = Buscar-Node
    if (-not $node) {
        Instalar-Requisito 'OpenJS.NodeJS.LTS'
        $node = Buscar-Node
    }
    if (-not $node) { throw 'WinGet termino, pero no se encontro Node.js 24 o superior.' }
    $env:Path = "$(Split-Path -Parent $node);$env:Path"
    Write-Host "Node.js $(& $node --version) en $node"
    $astro = 'node_modules/astro/astro.js'
    if (-not (Test-Path -LiteralPath $astro)) {
        if (Get-Command npx.cmd -ErrorAction SilentlyContinue) {
            Ejecutar npx.cmd @('--yes', 'pnpm@11.25.0', 'install', '--frozen-lockfile')
        } elseif (Get-Command pnpm.cmd -ErrorAction SilentlyContinue) {
            Ejecutar pnpm.cmd @('install', '--frozen-lockfile')
        } else {
            Instalar-Requisito 'OpenJS.NodeJS.LTS'
            Ejecutar npx.cmd @('--yes', 'pnpm@11.25.0', 'install', '--frozen-lockfile')
        }
    }

    Ejecutar $node @('--test')
    Ejecutar $node @($astro, 'build', '--base', '/')

    if ($Modo -eq 'Verificar') { return }

    if ($Modo -eq 'Local') {
        $url = "http://127.0.0.1:$Puerto/"
        $oyente = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, $Puerto)
        try { $oyente.Start() } finally { $oyente.Stop() }

        $servidor = Start-Process -FilePath $node -ArgumentList @(
            $astro, 'preview', '--base', '/', '--host', '127.0.0.1', '--port', "$Puerto"
        ) -WorkingDirectory $PSScriptRoot -WindowStyle Hidden -PassThru
        try {
            $listo = $false
            for ($intento = 0; $intento -lt 40; $intento++) {
                if ($servidor.HasExited) { throw 'Astro no pudo iniciar el servidor.' }
                try {
                    $respuesta = Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 2
                    $listo = $respuesta.StatusCode -eq 200 -and $respuesta.Content.Contains('Rosario de hoy')
                } catch {
                    Start-Sleep -Milliseconds 250
                }
                if ($listo) { break }
            }
            if (-not $listo) { throw 'La web local no respondio a tiempo.' }
            Write-Host "Web local disponible en $url"
            if (-not $SinAbrir) { Start-Process $url }
            [void](Read-Host 'Presiona Enter para detener el servidor')
        } finally {
            if (-not $servidor.HasExited) { Stop-Process -InputObject $servidor }
        }
        return
    }

    if (-not (Get-Command git.exe -ErrorAction SilentlyContinue)) { Instalar-Requisito 'Git.Git' }
    Conectar-GitHub
    if (-not (Test-Path -LiteralPath '.git')) { Ejecutar git @('init', '-b', 'main') }
    $rama = git branch --show-current
    if ($rama -ne 'main') { throw 'El modo Publicar requiere la rama main.' }

    $destino = "https://github.com/$Repositorio.git"
    $remotos = @(git remote)
    if ($remotos -contains 'origin') {
        if ((git remote get-url origin) -ne $destino -or (git remote get-url --push origin) -ne $destino) {
            throw 'El remoto origin difiere del repositorio indicado.'
        }
    } else {
        Ejecutar git @('remote', 'add', 'origin', $destino)
    }
    $repo = Ejecutar gh @('repo', 'view', $Repositorio, '--json', 'viewerPermission,defaultBranchRef') |
        ConvertFrom-Json
    if ($repo.viewerPermission -ne 'ADMIN') { throw 'La cuenta necesita acceso de administrador al repositorio.' }
    if ($repo.defaultBranchRef -and $repo.defaultBranchRef.name -ne 'main') {
        throw 'La rama predeterminada de GitHub debe ser main.'
    }
    $pagina = Consultar-Pages "repos/$Repositorio/pages"
    $crearPagina = $null -eq $pagina
    if (-not $crearPagina -and $pagina.build_type -ne 'workflow') {
        throw "En https://github.com/$Repositorio/settings/pages selecciona GitHub Actions como fuente."
    }
    Ejecutar gh @('auth', 'setup-git', '--hostname', 'github.com')
    git diff --cached --quiet
    if ($LASTEXITCODE -ne 0) { throw 'Deja limpio el indice Git antes de publicar.' }
    Ejecutar git @('add', '--', 'src', 'public', 'scripts', 'test', '.github',
        '.gitignore', 'astro.config.mjs', 'package.json', 'pnpm-lock.yaml',
        'pnpm-workspace.yaml', 'README.md', 'iniciar.cmd', 'iniciar.ps1')
    git diff --cached --quiet
    if ($LASTEXITCODE -eq 1) { Ejecutar git @('commit', '-m', 'Actualizar Rosario web') }
    elseif ($LASTEXITCODE -ne 0) { throw 'No se pudo comprobar el indice Git.' }
    Ejecutar git @('push', '-u', 'origin', 'main')

    if ($crearPagina) {
        try {
            Ejecutar gh @('api', '--method', 'POST', "repos/$Repositorio/pages", '-f', 'build_type=workflow')
        } catch {
            throw "GitHub rechazo habilitar Pages. Abre https://github.com/$Repositorio/settings/pages, selecciona GitHub Actions y repite. $($_.Exception.Message)"
        }
    }
    $idFlujo = $null
    for ($intento = 0; $intento -lt 12; $intento++) {
        $idFlujo = Buscar-FlujoPages $Repositorio
        if ($idFlujo) { break }
        Start-Sleep -Seconds 3
    }
    if (-not $idFlujo) { throw "No se encontro el flujo activo. Revisa https://github.com/$Repositorio/actions." }
    $desde = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ')
    $commit = Ejecutar git @('rev-parse', 'HEAD')
    Ejecutar gh @('workflow', 'run', [string]$idFlujo, '--repo', $Repositorio, '--ref', 'main')
    $ejecucion = $null
    for ($intento = 0; $intento -lt 20; $intento++) {
        $lista = Ejecutar gh @('run', 'list', '--repo', $Repositorio, '--workflow', [string]$idFlujo,
            '--branch', 'main', '--event', 'workflow_dispatch', '--commit', $commit,
            '--created', ">=$desde", '--limit', '1', '--json', 'databaseId')
        $ejecucion = ($lista | ConvertFrom-Json) | Select-Object -First 1
        if ($ejecucion) { break }
        Start-Sleep -Seconds 2
    }
    if (-not $ejecucion) {
        throw "Despliegue solicitado. Consulta https://github.com/$Repositorio/actions."
    }
    Esperar-DesplieguePages $Repositorio ([string]$ejecucion.databaseId)
    $url = Ejecutar gh @('api', "repos/$Repositorio/pages", '--jq', '.html_url')
    if ($url -notmatch '^https://') { throw 'GitHub Pages no devolvio una URL HTTPS.' }
    Write-Host "Web publicada en $url"
    if (-not $SinAbrir) { Start-Process $url }
} catch {
    Write-Error -Message $_.Exception.Message -ErrorAction Continue
    exit 1
} finally {
    $env:Path = $pathAnterior
    $env:ASTRO_TELEMETRY_DISABLED = $telemetriaAnterior
    Pop-Location
}
