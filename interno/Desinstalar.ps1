# Quita el programa y sus iconos. Los resultados (el registro de lo enviado) se conservan.
param([switch]$Si)
$ErrorActionPreference = 'Stop'
$raiz = Split-Path $PSScriptRoot -Parent
Add-Type -AssemblyName System.Windows.Forms
function Show-Mensaje($texto) { if (-not $Si) { [void][System.Windows.Forms.MessageBox]::Show($texto, 'QuietRadianes') } }
try {
  if ($raiz -ne (Join-Path $env:LOCALAPPDATA 'QuietRadianes')) { throw "Esta no es la carpeta instalada ($raiz): no se borró nada." }
  $abierta = $null
  if ([System.Threading.Mutex]::TryOpenExisting('Local\QuietRadianes-ventana', [ref]$abierta)) { $abierta.Dispose(); throw 'Cierra primero QuietRadianes.' }
  if (-not $Si -and [System.Windows.Forms.MessageBox]::Show('¿Quitar QuietRadianes de este equipo?', 'QuietRadianes', 'YesNo', 'Question') -ne 'Yes') { return }
  foreach ($carpeta in [Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs')) {
    $acceso = Join-Path $carpeta 'QuietRadianes.lnk'
    if (Test-Path $acceso) { Remove-Item $acceso -Force }
  }
  $reg = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\QuietRadianes'
  if (Test-Path $reg) { Remove-Item $reg -Recurse -Force }
  foreach ($d in 'interno.anterior', 'interno') {
    $ruta = Join-Path $raiz $d
    if (Test-Path $ruta) { Remove-Item $ruta -Recurse -Force }
  }
  Show-Mensaje "Quitado. El registro de lo enviado sigue en:`n$(Join-Path $raiz 'resultados')"
} catch {
  Show-Mensaje "No se pudo desinstalar: $($_.Exception.Message)"
  exit 1
}
