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
$letraTitular = New-Object System.Drawing.Font('Segoe UI Semibold', 13.5)
$icono = New-Object System.Drawing.Icon((Join-Path $PSScriptRoot 'icono.ico'))
$verde = [System.Drawing.Color]::FromArgb(0, 110, 70)

$pesos = [Globalization.CultureInfo]::GetCultureInfo('es-CO')
function Get-Valor([string]$t) { $n = [decimal]0; [void][decimal]::TryParse($t, 'Float', [Globalization.CultureInfo]::InvariantCulture, [ref]$n); $n }
function Format-Pesos([decimal]$n) { '$ ' + $n.ToString($(if ($n % 1) { 'N2' } else { 'N0' }), $pesos) }
function Format-Fecha([string]$t) { if ($t -match '^(\d{4})-(\d\d)-(\d\d)') { "$($Matches[3])/$($Matches[2])/$($Matches[1])" } else { $t } }
function Format-Cuantas([int]$n) { if ($n -eq 1) { '1 factura' } else { "$n facturas" } }
# El informe del motor grita en mayúsculas; en pantalla se dice normal.
function Format-Resultado([string]$r) {
  $r -replace '^ENVIADA: 030, 032, 033', 'Enviada (030, 032, 033)' -replace '^YA ESTABA SUBIDA: no le falta ningún evento', 'Ya estaba completa' `
     -replace '^ESTABA INCOMPLETA: se enviaron (.+?)(;|$)', 'Estaba incompleta: se enviaron $1$2' -replace '^NO REVISADA:', 'No revisada:' -replace '^NO VÁLIDA:', 'No válida:' -replace '^FALLÓ EL ENVÍO', 'Falló el envío' -replace '^ENVIADA al segundo intento', 'Enviada al segundo intento' `
     -replace '^AQUÍ SE DETUVO:', 'Aquí se detuvo:' -replace '^SIN PROCESAR$', 'Sin procesar' -replace '; la lista muestra 3$', '' -replace '; OJO:', '. Ojo:'
}

# El botón principal es el único relleno. En alto contraste se respetan los colores del sistema.
function Set-Principal($boton) {
  if ([System.Windows.Forms.SystemInformation]::HighContrast) { return }
  $boton.FlatStyle = 'Flat'
  $boton.FlatAppearance.BorderSize = 2
  $pintar = {
    param($b)
    $b.BackColor = if ($b.Enabled) { [System.Drawing.Color]::FromArgb(0, 110, 70) } else { [System.Drawing.Color]::FromArgb(225, 225, 225) }
    $b.ForeColor = if ($b.Enabled) { [System.Drawing.Color]::White } else { [System.Drawing.Color]::FromArgb(110, 110, 110) }
    $b.FlatAppearance.BorderColor = if ($b.Focused) { [System.Drawing.Color]::Black } else { $b.BackColor }
  }
  $boton.add_EnabledChanged({ & $pintar $this }.GetNewClosure())
  $boton.add_GotFocus({ & $pintar $this }.GetNewClosure())
  $boton.add_LostFocus({ & $pintar $this }.GetNewClosure())
  & $pintar $boton
}

