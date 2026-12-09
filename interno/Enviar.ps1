# Envía a la DIAN, desde EmpreSis, los eventos 030, 032 y 033 de TODAS las facturas descargadas de la DIAN
# (ZIP con nombre de CUFE) que haya sueltas en la carpeta elegida. Dejar un ZIP ahí es aprobarlo.
# Las que quedan completas pasan a la subcarpeta 'RADIAN HECHOS'.
# Antes de cada "Aceptar" comprueba en pantalla el número de la factura y el código del evento;
# si algo no cuadra, o aparece una ventana que no conoce, cancela y se detiene.
param(
  [switch]$Simulacro,                 # hace todo pero pulsa Cancelar en vez de Aceptar
  [string]$Carpeta,                   # carpeta de los ZIP; si falta, la guardada en este equipo (se pregunta la primera vez)
  [string]$XmlGenerados,              # carpeta de EmpreSis (si falta: FE\XmlGenerados junto al programa)
  [string]$Ajustes = (Join-Path $env:LOCALAPPDATA 'RadianEnvio'),   # donde se recuerda la carpeta elegida
  [string]$Proceso = 'EmpreSis',
  [string[]]$Archivos,                # solo para pruebas: salta la lista
  [switch]$Confirmado,                # solo para pruebas: salta la confirmación
  [switch]$SinPausa,
  [switch]$SinConsola,                # lo usa la ventana: no hay consola que apartar
  [string]$ArchivoParar,              # lo usa la ventana: si aparece este archivo, se detiene
  [string]$SoloEstos,                 # lo usa la ventana: lista de los ZIP que se confirmaron; ningún otro se envía
  [switch]$Diagnostico                # no envía nada: deja en resultados un informe de lo que ve en este equipo
)
$ErrorActionPreference = 'Stop'
$base = Split-Path $PSScriptRoot -Parent
$salida = Join-Path $base 'resultados'
New-Item -ItemType Directory $salida -Force | Out-Null
$registro = Join-Path $salida 'registro.txt'
$historial = Join-Path $salida 'envios.csv'

Add-Type -AssemblyName System.Drawing, System.Windows.Forms, System.Runtime.WindowsRuntime, System.IO.Compression.FileSystem
Add-Type -ReferencedAssemblies System.Drawing @'
using System; using System.Text; using System.Collections.Generic; using System.Runtime.InteropServices;
using System.Drawing; using System.Drawing.Imaging;
public static class Win {
  public delegate bool Cb(IntPtr h, IntPtr l);
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern uint GetDpiForSystem();
  [DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr h);
  [DllImport("user32.dll")] static extern bool EnumWindows(Cb cb, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr h, Cb cb, IntPtr l);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] static extern IntPtr SendMessageTimeout(IntPtr h, uint m, IntPtr w, IntPtr l, uint flags, uint ms, out IntPtr r);
  // ¿La ventana atiende mensajes ahora mismo? (si está cargando o transmitiendo, no)
  public static bool Responde(IntPtr h) { IntPtr r; return SendMessageTimeout(h, 0, IntPtr.Zero, IntPtr.Zero, 2, 150, out r) != IntPtr.Zero; }
  // Parte de píxeles que cambiaron entre dos fotos.
  public static double Distintos(Bitmap a, Bitmap b) {
    if (a.Width != b.Width || a.Height != b.Height) return 1;
    int pa, pb; var x = Pixeles(a, out pa); var y = Pixeles(b, out pb); int n = 0;
    for (int j = 0; j < a.Height; j++) for (int i = 0; i < a.Width; i++) { int k = j * pa + i * 3; if (x[k] != y[k] || x[k+1] != y[k+1] || x[k+2] != y[k+2]) n++; }
    return (double)n / (a.Width * a.Height);
  }
  [DllImport("user32.dll")] public static extern int GetDlgCtrlID(IntPtr h);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool ScreenToClient(IntPtr h, ref POINT p);
  [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref POINT p);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr h, uint m, IntPtr w, string l);
  [DllImport("user32.dll", CharSet=CharSet.Unicode, EntryPoint="SendMessageW")] public static extern IntPtr SendMessageBuf(IntPtr h, uint m, IntPtr w, StringBuilder l);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT p);
  [DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
  [DllImport("user32.dll")] public static extern short GetAsyncKeyState(int tecla);
  [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(POINT p);
  // Proceso dueño de la ventana que se ve en ese punto de la pantalla.
  public static uint ProcesoEn(int x, int y) { POINT p; p.X = x; p.Y = y; uint id; GetWindowThreadProcessId(WindowFromPoint(p), out id); return id; }
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint x, uint y, uint d, IntPtr e);
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint flags);

  public static string Titulo(IntPtr h) { var s = new StringBuilder(300); GetWindowText(h, s, 300); return s.ToString(); }
  public static string Clase(IntPtr h) { var s = new StringBuilder(200); GetClassName(h, s, 200); return s.ToString(); }
  public static IntPtr[] Superiores(uint pid) {
    var l = new List<IntPtr>();
    EnumWindows((h, x) => { uint p; GetWindowThreadProcessId(h, out p); if (p == pid && IsWindowVisible(h)) l.Add(h); return true; }, IntPtr.Zero);
    return l.ToArray();
  }
  public static IntPtr[] Hijas(IntPtr padre) {
    var l = new List<IntPtr>();
    EnumChildWindows(padre, (h, x) => { if (IsWindowVisible(h)) l.Add(h); return true; }, IntPtr.Zero);
    return l.ToArray();
  }

  static byte[] Pixeles(Bitmap b, out int paso) {
    var d = b.LockBits(new Rectangle(0, 0, b.Width, b.Height), ImageLockMode.ReadOnly, PixelFormat.Format24bppRgb);
    paso = d.Stride; var a = new byte[d.Stride * b.Height]; Marshal.Copy(d.Scan0, a, 0, a.Length); b.UnlockBits(d); return a;
  }
  // Busca el dibujo de un botón dentro de la foto. Devuelve {x, y} del centro, o null.
  public static int[] Buscar(Bitmap foto, Bitmap boton, int tolerancia) {
    int pf, pb; var f = Pixeles(foto, out pf); var b = Pixeles(boton, out pb);
    long mejor = (long)tolerancia * boton.Width * boton.Height * 3 + 1; int[] donde = null;
    for (int y = 0; y <= foto.Height - boton.Height; y++)
      for (int x = 0; x <= foto.Width - boton.Width; x++) {
        // descarte rápido: unos pocos puntos bastan para saltar casi todas las posiciones
        int pista = 0;
        for (int m = 0; m < 12 && pista <= tolerancia * 72; m++) {
          int mx = (m * 7 + 3) % boton.Width, my = (m * 5 + 2) % boton.Height;
          int a1 = (y + my) * pf + (x + mx) * 3, a2 = my * pb + mx * 3;
          pista += Math.Abs(f[a1] - b[a2]) + Math.Abs(f[a1 + 1] - b[a2 + 1]) + Math.Abs(f[a1 + 2] - b[a2 + 2]);
        }
        if (pista > tolerancia * 72) continue;
        long suma = 0;
        for (int j = 0; j < boton.Height && suma < mejor; j++) {
          int i1 = (y + j) * pf + x * 3, i2 = j * pb;
          for (int k = 0; k < boton.Width * 3; k++) suma += Math.Abs(f[i1 + k] - b[i2 + k]);
        }
        if (suma < mejor) { mejor = suma; donde = new int[] { x + boton.Width / 2, y + boton.Height / 2 }; }
      }
    return donde;
  }
  // Diferencia media por color entre la foto y el dibujo, con su esquina superior izquierda en (x, y). 0 = idéntico.
  public static double Parecido(Bitmap foto, Bitmap boton, int x, int y) {
    int pf, pb; var f = Pixeles(foto, out pf); var b = Pixeles(boton, out pb); long suma = 0;
    for (int j = 0; j < boton.Height; j++) for (int k = 0; k < boton.Width * 3; k++) suma += Math.Abs(f[(y + j) * pf + x * 3 + k] - b[j * pb + k]);
    return (double)suma / (boton.Width * boton.Height * 3);
  }
  // Como Buscar, pero mirando solo el DIBUJO del botón (lo que se distingue del fondo del propio botón) y pidiendo
  // que su fondo sea liso. Sirve cuando el equipo pinta los botones con otros colores (otro tema de Windows,
  // menos colores en la conexión remota...). Devuelve {x, y, diferencia*10, fondo*10} del centro, o null.
  public static int[] BuscarMascara(Bitmap foto, Bitmap boton, int tolerancia, int fondoMax) {
    int pf, pb; var f = Pixeles(foto, out pf); var b = Pixeles(boton, out pb);
    int w = boton.Width, h = boton.Height;
    var bb = new List<int>(); var gg = new List<int>(); var rr = new List<int>();
    for (int j = 0; j < h; j++) for (int i = 0; i < w; i++)
      if (j == 0 || j == h - 1 || i == 0 || i == w - 1) { int k = j * pb + i * 3; bb.Add(b[k]); gg.Add(b[k + 1]); rr.Add(b[k + 2]); }
    bb.Sort(); gg.Sort(); rr.Sort();
    int fb = bb[bb.Count / 2], fg = gg[gg.Count / 2], fr = rr[rr.Count / 2];
    var dx = new List<int>(); var dy = new List<int>(); var fx = new List<int>(); var fy = new List<int>();
    for (int j = 0; j < h; j++) for (int i = 0; i < w; i++) {
      int k = j * pb + i * 3;
      if (Math.Abs(b[k] - fb) + Math.Abs(b[k + 1] - fg) + Math.Abs(b[k + 2] - fr) > 90) { dx.Add(i); dy.Add(j); } else { fx.Add(i); fy.Add(j); }
    }
    int n = dx.Count, m2 = fx.Count;
    if (n < 8 || m2 < 4) return null;
    int muestras = Math.Min(10, n), paso = Math.Max(1, n / muestras);
    double mejor = 1e9; int[] donde = null;
    for (int y = 0; y <= foto.Height - h; y++)
      for (int x = 0; x <= foto.Width - w; x++) {
        long pista = 0;
        for (int q = 0; q < muestras; q++) {
          int a1 = (y + dy[q * paso]) * pf + (x + dx[q * paso]) * 3, a2 = dy[q * paso] * pb + dx[q * paso] * 3;
          pista += Math.Abs(f[a1] - b[a2]) + Math.Abs(f[a1 + 1] - b[a2 + 1]) + Math.Abs(f[a1 + 2] - b[a2 + 2]);
        }
        if (pista > (long)tolerancia * 3 * muestras * 2) continue;
        long limite = (long)tolerancia * n * 3 + 1, suma = 0;
        for (int q = 0; q < n && suma < limite; q++) {
          int a1 = (y + dy[q]) * pf + (x + dx[q]) * 3, a2 = dy[q] * pb + dx[q] * 3;
          suma += Math.Abs(f[a1] - b[a2]) + Math.Abs(f[a1 + 1] - b[a2 + 1]) + Math.Abs(f[a1 + 2] - b[a2 + 2]);
        }
        if (suma >= limite) continue;
        double media = (double)suma / (n * 3);
        // el fondo del botón tiene que ser liso: casi del mismo color en todos sus puntos
        double mb = 0, mg = 0, mr = 0;
        for (int q = 0; q < m2; q++) { int a1 = (y + fy[q]) * pf + (x + fx[q]) * 3; mb += f[a1]; mg += f[a1 + 1]; mr += f[a1 + 2]; }
        mb /= m2; mg /= m2; mr /= m2;
        double dev = 0;
        for (int q = 0; q < m2; q++) { int a1 = (y + fy[q]) * pf + (x + fx[q]) * 3; dev += Math.Abs(f[a1] - mb) + Math.Abs(f[a1 + 1] - mg) + Math.Abs(f[a1 + 2] - mr); }
        dev /= m2 * 3;
        if (dev > fondoMax) continue;
        double puntos = media + dev * 0.5;
        if (puntos < mejor) { mejor = puntos; donde = new int[] { x + w / 2, y + h / 2, (int)(media * 10), (int)(dev * 10) }; }
      }
    return donde;
  }
  [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr h);
  [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr h, IntPtr dc);
  [DllImport("gdi32.dll")] static extern int GetDeviceCaps(IntPtr dc, int n);
  // Bits por píxel que tiene la sesión (32 = colores completos; 16 o menos = la conexión remota recorta colores).
  public static int BitsPorPixel() { IntPtr dc = GetDC(IntPtr.Zero); int n = GetDeviceCaps(dc, 12); ReleaseDC(IntPtr.Zero, dc); return n; }
  // Parte de píxeles casi blancos de una zona (para saber si el desplegable tiene texto).
  public static double Blancos(Bitmap foto, int x0, int y0, int ancho, int alto) {
    int paso; var f = Pixeles(foto, out paso); int n = 0, total = 0;
    for (int y = y0; y < y0 + alto && y < foto.Height; y++)
      for (int x = x0; x < x0 + ancho && x < foto.Width; x++) { int i = y * paso + x * 3; total++; if (f[i] > 190 && f[i+1] > 190 && f[i+2] > 190) n++; }
    return total == 0 ? 0 : (double)n / total;
  }
}
'@
[void][Win]::SetProcessDPIAware()
$script:lento = 1.0          # se alarga cada espera en un equipo lento (se mide al empezar)
$script:avisoColores = @{}

