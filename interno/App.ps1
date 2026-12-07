# Ventana de QuietRadianes: muestra las facturas por subir y lanza el motor (Enviar.ps1) en segundo plano.
# La ventana no toca EmpreSis: todo lo que se envía a la DIAN pasa por el motor.
param(
  [string]$Proceso = 'EmpreSis',                                    # para pruebas
  [string]$Ajustes = (Join-Path $env:LOCALAPPDATA 'RadianEnvio'),
  [string]$Repo = 'Quiet115/QuietRadianes',
  [switch]$SinBuscarActualizacion
)
$ErrorActionPreference = 'Stop'
$raiz = Split-Path $PSScriptRoot -Parent
$salida = Join-Path $raiz 'resultados'
$registro = Join-Path $salida 'registro.txt'
$version = (Get-Content (Join-Path $PSScriptRoot 'version.txt') -Raw).Trim()

Add-Type -AssemblyName System.Windows.Forms, System.Drawing, System.IO.Compression.FileSystem
Add-Type -Namespace Radian -Name Ventana -MemberDefinition @'
[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
[DllImport("user32.dll")] public static extern bool AllowSetForegroundWindow(int pid);
[DllImport("user32.dll")] public static extern bool SetForegroundWindow(System.IntPtr h);
'@
[void][Radian.Ventana]::SetProcessDPIAware()
[System.Windows.Forms.Application]::EnableVisualStyles()
. (Join-Path $PSScriptRoot 'Comun.ps1')

$titulo = 'QuietRadianes'
function Show-Mensaje([string]$texto, [string]$icono = 'Information') {
  [void][System.Windows.Forms.MessageBox]::Show($texto, $titulo, 'OK', $icono)
}
$primera = $false
$unica = New-Object System.Threading.Mutex($true, 'Local\QuietRadianes-ventana', [ref]$primera)
if (-not $primera) { Show-Mensaje 'QuietRadianes ya está abierta: búscala en la barra de tareas.'; return }
New-Item -ItemType Directory $salida, $Ajustes -Force | Out-Null

$g = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero)
$escala = $g.DpiX / 96; $g.Dispose()
function px([int]$n) { [int]($n * $escala) }
function New-Tam([int]$ancho, [int]$alto) { New-Object System.Drawing.Size((px $ancho), (px $alto)) }
function New-Margen([int]$i, [int]$a, [int]$d, [int]$b) { New-Object System.Windows.Forms.Padding((px $i), (px $a), (px $d), (px $b)) }
$letra = New-Object System.Drawing.Font('Segoe UI', 9.5)
$letraGrande = New-Object System.Drawing.Font('Segoe UI Semibold', 11)
$icono = New-Object System.Drawing.Icon((Join-Path $PSScriptRoot 'icono.ico'))
$verde = [System.Drawing.Color]::FromArgb(0, 110, 70)

# ---------- EmpreSis y carpeta ----------
function Get-AppEmpreSis {
  Get-Process -Name $Proceso -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 -and $_.MainWindowTitle -like 'EmpreSis*' } | Select-Object -First 1
}
function Get-CarpetaEmpreSis {
  $app = Get-AppEmpreSis
  if ($app -and $app.Path) {
    $d = Join-Path (Split-Path $app.Path) 'FE\XmlGenerados'
    if (Test-Path $d) { return $d }
  }
  Get-ChildItem "$env:SystemDrive\" -Directory -ErrorAction SilentlyContinue |
    ForEach-Object { Join-Path $_.FullName 'FE\XmlGenerados' } | Where-Object { Test-Path $_ -ErrorAction SilentlyContinue } | Select-Object -First 1
}
$archivoAjuste = Join-Path $Ajustes 'carpeta.txt'
function Set-Carpeta([string]$dir) {
  $script:carpeta = (Get-Item $dir).FullName
  Set-Content $archivoAjuste $script:carpeta -Encoding UTF8
  $script:firma = $null
  Update-Lista
}

