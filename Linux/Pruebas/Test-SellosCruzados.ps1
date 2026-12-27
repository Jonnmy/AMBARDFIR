<#
.SYNOPSIS
    AMBARDFIR v3.1 - Prueba de compatibilidad de sellos Windows <-> Linux (WSL).
.DESCRIPTION
    En una carpeta temporal propia (se borra al final) encadena en el MISMO
    Forensic_Seals.jsonl sellos emitidos por Windows (journal_seal.ps1) y por Linux
    (lib/sello.sh dentro de WSL) y comprueba que cada sistema verifica los del otro,
    con remapeo de rutas, y que ambos detectan la misma manipulacion.
    X-08/X-09 prueban la mitad Linux del cerrojo entre sistemas Forensic_Seals.lock
    (solo via WSL; el archivo "de Windows" lo escribe esta prueba, no journal_seal.ps1).
    No toca discos, memoria ni evidencia real.
    Uso:  powershell -ExecutionPolicy Bypass -File Test-SellosCruzados.ps1 [-Distro Debian]
#>
param([string]$Distro = 'Debian')
$ErrorActionPreference = 'Stop'
$env:WSL_UTF8 = '1'
$here   = Split-Path -Parent $MyInvocation.MyCommand.Path
$linux  = Split-Path -Parent $here
$seal   = Join-Path (Split-Path -Parent $linux) 'Windows\Sistema\lib\journal_seal.ps1'
$psx    = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$sb     = Join-Path ([IO.Path]::GetTempPath()) ('amb_cruzado_' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $sb | Out-Null
$script:pass = 0; $script:fail = 0
function Ok($id)  { $script:pass++; Write-Output "[PASA] $id" }
function Ko($id, $d) { $script:fail++; Write-Output "[FALLA] $id"; if ($d) { Write-Output "        $d" } }
function ToWsl([string]$p) { $d = $p.Substring(0, 1).ToLowerInvariant(); return '/mnt/' + $d + ($p.Substring(2) -replace '\\', '/') }
$lx = ToWsl $linux; $sbL = ToWsl $sb
$drive = $sb.Substring(0, 3)                      # p. ej. C:\
$mapW2L = $drive + '=' + '/mnt/' + $drive.Substring(0, 1).ToLowerInvariant() + '/'
$mapL2W = '/mnt/' + $drive.Substring(0, 1).ToLowerInvariant() + '/=' + $drive

function SealWin($reason, [string[]]$files) {
    $env:AMB_SEAL_FILES = ($files -join '|'); $env:AMB_SEAL_LIST = ''
    $env:FORENSIC_CASE = 'CASO "ñ" \01'; $env:FORENSIC_EVID = 'EV-01'; $env:FORENSIC_EXAMINER = 'Examinadora Á'
    $o = & $psx -NoProfile -ExecutionPolicy Bypass -File $seal -Mode Seal -LogDir $sb -Reason $reason
    return $LASTEXITCODE
}
function SealLin($reason, [string[]]$files, [string]$envx = '') {
    $fl = ($files | ForEach-Object { "'" + ((ToWsl $_) -replace "'", "'\''") + "'" }) -join ' '
    $cmd = "export LC_ALL=C.UTF-8 FORENSIC_CASE='caso linux' FORENSIC_EVID=EV-02 FORENSIC_EXAMINER='Examinador Ñ' $envx; . '$lx/lib/comun.sh'; . '$lx/lib/sello.sh'; seal_emit '$sbL' '$reason' $fl >/dev/null 2>/dev/null"
    & wsl.exe -d $Distro -u root -e bash -c $cmd
    return $LASTEXITCODE
}
function VerWin($map) { $env:AMB_REMAP = ''; $mp = @(); if ($map) { $mp = @('-Remap', $map) }; $o = & $psx -NoProfile -ExecutionPolicy Bypass -File $seal -Mode Verify -LogDir $sb @mp; return @($LASTEXITCODE, ($o -join "`n")) }
function VerLin($map) { $o = & wsl.exe -d $Distro -u root -e bash "$lx/verificar_sellos.sh" $sbL $map; return @($LASTEXITCODE, ($o -join "`n")) }

try {
    $j = Join-Path $sb 'Forensic_Journal_Global.log'
    $c = Join-Path $sb 'Forensic_Commands.log'
    [IO.File]::WriteAllText($j, "linea 1 ñ`r`n", (New-Object Text.UTF8Encoding($false)))
    [IO.File]::WriteAllText($c, "comando`n", (New-Object Text.UTF8Encoding($false)))
    if ((SealWin 'Sello Windows 1' @($j, $c)) -ne 0) { throw 'journal_seal.ps1 Seal fallo' }
    [IO.File]::AppendAllText($j, "linea 2`n")
    if ((SealLin 'Sello Linux 2' @($j, $c)) -ne 0) { throw 'seal_emit fallo' }
    [IO.File]::AppendAllText($j, "linea 3`n")
    if ((SealWin 'Sello Windows 3' @($j, $c)) -ne 0) { throw 'journal_seal.ps1 Seal fallo' }

    $lines = [IO.File]::ReadAllLines((Join-Path $sb 'Forensic_Seals.jsonl'))
    if ($lines.Count -eq 3) { Ok 'X-01 Cadena mixta de 3 sellos (Windows, Linux, Windows)' } else { Ko 'X-01 Cadena mixta' "$($lines.Count) lineas" }
    # Los sellos de Linux llevan rutas /mnt/..., los de Windows C:\...: cada lado remapea las del otro.
    $r = VerWin $mapL2W
    if ($r[0] -eq 0) { Ok "X-02 Windows verifica la cadena mixta (Remap $mapL2W)" } else { Ko 'X-02 Windows verifica' $r[1] }
    $r = VerLin $mapW2L
    if ($r[0] -eq 0) { Ok "X-03 Linux verifica la cadena mixta (remapeo $mapW2L)" } else { Ko 'X-03 Linux verifica' $r[1] }
    $hw = ([regex]::Match((VerWin $mapL2W)[1], 'ultimo sello: ([0-9a-f]{64})')).Groups[1].Value
    $hl = ([regex]::Match((VerLin $mapW2L)[1], 'ultimo sello: ([0-9a-f]{64})')).Groups[1].Value
    if ($hw -and $hw -eq $hl) { Ok 'X-04 Ambos informan el mismo hash del ultimo sello' } else { Ko 'X-04 Hash del ultimo sello' "$hw / $hl" }
    # Manipulacion: un byte del diario. Ambos deben detectarla.
    $b = [IO.File]::ReadAllBytes($j); $b[0] = [byte][char]'X'; [IO.File]::WriteAllBytes($j, $b)
    $rw = VerWin $mapL2W; $rl = VerLin $mapW2L
    if ($rw[0] -eq 1 -and $rl[0] -eq 1 -and $rw[1] -match 'CAMBIADO' -and $rl[1] -match 'CAMBIADO') { Ok 'X-05 Ambos detectan el registro modificado' } else { Ko 'X-05 Deteccion de modificacion' "win=$($rw[0]) lin=$($rl[0])" }
    $b[0] = [byte][char]'l'; [IO.File]::WriteAllBytes($j, $b)
    # Sello Linux editado (motivo): ambos lo detectan.
    $sf = Join-Path $sb 'Forensic_Seals.jsonl'
    $orig = [IO.File]::ReadAllText($sf)
    [IO.File]::WriteAllText($sf, $orig.Replace('Sello Linux 2', 'Sello Linux 9'), (New-Object Text.UTF8Encoding($false)))
    $rw = VerWin $mapL2W; $rl = VerLin $mapW2L
    if ($rw[0] -eq 1 -and $rl[0] -eq 1 -and $rw[1] -match 'sello modificado' -and $rl[1] -match 'sello modificado') { Ok 'X-06 Ambos detectan el sello de Linux editado' } else { Ko 'X-06 Sello editado' "win=$($rw[0]) lin=$($rl[0])" }
    [IO.File]::WriteAllText($sf, $orig, (New-Object Text.UTF8Encoding($false)))
    $rw = VerWin $mapL2W
    if ($rw[0] -eq 0) { Ok 'X-07 Restaurado el original, vuelve a verificar' } else { Ko 'X-07 Restauracion' $rw[1] }
    # Sin remapeo: cada sistema encuentra la carpeta por si mismo, tambien en una copia alterada.
    $sb0 = $sb; $sbL0 = $sbL
    $r1 = VerWin ''; $r2 = VerLin ''
    $cp = $sb + '_cop'; Copy-Item -LiteralPath $sb -Destination $cp -Recurse; $bc = [IO.File]::ReadAllBytes("$cp\Forensic_Commands.log"); $bc[0] = [byte][char]'X'; [IO.File]::WriteAllBytes("$cp\Forensic_Commands.log", $bc)
    $sb = $cp; $sbL = ToWsl $cp; $r3 = VerWin ''; $r4 = VerLin ''; $sb = $sb0; $sbL = $sbL0
    Remove-Item -LiteralPath $cp -Recurse -Force
    if ($r1[0] -eq 0 -and $r2[0] -eq 0 -and $r3[0] -eq 1 -and $r4[0] -eq 1 -and $r3[1] -match '_cop\\Forensic_Commands.log han CAMBIADO' -and $r4[1] -match '_cop/Forensic_Commands.log han CAMBIADO') { Ok 'X-10 Sin remapeo, los dos verifican la cadena mixta y detectan la copia alterada' } else { Ko 'X-10 Sin remapeo' "win=$($r1[0]) lin=$($r2[0]) copia win=$($r3[0]) lin=$($r4[0]) $($r1[1]) $($r2[1])" }
    # Cerrojo entre sistemas: un Forensic_Seals.lock reciente con contenido de Windows impide
    # sellar en Linux (codigo 1, ningun sello nuevo, el cerrojo ajeno no se toca).
    $lk = Join-Path $sb 'Forensic_Seals.lock'
    $n0 = [IO.File]::ReadAllLines($sf).Count
    $lkTxt = 'windows|' + $env:COMPUTERNAME + '|' + $PID + '|' + [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture)
    [IO.File]::WriteAllText($lk, $lkTxt + "`n", (New-Object Text.UTF8Encoding($false)))
    $rc = SealLin 'Sello Linux con cerrojo de Windows' @($j, $c) 'AMB_SEAL_LOCK_WAIT=2'
    $n1 = [IO.File]::ReadAllLines($sf).Count
    $still = (Test-Path -LiteralPath $lk) -and ([IO.File]::ReadAllText($lk).Trim() -eq $lkTxt)
    if ($rc -eq 1 -and $n1 -eq $n0 -and $still) { Ok 'X-08 Cerrojo reciente de Windows: Linux no sella (codigo 1, sin sello nuevo)' } else { Ko 'X-08 Cerrojo reciente' "rc=$rc sellos $n0 -> $n1 cerrojo intacto=$still" }
    # Cerrojo caducado (mtime de hace 10 minutos): Linux lo anota, lo elimina y sella.
    & wsl.exe -d $Distro -u root -e touch -d '10 minutes ago' (ToWsl $lk)
    $rc = SealLin 'Sello Linux tras cerrojo caducado' @($j, $c) 'AMB_SEAL_LOCK_WAIT=2'
    $lines = [IO.File]::ReadAllLines($sf)
    $rl = VerLin $mapW2L
    $note = $lines[$lines.Count - 1] -match 'cerrojo de sellado CADUCADO' -and $lines[$lines.Count - 1].Contains($lkTxt)
    if ($rc -eq 0 -and $lines.Count -eq ($n0 + 1) -and -not (Test-Path -LiteralPath $lk) -and $note -and $rl[0] -eq 0) { Ok 'X-09 Cerrojo caducado: se anota en el sello, se elimina y Linux sella (la cadena verifica)' } else { Ko 'X-09 Cerrojo caducado' "rc=$rc sellos $n0 -> $($lines.Count) nota=$note verifica=$($rl[0])" }
}
catch { Ko 'X-00 Ejecucion' $_.Exception.Message }
finally {
    Remove-Item -LiteralPath $sb -Recurse -Force -ErrorAction SilentlyContinue
    'AMB_SEAL_FILES', 'AMB_SEAL_LIST', 'AMB_REMAP', 'FORENSIC_CASE', 'FORENSIC_EVID', 'FORENSIC_EXAMINER' | ForEach-Object { Remove-Item "env:$_" -ErrorAction SilentlyContinue }
}
Write-Output ''
Write-Output "Resultado: $script:pass pasan, $script:fail fallan (distro $Distro)"
if ($script:fail -gt 0) { exit 1 } else { exit 0 }