# ---------- Utilidades ----------
# Anotar nunca debe cortar un envío: si el archivo está ocupado un instante, reintenta.
function Add-Registro([string]$linea) {
  foreach ($i in 1..20) {
    try { Add-Content $registro "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')  $linea" -Encoding UTF8; return }
    catch { Start-Sleep -Milliseconds 100 }
  }
}
function Anotar([string]$texto, [string]$color = 'Gray') {
  Add-Registro $texto
  Write-Host "  $texto" -ForegroundColor $color
}
function Anotar-Detalle([string]$texto) { Add-Registro "  $texto" }
function Esperar-Hasta([scriptblock]$condicion, [int]$ms = 6000) {
  $fin = (Get-Date).AddMilliseconds($ms * $script:lento)
  do { $v = & $condicion; if ($v) { return $v }; Start-Sleep -Milliseconds 200 } while ((Get-Date) -lt $fin)
  return $null
}
function Get-Rect($h) { $r = New-Object Win+RECT; [void][Win]::GetWindowRect($h, [ref]$r); $r }
function Get-Escala($h) { [double][Win]::GetDpiForSystem() / [double][Math]::Max(96, [int][Win]::GetDpiForWindow($h)) }

# Foto de una ventana, aunque esté tapada. Devuelve $null si no se está dibujando (minimizada).
function Get-FotoCruda($h) {
  $r = Get-Rect $h
  $e = Get-Escala $h
  $bmp = New-Object System.Drawing.Bitmap([Math]::Max(1, [int](($r.Right - $r.Left) / $e)), [Math]::Max(1, [int](($r.Bottom - $r.Top) / $e)))
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $hdc = $g.GetHdc()
  [void][Win]::PrintWindow($h, $hdc, 2)
  $g.ReleaseHdc($hdc); $g.Dispose()
  $colores = @{}
  for ($x = 5; $x -lt $bmp.Width; $x += 37) { for ($y = 5; $y -lt $bmp.Height; $y += 23) { $colores[$bmp.GetPixel($x, $y).ToArgb()] = 1 } }
  if ($colores.Count -le 1) { $bmp.Dispose(); return $null }
  $bmp
}
# Nunca se actúa a ciegas: si la pantalla no se dibuja, se espera a que vuelva.
function Get-Foto($h) {
  $f = Get-FotoCruda $h
  if ($f) { return $f }
  $f = Esperar-Hasta { Get-FotoCruda $h } 4000
  if ($f) { return $f }
  Anotar 'No veo la pantalla (¿ventana remota minimizada?). Espero a que vuelva a estar visible...' 'Yellow'
  $f = Esperar-Hasta { Get-FotoCruda $h } 600000
  if (-not $f) { throw 'La pantalla siguió sin dibujarse.' }
  $f
}

# Espera justo lo necesario: sigue en cuanto la ventana responde y su imagen deja de cambiar.
function Wait-Listo($h, [int]$maximoMs = 60000) {
  $fin = (Get-Date).AddMilliseconds($maximoMs)
  while ((Get-Date) -lt $fin) {
    if ([Win]::Responde($h)) {
      $a = Get-Foto $h
      Start-Sleep -Milliseconds 150
      $b = Get-Foto $h
      $quieta = [Win]::Distintos($a, $b) -lt 0.002
      $a.Dispose(); $b.Dispose()
      if ($quieta -and [Win]::Responde($h)) { return }
    } else { Start-Sleep -Milliseconds 150 }
  }
  throw 'EmpreSis no terminó de cargar a tiempo.'
}

$null = [Windows.Media.Ocr.OcrEngine, Windows.Foundation, ContentType = WindowsRuntime]
$null = [Windows.Graphics.Imaging.BitmapDecoder, Windows.Foundation, ContentType = WindowsRuntime]
$comoTarea = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
function Esperar-Op($op, $tipo) { $t = $comoTarea.MakeGenericMethod($tipo).Invoke($null, @($op)); [void]$t.Wait(10000); $t.Result }
function Read-Texto([System.Drawing.Bitmap]$imagen, [switch]$Invertir, [switch]$Palabras) {
  $margen = 30
  $lienzo = New-Object System.Drawing.Bitmap((($imagen.Width + 2 * $margen) * 2), (($imagen.Height + 2 * $margen) * 2))
  $g = [System.Drawing.Graphics]::FromImage($lienzo)
  $g.Clear([System.Drawing.Color]::White)
  $g.InterpolationMode = 'HighQualityBicubic'
  $destino = New-Object System.Drawing.Rectangle(($margen * 2), ($margen * 2), ($imagen.Width * 2), ($imagen.Height * 2))
  if ($Invertir) {
    $m = New-Object System.Drawing.Imaging.ColorMatrix
    $m.Matrix00 = -0.30; $m.Matrix01 = -0.30; $m.Matrix02 = -0.30
    $m.Matrix10 = -0.59; $m.Matrix11 = -0.59; $m.Matrix12 = -0.59
    $m.Matrix20 = -0.11; $m.Matrix21 = -0.11; $m.Matrix22 = -0.11
    $m.Matrix40 = 1; $m.Matrix41 = 1; $m.Matrix42 = 1
    $atr = New-Object System.Drawing.Imaging.ImageAttributes
    $atr.SetColorMatrix($m)
    $g.DrawImage($imagen, $destino, 0, 0, $imagen.Width, $imagen.Height, [System.Drawing.GraphicsUnit]::Pixel, $atr)
  } else { $g.DrawImage($imagen, $destino) }
  $g.Dispose()
  $ms = New-Object IO.MemoryStream
  $lienzo.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
  $lienzo.Dispose()
  $ms.Position = 0
  $flujo = [System.IO.WindowsRuntimeStreamExtensions]::AsRandomAccessStream($ms)
  $dec = Esperar-Op ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($flujo)) ([Windows.Graphics.Imaging.BitmapDecoder])
  $mapa = Esperar-Op ($dec.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])
  $motor = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()
  $res = Esperar-Op ($motor.RecognizeAsync($mapa)) ([Windows.Media.Ocr.OcrResult])
  $ms.Dispose()
  if ($Palabras) {
    # cada palabra con su centro, en las coordenadas de la imagen original
    return $res.Lines | ForEach-Object { $_.Words } | ForEach-Object {
      [pscustomobject]@{ Texto = $_.Text; X = [int](($_.BoundingRect.X + $_.BoundingRect.Width / 2) / 2 - $margen); Y = [int](($_.BoundingRect.Y + $_.BoundingRect.Height / 2) / 2 - $margen) }
    }
  }
  ($res.Lines | ForEach-Object Text) -join ' | '
}

# ---------- Botones: se localizan por su dibujo, estén donde estén ----------
$plantillas = @{}
foreach ($n in 'dian', 'carpeta', 'aceptar', 'cancelar') {
  $plantillas[$n] = New-Object System.Drawing.Bitmap((Join-Path $PSScriptRoot "plantillas\$n.png"))
}
# Devuelve el punto del botón dentro de la ventana, o $null si no está a la vista.

# Busca el dibujo de un botón en una foto. Primero tal cual; si el equipo lo pinta con otros colores,
# solo por el dibujo, ignorando el fondo del botón. Devuelve {x, y} o $null.
function Find-EnFoto($foto, [string]$nombre) {
  $d = [Win]::Buscar($foto, $plantillas[$nombre], 14)
  if ($d) { return $d }
  $m = [Win]::BuscarMascara($foto, $plantillas[$nombre], 26, 16)
  if ($m) {
    if (-not $script:avisoColores[$nombre]) {
      $script:avisoColores[$nombre] = $true
      Anotar-Detalle "'$nombre' reconocido por su dibujo, sin fijarse en el fondo (diferencia $($m[2] / 10), fondo $($m[3] / 10)): este equipo pinta los botones con otros colores"
    }
    return @($m[0], $m[1])
  }
  $null
}

# Cómo es este equipo, en una línea (sirve para entender por qué algo falla solo en uno).
function Get-DatosEquipo {
  $p = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  $tema = try { if ([System.Windows.Forms.VisualStyles.VisualStyleInformation]::IsEnabledByUser) { 'temas visuales activados' } else { 'temas visuales DESACTIVADOS' } } catch { 'tema desconocido' }
  "Windows $([Environment]::OSVersion.Version); sesión remota: $([System.Windows.Forms.SystemInformation]::TerminalServerSession); pantalla $($p.Width)x$($p.Height) a $([Win]::BitsPorPixel()) bits; zoom $([int][Win]::GetDpiForSystem()) ppp; $tema; alto contraste: $([System.Windows.Forms.SystemInformation]::HighContrast); color de botones #$('{0:X2}{1:X2}{2:X2}' -f [System.Drawing.SystemColors]::Control.R, [System.Drawing.SystemColors]::Control.G, [System.Drawing.SystemColors]::Control.B)"
}