# ---------- Ventana principal ----------
$form = New-Object System.Windows.Forms.Form
$form.Text = $titulo
$form.Icon = $icono
$form.Font = $letra
$form.ClientSize = New-Tam 940 560
$form.MinimumSize = New-Tam 760 420
$form.StartPosition = 'CenterScreen'
$form.KeyPreview = $true

$tabla = New-Object System.Windows.Forms.TableLayoutPanel
$tabla.Dock = 'Fill'; $tabla.Padding = New-Margen 12 10 12 10
$tabla.ColumnCount = 1; $tabla.RowCount = 5
[void]$tabla.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 100)))
foreach ($estilo in 'AutoSize', 'AutoSize', 'Percent', 'AutoSize', 'AutoSize') {
  [void]$tabla.RowStyles.Add((New-Object System.Windows.Forms.RowStyle($estilo, 100)))
}
$form.Controls.Add($tabla)

function New-Fila {
  $f = New-Object System.Windows.Forms.TableLayoutPanel
  $f.AutoSize = $true; $f.Dock = 'Fill'; $f.Margin = New-Margen 0 2 0 2; $f.RowCount = 1
  $f
}
function New-Etiqueta([string]$texto) {
  $l = New-Object System.Windows.Forms.Label
  $l.Text = $texto; $l.AutoSize = $true; $l.Anchor = 'Left'
  $l
}
function New-Boton([string]$texto) {
  $b = New-Object System.Windows.Forms.Button
  $b.Text = $texto; $b.AutoSize = $true; $b.Padding = New-Margen 8 3 8 3; $b.UseVisualStyleBackColor = $true
  $b
}

# Fila 1: carpeta
$filaCarpeta = New-Fila
$filaCarpeta.ColumnCount = 3
[void]$filaCarpeta.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('AutoSize')))
[void]$filaCarpeta.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 100)))
[void]$filaCarpeta.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('AutoSize')))
$cajaCarpeta = New-Object System.Windows.Forms.TextBox
$cajaCarpeta.ReadOnly = $true; $cajaCarpeta.Anchor = 'Left, Right'; $cajaCarpeta.AccessibleName = 'Carpeta de los radianes'
$botonCambiar = New-Boton '&Cambiar carpeta...'
$filaCarpeta.Controls.Add((New-Etiqueta 'Carpeta de los radianes:'), 0, 0)
$filaCarpeta.Controls.Add($cajaCarpeta, 1, 0)
$filaCarpeta.Controls.Add($botonCambiar, 2, 0)
$tabla.Controls.Add($filaCarpeta, 0, 0)

# Fila 2: resumen y aviso de versión nueva
$filaResumen = New-Fila
$filaResumen.ColumnCount = 2
[void]$filaResumen.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 100)))
[void]$filaResumen.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('AutoSize')))
$resumen = New-Etiqueta ''
$resumen.Font = $letraGrande
$enlaceNueva = New-Object System.Windows.Forms.LinkLabel
$enlaceNueva.AutoSize = $true; $enlaceNueva.Anchor = 'Right'; $enlaceNueva.Visible = $false
$filaResumen.Controls.Add($resumen, 0, 0)
$filaResumen.Controls.Add($enlaceNueva, 1, 0)
$tabla.Controls.Add($filaResumen, 0, 1)

# Fila 3: facturas
$lista = New-Object System.Windows.Forms.ListView
$lista.Dock = 'Fill'; $lista.View = 'Details'; $lista.FullRowSelect = $true; $lista.ShowItemToolTips = $true
$lista.HideSelection = $false; $lista.AccessibleName = 'Facturas'
foreach ($col in @(@('Factura', 105, 'Left'), @('Proveedor', 300, 'Left'), @('Fecha', 90, 'Left'), @('Total', 100, 'Right'), @('Estado', 300, 'Left'))) {
  [void]$lista.Columns.Add($col[0], (px $col[1]), $col[2])
}
$tabla.Controls.Add($lista, 0, 2)

# Fila 4: avisos
$aviso = New-Etiqueta ''
$aviso.ForeColor = [System.Drawing.Color]::FromArgb(150, 80, 0)
$tabla.Controls.Add($aviso, 0, 3)

