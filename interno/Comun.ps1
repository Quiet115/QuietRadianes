# Funciones que usan tanto la ventana (App.ps1) como el motor (Enviar.ps1).
# ---------- Datos de cada factura (salen del XML que viene dentro del ZIP) ----------
function Get-Factura([string]$ruta) {
  $zip = [System.IO.Compression.ZipFile]::OpenRead($ruta)
  try {
    $entrada = $zip.Entries | Where-Object { $_.Name -like '*.xml' } | Select-Object -First 1
    if (-not $entrada) { return $null }
    $lector = New-Object IO.StreamReader($entrada.Open(), [Text.Encoding]::UTF8)
    $xml = [xml]$lector.ReadToEnd()
    $lector.Dispose()
  } finally { $zip.Dispose() }
  $doc = $xml.DocumentElement
  if ($doc.LocalName -eq 'AttachedDocument') {
    $dentro = $doc.SelectNodes("//*[local-name()='Description']") | Where-Object { $_.InnerText -match '<(\w+:)?Invoice' } | Select-Object -First 1
    if (-not $dentro) { return $null }
    $doc = ([xml]$dentro.InnerText.Trim()).DocumentElement
  }
  if ($doc.LocalName -ne 'Invoice') { return $null }
  $dato = { param($camino) $n = $doc.SelectSingleNode($camino); if ($n) { $n.InnerText.Trim() } else { '' } }
  [pscustomobject]@{
    Factura   = & $dato "*[local-name()='ID']"
    Proveedor = & $dato "*[local-name()='AccountingSupplierParty']//*[local-name()='RegistrationName']"
    Fecha     = & $dato "*[local-name()='IssueDate']"
    Total     = & $dato "*[local-name()='LegalMonetaryTotal']/*[local-name()='PayableAmount']"
    Archivo   = Split-Path $ruta -Leaf
    Ruta      = $ruta
    Cufe      = & $dato "*[local-name()='UUID']"
  }
}
function Get-ZipsRadian([string]$dir) {
  @(Get-ChildItem $dir -Filter *.zip -File -ErrorAction SilentlyContinue | Where-Object { $_.BaseName -match '^[0-9a-fA-F]{96}$' })
}
# Carpetas donde probablemente están los radianes: la de EmpreSis, la actual, y las del
# escritorio o Descargas que ya tengan facturas.
function Get-CarpetasProbables([string]$deEmpreSis, [string]$actual) {
  $lista = New-Object System.Collections.ArrayList
  foreach ($d in $deEmpreSis, $actual) {
    if ($d -and (Test-Path $d) -and $lista -notcontains (Get-Item $d).FullName) { [void]$lista.Add((Get-Item $d).FullName) }
  }
  foreach ($raiz in [Environment]::GetFolderPath('Desktop'), (Join-Path $env:USERPROFILE 'Downloads')) {
    if (-not $raiz -or -not (Test-Path $raiz)) { continue }
    foreach ($d in @($raiz) + @(Get-ChildItem $raiz -Directory -ErrorAction SilentlyContinue | ForEach-Object FullName)) {
      if ($lista -notcontains $d -and (Get-ZipsRadian $d).Count) { [void]$lista.Add($d) }
    }
  }
  $lista
}
