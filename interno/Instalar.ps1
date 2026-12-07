# Instala QuietRadianes para el usuario actual (sin permisos de administrador) y deja su icono en el escritorio.
param(
  [string]$Destino = (Join-Path $env:LOCALAPPDATA 'QuietRadianes'),
  [switch]$SinAccesos,    # para pruebas: no crea iconos ni entrada de desinstalación
  [switch]$SinAbrir,
  [switch]$SinPausa,
  [switch]$Ventana        # lo usa el instalador .exe: pregunta y avisa con ventanas, sin consola
)
$ErrorActionPreference = 'Stop'
if ($Ventana) {
  $SinPausa = $true
  Add-Type -AssemblyName System.Windows.Forms
  [System.Windows.Forms.Application]::EnableVisualStyles()
}
function Show-Cuadro([string]$texto, [string]$botones = 'OK', [string]$icono = 'Information') {
  $delante = New-Object System.Windows.Forms.Form   # para que el aviso no quede detrás de otras ventanas
  $delante.TopMost = $true
  try { [System.Windows.Forms.MessageBox]::Show($delante, $texto, 'QuietRadianes', $botones, $icono) } finally { $delante.Dispose() }
}
try {
  Write-Host ''
  Write-Host '== Instalar QuietRadianes ==' -ForegroundColor Green
  $abierta = $null
  if ([System.Threading.Mutex]::TryOpenExisting('Local\QuietRadianes-ventana', [ref]$abierta)) {
    $abierta.Dispose()
    throw 'QuietRadianes está abierta. Ciérrala y vuelve a ejecutar Instalar.'
  }
  $version = (Get-Content (Join-Path $PSScriptRoot 'version.txt') -Raw).Trim()
  $interno = Join-Path $Destino 'interno'
  $marca = Join-Path $interno 'version.txt'
  if ((Test-Path $marca) -and [version](Get-Content $marca -Raw).Trim() -gt [version]$version) {
    throw "En este equipo ya hay una versión más nueva que la de esta carpeta ($version). No se cambió nada."
  }
  if ($Ventana -and (Show-Cuadro "¿Instalar QuietRadianes $version en este equipo?" 'YesNo' 'Question') -ne 'Yes') { exit 0 }
  if ($PSScriptRoot -ne $interno) {
    New-Item -ItemType Directory $interno -Force | Out-Null
    Copy-Item (Join-Path $PSScriptRoot '*') $interno -Recurse -Force
    Get-ChildItem $interno -Recurse -File | Unblock-File
  }

  if (-not $SinAccesos) {
    $argumentos = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$(Join-Path $interno 'App.ps1')`""
    $shell = New-Object -ComObject WScript.Shell
    foreach ($carpeta in [Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs')) {
      $acceso = $shell.CreateShortcut((Join-Path $carpeta 'QuietRadianes.lnk'))
      $acceso.TargetPath = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
      $acceso.Arguments = $argumentos
      $acceso.WorkingDirectory = $Destino
      $acceso.IconLocation = (Join-Path $interno 'icono.ico') + ',0'
      $acceso.Description = 'Enviar a la DIAN los eventos de las facturas desde EmpreSis'
      $acceso.WindowStyle = 7
      $acceso.Save()
    }
    $reg = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\QuietRadianes'
    New-Item $reg -Force | Out-Null
    $datos = @{
      DisplayName = 'QuietRadianes'
      DisplayVersion = $version
      Publisher = 'Quiet115'
      DisplayIcon = Join-Path $interno 'icono.ico'
      InstallLocation = $Destino
      UninstallString = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $interno 'Desinstalar.ps1')`""
    }
    foreach ($k in $datos.Keys) { Set-ItemProperty $reg $k $datos[$k] }
    foreach ($k in 'NoModify', 'NoRepair') { New-ItemProperty $reg $k -Value 1 -PropertyType DWord -Force | Out-Null }
  }

  Write-Host ''
  Write-Host "Listo: versión $version instalada." -ForegroundColor Green
  if (-not $SinAccesos) { Write-Host 'Quedó el icono "QuietRadianes" en el escritorio. Desde ahora se abre desde ahí.' }
  Write-Host 'La carpeta que descargaste ya se puede borrar.'
  if ($Ventana) {
    $icono = if ($SinAccesos) { '' } else { "`n`nEl icono quedó en el escritorio." }
    [void](Show-Cuadro "QuietRadianes $version quedó instalada.$icono")
  }
  if (-not $SinAbrir) {
    Write-Host 'Abriendo la aplicación...'
    Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$(Join-Path $interno 'App.ps1')`"" -WindowStyle Hidden -WorkingDirectory $Destino
  }
} catch {
  Write-Host ''
  Write-Host "No se pudo instalar: $($_.Exception.Message)" -ForegroundColor Red
  if ($Ventana) { [void](Show-Cuadro "No se pudo instalar:`n`n$($_.Exception.Message)" 'OK' 'Warning'); exit 2 }
  $fallo = $true
}
if (-not $SinPausa) { Write-Host ''; Read-Host 'Pulsa Enter para cerrar' | Out-Null }
if ($fallo) { exit 1 }
