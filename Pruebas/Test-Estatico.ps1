# AMBARDFIR v3.1 - Pruebas estaticas (no ejecutan ninguna adquisicion).
#   P-01  Analisis sintactico de todos los .ps1/.psm1 propios con el parser de PowerShell.
#   P-02  Cruce de etiquetas: todo destino de goto/call existe; no hay etiquetas duplicadas.
#   P-03  Finales de linea: AMBARDFIR.bat sin LF sueltos (cmd.exe exige CRLF coherente).
#   P-04  Ningun literal '...' de PowerShell recibe sin escapar una variable (barrido generico)
#         con lista blanca de valores validados (regresion de S-01/S-02/R-02).
#   P-05  Los scripts que declaran PowerShell 2.0 no usan construcciones de PS 3.0+ (analisis
#         estatico: PS 2.0 no esta disponible en el equipo de pruebas).
#   P-06  Parentesis sin escapar que cierran un bloque de cmd en mitad de un texto.
#   P-07  "if A if B ( ) else ( )": cmd no ejecuta el else si falla A y el aviso se pierde.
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
# P-06 Parentesis sin escapar: dentro de un bloque ( ... ) de cmd, un ")" en el texto de un echo cierra el
# bloque. Si detras queda texto, cmd se detiene con "No se esperaba ..." y AMBARDFIR se cierra, aunque la
# condicion de esa linea no se cumpla. Se recorre el .bat siguiendo comillas, escapes ^ y profundidad.
Add-Type -TypeDefinition @'
using System.Collections.Generic; using System.Text.RegularExpressions;
public static class AmbBloques {
    static Regex X(string p) { return new Regex("\\G" + p, RegexOptions.IgnoreCase | RegexOptions.Compiled); }
    static Regex Si = X(@"@?if(\s+/i)?(\s+not)?(\s+/i)?\s+(errorlevel\s+\S+|exist\s+(""[^""]*""|\S+)|defined\s+\S+|(""[^""]*""|[^\s""=]+)\s*(==|\s(equ|neq|lss|leq|gtr|geq)\s)\s*(""[^""]*""|[^\s""(]+))\s*");
    static Regex Para = X(@"@?for\s.*?\sin\s*\("), Haz = new Regex(@"\)\s*do(?=[\s(])", RegexOptions.IgnoreCase), Sino = X(@"else(?=[\s(])");
    static Regex Legal = X(@"\s*($|else\b|\)|&|\||[012]?>|<)"), SinoTras = X(@"\s*else\b"), Nota = new Regex(@"^\s*(:|@?rem\b)", RegexOptions.IgnoreCase);
    public static string[] Revisar(string[] lineas) {
        List<string> mal = new List<string>(); int prof = 0; bool sigue = false;
        for (int n = 0; n < lineas.Length; n++) {
            string s = lineas[n]; if (Nota.IsMatch(s)) continue;
            bool q = false, orden = !sigue; sigue = false; int i = 0;
            while (i < s.Length) {
                char c = s[i];
                if (c == '"') { q = !q; orden = false; i++; continue; }
                if (q) { i++; continue; }
                if (c == '^') { if (i == s.Length - 1) sigue = true; i += 2; orden = false; continue; }
                if (c == ' ' || c == '\t') { i++; continue; }
                if (orden) {
                    Match m = Si.Match(s, i); if (m.Success) { i += m.Length; continue; }
                    m = Para.Match(s, i);
                    if (m.Success) { i += m.Length; Match h = Haz.Match(s, i); if (h.Success) { i = h.Index + h.Length; } else { prof++; orden = false; } continue; }
                    m = Sino.Match(s, i); if (m.Success) { i += m.Length; continue; }
                    if (c == '(') { prof++; i++; continue; }
                }
                if (c == ')' && prof > 0) {
                    prof--; i++; if (!Legal.IsMatch(s, i)) mal.Add("linea " + (n + 1) + ": " + s.Substring(i));
                    orden = SinoTras.IsMatch(s, i); continue;
                }
                orden = (c == '&' || c == '|'); i++;
            }
        }
        if (prof != 0) mal.Add("bloques sin cerrar al final: " + prof);
        return mal.ToArray();
    }
}
'@
$mal6 = @([AmbBloques]::Revisar($lines))
$ctl6 = @([AmbBloques]::Revisar(@('if "1"=="1" (', '    if "2"=="1" echo elija (2-5).!X!', ')'))).Count -gt 0
Report 'P-06' (($mal6.Count -eq 0) -and $ctl6) ("cierres de bloque en mitad de un texto: {0} {1}; control con un fallo a proposito detectado: {2}" -f $mal6.Count, ($mal6 -join '; '), $ctl6)
# P-07 El else de "if A if B (...) else (...)" pertenece solo a B. Se empareja por sangria, que es como esta escrito el .bat.
function Buscar-ElseMudo([string[]]$l) {
    for ($i = 0; $i -lt $l.Count; $i++) {
        if ($l[$i] -notmatch '^(\s*)if\s.*\sif\s.*[^\^]\($' -or $l[$i] -match '(?i)\bfor\b.*\bdo\b') { continue }
        $m = [regex]::Match($l[$i], '^\s*').Value + ')'
        for ($j = $i + 1; $j -lt $l.Count; $j++) { if ($l[$j].StartsWith($m)) { if ($l[$j] -match '^\s*\)\s*else\b') { "linea {0}: {1}" -f ($i + 1), $l[$i].Trim() }; break } }
    }
}
$mal7 = @(Buscar-ElseMudo $lines)
$ctl7 = @(Buscar-ElseMudo @('if defined A if exist "x" (', '    echo si', ') else (', '    echo no', ')')).Count -eq 1
Report 'P-07' (($mal7.Count -eq 0) -and $ctl7) ("else que no se ejecuta si falla la primera condicion: {0} {1}; control con un fallo a proposito detectado: {2}" -f $mal7.Count, ($mal7 -join '; '), $ctl7)
if ($fail -eq 0) { Write-Output 'RESUMEN: todas las pruebas estaticas APROBADAS'; exit 0 }
Write-Output "RESUMEN: $fail prueba(s) FALLIDA(S)"; exit 1