# Informe de lo que este equipo le muestra al programa. No pulsa nada. Queda en resultados\diagnostico.txt.
function Write-Diagnostico {
  $l = New-Object System.Collections.ArrayList
  $version = try { (Get-Content (Join-Path $PSScriptRoot 'version.txt') -Raw).Trim() } catch { '?' }
  [void]$l.Add("Informe de QuietRadianes $version - $(Get-Date -Format 'yyyy-MM-dd HH:mm')")
  [void]$l.Add("Equipo: $(Get-DatosEquipo)")
  $resultado = ''
  if (-not $script:principal) {
    [void]$l.Add('EmpreSis: no lo encuentro abierto.')
    $resultado = 'No veo EmpreSis abierto.'
  } else {
    $rp = Get-Rect $script:principal
    [void]$l.Add("EmpreSis: ventana de $($rp.Right - $rp.Left)x$($rp.Bottom - $rp.Top); escala de la ventana $([Math]::Round((Get-Escala $script:principal), 2))")
    if (-not $script:formulario) {
      $titulos = @([Win]::Hijas($script:principal) | ForEach-Object { [Win]::Titulo($_) } | Where-Object { $_ -and $_.Length -gt 3 } | Select-Object -First 12)
      [void]$l.Add("Pantallas abiertas en EmpreSis: $($titulos -join ' | ')")
      $resultado = 'EmpreSis no está en "Entrada y Edición de Mercancía". Ábrela, en la pestaña "Eventos Electrónicos RADIAN".'
    } else {
      $t0 = Get-Date
      $foto = Get-FotoCruda $script:formulario
      $ms = [int]((Get-Date) - $t0).TotalMilliseconds
      if (-not $foto) {
        [void]$l.Add("Captura de la pantalla: no se deja capturar ($ms ms). ¿Está minimizada la conexión remota?")
        $resultado = 'No consigo ver la pantalla de EmpreSis (¿la conexión remota está minimizada?).'
      } else {
        [void]$l.Add("Captura de la pantalla: $($foto.Width)x$($foto.Height), $ms ms")
        $foto.Save((Join-Path $salida 'diagnostico-formulario.png'))
        # Cuántos colores hay en la captura (dato para comparar con otros equipos).
        $colores = @{}; $muestras = 0
        for ($x = 3; $x -lt $foto.Width; $x += 11) { for ($y = 3; $y -lt $foto.Height; $y += 9) { $k = $foto.GetPixel($x, $y).ToArgb(); $colores[$k] = 1 + [int]$colores[$k]; $muestras++ } }
        $dominante = ($colores.Values | Measure-Object -Maximum).Maximum / [Math]::Max(1, $muestras)
        [void]$l.Add("Colores distintos en la captura: $($colores.Count); el más repetido ocupa el $([int]($dominante * 100)) %")
        $visto = @{}
        foreach ($n in 'carpeta', 'dian') {
          $t0 = Get-Date
          $e = [Win]::Buscar($foto, $plantillas[$n], 14)
          if ($e) { $visto[$n] = 'igual'; [void]$l.Add("Botón '$n': se ve (igual que el dibujo guardado) en ($($e[0]), $($e[1])) - $([int]((Get-Date) - $t0).TotalMilliseconds) ms"); continue }
          $m = [Win]::BuscarMascara($foto, $plantillas[$n], 26, 16)
          if ($m) { $visto[$n] = 'colores'; [void]$l.Add("Botón '$n': se ve, pero con otros colores (diferencia $($m[2] / 10), fondo $($m[3] / 10)). Este equipo pinta los botones distinto; se tolera."); continue }
          $c = [Win]::Buscar($foto, $plantillas[$n], 60)
          $cerca = if ($c) { "el sitio más parecido difiere en media $([Math]::Round([Win]::Parecido($foto, $plantillas[$n], $c[0] - [int]($plantillas[$n].Width / 2), $c[1] - [int]($plantillas[$n].Height / 2)), 1)) por color (el límite es 14)" } else { 'nada se le parece' }
          $visto[$n] = 'no'
          [void]$l.Add("Botón '$n': NO se ve por su dibujo; $cerca." + $(if ($n -eq 'dian') { ' (El botón DIAN puede no verse hasta marcar una factura.)' } else { '' }))
          if ($n -eq 'carpeta') {
            # ¿Se puede localizar por otro camino? Se guarda un recorte ampliado de ese sitio para verlo.
            $alt = Find-Alternativo $foto 'carpeta'
            if ($alt) {
              $visto[$n] = 'alternativo'
              [void]$l.Add("  Pero se localiza por el botón DIAN o por la última posición conocida: ($($alt[0]), $($alt[1])).")
              $rc = New-Object System.Drawing.Rectangle([Math]::Max(0, $alt[0] - 24), [Math]::Max(0, $alt[1] - 18), 48, 36)
              if ($rc.Right -le $foto.Width -and $rc.Bottom -le $foto.Height) {
                $z = $foto.Clone($rc, $foto.PixelFormat); $g2 = New-Object System.Drawing.Bitmap(($rc.Width * 8), ($rc.Height * 8))
                $gg = [System.Drawing.Graphics]::FromImage($g2); $gg.InterpolationMode = 'NearestNeighbor'; $gg.DrawImage($z, 0, 0, $g2.Width, $g2.Height); $gg.Dispose()
                $g2.Save((Join-Path $salida 'diagnostico-carpeta.png')); $g2.Dispose(); $z.Dispose()
              }
            }
          }
        }
        try {
          $t0 = Get-Date
          $trozo = $foto.Clone((New-Object System.Drawing.Rectangle(0, 0, [Math]::Min(400, $foto.Width), [Math]::Min(60, $foto.Height))), $foto.PixelFormat)
          [void](Read-Texto $trozo); $trozo.Dispose()
          [void]$l.Add("Lectura de texto: $([int]((Get-Date) - $t0).TotalMilliseconds) ms")
        } catch { [void]$l.Add("Lectura de texto: FALLÓ ($($_.Exception.Message))") }
        $foto.Dispose()
        $resultado = switch ($visto['carpeta']) {
          'igual'   { 'Todo bien: se ve el botón de la carpeta.' }
          'colores' { 'Funciona, pero este equipo pinta los botones con otros colores. El programa lo tolera.' }
          'alternativo' { 'Funciona: el botón de la carpeta se localiza por el botón DIAN que tiene al lado (su dibujo en este equipo es distinto).' }
          default   { 'NO se ve el botón de la carpeta. Comprueba que EmpreSis esté en "Entrada y Edición de Mercancía", pestaña "Eventos Electrónicos RADIAN", y que haya terminado de dibujarse (en un equipo lento tarda). Si ya lo está, hay que mirar la imagen diagnostico-formulario.png.' }
        }
      }
    }
  }
  [void]$l.Add("RESULTADO: $resultado")
  Set-Content (Join-Path $salida 'diagnostico.txt') $l -Encoding UTF8
  $resultado
}


# ---------- Si el dibujo de un botón no coincide en este equipo: otras formas de localizarlo ----------
function Get-Distancia([string]$a, [string]$b) {
  # Distancia de edición (letras que hay que cambiar, quitar o añadir), con dos filas en lugar de una tabla.
  $antes = 0..$b.Length
  for ($i = 1; $i -le $a.Length; $i++) {
    $fila = New-Object 'int[]' ($b.Length + 1)
    $fila[0] = $i
    for ($j = 1; $j -le $b.Length; $j++) {
      $cambio = if ($a[$i - 1] -eq $b[$j - 1]) { 0 } else { 1 }
      $quitar = $antes[$j] + 1
      $poner = $fila[$j - 1] + 1
      $igual = $antes[$j - 1] + $cambio
      $fila[$j] = [Math]::Min([Math]::Min($quitar, $poner), $igual)
    }
    $antes = $fila
  }
  $antes[$b.Length]
}
# ¿La palabra leída es la esperada, aunque el reconocimiento de texto se equivoque en una letra?
function Test-Parecida([string]$leida, [string]$esperada) {
  $a = ($leida.ToLowerInvariant() -replace '[^a-z]', '')
  if (-not $a -or [Math]::Abs($a.Length - $esperada.Length) -gt 1) { return $false }
  (Get-Distancia $a $esperada) -le 1
}
# Los botones de texto (Aceptar, Cancelar) se localizan por su rótulo, en la mitad de abajo de la ventana.
function Find-PorTexto($foto, [string]$palabra) {
  $w = $foto.Width; $h = $foto.Height; $mitad = [int]($h * 0.5); $medio = [int]($w * 0.5)
  # El reconocimiento de texto se salta a veces las palabras sueltas dentro de un recuadro: si no sale en la
  # imagen entera, se prueba solo con la mitad de abajo y con cada cuarto de esa mitad.
  $zonas = @(@(0, 0, $w, $h), @(0, $mitad, $w, ($h - $mitad)), @(0, $mitad, $medio, ($h - $mitad)), @($medio, $mitad, ($w - $medio), ($h - $mitad)))
  $todas = @()
  foreach ($zona in $zonas) {
    $entera = $zona[2] -eq $w -and $zona[3] -eq $h
    $trozo = if ($entera) { $foto } else { $foto.Clone((New-Object System.Drawing.Rectangle($zona[0], $zona[1], $zona[2], $zona[3])), $foto.PixelFormat) }
    try { $leidas = @(Read-Texto $trozo -Palabras) } finally { if (-not $entera) { $trozo.Dispose() } }
    $dentro = @($leidas | ForEach-Object { [pscustomobject]@{ Texto = $_.Texto; X = $_.X + $zona[0]; Y = $_.Y + $zona[1] } })
    $todas += $dentro
    $hallada = @($dentro | Where-Object { (Test-Parecida $_.Texto $palabra) -and $_.Y -gt ($h * 0.4) } | Sort-Object Y -Descending)
    if ($hallada) { return @([int]$hallada[0].X, [int]$hallada[0].Y) }
  }
  Anotar-Detalle "no encuentro el texto '$palabra'; en la imagen de $($w)x$($h) leí: $(($todas | Select-Object -First 40 | ForEach-Object { "$($_.Texto)@$($_.X),$($_.Y)" }) -join ' ')"
  $null
}
# ¿Hay un dibujo (no un fondo liso) en ese punto? Evita pulsar en un hueco.
function Test-HayDibujo($foto, $p) {
  $x0 = $p[0] - 8; $y0 = $p[1] - 8
  if ($x0 -lt 0 -or $y0 -lt 0 -or $x0 + 16 -gt $foto.Width -or $y0 + 16 -gt $foto.Height) { return $false }
  $v = New-Object System.Collections.ArrayList
  for ($y = $y0; $y -lt $y0 + 16; $y++) { for ($x = $x0; $x -lt $x0 + 16; $x++) { $c = $foto.GetPixel($x, $y); [void]$v.Add(0.3 * $c.R + 0.59 * $c.G + 0.11 * $c.B) } }
  $media = ($v | Measure-Object -Average).Average
  $dev = [Math]::Sqrt((($v | ForEach-Object { ($_ - $media) * ($_ - $media) }) | Measure-Object -Average).Average)
  $dev -gt 6
}
# ¿Se lee el rótulo "Cargar Archivo XML / ZIP"? Solo existe en la pestaña de eventos.
function Test-Rotulo($foto) {
  $palabras = @(Read-Texto $foto -Palabras | ForEach-Object { $_.Texto })
  (@($palabras | Where-Object { Test-Parecida $_ 'cargar' }).Count -gt 0) -and (@($palabras | Where-Object { Test-Parecida $_ 'archivo' }).Count -gt 0)
}
# La distancia entre el botón de la carpeta y el DIAN es siempre la misma en pantalla: se recuerda la última vista.
$archivoPosiciones = Join-Path $Ajustes 'posiciones.json'
function Get-Posiciones { try { Get-Content $archivoPosiciones -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json } catch { $null } }
function Save-Posiciones($foto) {
  $c = [Win]::Buscar($foto, $plantillas['carpeta'], 14)
  if (-not $c) { return }
  $d = [Win]::Buscar($foto, $plantillas['dian'], 14)
  $datos = [ordered]@{ ancho = $foto.Width; alto = $foto.Height; carpeta = @($c[0], $c[1]) }
  if ($d) { $datos['dian'] = @($d[0], $d[1]); $datos['desplazamiento'] = @(($c[0] - $d[0]), ($c[1] - $d[1])) }
  New-Item -ItemType Directory $Ajustes -Force | Out-Null
  ($datos | ConvertTo-Json -Compress) | Set-Content $archivoPosiciones -Encoding UTF8
}
function Find-Alternativo($foto, [string]$nombre) {
  if ($nombre -in 'aceptar', 'cancelar') {
    $p = Find-PorTexto $foto $nombre
    if ($p) { Anotar-Detalle "'$nombre' localizado por su texto (el dibujo guardado no coincide en este equipo)"; return $p }
    return $null
  }
  if ($nombre -ne 'carpeta') { return $null }
  $g = Get-Posiciones
  $d = Find-EnFoto $foto 'dian'
  if ($d) {
    # el botón DIAN está a la vista: la carpeta queda a su izquierda, a la distancia de siempre (por defecto 65 px)
    $des = if ($g -and $g.desplazamiento) { @([int]$g.desplazamiento[0], [int]$g.desplazamiento[1]) } else { @(-65, -1) }
    $p = @(($d[0] + $des[0]), ($d[1] + $des[1]))
    if (Test-HayDibujo $foto $p) { Anotar-Detalle "'carpeta' localizado junto al botón DIAN (el dibujo guardado no coincide en este equipo)"; return $p }
  }
  # Sin DIAN a la vista: la última posición vista, solo si la pantalla mide lo mismo y se lee el rótulo de la pestaña.
  if ($g -and [int]$g.ancho -eq $foto.Width -and [int]$g.alto -eq $foto.Height) {
    $p = @([int]$g.carpeta[0], [int]$g.carpeta[1])
    $dibujo = Test-HayDibujo $foto $p
    $rotulo = if ($dibujo) { Test-Rotulo $foto } else { $false }
    if ($dibujo -and $rotulo) { Anotar-Detalle "'carpeta' en la última posición conocida (el dibujo guardado no coincide en este equipo)"; return $p }
    Anotar-Detalle "última posición de 'carpeta' descartada: hay dibujo en ese punto: $dibujo; se lee el rótulo de la pestaña: $rotulo"
  } elseif ($g) {
    Anotar-Detalle "última posición de 'carpeta' descartada: la pantalla mide $($foto.Width)x$($foto.Height) y antes $($g.ancho)x$($g.alto)"
  }
  $null
}

