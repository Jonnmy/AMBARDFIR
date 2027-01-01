# AMBARDFIR v3.1 - Compara Windows\Sistema\herramientas con MANIFIESTO_HERRAMIENTAS_SHA256.txt.
# Solo LEE. Informa archivos que faltan, que sobran o cuyo SHA-256 no coincide.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File Verificar-Herramientas.ps1
# Salida: 0 todo coincide, 1 hay incidencias, 2 no hay manifiesto con el que comparar.
param(
    [string]$Base = (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) '..\Windows'),
    [string]$Manifest = (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'MANIFIESTO_HERRAMIENTAS_SHA256.txt')
)
if (-not (Test-Path -LiteralPath $Manifest -PathType Leaf)) { Write-Output "[ERROR] No se encuentra el manifiesto: $Manifest"; exit 2 }
$Base = (Resolve-Path $Base).Path
$sha = [System.Security.Cryptography.SHA256]::Create()
$expected = @{}
foreach ($l in [System.IO.File]::ReadAllLines((Resolve-Path $Manifest).Path)) {
    if ($l -match '^([0-9A-Fa-f]{64})  (.+)$') { $expected[$Matches[2]] = $Matches[1].ToUpperInvariant() }
}
if ($expected.Count -eq 0) { Write-Output "[ERROR] El manifiesto no tiene ningun hash: $Manifest"; exit 2 }
$bad = 0; $ok = 0; $seen = @{}
foreach ($rel in $expected.Keys) {
    $p = '\\?\' + (Join-Path $Base $rel)
    $seen[$rel.ToLowerInvariant()] = $true
    if (-not [System.IO.File]::Exists($p)) { Write-Output "[FALTA]    $rel"; $bad++; continue }
    $s = [System.IO.File]::OpenRead($p)
    try { $h = [BitConverter]::ToString($sha.ComputeHash($s)).Replace('-', '') } finally { $s.Close() }
    if ($h -ne $expected[$rel]) { Write-Output "[DISTINTO] $rel"; $bad++ } else { $ok++ }
}
$root = '\\?\' + (Join-Path $Base 'Sistema\herramientas')
if ([System.IO.Directory]::Exists($root)) {
    foreach ($f in [System.IO.Directory]::GetFiles($root, '*', [System.IO.SearchOption]::AllDirectories)) {
        $rel = 'Sistema\herramientas\' + $f.Substring($root.Length + 1)
        if ($rel -match '\\Utilidades\\[^\\]+\.ps1$') { continue }   # scripts propios: van en el repositorio
        if (-not $seen.ContainsKey($rel.ToLowerInvariant())) { Write-Output "[SOBRA]    $rel" }
    }
}
Write-Output ("Coinciden: {0}   Incidencias: {1}" -f $ok, $bad)
if ($bad -eq 0) { exit 0 } else { exit 1 }