# Pregunta con botones que dicen lo que hacen. El predeterminado es siempre el que NO hace nada.
function Confirm-Accion([string]$ventana, [string]$pregunta, [string]$detalle, [string]$si, [string]$no) {
  $d = New-Object System.Windows.Forms.Form
  $d.Text = $ventana; $d.Icon = $icono; $d.Font = $letra
  $d.FormBorderStyle = 'FixedDialog'; $d.MaximizeBox = $false; $d.MinimizeBox = $false; $d.ShowInTaskbar = $false
  $d.StartPosition = 'CenterParent'; $d.AutoSize = $true; $d.AutoSizeMode = 'GrowAndShrink'
  $pila = New-Object System.Windows.Forms.FlowLayoutPanel
  $pila.FlowDirection = 'TopDown'; $pila.WrapContents = $false; $pila.AutoSize = $true; $pila.AutoSizeMode = 'GrowAndShrink'
  $pila.Padding = New-Margen 18 14 18 14
  $titular = New-Object System.Windows.Forms.Label
  $titular.Text = $pregunta; $titular.Font = $letraTitular; $titular.AutoSize = $true; $titular.MaximumSize = New-Tam 460 0; $titular.Margin = New-Margen 0 0 0 10
  $cuerpo = New-Object System.Windows.Forms.Label
  $cuerpo.Text = $detalle; $cuerpo.AutoSize = $true; $cuerpo.MaximumSize = New-Tam 460 0; $cuerpo.Margin = New-Margen 0 0 0 16
  $fila = New-Object System.Windows.Forms.FlowLayoutPanel
  $fila.AutoSize = $true; $fila.AutoSizeMode = 'GrowAndShrink'; $fila.Anchor = 'Right'; $fila.WrapContents = $false
  $botonSi = New-Boton $si; $botonSi.DialogResult = 'Yes'
  $botonNo = New-Boton $no; $botonNo.DialogResult = 'No'
  $fila.Controls.Add($botonSi); $fila.Controls.Add($botonNo)
  foreach ($c in $titular, $cuerpo, $fila) { $pila.Controls.Add($c) }
  $d.Controls.Add($pila)
  $d.AcceptButton = $botonNo; $d.CancelButton = $botonNo
  $d.add_Shown({ $botonNo.Focus() }.GetNewClosure())
  $respuesta = $d.ShowDialog($form)
  $d.Dispose()
  $respuesta -eq 'Yes'
}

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
$filaCarpeta.ColumnCount = 4
[void]$filaCarpeta.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('AutoSize')))
[void]$filaCarpeta.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 100)))
[void]$filaCarpeta.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('AutoSize')))
[void]$filaCarpeta.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('AutoSize')))
$cajaCarpeta = New-Object System.Windows.Forms.Label
$cajaCarpeta.AutoSize = $false; $cajaCarpeta.AutoEllipsis = $true; $cajaCarpeta.Anchor = 'Left, Right'; $cajaCarpeta.Height = px 22
$cajaCarpeta.TextAlign = 'MiddleLeft'; $cajaCarpeta.UseMnemonic = $false
$globo = New-Object System.Windows.Forms.ToolTip
$botonAbrir = New-Boton 'A&brir carpeta'
$botonCambiar = New-Boton '&Cambiar...'
$filaCarpeta.Controls.Add((New-Etiqueta 'Carpeta de los radianes:'), 0, 0)
$filaCarpeta.Controls.Add($cajaCarpeta, 1, 0)
$filaCarpeta.Controls.Add($botonAbrir, 2, 0)
$filaCarpeta.Controls.Add($botonCambiar, 3, 0)
$tabla.Controls.Add($filaCarpeta, 0, 0)

# Fila 2: resumen y aviso de versión nueva
$filaResumen = New-Fila
$filaResumen.ColumnCount = 2
[void]$filaResumen.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 100)))
[void]$filaResumen.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('AutoSize')))
$resumen = New-Etiqueta ''
$resumen.Font = $letraGrande
$enlaceNueva = New-Object System.Windows.Forms.LinkLabel
$enlaceNueva.AutoSize = $true; $enlaceNueva.Anchor = 'Right'; $enlaceNueva.Text = 'Buscar actualizaciones'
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
$marco = New-Object System.Windows.Forms.Panel
$marco.Dock = 'Fill'; $marco.Margin = New-Margen 3 6 3 6
$vacio = New-Object System.Windows.Forms.Label
$vacio.Dock = 'Fill'; $vacio.TextAlign = 'MiddleCenter'; $vacio.BackColor = [System.Drawing.SystemColors]::Window
$vacio.Font = $letraGrande; $vacio.Visible = $false
$marco.Controls.Add($vacio)
$marco.Controls.Add($lista)
$tabla.Controls.Add($marco, 0, 2)

# Fila 4: avisos
$aviso = New-Etiqueta ''
$aviso.ForeColor = [System.Drawing.Color]::FromArgb(150, 80, 0)
$tabla.Controls.Add($aviso, 0, 3)