function Find-Boton($h, [string]$nombre) {
  $foto = Get-Foto $h
  $donde = Find-EnFoto $foto $nombre
  if ($donde) {
    # Con el dibujo reconocido tal cual, se aprovecha para recordar dónde están los botones (una vez al día).
    if ($nombre -eq 'carpeta' -and (-not (Test-Path $archivoPosiciones) -or (Get-Item $archivoPosiciones).LastWriteTime.Date -lt (Get-Date).Date) -and ([Win]::Buscar($foto, $plantillas['carpeta'], 14))) {
      try { Save-Posiciones $foto } catch { }
    }
  } else {
    $donde = Find-Alternativo $foto $nombre
  }
  $foto.Dispose()
  if (-not $donde) { return $null }
  $r = Get-Rect $h; $e = Get-Escala $h
  $p = New-Object Win+POINT
  $p.X = $r.Left + [int]($donde[0] * $e); $p.Y = $r.Top + [int]($donde[1] * $e)
  [void][Win]::ScreenToClient($h, [ref]$p)
  $p
}
function Send-Clic($h, $p) {
  $l = [IntPtr](($p.Y -shl 16) -bor ($p.X -band 0xFFFF))
  [void][Win]::PostMessage($h, 0x0200, [IntPtr]::Zero, $l)
  [void][Win]::PostMessage($h, 0x0201, [IntPtr]1, $l)
  Start-Sleep -Milliseconds 60
  [void][Win]::PostMessage($h, 0x0202, [IntPtr]::Zero, $l)
}
# Mueve el ratón al punto (coordenadas de pantalla) solo si ahí se ve una ventana de EmpreSis.
function Set-RatonSobreEmpreSis([int]$x, [int]$y) {
  [void][Win]::SetForegroundWindow($script:principal)
  [void][Win]::SetCursorPos($x, $y)
  Start-Sleep -Milliseconds 200
  Anotar-Detalle "ratón en pantalla $x,$y; proceso ahí $([Win]::ProcesoEn($x, $y)), EmpreSis $($script:idProceso)"
  if (-not (Esperar-Hasta { if ([Win]::ProcesoEn($x, $y) -eq $script:idProceso) { $true } } 4000)) {
    $script:interrumpido = $true   # no hubo clic: se puede repetir
    throw 'Hay otra ventana tapando EmpreSis donde tenía que hacer clic. Quítala y vuelve a ejecutar (no hice clic).'
  }
}
function Send-ClicReal($h, $p) {
  $q = New-Object Win+POINT; $q.X = $p.X; $q.Y = $p.Y
  [void][Win]::ClientToScreen($h, [ref]$q)
  Set-RatonSobreEmpreSis $q.X $q.Y
  $donde = New-Object Win+POINT; [void][Win]::GetCursorPos([ref]$donde)
  if ([Math]::Abs($donde.X - $q.X) -gt 3 -or [Math]::Abs($donde.Y - $q.Y) -gt 3) {
    $script:interrumpido = $true   # no hubo clic: se puede repetir
    throw "El ratón se movió antes del clic (está en $($donde.X),$($donde.Y) y debía estar en $($q.X),$($q.Y)). No hice clic."
  }
  [Win]::mouse_event(0x0002, 0, 0, 0, [IntPtr]::Zero)
  Start-Sleep -Milliseconds 60
  [Win]::mouse_event(0x0004, 0, 0, 0, [IntPtr]::Zero)
}
# Pulsa un botón cuando la ventana está lista y comprueba el efecto. Si la app está ocupada espera;
# solo repite el clic cuando ya responde y el efecto no se produjo.
function Invoke-Boton($h, [string]$nombre, [scriptblock]$efecto, [int]$esperaMs = 3000) {
  foreach ($forma in 'fondo', 'fondo', 'raton') {
    $v = & $efecto
    if ($v) { return $v }
    Wait-Listo $h
    $p = Find-Boton $h $nombre
    if (-not $p) { throw "No veo el botón '$nombre' en la pantalla." }
    Anotar-Detalle "clic en '$nombre' ($forma) en $($p.X),$($p.Y)"
    if ($forma -eq 'raton') { Send-ClicReal $h $p } else { [void][Win]::SetForegroundWindow($script:principal); Send-Clic $h $p }
    $v = Esperar-Hasta $efecto $esperaMs
    if ($v) { return $v }
    Anotar-Detalle "sin efecto: '$nombre' ($forma)"
    Stop-SiHayRara   # un aviso delante explica el clic sin efecto: se atiende en vez de seguir pulsando
    $script:intento++
    $img = Get-FotoCruda $script:principal
    if ($img) { $img.Save((Join-Path $salida "sin-efecto-$($script:intento)-$nombre-$forma.png")); $img.Dispose() }
    if ($h -eq $script:formulario -and -not (Find-Boton $h 'carpeta')) {
      throw "Después de pulsar '$nombre' ($forma), EmpreSis cambió de pantalla o de pestaña. No hice más clics; quedó la foto en resultados."
    }
    $v = Esperar-Hasta { if ([Win]::Responde($script:principal)) { $true } } 60000
    $v = Esperar-Hasta $efecto 1000
    if ($v) { return $v }
  }
  return $null
}

# ---------- Ventanas de EmpreSis ----------
function Get-VentanaArchivo { [Win]::Superiores($script:idProceso) | Where-Object { [Win]::Titulo($_) -like 'Seleccione su Archivo*' } | Select-Object -First 1 }
function Get-Cuadro {
  @([Win]::Hijas($script:principal)) + @([Win]::Superiores($script:idProceso)) | Where-Object { [Win]::Titulo($_) -like '*Evento Electr*' } | Select-Object -First 1
}
# Cualquier mensaje o ventana con título que no estuviera al empezar.
function Get-VentanaRara {
  # Los avisos de EmpreSis ("¡Atención!") no siempre son ventanas estándar de Windows: se reconocen también por su título.
  $mensaje = [Win]::Superiores($script:idProceso) | Where-Object {
    $_ -ne $script:principal -and [Win]::Titulo($_) -notlike 'Seleccione su Archivo*' -and [Win]::Titulo($_) -notlike '*Evento Electr*' -and
    ([Win]::Clase($_) -eq '#32770' -or [Win]::Titulo($_) -match '(?i)atenci')
  } | Select-Object -First 1
  if ($mensaje) { return $mensaje }
  [Win]::Hijas($script:principal) | Where-Object {
    $t = [Win]::Titulo($_)
    $t -and $t -notlike '*Evento Electr*' -and $t -notlike '*Transmitiendo*' -and -not $script:conocidas[$t] -and [Win]::Clase($_) -notmatch '^(Static|Button|Edit|ComboBox|ScrollBar|ToolbarWindow32|SHELLDLL_DefView|SysListView32|SysHeader32)'
  } | Select-Object -First 1
}
# "¿Desea Generar una nueva Entrada por Compras?" La respuesta es SIEMPRE No (así lo hacen en la oficina).
function Get-PreguntaEntrada {
  foreach ($v in @([Win]::Superiores($script:idProceso)) + @([Win]::Hijas($script:principal))) {
    if ($v -eq $script:principal -or [Win]::Titulo($v) -notmatch '(?i)atenci') { continue }
    $texto = (@([Win]::Hijas($v)) | ForEach-Object { [Win]::Titulo($_) }) -join ' '
    if ($texto -notmatch '(?i)nueva\s+entrada') {
      # la ventana puede dibujar su propio texto: entonces se lee de la imagen
      $f = Get-FotoCruda $v
      if ($f) { $texto = Read-Texto $f; $f.Dispose() }
    }
    if ($texto -match '(?i)nueva\s+entrada') { return $v }
  }
}
# Dónde está el botón "No" dentro de la imagen de la pregunta. El reconocimiento de texto a veces se salta
# una palabra tan corta: entonces se toma el botón simétrico a "Si", siempre en la mitad derecha.
function Find-BotonNo([System.Drawing.Bitmap]$foto) {
  $arriba = [int]($foto.Height * 0.5); $mitad = [int]($foto.Width * 0.5)
  foreach ($zona in @(@(0, 0), @($mitad, $arriba))) {
    $trozo = $foto.Clone((New-Object System.Drawing.Rectangle($zona[0], $zona[1], ($foto.Width - $zona[0]), ($foto.Height - $zona[1]))), $foto.PixelFormat)
    $p = Read-Texto $trozo -Palabras | Where-Object { $_.Texto -match '^N[o0]$' -and ($_.Y + $zona[1]) -gt $arriba -and ($_.X + $zona[0]) -gt $mitad } | Select-Object -Last 1
    $trozo.Dispose()
    if ($p) { return @(($p.X + $zona[0]), ($p.Y + $zona[1])) }
  }
  $trozo = $foto.Clone((New-Object System.Drawing.Rectangle(0, $arriba, $foto.Width, ($foto.Height - $arriba))), $foto.PixelFormat)
  $si = Read-Texto $trozo -Palabras | Where-Object { $_.Texto -match '^S[iíl1]$' -and $_.X -lt $mitad } | Select-Object -First 1
  $trozo.Dispose()
  if ($si) { return @(($foto.Width - $si.X), ($si.Y + $arriba)) }
}
# Nunca se pulsa Enter ni la barra espaciadora, que podrían caer en "Sí".
function Answer-PreguntaEntrada {
  $v = Get-PreguntaEntrada
  if (-not $v) { return $false }
  Anotar 'EmpreSis pregunta si crear una nueva entrada por compras: respondo No'
  $f = Get-FotoCruda $v
  if ($f) { $f.Save((Join-Path $salida "pregunta-entrada-$(Get-Date -Format 'HHmmss').png")); $f.Dispose() }
  $boton = [Win]::Hijas($v) | Where-Object { ([Win]::Titulo($_) -replace '[&\\<]', '') -eq 'No' } | Select-Object -First 1
  if ($boton) { [void][Win]::PostMessage($boton, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero) }
  foreach ($forma in 'fondo', 'raton') {
    if (Esperar-Hasta { -not (Get-PreguntaEntrada) } 2000) { return $true }
    # botón dibujado por la propia aplicación: se busca la palabra "No" en la fila de botones
    $f = Get-Foto $v
    $donde = Find-BotonNo $f
    $f.Dispose()
    if (-not $donde) { break }
    $r = Get-Rect $v; $e = Get-Escala $v
    $p = New-Object Win+POINT
    $p.X = $r.Left + [int]($donde[0] * $e); $p.Y = $r.Top + [int]($donde[1] * $e)
    [void][Win]::ScreenToClient($v, [ref]$p)
    Anotar-Detalle "clic en 'No' ($forma) en $($p.X),$($p.Y)"
    if ($forma -eq 'raton') { Send-ClicReal $v $p } else { Send-Clic $v $p }
  }
  if (-not (Esperar-Hasta { -not (Get-PreguntaEntrada) } 3000)) { throw 'No pude responder a "¿Desea Generar una nueva Entrada por Compras?": pulsa No tú.' }
  return $true
}

function Stop-SiHayRara {
  if (Answer-PreguntaEntrada) { Start-Sleep -Milliseconds 300 }
  $v = Get-VentanaRara
  if ($v) {
    # "¡Falló ... de esta Factura!" puede llegar tarde, cuando el programa ya está haciendo otra cosa (la DIAN a
    # veces tarda en contestar). Solo tiene Aceptar y cerrarlo no envía nada: se cierra y el último evento
    # aceptado se da por no registrado; la factura se reintenta al final.
    $dicho = ''
    try { $dicho = Close-AvisoFallo $v } catch { }
    if ($dicho) {
      $script:falloDIAN = $dicho
      throw "la DIAN no registró el último evento: $dicho"
    }
    $f = Get-FotoCruda $v
    if ($f) { $f.Save((Join-Path $salida "ventana-inesperada-$(Get-Date -Format 'HHmmss').png")); $f.Dispose() }
    throw "Apareció una ventana que no conozco: '$([Win]::Titulo($v))'. Revísala en EmpreSis."
  }
}

