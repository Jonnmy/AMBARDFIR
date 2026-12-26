# AMBARDFIR v3.1 - Pruebas estaticas (no ejecutan ninguna adquisicion).
#   P-01  Analisis sintactico de todos los .ps1/.psm1 propios con el parser de PowerShell.
#   P-02  Cruce de etiquetas: todo destino de goto/call existe; no hay etiquetas duplicadas.
#   P-03  Finales de linea: AMBARDFIR.bat sin LF sueltos (cmd.exe exige CRLF coherente).
#   P-04  Ningun literal '...' de PowerShell recibe sin escapar una variable (barrido generico)
#         con lista blanca de valores validados (regresion de S-01/S-02/R-02).
#   P-05  Los scripts que declaran PowerShell 2.0 no usan construcciones de PS 3.0+ (analisis
#         estatico: PS 2.0 no esta disponible en el equipo de pruebas).
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File Test-Estatico.ps1 [-Root <carpeta Windows>]
param([string]$Root = (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) '..\Windows'))
$Root = (Resolve-Path $Root).Path
$fail = 0
function Report($id, $ok, $msg) {
    $s = 'FALLIDO'; if ($ok) { $s = 'APROBADO' } else { $script:fail++ }
    Write-Output ("[{0}] {1}: {2}" -f $s, $id, $msg)
}

# P-01
$ps = @(Get-ChildItem -Path (Join-Path $Root 'Sistema\lib'), (Join-Path $Root 'Sistema\herramientas\Utilidades') -Include *.ps1, *.psm1 -Recurse)
$bad = @()
foreach ($f in $ps) {
    $errs = $null; $tok = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$tok, [ref]$errs)
    if ($errs.Count -gt 0) { $bad += ("{0}: {1}" -f $f.Name, $errs[0].Message) }
}
Report 'P-01' ($bad.Count -eq 0) ("{0} scripts analizados, {1} con errores {2}" -f $ps.Count, $bad.Count, ($bad -join '; '))

# P-02
$bat = Join-Path $Root 'AMBARDFIR.bat'
$lines = [System.IO.File]::ReadAllLines($bat)
$defs = @{}
$dups = @()
foreach ($l in $lines) {
    if ($l -match '^\s*:([A-Za-z_][\w\.\-]*)\s*$') {
        $k = $Matches[1].ToLowerInvariant()
        if ($defs.ContainsKey($k)) { $dups += $k } else { $defs[$k] = $true }
    }
}
$missing = @{}
foreach ($l in $lines) {
    $t = $l.Trim()
    if ($t -match '^(::|rem\s)') { continue }
    if ($t -match '^echo\b') { continue }
    foreach ($m in [regex]::Matches($l, '(?i)\b(?:goto|call)\s+:?([A-Za-z_][\w\.\-]*)')) {
        $kw = $m.Value.ToLowerInvariant()
        $name = $m.Groups[1].Value.ToLowerInvariant()
        if ($name -eq 'eof') { continue }
        if ($kw.StartsWith('call') -and -not $m.Value.Contains(':')) { continue }  # call a programa, no a etiqueta
        if (-not $defs.ContainsKey($name)) { $missing[$name] = $true }
    }
}
Report 'P-02' (($dups.Count -eq 0) -and ($missing.Count -eq 0)) ("{0} etiquetas; duplicadas: [{1}]; destinos inexistentes: [{2}]" -f $defs.Count, ($dups -join ','), ($missing.Keys -join ','))

# P-03
$raw = [System.IO.File]::ReadAllText($bat)
$lf = ([regex]::Matches($raw, "(?<!`r)`n")).Count
Report 'P-03' ($lf -eq 0) ("LF sueltos en AMBARDFIR.bat: $lf")