# Fila 5: estado de EmpreSis y botones
$filaBotones = New-Fila
$filaBotones.ColumnCount = 4
[void]$filaBotones.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 100)))
foreach ($i in 1..3) { [void]$filaBotones.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('AutoSize'))) }
$estadoApp = New-Etiqueta ''
$botonLista = New-Boton '&Actualizar lista (F5)'
$botonResultados = New-Boton '&Ver resultados'
$botonEnviar = New-Boton '&Enviar a la DIAN'
$botonEnviar.Font = $letraGrande
$filaBotones.Controls.Add($estadoApp, 0, 0)
$filaBotones.Controls.Add($botonLista, 1, 0)
$filaBotones.Controls.Add($botonResultados, 2, 0)
$filaBotones.Controls.Add($botonEnviar, 3, 0)
$tabla.Controls.Add($filaBotones, 0, 4)

# La columna Estado ocupa lo que sobre.
function Resize-Columnas {
  $usado = 0; foreach ($i in 0..3) { $usado += $lista.Columns[$i].Width }
  $lista.Columns[4].Width = [Math]::Max((px 220), $lista.ClientSize.Width - $usado - 4)
}
$lista.add_SizeChanged({ Resize-Columnas })

function Update-EstadoApp {
  if (Get-AppEmpreSis) { $estadoApp.Text = "EmpreSis abierto  ·  versión $version"; $estadoApp.ForeColor = $verde }
  else { $estadoApp.Text = "Abre EmpreSis para poder enviar  ·  versión $version"; $estadoApp.ForeColor = [System.Drawing.Color]::Firebrick }
}

# Qué hay en la carpeta ahora mismo: sirve para releer solo cuando cambia algo.
function Get-Firma {
  if (-not $script:carpeta -or -not (Test-Path $script:carpeta)) { return '-' }
  (Get-ZipsRadian $script:carpeta | ForEach-Object { "$($_.Name)|$($_.Length)|$($_.LastWriteTime.Ticks)" }) -join ';'
}

function Update-Lista {
  $script:firma = Get-Firma
  $script:facturas = @()
  $cajaCarpeta.Text = "$($script:carpeta)"
  $viejas = 0; $malas = 0
  $lista.BeginUpdate()
  $lista.Items.Clear()
  if ($script:carpeta -and (Test-Path $script:carpeta)) {
    foreach ($zip in (Get-ZipsRadian $script:carpeta | Sort-Object LastWriteTime)) {
      # El mismo filtro que usa el motor: factura legible y con el CUFE de su nombre.
      $f = try { Get-Factura $zip.FullName } catch { $null }
      if (-not $f -or ($f.Cufe -and $f.Cufe -ne $zip.BaseName)) { $malas++; continue }
      $script:facturas += $f
      $vieja = $zip.LastWriteTime.Date -lt (Get-Date).Date
      if ($vieja) { $viejas++ }
      $item = New-Object System.Windows.Forms.ListViewItem("$($f.Factura)")
      foreach ($v in $f.Proveedor, $f.Fecha, $f.Total, $(if ($vieja) { "Por enviar (descargada el $($zip.LastWriteTime.ToString('dd/MM')))" } else { 'Por enviar' })) { [void]$item.SubItems.Add("$v") }
      if ($vieja) { $item.BackColor = [System.Drawing.Color]::FromArgb(255, 243, 205) }
      [void]$lista.Items.Add($item)
    }
  }
  $lista.EndUpdate()
  Resize-Columnas
  $n = $script:facturas.Count
  $resumen.Text = if (-not $script:carpeta) { 'Elige la carpeta donde ponen los radianes' }
    elseif ($n -eq 0) { 'No hay facturas por subir en esta carpeta' }
    elseif ($n -eq 1) { '1 factura por subir' } else { "$n facturas por subir" }
  $avisos = @()
  if ($viejas) { $avisos += "Ojo: en amarillo, $(if ($viejas -eq 1) { '1 factura que está' } else { "$viejas facturas que están" }) en la carpeta desde antes de hoy. Todo lo de la lista se envía." }
  if ($malas) { $avisos += "$malas ZIP no se pudieron leer y no se envían." }
  $aviso.Text = $avisos -join '  '
  $botonEnviar.Text = if ($n -gt 0) { "&Enviar $n a la DIAN" } else { '&Enviar a la DIAN' }
  $botonEnviar.Enabled = $n -gt 0
}