function ConvertTo-Comparable([string]$t) { $t.ToUpperInvariant() -replace '[^A-Z0-9]', '' -replace 'O', '0' -replace '[IL]', '1' -replace 'S', '5' -replace 'B', '8' -replace 'Z', '2' }

# ¿El cuadro muestra la factura que toca? El reconocimiento de texto a veces se come una letra repetida del
# prefijo ("FETT 37363" lo lee "FET 37363"). Por eso las letras repetidas se igualan, pero los NÚMEROS tienen
# que coincidir exactamente: sigue siendo imposible confundir dos facturas de números distintos.
function Test-MismoDocumento([string]$leido, [string]$esperado) {
  $a = ConvertTo-Comparable $leido
  $b = ConvertTo-Comparable $esperado
  if (-not $a -or -not $b) { return $false }
  if ($a -ceq $b) { return $true }
  ($a -creplace '([A-Z])\1+', '$1') -ceq ($b -creplace '([A-Z])\1+', '$1')
}

# Abre el cuadro del evento y devuelve qué factura y qué evento muestra.
function Open-Cuadro {
  Stop-SiHayRara
  if (Get-Cuadro) { throw 'Ya había un cuadro de evento abierto.' }
  $cuadro = Invoke-Boton $script:formulario 'dian' { Get-Cuadro }
  if (-not $cuadro) { Stop-SiHayRara; throw 'El botón DIAN no abrió el cuadro.' }
  Wait-Listo $cuadro
  # Se relee hasta entender el número y el evento: mirar de nuevo no envía nada.
  $foto = $null
  foreach ($intento in 1..4) {
    if ($foto) { $foto.Dispose(); Start-Sleep -Milliseconds 700 }
    $foto = Get-Foto $cuadro
    $ancho = $foto.Width; $alto = $foto.Height
    # El número se lee primero recortando solo su línea: leyendo el cuadro entero a veces se la salta.
    $franja = $foto.Clone((New-Object System.Drawing.Rectangle([int]($ancho * 0.04), [int]($alto * 0.33), [int]($ancho * 0.445), [int]($alto * 0.24))), $foto.PixelFormat)
    $documento = ''
    $texto = Read-Texto $franja
    $franja.Dispose()
    if ($texto -notmatch '(?i)Documento\s*:\s*([^|]+)') { $texto = Read-Texto $foto }
    if ($texto -match '(?i)Documento\s*:\s*([^|]+)') { $documento = $Matches[1].Trim() }
    $zona = New-Object System.Drawing.Rectangle([int]($ancho * 0.485), [int]($alto * 0.35), [int]($ancho * 0.435), [int]($alto * 0.23))
    $combo = $foto.Clone($zona, $foto.PixelFormat)
    $lecturas = @((Read-Texto $combo -Invertir), (Read-Texto $combo))
    $combo.Dispose()
    # El código solo vale si además coincide su descripción.
    $codigo = ''
    foreach ($t in $lecturas) {
      if ($t -match '^\W*0?30' -and $t -match '(?i)acuse') { $codigo = '030' }
      elseif ($t -match '^\W*0?32' -and $t -match '(?i)recibo') { $codigo = '032' }
      elseif ($t -match '^\W*0?33' -and $t -match '(?i)acepta') { $codigo = '033' }
      if ($codigo) { break }
    }
    # Vacío de verdad: sin texto leído y sin letras (blancas) dentro del desplegable.
    $blancos = [Win]::Blancos($foto, [int]($ancho * 0.50), [int]($alto * 0.39), [int]($ancho * 0.38), [int]($alto * 0.09))
    $vacio = -not $codigo -and -not ("$($lecturas -join '')".Trim()) -and $blancos -lt 0.01
    if ($documento -and ($codigo -or $vacio)) { break }
    Anotar-Detalle "cuadro leído a medias (intento $intento): documento=[$documento] evento=[$($lecturas -join ' / ')]"
  }
  [pscustomobject]@{ Ventana = $cuadro; Foto = $foto; Documento = $documento; Codigo = $codigo; Vacio = $vacio; Leido = ($lecturas -join ' / ') }
}
function Close-Cuadro($cuadro) {
  if (-not (Get-Cuadro)) { return }
  $cerrado = $null
  try { $cerrado = Invoke-Boton $cuadro 'cancelar' { -not (Get-Cuadro) } } catch { Anotar-Detalle "no pude pulsar Cancelar: $($_.Exception.Message)" }
  if (-not $cerrado) {
    # Cerrar la ventana del cuadro no envía nada: es lo mismo que cancelar.
    [void][Win]::PostMessage($cuadro, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)
    $cerrado = Esperar-Hasta { -not (Get-Cuadro) } 4000
  }
  if (-not $cerrado) { throw 'No pude cancelar el cuadro del evento: pulsa Cancelar tú.' }
}

function Test-Parar {
  $parar = ([Win]::GetAsyncKeyState(0x1B) -band 0x8000) -ne 0
  if ($ArchivoParar -and (Test-Path $ArchivoParar)) { $parar = $true }
  try { while ([Console]::KeyAvailable) { if ([Console]::ReadKey($true).Key -eq 'Q') { $parar = $true } } }
  catch [System.InvalidOperationException] { }
  $parar
}

# Alguien está usando el equipo: se espera a que el ratón lleve 3 segundos quieto y sin botones pulsados.
function Wait-RatonQuieto {
  $fin = (Get-Date).AddMinutes(5)
  $antes = New-Object Win+POINT; [void][Win]::GetCursorPos([ref]$antes)
  $desde = Get-Date
  while ((Get-Date) -lt $fin) {
    Start-Sleep -Milliseconds 200
    if (Test-Parar) { return 'parar' }
    $ahora = New-Object Win+POINT; [void][Win]::GetCursorPos([ref]$ahora)
    $pulsado = (([Win]::GetAsyncKeyState(0x01) -bor [Win]::GetAsyncKeyState(0x02)) -band 0x8000) -ne 0
    if ($pulsado -or $ahora.X -ne $antes.X -or $ahora.Y -ne $antes.Y) { $antes = $ahora; $desde = Get-Date }
    elseif (((Get-Date) - $desde).TotalSeconds -ge 3) { return 'quieto' }
  }
  'sigue'
}

# Antes de repetir una factura interrumpida se cierra lo que haya quedado abierto (sin aceptar nada),
# para volver a abrirlo y comprobar de nuevo qué factura y qué evento muestra.
function Reset-Pantalla {
  [void][Win]::SetForegroundWindow($script:principal)
  $archivo = Get-VentanaArchivo
  if ($archivo) {
    [void][Win]::PostMessage($archivo, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)   # cerrar = cancelar
    [void](Esperar-Hasta { -not (Get-VentanaArchivo) } 5000)
  }
  $cuadro = Get-Cuadro
  if ($cuadro) { Close-Cuadro $cuadro }
}

# Busca en la parte visible de la lista la fila cuyo CUFE empieza como el de la factura.
# Devuelve su posición en la foto y el número de la columna "Even. Envi." (si se lee).
function Get-Fila($factura) {
  $nombre = if ($factura.Cufe) { $factura.Cufe } else { [IO.Path]::GetFileNameWithoutExtension($factura.Archivo) }
  $buscado = ConvertTo-Comparable $nombre
  if ($buscado.Length -lt 8) { return $null }
  $buscado = $buscado.Substring(0, 8)
  $foto = Get-Foto $script:formulario
  # solo la lista: la casilla con la ruta del archivo, más arriba, también contiene el CUFE
  $dian = Find-EnFoto $foto 'dian'
  if (-not $dian) { $dian = Find-EnFoto $foto 'carpeta' }   # van en la misma línea
  $palabras = @(Read-Texto $foto -Palabras)
  $foto.Dispose()
  $cufe = $palabras | Where-Object { (ConvertTo-Comparable $_.Texto).StartsWith($buscado) -and (-not $dian -or $_.Y -gt $dian[1] + 20) } | Select-Object -Last 1
  if (-not $cufe) { return $null }
  $columna = $palabras | Where-Object { $_.Texto -match '(?i)^envi' } | Select-Object -First 1
  $eventos = ''
  if ($columna) {
    $n = $palabras | Where-Object { $_.Texto -match '^[123]$' -and [Math]::Abs($_.Y - $cufe.Y) -le 7 -and [Math]::Abs($_.X - $columna.X) -le 22 } | Select-Object -First 1
    if ($n) { $eventos = $n.Texto }
  }
  [pscustomobject]@{ X = $cufe.X; Y = $cufe.Y; Eventos = $eventos }
}

# Rueda del ratón sobre la lista (solo desplaza). Devuelve $true si la imagen cambió.
function Move-Lista([int]$pasos) {
  $antes = Get-Foto $script:formulario
  $r = Get-Rect $script:formulario; $e = Get-Escala $script:formulario
  $x = $r.Left + [int]($antes.Width * 0.5 * $e); $y = $r.Top + [int]($antes.Height * 0.55 * $e)
  $delta = $pasos * 120
  $cambio = $false
  foreach ($forma in 'fondo', 'raton') {
    if ($forma -eq 'fondo') {
      [void][Win]::PostMessage($script:formulario, 0x020A, [IntPtr]($delta * 65536), [IntPtr](($y -shl 16) -bor ($x -band 0xFFFF)))
    } else {
      Set-RatonSobreEmpreSis $x $y
      [Win]::mouse_event(0x0800, 0, 0, [uint32]([int64]$delta -band 0xFFFFFFFFL), [IntPtr]::Zero)
    }
    Start-Sleep -Milliseconds 250
    Wait-Listo $script:formulario
    $despues = Get-Foto $script:formulario
    $cambio = [Win]::Distintos($antes, $despues) -gt 0.003
    $despues.Dispose()
    if ($cambio) { break }
  }
  $antes.Dispose()
  $cambio
}

# Marca en la lista la fila de una factura que ya estaba cargada, desplazándose si hace falta.
function Select-Fila($factura) {
  $fila = Get-Fila $factura
  foreach ($direccion in -4, 4) {   # primero hacia abajo, después hacia arriba
    for ($i = 0; $i -lt 60 -and -not $fila; $i++) {
      if (-not (Move-Lista $direccion)) { break }
      $fila = Get-Fila $factura
    }
    if ($fila) { break }
  }
  if (-not $fila) { return $false }
  $r = Get-Rect $script:formulario; $e = Get-Escala $script:formulario
  $p = New-Object Win+POINT
  $p.X = $r.Left + [int]($fila.X * $e); $p.Y = $r.Top + [int]($fila.Y * $e)
  [void][Win]::ScreenToClient($script:formulario, [ref]$p)
  Send-Clic $script:formulario $p
  Start-Sleep -Milliseconds 300
  Wait-Listo $script:formulario
  return $true
}

# Cierra el aviso "Ya se cargó antes este Documento". Devuelve $false si no es ese aviso.
function Close-AvisoYaCargada($v) {
  $texto = ([Win]::Hijas($v) | Where-Object { [Win]::Clase($_) -eq 'Static' } | ForEach-Object { [Win]::Titulo($_) }) -join ' '
  if ($texto -notmatch '(?i)ya se carg') {
    $f = Get-FotoCruda $v
    if ($f) { $texto = Read-Texto $f; $f.Dispose() }
  }
  if ($texto -notmatch '(?i)ya se carg') { return $false }
  $boton = [Win]::Hijas($v) | Where-Object { [Win]::Clase($_) -eq 'Button' } | Select-Object -First 1
  if ($boton) { [void][Win]::PostMessage($boton, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero) }
  if (-not (Esperar-Hasta { -not (Get-VentanaRara) } 2000)) { [void][Win]::PostMessage($v, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero) }
  if (-not (Esperar-Hasta { -not (Get-VentanaRara) } 3000)) { throw 'No pude cerrar el aviso de documento ya cargado: pulsa Aceptar tú.' }
  return $true
}