# Fila 5: estado de EmpreSis y botones
$filaBotones = New-Fila
$filaBotones.ColumnCount = 5
[void]$filaBotones.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 100)))
foreach ($i in 1..4) { [void]$filaBotones.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('AutoSize'))) }
$estadoApp = New-Etiqueta ''
$botonLista = New-Boton '&Recargar lista (F5)'
$botonComprobar = New-Boton 'Compro&bar EmpreSis'
$botonResultados = New-Boton '&Ver resultados'
$botonEnviar = New-Boton '&Enviar a la DIAN'
$botonEnviar.Font = $letraGrande
Set-Principal $botonEnviar
$filaBotones.Controls.Add($estadoApp, 0, 0)
$filaBotones.Controls.Add($botonLista, 1, 0)
$filaBotones.Controls.Add($botonComprobar, 2, 0)
$filaBotones.Controls.Add($botonResultados, 3, 0)
$filaBotones.Controls.Add($botonEnviar, 4, 0)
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

function Get-Suma($facturas) { $t = [decimal]0; foreach ($f in $facturas) { $t += Get-Valor $f.Total }; $t }

function Update-Lista {
  $script:firma = Get-Firma
  $script:facturas = @()
  $cajaCarpeta.Text = "$($script:carpeta)"
  $globo.SetToolTip($cajaCarpeta, "$($script:carpeta)")
  $botonAbrir.Enabled = [bool]($script:carpeta -and (Test-Path $script:carpeta))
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
      foreach ($v in $f.Proveedor, (Format-Fecha $f.Fecha), (Format-Pesos (Get-Valor $f.Total)), $(if ($vieja) { "Por enviar (descargada el $($zip.LastWriteTime.ToString('dd/MM')))" } else { 'Por enviar' })) { [void]$item.SubItems.Add("$v") }
      if ($vieja) { $item.BackColor = [System.Drawing.Color]::FromArgb(255, 243, 205) }
      [void]$lista.Items.Add($item)
    }
  }
  $lista.EndUpdate()
  Resize-Columnas
  $n = $script:facturas.Count
  $resumen.Text = if (-not $script:carpeta) { 'Falta elegir la carpeta' }
    elseif ($n -eq 0) { 'No hay facturas por subir' }
    else { "$(Format-Cuantas $n) por subir  ·  $(Format-Pesos (Get-Suma $script:facturas))" }
  $vacio.Text = if (-not $script:carpeta) { "Pulsa Cambiar y elige la carpeta donde ponen los radianes." }
    else { "Descarga los radianes de la DIAN y déjalos en esta carpeta.`nAparecerán aquí solos." }
  $vacio.Visible = $n -eq 0
  if ($n -eq 0) { $vacio.BringToFront() }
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
$botonAbrir.add_Click({ if ($script:carpeta) { Start-Process explorer.exe "`"$($script:carpeta)`"" } })
$botonResultados.add_Click({ Start-Process explorer.exe "`"$salida`"" })
# Mira EmpreSis sin pulsar nada y dice si el programa lo ve bien. El informe queda en resultados\diagnostico.txt.
$botonComprobar.add_Click({
  $informe = Join-Path $salida 'diagnostico.txt'
  if (Test-Path $informe) { Remove-Item $informe -Force }
  $form.UseWaitCursor = $true; $botonComprobar.Enabled = $false; $botonComprobar.Text = 'Mirando...'
  try {
    $p = Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $PSScriptRoot 'Enviar.ps1')`" -Diagnostico -SinConsola -SinPausa -Ajustes `"$Ajustes`" -Proceso $Proceso" -WindowStyle Hidden -PassThru
    $limite = (Get-Date).AddSeconds(120)
    while (-not $p.HasExited -and (Get-Date) -lt $limite) { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 120 }
    if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue }
  } finally { $form.UseWaitCursor = $false; $botonComprobar.Enabled = $true; $botonComprobar.Text = 'Compro&bar EmpreSis' }
  if (Test-Path $informe) {
    $lineas = @(Get-Content $informe -Encoding UTF8)
    $resultado = ($lineas | Where-Object { $_ -like 'RESULTADO:*' } | Select-Object -First 1) -replace '^RESULTADO:\s*', ''
    $icono = if ($resultado -like 'Todo bien*') { 'Information' } else { 'Warning' }
    Show-Mensaje "$resultado`n`nEl informe completo está en 'Ver resultados' (diagnostico.txt, con la imagen diagnostico-formulario.png).`nSi algo falla, mándame esos dos archivos." $icono
  } else { Show-Mensaje 'No pude hacer la comprobación. Mira que EmpreSis esté abierto y vuelve a intentarlo.' 'Warning' }
})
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
      if ($script:van -gt 1) {
        # Con el ritmo real de las que ya pasaron
        $quedan = ((Get-Date) - $script:inicio).TotalSeconds / ($script:van - 1) * ($total - $script:van + 1)
        $avCuenta.Text += $(if ($quedan -lt 60) { '  ·  menos de 1 min' } else { "  ·  unos $([int][Math]::Ceiling($quedan / 60)) min" })
      }
    }
    elseif ($linea -match '^aceptado (\d+)') { $avPaso.Text = "Enviando el $($Matches[1]) a la DIAN..." }
    elseif ($linea -match '^fallo de la DIAN') { $avPaso.Text = 'La DIAN no recibió ese evento. Sigo con la siguiente.' }
    elseif ($linea -match 'se movió el ratón') { $avPaso.Text = 'Se movió el ratón: sigo cuando quede quieto.' }
    elseif ($linea -match ': la reviso de nuevo y continúo') { $avPaso.Text = 'Continúo con la misma factura...' }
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
  $viejas = @($aprobadas | Where-Object { (Get-Item $_.Ruta).LastWriteTime.Date -lt (Get-Date).Date }).Count
  $texto = "Total: $(Format-Pesos (Get-Suma $aprobadas))`n`n" +
    "Se envían los eventos 030, 032 y 033. Eso declara que la mercancía se recibió y que las facturas se aceptan.`n" +
    "No se puede deshacer."
  if ($viejas) { $texto += "`n`nOjo: $(if ($viejas -eq 1) { '1 de ellas está' } else { "$viejas de ellas están" }) en la carpeta desde antes de hoy." }
  $texto += "`n`nMientras trabaja, no uses EmpreSis ni minimices la conexión remota."
  # El predeterminado es "No enviar": un Enter de más no envía nada.
  if (-not (Confirm-Accion 'Confirmar el envío a la DIAN' "¿Enviar $(Format-Cuantas $aprobadas.Count) a la DIAN?" $texto "&Sí, enviar $($aprobadas.Count)" '&No enviar')) { return }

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

