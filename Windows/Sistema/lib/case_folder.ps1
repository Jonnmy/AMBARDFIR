# case_folder.ps1 - AMBARDFIR v3.1
# Dice con que numero de carpeta le toca trabajar a un caso y a una evidencia.
#
# El nombre de carpeta se recorta a 24 caracteres y cambia los signos no validos, asi que dos
# casos distintos ("Homicidio Santo Domingo 2026-001" y "...-002") daban la misma carpeta y
# compartian ficha y diario. La ficha Caso.txt guarda los nombres completos: si la carpeta ya es
# de otro caso, o la subcarpeta de otra evidencia, se usa la siguiente libre (_2, _3...).
#
# Entrada por variables de ENTORNO: AMB_CR_ROOT (Evidencias), AMB_CR_CSEG y AMB_CR_ESEG (nombres
# de carpeta) y AMB_CR_CASE y AMB_CR_EVID (nombres completos). Salida: una linea "caso evidencia"
# con los dos numeros; 1 = sin sufijo. Solo lee. Compatible con PowerShell 2.0.
$ErrorActionPreference = 'Stop'

function Leer([string]$ruta) {
    $b = [IO.File]::ReadAllBytes($ruta)
    try { return (New-Object Text.UTF8Encoding($false, $true)).GetString($b) -split "`r?`n" }
    catch { return [Text.Encoding]::GetEncoding([Globalization.CultureInfo]::CurrentCulture.TextInfo.OEMCodePage).GetString($b) -split "`r?`n" }
}
function Nombre([string]$base, [int]$n) { if ($n -eq 1) { return $base } else { return "${base}_$n" } }

$raiz = $env:AMB_CR_ROOT
$caso = ([string]$env:AMB_CR_CASE).Trim()
$evid = ([string]$env:AMB_CR_EVID).Trim()

for ($c = 1; $c -lt 1000; $c++) {
    $ficha = [IO.Path]::Combine([IO.Path]::Combine($raiz, (Nombre $env:AMB_CR_CSEG $c)), 'Caso.txt')
    if (-not [IO.File]::Exists($ficha)) { [Console]::Out.WriteLine("$c 1"); exit 0 }
    $lineas = @(Leer $ficha)
    $dueno = $null
    foreach ($l in $lineas) { if ($l -match '^Caso\s*: ?(.*)$') { $dueno = $Matches[1].Trim(); break } }
    if ($dueno -eq $null -or $dueno -ieq $caso) { break }
}
# Las sesiones guardan "evidencia=... examinador=... ruta=...". Solo cuenta el ultimo tramo de la
# ruta: la carpeta del caso puede haberse movido de unidad.
$usos = @{}
foreach ($l in $lineas) {
    $m = [regex]::Match($l, 'evidencia=(.*?) examinador=.* ruta=(.*?)\s*$')
    if (-not $m.Success) { continue }
    $hoja = ($m.Groups[2].Value -split '\\')[-1].ToLowerInvariant()
    if (-not $usos.ContainsKey($hoja)) { $usos[$hoja] = @() }
    $usos[$hoja] += $m.Groups[1].Value.Trim()
}
for ($e = 1; $e -lt 1000; $e++) {
    $hoja = (Nombre $env:AMB_CR_ESEG $e).ToLowerInvariant()
    if (-not $usos.ContainsKey($hoja)) { break }
    if ($usos[$hoja][0] -ieq $evid) { break }
}
[Console]::Out.WriteLine("$c $e")
exit 0
