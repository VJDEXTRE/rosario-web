$ErrorActionPreference = 'Stop'
$tokens = $null
$errores = $null
$ruta = Join-Path $PSScriptRoot '../iniciar.ps1'
$ast = [System.Management.Automation.Language.Parser]::ParseFile($ruta, [ref]$tokens, [ref]$errores)
if ($errores) { throw ($errores -join ' ') }
$funciones = $ast.FindAll({
    param($nodo)
    $nodo -is [System.Management.Automation.Language.FunctionDefinitionAst]
}, $false)
foreach ($funcion in $funciones) { . ([scriptblock]::Create($funcion.Extent.Text)) }

function gh {
    if ($args[0] -eq 'run') {
        $global:LASTEXITCODE = 0
        switch ($args[1]) {
            'watch' {
                if ($script:reintentos -eq 0 -or $script:falloPersistente) { $global:LASTEXITCODE = 1 }
            }
            'rerun' { $script:reintentos++ }
            'view' {
                if ($args -contains '--log-failed') { return $script:registro }
                return '{"conclusion":"failure"}'
            }
        }
        return
    }
    if ($args -contains '--slurp') {
        $global:LASTEXITCODE = 0
        if ($args -contains '--jq') { throw 'No se debe pasar un filtro jq al ejecutar gh.' }
        return '[{"workflows":[{"id":1,"path":".github/workflows/pages.yml","state":"disabled_manually"}]},{"workflows":[{"id":442400879,"path":".github/workflows/pages.yml","state":"active"}]}]'
    }
    if ($args[0] -eq 'repo') { $global:LASTEXITCODE = 0; return 'ADMIN' }
    if ($args -contains 'DELETE') {
        $script:publicado = $false
        $script:borrados++
        $global:LASTEXITCODE = 0
        return
    }
    if ($script:denegado) { cmd.exe /d /c 'echo HTTP 403 1>&2 & exit /b 1'; return }
    if ($script:publicado) {
        $global:LASTEXITCODE = 0
        return '{"build_type":"workflow"}'
    }
    cmd.exe /d /c 'echo gh: Not Found ^(HTTP 404^) 1>&2 & exit /b 1'
}

$script:publicado = $false
$script:denegado = $false
$script:borrados = 0
if ((Buscar-FlujoPages 'prueba/rosario') -ne '442400879') { throw 'No se encontro el flujo activo en la segunda pagina.' }
if ($null -ne (Consultar-Pages 'repos/prueba/rosario/pages')) { throw 'Se esperaba sitio ausente.' }
Despublicar-Pages 'prueba/rosario'
$script:publicado = $true
if ((Consultar-Pages 'repos/prueba/rosario/pages').build_type -ne 'workflow') { throw 'Se esperaba sitio activo.' }
Despublicar-Pages 'prueba/rosario'
Despublicar-Pages 'prueba/rosario'
if ($script:borrados -ne 1) { throw 'Se esperaba una sola despublicacion.' }
$script:denegado = $true
$rechazado = $false
try { Consultar-Pages 'repos/prueba/rosario/pages' } catch {
    $rechazado = $_.Exception.Message -match 'HTTP 403'
}
if (-not $rechazado) { throw 'Un 403 debe detener la operacion.' }
$script:registro = "publicar`tRun actions/deploy-pages@v4`t2026-12-05T22:14:21Z ##[error]Deployment failed, try again later."
$script:reintentos = 0
$script:falloPersistente = $false
Esperar-DesplieguePages 'prueba/rosario' '123'
if ($script:reintentos -ne 1) { throw 'Se esperaba un reintento.' }
foreach ($registro in @($script:registro, 'Error de compilacion')) {
    $script:registro = $registro
    $script:reintentos = 0
    $script:falloPersistente = $true
    $rechazado = $false
    try { Esperar-DesplieguePages 'prueba/rosario' '123' } catch {
        $rechazado = $_.Exception.Message -match '/actions/runs/123'
    }
    $esperados = [int]($registro -match 'try again later')
    if (-not $rechazado -or $script:reintentos -ne $esperados) { throw 'Manejo de fallo incorrecto.' }
}
Write-Host 'Pruebas de Pages aprobadas.'
