[CmdletBinding()]
param(
    [ValidateSet('Local', 'Publicar', 'Verificar')]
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
        throw "$Programa termino con codigo $LASTEXITCODE."
    }
}

Push-Location -LiteralPath $PSScriptRoot
$telemetriaAnterior = $env:ASTRO_TELEMETRY_DISABLED
$env:ASTRO_TELEMETRY_DISABLED = '1'
try {
    $node = (Get-Command node.exe -ErrorAction SilentlyContinue)
    if (-not $node -or (& node --version) -notmatch '^v(?:2[4-9]|[3-9][0-9]|[0-9]{3,})\.') {
        throw 'Instala Node.js 24 o superior, abre una nueva consola y vuelve a iniciar.'
    }
    $astro = 'node_modules/astro/astro.js'
    if (-not (Test-Path -LiteralPath $astro)) {
        if (Get-Command pnpm.cmd -ErrorAction SilentlyContinue) {
            Ejecutar pnpm.cmd @('install', '--frozen-lockfile')
        } elseif (Get-Command npx.cmd -ErrorAction SilentlyContinue) {
            Ejecutar npx.cmd @('--yes', 'pnpm@11.25.0', 'install', '--frozen-lockfile')
        } else {
            throw 'Instala pnpm 11.25.0 o agrega npm al PATH.'
        }
    }

    Ejecutar node @('--test')
    Ejecutar node @($astro, 'build', '--base', '/')

    if ($Modo -eq 'Verificar') { return }

    if ($Modo -eq 'Local') {
        $url = "http://127.0.0.1:$Puerto/"
        $oyente = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, $Puerto)
        try { $oyente.Start() } finally { $oyente.Stop() }

        $servidor = Start-Process -FilePath $node.Source -ArgumentList @(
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

    if (-not $Repositorio) { throw 'Indica -Repositorio USUARIO/REPOSITORIO.' }
    foreach ($programa in @('git', 'gh')) {
        if (-not (Get-Command $programa -ErrorAction SilentlyContinue)) {
            throw "Instala $programa y vuelve a ejecutar el modo Publicar."
        }
    }
    Ejecutar gh @('auth', 'status', '--hostname', 'github.com')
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
    Ejecutar gh @('repo', 'view', $Repositorio, '--json', 'nameWithOwner')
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

    $pagina = gh api "repos/$Repositorio/pages" 2>$null
    if ($LASTEXITCODE -ne 0) {
        Ejecutar gh @('api', '--method', 'POST', "repos/$Repositorio/pages", '-f', 'build_type=workflow')
    } elseif (($pagina | ConvertFrom-Json).build_type -ne 'workflow') {
        throw 'En Settings > Pages, selecciona GitHub Actions como fuente y repite.'
    }
    $desde = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ')
    $commit = Ejecutar git @('rev-parse', 'HEAD')
    Ejecutar gh @('workflow', 'run', 'pages.yml', '--repo', $Repositorio, '--ref', 'main')
    $ejecucion = $null
    for ($intento = 0; $intento -lt 20; $intento++) {
        $lista = Ejecutar gh @('run', 'list', '--repo', $Repositorio, '--workflow', 'pages.yml',
            '--branch', 'main', '--event', 'workflow_dispatch', '--commit', $commit,
            '--created', ">=$desde", '--limit', '1', '--json', 'databaseId')
        $ejecucion = ($lista | ConvertFrom-Json) | Select-Object -First 1
        if ($ejecucion) { break }
        Start-Sleep -Seconds 2
    }
    if (-not $ejecucion) {
        throw "Despliegue solicitado. Consulta https://github.com/$Repositorio/actions."
    }
    Ejecutar gh @('run', 'watch', [string]$ejecucion.databaseId, '--repo', $Repositorio, '--exit-status')
    $url = Ejecutar gh @('api', "repos/$Repositorio/pages", '--jq', '.html_url')
    if ($url -notmatch '^https://') { throw 'GitHub Pages no devolvio una URL HTTPS.' }
    Write-Host "Web publicada en $url"
    if (-not $SinAbrir) { Start-Process $url }
} catch {
    Write-Error -Message $_.Exception.Message -ErrorAction Continue
    exit 1
} finally {
    $env:ASTRO_TELEMETRY_DISABLED = $telemetriaAnterior
    Pop-Location
}