# EmpreSis avisa "¡Archivo no válido como Factura Electrónica!" cuando no sabe leer el ZIP. Es un aviso suyo (no
# siempre una ventana estándar de Windows) y bloquea la pantalla: se lee, se cierra y esa factura se deja aparte.
# Devuelve el texto del aviso, o '' si la ventana es otra cosa.
function Close-AvisoArchivoInvalido($v) {
  $texto = ([Win]::Hijas($v) | ForEach-Object { [Win]::Titulo($_) } | Where-Object { $_ }) -join ' '
  $foto = Get-FotoCruda $v
  if ($texto -notmatch '(?i)archivo\s+no\s+v.lido|no\s+v.lido\s+como') {
    if ($foto) { $texto = Read-Texto $foto }
  }
  if ($texto -notmatch '(?i)archivo\s+no\s+v.lido|no\s+v.lido\s+como') { if ($foto) { $foto.Dispose() }; return '' }
  if ($foto) { $foto.Save((Join-Path $salida "aviso-archivo-invalido-$(Get-Date -Format 'HHmmss').png")) }
  # Cerrar: el botón "Aceptar" (de cualquier clase), o su texto en la imagen, o cerrar la ventana.
  $boton = [Win]::Hijas($v) | Where-Object { ([Win]::Titulo($_) -replace '[&\s]', '') -match '^(?i)aceptar$' } | Select-Object -First 1
  if ($boton) { [void][Win]::PostMessage($boton, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero) }
  if (-not (Esperar-Hasta { -not (Get-VentanaRara) } 2500) -and $foto) {
    $donde = Find-PorTexto $foto 'aceptar'
    if ($donde) {
      $rv = Get-Rect $v; $ev = Get-Escala $v
      $pv = New-Object Win+POINT; $pv.X = $rv.Left + [int]($donde[0] * $ev); $pv.Y = $rv.Top + [int]($donde[1] * $ev)
      [void][Win]::ScreenToClient($v, [ref]$pv)
      Send-Clic $v $pv
    }
  }
  if (-not (Esperar-Hasta { -not (Get-VentanaRara) } 2500)) { [void][Win]::PostMessage($v, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero) }
  if ($foto) { $foto.Dispose() }
  if (-not (Esperar-Hasta { -not (Get-VentanaRara) } 3000)) { throw 'EmpreSis avisó de que el archivo no es válido y no pude cerrar el aviso: pulsa Aceptar tú.' }
  if ($texto -match '(?i)¡?\s*(archivo\s+no\s+v.lido[^!]*)!?') { return ($Matches[1] -replace '\s+', ' ').Trim() }
  'archivo no válido'
}

# Carga el ZIP. Devuelve $true si EmpreSis avisó de que ese documento ya estaba cargado.
function Open-Archivo($factura) {
  $ruta = $factura.Ruta
  Stop-SiHayRara
  $estabaALaVista = [bool](Get-Fila $factura)
  $dlg = Invoke-Boton $script:formulario 'carpeta' { Get-VentanaArchivo }
  if (-not $dlg) { throw 'La carpeta verde no abrió la ventana de archivos.' }
  $campo = Esperar-Hasta { [Win]::Hijas($dlg) | Where-Object { [Win]::Clase($_) -eq 'Edit' -and [Win]::GetDlgCtrlID($_) -eq 1148 } | Select-Object -First 1 }
  [void](Esperar-Hasta { if ([Win]::Responde($dlg)) { $true } })
  $aceptar = [Win]::Hijas($dlg) | Where-Object { [Win]::Clase($_) -eq 'Button' -and [Win]::GetDlgCtrlID($_) -eq 1 } | Select-Object -First 1
  if (-not $campo -or -not $aceptar) { throw 'La ventana de archivos no es la esperada.' }
  [void][Win]::SendMessage($campo, 0x000C, [IntPtr]::Zero, $ruta)
  $leido = New-Object System.Text.StringBuilder 1000
  [void][Win]::SendMessageBuf($campo, 0x000D, [IntPtr]1000, $leido)
  if ($leido.ToString() -ne $ruta) { throw 'No pude escribir la ruta del archivo.' }
  [void][Win]::PostMessage($aceptar, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)
  if (-not (Esperar-Hasta { -not (Get-VentanaArchivo) } 8000)) { Stop-SiHayRara; throw 'La ventana de archivos no se cerró.' }
  # Esperar una señal clara: el aviso de EmpreSis, o la fila de esta factura apareciendo en la lista.
  # Si no sale ninguna, se sigue; el número de factura del cuadro DIAN es el freno final.
  $aviso = Esperar-Hasta {
    if (Answer-PreguntaEntrada) { return }   # respondida: se sigue esperando la fila
    $v = Get-VentanaRara
    if ($v) { return $v }
    if (-not $estabaALaVista -and (Get-Fila $factura)) { return 'cargada' }
  } 12000
  if ($aviso -isnot [IntPtr]) { $aviso = Esperar-Hasta { if (Answer-PreguntaEntrada) { return }; Get-VentanaRara } 1500 }
  $yaEstaba = $false
  if ($aviso) {
    $yaEstaba = Close-AvisoYaCargada $aviso
    if (-not $yaEstaba) {
      $invalido = Close-AvisoArchivoInvalido $aviso
      if ($invalido) {
        $script:archivoInvalido = $invalido   # se ignora: el archivo se aparta y se sigue con las demás (sin reintentar)
        throw "EmpreSis no acepta este archivo («$invalido»)"
      }
    }
  }
  Stop-SiHayRara
  return $yaEstaba
}

# Espera a que EmpreSis termine de transmitir.
function Test-Transmitiendo {
  if (-not [Win]::Responde($script:principal)) { return $true }
  $f = Get-Foto $script:principal
  $t = (Read-Texto $f) -match '(?i)transmitiendo'
  $f.Dispose()
  $t
}
# EmpreSis avisa con "¡Falló ... de esta Factura!" cuando la DIAN no recibió el evento. Ese aviso solo
# tiene Aceptar: cerrarlo no envía nada. Devuelve lo que decía, o '' si la ventana es otra cosa.
function Close-AvisoFallo($v) {
  if ([Win]::Clase($v) -ne '#32770') { return '' }
  $titulo = [Win]::Titulo($v)
  if ($titulo -notmatch '(?i)fall.\b.*factura') { return '' }
  $botones = @([Win]::Hijas($v) | Where-Object { [Win]::Clase($_) -eq 'Button' })
  if ($botones.Count -ne 1) { return '' }
  $texto = (([Win]::Hijas($v) | Where-Object { [Win]::Clase($_) -eq 'Static' } | ForEach-Object { [Win]::Titulo($_) }) -join ' ').Trim()
  $f = Get-FotoCruda $v
  if ($f) { $f.Save((Join-Path $salida "aviso-fallo-$(Get-Date -Format 'HHmmss').png")); $f.Dispose() }
  [void][Win]::PostMessage($botones[0], 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)
  if (-not (Esperar-Hasta { -not (Get-VentanaRara) } 3000)) { [void][Win]::PostMessage($v, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero) }
  if (-not (Esperar-Hasta { -not (Get-VentanaRara) } 3000)) { throw "No pude cerrar el aviso '$titulo': pulsa Aceptar tú." }
  "$titulo $texto".Trim()
}

# Espera a que termine. Devuelve lo que dijo EmpreSis si el envío falló, o '' si no hubo aviso.
function Wait-Transmision {
  [void](Esperar-Hasta { if (Test-Transmitiendo) { $true } } 1500)   # darle tiempo a empezar
  $fin = (Get-Date).AddMinutes(3)
  $fallo = ''
  while ($true) {
    if (Answer-PreguntaEntrada) { continue }
    $v = Get-VentanaRara
    if ($v) {
      $dicho = Close-AvisoFallo $v
      if (-not $dicho) { Stop-SiHayRara }
      $fallo = $dicho
      continue
    }
    if (-not (Test-Transmitiendo)) { break }
    if ((Get-Date) -gt $fin) { throw 'La transmisión tarda demasiado. Revisa EmpreSis.' }
    Start-Sleep -Milliseconds 300
  }
  Wait-Listo $script:principal
  $v = Get-VentanaRara
  if ($v) { $dicho = Close-AvisoFallo $v; if ($dicho) { $fallo = $dicho } }
  Stop-SiHayRara
  $fallo
}

. (Join-Path $PSScriptRoot 'Comun.ps1')

function Add-Historial($f, [string]$eventos, [string]$estado) {
  $fila = [pscustomobject]@{ Cuando = (Get-Date -Format 'yyyy-MM-dd HH:mm'); Archivo = $f.Archivo; Factura = $f.Factura; Proveedor = $f.Proveedor; Total = $f.Total; Eventos = $eventos; Estado = $estado }
  # Si alguien tiene el historial abierto en Excel, el envío sigue.
  try { $fila | Export-Csv $historial -Append -NoTypeInformation -Encoding UTF8 -Delimiter ';' }
  catch { Anotar "no pude escribir en envios.csv (¿abierto en Excel?): $($f.Factura) $eventos $estado" 'Yellow' }
}

# ---------- Carpeta de los radianes ----------
# Lista las carpetas probables, como al elegir navegador, y deja buscar otra.
function Select-Carpeta([string]$deEmpreSis, [string]$actual) {
  $lista = @(Get-CarpetasProbables $deEmpreSis $actual)
  Write-Host ''
  Write-Host '¿En qué carpeta ponen los radianes por subir?' -ForegroundColor Yellow
  for ($i = 0; $i -lt $lista.Count; $i++) {
    $marca = if ($deEmpreSis -and $lista[$i] -eq $deEmpreSis) { '  (la de EmpreSis)' } else { '' }
    Write-Host "  $($i + 1). $($lista[$i])  [$((Get-ZipsRadian $lista[$i]).Count) ZIP de facturas]$marca"
  }
  Write-Host "  $($lista.Count + 1). Otra carpeta (la busco en una ventana)"
  while ($true) {
    $r = "$(Read-Host 'Escribe el número y pulsa Enter (solo Enter = 1)')".Trim()
    if (-not $r) { $r = '1' }
    if ($r -notmatch '^\d+$' -or [int]$r -lt 1 -or [int]$r -gt $lista.Count + 1) { Write-Host "Escribe un número del 1 al $($lista.Count + 1)."; continue }
    if ([int]$r -le $lista.Count) { return $lista[[int]$r - 1] }
    $d = New-Object System.Windows.Forms.FolderBrowserDialog
    $d.Description = 'Carpeta donde ponen los radianes por subir'
    if ($lista.Count) { $d.SelectedPath = $lista[0] }
    $dueno = New-Object System.Windows.Forms.Form; $dueno.TopMost = $true
    $ok = $d.ShowDialog($dueno) -eq 'OK'
    $dueno.Dispose()
    if ($ok) { return $d.SelectedPath }
  }
}


# Las capturas de lo que salió bien no se acumulan: pasados unos días se borran solas. Solo se borran las de
# facturas cuyo último resultado fue "completa" (las de facturas con algún problema se conservan más tiempo).
$DiasFotosBuenas = 30
$DiasFotosOtras = 90
function Remove-FotosViejas {
  $buenas = @{}
  if (Test-Path $historial) {
    try {
      foreach ($fila in (Import-Csv $historial -Delimiter ';' -Encoding UTF8)) { $buenas["$($fila.Factura)"] = ($fila.Estado -eq 'completa') }
    } catch { return }
  }
  $quitadas = 0
  foreach ($foto in Get-ChildItem $salida -Filter *.png -File -ErrorAction SilentlyContinue) {
    $dias = ((Get-Date) - $foto.LastWriteTime).TotalDays
    # <factura>-030.png, -032.png, -033.png: lo que el programa vio antes de cada envío
    if ($foto.BaseName -match '^(?<factura>.+)-(030|032|033)$') {
      if ($buenas[$Matches['factura']] -and $dias -gt $DiasFotosBuenas) { Remove-Item $foto.FullName -Force -ErrorAction SilentlyContinue; $quitadas++ }
    }
    # capturas de avisos y fallos: se guardan más tiempo por si hace falta revisarlas
    elseif ($foto.BaseName -match '^(sin-efecto|fallo|pregunta-entrada|aviso-fallo|aviso-archivo|ventana-inesperada|\d+-otra-factura|\d+-no-esperado)' -or $foto.BaseName -match '(otra-factura|no-esperado)$') {
      if ($dias -gt $DiasFotosOtras) { Remove-Item $foto.FullName -Force -ErrorAction SilentlyContinue; $quitadas++ }
    }
  }
  if ($quitadas) { Anotar-Detalle "capturas viejas borradas: $quitadas (de lo enviado bien, más de $DiasFotosBuenas días; de avisos, más de $DiasFotosOtras)" }
}