# P-04 (barrido GENERICO, no lista fija): toda variable de cmd insertada en un literal
# '...' de PowerShell (lineas con powershell o que generan .ps1 con echo) debe estar
# escapada (nombres *_ps/*_PS o con _q_) o pertenecer a la lista blanca de valores
# VALIDADOS antes de llegar ahi (numeros de disco, letras de unidad, marcas de tiempo).
$allow = @('_adq_dl', 'DRV_LETTER', 'DEST_DRIVE', 'real_idx', 'wb_num', '_vmwm_cutoff')
$hits = @()
for ($i = 0; $i -lt $lines.Count; $i++) {
    $x = $lines[$i]
    if ($x -match '^\s*(::|rem\s)') { continue }
    if ($x -notmatch '(?i)powershell|echo \$|echo .*\$\w+ ?=') { continue }
    foreach ($m in [regex]::Matches($x, "'(?:[^'!`"]*)!([A-Za-z_]\w*)!")) {
        $n = $m.Groups[1].Value
        if ($n -match '(?i)_ps$' -or $n -match '_q_' -or $allow -contains $n) { continue }
        $hits += ("linea {0}: !{1}!" -f ($i + 1), $n)
    }
}
Report 'P-04' ($hits.Count -eq 0) ("interpolaciones sin escapar: {0} {1}" -f $hits.Count, ($hits -join '; '))
# P-05 compatibilidad declarada con PowerShell 2.0 (analisis estatico, no ejecucion)
$ps2 = @('Sistema\lib\journal_seal.ps1', 'Sistema\lib\forensic_wrapper.ps1', 'Sistema\lib\launch_noctrlc.ps1', 'Sistema\lib\source_hash.ps1', 'Sistema\lib\case_folder.ps1', 'Sistema\lib\dest_volume.ps1')
$ps3 = [ordered]@{ 'Get-Content -Raw' = 'Get-Content[^|\r\n]*-Raw'; 'Get-CimInstance' = 'Get-CimInstance'; '[pscustomobject]' = '\[pscustomobject\]'; '[ordered]' = '\[ordered\]'; 'GCI -File/-Directory/-Depth' = '(Get-ChildItem|\bgci\b)[^|\r\n]*\s-(File|Directory|Depth)\b'; '.ForEach/.Where' = '\.(ForEach|Where)\('; '-in/-notin' = '\s-(notin|in)\s'; '$PSItem' = '\$PSItem'; 'ConvertTo/From-Json' = '(?<!function )\bConvert(To|From)-Json\b(?!String)'; 'Get-FileHash' = '(?<!sin )Get-FileHash'; '::new(' = '::new\('; 'Out-File/Set-Content -NoNewline' = '(Out-File|Set-Content|Add-Content)[^|\r\n]*-NoNewline'; '$PSScriptRoot' = '\$PSScriptRoot'; 'C# var' = '\bvar\s+\w+\s*=' }
$hits5 = @()
foreach ($rel in $ps2) {
    $fl = [System.IO.File]::ReadAllLines((Join-Path $Root $rel))
    $inBlk = $false
    for ($i = 0; $i -lt $fl.Count; $i++) {
        if ($fl[$i] -match '<#') { $inBlk = $true }
        if ($inBlk) { if ($fl[$i] -match '#>') { $inBlk = $false }; continue }
        if ($fl[$i] -match '^\s*#') { continue }
        foreach ($k in $ps3.Keys) { if ($fl[$i] -match $ps3[$k]) { $hits5 += ("{0}:{1} {2}" -f (Split-Path $rel -Leaf), ($i + 1), $k) } }
    }
}
Report 'P-05' ($hits5.Count -eq 0) ("construcciones de PS 3.0+ en scripts declarados PS 2.0: {0} {1}" -f $hits5.Count, ($hits5 -join '; '))
if ($fail -eq 0) { Write-Output 'RESUMEN: todas las pruebas estaticas APROBADAS'; exit 0 }
Write-Output "RESUMEN: $fail prueba(s) FALLIDA(S)"; exit 1