# ---------- Elegir carpeta ----------
function Select-OtraCarpeta {
  $d = New-Object System.Windows.Forms.FolderBrowserDialog
  $d.Description = 'Carpeta donde ponen los radianes por subir'
  if ($script:carpeta) { $d.SelectedPath = $script:carpeta }
  if ($d.ShowDialog($form) -eq 'OK') { Set-Carpeta $d.SelectedPath }
  $d.Dispose()
}
$botonCambiar.add_Click({
  $menu = New-Object System.Windows.Forms.ContextMenuStrip
  $menu.Font = $letra
  $deEmpreSis = Get-CarpetaEmpreSis
  foreach ($d in (Get-CarpetasProbables $deEmpreSis $script:carpeta)) {
    $marca = if ($deEmpreSis -and $d -eq $deEmpreSis) { '  (la de EmpreSis)' } else { '' }
    $op = $menu.Items.Add("$($d -replace '&', '&&')  [$((Get-ZipsRadian $d).Count) ZIP de facturas]$marca")
    $op.Tag = $d
    $op.Checked = $d -eq $script:carpeta
    $op.add_Click({ param($quien) Set-Carpeta $quien.Tag })
  }
  [void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
  $otra = $menu.Items.Add('Buscar otra carpeta...')
  $otra.add_Click({ Select-OtraCarpeta })
  $menu.Show($botonCambiar, 0, $botonCambiar.Height)
})
$botonLista.add_Click({ $script:firma = $null; Update-Lista })
$botonResultados.add_Click({ Start-Process explorer.exe "`"$salida`"" })
$form.add_KeyDown({ param($quien, $e) if ($e.KeyCode -eq 'F5') { $script:firma = $null; Update-Lista; $e.Handled = $true } })

# ---------- Ventanita de avance (abajo a la derecha, para no tapar EmpreSis) ----------
$avance = New-Object System.Windows.Forms.Form
$avance.Text = "$titulo - enviando"
$avance.Icon = $icono
$avance.Font = $letra
$avance.FormBorderStyle = 'FixedSingle'
$avance.MaximizeBox = $false
$avance.TopMost = $true
$avance.StartPosition = 'Manual'
$avance.ClientSize = New-Tam 400 168
$pila = New-Object System.Windows.Forms.FlowLayoutPanel
$pila.Dock = 'Fill'; $pila.FlowDirection = 'TopDown'; $pila.WrapContents = $false; $pila.Padding = New-Margen 10 6 10 6
$avance.Controls.Add($pila)
$avCuenta = New-Etiqueta ''; $avCuenta.Font = $letraGrande
$avFactura = New-Etiqueta ''; $avFactura.AutoSize = $false; $avFactura.Size = New-Tam 376 20; $avFactura.AutoEllipsis = $true
$avPaso = New-Etiqueta ''; $avPaso.AutoSize = $false; $avPaso.Size = New-Tam 376 36
$barra = New-Object System.Windows.Forms.ProgressBar; $barra.Size = New-Tam 376 12
$botonDetener = New-Boton '&Detener antes del siguiente envío'
foreach ($c in $avCuenta, $avFactura, $avPaso, $barra, $botonDetener) { $pila.Controls.Add($c) }

$archivoParar = Join-Path $salida 'parar.txt'
function Stop-Envio {
  Set-Content $archivoParar 'parar'
  $botonDetener.Enabled = $false
  $botonDetener.Text = 'Deteniendo...'
}
$botonDetener.add_Click({ Stop-Envio })
$avance.add_FormClosing({ param($quien, $e)
  # Cerrar la ventanita no puede dejar el envío corriendo sin control: equivale a Detener.
  if ($script:motor -and -not $script:motor.HasExited) { $e.Cancel = $true; Stop-Envio }
})

# Lo nuevo del registro desde la última lectura (sin bloquear al motor, que sigue escribiendo).
function Read-Nuevo {
  if (-not (Test-Path $registro)) { return @() }
  $s = New-Object IO.FileStream($registro, 'Open', 'Read', 'ReadWrite, Delete')
  try {
    if ($s.Length -le $script:leido) { return @() }
    [void]$s.Seek($script:leido, 'Begin')
    $bytes = New-Object byte[] ($s.Length - $script:leido)
    $n = $s.Read($bytes, 0, $bytes.Length)
  } finally { $s.Dispose() }
  $texto = [Text.Encoding]::UTF8.GetString($bytes, 0, $n)
  $fin = $texto.LastIndexOf("`n")
  if ($fin -lt 0) { return @() }
  $texto = $texto.Substring(0, $fin + 1)
  $script:leido += [Text.Encoding]::UTF8.GetByteCount($texto)
  $texto -split "`r?`n" | Where-Object { $_ -match '^\S+ \S+  \S' } | ForEach-Object { $_ -replace '^\S+ \S+  ', '' }
}

function Update-Avance {
  foreach ($linea in (Read-Nuevo)) {
    if ($linea -match '^\[(\d+)/(\d+)\] (.+)$') {
      $script:van = [int]$Matches[1]; $total = [int]$Matches[2]
      $avCuenta.Text = "Factura $($script:van) de $total"
      $avFactura.Text = $Matches[3]
      $avPaso.Text = 'Cargando en EmpreSis...'
      $barra.Maximum = $total; $barra.Value = $script:van - 1
    }
    elseif ($linea -match '^aceptado (\d+)') { $avPaso.Text = "Enviando el $($Matches[1]) a la DIAN..." }
    elseif ($linea -match '^ya estaba cargada') { $avPaso.Text = 'Ya estaba cargada: reviso sus eventos...' }
    elseif ($linea -match '^No veo la pantalla') { $avPaso.Text = 'No veo la pantalla. No minimices la conexión remota.' }
    elseif ($linea -match '^PARADO: (.+?)( \(línea \d+\))?$') { $script:parado = $Matches[1] }
    elseif ($linea -match '^Terminado: ') { $script:terminado = $true }
  }
}

# ---------- Enviar ----------
function Start-Envio {
  # Lo confirmado es exactamente lo que se ve en la lista en este momento.
  Update-Lista
  $aprobadas = @($script:facturas)
  if (-not $aprobadas.Count) { return }
  $app = Get-AppEmpreSis
  if (-not $app) { Show-Mensaje "Abre EmpreSis en 'Entrada y Edición de Mercancía', pestaña 'Eventos Electrónicos RADIAN', y vuelve a pulsar Enviar." 'Warning'; return }
  $cuantas = if ($aprobadas.Count -eq 1) { 'de 1 factura' } else { "de $($aprobadas.Count) facturas" }
  $viejas = @($aprobadas | Where-Object { (Get-Item $_.Ruta).LastWriteTime.Date -lt (Get-Date).Date }).Count
  $texto = "Se enviarán a la DIAN los eventos 030, 032 y 033 $cuantas.`n`n" +
    "Eso declara que la mercancía se recibió y que las facturas se aceptan.`nNO se puede deshacer."
  if ($viejas) { $texto += "`n`nOjo: $(if ($viejas -eq 1) { '1 de ellas está' } else { "$viejas de ellas están" }) en la carpeta desde antes de hoy." }
  $texto += "`n`nMientras trabaja, no uses EmpreSis ni minimices la conexión remota.`n`n¿Enviar?"
  # El botón por defecto es No: un Enter de más no envía nada.
  if ([System.Windows.Forms.MessageBox]::Show($form, $texto, 'Confirmar el envío a la DIAN', 'YesNo', 'Warning', 'Button2') -ne 'Yes') { return }

  $soloEstos = Join-Path $salida 'aprobadas.txt'
  Set-Content $soloEstos ($aprobadas | ForEach-Object Archivo) -Encoding UTF8
  if (Test-Path $archivoParar) { Remove-Item $archivoParar -Force }
  $script:leido = if (Test-Path $registro) { (Get-Item $registro).Length } else { 0 }
  $script:aprobadas = $aprobadas
  $script:parado = $null; $script:terminado = $false; $script:van = 0
  $script:inicio = Get-Date
  $argumentos = "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $PSScriptRoot 'Enviar.ps1')`" -Carpeta `"$($script:carpeta.TrimEnd('\'))`"" +
    " -SoloEstos `"$soloEstos`" -ArchivoParar `"$archivoParar`" -Ajustes `"$Ajustes`" -Proceso $Proceso -Confirmado -SinPausa -SinConsola"
  $script:motor = Start-Process powershell.exe -ArgumentList $argumentos -WindowStyle Hidden -PassThru
  $null = $script:motor.Handle
  [void][Radian.Ventana]::AllowSetForegroundWindow($script:motor.Id)

  $avCuenta.Text = "Preparando $($aprobadas.Count)..."
  $avFactura.Text = ''; $avPaso.Text = 'Para parar: botón Detener, o deja pulsada la tecla Esc.'
  $barra.Value = 0
  $botonDetener.Enabled = $true; $botonDetener.Text = '&Detener antes del siguiente envío'
  $area = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
  $avance.Show()
  $avance.Location = New-Object System.Drawing.Point(($area.Right - $avance.Width - (px 8)), ($area.Bottom - $avance.Height - (px 8)))
  $form.Hide()
  [void][Radian.Ventana]::SetForegroundWindow($app.MainWindowHandle)
  $relojEnvio.Start()
}

function Complete-Envio {
  $relojEnvio.Stop()
  Update-Avance
  $informe = Get-ChildItem $salida -Filter 'informe-*.csv' | Where-Object { $_.LastWriteTime -ge $script:inicio.AddSeconds(-2) } |
    Sort-Object LastWriteTime | Select-Object -Last 1
  $filas = @(if ($informe) { Import-Csv $informe.FullName -Delimiter ';' -Encoding UTF8 })
  $avance.Hide()
  $form.Show()
  $form.WindowState = 'Normal'
  $form.Activate()

  $bien = 0; $mal = 0
  if ($filas.Count) {
    $lista.BeginUpdate()
    $lista.Items.Clear()
    foreach ($fila in $filas) {
      $de = $script:aprobadas | Where-Object { $_.Factura -eq $fila.Factura -and $_.Proveedor -eq $fila.Proveedor } | Select-Object -First 1
      $item = New-Object System.Windows.Forms.ListViewItem("$($fila.Factura)")
      foreach ($v in $fila.Proveedor, $de.Fecha, $de.Total, $fila.Resultado) { [void]$item.SubItems.Add("$v") }
      $item.ToolTipText = $fila.Resultado
      if ($fila.Resultado -match '^(ENVIADA|YA ESTABA|ESTABA INCOMPLETA)' -and $fila.Resultado -notmatch 'OJO') {
        $item.BackColor = [System.Drawing.Color]::FromArgb(222, 244, 228); $bien++
      } else {
        $item.BackColor = if ($fila.Resultado -match '^AQU') { [System.Drawing.Color]::FromArgb(250, 215, 215) } else { [System.Drawing.Color]::FromArgb(255, 243, 205) }
        $mal++
      }
      [void]$lista.Items.Add($item)
    }
    $lista.EndUpdate()
    Resize-Columnas
    $resumen.Text = "Resultado: $bien completas" + $(if ($mal) { ", $mal por revisar" } else { '' })
  } else {
    $script:firma = $null
    Update-Lista
  }
  # Se conserva el resultado en pantalla hasta que cambie algo en la carpeta.
  $script:firma = Get-Firma
  $script:facturas = @()
  $botonEnviar.Enabled = $false
  $botonEnviar.Text = '&Enviar a la DIAN'
  $aviso.Text = if ($filas.Count) { 'Pulsa "Actualizar lista" para ver lo que queda por subir.' } else { '' }

  if ($script:parado) { Show-Mensaje "Se detuvo:`n`n$($script:parado)" 'Warning' }
  elseif (-not $script:terminado) { Show-Mensaje 'El envío se cortó sin terminar. Revisa en EmpreSis qué quedó enviado antes de repetir.' 'Error' }
  $script:motor = $null
}

$relojEnvio = New-Object System.Windows.Forms.Timer
$relojEnvio.Interval = 400
$relojEnvio.add_Tick({
  try {
    if ($script:motor.HasExited) { Complete-Envio } else { Update-Avance }
  } catch {
    # Un fallo de la ventana no detiene al motor: se sigue intentando mostrar su avance.
    $avPaso.Text = "No pude leer el avance: $($_.Exception.Message)"
    if (-not $relojEnvio.Enabled) { $form.Show(); $avance.Hide(); Show-Mensaje "Revisa los resultados: $($_.Exception.Message)" 'Error' }
  }
})
$botonEnviar.add_Click({
  try { Start-Envio } catch { $form.Show(); Show-Mensaje "No pude empezar: $($_.Exception.Message)" 'Error' }
})

# ---------- Versión nueva en GitHub (solo avisa; se instala cuando se pide) ----------
$script:consulta = $null
$enlaceNueva.add_LinkClicked({
  if ([System.Windows.Forms.MessageBox]::Show($form, "Se descargará la versión $($script:etiqueta) de github.com/$Repo y se reemplazará el programa. ¿Actualizar ahora?", $titulo, 'YesNo', 'Question') -ne 'Yes') { return }
  $form.UseWaitCursor = $true
  try {
    & (Join-Path $PSScriptRoot 'Actualizar.ps1') -Etiqueta $script:etiqueta -Raiz $raiz -Repo $Repo
    Show-Mensaje 'Actualizado. La aplicación se va a abrir de nuevo.'
    $unica.ReleaseMutex(); $unica.Dispose()
    Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$(Join-Path $PSScriptRoot 'App.ps1')`"" -WindowStyle Hidden
    $form.Close()
  } catch {
    $form.UseWaitCursor = $false
    Show-Mensaje "No se pudo actualizar (la aplicación sigue como estaba):`n`n$($_.Exception.Message)" 'Warning'
  }
})

$reloj = New-Object System.Windows.Forms.Timer
$reloj.Interval = 3000
$reloj.add_Tick({
  if ($script:motor) { return }
  try {
    Update-EstadoApp
    if ((Get-Firma) -ne $script:firma) { Update-Lista }
    if ($script:consulta -and $script:consulta.IsCompleted) {
      if ($script:consulta.Status -eq 'RanToCompletion') {
        $tag = ($script:consulta.Result | ConvertFrom-Json).tag_name
        if ($tag -match '^v?\d+(\.\d+){1,3}$' -and [version]($tag -replace '^v', '') -gt [version]$version) {
          $script:etiqueta = $tag
          $enlaceNueva.Text = "Hay una versión nueva ($($tag -replace '^v', '')): actualizar"
          $enlaceNueva.Visible = $true
        }
      }
      $script:consulta = $null
    }
  } catch { }   # sin internet o carpeta no disponible: se vuelve a intentar en el siguiente turno
})

$form.add_Shown({
  $form.WindowState = 'Normal'
  $form.Activate()
  $form.ActiveControl = $lista
  try {
    $guardada = if (Test-Path $archivoAjuste) { "$(Get-Content $archivoAjuste -Raw -Encoding UTF8)".Trim() }
    if (-not $guardada -or -not (Test-Path $guardada)) { $guardada = Get-CarpetaEmpreSis }
    Update-EstadoApp
    if ($guardada) { Set-Carpeta $guardada } else { Update-Lista }
    if (-not $SinBuscarActualizacion) {
      [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
      $web = New-Object Net.WebClient
      $web.Headers.Add('User-Agent', 'QuietRadianes')
      $script:consulta = $web.DownloadStringTaskAsync("https://api.github.com/repos/$Repo/releases/latest")
    }
  } catch { Show-Mensaje "No pude leer la carpeta: $($_.Exception.Message)" 'Warning' }
  $reloj.Start()
})
$form.add_FormClosed({ $reloj.Stop() })
[System.Windows.Forms.Application]::Run($form)