# Cuando el envío necesita que alguien lo mire: campanita cada 20 segundos hasta cerrar el aviso.
$relojAlarma = New-Object System.Windows.Forms.Timer
$relojAlarma.Interval = 20000
$relojAlarma.add_Tick({ Start-Campanita })
function Show-Alarma([string]$texto, [string]$tipo) {
  Start-Campanita
  $relojAlarma.Start()
  try { Show-Mensaje $texto $tipo } finally { $relojAlarma.Stop() }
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

  $bien = 0; $mal = 0; $aparte = 0
  if ($filas.Count) {
    $lista.BeginUpdate()
    $lista.Items.Clear()
    foreach ($fila in $filas) {
      $de = $script:aprobadas | Where-Object { $_.Factura -eq $fila.Factura -and $_.Proveedor -eq $fila.Proveedor } | Select-Object -First 1
      $item = New-Object System.Windows.Forms.ListViewItem("$($fila.Factura)")
      $dicho = Format-Resultado $fila.Resultado
      foreach ($v in $fila.Proveedor, (Format-Fecha $de.Fecha), (Format-Pesos (Get-Valor $de.Total)), $dicho) { [void]$item.SubItems.Add("$v") }
      $item.ToolTipText = $dicho
      if ($fila.Resultado -match '^(ENVIADA|YA ESTABA|ESTABA INCOMPLETA)' -and $fila.Resultado -notmatch 'OJO') {
        $item.BackColor = [System.Drawing.Color]::FromArgb(222, 244, 228); $bien++
      } elseif ($fila.Resultado -match '^NO V.LIDA') {
        # EmpreSis no acepta ese archivo: se apartó y se siguió. Se ve en la lista, pero no es un fallo del envío.
        $item.BackColor = [System.Drawing.Color]::FromArgb(236, 236, 236); $aparte++
      } else {
        $item.BackColor = if ($fila.Resultado -match '^AQU') { [System.Drawing.Color]::FromArgb(250, 215, 215) } else { [System.Drawing.Color]::FromArgb(255, 243, 205) }
        $mal++
      }
      [void]$lista.Items.Add($item)
    }
    $lista.EndUpdate()
    Resize-Columnas
    $resumen.Text = "Resultado: $bien $(if ($bien -eq 1) { 'completa' } else { 'completas' })" + $(if ($mal) { ", $mal por revisar" } else { '' }) + $(if ($aparte) { ", $aparte no válida$(if ($aparte -gt 1) { 's' }) (en la carpeta RADIAN NO VALIDOS)" } else { '' })
    $vacio.Visible = $false
  } else {
    $script:firma = $null
    Update-Lista
  }
  # Se conserva el resultado en pantalla hasta que cambie algo en la carpeta.
  $script:firma = Get-Firma
  $script:facturas = @()
  $botonEnviar.Enabled = $false
  $botonEnviar.Text = '&Enviar a la DIAN'
  $aviso.Text = if ($filas.Count) { 'Pulsa "Recargar lista" para ver lo que queda por subir.' } else { '' }

  $script:motor = $null
  # Si la persona pulsó Detener, está delante: no hace falta alarma.
  if ($script:parado -like 'detenido a petición*') { Show-Mensaje "Se detuvo:`n`n$($script:parado)" 'Warning' }
  elseif ($script:parado) { Show-Alarma "Se detuvo:`n`n$($script:parado)" 'Warning' }
  elseif (-not $script:terminado) { Show-Alarma 'El envío se cortó sin terminar. Revisa en EmpreSis qué quedó enviado antes de repetir.' 'Error' }
  elseif ($mal) { Show-Alarma "Terminó, pero quedaron $(Format-Cuantas $mal) por revisar. Mira lo marcado en la lista." 'Warning' }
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
# Pone en el enlace la versión nueva, si la hay.
function Set-VersionNueva([string]$json) {
  $tag = ($json | ConvertFrom-Json).tag_name
  if ($tag -match '^v?\d+(\.\d+){1,3}$' -and [version]($tag -replace '^v', '') -gt [version]$version) {
    $script:etiqueta = $tag
    $enlaceNueva.Text = "Hay una versión nueva ($($tag -replace '^v', '')): actualizar"
  }
}
function New-Consulta {
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  $web = New-Object Net.WebClient
  $web.Headers.Add('User-Agent', 'QuietRadianes')
  $web
}
$enlaceNueva.add_LinkClicked({
  if (-not $script:etiqueta) {
    $form.UseWaitCursor = $true
    try { Set-VersionNueva ((New-Consulta).DownloadString("https://api.github.com/repos/$Repo/releases/latest")) }
    catch { Show-Mensaje 'No pude consultar si hay una versión nueva. Revisa que este equipo tenga internet e inténtalo más tarde.' 'Warning'; return }
    finally { $form.UseWaitCursor = $false }
    if (-not $script:etiqueta) { Show-Mensaje "Ya tienes la última versión ($version)."; return }
  }
  if (-not (Confirm-Accion $titulo "¿Actualizar a la versión $($script:etiqueta -replace '^v', '')?" "Se descarga de github.com/$Repo y reemplaza el programa. El registro de lo enviado se conserva." '&Actualizar ahora' 'Ahora &no')) { return }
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
        Set-VersionNueva $script:consulta.Result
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
      $script:consulta = (New-Consulta).DownloadStringTaskAsync("https://api.github.com/repos/$Repo/releases/latest")
    }
  } catch { Show-Mensaje "No pude leer la carpeta: $($_.Exception.Message)" 'Warning' }
  $reloj.Start()
})
$form.add_FormClosed({ $reloj.Stop() })
[System.Windows.Forms.Application]::Run($form)
