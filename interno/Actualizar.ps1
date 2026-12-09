# Baja de GitHub la versión indicada, la revisa entera y solo entonces reemplaza el programa.
# Se ejecuta únicamente cuando la persona pulsa "actualizar" en la ventana. Si algo falla, lanza un error
# y lo instalado queda como estaba. La carpeta 'resultados' no se toca.
param(
  [Parameter(Mandatory)][string]$Etiqueta,
  [string]$Raiz = (Split-Path $PSScriptRoot -Parent),
  [string]$Repo = 'Quiet115/QuietRadianes',
  [string]$ZipLocal                                  # para pruebas: no descarga
)
$ErrorActionPreference = 'Stop'
if ($Etiqueta -notmatch '^v?\d+(\.\d+){1,3}$') { throw "Etiqueta de versión no válida: $Etiqueta" }
$interno = Join-Path $Raiz 'interno'
$actual = [version](Get-Content (Join-Path $interno 'version.txt') -Raw).Trim()

$libre = $false
$turno = New-Object System.Threading.Mutex($true, 'Local\QuietRadianes-envio', [ref]$libre)
if (-not $libre) { $turno.Dispose(); throw 'Hay un envío en marcha. Actualiza cuando termine.' }

$trabajo = Join-Path ([IO.Path]::GetTempPath()) ('quietradianes-' + [Guid]::NewGuid().ToString('N'))

# Baja un archivo probando varios caminos, porque en algunas redes no se llega a todos los servidores de GitHub
# (los archivos de las versiones se sirven desde otro servidor que algunas redes bloquean). Si ninguno sirve, el
# mensaje dice cuál falló y por qué.
function Get-Archivo([string[]]$direcciones, [string]$destino, [int]$minimo = 20000) {
  $fallos = @()
  $curl = Join-Path $env:SystemRoot 'System32\curl.exe'
  foreach ($u in $direcciones) {
    $servidor = ([uri]$u).Host
    if (Test-Path $destino) { Remove-Item $destino -Force -ErrorAction SilentlyContinue }
    try {
      Invoke-WebRequest $u -OutFile $destino -UseBasicParsing -Headers @{ 'User-Agent' = 'QuietRadianes' } -TimeoutSec 120
      if ((Get-Item $destino).Length -ge $minimo) { return }
      $fallos += "${servidor}: llegó un archivo demasiado pequeño"
    } catch { $fallos += "${servidor}: $($_.Exception.Message)" }
    # Otro programa de red de Windows: a veces pasa donde PowerShell no.
    if (Test-Path $curl) {
      if (Test-Path $destino) { Remove-Item $destino -Force -ErrorAction SilentlyContinue }
      try {
        $p = Start-Process $curl -ArgumentList @('-L', '--fail', '--silent', '--ssl-no-revoke', '--max-time', '120', '-o', "`"$destino`"", "`"$u`"") -Wait -PassThru -WindowStyle Hidden
        if ($p.ExitCode -eq 0 -and (Test-Path $destino) -and (Get-Item $destino).Length -ge $minimo) { return }
        $fallos += "$servidor (curl): código $($p.ExitCode)"
      } catch { $fallos += "$servidor (curl): $($_.Exception.Message)" }
    }
  }
  throw "No pude descargar la versión nueva. Probé: $($fallos -join ' | '). Si en el navegador de este equipo sí abre github.com, descarga a mano el instalador de la última versión y ábrelo; si no, esta red bloquea GitHub."
}
try {
  New-Item -ItemType Directory $trabajo -Force | Out-Null
  $zip = $ZipLocal
  if (-not $zip) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $zip = Join-Path $trabajo 'nueva.zip'
    # El ZIP que se adjunta a cada versión (no el del código): así el código no necesita ser público.
    Get-Archivo @(
      "https://github.com/$Repo/releases/download/$Etiqueta/QuietRadianes-$($Etiqueta -replace '^v', '').zip",
      "https://github.com/$Repo/archive/refs/tags/$Etiqueta.zip"   # el código de esa versión, desde otro servidor
    ) $zip
  }
  $sacado = Join-Path $trabajo 'zip'
  Expand-Archive $zip -DestinationPath $sacado -Force

  $marca = Get-ChildItem $sacado -Recurse -Filter version.txt | Where-Object { $_.Directory.Name -eq 'interno' } | Select-Object -First 1
  if (-not $marca) { throw 'La descarga no parece ser este programa.' }
  $nuevo = $marca.Directory.FullName
  foreach ($f in 'App.ps1', 'Enviar.ps1', 'Comun.ps1', 'Actualizar.ps1', 'Instalar.ps1', 'Desinstalar.ps1', 'icono.ico',
      'plantillas\dian.png', 'plantillas\carpeta.png', 'plantillas\aceptar.png', 'plantillas\cancelar.png') {
    if (-not (Test-Path (Join-Path $nuevo $f))) { throw "A la descarga le falta $f." }
  }
  $version = [version](Get-Content $marca.FullName -Raw).Trim()
  if ($version -ne [version]($Etiqueta -replace '^v', '')) { throw "La descarga dice ser la versión $version y se pidió $Etiqueta." }
  if ($version -le $actual) { throw "Ya tienes la versión $actual." }
  foreach ($g in Get-ChildItem $nuevo -Filter *.ps1) {
    $errores = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($g.FullName, [ref]$null, [ref]$errores)
    if ($errores) { throw "El archivo $($g.Name) de la descarga está dañado." }
  }

  $respaldo = Join-Path $Raiz 'interno.anterior'
  if (Test-Path $respaldo) { Remove-Item $respaldo -Recurse -Force }
  Copy-Item $interno $respaldo -Recurse
  try {
    Copy-Item (Join-Path $nuevo '*') $interno -Recurse -Force
  } catch {
    Copy-Item (Join-Path $respaldo '*') $interno -Recurse -Force
    throw
  }
  $reg = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\QuietRadianes'
  if ($Raiz -eq (Join-Path $env:LOCALAPPDATA 'QuietRadianes') -and (Test-Path $reg)) { Set-ItemProperty $reg DisplayVersion "$version" }
} finally {
  $turno.ReleaseMutex(); $turno.Dispose()
  if (Test-Path $trabajo) { Remove-Item $trabajo -Recurse -Force -ErrorAction SilentlyContinue }
}