# ---------- Programa ----------
$pausa = { if (-not $SinPausa) { Write-Host ''; Read-Host 'Pulsa Enter AQUÍ para cerrar' | Out-Null } }
try {
  Write-Host ''
  Write-Host "== Eventos RADIAN en EmpreSis$(if ($Simulacro) { ' (SIMULACRO: no envía nada)' }) ==" -ForegroundColor Green
  # Dos envíos a la vez sobre la misma pantalla se pisarían.
  $nuevo = $false
  $script:turno = New-Object System.Threading.Mutex($true, 'Local\QuietRadianes-envio', [ref]$nuevo)
  if (-not $nuevo) { throw 'Ya hay un envío en marcha en este equipo.' }
  $app = Get-Process -Name $Proceso -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 -and $_.MainWindowTitle -like 'EmpreSis*' } | Select-Object -First 1
  if (-not $app) { throw 'No encuentro EmpreSis abierto.' }
  $script:idProceso = [uint32]$app.Id
  $script:principal = $app.MainWindowHandle
  $script:formulario = [Win]::Hijas($principal) | Where-Object { [Win]::Titulo($_) -like 'Entrada y Edici*' } | Select-Object -First 1
  if ($Diagnostico) { [void](Write-Diagnostico); return }   # solo mirar: nada de clics
  try { Remove-FotosViejas } catch { }   # limpieza de capturas viejas de lo que salió bien
  if (-not $formulario) { throw 'Abre "Entrada y Edición de Mercancía", pestaña "Eventos Electrónicos RADIAN".' }
  $script:conocidas = @{}
  [Win]::Hijas($principal) | ForEach-Object { $t = [Win]::Titulo($_); if ($t) { $script:conocidas[$t] = $true } }
  if ((Get-Cuadro) -or (Get-VentanaArchivo)) { throw 'Cierra primero el cuadro o la ventana de archivos que está abierta.' }
  # El botón DIAN no se exige aquí: en algunos equipos no se dibuja hasta marcar una factura.
  # A veces EmpreSis aún se está dibujando (o acaba de cerrarse una ventana): se espera un poco antes de rendirse.
  [void][Win]::SetForegroundWindow($script:principal)
  # Se mide lo que tarda este equipo en una foto y una búsqueda: si es lento, todas las esperas se alargan.
  $t0 = Get-Date
  $fotoMedida = Get-FotoCruda $formulario
  if ($fotoMedida) { [void](Find-EnFoto $fotoMedida 'carpeta'); $fotoMedida.Dispose() }
  $seg = ((Get-Date) - $t0).TotalSeconds
  $script:lento = [Math]::Min(4.0, [Math]::Max(1.0, $seg / 1.0))
  Anotar-Detalle "equipo: $(Get-DatosEquipo)"
  Anotar-Detalle "velocidad: una foto y una búsqueda tardan $([Math]::Round($seg, 2)) s; las esperas se multiplican por $([Math]::Round($script:lento, 1))"
  if (-not (Esperar-Hasta { Find-Boton $formulario 'carpeta' } 20000)) {
    try { [void](Write-Diagnostico) } catch { }
    throw "No veo el botón 'carpeta'. Ponte en la pestaña 'Eventos Electrónicos RADIAN' y quita cualquier ventana de encima de EmpreSis. Dejé un informe en la carpeta de resultados (diagnostico.txt)."
  }

  # La carpeta de los radianes: se elige la primera vez y queda guardada en este equipo
  if (-not $XmlGenerados -and $app.Path) { $XmlGenerados = Join-Path (Split-Path $app.Path) 'FE\XmlGenerados' }
  if ($XmlGenerados -and (Test-Path $XmlGenerados)) { $XmlGenerados = (Get-Item $XmlGenerados).FullName } else { $XmlGenerados = '' }
  $entrada = $Carpeta
  if (-not $entrada) {
    $archivoAjuste = Join-Path $Ajustes 'carpeta.txt'
    $guardada = if (Test-Path $archivoAjuste) { "$(Get-Content $archivoAjuste -Raw -Encoding UTF8)".Trim() }
    if ($guardada -and (Test-Path $guardada)) {
      Write-Host ''
      Write-Host "Los radianes se toman de: $guardada  [$((Get-ZipsRadian $guardada).Count) ZIP de facturas]" -ForegroundColor Cyan
      if ("$(Read-Host 'Pulsa Enter para continuar, o escribe C y Enter para cambiar de carpeta')".Trim() -match '^[cC]') {
        $entrada = Select-Carpeta $XmlGenerados $guardada
      } else { $entrada = $guardada }
    } else {
      if ($guardada) { Write-Host "La carpeta guardada ya no existe: $guardada" -ForegroundColor Yellow }
      $entrada = Select-Carpeta $XmlGenerados ''
    }
    if ($entrada -ne $guardada) {
      New-Item -ItemType Directory $Ajustes -Force | Out-Null
      Set-Content $archivoAjuste $entrada -Encoding UTF8
      Write-Host "Guardado en este equipo: $entrada" -ForegroundColor Green
    }
  }
  if (-not $entrada -or -not (Test-Path $entrada)) { throw "No encuentro la carpeta de los ZIP ($entrada)." }
  $entrada = (Get-Item $entrada).FullName
  $hechos = Join-Path $entrada 'RADIAN HECHOS'
  $viejas = 0
  if ($Archivos) {
    $elegidas = @($Archivos | ForEach-Object { Get-Factura $_ } | Where-Object { $_ })
  } else {
    $elegidas = @()
    $ignorados = 0
    $zips = @(Get-ChildItem $entrada -Filter *.zip -File | Sort-Object LastWriteTime)
    if ($SoloEstos) {
      $aprobados = @(Get-Content $SoloEstos -Encoding UTF8)
      $zips = @($zips | Where-Object { $aprobados -contains $_.Name })
    }
    foreach ($zip in $zips) {
      # Solo las descargas de la DIAN (nombre = CUFE). Cualquier otra cosa de la carpeta no se toca.
      $factura = $null
      if ($zip.BaseName -match '^[0-9a-fA-F]{96}$') { $factura = try { Get-Factura $zip.FullName } catch { $null } }
      if ($factura -and (-not $factura.Cufe -or $factura.Cufe -eq $zip.BaseName)) {
        $elegidas += $factura
        if ($zip.LastWriteTime.Date -lt (Get-Date).Date) { $viejas++ }
      } else { $ignorados++ }
    }
    if ($ignorados) { Anotar "ignoro $ignorados ZIP que no son facturas descargadas de la DIAN" }
    if (-not $elegidas) { throw "No hay facturas por subir en $entrada." }
  }
  Write-Host ''
  $elegidas | ForEach-Object { Write-Host ("  {0,-14} {1,12}  {2}" -f $_.Factura, $_.Total, $_.Proveedor) }
  Write-Host ''
  if (-not $Simulacro -and -not $Confirmado) {
    Write-Host "Se enviarán a la DIAN los eventos 030, 032 y 033 de $(if ($elegidas.Count -eq 1) { 'esta factura' } else { "estas $($elegidas.Count) facturas" })." -ForegroundColor Yellow
    if ($viejas) { Write-Host "OJO: $viejas de ellas están en la carpeta desde antes de hoy. Revisa la lista." -ForegroundColor Magenta }
    Write-Host 'Eso declara que la mercancía se recibió y que las facturas se aceptan. NO se puede deshacer.' -ForegroundColor Yellow
    # Un Enter vacío no cancela: se vuelve a preguntar.
    foreach ($intento in 1..3) {
      $palabra = "$(Read-Host 'Escribe la palabra ENVIAR y pulsa Enter (otra cosa cancela)')".Trim()
      if ($palabra) { break }
    }
    if ($palabra -ne 'ENVIAR') { throw 'Cancelado: no se envió nada.' }
  }
  Write-Host 'No uses EmpreSis mientras trabaja. Para parar antes del siguiente envío, deja pulsada la tecla Esc.' -ForegroundColor Cyan
  Write-Host 'Aparto esta ventana para que no tape EmpreSis; volverá sola al terminar.' -ForegroundColor Cyan
  Start-Sleep -Seconds 2
  if (-not $SinConsola) {
    $script:consola = [Win]::GetConsoleWindow()
    [void][Win]::ShowWindow($script:consola, 6)
  }
  [void][Win]::SetForegroundWindow($script:principal)
  Start-Sleep -Milliseconds 500

  $script:intento = 0
  $img = Get-FotoCruda $script:principal
  if ($img) { $img.Save((Join-Path $salida 'inicio.png')); $img.Dispose() }
  $porArchivo = [ordered]@{}   # una línea de informe por factura, aunque se reintente
  $cortado = $null
  $fallidasSeguidas = 0
  $cola = New-Object System.Collections.ArrayList
  foreach ($f in $elegidas) { [void]$cola.Add($f) }
  $reintentadas = @{}
  $pausas = @{}      # interrupciones por factura
  $previos = @{}     # eventos ya enviados antes de la interrupción
  $limpiar = $false
  for ($n = 1; $n -le $cola.Count; $n++) {
    $f = $cola[$n - 1]
    $reintento = $n -gt $elegidas.Count
    if ($cortado) {
      if (-not $porArchivo.Contains($f.Archivo)) { $porArchivo[$f.Archivo] = [pscustomobject]@{ Factura = $f.Factura; Proveedor = $f.Proveedor; Resultado = 'SIN PROCESAR' } }
      continue
    }
    Write-Host ''
    Anotar "[$n/$($cola.Count)] $($f.Factura) - $($f.Proveedor)$(if ($reintento) { ' (segundo intento)' })" 'White'
    if ($reintento) { Start-Sleep -Seconds 15 }   # darle un respiro a la DIAN
    $enviados = @($previos[$f.Archivo] | Where-Object { $_ })
    $script:interrumpido = $false
    $script:archivoInvalido = $null
    $script:falloDIAN = $null
    $yaCargada = $false
    $saltar = $false
    $resultado = ''
    if (-not $f.PSObject.Properties['Origen']) { $f | Add-Member -NotePropertyName Origen -NotePropertyValue $f.Ruta }
    $origen = $f.Origen
    $estado = ''
    try {
      if ($limpiar) { $limpiar = $false; Reset-Pantalla }
      if ($XmlGenerados -and (Split-Path $origen) -ne $XmlGenerados) {
        $copia = Join-Path $XmlGenerados $f.Archivo
        if (-not (Test-Path $copia)) { Copy-Item $origen $copia }
        $f.Ruta = $copia
      }
      $yaCargada = Open-Archivo $f
      if ($yaCargada) {
        Anotar 'ya estaba cargada en EmpreSis: la busco en la lista y reviso sus eventos'
        if (-not (Select-Fila $f)) { Anotar 'no la encuentro en la lista; compruebo la fila marcada' }
      }
      # En algunos equipos el botón DIAN se ve como una raya hasta marcar una fila de la lista.
      if (-not (Find-Boton $script:formulario 'dian')) {
        Anotar-Detalle 'no se ve el botón DIAN: marco la fila de la factura'
        [void](Select-Fila $f)
        if (-not (Find-Boton $script:formulario 'dian')) { $saltar = $true; throw 'no aparece el botón DIAN; haz clic en la fila de la factura y repite' }
      }
      while (-not $estado) {
        $c = Open-Cuadro
        # Si aún muestra el evento recién enviado, puede que la pantalla vaya atrasada: mirar otra vez.
        for ($i = 0; $i -lt 3 -and $enviados -and $c.Codigo -eq $enviados[-1]; $i++) {
          Close-Cuadro $c.Ventana
          Start-Sleep -Seconds 3
          $tarde = Get-VentanaRara
          if ($tarde) { [void](Close-AvisoFallo $tarde) }
          $c = Open-Cuadro
        }
        if (-not (Test-MismoDocumento $c.Documento $f.Factura)) {
          $c.Foto.Save((Join-Path $salida "$($f.Factura)-otra-factura.png"))
          Close-Cuadro $c.Ventana
          # Si aún no se ha enviado nada de esta, se deja y se sigue con las demás.
          $saltar = $enviados.Count -eq 0
          if (-not $c.Documento) { throw 'no pude leer el número de factura en el cuadro; no se aceptó nada' }
          throw "el cuadro mostraba la factura '$($c.Documento)'; no se aceptó nada (haz clic en su fila y repite)"
        }
        if ($c.Vacio) { Close-Cuadro $c.Ventana; $estado = 'completa'; break }
        $siguiente = @{ '030' = '032'; '032' = '033'; '033' = '' }
        $valido = $c.Codigo -and ($enviados.Count -eq 0 -or $c.Codigo -eq $siguiente[$enviados[-1]])
        if (-not $valido) {
          $c.Foto.Save((Join-Path $salida "$($f.Factura)-no-esperado.png"))
          Close-Cuadro $c.Ventana
          $saltar = $enviados.Count -eq 0
          if ($enviados -and $c.Codigo -eq $enviados[-1]) {
            $enviados = @($enviados | Select-Object -SkipLast 1)
            Anotar "fallo de la DIAN en el $($c.Codigo): quedó sin registrar" 'Yellow'
            $estado = 'rechazada'
            $antes = if ($enviados) { " (antes se enviaron $($enviados -join ', '))" } else { '' }
            $resultado = "FALLÓ EL ENVÍO del $($c.Codigo): la DIAN no lo registró$antes. Repite más tarde"
            break
          }
          throw "no entiendo el evento que muestra ($($c.Leido))"
        }
        $c.Foto.Save((Join-Path $salida "$($f.Factura)-$($c.Codigo).png"))
        if (Test-Parar) { Close-Cuadro $c.Ventana; throw 'detenido a petición' }
        if ($Simulacro) {
          Anotar "habría aceptado el $($c.Codigo) (simulacro: cancelo)"
          Close-Cuadro $c.Ventana
          $estado = 'simulacro'
          $resultado = "PENDIENTE: le falta desde el $($c.Codigo) (simulacro, no se envió)"
          break
        }
        # Aceptar: un clic; solo se repite si el cuadro sigue abierto (es decir, si no se envió).
        if (-not (Invoke-Boton $c.Ventana 'aceptar' { -not (Get-Cuadro) } 8000)) { throw "el botón Aceptar no respondió en el $($c.Codigo)" }
        $enviados += $c.Codigo
        Anotar "aceptado $($c.Codigo), transmitiendo..."
        $rechazo = Wait-Transmision
        if ($rechazo) {
          # No se reintenta en esta tanda: la factura se queda en la carpeta para repetirla después.
          $enviados = @($enviados | Select-Object -SkipLast 1)
          Anotar "fallo de la DIAN en el $($c.Codigo): $rechazo" 'Yellow'
          $estado = 'rechazada'
          $antes = if ($enviados) { " (antes se enviaron $($enviados -join ', '))" } else { '' }
          $resultado = "FALLÓ EL ENVÍO del $($c.Codigo): $rechazo$antes. Repite más tarde"
          break
        }
        if ($enviados[-1] -eq '033') {
          $v = Open-Cuadro
          $ok = $v.Vacio
          Close-Cuadro $v.Ventana
          if (-not $ok) { throw "después del 033 el cuadro no quedó vacío ($($v.Leido))" }
          $estado = 'completa'
        }
      }
      if ($estado -eq 'completa') {
        # Segunda comprobación: el número que muestra la lista en "Even. Envi."
        $fila = Get-Fila $f
        $enLista = if (-not $fila -or -not $fila.Eventos) { '' } elseif ($fila.Eventos -eq '3') { '; la lista muestra 3' } else { "; OJO: la lista muestra $($fila.Eventos), revísala" }
        $resultado = if ($enviados.Count -eq 0) { "YA ESTABA SUBIDA: no le falta ningún evento$enLista" }
        elseif ($enviados.Count -lt 3) { "ESTABA INCOMPLETA: se enviaron $($enviados -join ', ')$enLista" }
        else { "ENVIADA: 030, 032, 033$enLista" }
        if ($reintento) { $resultado = "ENVIADA al segundo intento$enLista" }
        if ($fila -and $fila.Eventos -and $fila.Eventos -ne '3') { $estado = 'revisar' }
      }
      Add-Historial $f ($enviados -join ' ') $estado
      # Solo se archiva lo que quedó completo y venía suelto en la carpeta de entrada.
      if ($estado -eq 'completa' -and -not $Simulacro -and (Split-Path $origen) -eq $entrada) {
        $dia = Join-Path $hechos (Get-Date -Format 'yyyy-MM-dd')
        New-Item -ItemType Directory $dia -Force | Out-Null
        Move-Item $origen (Join-Path $dia $f.Archivo) -Force
      }
      Anotar "$($f.Factura): $resultado" $(if ($estado -in 'revisar', 'rechazada') { 'Yellow' } else { 'Green' })
    } catch {
      $motivo = $_.Exception.Message
      # Sea cual sea el fallo, el cuadro del evento no se deja abierto (se cancela: no se envía nada).
      try { $abierto = Get-Cuadro; if ($abierto) { Close-Cuadro $abierto } } catch { }
      if ($script:interrumpido -and [int]$pausas[$f.Archivo] -lt 5) {
        $pausas[$f.Archivo] = [int]$pausas[$f.Archivo] + 1
        $previos[$f.Archivo] = $enviados
        Anotar "$($f.Factura): se movió el ratón o algo tapó EmpreSis (no hice ese clic). Sigo cuando el ratón quede quieto." 'Yellow'
        $espera = Wait-RatonQuieto
        if ($espera -eq 'quieto') {
          Anotar "$($f.Factura): la reviso de nuevo y continúo"
          $limpiar = $true
          $n--      # la misma factura otra vez
          continue
        }
        if ($espera -eq 'parar') { try { Reset-Pantalla } catch { } }   # no dejar el cuadro abierto
        $motivo = if ($espera -eq 'parar') { 'detenido a petición' } else { 'el ratón no dejó de moverse en 5 minutos' }
      }
      if ($script:archivoInvalido) {
        # EmpreSis no acepta este archivo: ya se cerró su aviso. No se reintenta ni se detiene nada: el archivo
        # pasa a una subcarpeta para que no vuelva a aparecer en la lista, y se sigue con las demás.
        $dicho = $script:archivoInvalido; $script:archivoInvalido = $null
        $apartada = $false
        if (-not $Simulacro -and (Split-Path $origen) -eq $entrada) {
          try {
            $apartados = Join-Path $entrada 'RADIAN NO VALIDOS'
            New-Item -ItemType Directory $apartados -Force | Out-Null
            Move-Item $origen (Join-Path $apartados $f.Archivo) -Force
            $apartada = $true
          } catch { Anotar-Detalle "no pude mover $($f.Archivo) a RADIAN NO VALIDOS: $($_.Exception.Message)" }
        }
        Add-Historial $f '' 'no válida'
        $resultado = "NO VÁLIDA: EmpreSis no la acepta («$dicho»)$(if ($apartada) { '. Pasó a la carpeta RADIAN NO VALIDOS' })"
        Anotar "$($f.Factura): $resultado" 'Yellow'
      } elseif ($script:falloDIAN) {
        # La DIAN no registró el último evento aceptado (el aviso llegó tarde). No se detiene todo: se anota como
        # fallo de esa factura y se reintenta al final, igual que cuando el aviso llega a tiempo.
        $dicho = $script:falloDIAN; $script:falloDIAN = $null
        $ultimo = if ($enviados) { $enviados[-1] } else { '' }
        if ($enviados) { $enviados = @($enviados | Select-Object -SkipLast 1) }
        $estado = 'rechazada'
        $antes = if ($enviados) { " (antes se enviaron $($enviados -join ', '))" } else { '' }
        $resultado = "FALLÓ EL ENVÍO$(if ($ultimo) { " del $ultimo" }): $dicho$antes. Repite más tarde"
        Add-Historial $f ($enviados -join ' ') $estado
        Anotar "$($f.Factura): fallo de la DIAN$(if ($ultimo) { " en el $ultimo" }): $dicho" 'Yellow'
      } else {
        Add-Historial $f ($enviados -join ' ') "detenida: $motivo"
        $yaEnviados = if ($enviados) { " (se enviaron $($enviados -join ', '))" } else { '' }
        if ($saltar) {
          $resultado = "NO REVISADA: $motivo"
          Anotar "$($f.Factura): $resultado" 'Yellow'
        } else {
          $resultado = "AQUÍ SE DETUVO: $motivo$yaEnviados"
          $cortado = $motivo
        }
      }
    }
    $porArchivo[$f.Archivo] = [pscustomobject]@{ Factura = $f.Factura; Proveedor = $f.Proveedor; Resultado = $resultado }
    # Las que fallan se reintentan una vez, al final: casi siempre pasan a la segunda.
    if ($estado -eq 'rechazada' -and -not $reintentadas[$f.Archivo]) {
      $reintentadas[$f.Archivo] = $true
      [void]$cola.Add($f)
      Anotar "$($f.Factura): la reintento al final"
    }
    # Si falla una tras otra, es la DIAN o el certificado: no tiene sentido seguir.
    $fallidasSeguidas = if ($estado -eq 'rechazada') { $fallidasSeguidas + 1 } else { 0 }
    if ($fallidasSeguidas -ge 3 -and -not $cortado) { $cortado = 'Fallaron 3 facturas seguidas: puede ser la DIAN o el certificado. Prueba más tarde' }
  }

  # Informe de la tanda
  Write-Host ''
  Anotar '---------- Informe ----------' 'White'
  $informe = @($porArchivo.Values)
  foreach ($i in $informe) {
    $color = if ($i.Resultado -match '^(ENVIADA|YA ESTABA|ESTABA INCOMPLETA)' -and $i.Resultado -notmatch 'OJO') { 'Green' } elseif ($i.Resultado -match '^AQU') { 'Red' } else { 'Yellow' }
    Anotar ("{0,-14} {1,-28} {2}" -f $i.Factura, "$($i.Proveedor)".Substring(0, [Math]::Min(28, "$($i.Proveedor)".Length)), $i.Resultado) $color
  }
  $informe | Export-Csv (Join-Path $salida "informe-$(Get-Date -Format 'yyyyMMdd-HHmm').csv") -NoTypeInformation -Encoding UTF8 -Delimiter ';'
  if ($cortado) { throw "$($cortado.TrimEnd('.')). Las que dicen SIN PROCESAR no se tocaron." }
  Write-Host ''
  Anotar "Terminado: $($elegidas.Count) facturas." 'Green'
  [Console]::Beep(700, 250); [Console]::Beep(1000, 300)
} catch {
  if ($script:principal) {
    $f = Get-FotoCruda $script:principal
    if ($f) { $f.Save((Join-Path $salida "fallo-$(Get-Date -Format 'HHmmss').png")); $f.Dispose() }
  }
  Write-Host ''
  Anotar "PARADO: $($_.Exception.Message) (línea $($_.InvocationInfo.ScriptLineNumber))" 'Red'
  if (-not $SinConsola) { Start-Campanita }   # con la aplicación, la alarma la da ella
  Write-Host "Detalle y capturas en: $salida"
  $fallo = $true
}
if ($script:consola) { [void][Win]::ShowWindow($script:consola, 9); [void][Win]::SetForegroundWindow($script:consola) }
& $pausa
if ($fallo) { exit 1 }
