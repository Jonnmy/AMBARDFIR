# AMBARDFIR v3.1 - Pruebas funcionales y de regresion en entorno AISLADO.
# NO ejecuta ninguna herramienta de adquisicion, NO pide elevacion, NO toca discos.
# Todo se crea en un directorio temporal nuevo (o -OutDir) y el proyecto no se modifica.
#
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File Test-Funcional.ps1 [-OutDir <dir>]
param(
    [string]$Root = (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) '..\Windows'),
    [string]$OutDir = (Join-Path $env:TEMP ('ambardfir_pruebas_' + [guid]::NewGuid().ToString('N').Substring(0, 8)))
)
$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path $Root).Path
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$OutDir = (Resolve-Path -LiteralPath $OutDir).Path
# Mismo orden de PATH que fija AMBARDFIR.bat (System32 delante): desde Git Bash, "sort" o "find"
# serian los de GNU. Y %TEMP% propio: dos campanas a la vez se pisaban los temporales.
$ws = Join-Path $env:SystemRoot 'System32'
$env:PATH = ($ws + ';' + $env:SystemRoot + ';' + $ws + '\Wbem;' + $ws + '\WindowsPowerShell\v1.0;' + $env:PATH)
$env:TEMP = Join-Path $OutDir 'temp'; $env:TMP = $env:TEMP
New-Item -ItemType Directory -Force -Path $env:TEMP | Out-Null
$Bat = Join-Path $Root 'AMBARDFIR.bat'
$BatLines = [System.IO.File]::ReadAllLines($Bat)
$script:fail = 0; $script:results = @()
function Report($id, $obj, $ok, $detail) {
    # $ok = $null significa NO EJECUTADA (falta un requisito, p. ej. las herramientas de terceros).
    $s = 'APROBADO'; if ($null -eq $ok) { $s = 'NO EJECUTADA' } elseif (-not $ok) { $s = 'FALLIDO'; $script:fail++ }
    $line = "[{0}] {1} - {2} :: {3}" -f $s, $id, $obj, $detail
    $script:results += $line; Write-Output $line
}

# ---- utilidades ------------------------------------------------------------
function New-Sandbox([string]$name) {
    $sb = Join-Path $OutDir $name
    $w = Join-Path $sb 'Windows'
    New-Item -ItemType Directory -Force -Path (Join-Path $w 'Sistema\herramientas') | Out-Null
    Copy-Item $Bat $w
    Copy-Item (Join-Path $Root 'Verificar-Sellos.bat') $w
    Copy-Item (Join-Path $Root 'Sistema\lib') (Join-Path $w 'Sistema') -Recurse
    return $sb
}
function Invoke-Bat([string]$batPath, [string]$stdin, [string]$cwd, [int]$timeoutSec = 180, [switch]$NoReady) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = Join-Path $env:SystemRoot 'System32\cmd.exe'
    $psi.Arguments = '/d /c ""' + $batPath + '" /ELEVADO"'
    $psi.WorkingDirectory = $cwd
    $psi.UseShellExecute = $false
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    if (-not $NoReady) { $psi.EnvironmentVariables['FORENSIC_READY'] = '1' } elseif ($psi.EnvironmentVariables.ContainsKey('FORENSIC_READY')) { $psi.EnvironmentVariables.Remove('FORENSIC_READY') }
    $psi.EnvironmentVariables['FORENSIC_LANG'] = 'ES'
    # Entorno LIMPIO: si el proceso de pruebas ya hereda esta variable, la prueba F-09
    # no mediria nada (el .bat bajo prueba debe ser quien la establezca).
    if ($psi.EnvironmentVariables.ContainsKey('NoDefaultCurrentDirectoryInExePath')) { $psi.EnvironmentVariables.Remove('NoDefaultCurrentDirectoryInExePath') }
    $p = [System.Diagnostics.Process]::Start($psi)
    $p.StandardInput.Write($stdin); $p.StandardInput.Close()
    $outTask = $p.StandardOutput.ReadToEndAsync(); $errTask = $p.StandardError.ReadToEndAsync()
    if (-not $p.WaitForExit($timeoutSec * 1000)) { $p.Kill(); return @{ rc = -999; out = 'TIMEOUT'; err = '' } }
    return @{ rc = $p.ExitCode; out = $outTask.Result; err = $errTask.Result }
}
# Extrae una subrutina LITERAL del .bat: desde la etiqueta hasta la N-esima linea "exit /b..." autonoma.
function Get-Routine([string]$label, [int]$exits = 1) {
    $start = -1
    for ($i = 0; $i -lt $BatLines.Count; $i++) { if ($BatLines[$i] -match ('^:' + [regex]::Escape($label) + '\s*$')) { $start = $i; break } }
    if ($start -lt 0) { throw "Etiqueta no encontrada: $label" }
    $out = @(); $n = 0
    for ($i = $start; $i -lt $BatLines.Count; $i++) {
        $out += $BatLines[$i]
        if ($BatLines[$i] -match '^exit /b') { $n++; if ($n -ge $exits) { break } }
    }
    return $out
}
function Invoke-Harness([string]$name, [string[]]$body, [string[]]$routines, [string]$stdin = '') {
    $h = Join-Path $OutDir ($name + '.bat')
    $all = @('@echo off', 'setlocal enabledelayedexpansion', 'set "FORENSIC_LANG=ES"') + $body + @('exit /b 0', ':LOG_EVENT', 'set "_hl_m=%~1"', 'if "!_hl_m!"=="*" set "_hl_m=!LE_MSG!"', '>>"%~dp0harness_log.txt" echo(!_hl_m!', 'exit /b 0') + $routines
    [System.IO.File]::WriteAllText($h, (($all -join "`r`n") + "`r`n"), (New-Object System.Text.UTF8Encoding($false)))
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = Join-Path $env:SystemRoot 'System32\cmd.exe'
    # La entrada se redirige desde un ARCHIVO, no por tuberia: con una tuberia, el primer
    # "set /p" de cmd.exe consume todo el bufer pendiente y los siguientes no leen nada.
    $inFile = Join-Path $OutDir ($name + '_entrada.txt')
    [System.IO.File]::WriteAllText($inFile, $stdin, (New-Object System.Text.ASCIIEncoding))
    $psi.Arguments = '/d /c ""' + $h + '" < "' + $inFile + '""'
    $psi.WorkingDirectory = $OutDir; $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $p = [System.Diagnostics.Process]::Start($psi)
    $task = $p.StandardOutput.ReadToEndAsync()
    # 180 s y no 60: con el equipo cargado, los arneses de muchos casos pasaban del minuto.
    if (-not $p.WaitForExit(180000)) { try { $p.Kill() } catch {}; return 'TIMEOUT (bucle sin salida)' }
    return $task.Result
}
function Invoke-Raw([string]$exe, [string]$arguments) {
    # Lanza un proceso con la linea de argumentos EXACTA (sin el re-entrecomillado de PowerShell).
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $exe; $psi.Arguments = $arguments; $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    $psi.EnvironmentVariables['AMB_NO_PAUSE'] = '1'
    if ($env:AMB_SEAL_FILES) { $psi.EnvironmentVariables['AMB_SEAL_FILES'] = $env:AMB_SEAL_FILES }
    $p = [System.Diagnostics.Process]::Start($psi)
    $o = $p.StandardOutput.ReadToEndAsync(); $e = $p.StandardError.ReadToEndAsync()
    if (-not $p.WaitForExit(120000)) { try { $p.Kill() } catch {}; return @{ rc = -999; out = 'TIMEOUT' } }
    return @{ rc = $p.ExitCode; out = $o.Result.Trim() }
}
function Seal-Verify([string]$logDir, [string]$remap = '') {
    $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $Root 'Sistema\lib\journal_seal.ps1'), '-Mode', 'Verify', '-LogDir', $logDir)
    if ($remap) { $a += @('-Remap', $remap) }
    $o = & powershell @a
    return @{ rc = $LASTEXITCODE; out = ($o -join "`n") }
}

$BatHashInicial = (Get-FileHash $Bat -Algorithm SHA256).Hash
Write-Output "Directorio de pruebas: $OutDir"
Write-Output "Orquestador bajo prueba: $Bat  SHA-256 $((Get-FileHash $Bat -Algorithm SHA256).Hash)"

# ---- F-01 arranque sin privilegios y cierre ordenado + sello de cierre -------
$sb = New-Sandbox 'sb1'
$r = Invoke-Bat (Join-Path $sb 'Windows\AMBARDFIR.bat') ("`r`n" * 30) (Join-Path $sb 'Windows')
$caseLogs = Join-Path $sb 'Evidencias\SIN_CASO\Logs'
$seals = Join-Path $caseLogs 'Forensic_Seals.jsonl'
$okF1 = ($r.rc -eq 0) -and ($r.out -match 'Sin respuesta tras 25') -and (Test-Path $seals)
Report 'F-01' 'Arranque sin admin, cierre tras 25 lecturas vacias y sello de cierre' $okF1 ("rc={0}; sello={1}" -f $r.rc, (Test-Path $seals))
[System.IO.File]::WriteAllText((Join-Path $OutDir 'F-01_salida.txt'), $r.out)

# ---- F-02..F-05 sellado encadenado ------------------------------------------
if (-not (Test-Path $seals)) {
    foreach ($id in 'F-02','F-03','F-04','F-05','F-06') { Report $id 'Sellado encadenado' $false 'no existe Forensic_Seals.jsonl (sellado no implementado)' }
} else {
$r2 = Invoke-Bat (Join-Path $sb 'Windows\AMBARDFIR.bat') ("`r`n" * 30) (Join-Path $sb 'Windows')
$r3 = Invoke-Bat (Join-Path $sb 'Windows\AMBARDFIR.bat') ("`r`n" * 30) (Join-Path $sb 'Windows')
$nSeals = @([System.IO.File]::ReadAllLines($seals) | Where-Object { $_ }).Count
$v = Seal-Verify $caseLogs
Report 'F-02' 'Verificacion de 3 sesiones selladas sin alterar' (($v.rc -eq 0) -and ($nSeals -eq 3)) ("sellos={0}; rc={1}" -f $nSeals, $v.rc)

$jg = Join-Path $caseLogs 'Forensic_Journal_Global.log'
Add-Content -LiteralPath $jg -Value '[anexo posterior al ultimo sello]'
$v = Seal-Verify $caseLogs
Report 'F-03' 'Anexar al diario tras el sello NO invalida lo sellado' ($v.rc -eq 0) ("rc={0}" -f $v.rc)

$bak = [System.IO.File]::ReadAllBytes($jg)
$mod = [byte[]]$bak.Clone(); $mod[5] = [byte](($mod[5] + 1) % 256)
[System.IO.File]::WriteAllBytes($jg, $mod)
$v = Seal-Verify $caseLogs
Report 'F-04' 'Modificar 1 byte ya sellado del diario se DETECTA' (($v.rc -eq 1) -and ($v.out -match 'CAMBIADO')) ("rc={0}" -f $v.rc)
[System.IO.File]::WriteAllBytes($jg, $bak)

$sl = [System.IO.File]::ReadAllLines($seals)
[System.IO.File]::WriteAllLines($seals, @($sl[0], $sl[2]))
$v = Seal-Verify $caseLogs
Report 'F-05' 'Eliminar un sello intermedio se DETECTA' (($v.rc -eq 1) -and ($v.out -match 'no se encadena')) ("rc={0}" -f $v.rc)
[System.IO.File]::WriteAllLines($seals, $sl)
$sl2 = @($sl); $sl2[1] = $sl2[1].Replace('"reason":"Cierre', '"reason":"XCierre')
[System.IO.File]::WriteAllLines($seals, $sl2)
$v = Seal-Verify $caseLogs
Report 'F-06' 'Editar el contenido de un sello se DETECTA' (($v.rc -eq 1) -and ($v.out -match 'sello modificado')) ("rc={0}" -f $v.rc)
[System.IO.File]::WriteAllLines($seals, $sl)

}

# ---- F-07 ruta con apostrofo, ene, tilde, & y espacios: sellado y -Remap ----
$odd = Join-Path $OutDir "Caso O'Brien & Ñandú (2026)"
New-Item -ItemType Directory -Force -Path $odd | Out-Null
$f1 = Join-Path $odd "diario d'prueba.log"; [System.IO.File]::WriteAllText($f1, "linea 1`r`n")
$env:AMB_SEAL_FILES = $f1
$so = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Root 'Sistema\lib\journal_seal.ps1') -Mode Seal -LogDir $odd -Reason "prueba ' & ñ"
$env:AMB_SEAL_FILES = $null
$v = Seal-Verify $odd
$moved = Join-Path $OutDir 'movido'
Copy-Item $odd $moved -Recurse
$v2 = Seal-Verify $moved ($odd + '=' + $moved)
Report 'F-07' "Sellado/verificacion con ' & n~ y (); verificacion tras mover con -Remap" (($v.rc -eq 0) -and ($v2.rc -eq 0) -and ($so -match '^1 [0-9a-f]{64}$')) ("seal='{0}' rc={1} remap rc={2}" -f $so, $v.rc, $v2.rc)

# ---- F-08 ruta de instalacion con "!" se rechaza (S-03) ----------------------
$sbBang = Join-Path $OutDir 'sb!bang'
New-Item -ItemType Directory -Force -Path $sbBang | Out-Null
Copy-Item (Join-Path (New-Sandbox 'sb_tmp') 'Windows') $sbBang -Recurse
$r = Invoke-Bat (Join-Path $sbBang 'Windows\AMBARDFIR.bat') ("`r`n" * 3) (Join-Path $sbBang 'Windows') 60
Report 'F-08' 'Ruta de instalacion con ! se rechaza con mensaje claro (antes desviaba evidencia)' (($r.rc -eq 1) -and ($r.out -match 'signo de exclamacion') -and -not (Test-Path (Join-Path $sbBang 'Logs'))) ("rc={0}" -f $r.rc)

# ---- F-09 secuestro por directorio actual (W-02) -----------------------------
$plant = Join-Path $OutDir 'cwd_plantado'
New-Item -ItemType Directory -Force -Path $plant | Out-Null
$marker = Join-Path $plant 'SECUESTRO.txt'
foreach ($n in 'reg', 'chcp', 'find', 'findstr', 'timeout', 'net', 'powershell', 'choice') {
    [System.IO.File]::WriteAllText((Join-Path $plant "$n.bat"), "@echo $n>>""$marker""`r`n")
}
$sb9 = New-Sandbox 'sb9'
$r = Invoke-Bat (Join-Path $sb9 'Windows\AMBARDFIR.bat') ("`r`n" * 30) $plant
Report 'F-09' 'Binarios plantados en el directorio actual NO se ejecutan' (-not (Test-Path $marker)) ("rc={0}; marcador={1}" -f $r.rc, (Test-Path $marker))

# ---- F-10 entradas maliciosas en el menu -------------------------------------
$sb10 = New-Sandbox 'sb10'
$evil = "1&echo PWN>pwn1.txt`r`n`"`r`n!PATH!`r`n9&echo PWN>pwn2.txt`r`n%PATH%`r`n" + ("`r`n" * 30)
$r = Invoke-Bat (Join-Path $sb10 'Windows\AMBARDFIR.bat') $evil (Join-Path $sb10 'Windows')
$pwn = @(Get-ChildItem -Path $sb10, $OutDir -Recurse -Filter 'pwn*.txt' -ErrorAction SilentlyContinue)
Report 'F-10' 'Entradas con & " ! % en el menu no ejecutan comandos' (($pwn.Count -eq 0) -and ($r.rc -eq 0)) ("rc={0}; archivos pwn={1}" -f $r.rc, $pwn.Count)

# ---- F-11 sonda de quiescencia VMware sin inyeccion (S-01) -------------------
$probeDir = Join-Path $OutDir 'vmdk_malicioso'
New-Item -ItemType Directory -Force -Path $probeDir | Out-Null
$pmark = Join-Path $OutDir 'INYECCION_S01.txt'
# Windows no admite ':' en nombres: el payload usa una ruta relativa (se crearia en el
# directorio de trabajo del harness, $OutDir) para que el nombre de archivo sea valido.
$base = "x'+(New-Item -ItemType File -Path INYECCION_S01.txt)+'"
[System.IO.File]::WriteAllText((Join-Path $probeDir ($base + '-s001.vmdk')), 'datos')
$src = Join-Path $probeDir ($base + '.vmdk')
$routine = Get-Routine 'VMWARE_PROBE_QUIESCENT' 1
$env:AMB_T_SRC = $src
$o = Invoke-Harness 'h_probe' @('set "PS_AVAILABLE=1"', 'call :VMWARE_PROBE_QUIESCENT "%AMB_T_SRC%"', 'echo PROBED=!_VMWQ_PROBED! QUIESCED=!_VMWQ_QUIESCED!') $routine ''
$env:AMB_T_SRC = $null
$inj = @(Get-ChildItem -Path $OutDir -Recurse -Filter 'INYECCION_S01.txt' -ErrorAction SilentlyContinue).Count
Report 'F-11' 'Nombre de VMDK con payload PowerShell no se ejecuta y la sonda funciona' (($inj -eq 0) -and ($o -match 'PROBED=1 QUIESCED=1')) ("inyecciones={0}; salida={1}" -f $inj, ($o.Trim()))

# ---- F-12 TIMEDIFF (W-09) ----------------------------------------------------
$td = Get-Routine 'TIMEDIFF' 1
$cases = @(
    @('2026-01-01T23:00:00Z', '2026-01-02T01:00:00Z', '02:00:00'),
    @('2026-01-01T10:00:00Z', '2026-01-02T11:00:00Z', '25:00:00'),
    @('2026-01-01T10:00:00Z', '2026-01-03T10:00:00Z', '48:00:00'),
    @('2026-01-31T23:59:59Z', '2026-02-01T00:00:01Z', '00:00:02'),
    @('2028-02-28T12:00:00Z', '2028-03-01T12:00:00Z', '48:00:00'),
    @('2026-12-31T23:30:00Z', '2027-01-01T00:15:00Z', '00:45:00'),
    @('2026-01-02T10:00:00Z', '2026-01-01T10:00:00Z', 'N/D'),
    @('2026-08-09T08:09:08Z', '2026-08-09T09:08:09Z', '00:59:01')
)
$body = @(); $k = 0
foreach ($c in $cases) { $k++; $body += ('call :TIMEDIFF _r "{0}" "{1}"' -f $c[0], $c[1]); $body += ('echo C{0}=!_r!' -f $k) }
$o = Invoke-Harness 'h_timediff' $body $td
$bad = @(); $k = 0
foreach ($c in $cases) { $k++; if ($o -notmatch ("C{0}={1}\r?\n" -f $k, [regex]::Escape($c[2]))) { $bad += "C$k (esperado $($c[2]))" } }
Report 'F-12' 'TIMEDIFF: medianoche, >24 h, fin de mes, bisiesto, fin de ano, orden inverso, octal 08/09' ($bad.Count -eq 0) ("fallos: [{0}]" -f ($bad -join ', '))

# ---- F-13 ACQ_DUR (W-05) -----------------------------------------------------
$ad = Get-Routine 'ACQ_DUR' 1
$o = Invoke-Harness 'h_acqdur' @('set "_ACQ_S0=82800"', 'set "_ACQ_S1=3600"', 'call :ACQ_DUR', 'echo D1=!_LE_DUR!', 'set "_ACQ_S0=100"', 'set "_ACQ_S1=3761"', 'call :ACQ_DUR', 'echo D2=!_LE_DUR!') $ad
Report 'F-13' 'ACQ_DUR cruzando medianoche (23:00 -> 01:00) y caso normal' (($o -match 'D1=02:00:00') -and ($o -match 'D2=01:01:01')) ($o.Trim() -replace "`r?`n", ' ')

# ---- F-14 SANITIZE_SEG (S-07/W-12) -------------------------------------------
# [N1] :SANITIZE_SEG llama ahora a la via estricta :SN_CORE (literal del .bat).
$snr = (Get-Routine 'SANITIZE_NAME' 1) + (Get-Routine 'SN_ONE' 1) + @(':SN_FALLBACK', 'set "_SN_OUT=evidencia_sin_nombre"', 'exit /b 0')
$ss = (Get-Routine 'SANITIZE_SEG' 1) + $snr
$body = @()
$vals = @('..', '...', 'CON', 'nul', 'a/b:c', 'Caso 1', 'COM1x')
$k = 0; foreach ($x in $vals) { $k++; $body += ('set "_v={0}"' -f $x); $body += 'call :SANITIZE_SEG _v'; $body += ('echo S{0}=[!_v!]' -f $k) }
$o = Invoke-Harness 'h_sanseg' $body $ss
$exp = @('SIN_DATO', 'SIN_DATO', '_CON', '_nul', 'a-b-c', 'Caso_1', 'COM1x')
$bad = @(); for ($i = 0; $i -lt $exp.Count; $i++) { if ($o -notmatch ("S{0}=\[{1}\]" -f ($i + 1), [regex]::Escape($exp[$i]))) { $bad += "S$($i+1)" } }
Report 'F-14' 'SANITIZE_SEG neutraliza .., nombres reservados y separadores' ($bad.Count -eq 0) ("fallos: [{0}] salida: {1}" -f ($bad -join ','), ($o.Trim() -replace "`r?`n", ' '))

# ---- F-15 WARN_DEST_SAME_VOLUME (F-03) ---------------------------------------
$wd = @($BatLines[([array]::IndexOf($BatLines, ':WARN_DEST_SAME_VOLUME'))..([array]::IndexOf($BatLines, ':UNIQUE_DIR') - 1)]) + (Get-Routine 'DEST_RESOLVE' 1) + (Get-Routine 'DR_AVISO_CONT' 1)
$o1 = Invoke-Harness 'h_wds1' @('call :WARN_DEST_SAME_VOLUME "C:\Evid" "C:" "Prueba"', 'echo R=!_WDS_OK!') $wd "N`r`n"
$o2 = Invoke-Harness 'h_wds2' @('call :WARN_DEST_SAME_VOLUME "c:\Evid" "C:" "Prueba"', 'echo R=!_WDS_OK!') $wd "S`r`n"
$o3 = Invoke-Harness 'h_wds3' @('call :WARN_DEST_SAME_VOLUME "E:\Evid" "C:" "Prueba"', 'echo R=!_WDS_OK!') $wd ''
$o4 = Invoke-Harness 'h_wds4' @('call :WARN_DEST_SAME_VOLUME "\\srv\share\Evid" "C:" "Prueba"', 'echo R=!_WDS_OK!') $wd ''
$o5 = Invoke-Harness 'h_wds5' @('call :WARN_DEST_SAME_VOLUME "\\localhost\C$\Evid" "C:" "Prueba"', 'echo R=!_WDS_OK!') $wd "N`r`n"
$o6 = Invoke-Harness 'h_wds6' @('call :WARN_DEST_SAME_VOLUME "\\?\C:\Evid" "C:" "Prueba"', 'echo R=!_WDS_OK!') $wd "N`r`n"
$o7 = Invoke-Harness 'h_wds7' @('call :WARN_DEST_SAME_VOLUME "\\%COMPUTERNAME%\C$\Evid" "E:" "Prueba"', 'echo R=!_WDS_OK!') $wd ''
$ok15 = ($o1 -match 'R=0') -and ($o1 -match 'MISMO volumen') -and ($o2 -match 'R=1') -and ($o3 -match 'R=1') -and ($o3 -notmatch 'MISMO') -and ($o4 -match 'R=1') -and ($o4 -notmatch 'MISMO') -and ($o5 -match 'R=0') -and ($o5 -match 'MISMO') -and ($o6 -match 'R=0') -and ($o7 -match 'R=1') -and ($o7 -notmatch 'MISMO')
Report 'F-15' 'Aviso destino=origen: rechaza con N, acepta con S, no molesta con otro volumen ni UNC remoto; detecta UNC al propio equipo (R-F11)' $ok15 ''

# ---- F-16 proteccion contra sobrescritura del volcado de RAM (W-01) ----------
$s = -1; $e = -1
for ($i = 0; $i -lt $BatLines.Count; $i++) { if ($BatLines[$i] -match '^:CONFIG_VOLCADO_NAME\s*$') { $s = $i; break } }
for ($i = $s; $i -lt $BatLines.Count; $i++) { if ($BatLines[$i] -match '^\s*goto CONFIG_VOLCADO_NAME\s*$') { $e = $i + 1; break } }
$snippet = $BatLines[$s..$e]
$ramDir = Join-Path $OutDir 'ram'; New-Item -ItemType Directory -Force -Path $ramDir | Out-Null
[System.IO.File]::WriteAllText((Join-Path $ramDir 'memdump.raw'), 'volcado anterior')
[System.IO.File]::WriteAllText((Join-Path $ramDir 'caso2.bin'), 'bin de DumpIt anterior')
$env:AMB_T_DEST = $ramDir
# Entradas: nombre existente tecleado, nombre cuyo .bin previo existe, y Enter (debe dar el
# valor por defecto UNICO con marca de tiempo). Con la entrada agotada tambien termina.
$sfr16 = (Get-Routine 'SANITIZE_FILENAME' 1) + (Get-Routine 'LEN' 1) + (Get-Routine 'SANITIZE_NAME' 1) + (Get-Routine 'SN_ONE' 1) + @(':SN_FALLBACK', 'set "_SN_OUT=evidencia_sin_nombre"', 'exit /b 0')
$o = Invoke-Harness 'h_ram' (@('set "DEST=%AMB_T_DEST%"') + $snippet + @('echo ELEGIDO=!MEM_NAME!', 'exit /b 0', ':UTCNOW', 'set "%~1=20260101_000000Z"', 'exit /b 0')) $sfr16 "memdump.raw`r`ncaso2.raw`r`n`r`n"
$env:AMB_T_DEST = $null
$rejects = ([regex]::Matches($o, 'Ya existe un archivo')).Count
Report 'F-16' 'RAM: rechaza memdump.raw existente y el .bin previo de DumpIt; Enter da un nombre unico' (($rejects -eq 2) -and ($o -match 'ELEGIDO=memdump_20260101_000000Z.raw') -and ((Get-Content (Join-Path $ramDir 'memdump.raw')) -eq 'volcado anterior')) ("rechazos={0}" -f $rejects)

# ---- F-18 ruta de instalacion con ( ) & ^ y relanzamiento (regresion R-01) --
# Sin FORENSIC_READY el bloque de relanzamiento SE ANALIZA. Se retira launch_noctrlc.ps1
# del sandbox para no abrir un proceso hijo de consola: el analisis del bloque basta
# para reproducir el fallo (con %~f0 dentro del bloque, un ")" en la ruta lo cerraba).
$sbP = Join-Path $OutDir 'sb (1) & ^x'
New-Item -ItemType Directory -Force -Path $sbP | Out-Null
Copy-Item (Join-Path (New-Sandbox 'sb_tmp2') 'Windows') $sbP -Recurse
Remove-Item -LiteralPath (Join-Path $sbP 'Windows\Sistema\lib\launch_noctrlc.ps1') -Force
$r = Invoke-Bat (Join-Path $sbP 'Windows\AMBARDFIR.bat') ("`r`n" * 30) (Join-Path $sbP 'Windows') 180 -NoReady
Report 'F-18' 'Ruta de instalacion con ( ) & ^ arranca y cierra ordenadamente (regresion R-01)' (($r.rc -eq 0) -and ($r.out -match 'Sin respuesta tras 25')) ("rc={0}" -f $r.rc)

# ---- F-19 sellado: rutas con \u, barra final en LogDir y en -Remap ----------
$ub = Join-Path $OutDir 'sello_ubead\ubead'
New-Item -ItemType Directory -Force -Path $ub | Out-Null
$uf = Join-Path $ub 'x.log'; [System.IO.File]::WriteAllText($uf, "a`r`n")
$env:AMB_SEAL_FILES = $uf
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Root 'Sistema\lib\journal_seal.ps1') -Mode Seal -LogDir (Split-Path $ub) -Reason 'u' | Out-Null
$env:AMB_SEAL_FILES = $null
$v1 = Seal-Verify (Split-Path $ub)
$cmdExe = Join-Path $env:SystemRoot 'System32\cmd.exe'
$vb = Invoke-Raw $cmdExe ('/d /c ""' + (Join-Path $Root 'Verificar-Sellos.bat') + '" "' + (Split-Path $ub) + '\""')
$rcVb = $vb.rc
$mv = Join-Path $OutDir 'sello_movido'
Copy-Item (Split-Path $ub) $mv -Recurse
$vr = Invoke-Raw $cmdExe ('/d /c ""' + (Join-Path $Root 'Verificar-Sellos.bat') + '" "' + $mv + '\" "' + (Split-Path $ub) + '\=' + $mv + '\""')
$rcVr = $vr.rc
Report 'F-19' 'Sellos: carpeta "ubead" (\u), barra final en la carpeta y remapeo "X:\=Y:\" via Verificar-Sellos.bat' (($v1.rc -eq 0) -and ($rcVb -eq 0) -and ($rcVr -eq 0)) ("verify={0} bat={1} remap={2}" -f $v1.rc, $rcVb, $rcVr)

# ---- F-20 sello con ultima linea danada: abre tramo nuevo, Verify lo senala --
$dmg = Join-Path $OutDir 'sello_danado'
New-Item -ItemType Directory -Force -Path $dmg | Out-Null
$df = Join-Path $dmg 'd.log'; [System.IO.File]::WriteAllText($df, "a`r`n")
$env:AMB_SEAL_FILES = $df
Invoke-Raw (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe') ('-NoProfile -ExecutionPolicy Bypass -File "' + (Join-Path $Root 'Sistema\lib\journal_seal.ps1') + '" -Mode Seal -LogDir "' + $dmg + '" -Reason a') | Out-Null
Add-Content -LiteralPath (Join-Path $dmg 'Forensic_Seals.jsonl') -Value '{"seq":2,"basura'
$o2 = (Invoke-Raw (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe') ('-NoProfile -ExecutionPolicy Bypass -File "' + (Join-Path $Root 'Sistema\lib\journal_seal.ps1') + '" -Mode Seal -LogDir "' + $dmg + '" -Reason b')).out
$env:AMB_SEAL_FILES = $null
$v = Seal-Verify $dmg
Report 'F-20' 'Sello tras una linea danada: se emite (no bloquea) y Verify senala la rotura' (($o2 -match '^\d+ [0-9a-f]{64}$') -and ($v.rc -eq 1) -and ($v.out -match 'CADENA INTERRUMPIDA|no se encadena|formato')) ("seal='{0}' verify rc={1}" -f $o2, $v.rc)

# ---- F-21 destino dentro de la carpeta de origen (R-F05) ---------------------
$dis = (Get-Routine 'DEST_INSIDE_SRC' 1) + (Get-Routine 'DEST_RESOLVE' 1) + (Get-Routine 'LEN' 1)
$o = Invoke-Harness 'h_dis' @(
    'call :DEST_INSIDE_SRC "C:\Datos\Caso\sub\Windows\AdquisicionLogica" "C:\Datos\Caso\"', 'echo A=[!_DIS_IN!]',
    'call :DEST_INSIDE_SRC "c:\datos\caso" "C:\Datos\Caso\"', 'echo B=[!_DIS_IN!]',
    'call :DEST_INSIDE_SRC "C:\Datos\Caso2\x" "C:\Datos\Caso\"', 'echo C=[!_DIS_IN!]',
    'call :DEST_INSIDE_SRC "E:\Evid" "C:\"', 'echo D=[!_DIS_IN!]',
    'call :DEST_INSIDE_SRC "C:\Evid" "C:\"', 'echo E=[!_DIS_IN!]') $dis
$ok21 = ($o -match 'A=\[1\]') -and ($o -match 'B=\[1\]') -and ($o -match 'C=\[\]') -and ($o -match 'D=\[\]') -and ($o -match 'E=\[1\]')
Report 'F-21' 'Destino dentro del origen: detecta subcarpeta y misma carpeta; no confunde Caso2 con Caso' $ok21 ($o.Trim() -replace "`r?`n", ' ')

# ---- F-22 carpeta de VM ya ocupada (R-F09) ------------------------------------
$ud = Get-Routine 'UNIQUE_DIR' 1
$vmd = Join-Path $OutDir 'vm_evid\VMware\Win10'
New-Item -ItemType Directory -Force -Path $vmd | Out-Null
[System.IO.File]::WriteAllText((Join-Path $vmd 'disco.vmdk'), 'previo')
$vme = Join-Path $OutDir 'vm_evid\VMware\Vacia'; New-Item -ItemType Directory -Force -Path $vme | Out-Null
$vms = Join-Path $OutDir 'vm_evid\VMware\Esqueleto'; New-Item -ItemType Directory -Force -Path (Join-Path $vms 'Disks\sub') | Out-Null
$env:AMB_T_S = $vms; $env:AMB_T_A = $vmd; $env:AMB_T_B = $vme; $env:AMB_T_C = (Join-Path $OutDir 'vm_evid\VMware\NoExiste')
$o = Invoke-Harness 'h_ud' @('set "X=%AMB_T_A%"', 'call :UNIQUE_DIR X', 'echo X=[!X!]', 'set "Y=%AMB_T_B%"', 'call :UNIQUE_DIR Y', 'echo Y=[!Y!]', 'set "Z=%AMB_T_C%"', 'call :UNIQUE_DIR Z', 'echo Z=[!Z!]', 'set "W=%AMB_T_S%"', 'set "DEST=C:\EVIDENCIA_ANTERIOR"', 'call :UNIQUE_DIR W', 'echo W=[!W!]', 'set "V=%AMB_T_A%"', 'call :UNIQUE_DIR V', 'echo D=[!DEST!]', 'exit /b 0', ':UTCNOW', 'set "%~1=20260101_000000Z"') $ud
$env:AMB_T_A = $null; $env:AMB_T_B = $null; $env:AMB_T_C = $null
$env:AMB_T_S = $null; $ok22 = ($o -match [regex]::Escape("X=[$vmd" + '_20260101_000000Z]')) -and ($o -match [regex]::Escape("Y=[$vme]")) -and ($o -match 'NoExiste\]') -and ($o -match [regex]::Escape("W=[$vms]")) -and ($o -match [regex]::Escape('D=[C:\EVIDENCIA_ANTERIOR]'))
Report 'F-22' 'Carpeta de VM ocupada recibe sufijo UTC; vacia, solo con subcarpetas vacias (R3-15) o inexistente se respeta; DEST intacto' $ok22 ''

# ---- F-23 completitud del informe de hash en modo carpeta (W-18) -------------
$s = -1; $e = -1
for ($i = 0; $i -lt $BatLines.Count; $i++) { if ($BatLines[$i] -match '^:HE_HMF_DECLARE\s*$') { $s = $i; break } }
for ($i = $s; $i -lt $BatLines.Count; $i++) { if ($BatLines[$i] -match '^:HE_COUNT_DONE\s*$') { $e = $i; break } }
$snip = $BatLines[$s..$e]
$tg = Join-Path $OutDir 'hash_obj'; New-Item -ItemType Directory -Force -Path (Join-Path $tg 'sub') | Out-Null
'a','b' | ForEach-Object { [System.IO.File]::WriteAllText((Join-Path $tg "$_.txt"), $_) }
[System.IO.File]::WriteAllText((Join-Path $tg 'sub\c.txt'), 'c')
$rep = Join-Path $OutDir 'hash_rep.txt'
[System.IO.File]::WriteAllText($rep, "Filename : a.txt`r`nSHA-256 : 0abc`r`nFilename : b.txt`r`nSHA-256 : 1def`r`n")
$env:AMB_T_TG = $tg; $env:AMB_T_REP = $rep
$body = @('set "_he_mode=FOLDER"', 'set "_he_wild=*"', 'set "_he_wnc=*"', 'set "_he_target=%AMB_T_TG%"', 'set "_he_report=%AMB_T_REP%"', 'set "_he_lbl1=SHA-256"', 'set "_he_label=Prueba"', 'set "_he_el=0"') + $snip + @('echo RES=!_he_res! EL=!_he_el! N=!_he_nfiles!/!_he_nhash!', 'exit /b 0', ':NEWGUID', 'set "%~1=%RANDOM%%RANDOM%"', 'exit /b 0')
$o = Invoke-Harness 'h_hashcount' $body @()
$env:AMB_T_TG = $null; $env:AMB_T_REP = $null
$ok23 = ($o -match 'RES=INCOMPLETO EL=1 N=3/2') -and ((Get-Content $rep -Raw) -match 'INFORME INCOMPLETO')
Report 'F-23' 'Informe de hash con 2 hashes para 3 archivos se marca INCOMPLETO' $ok23 ($o.Trim() -replace "`r?`n", ' ')

# ---- F-24 RAM: error de la herramienta con archivo no vacio (R-F08) ----------
$s = -1; $e = -1
for ($i = 0; $i -lt $BatLines.Count; $i++) { if ($BatLines[$i] -match '^:RAMCHK_END\s*$') { $s = $i; break } }
for ($i = $s; $i -lt $BatLines.Count; $i++) { if ($BatLines[$i] -match '^:RAMCHK_HASH\s*$') { $e = $i; break } }
$snip = $BatLines[$s..$e]
$o1 = Invoke-Harness 'h_ram_err' (@('set "RAM_EL=1"', 'set "_ram_filesize=4096"', 'set "DEST=X"', 'set "MEM_NAME=m.raw"') + $snip + @('echo DONE=[!RAM_DUMP_DONE!]')) @()
$o2 = Invoke-Harness 'h_ram_ok' (@('set "RAM_EL=0"', 'set "_ram_filesize=4096"', 'set "DEST=X"', 'set "MEM_NAME=m.raw"') + $snip + @('echo DONE=[!RAM_DUMP_DONE!]')) @()
$hl = Get-Content (Join-Path $OutDir 'harness_log.txt') -Raw
$ok24 = ($o1 -match 'DONE=\[\]') -and ($o1 -match 'INCOMPLETO') -and ($o2 -match 'DONE=\[1\]') -and ($hl -match 'VOLCADO DE RAM CON ERROR') -and ($hl -match 'Volcado de RAM completado')
Report 'F-24' 'RAM con error de la herramienta NO se declara completado; con exito si' $ok24 ''
# ---- F-25 saneado de nombres de salida (R-F10/W-12) --------------------------
$sfr = (Get-Routine 'SANITIZE_FILENAME' 1) + (Get-Routine 'LEN' 1) + (Get-Routine 'SANITIZE_NAME' 1) + @(':SN_ONE') + ((Get-Routine 'SN_ONE' 1) | Select-Object -Skip 1) + @(':SN_FALLBACK', 'set "_SN_OUT=evidencia_sin_nombre"', 'exit /b 0')
$vals = @('..\x', 'CON.raw', 'nul', 'img...', 'a b&c.raw', 'normal.raw', '...', ('B' * 70 + '.raw'), 'caso.2026.raw')
$exp = @('.._x', '_CON.raw', '_nul', 'img', 'a_b_c.raw', 'normal.raw', 'evidencia_sin_nombre', ('B' * 64 + '.raw'), 'caso.2026.raw')
$body = @(); $k = 0
foreach ($v in $vals) { $k++; $body += ('set "N={0}"' -f $v); $body += 'call :SANITIZE_FILENAME N'; $body += ('echo S{0}=[!N!]' -f $k) }
$o = Invoke-Harness 'h_sanfile' $body $sfr
$bad = @(); for ($i = 0; $i -lt $exp.Count; $i++) { if ($o -notmatch ("S{0}=\[{1}\]" -f ($i + 1), [regex]::Escape($exp[$i]))) { $bad += "S$($i+1)" } }
Report 'F-25' 'SANITIZE_FILENAME: separadores, reservados, puntos finales, solo puntos y recorte a 64 conservando la extension (R3-07)' ($bad.Count -eq 0) ("fallos: [{0}] {1}" -f ($bad -join ','), (($o -split "`r?`n" | Where-Object { $_ -match '^S\d=' }) -join ' '))

# ---- F-26 salida parcial renombrada (S-05) -----------------------------------
$mp = (Get-Routine 'MARK_PARTIAL' 1) + (Get-Routine 'MP_COMPANION' 1)
$pd = Join-Path $OutDir 'parcial'; New-Item -ItemType Directory -Force -Path $pd | Out-Null
$pf = Join-Path $pd 'disco_caliente.raw'; [System.IO.File]::WriteAllText($pf, 'datos parciales')
[System.IO.File]::WriteAllText(($pf + '_qemu-img_stderr.log'), 'err'); [System.IO.File]::WriteAllText((Join-Path $pd 'disco_fuente_T_inicio.txt'), 't0')
$env:AMB_T_PF = $pf; $env:AMB_T_PD = $pd
$o = Invoke-Harness 'h_partial' @('call :MARK_PARTIAL "%AMB_T_PF%" "Prueba" "%AMB_T_PF%_qemu-img_stderr.log" "%AMB_T_PD%\disco_fuente_T_inicio.txt" "%AMB_T_PD%\no_existe.txt"', 'echo NEW=[!_MP_NEW!]', 'exit /b 0', ':UTCNOW', 'set "%~1=20260101_000000Z"') $mp
$env:AMB_T_PF = $null
$ok26 = (-not (Test-Path $pf)) -and (Test-Path (Join-Path $pd 'disco_caliente_PARCIAL.raw')) -and ((Get-Content (Join-Path $pd 'disco_caliente_PARCIAL.raw')) -eq 'datos parciales') -and (Test-Path (Join-Path $pd 'disco_caliente.raw_qemu-img_stderr_PARCIAL.log')) -and (Test-Path (Join-Path $pd 'disco_fuente_T_inicio_PARCIAL.txt'))
Report 'F-26' 'Salida parcial renombrada a *_PARCIAL.raw sin perder su contenido; log de errores y T_inicio la acompanan (R3-05)' $ok26 ($o.Trim() -replace "`r?`n", ' ')

# ---- F-27 comprobacion de espacio frente al tamano virtual (S-06) -----------
$qimg = Join-Path $Root 'Sistema\herramientas\Virtualizacion\QEMU\qemu-img.exe'
if (Test-Path $qimg) {
    $vm = Join-Path $OutDir 'espacio\sintetico.vmdk'; New-Item -ItemType Directory -Force -Path (Split-Path $vm) | Out-Null
    & $qimg create -q -f vmdk $vm 64M | Out-Null
    $crs = Get-Routine 'CHECK_RAW_SPACE' 1
    $env:AMB_T_VM = $vm; $env:AMB_T_QI = $qimg; $env:AMB_T_OD = (Split-Path $vm)
    $o = Invoke-Harness 'h_space' @('set "PS_AVAILABLE=1"', 'set "QEMU_IMG=%AMB_T_QI%"', 'call :CHECK_RAW_SPACE "%AMB_T_VM%" "%AMB_T_OD%" "vmdk" "Prueba"', 'echo OK=[!_CRS_OK!] R=[!_crs_r!] V=[!_crs_v!]') $crs
    $env:AMB_T_VM = $null; $env:AMB_T_QI = $null; $env:AMB_T_OD = $null
    Report 'F-27' 'CHECK_RAW_SPACE lee el tamano virtual real (qemu-img) y compara con el espacio libre' (($o -match 'OK=\[1\] R=\[OK\] V=\[67108864\]')) ($o.Trim() -replace "`r?`n", ' ')
} else {
    Report 'F-27' 'CHECK_RAW_SPACE con qemu-img real' $null 'qemu-img no presente (paquete sin herramientas de terceros)'
}
# ---- F-28 espacio libre para el volcado de RAM (S-06) ------------------------
$cfs = Get-Routine 'CHECK_FREE_SPACE' 1
$env:AMB_T_OD = $OutDir
$o1 = Invoke-Harness 'h_cfs1' @('set "PS_AVAILABLE=1"', 'call :CHECK_FREE_SPACE "%AMB_T_OD%" "1024" "Prueba"', 'echo OK=[!_CFS_OK!] R=[!_cfs_r!]') $cfs
$o2 = Invoke-Harness 'h_cfs2' @('set "PS_AVAILABLE=1"', 'call :CHECK_FREE_SPACE "%AMB_T_OD%" "999999999999999999" "Prueba"', 'echo OK=[!_CFS_OK!] R=[!_cfs_r!]') $cfs "N`r`n"
$o3 = Invoke-Harness 'h_cfs3' @('set "PS_AVAILABLE=1"', 'call :CHECK_FREE_SPACE "\\servidor\recurso" "1024" "Prueba"', 'echo OK=[!_CFS_OK!] R=[!_cfs_r!]') $cfs
$env:AMB_T_OD = $null
$ok28 = ($o1 -match 'OK=\[1\] R=\[OK\]') -and ($o2 -match 'OK=\[0\] R=\[SHORT\]') -and ($o2 -match 'ESPACIO INSUFICIENTE') -and ($o3 -match 'OK=\[1\]')
Report 'F-28' 'CHECK_FREE_SPACE: cabe / no cabe (rechazado con N) / destino no medible (continua)' $ok28 ((($o1 + ' ' + $o2 + ' ' + $o3) -split "`r?`n" | Where-Object { $_ -match 'OK=' }) -join ' ')
# ---- F-29 lista de sellado en archivo sin limite de longitud (R3-03) ---------
$ld = Join-Path $OutDir 'sello_lista'; New-Item -ItemType Directory -Force -Path $ld | Out-Null
$lst = Join-Path $ld 'Forensic_Seal_Files.lst'; $paths = @()
for ($k = 1; $k -le 120; $k++) {
    $sub = Join-Path $ld ('evidencia_con_un_nombre_de_carpeta_bastante_largo_para_la_prueba_' + $k.ToString('000'))
    New-Item -ItemType Directory -Force -Path $sub | Out-Null
    $fp = Join-Path $sub 'Forensic_Journal.log'; [System.IO.File]::WriteAllText($fp, "diario $k`r`n"); $paths += $fp
}
[System.IO.File]::WriteAllLines($lst, [string[]]$paths)
$totalLen = ($paths | Measure-Object -Property Length -Sum).Sum
$psx = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $psx; $psi.UseShellExecute = $false; $psi.RedirectStandardOutput = $true
$psi.Arguments = '-NoProfile -ExecutionPolicy Bypass -File "' + (Join-Path $Root 'Sistema\lib\journal_seal.ps1') + '" -Mode Seal -LogDir "' + $ld + '" -Reason lista'
$psi.EnvironmentVariables['AMB_SEAL_LIST'] = $lst
$pr = [System.Diagnostics.Process]::Start($psi); $so = $pr.StandardOutput.ReadToEnd(); $pr.WaitForExit()
$sealLine = [System.IO.File]::ReadAllLines((Join-Path $ld 'Forensic_Seals.jsonl'))[0]
$nFiles = ([regex]::Matches($sealLine, '"path":')).Count
Report 'F-29' 'Sello con lista de 120 diarios (rutas > 8191 caracteres en total) los cubre todos y la propia lista' ($nFiles -eq 121) ("rutas={0} caracteres={1} archivos sellados={2}" -f $paths.Count, $totalLen, $nFiles)

# ---- F-30 salida parcial que no se puede renombrar (R3-04) -------------------
$mp = Get-Routine 'MARK_PARTIAL' 1
$mp += (Get-Routine 'MP_MOVE_FAIL' 1)
$pd2 = Join-Path $OutDir 'parcial_bloqueado'; New-Item -ItemType Directory -Force -Path $pd2 | Out-Null
$pf2 = Join-Path $pd2 'disco_caliente.raw'; [System.IO.File]::WriteAllText($pf2, 'datos')
$lock = [System.IO.File]::Open($pf2, 'Open', 'Read', 'None')
try {
    $env:AMB_T_PF = $pf2
    $o = Invoke-Harness 'h_partial_lock' @('call :MARK_PARTIAL "%AMB_T_PF%" "Prueba"', 'echo NEW=[!_MP_NEW!]', 'exit /b 0', ':UTCNOW', 'set "%~1=20260101_000000Z"') $mp
    $env:AMB_T_PF = $null
} finally { $lock.Close() }
$ok30 = (Test-Path $pf2) -and (Test-Path ($pf2 + '.PARCIAL.txt')) -and ($o -match 'No se pudo renombrar') -and ($o -notmatch 'conservada como')
Report 'F-30' 'Salida parcial bloqueada: no afirma el renombrado y deja un testigo .PARCIAL.txt' $ok30 ''
# ---- F-31 nombres tecleados con ^ % ! y diario fiel (R3-07) ------------------
$o = Invoke-Harness 'h_sanfile_stdin' @('set /p N=', 'call :SANITIZE_FILENAME N', 'echo T1=[!N!]', 'set /p N=', 'call :SANITIZE_FILENAME N', 'echo T2=[!N!]', 'set /p N=', 'call :SANITIZE_FILENAME N', 'echo T3=[!N!]') $sfr "a^b.raw`r`nx%y.raw`r`nx!y!z.raw`r`n"
$ld31 = Join-Path $OutDir 'diario_r307'; New-Item -ItemType Directory -Force -Path $ld31 | Out-Null
$rle = (Get-Routine 'LOG_EVENT' 1) | ForEach-Object { $_ -replace '^:LOG_EVENT\s*$', ':RLE' }
$env:AMB_T_LD = $ld31
$null = Invoke-Harness 'h_le_star' (@('set "DEST=%AMB_T_LD%"', 'set "FORENSIC_EXAMINER=Perito & (2)"', 'set /p LE_MSG=', 'call :RLE "*"', 'echo L=[!LE_MSG!]', 'exit /b 0', ':UTCNOW', 'set "%~1=2026-01-01T00:00:00Z"')) $rle "original 'a^b x%y x!y!z' fin`r`n"
$env:AMB_T_LD = $null
$jr = ''; if (Test-Path (Join-Path $ld31 'Forensic_Journal.log')) { $jr = [System.IO.File]::ReadAllText((Join-Path $ld31 'Forensic_Journal.log')) }
$ok31 = ($o -match 'T1=\[a_b\.raw\]') -and ($o -match 'T2=\[x_y\.raw\]') -and ($o -match 'T3=\[x_y_z\.raw\]') -and $jr.Contains("original 'a^b x%y x!y!z' fin") -and $jr.Contains('[Examinador: Perito & (2)]')
Report 'F-31' 'Nombres tecleados con ^ % ! se sanean sin perder caracteres; el diario guarda el original intacto y el examinador declarado en la cabecera (R3-07)' $ok31 ((($o -split "`r?`n" | Where-Object { $_ -match '^T\d=' }) -join ' ') + ' diario=' + $jr.Trim())
# ---- F-32 completitud con tamano de origen aproximado (prueba real RR-02) ------
# Caso medido en el equipo real: WMI (geometria CHS) daba 61985710080 bytes para un
# USB de 61991813120; la imagen dc3dd byte-fiel se declaraba "puede estar TRUNCADA".
# Se usa un archivo de 3 000 000 000 bytes (> 2^31) para ejercitar la comparacion
# de 64 bits. fsutil createnew solo fija el tamano: no escribe datos.
$cac = Get-Routine 'CHECK_ADQ_COMPLETENESS' 12
$cd32 = Join-Path $OutDir 'completitud'; New-Item -ItemType Directory -Force -Path $cd32 | Out-Null
$img32 = Join-Path $cd32 'img.dd'; if (Test-Path $img32) { Remove-Item $img32 -Force }
& fsutil.exe file createnew $img32 3000000000 | Out-Null
$env:AMB_T_CD = $cd32
# Patrones sin acentos literales: la salida de cmd llega con la pagina de codigos de la consola.
$cases32 = @(@{ s = '2999990000'; e = '0'; want = 'MAYOR que el tama'; bad = 'TRUNCADA' }, @{ s = '2999990000'; e = '1'; want = 'TAMA.{1,2}O DISTINTO'; bad = 'MAYOR que el tama' },
             @{ s = '3000010000'; e = '0'; want = 'TRUNCADA'; bad = 'MAYOR que el tama' }, @{ s = '3000000000'; e = '0'; want = 'id.{1,2}ntico al origen'; bad = 'TRUNCADA' })
$res32 = @(); $ok32 = ($cac -join "`n") -match ':CAC_APPROX' -and ($cac -join "`n") -match ':CAC_EMPTY'
foreach ($c in $cases32) {
    $o = Invoke-Harness 'h_cac' @('set "DEST=%AMB_T_CD%"', 'set "IMG_NAME=img"', ('set "SRC_SIZE=' + $c.s + '"'), ('set "SRC_SIZE_EXACT=' + $c.e + '"'), 'call :CHECK_ADQ_COMPLETENESS') $cac
    $hit = ($o -match $c.want) -and ($o -notmatch $c.bad)
    $res32 += ('{0}/{1}:{2}' -f $c.s, $c.e, $hit); $ok32 = $ok32 -and $hit
}
$env:AMB_T_CD = $null; Remove-Item $img32 -Force -ErrorAction SilentlyContinue
Report 'F-32' 'Completitud: imagen MAYOR que un origen aproximado no se declara truncada; con cifra exacta o imagen menor si se avisa (RR-02)' $ok32 ($res32 -join ' ')
# ---- F-33 tamanos y espacio libre sin wmic (prueba real RR-01/RR-02) -----------
# Se extraen del .bat las lineas EXACTAS de consulta y se ejecutan dentro de for /f,
# que es donde fallaba la forma -Filter \"DeviceID='X:'\" (devolvia vacio = 0 bytes).
$qFree = ($BatLines | Where-Object { $_ -match 'AvailableFreeSpace' -and $_ -match 'FREE_SPACE=' } | Select-Object -First 1).Trim()
$qVol = ($BatLines | Where-Object { $_ -match 'IO\.DriveInfo' -and $_ -match 'TotalSize' } | Select-Object -First 1).Trim()
$qDisk = ($BatLines | Where-Object { $_ -match 'Get-Disk -Number !real_idx!' -and $_ -match 'SRC_SIZE=' } | Select-Object -First 1).Trim()
$sysIdx = (Get-Partition -DriveLetter ($env:SystemDrive.Substring(0,1)) | Get-Disk).Number
$o = Invoke-Harness 'h_sizes' @('set "PS_AVAILABLE=1"', 'set "PS_VER=5"', 'set "FREE_SPACE=0"', 'set "SRC_SIZE=0"', ('set "DEST_DRIVE=' + $env:SystemDrive.Substring(0,1) + '"'), ('set "DRV_LETTER=' + $env:SystemDrive.Substring(0,1) + '"'), $qFree, 'echo FREE=[!FREE_SPACE!]', $qVol, 'echo VOL=[!SRC_SIZE!]', 'set "SRC_SIZE=0"', ('set "real_idx=' + $sysIdx + '"'), $qDisk, 'echo DISK=[!SRC_SIZE!]') @()
$dSys = (Get-Disk -Number $sysIdx).Size; $vSys = (New-Object IO.DriveInfo $env:SystemDrive).TotalSize
$ok33 = ($o -match 'FREE=\[[1-9]\d{6,}\]') -and ($o -match ('VOL=\[' + $vSys + '\]')) -and ($o -match ('DISK=\[' + $dSys + '\]'))
Report 'F-33' 'Espacio libre, tamano de volumen y tamano EXACTO de disco se obtienen sin wmic dentro de for /f (RR-01/RR-02)' $ok33 ((($o -split "`r?`n") | Where-Object { $_ -match '^(FREE|VOL|DISK)=' }) -join ' ')
# ---- F-34 veredicto del triaje KAPE segun su ConsoleLog (prueba real RR-05) ----
# Caso medido en el equipo real: KAPE 1.3.0.2 salio con codigo 0, "Copied 0 out of
# 1,319 files ... File copy errors: 1,319." y un zip de 1 151 bytes que se anunciaba
# como "Extraccion completada exitosamente". Los ConsoleLog de esta prueba son
# SINTETICOS (una linea con el formato medido), no evidencia real. La carpeta lleva
# parentesis y & para ejercitar el paso de la ruta por variable de entorno.
$kcv = Get-Routine 'KAPE_COPY_VERDICT' 4
$kd34 = Join-Path $OutDir 'kape (prueba) & R05'
$cases34 = @(
    @{ n = 'cero';    l = '[2026-11-28 19:39:00.5342130 | INF] Copied 0 out of 1,319 files in 146.2789 seconds. File copy errors: 1,319. See console log for details!'; want = 'Triaje KAPE FALLIDO segun su ConsoleLog: copiados 0 de 1319 archivos, 1319 errores'; mode = 'PARCIAL' },
    @{ n = 'parcial'; l = '[2026-11-28 19:39:00.5342130 | INF] Copied 1,200 out of 1,319 files in 99.1 seconds. File copy errors: 119. See console log for details!'; want = 'Triaje KAPE PARCIAL segun su ConsoleLog: copiados 1200 de 1319 archivos, 119 errores'; mode = 'PARCIAL' },
    @{ n = 'completo'; l = '[2026-11-28 19:39:00.5342130 | INF] Copied 1.319 out of 1.319 files in 10.2 seconds. File copy errors: 0.'; want = 'Triaje KAPE COMPLETADO segun su ConsoleLog: copiados 1319 de 1319'; mode = '' },
    @{ n = 'sinlinea'; l = '[2026-11-28 19:36:34.2737638 | INF] Found 14 targets. Expanding targets to file list...'; want = "no se encontro en el ConsoleLog la linea 'Copied X out of Y files'"; mode = 'NOVERIF' })
$res34 = @(); $ok34 = $true
foreach ($c in $cases34) {
    if (Test-Path -LiteralPath $kd34) { Remove-Item -LiteralPath $kd34 -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $kd34 | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $kd34 '2026-11-28T23_36_32_0987483_ConsoleLog.txt'), ("[2026-11-28 19:36:34.27 | INF] Found 14 targets.`r`n" + $c.l + "`r`n"))
    $logF = Join-Path $OutDir 'harness_log.txt'; if (Test-Path $logF) { Remove-Item $logF -Force }
    $env:AMB_T_KD = $kd34
    $o = Invoke-Harness 'h_kcv' @('set "PS_AVAILABLE=1"', 'set "DEST=%AMB_T_KD%"', 'set "_kape_hash_file=!DEST!\x.zip"', 'call :KAPE_COPY_VERDICT', 'echo MODE=[!_kv_hashmode!]') $kcv
    $lg = ''; if (Test-Path $logF) { $lg = [System.IO.File]::ReadAllText($logF) }
    $hit = $lg.Contains($c.want) -and ($o -match ('MODE=\[' + $c.mode + '\]'))
    $res34 += ('{0}:{1}' -f $c.n, $hit); $ok34 = $ok34 -and $hit
}
$env:AMB_T_KD = $null; Remove-Item -LiteralPath $kd34 -Recurse -Force -ErrorAction SilentlyContinue
Report 'F-34' 'KAPE: 0 copiados = FALLIDO, con errores = PARCIAL, sin recuento = NO verificado; solo sin errores se declara completado (RR-05)' $ok34 ($res34 -join ' ')
# ---- F-35 comparacion automatica del SHA-256 de los logs EWF (prueba real RR-05) --
# Lineas con el formato medido en los logs reales de ewfacquire/ewfverify 20230405.
$esc = Get-Routine 'EWF_SHA_COMPARE' 3
$ed35 = Join-Path $OutDir 'ewf (prueba) & R05'; New-Item -ItemType Directory -Force -Path $ed35 | Out-Null
$hA = '65629636b1a1d945608b68f87beeed0db5af75c18710467164fae65f639043b6'; $hB = '75629636b1a1d945608b68f87beeed0db5af75c18710467164fae65f639043b6'
$cases35 = @(
    @{ n = 'igual';   a = "MD5 hash calculated over data:`t`t2087d5d6dec16478f2aea8afc94b10f8`r`nSHA256 hash calculated over data:`t$hA"; b = "SHA256 hash stored in file:`t`tN/A`r`nSHA256 hash calculated over data:`t$($hA.ToUpper())"; want = 'SHA-256 COINCIDENTE' },
    @{ n = 'distinto'; a = "SHA256 hash calculated over data:`t$hA"; b = "SHA256 hash calculated over data:`t$hB"; want = 'SHA-256 DISTINTO' },
    @{ n = 'falta';   a = "MD5 hash calculated over data:`t`t2087d5d6dec16478f2aea8afc94b10f8"; b = "SHA256 hash calculated over data:`t$hA"; want = 'SHA-256 NO comparado' })
$res35 = @(); $ok35 = $true
foreach ($c in $cases35) {
    [System.IO.File]::WriteAllText((Join-Path $ed35 'img_ewfacquire.log'), $c.a); [System.IO.File]::WriteAllText((Join-Path $ed35 'img_ewfverify.log'), $c.b)
    $logF = Join-Path $OutDir 'harness_log.txt'; if (Test-Path $logF) { Remove-Item $logF -Force }
    $env:AMB_T_ED = $ed35
    $o = Invoke-Harness 'h_esc' @('set "PS_AVAILABLE=1"', 'set "EWF_LOG=%AMB_T_ED%\img_ewfacquire.log"', 'set "_ewv_log=%AMB_T_ED%\img_ewfverify.log"', 'call :EWF_SHA_COMPARE') $esc
    $lg = ''; if (Test-Path $logF) { $lg = [System.IO.File]::ReadAllText($logF) }
    $hit = $lg.Contains($c.want); $res35 += ('{0}:{1}' -f $c.n, $hit); $ok35 = $ok35 -and $hit
}
$env:AMB_T_ED = $null; Remove-Item -LiteralPath $ed35 -Recurse -Force -ErrorAction SilentlyContinue
Report 'F-35' 'E01: el SHA-256 del log de ewfacquire y el de ewfverify se comparan solos (igual / distinto / no comparable) (RR-05)' $ok35 ($res35 -join ' ')
# ---- F-36 destino con barra final (prueba real RR-06) -------------------------
# Medido: destino "S:\" -> "S:\\Host\..." y con doble barra dir/del/ren fallan, asi
# que la proteccion W-01 no veia la imagen previa. Se prueba la rutina literal y,
# con la ruta ya recortada, la linea literal de W-01 sobre una carpeta ocupada.
$tds = Get-Routine 'TRIM_DEST_SLASH' 1
$w01 = ($BatLines | Where-Object { $_ -match '_img_used=1' } | Select-Object -First 1).Trim()
$rd36 = Join-Path $OutDir 'r06'; $occ = Join-Path $rd36 'Host\Adquisicion\img'; New-Item -ItemType Directory -Force -Path $occ | Out-Null
Set-Content -LiteralPath (Join-Path $occ 'img.dd') -Value 'x'
$env:AMB_T_R6 = $rd36
$o = Invoke-Harness 'h_tds' @('set "A=S:\"', 'call :TRIM_DEST_SLASH A', 'echo A=[!A!]', 'set "B=C:\Casos\x\\"', 'call :TRIM_DEST_SLASH B', 'echo B=[!B!]', 'set "C=\\srv\rec\"', 'call :TRIM_DEST_SLASH C', 'echo C=[!C!]', 'set "D=C:\sin\barra"', 'call :TRIM_DEST_SLASH D', 'echo D=[!D!]',
    'set "DEST=%AMB_T_R6%\"', 'call :TRIM_DEST_SLASH DEST', 'set "DEST=!DEST!\Host\Adquisicion"', 'set "IMG_NAME=img"', 'set "_img_used="', $w01, 'echo USADA=[!_img_used!]') $tds
$env:AMB_T_R6 = $null
$ok36 = ($o -match 'A=\[S:\]') -and ($o -match 'B=\[C:\\Casos\\x\]') -and ($o -match 'C=\[\\\\srv\\rec\]') -and ($o -match 'D=\[C:\\sin\\barra\]') -and ($o -match 'USADA=\[1\]')
Report 'F-36' 'Destino con barra final: se recorta tras validar y la proteccion contra sobrescritura ve la imagen previa (RR-06)' $ok36 ((($o -split "`r?`n") | Where-Object { $_ -match '^[A-D]=|^USADA=' }) -join ' ')
# ---- F-37 testigo de imagen incompleta (prueba real RR-08) --------------------
$amp = Get-Routine 'ADQ_MARK_PARTIAL' 1
$rd37 = Join-Path $OutDir 'r08 (x) & y'; New-Item -ItemType Directory -Force -Path $rd37 | Out-Null
[IO.File]::WriteAllBytes((Join-Path $rd37 'img.dd'), [byte[]](1..200 | ForEach-Object { $_ % 256 }))
Set-Content -LiteralPath (Join-Path $rd37 'img.log') -Value 'dc3dd failed'
$h0 = (Get-FileHash -LiteralPath (Join-Path $rd37 'img.dd')).Hash
$env:AMB_T_R8 = $rd37
$ut = @(':UTCNOW', 'set "%~1=20261128_204349Z"', 'exit /b 0')
$o = Invoke-Harness 'h_amp' @('set "DEST=%AMB_T_R8%"', 'set "IMG_NAME=img"', 'set "ADQ_TOOL=dc3dd"', 'set "ADQ_EL=1"', 'set "DRV_PATH=\\.\PHYSICALDRIVE9"', 'set "SRC_SIZE=2147483648"', 'call :ADQ_MARK_PARTIAL', 'set "IMG_NAME=nada"', 'call :ADQ_MARK_PARTIAL') ($amp + $ut)
$env:AMB_T_R8 = $null
$tf = Join-Path $rd37 'img_PARCIAL_20261128_204349Z.txt'; $tt = ''; if (Test-Path -LiteralPath $tf) { $tt = [IO.File]::ReadAllText($tf) }
$ok37 = $tt.Contains('img.dd - 200 bytes') -and $tt.Contains('img.log') -and $tt.Contains('codigo de salida: 1') -and ((Get-FileHash -LiteralPath (Join-Path $rd37 'img.dd')).Hash -eq $h0) -and (Test-Path -LiteralPath (Join-Path $rd37 'img.dd')) -and (@(Get-ChildItem -LiteralPath $rd37 -Filter 'nada_PARCIAL*').Count -eq 0)
Remove-Item -LiteralPath $rd37 -Recurse -Force -ErrorAction SilentlyContinue
Report 'F-37' 'Imagen de disco incompleta: testigo con archivos y tamanos, la imagen no se renombra ni cambia; sin archivos no hay testigo (RR-08)' $ok37 ($tt -replace "`r?`n", ' | ')
# ---- F-38 KAPE no escribe en el volumen que lee (cambio del autor, fusion v3.1) ----
# Lineas LITERALES del modulo KAPE (desde el guardado de DRV_LETTER hasta el goto) y
# la rutina :ADQ_CHECK_DEST_NOT_SOURCE completa (hasta :DEST_VS_VM incluida).
$ks = [array]::IndexOf($BatLines, 'set "_k_sv_dl=!DRV_LETTER!"'); $ke = $ks; while ($BatLines[$ke] -notmatch '^if "!_ADQ_DVS_OK!"=="0" goto KAPE_DEST_ASK') { $ke++ }
$kblk = @($BatLines[$ks..$ke] | ForEach-Object { $_ -replace 'goto KAPE_DEST_ASK', 'set "BLOQ=1"' })
$cs = [array]::IndexOf($BatLines, ':ADQ_CHECK_DEST_NOT_SOURCE'); $ce = [array]::IndexOf($BatLines, ':UNIQUE_DIR') - 1
$body = @('set "SRC=C:"', 'set "DRV_LETTER=Q"', 'set "DRV_PATH=Q:"')
foreach ($c in @(@('MISMO', 'C:\Casos\kape'), @('OTRO', 'E:\Casos\kape'), @('RED', '\\srv\casos'))) { $body += @('set "BLOQ=0"', ('set "DEST=' + $c[1] + '"')) + $kblk + @(('echo ' + $c[0] + '=[!BLOQ!] DL=[!DRV_LETTER!] DP=[!DRV_PATH!]')) }
$o = Invoke-Harness 'h_kdns' $body @($BatLines[$cs..$ce]) "S`r`n"
$ok38 = ($o -match 'MISMO=\[1\] DL=\[Q\] DP=\[Q:\]') -and ($o -match 'OTRO=\[0\] DL=\[Q\]') -and ($o -match 'RED=\[0\] DL=\[Q\]')
Report 'F-38' 'KAPE: destino en el volumen de origen bloqueado; otro volumen o red permitidos; el estado del modulo de discos se restaura' $ok38 ((($o -split "`r?`n") | Where-Object { $_ -match '^(MISMO|OTRO|RED)=' }) -join ' ')
# ---- F-39 ConsoleLog de KAPE junto a la evidencia (cambio del autor, fusion v3.1) --
# Solo el ConsoleLog NUEVO de esta ejecucion se mueve al destino; los anteriores de la
# carpeta de KAPE no se tocan. :ACQUIRE se sustituye por un stub que crea el log.
$ls = [array]::IndexOf($BatLines, 'set "_kape_dir=!BASE_PATH!\Triaje\kape"'); $le = $ls; while ($BatLines[$le] -notmatch '^if exist "!DEST!\\\*_ConsoleLog.txt"') { $le++ }
$kl = Join-Path $OutDir 'k40 (x) & y'; $kd = Join-Path $kl 'Triaje\kape'; $kdst = Join-Path $kl 'dest'
New-Item -ItemType Directory -Force -Path $kd, $kdst | Out-Null
Set-Content -LiteralPath (Join-Path $kd '2026_previo_ConsoleLog.txt') -Value 'caso anterior'
$env:AMB_T_K40 = $kl
$acq = @(':ACQUIRE', '>"!_kape_dir!\2026_nuevo_ConsoleLog.txt" echo Copied 1 out of 1 files', 'exit /b 0')
$o = Invoke-Harness 'h_klog' (@('set "BASE_PATH=%AMB_T_K40%"', 'set "DEST=%AMB_T_K40%\dest"', 'set "ACQ_GUID=t40"') + $BatLines[$ls..$le]) $acq
$env:AMB_T_K40 = $null
$ok39 = (Test-Path -LiteralPath (Join-Path $kdst '2026_nuevo_ConsoleLog.txt')) -and -not (Test-Path -LiteralPath (Join-Path $kd '2026_nuevo_ConsoleLog.txt')) -and (Test-Path -LiteralPath (Join-Path $kd '2026_previo_ConsoleLog.txt')) -and -not (Test-Path -LiteralPath (Join-Path $kdst '2026_previo_ConsoleLog.txt'))
$d39 = 'destino=[' + ((Get-ChildItem -LiteralPath $kdst | ForEach-Object Name) -join ',') + '] kape=[' + ((Get-ChildItem -LiteralPath $kd | ForEach-Object Name) -join ',') + ']'
Remove-Item -LiteralPath $kl -Recurse -Force -ErrorAction SilentlyContinue
Report 'F-39' 'KAPE: solo el ConsoleLog nuevo se mueve junto a la evidencia; los de otros casos se quedan donde estaban' $ok39 $d39
# ---- F-40 N1: SANITIZE_SEG neutraliza % ! ^ & ( ) ------------------------------
# Antes "Caso 50%" llegaba a las subrutinas como "Caso_50", "Caso!A!B" como "CasoB"
# y "a^b" como "a^^b". Se teclean (set /p, sin alterar) y, tras sanear, se pasan por
# un "call :X "!v!"" como hace el .bat: lo recibido debe ser identico a lo saneado.
$segIn = @('Caso 50%', 'Caso!A!B', 'a^b', 'x&y(1)', 'Ca%PATH%so')
$segExp = @('Caso_50_', 'Caso_A_B', 'a_b', 'x_y_1_', 'Ca_PATH_so')
$body = @(); $k = 0
foreach ($x in $segIn) { $k++; $body += @('set "_v="', 'set /p _v=', 'call :SANITIZE_SEG _v', ('echo S{0}=[!_v!]' -f $k), 'call :ARGCHK "!_v!"', ('echo A{0}=[!_a!]' -f $k)) }
$o = Invoke-Harness 'h_seg_n1' $body ($ss + @(':ARGCHK', 'set "_a=%~1"', 'exit /b 0')) (($segIn -join "`r`n") + "`r`n")
$bad = @(); for ($i = 0; $i -lt $segExp.Count; $i++) { $e = [regex]::Escape($segExp[$i]); if (($o -notmatch ("S{0}=\[{1}\]" -f ($i + 1), $e)) -or ($o -notmatch ("A{0}=\[{1}\]" -f ($i + 1), $e))) { $bad += "S$($i+1)" } }
Report 'F-40' 'N1: SANITIZE_SEG sustituye % ! ^ & ( ) y la ruta llega intacta a un "call" posterior' ($bad.Count -eq 0) ("fallos: [{0}] {1}" -f ($bad -join ','), ((($o -split "`r?`n") | Where-Object { $_ -match '^[SA]\d=' }) -join ' '))
# ---- F-41 N2: destino UNC al propio equipo en el flujo de disco ---------------
# Rutina LITERAL :ADQ_CHECK_DEST_NOT_SOURCE completa (hasta :DEST_VS_VM incluida).
# Sin PowerShell (salvo el caso FIS): se resuelve la unidad por el propio nombre.
$cs = [array]::IndexOf($BatLines, ':ADQ_CHECK_DEST_NOT_SOURCE'); $ce = [array]::IndexOf($BatLines, ':UNIQUE_DIR') - 1
$cases41 = @(@('LH', '\\localhost\C$\Evid', '0'), @('IP', '\\127.0.0.1\c$\Evid', '0'), @('CN', ('\\' + $env:COMPUTERNAME + '\C$\Evid'), '0'), @('LP', '\\?\C:\Evid', '0'), @('DV', '\\.\C:\Evid', '0'),
             @('OTRA', '\\localhost\E$\Evid', '1'), @('RED', '\\srv\casos', '1'), @('LUNC', '\\?\UNC\srv\casos', '1'), @('SHR', '\\localhost\compartido\Evid', '0'))
$body = @('set "DRV_LETTER=C"', 'set "DRV_PATH=C:"')
foreach ($c in $cases41) { $body += @(('set "DEST=' + $c[1] + '"'), 'call :ADQ_CHECK_DEST_NOT_SOURCE', ('echo ' + $c[0] + '=[!_ADQ_DVS_OK!]')) }
# Disco FISICO de origen = disco del sistema (consulta de solo lectura con Get-Partition,
# como F-33): \\localhost\C$ debe bloquearse por el MISMO disco, no darse por red.
$sysIdx41 = (Get-Partition -DriveLetter ($env:SystemDrive.Substring(0,1)) | Get-Disk).Number
$body += @('set "DRV_LETTER="', 'set "DRV_PATH=\\.\PHYSICALDRIVE9"', ('set "real_idx=' + $sysIdx41 + '"'), 'set "PS_AVAILABLE=1"', ('set "DEST=\\localhost\' + $env:SystemDrive.Substring(0,1) + '$\Evid"'), 'call :ADQ_CHECK_DEST_NOT_SOURCE', 'echo FIS=[!_ADQ_DVS_OK!]')
$logF = Join-Path $OutDir 'harness_log.txt'; if (Test-Path $logF) { Remove-Item $logF -Force }
$o = Invoke-Harness 'h_dvs_n2' $body @($BatLines[$cs..$ce]) "S`r`nS`r`n"
$lg41 = ''; if (Test-Path $logF) { $lg41 = [System.IO.File]::ReadAllText($logF) }
$bad = @(); foreach ($c in $cases41) { if ($o -notmatch ([regex]::Escape($c[0] + '=[' + $c[2] + ']'))) { $bad += $c[0] } }
if ($o -notmatch 'FIS=\[0\]') { $bad += 'FIS' }
$nRed = ([regex]::Matches($lg41, 'El operador confirmo que lo es')).Count
Report 'F-41' 'N2: UNC al propio equipo (localhost, 127.0.0.1, nombre del equipo, \\?\, \\.\) se resuelve a la unidad local y se bloquea; otra unidad o red se permiten' (($bad.Count -eq 0) -and ($nRed -eq 2)) ("fallos: [{0}] asientos de red={1} {2}" -f ($bad -join ','), $nRed, ((($o -split "`r?`n") | Where-Object { $_ -match '^[A-Z]+=\[' }) -join ' '))
# ---- F-42 N4: imagen incompleta -> sin mensaje de exito y estado PARCIAL/NOVERIF --
# :CHECK_ADQ_COMPLETENESS literal + la linea LITERAL de :CHECK_ADQ que llama a
# :HASH_EVIDENCE + la cabecera literal de :HASH_EVIDENCE (hasta el menu de algoritmo).
$cac42 = Get-Routine 'CHECK_ADQ_COMPLETENESS' 12
$hs = [array]::IndexOf($BatLines, ':HASH_EVIDENCE'); $he = [array]::IndexOf($BatLines, ':HE_ASK_YN') - 1
$heHead = @($BatLines[$hs..$he]) + @('exit /b 0')
$heCall = ($BatLines | Where-Object { $_ -match '^call :HASH_EVIDENCE FOLDER "!DEST!" "!IMG_NAME!\.\*"' } | Select-Object -First 1)
$cd42 = Join-Path $OutDir 'n4 (x) & y'
$cases42 = @(@{ n = 'VACIA'; f = 0; mode = 'PARCIAL'; want = 'NO se complet'; bad = 'finalizado correctamente' }, @{ n = 'TRUNCADA'; f = 5; mode = 'PARCIAL'; want = 'NO se complet'; bad = 'finalizado correctamente' },
             @{ n = 'AUSENTE'; f = -1; mode = 'NOVERIF'; want = 'NO se pudo comprobar'; bad = 'finalizado correctamente' }, @{ n = 'EXACTA'; f = 10; mode = ''; want = 'finalizado correctamente'; bad = 'NO se complet' })
$res42 = @(); $ok42 = [bool]$heCall -and ($heCall -match '"!_CAC_HMODE!"\s*$')
foreach ($c in $cases42) {
    if (Test-Path -LiteralPath $cd42) { Remove-Item -LiteralPath $cd42 -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $cd42 | Out-Null
    if ($c.f -ge 0) { [System.IO.File]::WriteAllBytes((Join-Path $cd42 'img.dd'), (New-Object byte[] $c.f)) }
    $env:AMB_T_N4 = $cd42
    $o = Invoke-Harness 'h_cac_n4' @('set "DEST=%AMB_T_N4%"', 'set "IMG_NAME=img"', 'set "SRC_SIZE=10"', 'set "SRC_SIZE_EXACT=1"', 'call :CHECK_ADQ_COMPLETENESS', 'echo MODE=[!_CAC_HMODE!]', $heCall) ($cac42 + $heHead)
    $env:AMB_T_N4 = $null
    $hit = ($o -match ('MODE=\[' + $c.mode + '\]')) -and ($o -match $c.want) -and ($o -notmatch $c.bad)
    $res42 += ('{0}:{1}' -f $c.n, $hit); $ok42 = $ok42 -and $hit
}
Remove-Item -LiteralPath $cd42 -Recurse -Force -ErrorAction SilentlyContinue
Report 'F-42' 'N4: imagen vacia, truncada o ausente NO muestra "finalizado correctamente" y pasa PARCIAL/NOVERIF a HASH_EVIDENCE; la exacta si' $ok42 ($res42 -join ' ')
# ---- F-43 N6: sello sin cerrojo y archivo ilegible ------------------------------
$sealPs = Join-Path $Root 'Sistema\lib\journal_seal.ps1'
function Invoke-Seal([string]$dir, [string]$files, [string]$waitMs) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $psi.Arguments = '-NoProfile -ExecutionPolicy Bypass -File "' + $sealPs + '" -Mode Seal -LogDir "' + $dir + '" -Reason n6'
    $psi.UseShellExecute = $false; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    $psi.EnvironmentVariables['AMB_SEAL_FILES'] = $files
    if ($waitMs) { $psi.EnvironmentVariables['AMB_SEAL_WAIT_MS'] = $waitMs }
    $p = [System.Diagnostics.Process]::Start($psi)
    $so = $p.StandardOutput.ReadToEndAsync(); $se = $p.StandardError.ReadToEndAsync()
    if (-not $p.WaitForExit(120000)) { try { $p.Kill() } catch {}; return @{ rc = -999; out = 'TIMEOUT'; err = '' } }
    return @{ rc = $p.ExitCode; out = $so.Result.Trim(); err = $se.Result }
}
$d43 = Join-Path $OutDir "sello n6 (x) & y"; New-Item -ItemType Directory -Force -Path $d43 | Out-Null
$g43 = Join-Path $d43 'legible.log'; [System.IO.File]::WriteAllText($g43, "a`r`n")
$l43 = Join-Path $d43 'bloqueado.log'; [System.IO.File]::WriteAllText($l43, "b`r`n")
$sf43 = Join-Path $d43 'Forensic_Seals.jsonl'
# (a) cerrojo ocupado por OTRO proceso (este): mismo nombre que calcula journal_seal.ps1.
$sh = [System.Security.Cryptography.SHA256]::Create()
$mn = 'Global\AMBARDFIR_SEAL_' + (([BitConverter]::ToString($sh.ComputeHash((New-Object System.Text.UTF8Encoding($false)).GetBytes($sf43.ToLowerInvariant())))) -replace '-', '').ToLowerInvariant().Substring(0, 32)
$mx = New-Object System.Threading.Mutex($false, $mn)
[void]$mx.WaitOne(0)
try { $ra = Invoke-Seal $d43 $g43 '500' } finally { $mx.ReleaseMutex(); $mx.Close() }
$okA = ($ra.rc -eq 1) -and -not (Test-Path -LiteralPath $sf43) -and ($ra.out -eq '')
# (b) un archivo de la lista bloqueado en exclusiva: el sello se emite con el resto y lo nombra.
$lk = [System.IO.File]::Open($l43, 'Open', 'Read', 'None')
try { $rb = Invoke-Seal $d43 ($g43 + '|' + $l43) '' } finally { $lk.Close() }
$sl43 = ''; if (Test-Path -LiteralPath $sf43) { $sl43 = [System.IO.File]::ReadAllText($sf43).Trim() }
$v43 = Seal-Verify $d43
$okB = ($rb.rc -eq 0) -and ($rb.out -match '^1 [0-9a-f]{64}$') -and (([regex]::Matches($sl43, '"path":')).Count -eq 1) -and $sl43.Contains('legible.log"') -and ($sl43 -match '"reason":"n6 \[NO SELLADO\(S\) por no poder leerse: [^"]*bloqueado\.log\]"') -and ($v43.rc -eq 0)
Report 'F-43' 'N6: sin cerrojo NO se escribe sello (rc=1); un archivo ilegible no aborta el sello y queda nombrado en el motivo; la cadena verifica' ($okA -and $okB) ("sin cerrojo: rc={0} sello={1}; ilegible: rc={2} verify={3}" -f $ra.rc, (Test-Path -LiteralPath $sf43), $rb.rc, $v43.rc)
# ---- F-44 N8: KAPE sanea el nombre y no reutiliza una carpeta ocupada -----------
# Lineas LITERALES del modulo KAPE desde el nombre del contenedor hasta :KAPE_DEST_READY;
# "goto KAPE_DEST_ASK" (volver a pedir destino) se sustituye por una salida marcada.
$ks44 = [array]::IndexOf($BatLines, 'set "EVID_NAME=!COMPUTERNAME!_!KAPE_DATE!"'); $ke44 = [array]::IndexOf($BatLines, ':KAPE_DEST_READY')
$kb44 = @($BatLines[$ks44..$ke44] | ForEach-Object { $_ -replace 'goto KAPE_DEST_ASK', 'goto KT_REPIDE' }) + @('echo BLOQ=0 N=[!EVID_NAME!] D=[!DEST!]', 'goto KT_FIN', ':KT_REPIDE', 'echo BLOQ=1 N=[!EVID_NAME!] D=[!DEST!]', ':KT_FIN')
$kr44 = Join-Path $OutDir 'kape n8 (x) & y'; if (Test-Path -LiteralPath $kr44) { Remove-Item -LiteralPath $kr44 -Recurse -Force }
New-Item -ItemType Directory -Force -Path $kr44 | Out-Null
$env:AMB_T_K8 = $kr44
$pre = @('set "DEST=%AMB_T_K8%"', 'set "KAPE_DATE=20260101_000000Z"')
$o1 = Invoke-Harness 'h_kape_n8a' ($pre + $kb44) $sfr16 "a&b%c!d^e(f)/g.zip`r`n"
$kf44 = Join-Path $kr44 ('KAPE\' + $env:COMPUTERNAME + '_20260101_000000Z')
$okA44 = ($o1 -match 'BLOQ=0 N=\[a_b_c_d_e\(f\)_g\.zip\]') -and (Test-Path -LiteralPath $kf44)
[System.IO.File]::WriteAllText((Join-Path $kf44 'previo.zip'), 'extraccion anterior')
$o2 = Invoke-Harness 'h_kape_n8b' ($pre + $kb44) $sfr16 "otro.zip`r`n"
$env:AMB_T_K8 = $null
$okB44 = ($o2 -match 'BLOQ=1') -and ($o2 -match 'nunca se sobrescribe') -and ([System.IO.File]::ReadAllText((Join-Path $kf44 'previo.zip')) -eq 'extraccion anterior') -and (@(Get-ChildItem -LiteralPath $kf44).Count -eq 1)
Remove-Item -LiteralPath $kr44 -Recurse -Force -ErrorAction SilentlyContinue
Report 'F-44' 'N8: nombre de contenedor KAPE con & % ! ^ / saneado; carpeta creada y comprobada; una carpeta ya ocupada NO se reutiliza' ($okA44 -and $okB44) ((($o1 + "`n" + $o2) -split "`r?`n" | Where-Object { $_ -match '^BLOQ=' }) -join ' | ')
# ---- F-45 N11: el reintento tras un fallo usa carpeta y nombre nuevos -----------
$arn = (Get-Routine 'ADQ_RETRY_NEWNAME' 2) + (Get-Routine 'UNIQUE_DIR' 1) + @(':UTCNOW', 'set "%~1=20260101_000000Z"', 'exit /b 0')
$cae = [array]::IndexOf($BatLines, ':CHECK_ADQ_ERROR'); $caeTxt = ($BatLines[$cae..($cae + 12)] -join "`n")
$rd45 = Join-Path $OutDir 'n11 (x) & y'; $old45 = Join-Path $rd45 'Img1'
if (Test-Path -LiteralPath $rd45) { Remove-Item -LiteralPath $rd45 -Recurse -Force }
New-Item -ItemType Directory -Force -Path $old45 | Out-Null
[System.IO.File]::WriteAllText((Join-Path $old45 'Img1.dd'), 'parcial'); [System.IO.File]::WriteAllText((Join-Path $old45 'Img1.log'), 'sha256 del intento fallido')
$env:AMB_T_N11 = $old45
$o = Invoke-Harness 'h_arn' @('set "DEST=%AMB_T_N11%"', 'set "IMG_NAME=Img1"', 'call :ADQ_RETRY_NEWNAME', 'echo OK=[!_ARN_OK!]', 'echo D=[!DEST!]', 'echo I=[!IMG_NAME!]', 'echo C=[!cyg_path!]') $arn
$env:AMB_T_N11 = $null
$new45 = $old45 + '_20260101_000000Z'
$ok45 = ($o -match 'OK=\[1\]') -and ($o -match [regex]::Escape("D=[$new45]")) -and ($o -match 'I=\[Img1_20260101_000000Z\]') -and ($o -match 'C=\[/cygdrive/.*/Img1_20260101_000000Z/Img1_20260101_000000Z\]') -and (Test-Path -LiteralPath $new45) -and (@(Get-ChildItem -LiteralPath $new45).Count -eq 0) -and ([System.IO.File]::ReadAllText((Join-Path $old45 'Img1.dd')) -eq 'parcial') -and ([System.IO.File]::ReadAllText((Join-Path $old45 'Img1.log')) -eq 'sha256 del intento fallido') -and ($caeTxt -match 'call :ADQ_MARK_PARTIAL\s+call :ADQ_RETRY_NEWNAME')
Remove-Item -LiteralPath $rd45 -Recurse -Force -ErrorAction SilentlyContinue
Report 'F-45' 'N11: tras un fallo el reintento usa carpeta/nombre nuevos (sufijo UTC); la salida parcial y el log de dc3dd del intento fallido quedan intactos' $ok45 ((($o -split "`r?`n") | Where-Object { $_ -match '^(OK|D|I|C)=' }) -join ' ')
# ---- F-46 N5: la conversion de Hyper-V no sobrescribe y marca la salida parcial -
# Comprobacion LITERAL (la conversion real necesita el SDK y un estado guardado).
$hvTxt = [System.IO.File]::ReadAllText((Join-Path $Root 'Sistema\lib\hv_savedstate_to_raw.ps1'))
$hg = [array]::IndexOf($BatLines, ':HVCV_GENERIC'); $hgTxt = ($BatLines[$hg..($hg + 12)] -join "`n")
$ok46 = ($hvTxt -match 'FileMode\]::CreateNew') -and ($hvTxt -notmatch 'FileMode\]::Create,') -and ($hgTxt -match 'call :MARK_PARTIAL "!_hvraw!"') -and (($BatLines -join "`n") -match 'if exist "!_hvraw!" call :UTCNOW _hvraw_ts COMPACT')
Report 'F-46' 'N5: el conversor abre la salida con CreateNew, el .bat elige nombre nuevo si existe y marca *_PARCIAL tras un fallo (comprobacion literal)' $ok46 ''
# ---- F-47 F-09: SHA-256 SIEMPRE; MD5/SHA-1 solo como anadido; sin opcion "sin hash" --
# Menu LITERAL de :HASH_EVIDENCE (hasta :HE_REUSA) + :HE_ALGOS literal, y :ASK_HASH_ALGO
# literal. Entradas: Enter, 1, 2, 3, 4 (ya invalida) seguido de 3.
$hs47 = [array]::IndexOf($BatLines, ':HASH_EVIDENCE'); $hr47 = [array]::IndexOf($BatLines, ':HE_REUSA')
$heMenu47 = @($BatLines[$hs47..($hr47 - 1)]) + @(':HE_REUSA', ':HE_APLICA', 'call :HE_ALGOS', 'echo R=[!HE_MODO!] A1=[!_he_algo!] L1=[!_he_lbl1!] A2=[!_he_alg2!] L2=[!_he_lbl2!] SW=[!_he_hmfsw!]', 'exit /b 0')
$r47 = $heMenu47 + (Get-Routine 'HE_ALGOS' 1) + (Get-Routine 'ASK_HASH_ALGO' 1) + @(':MSG_INVALID', 'echo INVALIDA', 'exit /b 0')
$body = @()
for ($k = 1; $k -le 5; $k++) { $body += @('set "HE_MODO="', 'call :HASH_EVIDENCE FILE "x" "" "r.txt" "L"') }
for ($k = 1; $k -le 4; $k++) { $body += @('set "HE_MODO="', 'call :ASK_HASH_ALGO', 'echo H=[!HE_MODO!] S=[!_HA_SHA256!] M=[!_HA_MD5!] S1=[!_HA_SHA1!] N=[!_HA_NINGUNO!] T=[!_HA_TXT!]') }
foreach ($lg in 'MD5', 'SHA1', 'NINGUNO') { $body += @(('set "HE_MODO=' + $lg + '"'), 'call :HE_ALGOS', ('echo G=[' + $lg + '] A1=[!_he_algo!] A2=[!_he_alg2!]')) }
$o = Invoke-Harness 'h_hash_f09' $body $r47 "`r`n1`r`n2`r`n3`r`n4`r`n3`r`n`r`n1`r`n2`r`n4`r`n2`r`n"
$rl47 = @($o -split "`r?`n" | Where-Object { $_ -match 'R=\[' } | ForEach-Object { $_.Substring($_.IndexOf('R=[')) })
$sw0 = '/MD5 0 /SHA1 0 /CRC32 0 /SHA256 1 /SHA512 0 /SHA384 0'
$exp47 = @(('R=[SHA256] A1=[SHA256] L1=[SHA-256] A2=[] L2=[] SW=[' + $sw0 + ']'), 'R=[SHA256_MD5] A1=[SHA256] L1=[SHA-256] A2=[MD5] L2=[MD5] SW=[/MD5 1 /SHA1 0 /CRC32 0 /SHA256 1 /SHA512 0 /SHA384 0]',
           'R=[SHA256_SHA1] A1=[SHA256] L1=[SHA-256] A2=[SHA1] L2=[SHA1] SW=[/MD5 0 /SHA1 1 /CRC32 0 /SHA256 1 /SHA512 0 /SHA384 0]', ('R=[SHA256] A1=[SHA256] L1=[SHA-256] A2=[] L2=[] SW=[' + $sw0 + ']'), ('R=[SHA256] A1=[SHA256] L1=[SHA-256] A2=[] L2=[] SW=[' + $sw0 + ']'))
$bad = @(); for ($i = 0; $i -lt $exp47.Count; $i++) { if ($rl47.Count -le $i -or $rl47[$i].Trim() -ne $exp47[$i]) { $bad += "R$($i+1)" } }
foreach ($x in @('H=\[SHA256\] S=\[1\] M=\[\] S1=\[\] N=\[\] T=\[SHA-256\]', 'H=\[SHA256_MD5\] S=\[1\] M=\[1\] S1=\[\] N=\[\] T=\[SHA-256 \+ MD5\]', 'H=\[SHA256_SHA1\] S=\[1\] M=\[\] S1=\[1\] N=\[\] T=\[SHA-256 \+ SHA-1\]', 'G=\[MD5\] A1=\[SHA256\] A2=\[MD5\]', 'G=\[SHA1\] A1=\[SHA256\] A2=\[SHA1\]', 'G=\[NINGUNO\] A1=\[SHA256\] A2=\[\]')) { if ($o -notmatch $x) { $bad += $x.Substring(0, 12) } }
if (([regex]::Matches($o, 'H=\[SHA256_SHA1\]')).Count -ne 2 -or $o -notmatch 'INVALIDA' -or $o -notmatch 'Ingrese 1, 2 o 3') { $bad += 'opcion4' }
$batAll = ($BatLines -join "`n")
if ($batAll -match '(?m)^:HE_SKIP|goto HE_SKIP|goto HA_NINGUNO|set "HE_MODO=(NINGUNO|MD5|SHA1)"|\[4\] No - ') { $bad += 'restos sin-hash' }
Report 'F-47' 'F-09: el menu de hash (HASH_EVIDENCE y ASK_HASH_ALGO) da SIEMPRE SHA-256; MD5/SHA-1 solo se anaden; "4"/sin hash ya no existe; HE_MODO heredado se mapea a SHA-256' ($bad.Count -eq 0) ("fallos: [{0}] {1}" -f ($bad -join ','), ($rl47 -join ' | '))
# ---- F-48 F-05/F-06: linea de robocopy con /DCOPY:DAT /XJ y /B solo elevado -----
$rf48 = Get-Routine 'RBC_FLAGS' 1
# [fix 1] La linea de robocopy usa RBC_SRC (raiz de unidad "C:" -> "C:\."): se toman
# LITERALES las dos lineas que lo fijan ($rsF) y la del comando ($rlF).
$iF48 = -1; for ($i = 0; $i -lt $BatLines.Count; $i++) { if ($BatLines[$i] -match '^>"!ACQ_CMD!" echo robocopy "!RBC_SRC!"') { $iF48 = $i; break } }
$rlF = $BatLines[$iF48]; $rsF = @($BatLines[($iF48 - 2)..($iF48 - 1)])
$rlA = ($BatLines | Where-Object { $_ -match '^>"!ACQ_CMD!" echo robocopy "!_rbc_dir!"' } | Select-Object -First 1)
$env:AMB_T_RC = Join-Path $OutDir 'rbc48_cmd.txt'
$body = @('set "ACQ_CMD=%AMB_T_RC%"', 'set "LOG_SRC_Q=C:\Orig en"', 'set "LOG_COPY_DEST=E:\Dest"', 'set "RBC_LOG=E:\r.log"', 'set "_rbc_dir=C:\D"', 'set "_rbc_file=f.txt"')
foreach ($c in @(@('1', '26100', $rlF, 'C:\Orig en'), @('', '26100', $rlF, 'C:\Orig en'), @('', '7601', $rlF, 'C:\Orig en'), @('1', '26100', $rlA, 'C:\Orig en'), @('', '26100', $rlF, 'C:'))) { $pre = @(); if ($c[2] -eq $rlF) { $pre = $rsF }; $body += @(('set "IS_ADMIN=' + $c[0] + '"'), ('set "WIN_BUILD=' + $c[1] + '"'), ('set "LOG_SRC_Q=' + $c[3] + '"'), 'call :RBC_FLAGS') + $pre + @($c[2], 'type "!ACQ_CMD!"') }
$o = Invoke-Harness 'h_rbc_flags' $body $rf48
$env:AMB_T_RC = $null
$l48 = @($o -split "`r?`n" | Where-Object { $_ -match '^robocopy ' })
$ok48 = ($rsF[0] -eq 'set "RBC_SRC=!LOG_SRC_Q!"') -and ($l48.Count -eq 5) -and ($l48[0] -match '^robocopy "C:\\Orig en" "E:\\Dest" ') -and ($l48[4] -match '^robocopy "C:\\\." "E:\\Dest" /E /COPY:DAT ') -and ($l48[0] -match ' /E /COPYALL /B /DCOPY:DAT /XJ /R:1 ') -and ($l48[1] -match ' /E /COPY:DAT /DCOPY:DAT /XJ /R:1 ') -and ($l48[1] -notmatch ' /B ') -and ($l48[2] -match ' /COPY:DAT /DCOPY:T /XJ ') -and ($l48[2] -notmatch ' /B ') -and ($l48[3] -match '"f\.txt" /COPYALL /B /DCOPY:DAT /XJ ')
Report 'F-48' 'F-05/F-06: robocopy lleva /DCOPY:DAT /XJ siempre (DCOPY:T antes de Windows 8) y /B solo con el proceso elevado (carpeta y archivo); la raiz de unidad "C:" se pasa como "C:\."' $ok48 ($l48 -join ' | ')
# ---- F-49 F-05/F-06: lista SHA-256 del origen y comparacion con la copia ---------
# Bloque LITERAL de :ADQ_LOG_RBC_RUN (lista previa -> robocopy -> comparacion) con las
# rutinas literales :RBC_FLAGS/:RBC_SRC_LIST/:RBC_COMPARE y robocopy REAL (sin /B: sin
# elevar). :ACQUIRE es un stub que ejecuta la linea como el wrapper (cmd /d /s /c) y,
# tras robocopy, un gancho que altera la copia. Nombres con espacios & ( ) % ! ^ y un
# punto de union (debe quedar EXCLUIDO, como hace /XJ). Las rutas llegan por set /p.
$src49 = Join-Path $OutDir 'rbc49 orig & (x) %y% !z! ^w'; $dst49 = Join-Path $OutDir 'rbc49 dest & (x) %y% !z! ^w'
foreach ($p in $src49, $dst49) { if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force } }
New-Item -ItemType Directory -Force -Path (Join-Path $src49 'sub (1)'), $dst49 | Out-Null
[System.IO.File]::WriteAllText((Join-Path $src49 'a b&c.txt'), 'contenido a')
[System.IO.File]::WriteAllBytes((Join-Path $src49 'sub (1)\d!e%f^g.bin'), [byte[]](0..255))
[System.IO.File]::WriteAllText((Join-Path $src49 'sub (1)\vacio.txt'), '')
& cmd.exe /d /c ('mklink /J "' + (Join-Path $src49 'enlace') + '" "' + (Join-Path $src49 'sub (1)') + '"') | Out-Null
$hashPs = Join-Path $Root 'Sistema\lib\source_hash.ps1'
$rs49 = [array]::IndexOf($BatLines, ':ADQ_LOG_RBC_RUN'); $re49 = $rs49; while ($BatLines[$re49] -ne 'call :RBC_COMPARE') { $re49++ }
$ls49 = [array]::IndexOf($BatLines, ':RBC_SRC_LIST'); $le49 = [array]::IndexOf($BatLines, ':RCM_FAIL'); while ($BatLines[$le49] -notmatch '^exit /b') { $le49++ }
$acq49 = @(':ACQUIRE', 'set "_st_c="', '<"%~2" set /p "_st_c="', '"%COMSPEC%" /d /s /c "!_st_c!"', 'set "_st_el=!errorlevel!"', 'del /f /q "%~2" >nul 2>&1', 'if "%~1"=="Adquisicion_Logica_Robocopy" if defined AMB_T_HOOK powershell -NoProfile -ExecutionPolicy Bypass -File "%AMB_T_HOOK%"', 'exit /b !_st_el!', ':NEWGUID', 'set "%~1=%RANDOM%%RANDOM%"', 'exit /b 0')
$rt49 = $rf48 + @($BatLines[$ls49..$le49]) + $acq49
function Invoke-Rbc49([string]$name, [string]$logName, [string]$ps) {
    New-Item -ItemType Directory -Force -Path (Join-Path $dst49 $logName) | Out-Null
    $b = @(('set "PS_AVAILABLE=' + $ps + '"'), 'set "PS_VER=5"', 'set /p HASH_PS1=', 'set /p LOG_SRC_Q=', 'set /p LOG_DEST=', ('set "LOG_NAME=' + $logName + '"'), 'set "LOG_SRC_TYPE=FOLDER"', 'set "IS_ADMIN="', 'set "WIN_BUILD=26100"',
           'set "LOG_COPY_DEST=!LOG_DEST!\!LOG_NAME!"', 'set "RBC_LOG=!LOG_DEST!\!LOG_NAME!_robocopy.log"', 'call :RBC_FLAGS', 'call :NEWGUID ACQ_GUID', 'set "ACQ_CMD=!TEMP!\forensic_cmd_!ACQ_GUID!.tmp"') + $rsF + @($rlF) +
         @($BatLines[$rs49..$re49]) + @('echo ST=[!RBC_STATE!] ND=[!RBC_NDISC!] LISTA=[!RBC_SRCLIST_OK!] RBC=[!RBC_ERR!]')
    return (Invoke-Harness $name $b $rt49 ($hashPs + "`r`n" + $src49 + "`r`n" + $dst49 + "`r`n"))
}
$oA = Invoke-Rbc49 'h_rbc49a' 'ev1' '1'
$hook = Join-Path $OutDir 'hook49.ps1'
[System.IO.File]::WriteAllText($hook, ("[System.IO.File]::WriteAllText('" + (Join-Path $dst49 'ev2\a b&c.txt') + "', 'ALTERADO')`r`n[System.IO.File]::Delete('" + (Join-Path $dst49 'ev2\sub (1)\d!e%f^g.bin') + "')`r`n"), (New-Object System.Text.UTF8Encoding($true)))
$env:AMB_T_HOOK = $hook
$oB = Invoke-Rbc49 'h_rbc49b' 'ev2' '1'
$env:AMB_T_HOOK = $null
$oC = Invoke-Rbc49 'h_rbc49c' 'ev3' ''
$cmpA = Join-Path $dst49 'ev1_comparacion_sha256.txt'; $cmpB = Join-Path $dst49 'ev2_comparacion_sha256.txt'; $lstA = Join-Path $dst49 'ev1_origen_sha256.txt'
$tA = ''; if (Test-Path -LiteralPath $cmpA) { $tA = [System.IO.File]::ReadAllText($cmpA) }
$tB = ''; if (Test-Path -LiteralPath $cmpB) { $tB = [System.IO.File]::ReadAllText($cmpB) }
$tL = ''; if (Test-Path -LiteralPath $lstA) { $tL = [System.IO.File]::ReadAllText($lstA) }
$shaA = (Get-FileHash -LiteralPath (Join-Path $src49 'a b&c.txt') -Algorithm SHA256).Hash.ToLowerInvariant()
$okA49 = ($oA -match 'ST=\[COMPLETA\] ND=\[0\] LISTA=\[1\] RBC=\[0\]') -and $tA.Contains('COINCIDEN=3') -and $tA.Contains('EXCLUIDOS_XJ=1') -and $tL.Contains($shaA + "`t11`ta b&c.txt") -and $tL.Contains("`t256`tsub (1)\d!e%f^g.bin") -and $tL.Contains("EXCLUIDO`t-`tenlace") -and -not (Test-Path -LiteralPath (Join-Path $dst49 'ev1\enlace'))
$okB49 = ($oB -match 'ST=\[PARCIAL\] ND=\[2\] LISTA=\[1\] RBC=\[0\]') -and $tB.Contains('DISTINTOS=1') -and $tB.Contains('AUSENTES=1') -and $tB.Contains('  DISTINTO | a b&c.txt |') -and $tB.Contains('  AUSENTE | sub (1)\d!e%f^g.bin |')
$okC49 = ($oC -match 'ST=\[NOVERIF\] ND=\[N/D\] LISTA=\[\] RBC=\[0\]') -and -not (Test-Path -LiteralPath (Join-Path $dst49 'ev3_comparacion_sha256.txt'))
Report 'F-49' 'F-05/F-06: lista SHA-256 del origen antes de copiar; arbol identico = COMPLETA; un archivo alterado y otro ausente = PARCIAL con 2; sin PowerShell = NO VERIFICADA; nombres con & ( ) % ! ^ y espacios; punto de union excluido (/XJ)' ($okA49 -and $okB49 -and $okC49) ("identico={0} alterado={1} sin_ps={2} | {3} | {4} | {5}" -f $okA49, $okB49, $okC49, (($oA -split "`r?`n" | Where-Object { $_ -match '^ST=' }) -join ''), (($oB -split "`r?`n" | Where-Object { $_ -match '^ST=' }) -join ''), (($oC -split "`r?`n" | Where-Object { $_ -match '^ST=' }) -join ''))
# ---- F-50 F-11/S-04: relectura del origen tras la imagen -------------------------
# :ADQ_SRC_REREAD LITERAL con un "origen" sintetico (archivo de 3 MiB + 123 bytes, no un
# disco). El testigo lo escribe :CHECK_ADQ y se prueba en F-63. dd estatico: igual / distinto; dd vivo: no
# verificable; dc3dd y ewfacquire: hash del log de la herramienta (S-04) igual, y
# dc3dd rechazado con N.
$d50 = Join-Path $OutDir 'dd50 (x) & y'
if (Test-Path -LiteralPath $d50) { Remove-Item -LiteralPath $d50 -Recurse -Force }
New-Item -ItemType Directory -Force -Path $d50 | Out-Null
$src50 = Join-Path $d50 'origen sintetico.bin'
$rnd = New-Object byte[] (3145728 + 123); (New-Object System.Random 50).NextBytes($rnd)
[System.IO.File]::WriteAllBytes($src50, $rnd)
$sha50 = (Get-FileHash -LiteralPath $src50 -Algorithm SHA256).Hash.ToLowerInvariant()
[System.IO.File]::WriteAllBytes((Join-Path $d50 'iguala.dd'), $rnd)
$rnd2 = [byte[]]$rnd.Clone(); $rnd2[2000000] = [byte](($rnd2[2000000] + 1) % 256)
[System.IO.File]::WriteAllBytes((Join-Path $d50 'distinta.dd'), $rnd2)
[System.IO.File]::WriteAllBytes((Join-Path $d50 'viva.dd'), $rnd)
[System.IO.File]::WriteAllBytes((Join-Path $d50 'dc3.dd'), $rnd); [System.IO.File]::WriteAllText((Join-Path $d50 'dc3.log'), "dc3dd 7.2.646 started`r`n   $sha50 (sha256)`r`n")
[System.IO.File]::WriteAllBytes((Join-Path $d50 'dc3n.dd'), $rnd); [System.IO.File]::WriteAllText((Join-Path $d50 'dc3n.log'), "   $sha50 (sha256)`r`n")
[System.IO.File]::WriteAllBytes((Join-Path $d50 'ewf.E01'), [byte[]](1..64)); [System.IO.File]::WriteAllText((Join-Path $d50 'ewf_ewfacquire.log'), "MD5 hash calculated over data:`t`t2087d5d6dec16478f2aea8afc94b10f8`r`nSHA256 hash calculated over data:`t$($sha50.ToUpper())`r`n")
$asr = @($BatLines[([array]::IndexOf($BatLines, ':ADQ_SRC_REREAD'))..([array]::IndexOf($BatLines, ':ASR_END') + 1)])
$rt50 = $asr + $acq49 + @(':UTCNOW', 'set "%~1=20261220_000000Z"', 'exit /b 0')
$cases50 = @(@{ n = 'IGUAL'; img = 'iguala'; tool = 'dd'; live = '0'; ext = '.dd'; inp = ''; want = 'RES=\[COINCIDE\] HM=\[\]' },
             @{ n = 'DISTINTA'; img = 'distinta'; tool = 'dd'; live = '0'; ext = '.dd'; inp = ''; want = 'RES=\[DISTINTO\] HM=\[PARCIAL\]' },
             @{ n = 'VIVA'; img = 'viva'; tool = 'dd'; live = '1'; ext = '.dd'; inp = ''; want = 'RES=\[VIVO\] HM=\[NOVERIF\]' },
             @{ n = 'DC3DD'; img = 'dc3'; tool = 'dc3dd'; live = '0'; ext = '.dd'; inp = "`r`n"; want = 'RES=\[COINCIDE\] HM=\[\]' },
             @{ n = 'DC3DD_N'; img = 'dc3n'; tool = 'dc3dd'; live = '0'; ext = '.dd'; inp = "N`r`n"; want = 'RES=\[OMITIDA\] HM=\[\]' },
             @{ n = 'EWF'; img = 'ewf'; tool = 'ewf'; live = '0'; ext = '.E01'; inp = "`r`n"; want = 'RES=\[COINCIDE\] HM=\[\]' })
$res50 = @(); $ok50 = $true
foreach ($c in $cases50) {
    $b = @('set "PS_AVAILABLE=1"', 'set "PS_VER=5"', 'set /p HASH_PS1=', 'set /p DRV_PATH=', 'set /p DEST=', ('set "IMG_NAME=' + $c.img + '"'), ('set "ADQ_TOOL=' + $c.tool + '"'), ('set "ADQ_SRC_LIVE=' + $c.live + '"'), 'set "ADQ_SRC_STATE_TXT=prueba sintetica"', 'set "ADQ_EL=0"', 'set "SRC_SIZE=3145851"',
           ('set "_cac_img=!DEST!\!IMG_NAME!' + $c.ext + '"'), 'set "EWF_LOG=!DEST!\!IMG_NAME!_ewfacquire.log"', 'set "_CAC_HMODE="', 'call :ADQ_SRC_REREAD', 'echo RES=[!_ASR_RES!] HM=[!_CAC_HMODE!]')
    $o = Invoke-Harness ('h_asr_' + $c.n) $b $rt50 ($hashPs + "`r`n" + $src50 + "`r`n" + $d50 + "`r`n" + $c.inp)
    $rep = Join-Path $d50 ($c.img + '_RELECTURA_ORIGEN.txt'); $rt = ''; if (Test-Path -LiteralPath $rep) { $rt = [System.IO.File]::ReadAllText($rep) }
    $hit = ($o -match $c.want)
    if ($c.n -eq 'IGUAL') { $hit = $hit -and $rt.Contains('ESTADO=COINCIDE') -and $rt.Contains('SHA256_ORIGEN=' + $sha50) -and $rt.Contains('SHA256_IMAGEN=' + $sha50) -and $rt.Contains('BYTES_ORIGEN=3145851') }
    if ($c.n -eq 'DISTINTA') { $hit = $hit -and $rt.Contains('ESTADO=DISTINTO') }
    if ($c.n -eq 'VIVA') { $hit = $hit -and ($rt -eq '') -and ($o -match 'TRANSFERENCIA NO VERIFICABLE') }
    if ($c.n -eq 'DC3DD' -or $c.n -eq 'EWF') { $hit = $hit -and $rt.Contains('REFERENCIA=SHA256:' + $sha50) }
    if ($c.n -eq 'DC3DD_N') { $hit = $hit -and ($rt -eq '') }
    $res50 += ('{0}:{1}' -f $c.n, $hit); $ok50 = $ok50 -and $hit
}
Remove-Item -LiteralPath $d50 -Recurse -Force -ErrorAction SilentlyContinue
Report 'F-50' 'F-11/S-04: relectura del origen (sintetico): dd igual = COINCIDE; distinto = PARCIAL; vivo = transferencia no verificable (NOVERIF); dc3dd/ewfacquire contra el hash de su log; N = omitida' $ok50 ($res50 -join ' ')
# ---- F-51 cerrojo de sellado entre sistemas (archivo Forensic_Seals.lock) --------
$d51 = Join-Path $OutDir 'sello cerrojo (x) & y'; if (Test-Path -LiteralPath $d51) { Remove-Item -LiteralPath $d51 -Recurse -Force }
New-Item -ItemType Directory -Force -Path $d51 | Out-Null
$g51 = Join-Path $d51 'diario.log'; [System.IO.File]::WriteAllText($g51, "a`r`n")
$sf51 = Join-Path $d51 'Forensic_Seals.jsonl'; $lk51 = Join-Path $d51 'Forensic_Seals.lock'
# (a) cerrojo vigente de otro sistema: rc 1, sin sello y el cerrojo ajeno intacto.
$lc51 = 'linux|otro-equipo|4242|' + [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ')
[System.IO.File]::WriteAllText($lk51, $lc51 + "`n", (New-Object System.Text.ASCIIEncoding))
$ra51 = Invoke-Seal $d51 $g51 '700'
$okA51 = ($ra51.rc -eq 1) -and -not (Test-Path -LiteralPath $sf51) -and ($ra51.out -eq '') -and (Test-Path -LiteralPath $lk51) -and ([System.IO.File]::ReadAllText($lk51).Trim() -eq $lc51)
# (b) cerrojo caducado (LastWriteTime 10 min atras): se anota, se elimina y se sella.
(Get-Item -LiteralPath $lk51).LastWriteTimeUtc = [DateTime]::UtcNow.AddMinutes(-10)
$rb51 = Invoke-Seal $d51 $g51 '3000'
$s51 = ''; if (Test-Path -LiteralPath $sf51) { $s51 = [System.IO.File]::ReadAllText($sf51) }
$okB51 = ($rb51.rc -eq 0) -and ($rb51.out -match '^1 [0-9a-f]{64}$') -and -not (Test-Path -LiteralPath $lk51) -and $s51.Contains('CADUCADO') -and $s51.Contains('linux|otro-equipo|4242') -and ($rb51.err -match 'CADUCADO')
# (c) sello normal: el cerrojo no queda en disco y la cadena verifica.
$rc51 = Invoke-Seal $d51 $g51 ''
$v51 = Seal-Verify $d51
$okC51 = ($rc51.rc -eq 0) -and ($rc51.out -match '^2 [0-9a-f]{64}$') -and -not (Test-Path -LiteralPath $lk51) -and ($v51.rc -eq 0)
Remove-Item -LiteralPath $d51 -Recurse -Force -ErrorAction SilentlyContinue
Report 'F-51' 'Cerrojo de sellado entre sistemas: lock vigente = rc 1 sin sello (lock ajeno intacto); lock caducado (10 min) = anotado en el sello, eliminado y sello escrito; tras un sello normal no queda lock; la cadena verifica' ($okA51 -and $okB51 -and $okC51) ("vigente: rc={0} sello={1}; caducado: rc={2} lock={3}; normal: rc={4} lock={5} verify={6}" -f $ra51.rc, (Test-Path -LiteralPath $sf51), $rb51.rc, (Test-Path -LiteralPath $lk51), $rc51.rc, (Test-Path -LiteralPath $lk51), $v51.rc)
# ---- F-52 D-12: VMState por CLAVE, no por findstr "^VMState=" ---------------
# :VBOX_GET_VMSTATE LITERAL contra un VBoxManage FALSO (.cmd) que imprime VMState= y
# VMStateChangeTime= (lo que hace el real). Antes ganaba la fecha y la VM nunca era
# adquirible. Ademas: ninguna linea for /f del .bat filtra con findstr "^..." (barrido).
$d52 = Join-Path $OutDir 'vbox52 (x) & y'; New-Item -ItemType Directory -Force -Path $d52 | Out-Null
$fk52 = Join-Path $d52 'VBoxManage falso.cmd'
[System.IO.File]::WriteAllText($fk52, ("@echo off`r`necho name=`"VM x`"`r`necho VMState=`"poweroff`"`r`necho VMStateChangeTime=`"2026-12-13T16:04:59.000000000`"`r`necho CfgFile=`"C:\\VMs\\x\\x.vbox`"`r`nexit /b 0`r`n"))
$env:AMB_T_VB = $fk52
$o = Invoke-Harness 'h_vmstate52' @('set "VBOX_EXE=%AMB_T_VB%"', 'call :VBOX_GET_VMSTATE "u-1"', 'echo ST=[!VBOX_VMSTATE!]') (Get-Routine 'VBOX_GET_VMSTATE' 1)
$env:AMB_T_VB = $null
$caret52 = @($BatLines | Where-Object { $_ -match '^\s*for /f' -and $_ -match 'findstr[^`'')]*"\^' })
$ok52 = ($o -match 'ST=\[poweroff\]') -and ($caret52.Count -eq 0)
Report 'F-52' 'D-12: VMState se toma por la clave exacta (VMStateChangeTime= ya no gana); ningun for /f del .bat filtra con findstr "^..."' $ok52 ("{0} | for/f con findstr ""^"": {1}" -f (($o -split "`r?`n" | Where-Object { $_ -match '^ST=' }) -join ''), $caret52.Count)
# ---- F-53 D-16: findstr sobre informes con nombre NO ASCII (CP 65001) --------
# Lineas LITERALES de :HASH_EVIDENCE que comprueban el informe y cuentan sus hashes,
# sobre "rep_Ñandú & (x).txt" con chcp 65001. Control: la forma antigua (archivo como
# argumento de findstr) no lo abre en este sistema. Barrido: ningun findstr del .bat
# recibe ya un archivo "!variable!" como argumento.
$rp53 = Join-Path $OutDir ("rep_" + [char]0xD1 + "and" + [char]0xFA + " & (x).txt")
[System.IO.File]::WriteAllText($rp53, "# cabecera`r`nSHA-256           : 0a1b2c`r`nSHA-256           : 3d4e5f`r`n", (New-Object System.Text.ASCIIEncoding))
$ix53 = -1; for ($i = 0; $i -lt $BatLines.Count; $i++) { if ($BatLines[$i] -eq 'if not exist "!_he_report!" goto HE_HMF_NOHASH') { $ix53 = $i; break } }
$cn53 = @($BatLines | Where-Object { $_ -match '^<"!_he_report!" findstr .* > "!_he_ch!"' })[0]
$env:AMB_T_REP = $rp53
$b53 = @('chcp 65001 >nul', 'set "_he_report=%AMB_T_REP%"', 'set "_he_lbl1=SHA-256"', 'set "_he_lbl2="', 'findstr /r /c:"!_he_lbl1! *: *[0-9a-fA-F]" "!_he_report!" >nul 2>&1', 'echo VIEJO=[!errorlevel!]', 'set "_he_ch=%TEMP%\amb53_%RANDOM%.txt"', $cn53, 'set "_n=0"', 'for /f "usebackq delims=" %%L in ("!_he_ch!") do set /a _n+=1', 'del "!_he_ch!" >nul 2>&1', 'echo N=[!_n!]') + @($BatLines[$ix53..($ix53 + 4)]) + @('goto HE_HMF_DECLARE', ':HE_HMF_NOHASH', 'echo R=[SIN_HASH]', 'exit /b 0', ':HE_HMF_DECLARE', 'echo R=[DECLARADO]', 'exit /b 0')
$o = Invoke-Harness 'h_nonascii53' $b53 @()
$env:AMB_T_REP = $null
$left53 = @($BatLines | Where-Object { $_ -notmatch '^\s*(::|rem\s)' -and $_ -match 'findstr [^<|]*"[^"]*" "![A-Za-z_]+!"' })
$ok53 = ($ix53 -ge 0) -and ($o -match 'R=\[DECLARADO\]') -and ($o -match 'N=\[2\]') -and ($left53.Count -eq 0)
Remove-Item -LiteralPath $rp53 -Force -ErrorAction SilentlyContinue
Report 'F-53' 'D-16: el informe "rep_Nandu & (x).txt" (con tilde y ene) se lee por stdin con CP 65001: hash declarado y 2 lineas contadas; ningun findstr recibe un archivo como argumento' $ok53 ("{0} (control forma antigua: {1}); findstr con archivo-argumento restantes: {2}" -f (($o -split "`r?`n" | Where-Object { $_ -match '^(R|N)=' }) -join ' '), (($o -split "`r?`n" | Where-Object { $_ -match '^VIEJO=' }) -join ''), $left53.Count)
# ---- F-54 7: adb pull con codigo 0 y "0 files pulled" -----------------------
# Bloque LITERAL de :ADB_NAV_DO_ACQ desde :ACQUIRE hasta el asiento "Artefacto ADB
# adquirido" y las rutinas literales :ADB_PULL_*; :ACQUIRE es un stub que imita a adb:
# vacio (crea carpetas vacias, codigo 0), ok (1 archivo, codigo 0), parcial (1 archivo,
# codigo 1) y error (nada, codigo 1).
$ia54 = -1; for ($i = 0; $i -lt $BatLines.Count; $i++) { if ($BatLines[$i] -eq 'call :ACQUIRE "ADB_Pull_Logico" "!ACQ_CMD!"') { $ia54 = $i; break } }
$ib54 = $ia54; while ($ib54 -lt $BatLines.Count -and $BatLines[$ib54] -notmatch '^call :LOG_EVENT "Artefacto ADB adquirido') { $ib54++ }
$pa54 = [array]::IndexOf($BatLines, ':ADB_PULL_NONZERO'); $pb54 = [array]::IndexOf($BatLines, ':ADB_NAV_DO_ACQ')
# La comparacion con la lista del telefono se prueba en F-75; aqui responde que no falta nada.
$pc54 = [array]::IndexOf($BatLines, ':ADB_CONTRASTE'); $pd54 = [array]::IndexOf($BatLines, ':ART_CONTAR')
$lit54 = if ($pc54 -gt $pa54) { @($BatLines[$pa54..($pc54 - 1)]) + @(':ADB_CONTRASTE', 'set "_adb_falta="', 'set "_adb_duda="', 'exit /b 0') + @($BatLines[$pd54..($pb54 - 1)]) } else { @($BatLines[$pa54..($pb54 - 1)]) }
$acq54 = @(':ACQUIRE', 'set "ACQ_LAST_RAWRC=0"', 'if "%AMB_T_MODE%"=="vacio" mkdir "!adb_acq_dest!\data\misc" >nul 2>&1', 'if "%AMB_T_MODE%"=="ok" mkdir "!adb_acq_dest!" >nul 2>&1', 'if "%AMB_T_MODE%"=="ok" >"!adb_acq_dest!\f.txt" echo hola', 'if "%AMB_T_MODE%"=="parcial" mkdir "!adb_acq_dest!" >nul 2>&1', 'if "%AMB_T_MODE%"=="parcial" >"!adb_acq_dest!\g.txt" echo hola', 'if "%AMB_T_MODE%"=="parcial" set "ACQ_LAST_RAWRC=1"', 'if "%AMB_T_MODE%"=="parcial" exit /b 1', 'if "%AMB_T_MODE%"=="error" set "ACQ_LAST_RAWRC=1"', 'if "%AMB_T_MODE%"=="error" exit /b 1', 'exit /b 0',
    ':HASH_EVIDENCE', 'echo HASH=[%~1][%~5][%~6]', 'exit /b 0', ':ADB_NAV_BROWSE', 'echo FIN=[NAVEGADOR]', 'exit /b 0')
$res54 = @{}
foreach ($m in 'vacio', 'ok', 'parcial', 'error') {
    $dd = Join-Path $OutDir ('adb54 ' + $m + ' (x) & y'); if (Test-Path -LiteralPath $dd) { Remove-Item -LiteralPath $dd -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $dd | Out-Null
    $env:AMB_T_MODE = $m; $env:AMB_T_ADB = Join-Path $dd 'data'
    $hl = Join-Path $OutDir 'harness_log.txt'; $l0 = 0; if (Test-Path -LiteralPath $hl) { $l0 = @([System.IO.File]::ReadAllLines($hl)).Count }
    $b54 = @('set "adb_acq_dest=%AMB_T_ADB%"', 'set "adb_pull_src=/data"') + @($BatLines[$ia54..$ib54]) + @('echo FIN=[ADQUIRIDO]')
    $o = Invoke-Harness ('h_adb54_' + $m) $b54 ($acq54 + $lit54) ("`r`n" * 5)
    $lg = ''; if (Test-Path -LiteralPath $hl) { $lg = (@([System.IO.File]::ReadAllLines($hl)) | Select-Object -Skip $l0) -join ' | ' }
    $res54[$m] = @{ o = $o; log = $lg; exists = (Test-Path -LiteralPath $env:AMB_T_ADB) }
    Remove-Item -LiteralPath $dd -Recurse -Force -ErrorAction SilentlyContinue
}
$env:AMB_T_MODE = $null; $env:AMB_T_ADB = $null
$v = $res54['vacio']; $okV = ($v.o -match 'NO copio ningun archivo') -and ($v.o -notmatch 'Adquirido') -and ($v.o -notmatch 'HASH=') -and ($v.o -match 'FIN=\[NAVEGADOR\]') -and ($v.log -match '0 archivos copiados') -and ($v.log -notmatch 'Artefacto ADB adquirido') -and (-not $v.exists)
$k = $res54['ok']; $okK = ($k.o -match 'Adquirido') -and ($k.log -match 'Artefacto ADB adquirido') -and ($k.o -match 'FIN=\[ADQUIRIDO\]')
$p = $res54['parcial']; $okP = ($p.o -match 'copia PARCIAL') -and ($p.o -match 'HASH=\[FOLDER\]\[ADB_Logico_PARCIAL\]\[PARCIAL\]') -and ($p.log -notmatch 'Artefacto ADB adquirido') -and $p.exists
$e = $res54['error']; $okE = ($e.o -match 'Error al extraer') -and ($e.o -notmatch 'HASH=') -and ($e.log -match 'ADB pull fallo')
Report 'F-54' '7: adb pull con codigo 0 y 0 archivos = AVISO (sin "Adquirido", sin hash, carpetas vacias retiradas); con archivos = adquirido; codigo 1 con archivos = PARCIAL hasheado; codigo 1 sin nada = error' ($okV -and $okK -and $okP -and $okE) ("vacio={0} ok={1} parcial={2} error={3}" -f $okV, $okK, $okP, $okE)
# ---- F-55 O-1: codigo REAL de robocopy en el registro -----------------------
# :ACQUIRE, :ACQUIRE_NO_PS, :ACQ_RBC_PREP y :ACQ_RC_MAP LITERALES con el wrapper REAL
# y robocopy REAL (sin /B); LOG_CMD/ACQ_JOURNAL son stubs que imprimen lo que reciben.
# a) copia con archivos -> real 1, normalizado 0; b) origen inexistente -> real 16,
# normalizado 1; c) igual que (a) por la via degradada (sin PowerShell); d) un comando
# que no es robocopy no se reinterpreta (real 3 -> 1).
$s55 = Join-Path $OutDir 'rbc55src'; $m55 = Join-Path $OutDir 'rbc55falta'
New-Item -ItemType Directory -Force -Path $s55 | Out-Null; [System.IO.File]::WriteAllText((Join-Path $s55 'a.txt'), 'uno')
$st55 = @(':TOOL_INVENTORY_ONCE', 'exit /b 0', ':UTCNOW', 'set "%~1=2026-01-01T00:00:00Z"', 'exit /b 0', ':UTCNOW_SEGS', 'set "%~1=0"', 'exit /b 0', ':LOG_CMD', 'echo LC=[%~3] RAW=[!LOG_CMD_RAWRC!] OKMAX=[!ACQ_RC_OKMAX!] CMD=[!_acq_cmd_str!]', 'set "LOG_CMD_RAWRC="', 'exit /b 0', ':ACQ_JOURNAL', 'echo AJ=[!ACQ_EL!] LR=[!ACQ_LAST_RAWRC!]', 'exit /b 0', ':JOURNAL_SEAL', 'exit /b 0')
$rt55 = (Get-Routine 'ACQUIRE' 1) + (Get-Routine 'ACQ_CMD_LARGO' 5) + (Get-Routine 'ACQUIRE_NO_PS' 1) + (Get-Routine 'ACQ_RBC_PREP' 1) + (Get-Routine 'ACQ_RC_MAP' 1) + $st55
$env:AMB_T_WR = Join-Path $Root 'Sistema\lib\forensic_wrapper.ps1'; $env:AMB_T_S = $s55; $env:AMB_T_M = $m55; $env:AMB_T_D = $OutDir
$r55 = @{}
foreach ($c in @(@('a', '1', 'robocopy "%AMB_T_S%" "%AMB_T_D%\rbc55a" /E /R:0 /W:0 /NP ^& if errorlevel 8 (exit 1) else (exit 0)'), @('b', '1', 'robocopy "%AMB_T_M%" "%AMB_T_D%\rbc55b" /E /R:0 /W:0 /NP ^& if errorlevel 8 (exit 1) else (exit 0)'), @('c', '', 'robocopy "%AMB_T_S%" "%AMB_T_D%\rbc55c" /E /R:0 /W:0 /NP ^& if errorlevel 8 (exit 1) else (exit 0)'), @('d', '1', 'cmd /d /c exit 3'))) {
    $b55 = @(('set "PS_AVAILABLE=' + $c[1] + '"'), 'set "PS_VER=5"', 'set "WRAPPER_PS1=%AMB_T_WR%"', 'set "CP_ACTIVE="', 'set "ACQ_NOPS_WARNED=1"', 'set "ACQ_CMD=%TEMP%\amb55_%RANDOM%%RANDOM%.tmp"', ('>"!ACQ_CMD!" echo ' + $c[2]), 'call :ACQUIRE "Prueba_O1" "!ACQ_CMD!"', 'echo RET=[!errorlevel!]')
    $r55[$c[0]] = Invoke-Harness ('h_rbc55' + $c[0]) $b55 $rt55
}
$env:AMB_T_WR = $null; $env:AMB_T_S = $null; $env:AMB_T_M = $null; $env:AMB_T_D = $null
$okA55 = ($r55['a'] -match 'LC=\[0\] RAW=\[1\] OKMAX=\[7\] CMD=\[robocopy [^\]]*/NP\]') -and ($r55['a'] -match 'AJ=\[0\] LR=\[1\]') -and ($r55['a'] -match 'RET=\[0\]') -and ($r55['a'] -notmatch 'CMD=\[[^\]]*errorlevel 8')
$okB55 = ($r55['b'] -match 'LC=\[1\] RAW=\[16\] OKMAX=\[7\]') -and ($r55['b'] -match 'AJ=\[1\] LR=\[16\]') -and ($r55['b'] -match 'RET=\[1\]')
$okC55 = ($r55['c'] -match 'LC=\[0\] RAW=\[1\] OKMAX=\[7\]') -and ($r55['c'] -match 'RET=\[0\]')
$okD55 = ($r55['d'] -match 'LC=\[1\] RAW=\[3\] OKMAX=\[\]') -and ($r55['d'] -match 'RET=\[1\]')
foreach ($x in 'rbc55src', 'rbc55a', 'rbc55c') { Remove-Item -LiteralPath (Join-Path $OutDir $x) -Recurse -Force -ErrorAction SilentlyContinue }
Report 'F-55' 'O-1: robocopy por :ACQUIRE con el wrapper real: el codigo REAL (1 / 16) llega a Forensic_Commands.log y al diario, normalizado a 0 / 1; tambien por la via sin PowerShell; otra herramienta no se reinterpreta' ($okA55 -and $okB55 -and $okC55 -and $okD55) ("a={0} b={1} c={2} d={3} | {4}" -f $okA55, $okB55, $okC55, $okD55, (($r55['b'] -split "`r?`n" | Where-Object { $_ -match '^(LC|RET)=' }) -join ' '))
# ---- F-56 D-13: el marcador de elevacion sobrevive al relanzamiento ----------
# a) launch_noctrlc.ps1 REAL con un .bat espia: con AMB_ELEV_TRIED=1 el hijo recibe
#    /ELEVADO; sin la variable, nada. b) Bloque LITERAL de elevacion del .bat con la
#    linea de Start-Process -Verb RunAs SUSTITUIDA por un eco (nunca se pide UAC) y las
#    dos sondas de administrador neutralizadas (simula una sesion SIN elevar aunque las
#    pruebas corran elevadas): con AMB_ELEV_TRIED heredado no se intenta elevar.
$sp56 = Join-Path $OutDir 'espia56 (x) & y.bat'; $ar56 = Join-Path $OutDir 'espia56_arg.txt'
[System.IO.File]::WriteAllText($sp56, ("@echo off`r`n>`"" + $ar56 + "`" echo ARG=[%~1]`r`n"))
$ln56 = Join-Path $Root 'Sistema\lib\launch_noctrlc.ps1'; $g56 = @{}
foreach ($v in '1', '') {
    if (Test-Path -LiteralPath $ar56) { Remove-Item -LiteralPath $ar56 -Force }
    $env:AMB_ELEV_TRIED = $v; if ($v -eq '') { $env:AMB_ELEV_TRIED = $null }
    & powershell -NoProfile -ExecutionPolicy Bypass -File $ln56 -Bat $sp56 | Out-Null
    $g56[$v] = ''; if (Test-Path -LiteralPath $ar56) { $g56[$v] = [System.IO.File]::ReadAllText($ar56).Trim() }
}
$env:AMB_ELEV_TRIED = $null
$okA56 = ($g56['1'] -eq 'ARG=[/ELEVADO]') -and ($g56[''] -eq 'ARG=[]')
$e0 = [array]::IndexOf($BatLines, 'set "_ELEV_TRIED="'); $e1 = $e0; while ($e1 -lt $BatLines.Count -and $BatLines[$e1] -notmatch '^:: --- Configuraci') { $e1++ }
$blk56 = @($BatLines[$e0..($e1 - 1)] | ForEach-Object { if ($_ -match '^\s*powershell\b.*Start-Process') { '        echo UAC_PEDIDO_STUB' } elseif ($_ -match '^net session|^if not defined _ADM reg query') { 'rem sonda de administrador neutralizada por la prueba' } else { $_ } })
$nprobe56 = @($blk56 | Where-Object { $_ -eq 'rem sonda de administrador neutralizada por la prueba' }).Count
if (($nprobe56 -ne 2) -or (@($blk56 | Where-Object { $_ -notmatch '^\s*(rem\s|::)' -and $_ -match 'RunAs|Start-Process' }).Count -gt 0)) {
    Report 'F-56' 'D-13: marcador de elevacion' $null 'bloque de elevacion no aislable: no se ejecuta (nunca se pide UAC desde las pruebas)'
} else {
    $st56 = @(':WAIT', 'exit /b 0')
    $env:AMB_ELEV_TRIED = '1'
    $oB = Invoke-Harness 'h_elev56b' ($blk56 + @('echo SIGUE=[!_ELEV_TRIED!][!AMB_ELEV_TRIED!]')) $st56 ("`r`n" * 3)
    $env:AMB_ELEV_TRIED = $null
    $oC = Invoke-Harness 'h_elev56c' ($blk56 + @('echo SIGUE=[!_ELEV_TRIED!][!AMB_ELEV_TRIED!]')) $st56 ("`r`n" * 3)
    $okB56 = ($oB -notmatch 'UAC_PEDIDO_STUB') -and ($oB -match 'SIGUE=\[1\]\[1\]')
    $okC56 = ($oC -match 'UAC_PEDIDO_STUB')
    Report 'F-56' 'D-13: launch_noctrlc pasa /ELEVADO cuando ya se pidio elevacion; el .bat hijo con AMB_ELEV_TRIED heredado no vuelve a intentar elevar (sin el, si lo intentaria; RunAs sustituido por un eco)' ($okA56 -and $okB56 -and $okC56) ("lanzador con/sin marcador: [{0}] [{1}]; bloque con marcador={2} sin marcador intenta={3}" -f $g56['1'], $g56[''], $okB56, $okC56)
}
Remove-Item -LiteralPath $sp56, $ar56 -Force -ErrorAction SilentlyContinue
# ---- F-57 5: clon completo, la cadena de padres del disco se recorre ---------
# :VBOX_COPY_EXTERNAL_MEDIA y sus rutinas LITERALES contra un VBoxManage FALSO: el
# disco adjunto es el diferencial 2, su padre el diferencial 1 (en Snapshots, dentro de
# la carpeta) y el abuelo el base, FUERA de la carpeta: el base debe copiarse.
$v57 = Join-Path $OutDir 'vm57 carpeta'; $b57 = Join-Path $OutDir 'discos57\base57.vdi'; $ev57 = Join-Path $OutDir 'ev57 (x)'
New-Item -ItemType Directory -Force -Path (Join-Path $v57 'Snapshots'), (Split-Path $b57), $ev57 | Out-Null
[System.IO.File]::WriteAllText($b57, 'BASE'); [System.IO.File]::WriteAllText((Join-Path $v57 'Snapshots\{d1}.vdi'), 'D1'); [System.IO.File]::WriteAllText((Join-Path $v57 'Snapshots\{d2}.vdi'), 'D2')
$fk57 = Join-Path $OutDir 'VBoxManage57.cmd'
$fkt = "@echo off`r`nif /i `"%~1`"==`"list`" goto L`r`necho name=`"vm57`"`r`necho `"SATA-ImageUUID-0-0`"=`"d2`"`r`nexit /b 0`r`n:L`r`n" +
       "echo UUID:           b0`r`necho Parent UUID:    base`r`necho Location:       %AMB_T_B%`r`necho Storage format: VDI`r`necho.`r`n" +
       "echo UUID:           d1`r`necho Parent UUID:    b0`r`necho Location:       %AMB_T_V%\Snapshots\{d1}.vdi`r`necho Storage format: VDI`r`necho.`r`n" +
       "echo UUID:           d2`r`necho Parent UUID:    d1`r`necho Location:       %AMB_T_V%\Snapshots\{d2}.vdi`r`necho Storage format: VDI`r`nexit /b 0`r`n"
[System.IO.File]::WriteAllText($fk57, $fkt)
$env:AMB_T_B = $b57; $env:AMB_T_V = $v57; $env:AMB_T_E = $ev57; $env:AMB_T_VB = $fk57
function Tramo57([string]$a, [string]$b) { return $BatLines[([array]::IndexOf($BatLines, ":$a"))..([array]::IndexOf($BatLines, ":$b") - 1)] }
$rt57 = (Get-Routine 'VBOX_COPY_EXTERNAL_MEDIA' 1) + @(Tramo57 'VBOX_CHECK_EXTERNAL' 'STRLEN_STR') + (Get-Routine 'STRLEN_STR' 1) + (Get-Routine 'HDRLEN' 1) + @(Tramo57 'VBOX_LOAD_HDDS' 'VBOX_CLOSEMEDIUM') + @(Tramo57 'VBOX_HDD_PUSH' 'ASK_VMWARE_SNAPSHOT_MODE') + (Get-Routine 'CLON_COPIAR_EXT' 2) + (Get-Routine 'MARK_PARTIAL' 3) + $acq49 +
        @(':ENSURE_DIR', 'mkdir "%~1" >nul 2>&1', 'set "_ED_OK=1"', 'exit /b 0', ':HASH_EVIDENCE', 'echo HASH=[%~2][%~3]', 'exit /b 0', ':ROBOCOPY_MISSING', ':ACQ_VER', ':TOOL_VER_ONCE', ':WAIT', 'exit /b 0')
$hl = Join-Path $OutDir 'harness_log.txt'; $l0 = 0; if (Test-Path -LiteralPath $hl) { $l0 = @([System.IO.File]::ReadAllLines($hl)).Count }
$o = Invoke-Harness 'h_chain57' @('set "VBOX_EXE=%AMB_T_VB%"', 'set "VBC_UUID=vm57"', 'set "VBC_VMFOLDER=%AMB_T_V%"', 'set "VBC_EVIDENCE=%AMB_T_E%"', 'call :VBOX_COPY_EXTERNAL_MEDIA', 'echo N=[!_vbcx_n!]') $rt57
$lg57 = ''; if (Test-Path -LiteralPath $hl) { $lg57 = (@([System.IO.File]::ReadAllLines($hl)) | Select-Object -Skip $l0) -join ' | ' }
$mf57 = ''; $mp = Join-Path $ev57 'Discos_Externos_MANIFIESTO.txt'; if (Test-Path -LiteralPath $mp) { $mf57 = [System.IO.File]::ReadAllText($mp) }
$cp57 = Join-Path $ev57 'Discos_Externos\1\base57.vdi'; $cpe57 = Test-Path -LiteralPath $cp57
$ok57 = ($o -match 'N=\[1\]') -and (Test-Path -LiteralPath $cp57) -and ($mf57.Contains($b57)) -and ($lg57 -match 'ancestro n\.1 .*DENTRO') -and ($lg57 -match 'ancestro n\.2 .*FUERA') -and ($o -match 'HASH=\[') -and @(Get-ChildItem -LiteralPath (Join-Path $ev57 'Discos_Externos') -Recurse -Filter '{d1}.vdi').Count -eq 0
# Cadena rota: el base no figura en el inventario de VirtualBox -> clon INCOMPLETO, dicho en
# pantalla y en el diario, y nunca "todos los medios estan bajo su propia carpeta".
[System.IO.File]::WriteAllText($fk57, ($fkt -replace 'UUID:           b0', 'UUID:           zz'))
$ev57b = Join-Path $OutDir 'ev57b'; New-Item -ItemType Directory -Force -Path $ev57b | Out-Null; $env:AMB_T_E = $ev57b
$l0 = @([System.IO.File]::ReadAllLines($hl)).Count
$ob = Invoke-Harness 'h_chain57b' @('set "VBOX_EXE=%AMB_T_VB%"', 'set "VBC_UUID=vm57"', 'set "VBC_VMFOLDER=%AMB_T_V%"', 'set "VBC_EVIDENCE=%AMB_T_E%"', 'call :VBOX_COPY_EXTERNAL_MEDIA', 'echo N=[!_vbcx_n!] INC=[!_vbcx_inc!]') $rt57
$lb57 = (@([System.IO.File]::ReadAllLines($hl)) | Select-Object -Skip $l0) -join ' | '
$okb57 = ($ob -match 'N=\[0\] INC=\[1\]') -and ($ob -match 'Clon INCOMPLETO') -and ($lb57 -match 'ancestro n\.2 .*no figura en el inventario') -and ($lb57 -notmatch 'todos los medios')
$ok57 = $ok57 -and $okb57
$env:AMB_T_B = $null; $env:AMB_T_V = $null; $env:AMB_T_E = $null; $env:AMB_T_VB = $null
Remove-Item -LiteralPath $ev57b -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath $v57, (Split-Path $b57), $ev57, $fk57 -Recurse -Force -ErrorAction SilentlyContinue
Report 'F-57' '5: clon completo VirtualBox: se recorre la cadena de padres del disco adjunto; el base FUERA de la carpeta se copia y se anota (manifiesto y diario), el intermedio de Snapshots no se duplica; con un eslabon que falta, clon INCOMPLETO declarado' $ok57 ("{0}; cadena rota declarada=$okb57; base copiado={1}" -f (($o -split "`r?`n" | Where-Object { $_ -match '^(N|HASH)=' }) -join ' '), $cpe57)
# ---- F-58 6: huella del .vbox/.vbox-prev de la VM origen antes y despues ------
# :VBOX_CFG_WATCH y :VBOX_CFG_HASH LITERALES sobre un .vbox SINTETICO con tilde, ene,
# & y parentesis: sin cambios -> "sin cambios"; .vbox-prev reescrito (como hace
# VirtualBox) -> "ALTERACION DEL ORIGEN CAUSADA POR VIRTUALBOX" y testigo en el sello.
$f58 = Join-Path $OutDir ('VM ' + [char]0xD1 + 'and' + [char]0xFA + ' & (t)'); New-Item -ItemType Directory -Force -Path $f58, (Join-Path $OutDir 'logs58') | Out-Null
$vb58 = Join-Path $f58 'vm.vbox'; [System.IO.File]::WriteAllText($vb58, '<VirtualBox/>'); [System.IO.File]::WriteAllText($vb58 + '-prev', '<VirtualBox prev/>')
$cw = [array]::IndexOf($BatLines, ':VBOX_CFG_WATCH'); $ch = [array]::IndexOf($BatLines, ':VBOX_HDD_PUSH')
$env:AMB_T_VBOX = $vb58; $env:AMB_T_D = $f58; $env:AMB_T_L = Join-Path $OutDir 'logs58'
$hl = Join-Path $OutDir 'harness_log.txt'; $l0 = 0; if (Test-Path -LiteralPath $hl) { $l0 = @([System.IO.File]::ReadAllLines($hl)).Count }
$hk58 = Join-Path $OutDir 'hook58.ps1'; [System.IO.File]::WriteAllText($hk58, "[System.IO.File]::WriteAllText(`$env:AMB_T_VBOX + '-prev', '<VirtualBox/>')`r`n")
$env:AMB_T_HK = $hk58
$o = Invoke-Harness 'h_cfg58' @('chcp 65001 >nul', 'set "PS_AVAILABLE=1"', 'set "DEST=%AMB_T_D%"', 'set "LOG_DIR=%AMB_T_L%"', 'call :VBOX_CFG_WATCH PRE "%AMB_T_VBOX%" "la prueba uno"', 'call :VBOX_CFG_WATCH POST "%AMB_T_VBOX%" "la prueba uno"', 'call :VBOX_CFG_WATCH PRE "%AMB_T_VBOX%" "la prueba dos"', 'powershell -NoProfile -ExecutionPolicy Bypass -File "%AMB_T_HK%"', 'call :VBOX_CFG_WATCH POST "%AMB_T_VBOX%" "la prueba dos"') (@($BatLines[$cw..($ch - 1)]) + @(':UTCNOW', 'set "%~1=2026-01-01T00:00:00Z"', 'exit /b 0'))
$lg58 = ''; if (Test-Path -LiteralPath $hl) { $lg58 = (@([System.IO.File]::ReadAllLines($hl)) | Select-Object -Skip $l0) -join ' | ' }
$rp58 = Join-Path $f58 'VirtualBox_config_ORIGEN_cambios.txt'; $t58 = ''; if (Test-Path -LiteralPath $rp58) { $t58 = [System.IO.File]::ReadAllText($rp58) }
$sl58 = Join-Path $OutDir 'logs58\Forensic_Seal_Files.lst'; $s58 = ''; if (Test-Path -LiteralPath $sl58) { $s58 = [System.IO.File]::ReadAllText($sl58, [System.Text.Encoding]::UTF8) }
# Un .vbox que no se puede leer ni antes ni despues NO es "sin cambios": es NO MEDIDO.
$env:AMB_T_VBOX = Join-Path $f58 'noexiste.vbox'; $l0 = @([System.IO.File]::ReadAllLines($hl)).Count
$null = Invoke-Harness 'h_cfg58b' @('chcp 65001 >nul', 'set "PS_AVAILABLE=1"', 'set "DEST=%AMB_T_D%"', 'set "LOG_DIR=%AMB_T_L%"', 'call :VBOX_CFG_WATCH PRE "%AMB_T_VBOX%" "la prueba tres"', 'call :VBOX_CFG_WATCH POST "%AMB_T_VBOX%" "la prueba tres"', 'call :VBOX_CFG_WATCH POST "" "la prueba cuatro"') (@($BatLines[$cw..($ch - 1)]) + @(':UTCNOW', 'set "%~1=2026-01-01T00:00:00Z"', 'exit /b 0'))
$lb58 = (@([System.IO.File]::ReadAllLines($hl)) | Select-Object -Skip $l0) -join ' | '
$okb58 = ($lb58 -match 'no se pudo medir si la prueba tres') -and ($lb58 -notmatch 'sin cambios') -and ($lb58 -match 'no se localizo el \.vbox .*la prueba cuatro')
$h58 = (Get-FileHash -LiteralPath $vb58 -Algorithm SHA256).Hash.ToLowerInvariant()
$ok58 = $okb58 -and ($lg58 -match 'sin cambios tras la prueba uno') -and ($lg58 -match 'ALTERACION DEL ORIGEN CAUSADA POR VIRTUALBOX durante la prueba dos: cambio \.vbox-prev') -and $t58.Contains('RESULTADO: sin cambios') -and $t58.Contains('RESULTADO: ALTERADO POR VIRTUALBOX: .vbox-prev') -and $t58.Contains($h58) -and ($s58 -match 'VirtualBox_config_ORIGEN_cambios')
$env:AMB_T_VBOX = $null; $env:AMB_T_D = $null; $env:AMB_T_L = $null; $env:AMB_T_HK = $null
Remove-Item -LiteralPath $f58, (Join-Path $OutDir 'logs58'), $hk58 -Recurse -Force -ErrorAction SilentlyContinue
Report 'F-58' '6: .vbox/.vbox-prev de la VM origen (ruta con tilde, ene, & y parentesis) hasheados antes y despues: sin cambios = declarado; .vbox-prev reescrito = ALTERACION declarada, en el informe y en la lista del sello; .vbox ausente = NO MEDIDO, nunca "sin cambios"' $ok58 ((($lg58 -split ' \| ') | Where-Object { $_ -match 'sin cambios|ALTERACION' } | ForEach-Object { $_.Substring(0, [Math]::Min(90, $_.Length)) }) -join ' || ')
# ---- F-59 O-4: Docker "(disponible)" solo con el motor respondiendo ----------
# :DOCKER_ENGINE_PROBE LITERAL con un docker.exe FALSO (.cmd): responde (version del
# servidor), falla (motor parado) o se cuelga (debe cortarse a los 8 s).
$dk59 = Join-Path $OutDir 'docker59.cmd'; $r59 = @{}
foreach ($m in 'responde', 'parado', 'colgado') {
    $t = "@echo off`r`n"
    if ($m -eq 'responde') { $t += "echo 29.1.0`r`nexit /b 0`r`n" } elseif ($m -eq 'parado') { $t += "echo error during connect 1>&2`r`nexit /b 1`r`n" } else { $t += "ping -n 13 127.0.0.1 >nul`r`necho 29.1.0`r`nexit /b 0`r`n" }
    [System.IO.File]::WriteAllText($dk59, $t)
    $env:AMB_T_DK = $dk59; $sw = [System.Diagnostics.Stopwatch]::StartNew()
    # Duracion medida DENTRO del .bat: el ping huerfano del falso colgado retiene la tuberia
    # de salida del arnes hasta que termina, asi que el reloj externo no mide la sonda.
    $o = Invoke-Harness ('h_docker59_' + $m) @('set "PS_AVAILABLE=1"', 'set "DOCKER_EXE=%AMB_T_DK%"', 'echo T0=[!time!]', 'call :DOCKER_ENGINE_PROBE', 'echo T1=[!time!]', 'echo EN=[!DOCKER_ENGINE!]') (Get-Routine 'DOCKER_ENGINE_PROBE' 2)
    $sec = 99; $t0 = [regex]::Match($o, 'T0=\[ ?(\d+):(\d+):(\d+)[,.](\d+)\]'); $t1 = [regex]::Match($o, 'T1=\[ ?(\d+):(\d+):(\d+)[,.](\d+)\]')
    if ($t0.Success -and $t1.Success) { $f = { param($m) [int]$m.Groups[1].Value * 3600 + [int]$m.Groups[2].Value * 60 + [int]$m.Groups[3].Value + [int]$m.Groups[4].Value / 100 }; $sec = (& $f $t1) - (& $f $t0); if ($sec -lt 0) { $sec += 86400 } }
    $r59[$m] = @{ o = (($o -split "`r?`n" | Where-Object { $_ -match '^EN=' }) -join ''); s = $sec }
}
$env:AMB_T_DK = $null; Remove-Item -LiteralPath $dk59 -Force -ErrorAction SilentlyContinue
$mm59 = ($BatLines -join "`n") -match 'if defined HAS_DOCKER if not defined DOCKER_ENGINE set "_tgDK=!C_WARN! \(motor parado\)'
$ok59 = ($r59['responde'].o -eq 'EN=[1]') -and ($r59['parado'].o -eq 'EN=[]') -and ($r59['colgado'].o -eq 'EN=[]') -and ($r59['colgado'].s -lt 11) -and $mm59
Report 'F-59' 'O-4: motor de Docker: responde = disponible; parado = "(motor parado)"; colgado = cortado a los 8 s' $ok59 ("responde={0} parado={1} colgado={2} ({3:N1} s) menu={4}" -f $r59['responde'].o, $r59['parado'].o, $r59['colgado'].o, $r59['colgado'].s, $mm59)
# ---- F-60 copia logica de UN archivo: raiz de unidad y nombres con ! ^ % & ( ) --
# Bloque LITERAL de :ADQ_LOG_RBC_FILE a :RBC_COMPARE con robocopy y source_hash.ps1 REALES.
# a) archivo en la raiz de una unidad (creada con subst sobre una carpeta de prueba);
# b) nombre y carpeta con ! ^ % & ( ): antes se buscaba el nombre sin "!", no se copiaba nada
#    y salia COMPLETA (0 de 0); c) archivo que desaparece antes de copiar: nunca COMPLETA.
$d60 = Join-Path $OutDir 'rbc60'; $s60 = Join-Path $d60 'or!gen ^x (1) & %y%'; $o60 = Join-Path $d60 'dest'
if (Test-Path -LiteralPath $d60) { Remove-Item -LiteralPath $d60 -Recurse -Force }
New-Item -ItemType Directory -Force -Path $s60, $o60 | Out-Null
$n60 = 'informe! ^1 (a) & b%c%!.txt'
[System.IO.File]::WriteAllText((Join-Path $s60 $n60), 'contenido raro'); [System.IO.File]::WriteAllText((Join-Path $d60 'suelto.txt'), 'raiz'); [System.IO.File]::WriteAllText((Join-Path $d60 'otro.txt'), 'no se copia')
$rf60 = [array]::IndexOf($BatLines, ':ADQ_LOG_RBC_FILE')
function Invoke-Rbc60([string]$name, [string]$log, [string]$src) {
    New-Item -ItemType Directory -Force -Path (Join-Path $o60 $log) | Out-Null
    $b = @('set "PS_AVAILABLE=1"', 'set "PS_VER=5"', 'set /p HASH_PS1=', 'set /p LOG_SRC_Q=', 'set /p LOG_DEST=', ('set "LOG_NAME=' + $log + '"'), 'set "LOG_SRC_TYPE=FILE"', 'set "IS_ADMIN="', 'set "WIN_BUILD=26100"',
           'set "LOG_COPY_DEST=!LOG_DEST!\!LOG_NAME!"', 'set "RBC_LOG=!LOG_DEST!\!LOG_NAME!_robocopy.log"', 'call :RBC_FLAGS', 'call :NEWGUID ACQ_GUID', 'set "ACQ_CMD=!TEMP!\forensic_cmd_!ACQ_GUID!.tmp"') +
         @($BatLines[$rf60..$re49]) + @('echo ST=[!RBC_STATE!] LISTA=[!RBC_SRCLIST_OK!] F=[!_rbc_file!]')
    return (Invoke-Harness $name $b $rt49 ($hashPs + "`r`n" + $src + "`r`n" + $o60 + "`r`n"))
}
# La letra es nuestra solo si subst la concede (codigo 0): dos campanas a la vez no comparten unidad.
$let60 = $null; foreach ($c in 'QRSTUVWXYZ'.ToCharArray()) { if (Test-Path -LiteralPath ($c + ':\')) { continue }; & subst.exe ($c + ':') $d60 | Out-Null; if ($LASTEXITCODE -eq 0) { $let60 = [string]$c + ':'; break } }
$a60 = ''
if ($let60) { try { $a60 = Invoke-Rbc60 'h_rbc60a' 'ra' ($let60 + '\suelto.txt') } finally { & subst.exe $let60 /d | Out-Null } }
$b60 = Invoke-Rbc60 'h_rbc60b' 'rb' (Join-Path $s60 $n60)
$c60 = Invoke-Rbc60 'h_rbc60c' 'rc' (Join-Path $s60 'ya no esta.txt')
$oka60 = ($a60 -match 'ST=\[COMPLETA\] LISTA=\[1\] F=\[suelto\.txt\]') -and (Test-Path -LiteralPath (Join-Path $o60 'ra\suelto.txt')) -and -not (Test-Path -LiteralPath (Join-Path $o60 'ra\otro.txt'))
$cb60 = Join-Path $o60 (Join-Path 'rb' $n60)
$okb60 = ($b60 -match 'ST=\[COMPLETA\] LISTA=\[1\]') -and $b60.Contains('F=[' + $n60 + ']') -and (Test-Path -LiteralPath $cb60) -and ([System.IO.File]::ReadAllText((Join-Path $o60 'rb_comparacion_sha256.txt'))).Contains('COINCIDEN=1')
$okc60 = ($c60 -match 'ST=\[NOVERIF\] LISTA=\[\]')
# "Subir un nivel" del navegador, LITERAL, desde una carpeta con "!" en la ruta.
$up60 = [array]::IndexOf($BatLines, ':ADQ_LOG_UP'); $ue60 = $up60; while ($BatLines[$ue60] -ne 'goto ADQ_LOG_NAV') { $ue60++ }
$u60 = Invoke-Harness 'h_up60' @('set /p LOG_SRC=', 'call :ADQ_LOG_UP', 'echo U1=[!LOG_SRC!]', 'set "LOG_SRC=C:\"', 'call :ADQ_LOG_UP', 'echo U2=[!LOG_SRC!]') (@($BatLines[$up60..$ue60]) + @(':ADQ_LOG_NAV', 'exit /b 0', ':ADQ_LOG_DRIVES', 'echo UNIDADES', 'exit /b 0')) ('C:\a!b ^c\sub dir\' + "`r`n")
$oku60 = $u60.Contains('U1=[C:\a!b ^c\]') -and $u60.Contains('UNIDADES') -and $u60.Contains('U2=[C:\]')
Remove-Item -LiteralPath $d60 -Recurse -Force -ErrorAction SilentlyContinue
Report 'F-60' 'Copia logica de un solo archivo: en la raiz de una unidad y con ! ^ % & ( ) en el nombre y la carpeta = se copia y queda COMPLETA; si el archivo ya no esta = NO VERIFICADA, nunca COMPLETA; "subir un nivel" conserva los "!"' ($oka60 -and $okb60 -and $okc60 -and $oku60) ("raiz({0})={1} especiales={2} ausente={3} subir={4}" -f $let60, $oka60, $okb60, $okc60, $oku60)
# ---- F-61 clones completos: "tres listas de hash" solo si estan y estan completas --
$d61 = Join-Path $OutDir ('listas ' + [char]0xD1 + ' (61) & x'); $r61 = @{}
$tres = 'hashes_originales_PREcopia', 'hashes_copia_POSTcopia', 'hashes_originales_POSTcopia'
$env:AMB_T_D = $d61
foreach ($m in 'completas', 'falta', 'sin_motor', 'incompleta') {
    if (Test-Path -LiteralPath $d61) { Remove-Item -LiteralPath $d61 -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $d61 | Out-Null
    foreach ($t in $tres) { [System.IO.File]::WriteAllText((Join-Path $d61 ($t + '.sha256')), "SHA-256 : 00`r`n") }
    if ($m -eq 'falta') { [System.IO.File]::Delete((Join-Path $d61 ($tres[0] + '.sha256'))) }
    if ($m -eq 'sin_motor') { [System.IO.File]::WriteAllText((Join-Path $d61 ($tres[1] + '.sha256')), "# NO SE PUDO CALCULAR NINGUN HASH - x`r`n") }
    if ($m -eq 'incompleta') { [System.IO.File]::AppendAllText((Join-Path $d61 ($tres[2] + '.sha256')), "# INFORME INCOMPLETO: 3 archivos en el objetivo y 2 hashes`r`n") }
    $r61[$m] = Invoke-Harness ('h_h3_' + $m) @('chcp 65001 >nul', 'call :HASH3_CHECK "%AMB_T_D%"', 'echo OK=[!_H3_OK!]', 'if not "!_H3_OK!"=="1" call :HASH3_WARN "Hyper-V"') ((Get-Routine 'HASH3_CHECK' 1) + (Get-Routine 'HASH3_ONE' 2) + (Get-Routine 'HASH3_WARN' 1))
}
$env:AMB_T_D = $null; Remove-Item -LiteralPath $d61 -Recurse -Force -ErrorAction SilentlyContinue
$txt61 = $BatLines -join "`n"
# Ningun aviso de "tres listas" sin su condicion, y los tres clones pasan por la comprobacion.
$suelto61 = @($BatLines | Where-Object { $_ -match 'Se registraron tres listas|Three hash lists were recorded|se registraron TRES listas' -and $_ -notmatch '^if "!_H3_OK!"=="1" ' }).Count
$n61 = ([regex]::Matches($txt61, 'call :HASH3_CHECK "!(VBC|VMWC|HVC)_EVIDENCE!"')).Count
$ok61 = ($r61['completas'] -match 'OK=\[1\]') -and ($r61['completas'] -notmatch 'NO est') -and ($r61['falta'] -match 'OK=\[0\]') -and ($r61['sin_motor'] -match 'OK=\[0\]') -and ($r61['incompleta'] -match 'OK=\[0\]') -and ($r61['falta'] -match 'NO se puede sostener') -and ($suelto61 -eq 0) -and ($n61 -eq 3) -and ($txt61 -notmatch 'por decisi.n del operador: no est')
Report 'F-61' 'Clones completos (VirtualBox, VMware, Hyper-V): "tres listas de hash" solo se anuncia si existen y estan completas; si falta una, no hubo motor o quedo incompleta, se dice' $ok61 ("completas={0} falta={1} sin_motor={2} incompleta={3} avisos_sin_condicion={4} modulos={5}" -f (($r61['completas'] -match 'OK=\[1\]')), (($r61['falta'] -match 'OK=\[0\]')), (($r61['sin_motor'] -match 'OK=\[0\]')), (($r61['incompleta'] -match 'OK=\[0\]')), $suelto61, $n61)
# ---- F-62 destino con ! % o ^: se rechaza (la evidencia acabaria en otra carpeta) --
# "call" quita "!" y "%" y duplica "^": :ENSURE_DIR creaba una carpeta distinta de la tecleada.
$v62 = [array]::IndexOf($BatLines, ':VALIDATE_DEST_DIR'); $w62 = [array]::IndexOf($BatLines, ':VALIDATE_SRC_DRIVE')
$in62 = 'C:\caso!1', 'C:\caso 100%', 'C:\x %y% z', 'C:\a^b', "C:\caso (1) & 'uno' + [2], x=3"
$b62 = @(); foreach ($i in 1..5) { $b62 += @('set "Q="', 'set /p Q=', 'call :VALIDATE_DEST_DIR "!Q!" Q', ('echo R' + $i + '=[!_VD_OK!]')) }
$o = Invoke-Harness 'h_dest62' $b62 @($BatLines[$v62..($w62 - 1)]) (($in62 -join "`r`n") + "`r`n")
$r62 = @($o -split "`r?`n" | Where-Object { $_ -match '^R\d=' }) -join ' '
$sin62 = @($BatLines | Where-Object { $_ -match 'call :VALIDATE_DEST_DIR' -and $_ -notmatch 'call :VALIDATE_DEST_DIR "!(\w+)!" \1\s*$' }).Count
$ok62 = ($r62 -eq 'R1=[0] R2=[0] R3=[0] R4=[0] R5=[1]') -and ($o -match 'signos de exclamaci') -and ($sin62 -eq 0)
Report 'F-62' 'Destino con ! % o ^ rechazado (cmd.exe los altera y la evidencia acabaria en otra carpeta); con parentesis, &, comillas simples, corchetes y espacios se acepta; todas las llamadas lo comprueban' $ok62 ("{0} llamadas_sin_comprobar={1}" -f $r62, $sin62)
# ---- F-63 veredicto de la imagen de disco: todo se mira ANTES del hash -----------
# Tramo LITERAL desde :CHECK_ADQ hasta :ASK_HASH_ALGO (veredicto, sectores ilegibles, relectura,
# completitud, ewfverify, contraste de dc3dd, informe de ftkimager) con los archivos que dejaria
# cada herramienta. Son de mentira: imagenes de 4096 bytes y logs con el formato medido en las
# reales. Se comprueba lo que recibe :HASH_EVIDENCE, el testigo y el informe de verificacion.
$c63 = [array]::IndexOf($BatLines, ':CHECK_ADQ'); $f63 = [array]::IndexOf($BatLines, ':ASK_HASH_ALGO')
$lit63 = @($BatLines[$c63..($f63 - 1)] | ForEach-Object { if ($_ -eq 'pause' -or $_ -eq '    pause') { 'rem pause' } else { $_ } })
$st63 = @(':UNO', '(call )', 'if not "!T_EL!"=="0" cmd /d /c exit !T_EL!', 'goto CHECK_ADQ', ':MENU_PRINCIPAL', ':MENU_ADQUISICION', ':ADQ_HERRAMIENTAS', 'exit /b 0',
          ':HASH_EVIDENCE', 'echo HASH !CASO! HM=[%~6] VIENE=[!_CAC_TXT!]', 'exit /b 0', ':JOURNAL_SEAL', ':TOOL_VERSION', 'exit /b 0', ':UNIQUE_DIR', 'exit /b 0',
          ':ACQUIRE', 'echo ACQUIRE !CASO! %~1', 'exit /b !T_EWV!', ':NEWGUID', 'set "%~1=%RANDOM%%RANDOM%"', 'exit /b 0', ':UTCNOW', 'set "%~1=20261224_100000Z"', 'exit /b 0',
          ':HASH_SHA256', 'set "%~2="', 'set /p "%~2=" <"!DEST!\!IMG_NAME!_sha.txt"', 'exit /b 0')
$d63 = Join-Path $OutDir 'veredicto (x) & y'; if (Test-Path -LiteralPath $d63) { Remove-Item -LiteralPath $d63 -Recurse -Force }
$ewfd63 = Join-Path $d63 'base\Adquisicion\Discos\ewf'; New-Item -ItemType Directory -Force -Path $ewfd63 | Out-Null; [IO.File]::WriteAllText((Join-Path $ewfd63 'ewfverify.exe'), '')
$b63 = New-Object byte[] 4096; (New-Object Random 63).NextBytes($b63); $sha = [Security.Cryptography.SHA256]::Create()
function Sha63([byte[]]$b) { return (-join ($sha.ComputeHash($b) | ForEach-Object { $_.ToString('x2') })) }
$hEnt = Sha63 $b63; $hMit = Sha63 ([byte[]]$b63[0..2047]); $hMal = 'f' * 64
$ewl = "Errors reading device:`r`n`ttotal number: 1`r`n`tat sector(s): 2048 - 2559 number: 512 (offset: 0x00100000 of size: 262144)`r`n"
$shaL = "SHA256 hash calculated over data:`t"
$ftkOk = "MD5 checksum:    bb7b2cf3767e0377dab5de822a28e90a : verified`r`n SHA1 checksum:   56f40deb320230a0a2f0be5d7dabb17de6585eb5 : verified`r`n"
$casos63 = @(
    @{ n = 'DC_BIEN';   t = 'dc3dd'; b = 4096; h = $hEnt; log = "   $hEnt (sha256)"; hm = '';        v = 'RESULTADO: EXITOSO'; w = '' },
    @{ n = 'DC_MITAD';  t = 'dc3dd'; b = 2048; h = $hMit; log = "   $hMit (sha256)"; hm = 'PARCIAL'; v = 'NO consta que se leyera el origen entero'; w = 'no tiene el tamano del origen' },
    @{ n = 'DC_CEROS';  t = 'dc3dd'; b = 4096; h = $hEnt; log = "   8 bad sectors replaced by zeros`r`n   $hEnt (sha256)"; hm = 'PARCIAL'; v = 'CON PERDIDA DE DATOS'; w = 'a cero en la imagen: 8 sectores' },
    @{ n = 'DC_OTRO';   t = 'dc3dd'; b = 4096; h = $hEnt; log = "   $hMal (sha256)"; hm = 'PARCIAL'; v = 'RESULTADO: FALLIDO'; w = 'no es el del flujo' },
    @{ n = 'DC_SINLOG'; t = 'dc3dd'; b = 4096; h = $hEnt; log = ''; hm = 'NOVERIF'; v = 'SIN VERIFICAR - no se encontro el log'; w = '' },
    @{ n = 'DC_SINHASH'; t = 'dc3dd'; b = 4096; h = ''; log = "   $hEnt (sha256)"; hm = 'NOVERIF'; v = 'SIN VERIFICAR - no se pudo calcular'; w = '' },
    @{ n = 'DC_SINTAM'; t = 'dc3dd'; b = 4096; h = $hEnt; log = "   $hEnt (sha256)"; src = '0'; hm = 'NOVERIF'; v = 'NO consta que se leyera el origen entero'; w = '' },
    @{ n = 'EW_BIEN';   t = 'ewf'; b = 900; log = ($shaL + $hEnt); ver = ($shaL + $hEnt); ewv = 0; hm = ''; v = ''; w = '' },
    @{ n = 'EW_CEROS';  t = 'ewf'; b = 900; log = ($ewl + $shaL + $hEnt); ver = ($shaL + $hEnt); ewv = 0; hm = 'PARCIAL'; v = ''; w = '512 sectores en 1 zonas' },
    @{ n = 'EW_MAL';    t = 'ewf'; b = 900; log = ($shaL + $hEnt); ver = ''; ewv = 1; hm = 'PARCIAL'; v = ''; w = 'ewfverify no verifica' },
    @{ n = 'EW_CORTE';  t = 'ewf'; b = 900; log = ($shaL + $hEnt); ver = ''; ewv = 2; hm = 'NOVERIF'; v = ''; w = '' },
    @{ n = 'EW_OTRO';   t = 'ewf'; b = 900; log = ($shaL + $hEnt); ver = ($shaL + $hMal); ewv = 0; hm = 'PARCIAL'; v = ''; w = 'no es el que ewfacquire calculo' },
    @{ n = 'FT_SEGM';   t = 'ftk'; seg = 3; b = 4096; log = $ftkOk; hm = ''; v = ''; w = '' },
    @{ n = 'FT_CORTO';  t = 'ftk'; seg = 2; b = 4096; log = $ftkOk; hm = 'PARCIAL'; v = ''; w = 'conjunto crudo (2 segmentos, 3072 bytes)' },
    @{ n = 'FT_FALLA';  t = 'ftk'; seg = 3; b = 4096; log = ($ftkOk -replace ' : verified', ' : FAILED'); hm = 'PARCIAL'; v = ''; w = 'verificacion FALLIDA' },
    @{ n = 'FT_CEROS';  t = 'ftk'; seg = 3; b = 4096; log = ("ATTENTION:`r`nThe following sector(s) on the source drive could not be read:`r`n`t5`r`n" + $ftkOk); hm = 'PARCIAL'; v = ''; w = 'lista en FT_CEROS.001.txt' },
    @{ n = 'FT_NADA';   t = 'ftk'; seg = 3; b = 4096; log = ''; hm = 'NOVERIF'; v = ''; w = '' },
    @{ n = 'DD_CORTO';  t = 'dd'; b = 2048; log = ''; hm = 'PARCIAL'; v = ''; w = 'no tiene el tamano del origen' })
$bod63 = @('set "PS_AVAILABLE=1"', 'set /p BASE_PATH=', 'set /p DEST=', 'set "SRC_SIZE_EXACT=1"', 'set "ADQ_SRC_STATE_TXT=prueba sintetica"', 'set "DRV_PATH=\\.\ORIGEN_SINTETICO"')
foreach ($c in $casos63) {
    $p = Join-Path $d63 $c.n; $trozo = [byte[]]$b63[0..([Math]::Min($c.b, 4096) - 1)]
    if ($c.t -eq 'ftk') { $q = 0; foreach ($k in 1..$c.seg) { $z = @(0, 2048, 1024, 1024)[$k]; [IO.File]::WriteAllBytes(('{0}.{1:000}' -f $p, $k), [byte[]]$b63[$q..($q + $z - 1)]); $q += $z } }
    elseif ($c.t -eq 'ewf') { [IO.File]::WriteAllBytes("$p.E01", $trozo) } else { [IO.File]::WriteAllBytes("$p.dd", $trozo) }
    $lg = @{ dc3dd = "$p.log"; ewf = "$($p)_ewfacquire.log"; ftk = "$p.001.txt"; dd = $null }[$c.t]
    if ($c.log) { [IO.File]::WriteAllText($lg, $c.log + "`r`n") }
    if ($c.ver) { [IO.File]::WriteAllText("$($p)_ewfverify.log", $c.ver + "`r`n") }
    if ($c.h) { [IO.File]::WriteAllText("$($p)_sha.txt", $c.h + "`r`n") } elseif ($c.t -eq 'dc3dd') { [IO.File]::WriteAllText("$($p)_sha.txt", "`r`n") }
    $tam = '4096'; if ($c.src) { $tam = $c.src }; $ewv = 0; if ($c.ewv) { $ewv = $c.ewv }
    $ext = @{ dc3dd = ''; dd = ''; ewf = '.E01'; ftk = '.001' }[$c.t]
    $bod63 += @(('set "CASO=' + $c.n + '"'), ('set "IMG_NAME=' + $c.n + '"'), ('set "ADQ_TOOL=' + $c.t + '"'), ('set "SRC_SIZE=' + $tam + '"'), ('set "T_EWV=' + $ewv + '"'), 'set "T_EL=0"', ('set "ext_real=' + $ext + '"'), 'set "ext_out="',
                ('set "ADQ_SRC_LIVE=' + $(if ($c.t -eq 'dd') { '1' } else { '0' }) + '"'), 'set "EWF_LOG=!DEST!\!IMG_NAME!_ewfacquire.log"', 'call :UNO')
}
$o = Invoke-Harness 'h_veredicto' $bod63 ($st63 + $lit63) ((Join-Path $d63 'base') + "`r`n" + $d63 + "`r`n" + ("N`r`n" * 30))
$mal63 = @()
foreach ($c in $casos63) {
    $rep = Join-Path $d63 ($c.n + '_VERIFICACION.txt'); $rt = ''; if (Test-Path -LiteralPath $rep) { $rt = [IO.File]::ReadAllText($rep) }
    $tes = Join-Path $d63 ($c.n + '_PARCIAL_20261224_100000Z.txt'); $tt = ''; if (Test-Path -LiteralPath $tes) { $tt = [IO.File]::ReadAllText($tes) }
    $hit = $o -match ('(?m)^HASH ' + $c.n + ' HM=\[' + $c.hm + '\]')
    if ($c.v) { $hit = $hit -and $rt.Contains($c.v) -and $rt.Contains('COMPLETITUD: ') -or ($hit -and $c.v -match 'FALLIDO|PERDIDA' -and $rt.Contains($c.v)) }
    if ($c.v -and $c.v -notmatch 'EXITOSO') { $hit = $hit -and -not $rt.Contains('EXITOSO') }
    if ($c.w) { $hit = $hit -and $tt.Contains($c.w) } else { $hit = $hit -and ($tt -eq '') }
    if (-not $hit) { $mal63 += $c.n }
}
$ok63 = ($mal63.Count -eq 0) -and ($o -match '512 sectores, 1 zonas')
Remove-Item -LiteralPath $d63 -Recurse -Force -ErrorAction SilentlyContinue
Report 'F-63' 'Veredicto de la imagen (18 casos con dc3dd, ewfacquire, ftkimager y dd): tamano distinto, sectores a cero, hash o verificacion que no coinciden = PARCIAL con testigo y motivo; lo que no se pudo comprobar = NOVERIF; se decide antes del hash' $ok63 ("fallos: [{0}]" -f ($mal63 -join ','))

# ---- F-64 un informe de hash anterior no se pisa y el informe dice su estado -------
# :HASH_EVIDENCE literal completo. Con las herramientas de terceros se usa el HashMyFiles real;
# sin ellas, un sustituto compilado aqui que escribe el mismo /stext (UTF-16, "campo : valor").
$hmf64 = @(Get-ChildItem -LiteralPath (Join-Path $Root 'Sistema') -Recurse -Filter 'HashMyFiles.exe' -ErrorAction SilentlyContinue | Select-Object -First 1 | ForEach-Object { $_.FullName })
$mot64 = 'HashMyFiles real'
if ($hmf64.Count -eq 0) {
    $mot64 = 'sustituto'; $hmf64 = @(Join-Path $OutDir 'hmf_sustituto.exe')
    if (-not (Test-Path -LiteralPath $hmf64[0])) { Add-Type -OutputAssembly $hmf64[0] -OutputType WindowsApplication -TypeDefinition @'
using System; using System.IO; using System.Text; using System.Security.Cryptography;
public static class Hmf { public static int Main(string[] a) {
  string obj = null, sal = null; bool pat = false;
  for (int i = 0; i < a.Length; i++) { if (a[i] == "/file") obj = a[++i]; else if (a[i] == "/wildcard") { obj = a[++i]; pat = true; } else if (a[i] == "/stext") sal = a[++i]; }
  string[] fs = pat ? Directory.GetFiles(Path.GetDirectoryName(obj), Path.GetFileName(obj), SearchOption.AllDirectories) : new string[] { obj };
  StringBuilder s = new StringBuilder();
  foreach (string f in fs) using (SHA256 h = SHA256.Create()) using (FileStream r = File.OpenRead(f))
    s.AppendLine("==================================================").AppendLine("Filename          : " + Path.GetFileName(f)).AppendLine("SHA-256           : " + BitConverter.ToString(h.ComputeHash(r)).Replace("-", "").ToLower()).AppendLine("==================================================").AppendLine();
  File.WriteAllText(sal, s.ToString(), Encoding.Unicode); return 0; } }
'@ }
}
$h64a = [array]::IndexOf($BatLines, ':HASH_EVIDENCE'); $h64b = [array]::IndexOf($BatLines, ':HE_ALGOS')
$lit64 = @($BatLines[$h64a..($h64b - 1)]) + (Get-Routine 'HE_ALGOS' 1) + @(':UTCNOW', 'set "%~1=20261224_100000Z"', 'exit /b 0', ':NEWGUID', 'set "%~1=%RANDOM%%RANDOM%"', 'exit /b 0', ':LOG_CMD', 'exit /b 0')
$d64 = Join-Path $OutDir 'informes (x) & y'; if (Test-Path -LiteralPath $d64) { Remove-Item -LiteralPath $d64 -Recurse -Force }
New-Item -ItemType Directory -Force -Path (Join-Path $d64 'Volumes') | Out-Null
[IO.File]::WriteAllText((Join-Path $d64 'contenedor.tar'), 'contenedor'); [IO.File]::WriteAllText((Join-Path $d64 'Volumes\a.txt'), 'volumen a'); [IO.File]::WriteAllText((Join-Path $d64 'Volumes\b.txt'), 'volumen b')
$b64 = @('set /p HMF_EXE=', 'set /p D=', 'set "HE_MODO=SHA256"', 'set "R=!D!\hashes.txt"',
         'call :HASH_EVIDENCE FILE "!D!\contenedor.tar" "" "!R!" "Docker_Filesystem"', 'echo UNO=[!HE_REPORT!]', 'copy /y "!R!" "!D!\copia_uno.bin" >nul',
         'call :HASH_EVIDENCE FOLDER "!D!\Volumes" "*" "!R!" "Docker_Volumenes" PARCIAL', 'echo DOS=[!HE_REPORT!]',
         'call :HASH_EVIDENCE FILE "!D!\contenedor.tar" "" "!R!" "Otra_vez" NOVERIF', 'echo TRES=[!HE_REPORT!]')
$o = Invoke-Harness 'h_informe64' $b64 $lit64 ($hmf64[0] + "`r`n" + $d64 + "`r`n")
$r1 = Join-Path $d64 'hashes.txt'; $r2 = Join-Path $d64 'hashes_20261224_100000Z.txt'; $r3 = Join-Path $d64 'hashes_20261224_100000Z_2.txt'
$t64 = @(); foreach ($r in $r1, $r2, $r3) { if (Test-Path -LiteralPath $r) { $t64 += [IO.File]::ReadAllText($r) } else { $t64 += '' } }
$s64 = @(); foreach ($r in 'contenedor.tar', 'Volumes\a.txt', 'Volumes\b.txt') { $s64 += (Get-FileHash -LiteralPath (Join-Path $d64 $r) -Algorithm SHA256).Hash.ToLowerInvariant() }
$m64 = @()
if (-not ($o.Contains('UNO=[' + $r1 + ']') -and $o.Contains('DOS=[' + $r2 + ']') -and $o.Contains('TRES=[' + $r3 + ']'))) { $m64 += 'nombres' }
if (-not ($t64[0].ToLower().Contains($s64[0]) -and (Get-FileHash -LiteralPath $r1).Hash -eq (Get-FileHash -LiteralPath (Join-Path $d64 'copia_uno.bin')).Hash)) { $m64 += 'primero_pisado' }
if (-not ($t64[1].ToLower().Contains($s64[1]) -and $t64[1].ToLower().Contains($s64[2]))) { $m64 += 'segundo' }
if ($t64[0].Contains('# ESTADO') -or -not $t64[1].Contains('# ESTADO: ADQUISICION PARCIAL') -or -not $t64[2].Contains('# ESTADO: NO VERIFICADO')) { $m64 += 'estado' }
Remove-Item -LiteralPath $d64 -Recurse -Force -ErrorAction SilentlyContinue
Report 'F-64' 'Informe de hash: si ya existe uno con ese nombre se conserva y el nuevo lleva marca de tiempo (Docker: contenedor y volumenes en la misma carpeta); la cabecera dice si lo hasheado es PARCIAL o NO VERIFICADO' ($m64.Count -eq 0) ("motor: {0}; fallos: [{1}]" -f $mot64, ($m64 -join ','))

# ---- F-65 Hyper-V: lista de discos -----------------------------------------------
# Modulo Hyper-V FALSO (primero en PSModulePath): responde con lo que dicen unos archivos de texto
# y apunta cada llamada. Ninguna prueba consulta ni toca la Hyper-V de este equipo.
$mod65 = Join-Path $OutDir 'modfalso'; New-Item -ItemType Directory -Force -Path (Join-Path $mod65 'Hyper-V') | Out-Null
[IO.File]::WriteAllText((Join-Path $mod65 'Hyper-V\Hyper-V.psm1'), @'
if ($env:FAKE_HV_ROTO) { throw 'modulo roto' }
function Apunta($t) { [IO.File]::AppendAllText((Join-Path $env:FAKE_HV 'llamadas.txt'), $t + "`r`n") }
function Lee($n) { $f = Join-Path $env:FAKE_HV $n; if (Test-Path -LiteralPath $f) { [IO.File]::ReadAllLines($f) | Where-Object { $_ } } }
function Disco($p) { New-Object PSObject -Property @{ Path = $p; ControllerType = 'SCSI'; ControllerNumber = 0; ControllerLocation = 0; DiskNumber = $null } }
function Get-VM { [CmdletBinding()] param($Name) Apunta "Get-VM $Name"
  foreach ($l in @(Lee 'vm.txt')) { $c = $l.Split('|'); if (-not $Name -or $c[0] -eq $Name) { New-Object PSObject -Property @{ Name = $c[0]; Id = [guid]$c[1]; Path = $c[2]; ConfigurationLocation = $c[2]; SnapshotFileLocation = $c[2]; CheckpointFileLocation = $c[2]; State = 'Saved' } } } }
function Get-VMSnapshot { [CmdletBinding()] param($VMName, $Name) Apunta "Get-VMSnapshot $VMName"
  if (@(Lee 'vm.txt' | Where-Object { $_.Split('|')[0] -eq $VMName }).Count) { foreach ($l in @(Lee 'puntos.txt')) { $c = $l.Split('|'); if (-not $Name -or $c[0] -eq $Name) { New-Object PSObject -Property @{ Name = $c[0]; Disco = $c[1] } } } } }
function Get-VMHardDiskDrive { [CmdletBinding()] param($VMName, [Parameter(ValueFromPipeline = $true)]$Punto) process {
  if ($Punto) { Disco $Punto.Disco } elseif (@(Lee 'vm.txt' | Where-Object { $_.Split('|')[0] -eq $VMName }).Count) { foreach ($l in @(Lee 'discos.txt')) { Disco $l } } } }
function Get-VHD { [CmdletBinding()] param($Path)
  foreach ($l in @(Lee 'padres.txt')) { $c = $l.Split('|'); if ($c[0] -eq $Path) { if ($c[1] -eq 'ERROR') { throw "Get-VHD: $Path" }; return (New-Object PSObject -Property @{ Path = $Path; ParentPath = $c[1] }) } }
  New-Object PSObject -Property @{ Path = $Path; ParentPath = $null } }
function Save-VM { [CmdletBinding()] param($Name) Apunta "Save-VM $Name" }
function Start-VM { [CmdletBinding()] param($Name) Apunta "Start-VM $Name" }
'@, (New-Object Text.UTF8Encoding($true)))
$i65 = [array]::IndexOf($BatLines, ':HV_SNAP_MODE_DONE'); $j65 = [array]::IndexOf($BatLines, ':HV_DISK_COPY_OK')
$k65 = [array]::IndexOf($BatLines, ':HV_COPY_DISK_ITEM'); $l65 = $k65; while ($BatLines[$l65] -ne ':: HYPER-V - CLONAR VM COMPLETA' -and $BatLines[$l65] -notmatch '^:: ===') { $l65++ }
$acq65 = @(':ACQUIRE', 'copy /y "!ACQ_CMD!" "!ACQ_CMD!.bat" >nul', 'cmd /d /c "!ACQ_CMD!.bat" >nul 2>&1', 'exit /b !errorlevel!')
$com65 = @(':HASH_EVIDENCE', 'echo [HASH] %~5 modo=[%~6]', 'exit /b 0', ':NEWGUID', 'set "%~1=%RANDOM%%RANDOM%"', 'exit /b 0', ':UTCNOW', 'set "%~1=20261224_100000Z"', 'exit /b 0',
           ':LOG_CMD', 'exit /b 0', ':HV_MENU_SHOW', 'echo [MENU]', 'exit /b 0', ':HV_WARN_PASSTHRU', 'exit /b 0') + $acq65 + (Get-Routine 'MARK_PARTIAL' 3)
$rut65 = @($BatLines[$i65..($j65 - 1)]) + @(':HV_DISK_COPY_OK', 'echo [COMPLETA] !hv_copy_done! de !hv_disk_count!', 'exit /b 0') + @($BatLines[$k65..($l65 - 1)]) + $com65
function Caso65([string]$n, [string]$vm, [int]$modo, [string]$punto, [string[]]$discos, [string[]]$padres, [string[]]$puntos, [string[]]$extra = @()) {
    $d = Join-Path $OutDir ('hv65_' + $n); if (Test-Path -LiteralPath $d) { Remove-Item -LiteralPath $d -Recurse -Force }
    $h = Join-Path $d 'host'; New-Item -ItemType Directory -Force -Path (Join-Path $h 'a'), (Join-Path $h 'b'), (Join-Path $d 'ev\Disks') | Out-Null
    $u8 = New-Object Text.UTF8Encoding($false)
    foreach ($f in 'a\base.vhdx', 'a\hoja.avhdx', 'b\base.vhdx') { [IO.File]::WriteAllText((Join-Path $h $f), "contenido de $f") }
    $full = { param($x) foreach ($y in $x) { ($y.Split('|') | ForEach-Object { if ($_ -match '^[ab]\\') { Join-Path $h $_ } else { $_ } }) -join '|' } }
    [IO.File]::WriteAllLines((Join-Path $d 'vm.txt'), [string[]]@("Servidor Ñandú|11111111-2222-3333-4444-555555555555|$h"), $u8)
    [IO.File]::WriteAllLines((Join-Path $d 'discos.txt'), [string[]]@(& $full $discos), $u8)
    [IO.File]::WriteAllLines((Join-Path $d 'padres.txt'), [string[]]@(& $full $padres), $u8)
    [IO.File]::WriteAllLines((Join-Path $d 'puntos.txt'), [string[]]@(& $full $puntos), $u8)
    $b = @('chcp 65001 >nul', ('set "PSModulePath=' + $mod65 + ';%PSModulePath%"'), ('set "FAKE_HV=' + $d + '"'), ('set "HV_VMNAME=' + $vm + '"'), 'set "HV_VMNAME_PS=!HV_VMNAME!"', "set `"HV_SNAP_MODE=$modo`"",
           ('set "HV_CHOSEN_SNAP_NAME=' + $punto + '"'), ('set "HV_EVIDENCE=' + $d + '\ev"')) + $extra + @('call :HV_SNAP_MODE_DONE')
    Remove-Item -LiteralPath (Join-Path $OutDir 'harness_log.txt') -Force -ErrorAction SilentlyContinue
    $o = Invoke-Harness ('h_hv65_' + $n) $b $rut65 ("`r`n" * 6)
    $dj = Join-Path $d 'ev\Disks'
    return @{ o = $o; f = (@(Get-ChildItem -LiteralPath $dj -Recurse | Where-Object { -not $_.PSIsContainer } | ForEach-Object { $_.FullName.Substring($dj.Length + 1) + '=' + [IO.File]::ReadAllText($_.FullName) } | Sort-Object) -join ';') }
}
$m65 = @(); $nd = 'Servidor Ñandú'
$c = Caso65 'cadena' $nd 1 '' @('a\hoja.avhdx') @('a\hoja.avhdx|a\base.vhdx') @()
if ($c.f -ne 'base.vhdx=contenido de a\base.vhdx;hoja.avhdx=contenido de a\hoja.avhdx' -or $c.o -notmatch '\[COMPLETA\] 2 de 2') { $m65 += 'cadena' }
$c = Caso65 'solobase' $nd 2 '' @('a\base.vhdx') @() @()
if ($c.f -ne 'base.vhdx=contenido de a\base.vhdx' -or $c.o -notmatch '\[COMPLETA\] 1 de 1') { $m65 += 'solo_base' }
$c = Caso65 'punto' $nd 3 'Antes de la actualización' @('a\hoja.avhdx') @() @('Antes de la actualización|a\base.vhdx', 'Otro|a\hoja.avhdx')
if ($c.f -ne 'base.vhdx=contenido de a\base.vhdx' -or $c.o -notmatch '\[COMPLETA\] 1 de 1') { $m65 += 'checkpoint_con_tilde' }
$c = Caso65 'iguales' $nd 1 '' @('a\base.vhdx', 'b\base.vhdx') @() @()
if ($c.f -ne 'base.vhdx=contenido de a\base.vhdx;Disco_2\base.vhdx=contenido de b\base.vhdx' -or $c.o -notmatch '\[COMPLETA\] 2 de 2') { $m65 += 'mismo_nombre' }
$c = Caso65 'cortada' $nd 1 '' @('a\hoja.avhdx') @('a\hoja.avhdx|ERROR') @()
if ($c.o -match '\[COMPLETA\]' -or $c.o -notmatch '\[HASH\] HyperV_Discos_INCOMPLETO modo=\[PARCIAL\]') { $m65 += 'cadena_sin_leer' }
$c = Caso65 'roto' $nd 1 '' @('a\base.vhdx') @() @() @('set "FAKE_HV_ROTO=1"')
if ($c.f -or $c.o -match 'No se encontraron discos' -or $c.o -notmatch 'no termino de responder') { $m65 += 'consulta_fallida' }
Report 'F-65' 'Discos de Hyper-V con un modulo falso: cadena completa, solo la base y un checkpoint con tilde; dos discos con el mismo nombre no se pisan; si la consulta o la cadena fallan no se da por completa' ($m65.Count -eq 0) ("6 casos; fallos: [{0}]" -f ($m65 -join ','))

# ---- F-66 Hyper-V: memoria. Solo es volcado lo que esta COPIADO -------------------
# El .vmrs del "host" se abre en exclusiva: robocopy falla de verdad, como con un archivo en uso.
$i66 = [array]::IndexOf($BatLines, ':HVM_LOCATE_BY_VMID'); $j66 = [array]::IndexOf($BatLines, ':HVM_RESUME_VM')
$k66 = $i66; while ($BatLines[$k66] -notmatch '^call :HASH_EVIDENCE FOLDER "!HVM_EVIDENCE!') { $k66++ }
$l66 = [array]::IndexOf($BatLines, ':HVM_COPY_FILE_ITEM'); $rut66 = @($BatLines[$i66..$k66]) + @('goto HV_MENU_SHOW')
foreach ($p in @('HVM_CLASSIFY_FILE', 1), @('HVM_AVISO_SAVED', 1)) { if ([array]::IndexOf($BatLines, ':' + $p[0]) -ge 0) { $rut66 += (Get-Routine $p[0] $p[1]) } }
$m2 = $l66; while ($BatLines[$m2] -notmatch '^:: --- HYPER-V: CONSOLIDAR') { $m2++ }
$n2 = $j66; while ($BatLines[$n2] -notmatch '^:: HVM_CONVERT_RAW') { $n2++ }
$rut66 += @($BatLines[$l66..($m2 - 1)]) + @($BatLines[$j66..($n2 - 1)]) + @(':HVM_CONVERT_RAW', 'echo [CONVIERTE]', 'exit /b 0') + ($com65 -replace '^:HV_WARN_PASSTHRU$', ':HV_NADA66')
function Caso66([string]$n, [string]$vm, [string]$metodo, [bool]$bloquea, [string]$stdin, [string[]]$pre = @(), [string[]]$archivos = @('vmrs', 'vmgs')) {
    $d = Join-Path $OutDir ('hv66_' + $n); if (Test-Path -LiteralPath $d) { Remove-Item -LiteralPath $d -Recurse -Force }
    $h = Join-Path $d 'host'; New-Item -ItemType Directory -Force -Path (Join-Path $h 'Virtual Machines'), (Join-Path $d 'ev\Memory') | Out-Null
    $id = '11111111-2222-3333-4444-555555555555'; $u8 = New-Object Text.UTF8Encoding($false)
    foreach ($x in $archivos) { [IO.File]::WriteAllText((Join-Path $h ('Virtual Machines\' + $id + '.' + $x)), "estado $x") }
    [IO.File]::WriteAllLines((Join-Path $d 'vm.txt'), [string[]]@("$vm|$id|$h"), $u8)
    $b = $pre + @(('set "PSModulePath=' + $mod65 + ';%PSModulePath%"'), ('set "FAKE_HV=' + $d + '"'), ('set "HVM_VMNAME=' + $vm + '"'), 'set "HVM_VMNAME_PS=!HVM_VMNAME!"', "set `"HVM_METHOD=$metodo`"",
           ('set "HVM_EVIDENCE=' + $d + '\ev"'), 'set "HVM_VER=9.0"', 'call :HVM_LOCATE_BY_VMID')
    $log = Join-Path $OutDir 'harness_log.txt'; Remove-Item -LiteralPath $log -Force -ErrorAction SilentlyContinue
    $lk = $null; if ($bloquea) { $lk = [IO.File]::Open((Join-Path $h ('Virtual Machines\' + $id + '.vmrs')), 'Open', 'Read', 'None') }
    try { $o = Invoke-Harness ('h_hv66_' + $n) $b $rut66 $stdin } finally { if ($lk) { $lk.Close() } }
    $c = ''; if (Test-Path -LiteralPath (Join-Path $d 'llamadas.txt')) { $c = [IO.File]::ReadAllText((Join-Path $d 'llamadas.txt')) }
    $t = ''; if (Test-Path -LiteralPath $log) { $t = [IO.File]::ReadAllText($log) }
    return @{ o = $o; log = $t; hv = $c; f = (@(Get-ChildItem -LiteralPath (Join-Path $d 'ev\Memory') | Where-Object { $_.Name -ne 'FORMAT_NOTE.txt' } | ForEach-Object { $_.Name.Substring(36) } | Sort-Object) -join ',') }
}
$m66 = @()
$c = Caso66 'bien' 'Servidor de prueba F66' 'SAVE' $false "S`r`nN`r`n`r`n"
if ($c.f -ne '.vmgs,.vmrs' -or $c.o -notmatch 'Volcado de memoria completado' -or $c.o -notmatch '\[HASH\] HyperV_Memoria modo=\[\]' -or $c.hv -notmatch 'Start-VM Servidor de prueba F66') { $m66 += 'bien' }
$c = Caso66 'bloqueado' 'Servidor de prueba F66' 'SAVE' $true "`r`n`r`n`r`n"
if ($c.o -match 'Volcado de memoria completado' -or $c.log -match 'Volcado de memoria Hyper-V finalizado' -or $c.o -notmatch 'PERDER esa RAM' -or $c.hv -match 'Start-VM' -or $c.o -notmatch 'modo=\[PARCIAL\]' -or $c.log -notmatch 'NO SE OBTUVO MEMORIA') { $m66 += 'vmrs_bloqueado' }
$c = Caso66 'guardada' 'Servidor de prueba F66' 'SAVED' $true "`r`n`r`n`r`n"
if ($c.o -match 'Volcado de memoria completado' -or $c.hv -match 'Start-VM' -or $c.o -notmatch 'modo=\[PARCIAL\]') { $m66 += 'ya_guardada' }
$c = Caso66 'enie' 'Servidor Ñandú F66' 'SAVED' $false "`r`n`r`n`r`n" @('chcp 65001 >nul')
if ($c.f -ne '.vmgs,.vmrs' -or $c.o -notmatch 'Volcado de memoria completado') { $m66 += 'nombre_con_enie' }
$c = Caso66 'ninguno' 'Servidor de prueba F66' 'SAVE' $false "`r`n`r`n`r`n" @() @()
if ($c.o -notmatch 'No se encontraron archivos de estado' -or $c.o -notmatch 'sigue DETENIDA' -or $c.hv -match 'Start-VM') { $m66 += 'sin_archivos' }
Report 'F-66' 'Memoria de Hyper-V con un modulo falso: si el .vmrs no se copia no se declara volcado, el hash sale PARCIAL y no se arranca la VM por defecto; nombre con ene; sin archivos avisa de que la VM sigue detenida' ($m66.Count -eq 0) ("5 casos; fallos: [{0}]" -f ($m66 -join ','))

# ---- F-67 VMware: memoria, clon y reconstruccion con vmrun y vdiskmanager simulados --
# El modulo es el LITERAL del .bat y se recorre por sus menus. La VM es sintetica: textos en
# windows-1252, carpeta con tilde y ene, un snapshot y un disco fuera de su carpeta.
$i67 = [array]::IndexOf($BatLines, ':VM_VMWARE_MEM'); $j67 = [array]::IndexOf($BatLines, ':VMWARE_FIND_SNAPSHOT_MEMORY')
$k67 = $j67; while ($BatLines[$k67] -notmatch '^exit /b') { $k67++ }; $k67++; while ($BatLines[$k67] -notmatch '^exit /b') { if ($BatLines[$k67] -match '^:MENU') { break }; $k67++ }
if ($BatLines[$k67] -match '^:MENU') { $k67-- }
$bin67 = Join-Path $OutDir 'bin67'; New-Item -ItemType Directory -Force -Path $bin67 | Out-Null
Add-Type -TypeDefinition @'
using System; using System.IO; using System.Text;
public class P { public static int Main(string[] a) {
  string d = Environment.GetEnvironmentVariable("FAKE_VM"); Encoding l1 = Encoding.GetEncoding(1252);
  string on = d + "\\encendida.txt";
  if (a.Length == 0) return 0;
  if (a[0] == "list") { bool e = File.Exists(on); Console.WriteLine("Total running VMs: " + (e ? 1 : 0)); if (e) Console.WriteLine(File.ReadAllText(on, Encoding.UTF8)); return 0; }
  File.AppendAllText(d + "\\llamadas.txt", string.Join(" ", a) + "\r\n", Encoding.UTF8);
  if (a[0] == "-r") { File.Copy(a[1], a[4]); return 0; }
  string rc = Environment.GetEnvironmentVariable("FAKE_" + a[0].ToUpper());
  if (!string.IsNullOrEmpty(rc) && rc != "0") return int.Parse(rc);
  if (a[0] == "suspend") { string v = Path.GetDirectoryName(a[1]);
    File.WriteAllBytes(v + "\\Lab-77.vmss", new byte[4096]);
    File.WriteAllBytes(v + "\\Lab-77.vmem", new byte[int.Parse(Environment.GetEnvironmentVariable("FAKE_MEM") ?? "1048576")]);
    string t = File.ReadAllText(a[1], l1); File.WriteAllText(a[1], t.Replace("checkpoint.vmState = \"\"", "checkpoint.vmState = \"Lab-77.vmss\""), l1);
    File.Delete(on); }
  return 0; } }
'@ -OutputAssembly (Join-Path $bin67 'vmrun.exe') -OutputType ConsoleApplication
Copy-Item (Join-Path $bin67 'vmrun.exe') (Join-Path $bin67 'vdm.exe')
$com67 = @(':MENU_VM_VMWARE', ':MENU_VM', ':HV_ENV_QUERYFAIL', ':HV_MENU_SHOW', ':HV_NO_ENV', 'echo [MENU]', 'exit 0', ':RESOLVE_VMWARE', ':VMWARE_TOOLS_REPORT', ':HASH3_WARN', ':ACQ_VER', ':TOOL_VER_ONCE', ':LOG_CTX', ':ROBOCOPY_MISSING', ':QEMU_CONVERT', ':CHECK_RAW_SPACE', ':TIMEDIFF', ':ASK_HASH_ALGO', ':HASH_SHA256', ':WAIT', ':TRIM_DEST_SLASH', 'exit /b 0',
    ':VALIDATE_DEST_DIR', 'set "_VD_OK=1"', 'exit /b 0', ':DEST_VS_VM', 'set "_DVM_OK=1"', 'exit /b 0', ':UNIQUE_DIR', 'if not exist "!%~1!" mkdir "!%~1!"', 'exit /b 0', ':HASH3_CHECK', 'set "_H3_OK=1"', 'exit /b 0', ':UTCNOW', 'set "%~1=20261226_120000Z"', 'exit /b 0',
    ':LOG_CMD', '>>"%~dp0harness_log.txt" echo [CMD] %~1 rc=%~3', 'exit /b 0', ':HASH_EVIDENCE', 'echo [HASH] %~5 modo=[%~6]', 'exit /b 0') + (Get-Routine 'MARK_PARTIAL' 3) + (Get-Routine 'NORM_SEL' 1) + $acq49
$rut67 = @($BatLines[$i67..$k67]) + $com67
$l1 = [Text.Encoding]::GetEncoding(1252); $n67 = 'M' + [char]0xE1 + 'quina ' + [char]0xF1
function T67($p, [string[]]$t) { [IO.File]::WriteAllText($p, (($t -join "`r`n") + "`r`n"), $l1) }
function D67($dir, $n, $cid, $padre, $pcid, $ext) { T67 "$dir\$n.vmdk" @('# Disk DescriptorFile', 'version=1', 'encoding="windows-1252"', "CID=$cid", "parentCID=$pcid", 'createType="twoGbMaxExtentSparse"', $(if ($padre) { "parentFileNameHint=`"$padre.vmdk`"" } else { '# sin padre' }), "RW 2048 SPARSE `"$n-$ext.vmdk`""); [IO.File]::WriteAllText("$dir\$n-$ext.vmdk", "datos de $n") }
function Caso67([string]$n, [string]$modulo, [string]$estado, [string]$stdin, [string[]]$pre = @(), [string]$bloquea = '', [switch]$Fuera, [switch]$MemFuera) {
    $d = Join-Path $OutDir ('vmw_' + $n); if (Test-Path -LiteralPath $d) { Remove-Item -LiteralPath $d -Recurse -Force }
    $v = Join-Path $d $n67; $f = Join-Path $d 'fuera'; $ap = Join-Path $d 'app\VMware'; New-Item -ItemType Directory -Force -Path $v, $f, $ap, "$d\ev" | Out-Null
    D67 $v $n67 'aaaa0001' '' 'ffffffff' 's001'; D67 $v "$n67-000001" 'bbbb0001' $n67 'aaaa0001' 's001'
    $vs = ''; if ($estado -eq 'suspendida') { $vs = 'Lab-77.vmss'; [IO.File]::WriteAllBytes("$v\Lab-77.vmss", (New-Object byte[] 4096)) }
    if ($estado -ne 'apagada') { [IO.File]::WriteAllBytes("$v\Lab-77.vmem", (New-Object byte[] 1048576)) }
    foreach ($x in @('Lab-Snapshot1.vmsn', 4096), @('Lab-Snapshot1.vmem', 1048576)) { [IO.File]::WriteAllBytes("$v\" + $x[0], (New-Object byte[] $x[1])) }
    $t = @('.encoding = "windows-1252"', 'memsize = "1"', "checkpoint.vmState = `"$vs`"", 'scsi0:0.present = "TRUE"', "scsi0:0.fileName = `"$n67-000001.vmdk`"")
    if ($Fuera) { D67 $f 'datos' 'cccc0001' '' 'ffffffff' 'f001'; $t += "scsi0:1.fileName = `"$f\datos.vmdk`"" }
    if ($MemFuera) { $t += "workingDir = `"$f`""; Get-ChildItem -LiteralPath $v | Where-Object { $_.Extension -match '^\.(vmem|vmss|vmsn)$' } | Move-Item -Destination $f }
    T67 "$v\Lab.vmx" $t; [IO.File]::WriteAllText("$v\vmware.log", 'log')
    T67 "$v\Lab.vmsd" @('.encoding = "windows-1252"', 'snapshot0.uid = "1"', 'snapshot0.filename = "Lab-Snapshot1.vmsn"', ('snapshot0.displayName = "Migraci' + [char]0xF3 + 'n"'), "snapshot0.disk0.fileName = `"$n67.vmdk`"", 'snapshot0.disk0.node = "scsi0:0"', 'snapshot.numSnapshots = "1"')
    T67 "$ap\inventory.vmls" @('.encoding = "windows-1252"', "vmlist1.config = `"$v\Lab.vmx`"", 'vmlist1.DisplayName = "Lab"')
    if ($estado -eq 'encendida') { [IO.File]::WriteAllText("$d\encendida.txt", "$v\Lab.vmx", (New-Object Text.UTF8Encoding($false))) }
    if ($estado -eq 'encendida' -or $estado -eq 'huerfano') { New-Item -ItemType Directory -Force -Path "$v\$n67-000001.vmdk.lck", "$v\$n67.vmdk.lck" | Out-Null }
    $b = @(('set "FAKE_VM=' + $d + '"'), ('set "APPDATA=' + $d + '\app"'), ('set "DEFAULT_DEST=' + $d + '\ev"'), ('set "VMMETA_PS1=' + $Root + '\Sistema\lib\vm_meta.ps1"'), 'set "PS_AVAILABLE=1"', 'set "HAS_ROBOCOPY=1"', 'set "_WAIT_MODE=PING"',
           ('set "VMRUN_EXE=' + $bin67 + '\vmrun.exe"'), ('set "VMDK_EXE=' + $bin67 + '\vdm.exe"'), 'set "FAKE_SUSPEND="', 'set "FAKE_START="', 'set "FAKE_MEM="') + $pre + @("call :$modulo")
    $log = Join-Path $OutDir 'harness_log.txt'; Remove-Item -LiteralPath $log -Force -ErrorAction SilentlyContinue
    $lk = $null; if ($bloquea) { $lk = [IO.File]::Open("$v\$bloquea", 'Open', 'Read', 'None') }
    try { $o = Invoke-Harness ('h_vmw_' + $n) $b $rut67 ($stdin + ("`r`n" * 12)) } finally { if ($lk) { $lk.Close() } }
    $c = ''; if (Test-Path -LiteralPath "$d\llamadas.txt") { $c = [IO.File]::ReadAllText("$d\llamadas.txt") }
    $g = ''; if (Test-Path -LiteralPath $log) { $g = [IO.File]::ReadAllText($log) }
    $fs = @(Get-ChildItem -LiteralPath "$d\ev" -Recurse | Where-Object { -not $_.PSIsContainer } | ForEach-Object { $_.FullName.Substring("$d\ev\VMware\$n67\".Length) } | Sort-Object)
    [IO.File]::WriteAllText("$d\salida.txt", "$o`r`n--- diario`r`n$g`r`n--- llamadas`r`n$c`r`n--- archivos`r`n" + ($fs -join "`r`n"))
    return @{ o = $o; log = $g; vm = $c; f = $fs; m = (@($fs | Where-Object { $_ -like 'Memory\*' } | ForEach-Object { $_.Substring(7) }) -join ',') }
}
$m67 = @(); $nl = "`r`n"
$c = Caso67 'encendida' 'VM_VMWARE_MEM' 'encendida' "1${nl}${nl}S${nl}N${nl}"
if ($c.m -ne 'Lab-77.vmem,Lab-77.vmss' -or $c.vm -notmatch 'suspend' -or $c.vm -match 'start' -or $c.o -notmatch 'VMware_Memoria modo=\[\]' -or $c.log -notmatch 'queda SUSPENDIDA') { $m67 += 'encendida' }
$c = Caso67 'denegada' 'VM_VMWARE_MEM' 'encendida' "1${nl}${nl}N${nl}"
if ($c.m -or $c.vm -or $c.o -match 'ya estaba SUSPENDIDA|suspendida\^?\)' -or $c.o -notmatch 'de todas formas') { $m67 += 'denegada' }
$c = Caso67 'caliente' 'VM_VMWARE_MEM' 'encendida' "1${nl}${nl}N${nl}S${nl}"
if ($c.m -ne 'Lab-77.vmem' -or $c.o -notmatch 'modo=\[PARCIAL\]') { $m67 += 'caliente' }
$c = Caso67 'suspendida' 'VM_VMWARE_MEM' 'suspendida' "1${nl}${nl}"
if ($c.m -ne 'Lab-77.vmem,Lab-77.vmss' -or $c.vm -or $c.o -notmatch 'ya estaba SUSPENDIDA' -or $c.o -match 'Reanudar la|reanudar la' -or $c.o -notmatch 'modo=\[\]') { $m67 += 'suspendida_sin_candado' }
$c = Caso67 'huerfano' 'VM_VMWARE_MEM' 'huerfano' "1${nl}${nl}"
if ($c.m -or $c.o -match 'esta(ba)? SUSPENDIDA' -or $c.o -notmatch 'no queda acreditado') { $m67 += 'candado_huerfano' }
$c = Caso67 'falla' 'VM_VMWARE_MEM' 'encendida' "1${nl}${nl}S${nl}" @('set "FAKE_SUSPEND=255"')
if ($c.m -or $c.o -notmatch 'vmrun suspend devolvi.{1,3} 255' -or $c.vm -match 'start') { $m67 += 'suspend_falla' }
$c = Caso67 'bloqueada' 'VM_VMWARE_MEM' 'suspendida' "1${nl}${nl}" @() 'Lab-77.vmem'
if ($c.o -match 'No se encontraron archivos' -or $c.o -notmatch 'modo=\[PARCIAL\]' -or $c.m -ne 'Lab-77.vmss') { $m67 += 'vmem_bloqueado' }
$c = Caso67 'corta' 'VM_VMWARE_MEM' 'encendida' "1${nl}${nl}S${nl}${nl}" @('set "FAKE_MEM=1000"', 'set "AMB_ESPERA=3"')
if ($c.o -notmatch 'modo=\[PARCIAL\]' -or $c.o -notmatch 'PERDER esa RAM' -or $c.vm -match 'start') { $m67 += 'ram_corta' }
$c = Caso67 'arranque' 'VM_VMWARE_MEM' 'encendida' "1${nl}${nl}S${nl}S${nl}" @('set "FAKE_START=255"')
if ($c.vm -notmatch 'start' -or $c.o -match 'quina virtual iniciada' -or $c.o -notmatch 'NO se reanud') { $m67 += 'start_falla' }
$c = Caso67 'apagada' 'VM_VMWARE_MEM' 'apagada' "1${nl}${nl}"
if ($c.m -ne 'Lab-Snapshot1.vmem,Lab-Snapshot1.vmsn' -or $c.o -notmatch 'pertenecen a snapshots' -or $c.vm) { $m67 += 'apagada' }
Report 'F-67' 'Memoria de VMware con vmrun simulado: estado medido, suspension denegada o fallida, .vmem retenido o corto, arranque fallido, candado huerfano y nombres con tilde' ($m67.Count -eq 0) ("10 casos; fallos: [{0}]" -f ($m67 -join ','))

# ---- F-68 VMware: clon completo y selectivo, y reconstruccion de un snapshot -----------
$m68 = @()
$c = Caso67 'clon_todo' 'VM_VMWARE_CLONE_FULL' 'apagada' "1${nl}${nl}${nl}"
if (@($c.f | Where-Object { $_ -like 'Clon_Completo_VMware\VM\*' }).Count -ne 9 -or $c.o -notmatch 'VM copiada a' -or $c.o -notmatch 'Copia_ClonCompleto modo=\[\]') { $m68 += 'clon_todo' }
# Con la VM abierta VMware tiene carpetas .lck: copiadas al clon, VMware se niega a abrirlo.
$c = Caso67 'clon_lck' 'VM_VMWARE_CLONE_FULL' 'huerfano' "1${nl}${nl}${nl}" @(('md "' + $OutDir + '\vmw_clon_lck\' + $n67 + '\Lab.vmx.lck"'), ('echo x>"' + $OutDir + '\vmw_clon_lck\' + $n67 + '\Lab.vmx.lck\M1.lck"'))
if (($c.f -match '\.lck') -or @(Get-ChildItem -LiteralPath "$OutDir\vmw_clon_lck\ev" -Recurse | Where-Object { $_.Name -like '*.lck' }).Count -or @($c.f | Where-Object { $_ -like 'Clon_Completo_VMware\VM\*' }).Count -ne 10 -or $c.log -notmatch 'no se copian los candados') { $m68 += 'clon_sin_candados' }
$c = Caso67 'clon_sel' 'VM_VMWARE_CLONE_FULL' 'apagada' "1${nl}2${nl}${nl}"
$q = @($c.f | Where-Object { $_ -like 'Clon_Completo_VMware\VM\*' })
if ($q.Count -ne 8 -or ($q -match 'vmware.log') -or -not ($q -match 'Snapshot1.vmem') -or $c.o -match 'INCOMPLETO') { $m68 += 'clon_selectivo' }
$c = Caso67 'clon_fuera' 'VM_VMWARE_CLONE_FULL' 'apagada' "1${nl}${nl}${nl}" @() '' -Fuera
if (@($c.f | Where-Object { $_ -like 'Clon_Completo_VMware\Discos_Externos\1\datos*' }).Count -ne 2 -or $c.o -notmatch 'sigue apuntando a los ORIGINALES') { $m68 += 'clon_disco_externo' }
$c = Caso67 'clon_memfuera' 'VM_VMWARE_CLONE_FULL' 'suspendida' "1${nl}${nl}${nl}" @() '' -MemFuera
if (@($c.f | Where-Object { $_ -match 'Discos_Externos\\1\\Lab-(77\.vmss|77\.vmem|Snapshot1\.vmsn|Snapshot1\.vmem)$' }).Count -ne 4 -or $c.o -match 'INCOMPLETO' -or $c.log -notmatch 'Clon completo VMware finalizado') { $m68 += 'clon_memoria_fuera' }
$c = Caso67 'clon_memsel' 'VM_VMWARE_CLONE_FULL' 'suspendida' "1${nl}2${nl}${nl}" @() '' -MemFuera
if (@($c.f | Where-Object { $_ -match 'Discos_Externos\\1\\Lab-' }).Count -ne 4 -or $c.o -match 'INCOMPLETO') { $m68 += 'clon_selectivo_memoria_fuera' }
$c = Caso67 'clon_bloq' 'VM_VMWARE_CLONE_FULL' 'apagada' "1${nl}${nl}${nl}" @() 'Lab-Snapshot1.vmem'
if ($c.o -match 'VM copiada a' -or -not ($c.f -match 'CLON_INCOMPLETO_PARCIAL')) { $m68 += 'clon_copia_falla' }
$c = Caso67 'rec_snap' 'VM_VMWARE_RECONSTRUCT' 'apagada' "1${nl}2${nl}${nl}"
if ($c.vm -notmatch "-r .*\\$n67\.vmdk -t 0 .*$n67`_reconstruido\.vmdk" -or $c.o -notmatch 'el estado del snapshot' -or -not ($c.f -match 'Memory\\Lab-Snapshot1\.vmem')) { $m68 += 'reconstruir_snapshot' }
$c = Caso67 'rec_act' 'VM_VMWARE_RECONSTRUCT' 'apagada' "1${nl}1${nl}${nl}"
if ($c.vm -notmatch '-000001_estado_actual\.vmdk' -or $c.o -notmatch 'el estado ACTUAL de la VM, no un snapshot' -or ($c.f -match 'Memory\\')) { $m68 += 'reconstruir_actual' }
Report 'F-68' 'VMware con discos sinteticos: el clon copia en sus dos modos, dice si falta algo y separa los discos externos; reconstruir distingue el estado de un snapshot del estado actual' ($m68.Count -eq 0) ("9 casos; fallos: [{0}]" -f ($m68 -join ','))

# ---- F-69 VirtualBox: disco elegido en un snapshot, discos externos y configuracion -------
# Modulos de disco y de clon completo LITERALES, recorridos por sus menus, con un VBoxManage
# simulado que responde lo que hay en unos .txt y "clona" escribiendo el UUID que recibio.
$bin69 = Join-Path $OutDir 'bin69'; New-Item -ItemType Directory -Force -Path $bin69 | Out-Null
Add-Type -TypeDefinition @'
using System; using System.IO;
public class V { public static int Main(string[] a) {
  string d = Environment.GetEnvironmentVariable("FAKE_VB") + "\\"; string op = a.Length > 0 ? a[0] : ""; string f = "";
  if (op == "list") f = a[1] + ".txt";
  if (op == "showvminfo") f = a[1].StartsWith("ForensicTemp_") ? "info_tmp.txt" : "info.txt";
  if (op == "snapshot") f = "snaps.txt";
  if (op == "clonemedium") File.WriteAllText(a[2], "MEDIO " + a[1]);
  if (f != "" && File.Exists(d + f)) Console.Write(File.ReadAllText(d + f));
  return 0; } }
'@ -OutputAssembly (Join-Path $bin69 'VBoxManage.exe') -OutputType ConsoleApplication
function Tramo69([string]$de, [string]$a) { $x = [array]::IndexOf($BatLines, ":$de"); $y = [array]::IndexOf($BatLines, ":$a"); return $BatLines[$x..($y - 1)] }
$rut69 = @(Tramo69 'VBOX_LIST_SNAPSHOTS' 'VBOX_ASK_WORKAREA') + @(Tramo69 'VBOX_LOAD_HDDS' 'VBOX_CLOSEMEDIUM') + @(Tramo69 'VBOX_HDD_PUSH' 'ASK_VMWARE_SNAPSHOT_MODE') + @(Tramo69 'VBOX_PROBE' 'RESOLVE_VMWARE') + @(Tramo69 'VBOX_GET_VMSTATE' 'VBOX_MEM') + @(Tramo69 'VBOX_HANDLE_VM_RUNNING' 'VM_VMWARE') + @(Tramo69 'VBOX_MEM' 'VBOX_HANDLE_VM_RUNNING') +
         (Get-Routine 'NORM_SEL' 1) + (Get-Routine 'MARK_PARTIAL' 3) + (Get-Routine 'HDRLEN' 1) + $acq49 +
         @(':MENU_VM_VBOX', 'echo [MENU]', 'exit 0', ':RESOLVE_VBOX', ':LOG_CTX', ':VBOX_CFG_WATCH', ':VBOX_CLOSEMEDIUM', ':ACQ_VER', ':QEMU_CONVERT', ':ROBOCOPY_MISSING', ':HASH3_WARN', ':TRIM_DEST_SLASH', 'exit /b 0',
           ':ASK_VBOX_SNAPSHOT_MODE', 'set /p VB_SNAP_MODE=', 'exit /b 0', ':VBOX_ASK_WORKAREA', 'set "_vbcs_wa_abort=0"', 'exit /b 0', ':VALIDATE_DEST_DIR', 'set "_VD_OK=1"', 'exit /b 0', ':DEST_VS_VM', 'set "_DVM_OK=1"', 'exit /b 0', ':SANITIZE_NAME', 'set "_SN_OUT=%~1"', 'exit /b 0', ':SANITIZE_NAME_IN', 'set "_SN_OUT=!_sn_in!"', 'exit /b 0',
           ':ENSURE_DIR', 'if not exist "%~1" mkdir "%~1"', 'set "_ED_OK=1"', 'exit /b 0', ':UNIQUE_DIR', 'exit /b 0', ':UTCNOW', 'set "%~1=20261226_120000Z"', 'exit /b 0', ':HASH_EVIDENCE', 'echo [HASH] %~5 modo=[%~6]', 'exit /b 0')
if ([array]::IndexOf($BatLines, ':VMW_META') -ge 0) { $rut69 += (Get-Routine 'VMW_META' 3) + (Get-Routine 'CLON_COPIAR_EXT' 2) + (Get-Routine 'CLON_TESTIGO' 1) }
if ([array]::IndexOf($BatLines, ':VBOX_SNAPFLDR') -ge 0) { $rut69 += Get-Routine 'VBOX_SNAPFLDR' 2 }
function Caso69([string]$n, [string]$modulo, [string]$stdin, [hashtable]$t, [string[]]$disk, [switch]$Bloquea) {
    $d = Join-Path $OutDir ('vbx_' + $n); if (Test-Path -LiteralPath $d) { Remove-Item -LiteralPath $d -Recurse -Force }
    New-Item -ItemType Directory -Force -Path "$d\ev", "$d\vm\Snapshots" | Out-Null
    foreach ($x in $disk) { New-Item -ItemType Directory -Force -Path (Split-Path "$d\$x") | Out-Null; [IO.File]::WriteAllText("$d\$x", "contenido de $x") }
    foreach ($k in $t.Keys) { [IO.File]::WriteAllText("$d\$k", $t[$k].Replace('@E', $d.Replace('\', '\\')).Replace('@D', $d)) }
    $b = @(('set "FAKE_VB=' + $d + '"'), ('set "DEFAULT_DEST=' + $d + '\ev"'), ('set "VBOX_EXE=' + $bin69 + '\VBoxManage.exe"'), 'set "VBOX_CLONE_SUBCMD=clonemedium"', 'set "QEMU_IMG="', 'set "HAS_ROBOCOPY=1"', 'set "PS_AVAILABLE=1"', ('set "VMMETA_PS1=' + $Root + '\Sistema\lib\vm_meta.ps1"'), "goto $modulo")
    $log = Join-Path $OutDir 'harness_log.txt'; Remove-Item -LiteralPath $log -Force -ErrorAction SilentlyContinue
    $lk = $null; if ($Bloquea) { $lk = [IO.File]::Open("$d\vm\Lab.vbox", 'Open', 'Read', 'None') }
    try { $o = Invoke-Harness ('h_vbx_' + $n) $b $rut69 ($stdin + ("`r`n" * 12)) } finally { if ($lk) { $lk.Close() } }
    $g = ''; if (Test-Path -LiteralPath $log) { $g = [IO.File]::ReadAllText($log) }
    $fs = @{}; Get-ChildItem -LiteralPath "$d\ev" -Recurse | Where-Object { -not $_.PSIsContainer } | ForEach-Object { $fs[($_.FullName.Substring("$d\ev\VirtualBox\Lab\".Length) -replace '^Clon_Completo_VirtualBox\\', '')] = [IO.File]::ReadAllText($_.FullName) }
    [IO.File]::WriteAllText("$d\salida.txt", "$o`r`n--- diario`r`n$g`r`n--- archivos`r`n" + (($fs.Keys | Sort-Object) -join "`r`n"))
    return @{ o = $o; log = $g; f = $fs }
}
function Hdd69([string]$u, [string]$ruta, [string]$padre = 'base') { return "UUID:           $u`r`nParent UUID:    $padre`r`nLocation:       @D\$ruta`r`nStorage format: VDI`r`n`r`n" }
$cab69 = "name=`"Lab`"`r`nVMState=`"poweroff`"`r`nCfgFile=`"@D\vm\Lab.vbox`"`r`nSnapFldr=`"@E\\vm\\Snapshots`"`r`n"
$x69 = '<?xml version="1.0"?><VirtualBox xmlns="http://www.virtualbox.org/"><Machine><Snapshot><StorageControllers><StorageController><AttachedDevice type="HardDisk" port="3"><Image uuid="{S1}"/></AttachedDevice><AttachedDevice type="DVD"><Image uuid="{ISO}"/></AttachedDevice></StorageController></StorageControllers></Snapshot></Machine></VirtualBox>'
$inv69 = (Hdd69 'd1' 'vm\uno.vdi') + (Hdd69 'd2' 'vm\dos.vdi') + (Hdd69 'c1' 'tmp\uno.vdi') + (Hdd69 'c2' 'tmp\dos.vdi')
$b69 = @{ 'vms.txt' = "`"Lab`" {11111111-1111-1111-1111-111111111111}`r`n"; 'snaps.txt' = "SnapshotName=`"antes`"`r`nSnapshotUUID=`"s1`"`r`n"; 'hdds.txt' = $inv69
          'info.txt' = $cab69 + "`"SATA-ImageUUID-0-0`"=`"iso`"`r`n`"SATA-ImageUUID-1-0`"=`"d1`"`r`n`"SATA-ImageUUID-2-0`"=`"d2`"`r`n"
          'info_tmp.txt' = "`"SATA-ImageUUID-0-0`"=`"iso`"`r`n`"SATA-ImageUUID-1-0`"=`"c1`"`r`n`"SATA-ImageUUID-2-0`"=`"c2`"`r`n" }
function Con69([hashtable]$cambios) { $h = $b69.Clone(); foreach ($k in $cambios.Keys) { $h[$k] = $cambios[$k] }; return $h }
$m69 = @(); $nl = "`r`n"; $ds = @('vm\uno.vdi', 'vm\dos.vdi', 'vm\Lab.vbox', 'vm\Snapshots\{x}.vdi')
$c = Caso69 'snap2' 'VBOX_DISK' "1${nl}3${nl}1${nl}2${nl}${nl}1${nl}" $b69 $ds
if (@($c.f.Values | Where-Object { $_ -eq 'MEDIO c2' }).Count -ne 1 -or @($c.f.Values | Where-Object { $_ -match 'MEDIO (c1|iso)' }).Count) { $m69 += 'snapshot_disco2' }
$c = Caso69 'snap_sin' 'VBOX_DISK' "1${nl}3${nl}1${nl}2${nl}${nl}1${nl}" (Con69 @{ 'info_tmp.txt' = "`"SATA-ImageUUID-1-0`"=`"c1`"`r`n" }) $ds
if (@($c.f.Values | Where-Object { $_ -match '^MEDIO' }).Count -or $c.log -notmatch 'NO se extrae otro en su lugar') { $m69 += 'snapshot_sin_ese_disco' }
$c = Caso69 'cfg' 'VBOX_DISK' "1${nl}1${nl}2${nl}${nl}1${nl}" $b69 $ds -Bloquea
if (@($c.f.Values | Where-Object { $_ -eq 'MEDIO d2' }).Count -ne 1 -or $c.log -match 'Configuracion VirtualBox preservada' -or $c.log -notmatch 'SIN el \.vbox' -or $c.log -match 'Se incluyen .*\.sav' -or $c.log -notmatch 'Ningun estado guardado') { $m69 += 'vbox_bloqueado_y_sav' }
# La carpeta de snapshots es SnapFldr y llega con las barras duplicadas, como en VirtualBox 7.2.22.
$sv = $ds + @('vm\Snapshots\2026-12-26T10.sav')
$c = Caso69 'modo1_snaps' 'VBOX_DISK' "1${nl}1${nl}2${nl}${nl}1${nl}" $b69 $sv
if ($c.f['Snapshots\2026-12-26T10.sav'] -ne 'contenido de vm\Snapshots\2026-12-26T10.sav' -or -not $c.f['Snapshots\{x}.vdi'] -or $c.log -notmatch '2 archivos en .*Se incluyen 1 estados guardados') { $m69 += 'modo1_copia_snapshots' }
$c = Caso69 'modo1_sinfldr' 'VBOX_DISK' "1${nl}1${nl}2${nl}${nl}1${nl}" (Con69 @{ 'info.txt' = ($b69['info.txt'] -replace 'SnapFldr=.*\r\n|CfgFile=.*\r\n', '') }) $sv
if ($c.log -notmatch 'No se pudo determinar la carpeta de snapshots' -or $c.log -notmatch 'SIN la configuracion de la VM') { $m69 += 'aviso_que_no_salia' }
$c = Caso69 'mem_sav' 'VBOX_MEM' "1${nl}${nl}" (Con69 @{ 'info.txt' = ($b69['info.txt'] -replace 'poweroff', 'saved') }) $sv
if ($c.f['Memory\2026-12-26T10.sav'] -ne 'contenido de vm\Snapshots\2026-12-26T10.sav' -or $c.o -notmatch 'VirtualBox_EstadoGuardado modo=\[\]') { $m69 += 'memoria_suspendida' }
$dx = @('vm\Lab.vbox', 'vm\uno.vdi', 'a\datos.vdi', 'b\datos.vdi', 'c\trozos-s001.vmdk', 'c\trozos-s002.vmdk', 'd\soloensnapshot.vdi')
$hx = (Hdd69 'd1' 'a\datos.vdi') + (Hdd69 'd2' 'b\datos.vdi') + (Hdd69 'd3' 'c\trozos.vmdk') + (Hdd69 's1' 'd\soloensnapshot.vdi') + (Hdd69 'd4' 'vm\uno.vdi')
$tx = Con69 @{ 'vm\Lab.vbox' = $x69; 'hdds.txt' = $hx; 'c_desc.txt' = ''; 'info.txt' = $cab69 + "`"S-ImageUUID-1-0`"=`"d1`"`r`n`"S-ImageUUID-2-0`"=`"d2`"`r`n`"S-ImageUUID-3-0`"=`"d3`"`r`n`"S-ImageUUID-4-0`"=`"d4`"`r`n" }
$desc = "# Disk DescriptorFile`r`nversion=1`r`nCID=aaaa0001`r`nparentCID=ffffffff`r`ncreateType=`"twoGbMaxExtentSparse`"`r`nRW 2048 SPARSE `"trozos-s001.vmdk`"`r`nRW 2048 SPARSE `"trozos-s002.vmdk`"`r`n"
$tx['c\trozos.vmdk'] = $desc
$c = Caso69 'externos' 'VBOX_CLONE_FULL' "1${nl}${nl}" $tx $dx
$ex = @($c.f.Keys | Where-Object { $_ -like 'Discos_Externos\*' })
if ($ex.Count -ne 6 -or -not ($c.f.Values -contains 'contenido de a\datos.vdi') -or -not ($c.f.Values -contains 'contenido de b\datos.vdi') -or -not ($ex -match 'trozos-s002') -or -not ($ex -match 'soloensnapshot') -or ($c.f.Keys -match 'CLON_INCOMPLETO')) { $m69 += 'externos' }
$c = Caso69 'falta_pieza' 'VBOX_CLONE_FULL' "1${nl}${nl}" $tx @($dx | Where-Object { $_ -notmatch 's002' })
if (-not ($c.f.Keys -match 'CLON_INCOMPLETO') -or $c.o -notmatch 'Clon INCOMPLETO' -or $c.o -notmatch 'VirtualBox_Copia_ClonCompleto modo=\[PARCIAL\]' -or $c.log -match 'Clon completo VirtualBox finalizado') { $m69 += 'falta_una_pieza' }
$c = Caso69 'sin_inventario' 'VBOX_CLONE_FULL' "1${nl}${nl}" (Con69 @{ 'hdds.txt' = '' }) $ds
if ($c.log -match 'todos los medios|estan bajo su propia carpeta' -or -not ($c.f.Keys -match 'CLON_INCOMPLETO')) { $m69 += 'sin_inventario' }
$c = Caso69 'dentro' 'VBOX_CLONE_FULL' "1${nl}${nl}" (Con69 @{ 'vm\Lab.vbox' = $x69; 'hdds.txt' = $inv69 + (Hdd69 's1' 'vm\Snapshots\{x}.vdi' 'd1') }) $ds
if ($c.log -notmatch 'los 3 discos localizados' -or ($c.f.Keys -match 'CLON_INCOMPLETO|Discos_Externos') -or $c.o -notmatch 'VirtualBox_Copia_ClonCompleto modo=\[\]' -or $c.log -notmatch 'Clon completo VirtualBox finalizado') { $m69 += 'todo_dentro' }
Report 'F-69' 'VirtualBox: "solo un snapshot" entrega el disco elegido o ninguno; el clon reune discos externos con el mismo nombre, por piezas o usados solo en un snapshot, y dice INCOMPLETO si no lo pudo comprobar; .vbox y .sav solo se dan por copiados si lo estan' ($m69.Count -eq 0) ("10 casos; fallos: [{0}]" -f ($m69 -join ','))

# ---- F-70 volcado de RAM: abortado, con error o truncado no se da por completo ---------
# Modulo LITERAL con una herramienta simulada: aqui nunca se lee la RAM del equipo.
$i70 = [array]::IndexOf($BatLines, ':CONFIG_VOLCADO'); $j70 = [array]::IndexOf($BatLines, ':MENU_ADQUISICION')
$ram70 = @(':MENU_VOLCADO', ':MENU_PRINCIPAL', ':RAM_TOOL_MISSING', 'echo [MENU]', 'exit 0', ':VALIDATE_DEST_DIR', 'set "_VD_OK=1"', 'exit /b 0', ':WARN_DEST_SAME_VOLUME', 'set "_WDS_OK=1"', 'exit /b 0', ':TRIM_DEST_SLASH', ':SANITIZE_FILENAME', 'exit /b 0',
    ':CHECK_FREE_SPACE', 'set "_CFS_OK=1"', 'exit /b 0', ':GET_SYSTEM_RAM', 'set "_ram_installed=17120000000"', 'exit /b 0', ':NEWGUID', 'set "%~1=g70"', 'exit /b 0', ':UTCNOW', 'set "%~1=20261226_120000Z"', 'exit /b 0', ':HASH_EVIDENCE', 'echo [HASH] %~nx2 modo=[%~6]', 'exit /b 0',
    ':ACQUIRE', 'if not "%AMB_T_BYTES%"=="0" fsutil file createnew "!DEST!\!MEM_NAME!" %AMB_T_BYTES% >nul', 'if not "%AMB_T_BYTES%"=="0" fsutil sparse setflag "!DEST!\!MEM_NAME!" >nul 2>&1', 'exit /b %AMB_T_RC%') + (Get-Routine 'MARK_PARTIAL' 3)
function Caso70([string]$n, [string]$bytes, [int]$rc) {
    $d = Join-Path $OutDir ('ram_' + $n); if (Test-Path -LiteralPath $d) { Remove-Item -LiteralPath $d -Recurse -Force }; New-Item -ItemType Directory -Force -Path "$d\Volcados\RAM\winpmem" | Out-Null
    [IO.File]::WriteAllText("$d\Volcados\RAM\winpmem\winpmem_mini_x64_rc2.exe", 'simulada')
    $log = Join-Path $OutDir 'harness_log.txt'; Remove-Item -LiteralPath $log -Force -ErrorAction SilentlyContinue
    $env:AMB_T_BYTES = $bytes; $env:AMB_T_RC = "$rc"
    $o = Invoke-Harness ('h_ram_' + $n) @(('set "BASE_PATH=' + $d + '"'), ('set "DEFAULT_DEST=' + $d + '\ev"'), 'set "RAM_TOOL=WinPmem64"', 'set "RAM_DUMP_DONE="', 'goto CONFIG_VOLCADO') (@($BatLines[$i70..($j70 - 1)]) + $ram70) ("`r`n" * 12)
    $env:AMB_T_BYTES = $null; $env:AMB_T_RC = $null
    $f = @(Get-ChildItem -LiteralPath "$d\ev" -Recurse | Where-Object { -not $_.PSIsContainer } | ForEach-Object { $_.Name })
    Remove-Item -LiteralPath $d -Recurse -Force
    return @{ o = $o; log = [IO.File]::ReadAllText($log); f = ($f -join ',') }
}
$m70 = @()
$c = Caso70 'bien' '17179869184' 0; if ($c.f -ne 'memdump.raw' -or $c.log -notmatch 'Volcado de RAM completado' -or $c.o -notmatch 'memdump\.raw modo=\[\]') { $m70 += 'completo' }
$c = Caso70 'corto' '4294967296' 0; if ($c.f -ne 'memdump_PARCIAL.raw' -or $c.log -match 'Volcado de RAM completado|esperable' -or $c.log -notmatch 'POSIBLEMENTE TRUNCADO' -or $c.o -notmatch 'modo=\[PARCIAL\]') { $m70 += 'truncado_con_codigo_0' }
$c = Caso70 'error' '17179869184' 1; if ($c.f -ne 'memdump_PARCIAL.raw' -or $c.o -notmatch 'modo=\[PARCIAL\]' -or $c.log -match 'Volcado de RAM completado') { $m70 += 'codigo_de_error' }
$c = Caso70 'aborto' '1048576' 2; if ($c.f -ne 'memdump_PARCIAL.raw' -or $c.log -notmatch 'hasta el aborto: 1048576' -or $c.o -match '\[HASH\]') { $m70 += 'abortado' }
Report 'F-70' 'Volcado de RAM simulado: completo se registra; menor que la RAM del equipo, con codigo de error o abortado queda como _PARCIAL y su informe de hash lo dice' ($m70.Count -eq 0) ("4 casos; fallos: [{0}]" -f ($m70 -join ','))

# ---- F-71 reloj del diario tras un salto hacia delante ------------------------------------
# :UTCNOW LITERAL con el reloj local simulado (nunca se cambia la hora del equipo): salta una
# hora, como al entrar el horario de verano. La marca Z tiene que seguir siendo la UTC real.
$b71 = @('set "PS_AVAILABLE=1"', 'set "SEG=3600"', 'call :UTCNOW A', 'set "SEG=3660"', 'call :UTCNOW B', 'set "SEG=7260"', 'call :UTCNOW C', 'set "SEG=60"', 'call :UTCNOW D', 'echo A=!A! B=!B! C=!C! D=!D!',
         'set "_TSB_KIND=Z"', 'set "_TSB_LOCAL=5000"', 'set "_TSB_DATE=!DATE!"', 'set "PS_AVAILABLE="', 'set "HAS_WMIC="', 'set "SEG=10"', 'call :UTCNOW E', 'echo E=!E!')
$t71 = [DateTime]::UtcNow
$o = Invoke-Harness 'h_reloj71' $b71 (@(Get-Routine 'UTCNOW' 1) + @($BatLines[([array]::IndexOf($BatLines, ':UTCNOW') + 1)..([array]::IndexOf($BatLines, ':UTCNOW_SEGS') - 1)] | Select-Object -Skip ((Get-Routine 'UTCNOW' 1).Count - 1)) + @(':UTCNOW_SEGS', 'set "%~1=!SEG!"', 'exit /b 0') + @(Get-Routine 'UTCNOW_BASE' 2))
$h71 = @{}; foreach ($m in [regex]::Matches($o, '\b([ABCD])=(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)Z')) { $h71[$m.Groups[1].Value] = [DateTime]::ParseExact($m.Groups[2].Value, 'yyyy-MM-ddTHH:mm:ss', [Globalization.CultureInfo]::InvariantCulture) }
$d71 = @('A', 'B', 'C', 'D' | ForEach-Object { if ($h71.ContainsKey($_)) { [int]($h71[$_] - $t71).TotalSeconds } else { 99999 } })
$ok71 = ($d71[0] -ge -2 -and $d71[0] -lt 40) -and ([Math]::Abs($d71[1] - $d71[0] - 60) -le 1) -and ($d71[2] -ge -2 -and $d71[2] -lt 60) -and ($d71[3] -ge -2 -and $d71[3] -lt 60) -and ($o -match 'E=\S*_HORALOCAL_SIN_ZONA')
Report 'F-71' 'Reloj del diario: tras un salto de una hora hacia delante o hacia atras la marca Z sigue siendo la UTC real; si no se puede volver a medir, la hora se etiqueta como local' $ok71 ("desfase en s tras: base {0}, +60 s {1}, salto adelante {2}, salto atras {3}" -f $d71)

# ---- F-72 registros: orden larga, archivo retenido y target de KAPE con ! ------------------
$l72 = Join-Path $OutDir 'logs72'; New-Item -ItemType Directory -Force -Path $l72 | Out-Null
$lin72 = 'herramienta --origen "' + ('x' * 1500) + '" --fin MARCA_FINAL'; $cf72 = Join-Path $OutDir 'orden72.tmp'; [IO.File]::WriteAllText($cf72, $lin72 + "`r`n")
$c72 = Join-Path $OutDir 'corta72.tmp'; [IO.File]::WriteAllText($c72, "herramienta corta`r`n")
$m72 = @()
if ([array]::IndexOf($BatLines, ':ACQ_CMD_LARGO') -lt 0) { $m72 += 'orden_larga' } else {
    $o = Invoke-Harness 'h_larga72' @(('set "LOG_DIR=' + $l72 + '"'), ('set "F=' + $cf72 + '"'), ('set "G=' + $c72 + '"'), '<"!F!" set /p "_acq_cmd_str="', 'call :ACQ_CMD_LARGO "!F!"', 'echo L=!_acq_cmd_str!', '<"!G!" set /p "_acq_cmd_str="', 'call :ACQ_CMD_LARGO "!G!"', 'echo C=!_acq_cmd_str!') ((Get-Routine 'ACQ_CMD_LARGO' 5) + @(':UTCNOW', 'set "%~1=20261226_120000Z"', 'exit /b 0'))
    $g72 = @(Get-ChildItem -LiteralPath $l72 -Filter 'Comando_*.txt')
    if ($g72.Count -ne 1 -or [IO.File]::ReadAllText($g72[0].FullName).Trim() -ne $lin72 -or $o -notmatch 'L=\[orden de 15\d\d bytes, entera en ' -or $o -notmatch 'C=herramienta corta' -or -not [IO.File]::ReadAllText("$l72\Forensic_Seal_Files.lst").Contains($g72[0].Name)) { $m72 += 'orden_larga' }
}
$log = Join-Path $OutDir 'harness_log.txt'; Remove-Item -LiteralPath $log -Force -ErrorAction SilentlyContinue
$cl72 = "$l72\Forensic_Commands.log"; [IO.File]::WriteAllText($cl72, "previo`r`n")
$rt72 = @($BatLines[([array]::IndexOf($BatLines, ':LOG_CMD'))..([array]::IndexOf($BatLines, ':TOOL_VERSION') - 1)]) + @(':TOOL_INVENTORY_ONCE', ':JOURNAL_SEAL', ':TIMEDIFF', 'exit /b 0', ':LOG_EVENT', '>>"%~dp0harness_log.txt" echo !LE_MSG!', 'set "LE_MSG="', 'exit /b 0')
$lk = [IO.File]::Open($cl72, 'Open', 'Read', 'Read')
try { $null = Invoke-Harness 'h_retenido72' @(('set "LOG_DIR=' + $l72 + '"'), 'call :LOG_CMD "Modulo72" "orden72" "0" "T1" "T2"') $rt72 } finally { $lk.Close() }
$null = Invoke-Harness 'h_libre72' @(('set "LOG_DIR=' + $l72 + '"'), 'call :LOG_CMD "Modulo73" "orden73" "0" "T1" "T2"') $rt72
$t72 = ''; if (Test-Path -LiteralPath $log) { $t72 = [IO.File]::ReadAllText($log) }; $w72 = [IO.File]::ReadAllText($cl72)
if ($t72 -notmatch 'NO consta alli.*Comando=orden72' -or $t72 -match 'orden73' -or $w72 -notmatch 'orden73') { $m72 += 'registro_retenido' }
if (@($BatLines | Where-Object { $_ -match 'call :LOG_EVENT "[^"]*!TARGET!' }).Count) { $m72 += 'target_kape' }
$le72 = @($BatLines | Where-Object { $_ -match '^set "LE_MSG=Triaje KAPE sobre SISTEMA' }); Remove-Item -LiteralPath $log -Force -ErrorAction SilentlyContinue
if ($le72.Count -eq 1) {
    [IO.File]::WriteAllText("$OutDir\t72.txt", '!SANS_Triage')
    $null = Invoke-Harness 'h_target72' @('goto INI72') @(':INI72', ('<"' + $OutDir + '\t72.txt" set /p TARGET='), 'set "K_VSS_TXT=SI"', $le72[0], 'call :LOG_EVENT "*"', 'exit /b 0', ':LOG_EVENT', '>>"%~dp0harness_log.txt" echo !LE_MSG!', 'exit /b 0')
    if ([IO.File]::ReadAllText($log) -notmatch 'Target=!SANS_Triage VSS=SI') { $m72 += 'target_kape' }
}
Report 'F-72' 'Registros: una orden de mas de 1023 caracteres se guarda entera y se sella; si Forensic_Commands.log esta retenido la orden pasa al diario; el target !SANS_Triage consta completo' ($m72.Count -eq 0) ("fallos: [{0}]" -f ($m72 -join ','))

# ---- F-73 dos casos que se recortan a la misma carpeta --------------------------------------
$e73 = Join-Path $OutDir 'evid73'; New-Item -ItemType Directory -Force -Path $e73 | Out-Null
$rt73 = (Get-Routine 'CASE_REPO' 2) + (Get-Routine 'SANITIZE_SEG' 1) + $snr + @(':UTCNOW', 'set "%~1=T"', 'exit /b 0', ':LOG_WRITE_TEST', 'exit /b 0')
if ([array]::IndexOf($BatLines, ':CASE_FOLDER_NUM') -ge 0) { $rt73 += Get-Routine 'CASE_FOLDER_NUM' 2 }
$b73 = @(('set "EVID_ROOT=' + $e73 + '"'), 'set "PS_AVAILABLE=1"', ('set "CASEFOLDER_PS1=' + $Root + '\Sistema\lib\case_folder.ps1"')); $k = 0
$p73 = @(@('Homicidio Santo Domingo 2026-001', 'Disco duro del sospechoso A'), @('Homicidio Santo Domingo 2026-002', 'Disco duro del sospechoso B'), @('Homicidio Santo Domingo 2026-001', 'Disco duro del sospechoso A'), @('Homicidio Santo Domingo 2026-001', 'Disco duro del sospechoso C'), @(('Caso ' + [char]0xF1 + ' & uno'), 'E1'), @(('Caso ' + [char]0xF1 + ' & uno'), 'E1'))
foreach ($x in $p73) { $k++; $b73 += @("set `"FORENSIC_CASE=$($x[0])`"", "set `"FORENSIC_EVID=$($x[1])`"", 'call :CASE_REPO', "echo R$k=!DEFAULT_DEST!") }
$o = Invoke-Harness 'h_caso73' (@('chcp 65001 >nul') + $b73) $rt73
$r73 = @{}; foreach ($m in [regex]::Matches($o, '(?m)^R(\d)=(.*?)\r?$')) { $r73[$m.Groups[1].Value] = $m.Groups[2].Value }
$ok73 = ($r73.Count -eq 6) -and ($r73['1'] -ne $r73['2']) -and ((Split-Path $r73['1']) -ne (Split-Path $r73['2'])) -and ($r73['3'] -eq $r73['1']) -and ((Split-Path $r73['4']) -eq (Split-Path $r73['1'])) -and ($r73['4'] -ne $r73['1']) -and ($r73['5'] -eq $r73['6'])
Report 'F-73' 'Casos y evidencias cuyo nombre coincide tras el recorte a 24 caracteres: carpetas distintas; al reabrir el mismo caso se vuelve a la suya' $ok73 ((1..6 | ForEach-Object { "R$_=" + ([string]$r73["$_"]).Replace($e73, '') }) -join ' ')

# ---- F-74 desbloqueo sin acreditar, disco de sistema y barra final del origen ----------------
$m74 = @()
$un74 = @($BatLines[([array]::IndexOf($BatLines, ':WB_LOCK'))..([array]::IndexOf($BatLines, ':WB_READ_STATE') - 1)]) | ForEach-Object { if ($_ -match '^powershell .*Set-Disk') { 'cmd /c exit 0 & echo [SETDISK]' } else { $_ } }
foreach ($x in @('DESCONOCIDO', 'True', 'False')) {
    Remove-Item -LiteralPath $log -Force -ErrorAction SilentlyContinue
    $o = Invoke-Harness 'h_desbloqueo74' @('set "wb_num=99"', "set `"RO=$x`"", 'goto WB_UNLOCK') ($un74 + @(':MENU_WRITEBLOCK', 'exit 0', ':WB_READ_STATE', 'set "wb_ro=!RO!"', 'exit /b 0')) "S`r`n`r`n"
    $g = [IO.File]::ReadAllText($log); if (($g -match 'COMPROBADO') -ne ($x -eq 'False')) { $m74 += "desbloqueo_$x" }
}
$o = Invoke-Harness 'h_sistema74' @('set "wb_num=99"', 'set "wb_sis=1"', 'goto WB_LOCK') ($un74 + @(':MENU_WRITEBLOCK', 'exit 0', ':WB_READ_STATE', 'set "wb_ro=True"', 'exit /b 0')) "S`r`n`r`n"
if ($o -match 'SETDISK') { $m74 += 'disco_de_sistema' }
$o74 = @($BatLines[([array]::IndexOf($BatLines, ':ADQ_LOG_DRIVES'))..([array]::IndexOf($BatLines, ':ADQ_LOG_NAV') - 1)]); $a74 = 0; while ($o74[$a74] -notmatch '^set "log_drv="') { $a74++ }
$d74 = Join-Path $OutDir 'origen 74'; New-Item -ItemType Directory -Force -Path "$d74\sub" | Out-Null
$k = 0; foreach ($x in @("$d74\", "$d74\\sub\", $d74, ($env:SystemDrive + '\'), $env:SystemDrive)) {
    $k++; $o = Invoke-Harness "h_barra74_$k" @('goto :INI') (@(':INI') + $o74[$a74..($o74.Count - 1)] + @(':ADQ_LOG_NAV', 'echo SRC=[!LOG_SRC!]', 'exit 0', ':ADQ_LOG_DRIVES', ':MENU_ADQUISICION', 'echo SRC=[]', 'exit 0', ':WAIT', 'exit /b 0')) "$x`r`n"
    $q = @("$d74\", "$d74\sub\", "$d74\", ($env:SystemDrive + '\'), ($env:SystemDrive + '\'))[$k - 1]
    if ($o -notmatch [regex]::Escape("SRC=[$q]")) { $m74 += "barra_$k" }
}
Report 'F-74' 'Desbloqueo solo COMPROBADO si se relee IsReadOnly=False; el disco de sistema no se bloquea; el origen de la copia logica admite barras de mas' ($m74.Count -eq 0) ("fallos: [{0}]" -f ($m74 -join ','))

# ---- F-75 Docker y ADB: carpetas repetidas, enlaces, listados fallidos y copias incompletas ----
# Modulos LITERALES recorridos por sus menus, con docker, adb y 7zr simulados: responden con lo que
# hay en unos .txt y "copian" de una carpeta. No se consulta el Docker ni ningun telefono reales.
$bin75 = Join-Path $OutDir 'bin75'; New-Item -ItemType Directory -Force -Path $bin75 | Out-Null
$cs75 = @'
using System; using System.IO; using System.Collections.Generic;
public class P { static string d = Environment.GetEnvironmentVariable("FAKE_DK") + "\\";
  static string N(string p) { p = p.Trim('\'').TrimEnd('/'); return p == "" ? "raiz" : p.Trim('/').Replace('/', '_'); }
  static bool En(string f, string p) { return File.Exists(d + f) && Array.IndexOf(File.ReadAllLines(d + f), p.Trim('\'').TrimEnd('/')) >= 0; }
  static int Sal(string f) { if (File.Exists(d + f + ".err")) Console.Error.Write(File.ReadAllText(d + f + ".err")); if (File.Exists(d + f)) Console.Write(File.ReadAllText(d + f)); return File.Exists(d + f + ".rc") ? int.Parse(File.ReadAllText(d + f + ".rc")) : 0; }
  static void Copia(string a, string b) { Directory.CreateDirectory(b); foreach (string f in Directory.GetFiles(a)) File.Copy(f, Path.Combine(b, Path.GetFileName(f)), true); foreach (string s in Directory.GetDirectories(a)) Copia(s, Path.Combine(b, Path.GetFileName(s))); }
  static int Trae(string p, string b) { string a = d + "cont\\" + p.TrimStart('/').Replace('/', '\\'); if (Directory.Exists(a)) { Copia(a, b); return 0; } if (!File.Exists(a)) return 1; if (Directory.Exists(b)) b = Path.Combine(b, Path.GetFileName(a)); File.Copy(a, b, true); return 0; }
  public static int Main(string[] a) { string yo = Path.GetFileNameWithoutExtension(Environment.GetCommandLineArgs()[0]).ToLower(); File.AppendAllText(d + "llamadas.txt", yo + " " + string.Join(" ", a) + "\r\n");
    if (yo == "7zr") { if (a[0] == "a") File.AppendAllText(a[2], "+ " + Path.GetFileName(a[3]) + ";"); string z = d + "7z_" + a[0] + ".rc"; return File.Exists(z) ? int.Parse(File.ReadAllText(z)) : 0; }
    if (yo == "adb") { List<string> l = new List<string>(a); if (l[0] == "-s") l.RemoveRange(0, 2); string o = l[0];
      if (o == "get-state") { Console.WriteLine("device"); return 0; }
      if (o == "pull") return Trae(l[2], l[3]);
      if (l[1] == "getprop") return Sal("prop_" + l[2] + ".txt"); if (l[1] == "ls") return Sal("ls_" + N(l[3]) + ".txt");
      if (l[1].StartsWith("find")) { int q = Sal(l.Count > 2 ? "find_l.txt" : "find_f.txt"); if (l.Count == 2 && !File.Exists(d + "cortado.txt")) Console.WriteLine("AMB_FIN"); return q; } if (l[1] == "test") return En("dirs.txt", l[3]) ? 0 : 1; return 0; }
    if (a[0] == "inspect") { if (a[1] == "--format") { Console.WriteLine("true"); return 0; } return Sal("inspect.txt"); }
    if (a[0] == "export" && File.Exists(d + "export.rc")) return 1; if (a[0] == "export") { File.WriteAllText(a[3], "tar " + DateTime.UtcNow.Ticks); return 0; }
    if (a[0] == "cp") { bool L = a[1] == "-L"; string s = a[L ? 2 : 1], b = a[L ? 3 : 2]; s = s.Substring(s.IndexOf(':') + 1); bool todo = s.EndsWith("/."); if (todo) s = s.Substring(0, s.Length - 2); if (todo && File.Exists(d + "cont\\" + s.TrimStart('/').Replace('/', '\\'))) return 1; if (En("enlaces.txt", s)) { if (!L) { File.WriteAllText(b, ""); return 0; } s = "/usr" + s; } return Trae(s, b); }
    if (a[0] == "exec") { if (a[2] == "ls") return Sal("ls_" + N(a[5]) + ".txt"); if (a[2] == "readlink") { if (!En("enlaces.txt", a[3])) return 1; Console.WriteLine("usr" + a[3]); return 0; } if (a[2] == "test") return En("dirs.txt", a[4]) ? 0 : 1; }
    return 0; } }
'@
Add-Type -TypeDefinition $cs75 -OutputAssembly (Join-Path $bin75 'docker.exe') -OutputType ConsoleApplication
foreach ($x in 'adb', '7zr') { Copy-Item -LiteralPath (Join-Path $bin75 'docker.exe') -Destination (Join-Path $bin75 "$x.exe") -Force }
$rut75 = @($BatLines[([array]::IndexOf($BatLines, ':DOCKER_FS'))..([array]::IndexOf($BatLines, ':MENU_ADB') - 1)]) + @($BatLines[([array]::IndexOf($BatLines, ':ADB_LOGICAL'))..([array]::IndexOf($BatLines, ':MENU_QEMU') - 1)]) + (Get-Routine 'MARK_PARTIAL' 3) +
         @(':DK_MENU_SHOW', ':MENU_ADB', 'echo [MENU]', 'exit 0', ':DK_SELECT_CONTAINER', 'set "DK_SEL_ID=abc123"', 'set "DK_SEL_NAME=web01"', 'set "DK_FOLDER=web01"', 'exit /b 0', ':ADB_SELECT_DEVICE', 'set "ADB_SERIAL=192.168.1.50:5555"', 'exit /b 0', ':VALIDATE_DEST_DIR', 'set "_VD_OK=1"', 'exit /b 0',
           ':TRIM_DEST_SLASH', ':LOG_CTX', ':HDR', ':WAIT', ':ACQ_VER', ':TOOL_VER_ONCE', ':LOG_CMD', ':ROBOCOPY_MISSING', 'exit /b 0', ':NEWGUID', 'set "%~1=!RANDOM!!RANDOM!"', 'exit /b 0', ':UTCNOW', 'set /a _t75+=1', 'set "%~1=20261226_1200!_t75!Z"', 'exit /b 0', ':SANITIZE_NAME_IN', 'set "_SN_OUT=!_sn_in:/=_!"', 'exit /b 0',
           ':HASH_EVIDENCE', 'echo [HASH] %~1 %~nx2 %~5 modo=[%~6]', '>>"%~4" echo hash', 'exit /b 0', ':ACQUIRE', 'copy /y "%~2" "%~2.bat" >nul', 'cmd /d /c "%~2.bat" >nul 2>&1', 'set "ACQ_LAST_RAWRC=!errorlevel!"', 'del "%~2" "%~2.bat" >nul 2>&1', 'exit /b !ACQ_LAST_RAWRC!')
function Caso75([string]$n, [string]$modulo, [string]$stdin, [hashtable]$t, [string[]]$cont, [switch]$Sigue, [string]$zip = '7zr.exe') {
    $d = Join-Path $OutDir ('dk_' + $n); if (-not $Sigue -and (Test-Path -LiteralPath $d)) { Remove-Item -LiteralPath $d -Recurse -Force }
    New-Item -ItemType Directory -Force -Path "$d\ev", "$d\cont" | Out-Null; $u8 = New-Object Text.UTF8Encoding($false)
    foreach ($x in $cont) { New-Item -ItemType Directory -Force -Path (Split-Path "$d\$x") | Out-Null; [IO.File]::WriteAllText("$d\$x", "contenido de $x") }
    foreach ($k in $t.Keys) { [IO.File]::WriteAllText("$d\$k", $t[$k].Replace('@J', $d.Replace('\', '\\')), $u8) }
    $log = Join-Path $OutDir 'harness_log.txt'; Remove-Item -LiteralPath $log -Force -ErrorAction SilentlyContinue
    $b = @(('set "PATH=' + $bin75 + ';%PATH%"'), ('set "FAKE_DK=' + $d + '"'), ('set "DEFAULT_DEST=' + $d + '\ev"'), ('set "DOCKER_EXE=' + $bin75 + '\docker.exe"'), ('set "ADB_EXE=' + $bin75 + '\adb.exe"'), ('set "SEVENZIP=' + $bin75 + '\' + $zip + '"'), 'set "_WFIND=%SystemRoot%\System32\find.exe"', 'set "HAS_ROBOCOPY=1"', 'set "PS_AVAILABLE=1"', "goto $modulo")
    $o = Invoke-Harness ('h_dk_' + $n) $b $rut75 ($stdin + ("`r`n" * 6))
    $g = ''; if (Test-Path -LiteralPath $log) { $g = [IO.File]::ReadAllText($log) }
    $fs = @{}; Get-ChildItem -LiteralPath "$d\ev" -Recurse | Where-Object { -not $_.PSIsContainer } | ForEach-Object { $fs[$_.FullName.Substring("$d\ev\".Length)] = [IO.File]::ReadAllText($_.FullName) }
    [IO.File]::WriteAllText("$d\salida.txt", "$o`r`n--- diario`r`n$g`r`n--- archivos`r`n" + (($fs.Keys | Sort-Object) -join "`r`n"))
    return @{ o = $o; log = $g; f = $fs }
}
$m75 = @(); $nl = "`r`n"
$a = Caso75 'export' 'DOCKER_FS' '' @{ 'inspect.txt' = '[{"Id":"abc"}]' } @(); $c = Caso75 'export' 'DOCKER_FS' '' @{ 'inspect.txt' = '[{"Id":"otro"}]' } @() -Sigue
$k = 'Docker\web01\ContainerExport\'; if (@($c.f.Keys | Where-Object { $_ -like '*.tar' }).Count -ne 2 -or $c.f[$k + 'web01_filesystem.tar'] -ne $a.f[$k + 'web01_filesystem.tar'] -or $c.f[$k + 'docker_inspect.json'] -notmatch 'abc') { $m75 += 'export_repetido' }
if ($a.o -notmatch '\[HASH\] FILE docker_inspect\.json Docker_Inspect' -or $c.o -notmatch '\[HASH\] FILE docker_inspect_\w+\.json Docker_Inspect' -or @($c.f.Keys | Where-Object { $_ -like 'Docker\web01\hashes_docker_inspect*' }).Count -ne 2) { $m75 += 'inspect_sin_hash' }
$c = Caso75 'export_falla' 'DOCKER_FS' '' @{ 'inspect.txt' = '[{"Id":"abc"}]'; 'export.rc' = '1' } @(); if ($c.o -notmatch '\[HASH\] FILE docker_inspect\.json Docker_Inspect modo=\[PARCIAL\]' -or $c.log -match 'export completado') { $m75 += 'inspect_sin_hash_si_falla' }
$ij = '[{"Id":"abc","Mounts":[{"Type":"bind","Source":"@J\\host\\uno","Destination":"/etc/app/conf"},{"Type":"bind","Source":"@J\\host\\dos","Destination":"/etc/app_conf"},{"Type":"bind","Source":"@J\\host\\suelto\\nginx.conf","Destination":"/etc/nginx.conf"},{"Type":"bind","Source":"/home/u/otro.conf","Destination":"/etc/otro.conf"}]}]'
$c = Caso75 'montajes' 'DOCKER_VOLUMES' '' @{ 'inspect.txt' = $ij } @('host\uno\settings.ini', 'host\dos\settings.ini', 'host\suelto\nginx.conf', 'host\suelto\ajeno.key', 'cont\etc\otro.conf')
$v = @($c.f.Keys | Where-Object { $_ -like 'Docker\web01\Volumes\*' }); $w = @($v | ForEach-Object { $c.f[$_] })
if ($v.Count -ne 4 -or -not ($w -contains 'contenido de host\uno\settings.ini') -or -not ($w -contains 'contenido de host\dos\settings.ini') -or -not ($w -contains 'contenido de host\suelto\nginx.conf') -or -not ($w -contains 'contenido de cont\etc\otro.conf') -or $c.o -notmatch 'Docker_Volumenes modo=\[\]') { $m75 += 'montajes' }
$c = Caso75 'tmpfs' 'DOCKER_VOLUMES' '' @{ 'inspect.txt' = '[{"Id":"abc","Mounts":[{"Type":"tmpfs","Source":"","Destination":"/run/x"},{"Type":"volume","Name":"datos","Source":"/var/lib/docker/volumes/datos/_data","Destination":"/datos"}]}]' } @('cont\datos\a.txt')
if ($c.o -notmatch 'Docker_Volumenes modo=\[PARCIAL\]' -or $c.f['Docker\web01\Volumes\datos\a.txt'] -ne 'contenido de cont\datos\a.txt' -or $c.log -notmatch 'tmpfs') { $m75 += 'tmpfs' }
$c = Caso75 'sininspect' 'DOCKER_VOLUMES' '' @{ 'inspect.txt' = '[]'; 'inspect.txt.rc' = '1' } @()
if ($c.log -match 'no tiene mounts' -or $c.log -notmatch 'NO se pudieron enumerar los montajes') { $m75 += 'inspect_fallido' }
$c = Caso75 'nada' 'DOCKER_ARTIFACTS' "${nl}0${nl}" @{ 'ls_raiz.txt' = "bin/`n" } @(); if ($c.log -notmatch 'SIN adquirir nada' -or $c.log -match 'adquisicion finalizada') { $m75 += 'nada_adquirido' }
$c = Caso75 'sinls' 'DOCKER_ARTIFACTS' "${nl}0${nl}" @{ 'ls_raiz.txt' = "OCI runtime exec failed: exec: ls: not found`n"; 'ls_raiz.txt.rc' = '127' } @(); if ($c.o -match 'sin archivos|\[FILE\]' -or $c.log -notmatch 'NO se pudo listar / \(codigo 127\)') { $m75 += 'sin_ls' }
$c = Caso75 'enlace' 'DOCKER_ARTIFACTS' "${nl}bin${nl}S${nl}S${nl}S${nl}S${nl}N${nl}N${nl}" @{ 'ls_raiz.txt' = "bin/`n"; 'ls_bin.txt' = "sh`n"; 'dirs.txt' = "/bin`n"; 'enlaces.txt' = "/bin`n" } @('cont\usr\bin\sh')
$k = 'Docker\web01\Artifacts\'; if ($c.f[$k + 'bin.7z'] -ne '+ bin;' -or $c.f[$k + 'bin__2.7z'] -ne '+ bin__2;' -or $c.f[$k + 'bin__2\sh'] -ne 'contenido de cont\usr\bin\sh' -or $c.log -notmatch 'enlace simbolico a usr/bin' -or $c.log -notmatch '2 adquiridos, 0 incompletos') { $m75 += 'enlace_y_7z_repetido' }
$ta = @{ 'prop_ro.serialno.txt' = "SAMSUNG1`n"; 'prop_ro.product.model.txt' = "SM-A`n"; 'ls_sdcard.txt' = "DCIM/`n"; 'dirs.txt' = "/sdcard/DCIM`n"; 'ls_sdcard_DCIM.txt' = "a.jpg`n"; 'find_f.txt' = "/sdcard/DCIM/a.jpg`n"; 'find_l.txt' = '' }
$ent = "${nl}xDCIM${nl}S${nl}S${nl}N${nl}"
$a = Caso75 'telefonos' 'ADB_LOGICAL' $ent $ta @('cont\sdcard\DCIM\a.jpg'); $tb = $ta.Clone(); $tb['prop_ro.serialno.txt'] = "XIAOMI2`n"; $tb['prop_ro.product.model.txt'] = "Mi 9`n"
$c = Caso75 'telefonos' 'ADB_LOGICAL' $ent $tb @() -Sigue; $e = Caso75 'telefonos' 'ADB_LOGICAL' $ent $ta @() -Sigue
$p1 = 'ADB\192_168_1_50_5555\'; $p2 = 'ADB\192_168_1_50_5555_2\'
if ($e.f[$p1 + 'dispositivo_identificacion.txt'] -ne $a.f[$p1 + 'dispositivo_identificacion.txt'] -or $c.f[$p2 + 'dispositivo_identificacion.txt'] -notmatch 'XIAOMI2' -or @($e.f.Keys | Where-Object { $_ -like ($p1 + 'dispositivo_identificacion_*') }).Count -ne 1 -or $e.f[$p1 + 'Artifacts\sdcard_DCIM.7z'] -ne '+ sdcard_DCIM;' -or $e.f[$p1 + 'Artifacts\sdcard_DCIM__2.7z'] -ne '+ sdcard_DCIM__2;') { $m75 += 'dos_telefonos' }
if ($a.o -notmatch '\[HASH\] FILE dispositivo_identificacion\.txt ADB_Identificacion modo=\[\]') { $m75 += 'ficha_sin_hash' }
$tc = $ta.Clone(); $tc['find_f.txt'] = "/sdcard/DCIM/a.jpg`n/sdcard/DCIM/p/b.jpg`n"; $tc['find_f.txt.err'] = "find: /sdcard/DCIM/q: Permission denied`n"; $tc['find_l.txt'] = "/sdcard/DCIM/l`n"
$c = Caso75 'incompleta' 'ADB_LOGICAL' "${nl}xDCIM${nl}S${nl}x0${nl}" $tc @('cont\sdcard\DCIM\a.jpg')
if ($c.log -match 'Artefacto ADB adquirido' -or $c.o -notmatch 'ADB_Logico_PARCIAL modo=\[PARCIAL\]' -or $c.log -notmatch 'lista 2 archivos, copiados 1, rutas sin permiso 1, enlaces simbolicos 1' -or $c.log -notmatch '0 adquiridos, 0 sin verificar, 1 incompletos') { $m75 += 'adb_codigo_0_incompleto' }
# Lista cortada, telefono sin "find" y mas archivos que en la lista: la copia no se da por comprobada.
foreach ($q in @('cortado', "/sdcard/DCIM/a.jpg`n", 'no llego a terminar'), @('sinfind', '', 'no pudo listar'), @('sigue', "/sdcard/DCIM/a.jpg`n", 'mas archivos copiados')) {
    $tc = $ta.Clone(); $tc['find_f.txt'] = $q[1]; if ($q[0] -eq 'cortado') { $tc['cortado.txt'] = '1' }; $fd = @('cont\sdcard\DCIM\a.jpg'); if ($q[0] -eq 'sigue') { $fd += 'cont\sdcard\DCIM\b.jpg' }
    $c = Caso75 ('duda_' + $q[0]) 'ADB_LOGICAL' "${nl}xDCIM${nl}S${nl}N${nl}N${nl}" $tc $fd
    if ($c.log -match 'Artefacto ADB adquirido' -or $c.o -notmatch 'ADB_Logico modo=\[NOVERIF\]' -or $c.log -notmatch ('SIN VERIFICAR.*' + $q[2]) -or $c.log -notmatch '0 adquiridos, 1 sin verificar, 0 incompletos') { $m75 += ('adb_' + $q[0]) }
}
$tc = $ta.Clone(); $tc['ls_sdcard.txt'] = ''; $tc['ls_sdcard.txt.err'] = "ls: /sdcard/: Permission denied`n"; $tc['ls_sdcard.txt.rc'] = '1'
$c = Caso75 'sinpermiso' 'ADB_LOGICAL' "${nl}x0${nl}" $tc @(); if ($c.o -match 'sin archivos' -or $c.log -notmatch 'NO se pudo listar /sdcard/ \(codigo 1\): ls: /sdcard/: Permission denied') { $m75 += 'adb_sin_permiso' }
$c = Caso75 'sin7z' 'ADB_LOGICAL' "${nl}xDCIM${nl}S${nl}N${nl}" $ta @('cont\sdcard\DCIM\a.jpg') -zip 'no_esta.exe'
if ($c.o -notmatch '\[HASH\] FOLDER sdcard_DCIM ADB_Artefacto_Arbol' -or $c.log -notmatch 'ESTADO=NO_VERIFICADO') { $m75 += 'sin_7zr_sin_hash' }
$c = Caso75 'sin7zd' 'DOCKER_ARTIFACTS' "${nl}bin${nl}S${nl}N${nl}" @{ 'ls_raiz.txt' = "bin/`n"; 'ls_bin.txt' = "sh`n"; 'dirs.txt' = "/bin`n" } @('cont\bin\sh') -zip 'no_esta.exe'
if ($c.o -notmatch '\[HASH\] FOLDER bin Docker_Artefacto_Arbol') { $m75 += 'sin_7zr_docker' }
# [v3.1.4] El .7z no se puede crear, o se crea y no pasa "7zr t": se hashea el arbol, que es lo que queda.
foreach ($z in 'a', 't') {
    $tc = $ta.Clone(); $tc["7z_$z.rc"] = '2'; $c = Caso75 "adb7z_$z" 'ADB_LOGICAL' "${nl}xDCIM${nl}S${nl}N${nl}" $tc @('cont\sdcard\DCIM\a.jpg')
    if ($c.o -notmatch '\[HASH\] FOLDER sdcard_DCIM ADB_Artefacto_Arbol' -or $c.o -match 'ADB_Logico modo' -or -not $c.f.ContainsKey($p1 + 'Artifacts\sdcard_DCIM\a.jpg')) { $m75 += "adb_7z_falla_$z" }
    $c = Caso75 "dk7z_$z" 'DOCKER_ARTIFACTS' "${nl}bin${nl}S${nl}N${nl}" @{ 'ls_raiz.txt' = "bin/`n"; 'ls_bin.txt' = "sh`n"; 'dirs.txt' = "/bin`n"; "7z_$z.rc" = '2' } @('cont\bin\sh')
    if ($c.o -notmatch '\[HASH\] FOLDER bin Docker_Artefacto_Arbol' -or $c.log -notmatch 'ESTADO=ERROR') { $m75 += "docker_7z_falla_$z" }
}
# Docker Desktop da la ruta de Windows de un bind como /run/desktop/mnt/host/c/...
$dd = (Join-Path $OutDir 'dk_desktop\host\web'); $dd = '/run/desktop/mnt/host/' + $dd.Substring(0, 1).ToLower() + $dd.Substring(2).Replace('\', '/')
$c = Caso75 'desktop' 'DOCKER_VOLUMES' '' @{ 'inspect.txt' = ('[{"Id":"abc","Mounts":[{"Type":"bind","Source":"' + $dd + '","Destination":"/web"}]}]') } @('host\web\i.html', 'cont\web\otro.html')
if (@($c.f.Values) -notcontains 'contenido de host\web\i.html' -or $c.log -notmatch 'robocopy \(ruta del host\)') { $m75 += 'bind_desktop' }
$ma = [array]::IndexOf($BatLines, ':MENU_ADB'); if (@($BatLines[$ma..($ma + 5)] -eq 'set "DEST="').Count -ne 1) { $m75 += 'menu_adb_diario_ajeno' }
Report 'F-75' 'Docker y ADB simulados: una segunda exportacion, montaje, .7z o telefono no pisa lo anterior; archivos montados y enlaces se copian de verdad; un listado o un inspect fallido no se muestra vacio; adb con codigo 0 y archivos sin copiar queda PARCIAL; sin un .7z valido se calcula el hash del arbol' ($m75.Count -eq 0) ("23 casos; fallos: [{0}]" -f ($m75 -join ','))

# ---- F-76 Conversion QEMU con el qemu-img real y discos sinteticos ------------------------------
$qi76 = Join-Path $Root 'Sistema\herramientas\Virtualizacion\QEMU\qemu-img.exe'
if (-not (Test-Path -LiteralPath $qi76)) { Report 'F-76' 'Conversion QEMU: VHD de VirtualBox, VHD diferencial, instantanea VMDK y nombres repetidos' $null 'NO EJECUTADA: qemu-img no viene en el repositorio' } else {
$d76 = Join-Path $OutDir 'qemu 76, coma'; New-Item -ItemType Directory -Force -Path "$d76\sal" | Out-Null
function Q76 { $ErrorActionPreference = "Continue"; $null = & $qi76 @args 2>&1 }
[IO.File]::WriteAllBytes("$d76\s.raw", (New-Object byte[] 5242880)); $fs = [IO.File]::OpenWrite("$d76\s.raw"); $bb = New-Object byte[] 5242880; (New-Object Random(76)).NextBytes($bb); $fs.Write($bb, 0, $bb.Length); $fs.Close()
Q76 convert -f raw -O vpc -o 'subformat=fixed,force_size=on' "$d76\s.raw" "$d76\vbox.vhd"
function Pie76([string]$f, [scriptblock]$cambia) { $b = [IO.File]::ReadAllBytes($f); foreach ($o in @(0, ($b.Length - 512))) { if ([Text.Encoding]::ASCII.GetString($b, $o, 8) -ne 'conectix') { continue }; & $cambia $b $o; $s = 0; for ($i = 0; $i -lt 512; $i++) { if ($i -lt 64 -or $i -gt 67) { $s += $b[$o + $i] } }; $s = 4294967295 - $s; for ($i = 0; $i -lt 4; $i++) { $b[$o + 67 - $i] = [byte](($s -shr (8 * $i)) -band 255) } }; [IO.File]::WriteAllBytes($f, $b) }
Pie76 "$d76\vbox.vhd" { param($b, $o) [Text.Encoding]::ASCII.GetBytes('vbox').CopyTo($b, $o + 28); ([byte[]](0, 150, 4, 17)).CopyTo($b, $o + 56) }
Q76 convert -f raw -O vpc "$d76\s.raw" "$d76\dif.vhd"; Pie76 "$d76\dif.vhd" { param($b, $o) $b[$o + 63] = 4 }
Q76 convert -f raw -O vmdk "$d76\s.raw" "$d76\base.vmdk"; Push-Location $d76; Q76 create -f vmdk -b base.vmdk -F vmdk base-000001.vmdk; Pop-Location
Q76 convert -f raw -O vmdk -o subformat=twoGbMaxExtentFlat "$d76\s.raw" "$d76\plano.vmdk"
$i76 = [array]::IndexOf($BatLines, ':QEMU_CONVERT'); $j76 = [array]::IndexOf($BatLines, ':ACQUIRE'); $h76 = { param($f) (Get-FileHash -LiteralPath $f -Algorithm SHA256).Hash.ToLower() }
$rut76 = @($BatLines[$i76..($j76 - 1)]) + (Get-Routine 'MARK_PARTIAL' 3) + @(':ACQUIRE', 'copy /y "%~2" "%~2.bat" >nul', 'cmd /d /c "%~2.bat" >nul 2>&1', 'exit /b !errorlevel!', ':CHECK_RAW_SPACE', 'set "_CRS_OK=1"', 'exit /b 0', ':NEWGUID', 'set "%~1=!RANDOM!!RANDOM!"', 'exit /b 0', ':UTCNOW', 'set /a _t76+=1', 'set "%~1=20261226_1200!_t76!Z"', 'exit /b 0', ':ACQ_VER', ':LOG_CMD', 'exit /b 0', ':IS_SHA256', 'set "_IS_SHA_OK=0"', 'if defined %~1 set "_IS_SHA_OK=1"', 'exit /b 0',
          ':HASH_SHA256', 'for /f "skip=1 delims=" %%H in (''certutil -hashfile "%~1" SHA256'') do if not defined %~2 set "%~2=%%H"', 'exit /b 0', ':HASH_EVIDENCE', '>>"%~4" echo hash', 'set "HE_REPORT=%~4"', 'exit /b 0')
if ([array]::IndexOf($BatLines, ':VMW_META') -ge 0) { $rut76 += Get-Routine 'VMW_META' 3 }
function Caso76([string]$f, [string]$ent) { $log = Join-Path $OutDir 'harness_log.txt'; Remove-Item -LiteralPath $log -Force -ErrorAction SilentlyContinue; $nb = [IO.Path]::GetFileNameWithoutExtension($f)
    $o = Invoke-Harness ('h_qemu76_' + $nb) @(('set "QEMU_IMG=' + $qi76 + '"'), 'set "PS_AVAILABLE=1"', ('set "VMMETA_PS1=' + $Root + '\Sistema\lib\vm_meta.ps1"'), ('call :QEMU_CONVERT "' + "$d76\$f" + '" "' + "$d76\sal" + '" "' + $nb + '"'), 'echo RC=!errorlevel!') $rut76 "$ent`r`n`r`n"
    $g = ''; if (Test-Path -LiteralPath $log) { $g = [IO.File]::ReadAllText($log) }; return @{ o = $o; log = $g } }
$m76 = @(); $hs = & $h76 "$d76\s.raw"
$c = Caso76 'vbox.vhd' '1'; $f = "$d76\sal\vbox.raw"; if ($c.o -notmatch 'RC=0' -or -not (Test-Path -LiteralPath $f) -or (& $h76 $f) -ne $hs) { $m76 += 'vhd_de_virtualbox' }
$c = Caso76 'dif.vhd' '1'; if ($c.o -match 'RC=0' -or (Test-Path -LiteralPath "$d76\sal\dif.raw") -or $c.log -notmatch 'RECHAZADA') { $m76 += 'vhd_diferencial' }
$c = Caso76 'base-000001.vmdk' '1'; $r = ''; $f = "$d76\sal\base-000001_conversion_report.txt"; if (Test-Path -LiteralPath $f) { $r = [IO.File]::ReadAllText($f) }
if ($c.o -notmatch 'RC=0' -or $r -notmatch 'INSTANTANEA con disco padre' -or $r -notmatch ((& $h76 "$d76\base.vmdk") + '\s+\S.*base\.vmdk') -or (& $h76 "$d76\sal\base-000001.raw") -ne $hs) { $m76 += 'instantanea' }
$c = Caso76 'plano.vmdk' '1'; $r = [IO.File]::ReadAllText("$d76\sal\plano_conversion_report.txt"); if ($r -notmatch 'DESCRIPTOR' -or $r -notmatch ((& $h76 "$d76\plano-f001.vmdk") + '\s+\S.*plano-f001\.vmdk')) { $m76 += 'extents' }
$c = Caso76 'plano.vmdk' '2'; if ([IO.File]::ReadAllText("$d76\sal\plano_conversion_report.txt") -ne $r -or @(Get-ChildItem -LiteralPath "$d76\sal" -Filter 'plano*_conversion_report.txt').Count -ne 2) { $m76 += 'segunda_conversion' }
Report 'F-76' 'Conversion QEMU con qemu-img real: un VHD de VirtualBox sale con su tamano y contenido exactos; un VHD diferencial se rechaza; el informe nombra y hashea el disco padre y los extents; una segunda conversion no pisa el informe de la primera' ($m76.Count -eq 0) ("5 casos; fallos: [{0}]" -f ($m76 -join ','))
Remove-Item -LiteralPath $d76 -Recurse -Force -ErrorAction SilentlyContinue }

# ---- F-77 Hyper-V: nombres repetidos, configuracion ajena, pausa, carpetas compartidas y consolidacion ----
# Segundo modulo Hyper-V FALSO, ampliado: varias VM, cada una con sus discos; Merge-VHD de mentira
# escribe "raiz+hoja". Ninguna prueba consulta la Hyper-V de este equipo.
$mod77 = Join-Path $OutDir 'modfalso77'; New-Item -ItemType Directory -Force -Path (Join-Path $mod77 'Hyper-V') | Out-Null
[IO.File]::WriteAllText((Join-Path $mod77 'Hyper-V\Hyper-V.psm1'), @'
function Apunta($t) { [IO.File]::AppendAllText((Join-Path $env:FAKE_HV 'llamadas.txt'), $t + "`r`n") }
function Lee($n) { $f = Join-Path $env:FAKE_HV $n; if (Test-Path -LiteralPath $f) { [IO.File]::ReadAllLines($f) | Where-Object { $_ } } }
function Get-VM { [CmdletBinding()] param($Name) foreach ($l in @(Lee 'vm.txt')) { $c = $l.Split('|'); if (-not $Name -or $c[0] -like $Name) { New-Object PSObject -Property @{ Name = $c[0]; Id = [guid]$c[1]; Path = $c[2]; ConfigurationLocation = $c[2]; SnapshotFileLocation = $c[2]; CheckpointFileLocation = $c[2]; State = 'Running'; Version = '9.0'; Discos = $c[3] } } } }
function Get-VMHardDiskDrive { [CmdletBinding()] param($VM) foreach ($p in $VM.Discos.Split(';')) { if ($p) { New-Object PSObject -Property @{ Path = $p } } } }
function Get-VHD { [CmdletBinding()] param($Path) $h = [IO.Path]::GetFileName($Path); foreach ($l in @(Lee 'padres.txt')) { $c = $l.Split('|'); if ($c[0] -eq $h -and [IO.File]::ReadAllText($Path) -notmatch 'FUNDIDO') { if ($c[1] -eq 'ERROR') { throw "Get-VHD: $Path" }; return (New-Object PSObject -Property @{ Path = $Path; ParentPath = $c[1] }) } }; New-Object PSObject -Property @{ Path = $Path; ParentPath = $null } }
function Set-VHD { [CmdletBinding()] param($Path, $ParentPath, [switch]$IgnoreIdMismatch) Apunta "Set-VHD $([IO.Path]::GetFileName($Path))" }
function Merge-VHD { [CmdletBinding(SupportsShouldProcess = $true)] param($Path, $DestinationPath, [switch]$Force) Apunta "Merge-VHD $([IO.Path]::GetFileName($Path))"; [IO.File]::AppendAllText($DestinationPath, ' FUNDIDO ' + [IO.File]::ReadAllText($Path)); [IO.File]::Delete($Path) }
function Save-VM { [CmdletBinding()] param($Name) Apunta "Save-VM $Name" }
function Start-VM { [CmdletBinding()] param($Name) Apunta "Start-VM $Name" }
function Suspend-VM { [CmdletBinding()] param($Name) Apunta "Suspend-VM $Name"; if (Test-Path -LiteralPath (Join-Path $env:FAKE_HV 'sinpausa')) { throw 'no' } }
'@, (New-Object Text.UTF8Encoding($true)))
$com77 = @(':HASH_EVIDENCE', 'echo [HASH] %~5 modo=[%~6]', 'exit /b 0', ':NEWGUID', 'set "%~1=!RANDOM!!RANDOM!"', 'exit /b 0', ':UTCNOW', 'set /a _t77+=1', 'set "%~1=20261226_1200!_t77!Z"', 'exit /b 0', ':LOG_CMD', ':HVC_SHOW_CONS', ':HVM_AVISO_SAVED', 'exit /b 0', ':HV_MENU_SHOW', ':HV_CONS_FROM_DISK', 'echo [MENU]', 'exit 0',
           ':ACQUIRE', 'copy /y "%~2" "%~2.bat" >nul', 'cmd /d /c "%~2.bat" >nul 2>&1', 'exit /b !errorlevel!')
function Tramo77([string]$de, [string]$a) { $x = [array]::IndexOf($BatLines, $de); $y = $x; while ($BatLines[$y] -notmatch $a) { $y++ }; return $BatLines[$x..($y - 1)] }
function Caso77([string]$n, [string[]]$vm, [string[]]$arch, [string[]]$body, [string[]]$rut, [string]$stdin = '', [string[]]$padres = @()) {
    $d = Join-Path $OutDir ('hv77 ' + $n); if (Test-Path -LiteralPath $d) { Remove-Item -LiteralPath $d -Recurse -Force }; New-Item -ItemType Directory -Force -Path "$d\ev" | Out-Null; $u8 = New-Object Text.UTF8Encoding($false)
    foreach ($x in $arch) { New-Item -ItemType Directory -Force -Path ([IO.Path]::GetDirectoryName("$d\$x")) | Out-Null; [IO.File]::WriteAllText("$d\$x", $x) }
    [IO.File]::WriteAllLines("$d\vm.txt", [string[]]@($vm | ForEach-Object { $_.Replace('@D', $d) }), $u8); [IO.File]::WriteAllLines("$d\padres.txt", [string[]]$padres, $u8)
    $log = Join-Path $OutDir 'harness_log.txt'; Remove-Item -LiteralPath $log -Force -ErrorAction SilentlyContinue
    $o = Invoke-Harness ('h_hv77_' + ($n -replace '[^a-z]', '')) (@($(if ($stdin) { 'rem' } else { 'chcp 65001 >nul' }), ('set "PSModulePath=' + $mod77 + ';%PSModulePath%"'), ('set "D=' + $d + '"'), 'set "FAKE_HV=!D!"') + $body + @('exit 0')) ($rut + $com77) $stdin
    $g = ''; if (Test-Path -LiteralPath $log) { $g = [IO.File]::ReadAllText($log) }; $ll = ''; if (Test-Path -LiteralPath "$d\llamadas.txt") { $ll = [IO.File]::ReadAllText("$d\llamadas.txt") }
    $fs = @{}; Get-ChildItem -LiteralPath "$d\ev" -Recurse | Where-Object { -not $_.PSIsContainer } | ForEach-Object { $fs[$_.FullName.Substring("$d\ev\".Length)] = [IO.File]::ReadAllText($_.FullName) }
    [IO.File]::WriteAllText("$d\salida.txt", "$o`r`n--- diario`r`n$g`r`n--- llamadas`r`n$ll`r`n--- archivos`r`n" + (($fs.Keys | Sort-Object) -join "`r`n"))
    return @{ o = $o; log = $g; hv = $ll; f = $fs }
}
$m77 = @(); $i1 = '11111111-2222-3333-4444-555555555555'; $i2 = '99999999-2222-3333-4444-555555555555'; $i3 = '77777777-2222-3333-4444-555555555555'
$c = Caso77 'nombres' @("SRV01|$i1|@D\h|", "srv01|$i2|@D\h|", "Otra|$i3|@D\h|", "Web [1]|$i3|@D\h|", "Mal!|$i3|@D\h|") @() @('call :HV_ENUM_VMS', 'echo F=!HV_FLAG_1!,!HV_FLAG_2!,!HV_FLAG_3!,!HV_FLAG_4!,!HV_FLAG_5! N=!HV_NAME_3! E=!HV_STATE_3! V=!HV_VER_3!') (Get-Routine 'HV_ENUM_VMS' 1)
if ($c.o -notmatch 'F=DUP,DUP,OK,DUP,BANG N=Otra E=Running V=9\.0' -or @($BatLines -match '"=="DUP" goto HV_SEL_DUP').Count -ne 3) { $m77 += 'nombres_repetidos' }
$a = @("h\Virtual Machines\$i1.vmcx", "h\Virtual Machines\$i1.vmrs", "h\Virtual Machines\$i1\x.bin", "h\Virtual Machines\$i2.vmcx", "h\Virtual Machines\$i2.vmrs")
$c = Caso77 'config' @("SRV Ñ|$i1|@D\h|", "Ajena|$i2|@D\h|") $a @('set "HV_VMNAME=SRV Ñ"', 'set "HV_VMNAME_PS=SRV Ñ"', 'set "HV_EVIDENCE=!D!\ev"', 'goto INI77') (@(':INI77') + (Tramo77 'set "hv_cfgfolder="' '^set "hv_cons_ask="'))
if ((($c.f.Keys | Sort-Object) -join ',') -ne "Config\$i1.vmcx,Config\$i1.vmrs,Config\$i1\x.bin" -or $c.log -notmatch 'Configuracion Hyper-V preservada') { $m77 += 'config_ajena' }
$rp = Tramo77 ':HVM_RESUME_VM' '^:: HVM_CONVERT_RAW'; $bp = @('set "HVM_VMNAME=SRV"', 'set "HVM_VMNAME_PS=SRV"', 'set "hvm_has_ram=1"', 'set /p HVM_STATE=', 'call :HVM_RESUME_VM'); $pq = @{}
foreach ($x in @('pausa', "Paused`r`nS`r`n"), @('enter', "Paused`r`n`r`n"), @('marcha', "Running`r`nS`r`n")) { $pq[$x[0]] = Caso77 $x[0] @("SRV|$i1|@D\h|") @() $bp $rp $x[1] }
if ($pq.pausa.hv -notmatch '(?s)Start-VM SRV.*Suspend-VM SRV' -or $pq.pausa.log -notmatch 'devuelta a PAUSA' -or $pq.enter.hv -match 'Start-VM' -or $pq.marcha.hv -notmatch 'Start-VM' -or $pq.marcha.hv -match 'Suspend') { $m77 += 'pausa' }
$vm = @("SRV|$i1|@D\propia|@D\comun\srv_1.avhdx", "Ajena|$i2|@D\otra|@D\comun\ajena.vhdx"); $a = @("propia\Virtual Machines\$i1.vmcx", 'comun\srv.vhdx', 'comun\srv_1.avhdx', 'comun\ajena.vhdx')
$rc = @(':INI77') + (Tramo77 ':HVC_EXPORT_FAILED' '^:HVC_AFTER_COPY') + @(':HVC_AFTER_COPY', 'exit 0') + (Tramo77 ':HVC_FALLBACK_COPY' '^:DOCKER_ENGINE_PROBE'); if ([array]::IndexOf($BatLines, ':HVC_FALLBACK_FILE') -ge 0) { $rc += Tramo77 ':HVC_FALLBACK_FILE' '^:HVC_FALLBACK_COPY' }
$c = Caso77 'compartida' $vm $a @('set "HVC_VMNAME=SRV"', 'set "HVC_EVIDENCE=!D!\ev"', 'goto INI77') $rc "S`r`n" @("srv_1.avhdx|$OutDir\hv77 compartida\comun\srv.vhdx")
$w = @($c.f.Values); if ($w.Count -ne 3 -or $w -contains 'comun\ajena.vhdx' -or -not ($w -contains 'comun\srv.vhdx') -or -not ($w -contains 'comun\srv_1.avhdx')) { $m77 += 'discos_ajenos' }
$rm = @(':INI77') + (Tramo77 ':HV_CONS_CMDLET_OK' '^set "hvc_hash_path=') + @('exit 0'); $bm = @('set "HV_VMNAME=SRV"', 'set "HV_FOLDER=SRV"', 'set "HV_EVIDENCE=!D!\ev"', 'goto INI77')
$c = Caso77 'consolida [2026] Ñandú' @() @('ev\Disks\base.vhdx', 'ev\Disks\base_AB12.avhdx') $bm $rm '' @('base_AB12.avhdx|C:\vm\base.vhdx')
if ($c.f['Consolidation\SRV_consolidated.vhdx'] -notmatch 'base\.vhdx FUNDIDO ev\\Disks\\base_AB12' -or $c.f['Disks\base.vhdx'] -ne 'ev\Disks\base.vhdx' -or $c.log -notmatch 'Consolidacion completada') { $m77 += 'consolidar_con_corchetes' }
$c = Caso77 'ilegible' @() @('ev\Disks\base.vhdx', 'ev\Disks\base_AB12.avhdx') $bm $rm '' @('base_AB12.avhdx|ERROR')
if ($c.log -match 'Consolidacion completada|No hay discos diferenciales' -or $c.log -notmatch 'consolidacion fallida' -or $c.f.ContainsKey('Consolidation\SRV_consolidated.vhdx')) { $m77 += 'padre_ilegible' }
Report 'F-77' 'Hyper-V con un modulo falso: dos VM con el mismo nombre se rechazan; no se copian configuracion ni discos de otras VM; una VM en pausa vuelve a pausa; la consolidacion admite corchetes y tildes, y un diferencial ilegible no se da por consolidado' ($m77.Count -eq 0) ("8 casos; fallos: [{0}]" -f ($m77 -join ','))

# ---- F-78 Destino en el disco de origen, se llegue como se llegue --------------
# Rutas a carpetas de esta prueba, dentro de $OutDir. Solo se consulta en que volumen y disco
# estan (acceso 0): no se escribe en ningun disco fuera de $OutDir.
$dv = Join-Path $OutDir 'dv78'; $dvR = Join-Path $dv 'maquina ñ'; New-Item -ItemType Directory -Force -Path $dvR, (Join-Path $dv 'otra') | Out-Null
$dvU = Join-Path $dv 'union'; if (Test-Path -LiteralPath $dvU) { [IO.Directory]::Delete($dvU) }; cmd /c mklink /J "$dvU" "$dvR" | Out-Null
$dvL = $dvR.Substring(0, 1); $dvUnc = $dvL + '$' + $dvR.Substring(2); $dvDisco = (Get-Partition -DriveLetter $dvL -ErrorAction SilentlyContinue).DiskNumber
$dvIp = @([Net.Dns]::GetHostAddresses($env:COMPUTERNAME) | Where-Object { $_.AddressFamily -eq 'InterNetwork' } | ForEach-Object { $_.ToString() }) + '127.0.0.3'
$dvS = ''; foreach ($x in 'Z', 'Y', 'X', 'W', 'V', 'U', 'T', 'Q', 'P') { if (-not $dvS -and -not (Test-Path ($x + ':\'))) { [void](cmd /c "subst ${x}: `"$dvR`" 2>&1"); if ($LASTEXITCODE -eq 0) { $dvS = $x } } }
$rut78 = @($BatLines[([array]::IndexOf($BatLines, ':ADQ_CHECK_DEST_NOT_SOURCE'))..([array]::IndexOf($BatLines, ':UNIQUE_DIR') - 1)]) + (Get-Routine 'DEST_INSIDE_SRC' 5) + (Get-Routine 'LEN' 2)
$ini78 = @('chcp 65001 >nul', 'set "PS_AVAILABLE=1"', ('set "DESTVOL_PS1=' + $Root + '\Sistema\lib\dest_volume.ps1"'), ('set "R=' + $dvR + '"'), 'set "DRV_PATH=origen"', ('set "real_idx=' + $dvDisco + '"'))
$cas78 = @(@('ip', ('\\' + $dvIp[0] + '\' + $dvUnc + '\ev')), @('lo3', ('\\127.0.0.3\' + $dvUnc)), @('punto', ('\\localhost.\' + $dvUnc)), @('v6', ('\\0--1.ipv6-literal.net\' + $dvUnc)), @('subst', ($dvS + ':\ev')), @('union', ($dvU + '\ev')))
$log78 = Join-Path $OutDir 'harness_log.txt'; Remove-Item -LiteralPath $log78 -Force -ErrorAction SilentlyContinue
$b78 = @(); foreach ($c in $cas78) { $b78 += @(('set "DEST=' + $c[1] + '"'), 'call :ADQ_CHECK_DEST_NOT_SOURCE', ('echo F_' + $c[0] + '=[!_ADQ_DVS_OK!]')) }
$b78 += @('set "real_idx=99"', 'call :ADQ_CHECK_DEST_NOT_SOURCE', 'echo F_otro=[!_ADQ_DVS_OK!]', ('set "DRV_LETTER=' + $dvL + '"'), ('set "DEST=' + $dvS + ':\ev"'), 'call :ADQ_CHECK_DEST_NOT_SOURCE', 'echo L_subst=[!_ADQ_DVS_OK!]')
$c78 = @(('call :DEST_INSIDE_SRC "' + $dvU + '\ev" "!R!"'), 'echo I_union=[!_DIS_IN!]', ('call :DEST_INSIDE_SRC "' + $dv + '\otra" "!R!"'), 'echo I_fuera=[!_DIS_IN!]',
          ('set "V=' + $dvU + '\ev"'), 'call :DEST_VS_VM V R "Prueba"', 'echo V_dentro=[!_DVM_OK!]', ('set "V=' + $dv + '\otra"'), 'call :DEST_VS_VM V R "Prueba"', 'echo V_fuera=[!_DVM_OK!]')
$d78 = @(('call :WARN_DEST_SAME_VOLUME "' + $dvS + ':\ev" "' + $dvL + ':" "Prueba"'), 'echo W_subst=[!_WDS_OK!]')
try {
    $o78 = (Invoke-Harness 'h_dv78a' ($ini78 + $b78) $rut78) + (Invoke-Harness 'h_dv78b' ($ini78 + $c78) $rut78) + (Invoke-Harness 'h_dv78c' (@($ini78 | Where-Object { $_ -notmatch 'chcp' }) + $d78) $rut78 "N`r`n")
} finally { if ($dvS) { subst ($dvS + ':') /d }; [IO.Directory]::Delete($dvU) }
$g78 = ''; if (Test-Path -LiteralPath $log78) { $g78 = [IO.File]::ReadAllText($log78) }
$m78 = @(); foreach ($x in 'F_ip=0', 'F_lo3=0', 'F_punto=0', 'F_v6=0', 'F_subst=0', 'F_union=0', 'F_otro=1', 'L_subst=0', 'I_union=1', 'I_fuera=', 'V_dentro=0', 'V_fuera=1', 'W_subst=0') { $k, $v = $x.Split('='); if (-not $o78.Contains("$k=[$v]")) { $m78 += $k } }
if ($g78 -notmatch 'mismo volumen que la VM') { $m78 += 'aviso_volumen_VM' }
Report 'F-78' 'Destino en el disco de origen: se detecta por la IP propia, 127.0.0.3, "localhost.", ::1, "subst" y union NTFS; tambien dentro de la carpeta de origen o de la VM; otro disco se acepta' ($m78.Count -eq 0) ("14 comprobaciones; fallos: [{0}]" -f ($m78 -join ','))

# ---- F-80 Destino en un disco virtual montado cuyo archivo esta en el disco de origen --
# No se monta nada (haria falta ser administrador): al lector REAL se le cambia solo la consulta a
# Windows que dice de que tipo es el disco y donde esta el archivo.
$p80 = Join-Path $OutDir 'dest_volume_80.ps1'; $t80 = [IO.File]::ReadAllText((Join-Path $Root 'Sistema\lib\dest_volume.ps1'))
$q80 = "Get-WmiObject -Namespace 'root\Microsoft\Windows\Storage' -Class MSFT_Disk -Filter `"Number=`$n`" -ErrorAction Stop"
$m80 = @(); if (-not $t80.Contains($q80)) { $m80 += 'sin_consulta' }
[IO.File]::WriteAllText($p80, $t80.Replace('$cola = @($d.vol)', '$cola = @("FALSO")').Replace('[AmbVol]::Discos($v)', '$(if ($v -eq "FALSO") { 77 } else { [AmbVol]::Discos($v) })').Replace($q80, '$(if ($n -eq 77) { New-Object PSObject -Property @{ BusType = 15; Location = $env:AMB_T_LOC } })'))
$dv80 = Join-Path $OutDir 'dv80'; New-Item -ItemType Directory -Force -Path $dv80 | Out-Null; $env:AMB_T_LOC = "$dv80\caja.vhdx"; [IO.File]::WriteAllText("$dv80\caja.vhdx", 'x')
$ini80 = @('set "PS_AVAILABLE=1"', ('set "DESTVOL_PS1=' + $p80 + '"'), 'set "DRV_PATH=origen"', ('set "DEST=' + $dv80 + '\ev"')); $lin80 = @('call :ADQ_CHECK_DEST_NOT_SOURCE', 'echo V=[!_ADQ_DVS_OK!]')
$log80 = Join-Path $OutDir 'harness_log.txt'; Remove-Item -LiteralPath $log80 -Force -ErrorAction SilentlyContinue
$o80 = Invoke-Harness 'h_dv80a' ($ini80 + @('set "real_idx=' + $dvDisco + '"') + $lin80) $rut78
if (-not $o80.Contains('V=[0]') -or $o80 -notmatch 'caja\.vhdx') { $m80 += 'mismo_disco' }
$o80 = Invoke-Harness 'h_dv80b' ($ini80 + @('set "real_idx=99"') + $lin80) $rut78
if (-not $o80.Contains('V=[1]')) { $m80 += 'otro_disco' }
$env:AMB_T_LOC = ''
$o80 = Invoke-Harness 'h_dv80c' ($ini80 + @('set "real_idx=' + $dvDisco + '"') + $lin80) $rut78 "N`r`n"
if (-not $o80.Contains('V=[0]') -or $o80 -notmatch 'disco virtual') { $m80 += 'sin_ruta_no' }
$o80 = Invoke-Harness 'h_dv80d' ($ini80 + @('set "real_idx=' + $dvDisco + '"') + $lin80) $rut78 "S`r`n"
$g80 = ''; if (Test-Path -LiteralPath $log80) { $g80 = [IO.File]::ReadAllText($log80) }; $env:AMB_T_LOC = $null
if (-not $o80.Contains('V=[1]') -or $g80 -notmatch 'LIMITACION DE COMPROBACION: el destino') { $m80 += 'sin_ruta_si' }
Report 'F-80' 'Destino en un VHD montado: bloqueado si su archivo esta en el disco de origen, aceptado si esta en otro, y si Windows no dice donde esta lo confirma el operador' ($m80.Count -eq 0) ("5 comprobaciones; fallos: [{0}]" -f ($m80 -join ','))

# ---- F-79 CTRL+BREAK no acaba en "completada" y lo no sellado se dice ----------
# El wrapper REAL se lanza en su propia consola oculta con un robocopy lento; un segundo proceso
# se une a ESA consola y envia el CTRL+BREAK. La consola de quien prueba no recibe nada.
$w79 = Join-Path $OutDir 'w79'; if (Test-Path -LiteralPath $w79) { Remove-Item -LiteralPath $w79 -Recurse -Force }; New-Item -ItemType Directory -Force -Path $w79 | Out-Null; $m79 = @()
[IO.File]::WriteAllText("$w79\rompe.ps1", @'
param([int]$Id)
Add-Type -Name K -Namespace A -MemberDefinition '[DllImport("kernel32.dll")] public static extern bool FreeConsole(); [DllImport("kernel32.dll")] public static extern bool AttachConsole(uint p); [DllImport("kernel32.dll")] public static extern bool GenerateConsoleCtrlEvent(uint e, uint g);'
[void][A.K]::FreeConsole(); if (-not [A.K]::AttachConsole([uint32]$Id)) { exit 5 }; [void][A.K]::GenerateConsoleCtrlEvent(1, 0); Start-Sleep -Seconds 2
'@)
New-Item -ItemType Directory -Force -Path "$w79\origen" | Out-Null; 1..40 | ForEach-Object { [IO.File]::WriteAllBytes("$w79\origen\$_.bin", (New-Object byte[] 262144)) }
[IO.File]::WriteAllText("$w79\orden.tmp", "robocopy `"$w79\origen`" `"$w79\copia`" /E /IPG:120 >`"$w79\rbc.txt`" & if errorlevel 8 (exit 1) else (exit 0)`r`n")
$p79 = Start-Process powershell.exe -PassThru -WindowStyle Hidden -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File "' + $Root + '\Sistema\lib\forensic_wrapper.ps1" -CmdFile "' + $w79 + '\orden.tmp" -Description Prueba'); [void]$p79.Handle
$t79 = 0; while (-not (Test-Path -LiteralPath "$w79\copia\2.bin") -and $t79 -lt 60) { Start-Sleep -Milliseconds 250; $t79++ }; Start-Sleep -Milliseconds 700
$q79 = Start-Process powershell.exe -PassThru -WindowStyle Hidden -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File "' + $w79 + '\rompe.ps1" -Id ' + $p79.Id); [void]$q79.WaitForExit(20000)
if (-not $p79.WaitForExit(15000)) { [void](taskkill.exe /T /F /PID $p79.Id 2>&1); $m79 += 'no_termina' } elseif ($p79.ExitCode -ne 2) { $m79 += "codigo_$($p79.ExitCode)" }
$rc79 = ''; if (Test-Path -LiteralPath "$w79\orden.tmp.rc") { $rc79 = [IO.File]::ReadAllText("$w79\orden.tmp.rc") }; if ($rc79 -ne 'INTERRUMPIDO_POR_CTRL_BREAK') { $m79 += "rc_[$rc79]" }; if (@(Get-ChildItem -LiteralPath "$w79\copia" -ErrorAction SilentlyContinue).Count -ge 40) { $m79 += 'copia_entera' }
# Verificacion de sellos: sesion sin cerrar y lineas posteriores al ultimo sello.
$l79 = Join-Path $w79 'Logs'; New-Item -ItemType Directory -Force -Path $l79 | Out-Null; $j79 = Join-Path $l79 'Forensic_Journal_Global.log'
[IO.File]::WriteAllText($j79, "uno`r`n"); $env:AMB_SEAL_FILES = $j79; $js79 = Join-Path $Root 'Sistema\lib\journal_seal.ps1'
[void](& powershell -NoProfile -ExecutionPolicy Bypass -File $js79 -Mode Seal -LogDir $l79 -Reason 'Adquisicion'); [IO.File]::AppendAllText($j79, "Sello encadenado n.1 emitido`r`ndos`r`ntres`r`n")
$a79 = Seal-Verify $l79
[void](& powershell -NoProfile -ExecutionPolicy Bypass -File $js79 -Mode Seal -LogDir $l79 -Reason 'Cierre de sesion (opcion Salir)'); [IO.File]::AppendAllText($j79, "Sello encadenado n.2 emitido`r`n")
$b79 = Seal-Verify $l79; $env:AMB_SEAL_FILES = $null
if ($a79.out -notmatch 'no es de cierre' -or $a79.out -notmatch '2 linea\(s\) posteriores' -or $a79.out -notmatch 'CORRECTO') { $m79 += 'sesion_sin_cerrar' }
if ($b79.out -match '\[NOTA\]' -or $b79.out -notmatch 'CORRECTO') { $m79 += 'sesion_cerrada' }
Report 'F-79' 'CTRL+BREAK durante una adquisicion real del wrapper: consta como interrumpida, no como completada; Verificar-Sellos avisa de una sesion sin sello de cierre y de las lineas sin sellar' ($m79.Count -eq 0) ("fallos: [{0}]" -f ($m79 -join ','))

# ---- F-81 CTRL+C repetido con la pregunta abierta, y un envoltorio que muere a medias ----------
# El wrapper REAL en su propia consola oculta; otro proceso se une a ESA consola, manda un CTRL+C,
# espera a la pregunta, teclea otros dos CTRL+C y contesta. La herramienta escribe un numero cada 0,3 s.
$w81 = Join-Path $OutDir 'w81'; if (Test-Path -LiteralPath $w81) { Remove-Item -LiteralPath $w81 -Recurse -Force }; New-Item -ItemType Directory -Force -Path $w81 | Out-Null; $m81 = @()
[IO.File]::WriteAllText("$w81\tic.ps1", "for (`$i = 1; `$i -le 30; `$i++) { [IO.File]::AppendAllText('$w81\tic.log', `"`$i``r``n`"); Start-Sleep -Milliseconds 300 }; exit 3")
[IO.File]::WriteAllText("$w81\teclas.ps1", @'
param([int]$Id, [string]$Resp, [string]$Log)
Add-Type -TypeDefinition @"
using System; using System.Runtime.InteropServices;
public static class K81 {
  [DllImport("kernel32.dll")] public static extern bool FreeConsole();
  [DllImport("kernel32.dll")] public static extern bool AttachConsole(uint p);
  [DllImport("kernel32.dll")] public static extern bool SetConsoleCtrlHandler(IntPtr h, bool a);
  [DllImport("kernel32.dll")] public static extern bool GenerateConsoleCtrlEvent(uint e, uint g);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("kernel32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr CreateFileW(string n, uint a, uint s, IntPtr p, uint d, uint f, IntPtr t);
  [StructLayout(LayoutKind.Explicit)] public struct REC { [FieldOffset(0)] public ushort t; [FieldOffset(4)] public int down; [FieldOffset(8)] public ushort rep; [FieldOffset(10)] public ushort vk; [FieldOffset(12)] public ushort sc; [FieldOffset(14)] public ushort ch; [FieldOffset(16)] public uint ctl; }
  [DllImport("kernel32.dll", CharSet=CharSet.Unicode)] public static extern bool WriteConsoleInputW(IntPtr h, REC[] r, uint n, out uint w);
  public static void Tecla(ushort vk, ushort ch, uint ctl) { IntPtr h = CreateFileW("CONIN$", 0xC0000000, 3, IntPtr.Zero, 3, 0, IntPtr.Zero); REC[] r = new REC[2]; for (int i = 0; i < 2; i++) { r[i].t = 1; r[i].down = 1 - i; r[i].rep = 1; r[i].vk = vk; r[i].ch = ch; r[i].ctl = ctl; } uint w; WriteConsoleInputW(h, r, 2, out w); }
}
"@
function Tics { if (Test-Path -LiteralPath $Log) { @([IO.File]::ReadAllLines($Log)).Count } else { 0 } }
[void][K81]::FreeConsole(); if (-not [K81]::AttachConsole([uint32]$Id)) { exit 5 }; [void][K81]::SetConsoleCtrlHandler([IntPtr]::Zero, $true)
[void][K81]::GenerateConsoleCtrlEvent(0, 0); Start-Sleep -Milliseconds 2000; $a = Tics
[K81]::Tecla(67, 3, 8); [void][K81]::GenerateConsoleCtrlEvent(0, 0); Start-Sleep -Milliseconds 700; [K81]::Tecla(67, 3, 8); Start-Sleep -Milliseconds 1200; $b = Tics
[IO.File]::WriteAllText("$Log.parada", "$a $b"); if ($Resp) { [K81]::Tecla([uint16][char]$Resp, [uint16][char]$Resp, 0) }; [K81]::Tecla(13, 13, 0)
'@)
foreach ($c in @('continuar', '', 1, '3', 30), @('abortar', 'A', 2, 'ABORTADO_POR_OPERADOR', 0)) {
    Remove-Item -Path "$w81\tic.log*", "$w81\orden.tmp*" -Force -ErrorAction SilentlyContinue
    [IO.File]::WriteAllText("$w81\orden.tmp", "powershell -NoProfile -ExecutionPolicy Bypass -File `"$w81\tic.ps1`"`r`n")
    $p81 = Start-Process powershell.exe -PassThru -WindowStyle Hidden -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File "' + $Root + '\Sistema\lib\forensic_wrapper.ps1" -CmdFile "' + $w81 + '\orden.tmp" -Description Prueba'); [void]$p81.Handle
    $t81 = 0; while (-not (Test-Path -LiteralPath "$w81\tic.log") -and $t81 -lt 80) { Start-Sleep -Milliseconds 250; $t81++ }
    $q81 = Start-Process powershell.exe -PassThru -WindowStyle Hidden -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File "' + $w81 + '\teclas.ps1" -Id ' + $p81.Id + ' -Log "' + $w81 + '\tic.log"' + $(if ($c[1]) { ' -Resp ' + $c[1] })); [void]$q81.WaitForExit(30000)
    if (-not $p81.WaitForExit(25000)) { [void](taskkill.exe /T /F /PID $p81.Id 2>&1); $m81 += "$($c[0])_no_termina" } elseif ($p81.ExitCode -ne $c[2]) { $m81 += "$($c[0])_codigo_$($p81.ExitCode)" }
    $rc81 = ''; if (Test-Path -LiteralPath "$w81\orden.tmp.rc") { $rc81 = [IO.File]::ReadAllText("$w81\orden.tmp.rc") }; if ($rc81 -ne $c[3]) { $m81 += "$($c[0])_rc_[$rc81]" }
    $pa81 = @('x', 'y'); if (Test-Path -LiteralPath "$w81\tic.log.parada") { $pa81 = [IO.File]::ReadAllText("$w81\tic.log.parada").Split(' ') }; if ($pa81[0] -ne $pa81[1]) { $m81 += "$($c[0])_no_se_para_$($pa81 -join '_')" }
    $n81 = @([IO.File]::ReadAllLines("$w81\tic.log")).Count; Start-Sleep -Milliseconds 1200; $d81 = @([IO.File]::ReadAllLines("$w81\tic.log")).Count
    if ($d81 -ne $n81) { $m81 += "$($c[0])_herramienta_suelta" }; if ($c[4] -and $d81 -ne $c[4]) { $m81 += "$($c[0])_tics_$d81" }
}
# :ACQUIRE LITERAL con un envoltorio que acaba en 0 sin dejar resultado: no puede constar como exito.
[IO.File]::WriteAllText("$w81\muere.ps1", 'param($CmdFile, $Description, $CmdCodePage, $Lang) exit 0')
$st81 = @(':TOOL_INVENTORY_ONCE', 'exit /b 0', ':UTCNOW', 'set "%~1=2026-01-01T00:00:00Z"', 'exit /b 0', ':UTCNOW_SEGS', 'set "%~1=0"', 'exit /b 0', ':LOG_CMD', 'echo LC=[%~3] RAW=[!LOG_CMD_RAWRC!]', 'exit /b 0', ':ACQ_JOURNAL', 'echo AJ=[!ACQ_EL!] LR=[!ACQ_LAST_RAWRC!]', 'exit /b 0', ':JOURNAL_SEAL', 'exit /b 0')
$o81 = Invoke-Harness 'h_muere81' @('set "PS_AVAILABLE=1"', 'set "PS_VER=5"', ('set "WRAPPER_PS1=' + $w81 + '\muere.ps1"'), 'set "CP_ACTIVE="', ('set "ACQ_CMD=' + $w81 + '\orden81.tmp"'), '>"!ACQ_CMD!" echo cmd /d /c exit 0', 'call :ACQUIRE "Prueba" "!ACQ_CMD!"', 'echo RET=[!errorlevel!]') ((Get-Routine 'ACQUIRE' 1) + (Get-Routine 'ACQ_CMD_LARGO' 5) + (Get-Routine 'ACQUIRE_NO_PS' 1) + (Get-Routine 'ACQ_RBC_PREP' 1) + (Get-Routine 'ACQ_RC_MAP' 1) + $st81)
if (-not $o81.Contains('LC=[1] RAW=[SIN_RESULTADO]') -or -not $o81.Contains('AJ=[1] LR=[SIN_RESULTADO]') -or -not $o81.Contains('RET=[1]')) { $m81 += 'sin_resultado_como_exito' }
Report 'F-81' 'CTRL+C repetido con la pregunta abierta: la herramienta sigue parada hasta que se contesta, y continuar o abortar acaban con su codigo real; un envoltorio que muere sin dejar resultado no consta como exito' ($m81.Count -eq 0) ("3 casos; fallos: [{0}]" -f ($m81 -join ','))

# ---- F-82 Formato de salida del disco de VirtualBox -----------------------------
# El bloque REAL que pregunta el formato, con cada opcion y en los dos idiomas. Un parentesis sin escapar en el
# aviso de la opcion 1 cerraba AMBARDFIR con cualquier formato distinto del original.
$i82 = [array]::IndexOf($BatLines, ':VB_FMT_ASK'); $f82 = [array]::IndexOf($BatLines, ':VB_FMT_OK')
$rut82 = @(':FMT82') + @($BatLines[$i82..($f82 - 1)]) + @(':VB_FMT_OK', 'echo R=[!vb_fmt_opt!][!VB_FMT_FLAG!][!vb_fmt_ext!]', 'exit /b 0', ':MENU_VM_VBOX', 'echo R=[CANCELADO]', 'exit /b 0')
$m82 = @(); $n82 = 0
foreach ($c in @(@('2', '.vdi', '2', '[--format VDI][.vdi]'), @('3', '.vdi', '3', '[--format VMDK][.vmdk]'), @('4', '.vdi', '4', '[--format VHD][.vhd]'), @('5', '.vdi', '5', '[--format RAW][.raw]'), @('enter', '.vdi', '', '[1][][]'),
                 @('uno_sin_formato', '', "1`r`n5", '[5][--format RAW][.raw]'), @('invalida', '.vdi', "9`r`n3", '[3][--format VMDK][.vmdk]'), @('cero', '.vdi', '0', '[CANCELADO]'))) {
    foreach ($id82 in 'ES', 'EN') {
        $n82++; $ini82 = @(('set "FORENSIC_LANG=' + $id82 + '"'), 'set "vb_src_ext="'); if ($c[1]) { $ini82 += ('set "vb_src_ext=' + $c[1] + '"') }
        $o82 = Invoke-Harness ('h_fmt82_' + $c[0] + $id82) ($ini82 + @('call :FMT82', 'echo SIGUE')) $rut82 ($c[2] + "`r`n")
        if (-not $o82.Contains($c[3]) -or -not $o82.Contains('SIGUE')) { $m82 += ($c[0] + '_' + $id82) }
    }
}
Report 'F-82' 'Formato de salida del disco de VirtualBox: VDI, VMDK, VHD, RAW, original, opcion invalida y cancelar, en los dos idiomas, sin cerrar AMBARDFIR' (($m82.Count -eq 0) -and ($n82 -eq 16)) ("{0} casos; fallos: [{1}]" -f $n82, ($m82 -join ','))

# ---- F-83 v3.1.4: pausa al salir, cifrado de discos virtuales en el menu y particion sin administrador ----
$m83 = @(); $n83 = 0
function L83([string]$a, [string]$b) { return @($BatLines[([array]::IndexOf($BatLines, $a))..([array]::IndexOf($BatLines, $b) - 1)]) }
foreach ($id in 'ES', 'EN') {
    $lg = 'set "FORENSIC_LANG=' + $id + '"'; $en = $id -eq 'EN'
    # Salida: el hash del sello queda en pantalla y hay una pausa DESPUES (pause escribe su propio texto).
    $n83++; $o = Invoke-Harness "h_83salir_$id" @($lg, 'call :SALIR_LIMPIO', 'echo RC=!errorlevel!') ((L83 ':SALIR_LIMPIO' ':MSG_INVALID') + @(':JOURNAL_SEAL', 'echo [SELLO]', 'exit /b 0')) ''
    $txt = 'Anote el hash'; if ($en) { $txt = 'Write the hash' }
    if ($o -notmatch ('(?s)\[SELLO\].*' + $txt + '[^\r\n]*\r?\n[^\r\n]*\S[^\r\n]*\r?\nRC=0')) { $m83 += "salir_$id" }
    # Menu 4 -> 5: se ofrece y lleva a la revision de cifrado; 4 sigue llevando a QEMU y 6 no existe.
    $vm = (L83 ':MENU_VM' ':MENU_VM_VMWARE') + @(':PREACQ_DISCO', 'echo [CIFRADO]', 'exit 0', ':MENU_QEMU', 'echo [QEMU]', 'exit 0', ':MENU_PRINCIPAL', 'echo [PRINCIPAL]', 'exit 0', ':WAIT', ':HDR', ':TOOL_INVENTORY_ONCE', 'exit /b 0')
    foreach ($c in @('5', '[CIFRADO]'), @('4', '[QEMU]'), @("6`r`n0", '[PRINCIPAL]')) {
        $n83++; $o = Invoke-Harness ("h_83vm_$id" + $c[0].Substring(0, 1)) @($lg, 'goto MENU_VM') $vm ($c[0] + "`r`n")
        if (-not $o.Contains($c[1]) -or $o -notmatch '(?m)^5\. .*LUKS') { $m83 += ("menu_vm_$id" + $c[0].Substring(0, 1)) }
    }
    # Particion: sin administrador avisa y pregunta (Enter = no); con administrador no pregunta.
    $pa = (L83 ':ADQ_LOGICO' ':ADQ_LOGICO_LISTA') + @(':ADQ_LOGICO_LISTA', 'echo [LISTA]', 'exit 0', ':MENU_ADQUISICION', 'echo [MENU]', 'exit 0', ':HDR', 'exit /b 0')
    $si = 'S'; if ($en) { $si = 'Y' }
    foreach ($c in @('', '', '[MENU]', 'no quiso'), @('', $si, '[LISTA]', 'decide intentarlo'), @('1', '', '[LISTA]', '')) {
        $n83++; $log = Join-Path $OutDir 'harness_log.txt'; Remove-Item -LiteralPath $log -Force -ErrorAction SilentlyContinue
        $o = Invoke-Harness ("h_83par_$id" + $n83) @($lg, ('set "IS_ADMIN=' + $c[0] + '"'), 'goto ADQ_LOGICO') $pa ($c[1] + "`r`n")
        $g = ''; if (Test-Path -LiteralPath $log) { $g = [IO.File]::ReadAllText($log) }
        if (-not $o.Contains($c[2]) -or ($c[3] -and $g -notmatch $c[3]) -or ($c[0] -and ($g -or $o -match 'NOT elevated|NO tiene privilegios'))) { $m83 += "particion_$id$n83" }
    }
}
# El aviso del disco fisico remite a la copia logica (3), que es la que funciona sin elevacion.
if (@($BatLines | Where-Object { $_ -match 'opción 2\^\) sí funciona sin elevación|option 2\^\) does work without elevation' }).Count -ne 0 -or @($BatLines | Where-Object { $_ -match 'opción 3\^\) sí funciona sin elevación' }).Count -ne 1) { $m83 += 'mensaje_disco' }
Report 'F-83' 'Al salir hay una pausa tras el sello; el menu de VMs llega a la revision de cifrado de un disco virtual; la particion sin administrador avisa y pregunta' (($m83.Count -eq 0) -and ($n83 -eq 14)) ("{0} casos; fallos: [{1}]" -f $n83, ($m83 -join ','))

# ---- F-84 Cifrado de un disco virtual con el motor y el qemu-img reales, sobre discos sinteticos ----
$qi84 = Join-Path $Root 'Sistema\herramientas\Virtualizacion\QEMU\qemu-img.exe'
if (-not (Test-Path -LiteralPath $qi84)) { Report 'F-84' 'Cifrado de un disco virtual: LUKS, BitLocker y sin cifrar' $null 'NO EJECUTADA: qemu-img no viene en el repositorio' } else {
$d84 = Join-Path $OutDir 'cif 84'; New-Item -ItemType Directory -Force -Path "$d84\sal" | Out-Null
function Disco84([string]$n, [byte[]]$firma, [int]$off, [byte]$tipo) {
    # MBR con una particion en el sector 2048 y la firma pedida dentro de ella. Sin datos reales.
    $b = New-Object byte[] 8388608; $b[510] = 0x55; $b[511] = 0xAA; $b[450] = $tipo; [BitConverter]::GetBytes([uint32]2048).CopyTo($b, 454); [BitConverter]::GetBytes([uint32]14336).CopyTo($b, 458)
    $firma.CopyTo($b, 1048576 + $off); $b[1048576 + 510] = 0x55; $b[1048576 + 511] = 0xAA; [IO.File]::WriteAllBytes("$d84\$n.raw", $b) }
Disco84 'luks' ([byte[]](0x4C, 0x55, 0x4B, 0x53, 0xBA, 0xBE, 0, 2)) 0 0x83
# VBR de BitLocker (Windows 7 o posterior): bytes de arranque, firma y GUID identificador en 0xA0.
$vbr = New-Object byte[] 176; ([byte[]](0xEB, 0x58, 0x90)).CopyTo($vbr, 0); [Text.Encoding]::ASCII.GetBytes('-FVE-FS-').CopyTo($vbr, 3); ([guid]'4967d63b-2e29-4ad8-8399-f6a339e3d001').ToByteArray().CopyTo($vbr, 160)
Disco84 'bitl' $vbr 0 7
Disco84 'ntfs' ([Text.Encoding]::ASCII.GetBytes('NTFS    ')) 3 7
$ErrorActionPreference = 'Continue'
foreach ($c in @('luks', 'vmdk', 'vmdk'), @('bitl', 'vhdx', 'vhdx'), @('ntfs', 'vdi', 'vdi'), @('luks', 'qcow2', 'qcow2')) { $null = & $qi84 convert -f raw -O $c[1] "$d84\$($c[0]).raw" "$d84\$($c[0]).$($c[2])" 2>&1 }
$ErrorActionPreference = 'Stop'
$rut84 = (L83 ':PREACQ_REQS' ':MENU_VM') + @(':MENU_VM', 'echo [MENU_VM]', 'exit 0', ':HDR', 'exit /b 0', ':VALIDATE_DEST_DIR', 'set "_VD_OK=1"', 'exit /b 0', ':TRIM_DEST_SLASH', 'exit /b 0', ':ENSURE_DIR', 'if not exist "%~1" mkdir "%~1"', 'set "_ED_OK=1"', 'exit /b 0',
          ':UTCNOW', 'set "%~1=20261226_120000Z"', 'exit /b 0', ':SANITIZE_NAME', 'set "_SN_OUT=%~1"', 'exit /b 0', ':HASH_EVIDENCE', 'echo [HASH] %~nx2 %~6', 'exit /b 0')
$m84 = @(); $n84 = 0
foreach ($c in @('luks.raw', 'LUKS'), @('luks.vmdk', 'LUKS'), @('luks.qcow2', 'LUKS'), @('bitl.raw', 'BitLocker'), @('bitl.vhdx', 'BitLocker'), @('ntfs.raw', ''), @('ntfs.vdi', '')) {
    $n84++; $f = "$d84\$($c[0])"; $h0 = (Get-FileHash -LiteralPath $f -Algorithm SHA256).Hash; $sal = "$d84\sal\$($c[0])"; New-Item -ItemType Directory -Force -Path $sal | Out-Null
    # PS_VER=4: el listado automatico, que mira las VMs del equipo, no se usa y se escribe la ruta.
    $o = Invoke-Harness ('h_84_' + $c[0].Replace('.', '_')) @(('set "PREACQ_PS1=' + $Root + '\Sistema\herramientas\Utilidades\PreAdquisicion-Cifrado.ps1"'), ('set "QEMU_IMG=' + $qi84 + '"'), 'set "PS_VER=4"', ('set "DEFAULT_DEST=' + $sal + '"'), ('set "BASE_PATH=' + $Root + '\Sistema\herramientas"'), 'goto PREACQ_DISCO') $rut84 ($f + "`r`n`r`n`r`n")
    $r = @(Get-ChildItem -LiteralPath $sal -Recurse -Filter 'EvaluacionPrevia_Disco_*.txt'); $t = ''; if ($r.Count -eq 1) { $t = [IO.File]::ReadAllText($r[0].FullName) }
    $bien = ($r.Count -eq 1) -and $o.Contains('[MENU_VM]') -and ($o -match '\[HASH\] EvaluacionPrevia_Disco_\S+ INFORME') -and ((Get-FileHash -LiteralPath $f -Algorithm SHA256).Hash -eq $h0)
    if ($c[1]) { $bien = $bien -and ($o -match 'CIFRADO DETECTADO en') -and $t.Contains($c[1]) } else { $bien = $bien -and ($o -match 'SIN CIFRADO DETECTADO') }
    if (-not $bien) { $m84 += $c[0] }
}
Report 'F-84' 'Cifrado de un disco virtual con el motor y qemu-img reales: LUKS y BitLocker se detectan en RAW, VMDK, QCOW2 y VHDX, un NTFS sin cifrar no, y el disco no cambia' ($m84.Count -eq 0) ("{0} casos; fallos: [{1}]" -f $n84, ($m84 -join ','))
Remove-Item -LiteralPath $d84 -Recurse -Force -ErrorAction SilentlyContinue }

# ---- F-85 Verificar una copia comprueba la copia y no el original, que sigue en su sitio ----
$ps85 = Join-Path $Root 'Sistema\lib\journal_seal.ps1'; $d85 = Join-Path $OutDir 'cop 85'; if (Test-Path -LiteralPath $d85) { Remove-Item -LiteralPath $d85 -Recurse -Force }; $script:m85 = @(); $script:n85 = 0; $u85 = New-Object Text.UTF8Encoding($false)
function Pon85([string]$f, [string]$t) { New-Item -ItemType Directory -Force -Path (Split-Path $f) | Out-Null; [IO.File]::WriteAllText($f, $t, $u85) }
function Sella85([string]$b, [string]$motivo) {
    $env:AMB_SEAL_FILES = "$b\Evidencias\C1\Logs\Forensic_Journal_Global.log|$b\Evidencias\C1\Logs\Forensic_Commands.log|$b\Logs\Forensic_Journal_Global.log|$b\Evidencias\C1\EV\Forensic_Journal.log"
    & powershell -NoProfile -ExecutionPolicy Bypass -File $ps85 -Mode Seal -LogDir "$b\Evidencias\C1\Logs" -Reason $motivo | Out-Null; $env:AMB_SEAL_FILES = $null }
function Ver85([string]$caso, [int]$rc, [string]$texto, [string]$dir, [string]$mapa = '') {
    # Por Verificar-Sellos.bat, como lo usa el operador. AMB_NO_PAUSE evita la pausa final.
    $env:AMB_NO_PAUSE = '1'; $script:n85++
    $env:AMB85_B = Join-Path $Root 'Verificar-Sellos.bat'; $env:AMB85_D = $dir; $env:AMB85_M = $mapa
    $o = (& $lz85 | Out-String -Width 4000); $r = $LASTEXITCODE; $env:AMB_NO_PAUSE = $null
    if ($r -ne $rc -or -not $o.Contains($texto)) { $script:m85 += $caso }
    return $o }
$lz85 = "$d85\lanza.cmd"; Pon85 $lz85 "@call ""%AMB85_B%"" ""%AMB85_D%"" ""%AMB85_M%""`r`n@exit /b %errorlevel%`r`n"
$b85 = "$d85\base"; $o85 = "$b85\Evidencias\C1"
Pon85 "$o85\Logs\Forensic_Journal_Global.log" "diario`r`n"; Pon85 "$o85\Logs\Forensic_Commands.log" "orden`r`n"; Pon85 "$o85\EV\Forensic_Journal.log" "ev`r`n"; Pon85 "$b85\Logs\Forensic_Journal_Global.log" "raiz`r`n"
Sella85 $b85 'uno'; Sella85 $b85 'Cierre de sesion'
if ((Ver85 'original' 0 'CORRECTO' "$o85\Logs").Contains('[NOTA]')) { $script:m85 += 'nota_de_mas' }
$c85 = "$d85\copia"; Copy-Item -LiteralPath $o85 -Destination $c85 -Recurse
if (-not (Ver85 'copia_integra' 0 "se han comprobado los archivos de $c85\" "$c85\Logs").Contains("$b85\Logs\Forensic_Journal_Global.log no esta en la carpeta del caso")) { $script:m85 += 'fuera_sin_avisar' }
$null = Ver85 'remapeo_inutil' 0 'no coincide con ninguna ruta sellada' "$c85\Logs" 'E:\AMB\=F:\X\'
$null = Ver85 'remapeo_sin_igual' 2 'No se ha comprobado nada' "$c85\Logs" 'E:\AMB\'
$null = Ver85 'remapeo_sin_antiguo' 2 'No se ha comprobado nada' "$c85\Logs" '=F:\X\'
# Llamado desde PowerShell, cmd parte el cambio de ruta en el "=" y el .bat tiene que unirlo.
$env:AMB_NO_PAUSE = '1'; $bs85 = Join-Path $Root 'Verificar-Sellos.bat'
$o = (& $bs85 "$c85\Logs" 'E:\AMB\=F:\X\' | Out-String -Width 4000); $script:n85++
if ($LASTEXITCODE -ne 0 -or -not $o.Contains('indicado (E:\AMB\=F:\X\) no coincide')) { $script:m85 += 'desde_PowerShell' }
$null = (& $bs85 "$c85\Logs" 'E:\AMB\=F:\X;Y\'); $script:n85++; if ($LASTEXITCODE -ne 2) { $script:m85 += 'partido_en_cuatro' }
$env:AMB_NO_PAUSE = $null
Pon85 "$c85\Logs\Forensic_Commands.log" "orxen`r`n"
$null = Ver85 'copia_alterada' 1 "$c85\Logs\Forensic_Commands.log han CAMBIADO" "$c85\Logs"
$null = Ver85 'alterada_remapeo_inutil' 1 'CAMBIADO' "$c85\Logs" 'E:\AMB\=F:\X\'
$null = Ver85 'alterada_remapeo' 1 'CAMBIADO' "$c85\Logs" "$o85\=$c85\"
Pon85 "$c85\Logs\Forensic_Commands.log" "orden`r`n"; Pon85 "$c85\EV\Forensic_Journal.log" "eX`r`n"
$null = Ver85 'evidencia_alterada' 1 "$c85\EV\Forensic_Journal.log han CAMBIADO" "$c85\Logs"
Remove-Item -LiteralPath "$c85\EV\Forensic_Journal.log"; $null = Ver85 'falta_en_la_copia' 1 "no se encuentra $c85\EV\Forensic_Journal.log" "$c85\Logs"
$t85 = "$d85\todo"; Copy-Item -LiteralPath $b85 -Destination $t85 -Recurse; $tl85 = "$t85\Evidencias\C1\Logs"
if ((Ver85 'todo_integro' 0 'CORRECTO' $tl85).Contains('no esta en la carpeta')) { $script:m85 += 'raiz_fuera' }
Pon85 "$t85\Logs\Forensic_Journal_Global.log" "raix`r`n"; $null = Ver85 'raiz_alterada' 1 "$t85\Logs\Forensic_Journal_Global.log han CAMBIADO" $tl85; Pon85 "$t85\Logs\Forensic_Journal_Global.log" "raiz`r`n"
Sella85 $t85 'Cierre tras copiar'; Remove-Item -LiteralPath $b85 -Recurse -Force
if ((Ver85 'falta_el_de_fuera' 1 "no se encuentra $b85\Logs\Forensic_Journal_Global.log" "$c85\Logs").Contains('no esta en la carpeta')) { $script:m85 += 'nota_falsa' }
$null = Ver85 'cadena_continuada' 0 'CORRECTO' $tl85
Push-Location "$t85\Evidencias"; $null = Ver85 'ruta_relativa' 0 'CORRECTO' 'C1\Logs'; Pop-Location
Pon85 "$tl85\Forensic_Journal_Global.log" "diariX`r`n"; $null = Ver85 'continuada_alterada' 1 'CAMBIADO' $tl85
# Un sello sin ningun registro de nombre fijo, con el archivo en una subcarpeta.
$su85 = "$d85\su"; $sw85 = "$d85\sw"; Pon85 "$su85\sub\x.dat" 'equis'; $env:AMB_SEAL_FILES = "$su85\sub\x.dat"
& powershell -NoProfile -ExecutionPolicy Bypass -File $ps85 -Mode Seal -LogDir $su85 -Reason 'Cierre de sesion' | Out-Null; $env:AMB_SEAL_FILES = $null; Copy-Item -LiteralPath $su85 -Destination $sw85 -Recurse
$null = Ver85 'subcarpeta' 0 'CORRECTO' $su85; $null = Ver85 'subcarpeta_copia' 0 "los archivos de $sw85\" $sw85
Pon85 "$sw85\sub\x.dat" 'equiz'; $null = Ver85 'subcarpeta_alterada' 1 "$sw85\sub\x.dat han CAMBIADO" $sw85
Remove-Item -LiteralPath "$sw85\sub\x.dat"; $null = Ver85 'subcarpeta_falta' 1 'no se encuentra' $sw85
Remove-Item -LiteralPath "$su85\sub\x.dat"; $null = Ver85 'subcarpeta_original_falta' 1 "no se encuentra $su85\sub\x.dat" $su85
Report 'F-85' 'Verificar una copia comprueba la copia y no el original: alterada, con un archivo de menos, con un cambio de ruta que no sirve, con toda la estructura y con la cadena continuada tras moverla' ($script:m85.Count -eq 0) ("{0} casos; fallos: [{1}]" -f $script:n85, ($script:m85 -join ','))
Remove-Item -LiteralPath $d85 -Recurse -Force -ErrorAction SilentlyContinue

# ---- F-86 Cada asiento va al diario de su evidencia, y todo diario en el que se escribe queda sellado ----
# :LOG_EVENT y :JOURNAL_SEAL son los literales, con el journal_seal.ps1 real. Como Invoke-Harness pone su propio
# :LOG_EVENT, aqui el del programa se llama :RLE, tambien en las llamadas.
$m86 = @(); $n86 = 0; $b86 = Join-Path $OutDir 'ev 86'; $lg86 = "$b86\CASO\Logs"; $an86 = "$b86\CASO\EV-DISCO\Derivados"; $sel86 = Join-Path $Root 'Sistema\lib\journal_seal.ps1'
function Limpia86 { if (Test-Path -LiteralPath $b86) { Remove-Item -LiteralPath $b86 -Recurse -Force }; foreach ($d in $lg86, $an86, "$b86\CASO\EV-01") { New-Item -ItemType Directory -Force -Path $d | Out-Null }; [IO.File]::WriteAllText("$an86\Forensic_Journal.log", "anterior`r`n") }
function Lee86([string]$f) { if (Test-Path -LiteralPath $f) { return [IO.File]::ReadAllText($f) } else { return '' } }
$rle86 = @(((L83 ':LOG_EVENT' ':LOG_CTX') + (L83 ':JOURNAL_SEAL' ':CASE_REPO')) | ForEach-Object { $_ -replace '^:LOG_EVENT\s*$', ':RLE' -replace 'call :LOG_EVENT\b', 'call :RLE' }) + @(':UTCNOW', 'set "%~1=20261231_120000Z"', 'exit /b 0', ':LOG_INIT', ':LOG_CTX', ':HDR', ':TOOL_INVENTORY_ONCE', 'exit /b 0')
$ini86 = @(('set "SYS_DIR=' + $b86 + '\x\Windows\Sistema"'), ('set "LOG_DIR=' + $lg86 + '"'), ('set "SEAL_PS1=' + $sel86 + '"'), 'set "PS_AVAILABLE=1"', 'set "LINE=-"')
# Al entrar en cualquier menu, lo que se anote ya no es de la evidencia anterior. La lista sale del .bat: un menu nuevo tambien se prueba.
$men86 = @($BatLines | Where-Object { $_ -match '^:(MENU_\w+|\w+_MENU_SHOW)\s*$' } | ForEach-Object { $_.Trim() })
if ($men86.Count -lt 16) { $m86 += "menus_$($men86.Count)" }
foreach ($l in $men86) {
    $n86++; Limpia86; $i = [array]::IndexOf($BatLines, $l); $j = $i; while ($BatLines[$j] -notmatch '^(cls\s*$|if .*goto MP_|call :MP_|goto MP_)') { $j++ }
    $null = Invoke-Harness 'h_86menu' ($ini86 + @(('set "DEST=' + $an86 + '"'), "goto $($l.Substring(1))")) (@($BatLines[$i..($j - 1)]) + @('call :RLE "asiento nuevo"', 'exit 0') + $rle86)
    if ((Lee86 "$an86\Forensic_Journal.log") -ne "anterior`r`n" -or (Lee86 "$lg86\Forensic_Journal_Global.log") -notmatch 'asiento nuevo') { $m86 += $l.Substring(1) }
}
# La copia logica anota en su propia carpeta, tambien despues de otra adquisicion; lo previo a crearla, en el diario del caso.
$n86++; Limpia86
$o = Invoke-Harness 'h_86copia' ($ini86 + @(('set "DEFAULT_DEST=' + $b86 + '\CASO\EV-01"'), 'set "LOG_SRC=C:\origen"', 'set "LOG_SRC_TYPE=FOLDER"', 'set "DEST="', 'goto ADQ_LOG_DEST_ASK')) ((L83 ':ADQ_LOG_DEST_ASK' ':ADQ_LOG_NAME_ASK') + @('call :RLE "asiento de la copia"', 'echo SALIDA=[!DEST!]', 'call :JOURNAL_SEAL "prueba"', 'exit 0',
    ':VALIDATE_DEST_DIR', 'set "_VD_OK=1"', 'exit /b 0', ':TRIM_DEST_SLASH', ':DEST_INSIDE_SRC', 'exit /b 0', ':WARN_DEST_SAME_VOLUME', 'set "_WDS_OK=1"', 'call :RLE "aviso previo"', 'exit /b 0') + $rle86) "`r`n"
$cop86 = "$b86\CASO\EV-01\Windows\AdquisicionLogica\Forensic_Journal.log"
if ((Lee86 $cop86) -notmatch 'asiento de la copia' -or (Lee86 $cop86) -match 'aviso previo' -or (Lee86 "$lg86\Forensic_Journal_Global.log") -notmatch 'aviso previo' -or (Lee86 "$an86\Forensic_Journal.log") -ne "anterior`r`n") { $m86 += 'copia_logica' }
if (-not (Lee86 "$lg86\Forensic_Seals.jsonl").Contains('AdquisicionLogica\\Forensic_Journal.log')) { $m86 += 'copia_sin_sello' }
# DEST es tambien la "Salida" que :ACQUIRE apunta en Forensic_Commands.log: tiene que ser la de la copia.
if (-not $o.Contains("SALIDA=[$b86\CASO\EV-01\Windows\AdquisicionLogica]")) { $m86 += 'salida_ajena' }
# RAM y KAPE avisan antes de crear su carpeta: ese diario tambien se sella aunque DEST ya apunte a otra.
$n86++; Limpia86
$null = Invoke-Harness 'h_86sello' ($ini86 + @(('set "DEST=' + $b86 + '\CASO\EV-01"'), 'call :RLE "aviso previo"', ('set "DEST=' + $an86 + '"'), 'call :RLE "volcado"', 'call :RLE "otro" "RAM" "EXITO"', 'set "DEST="', 'call :JOURNAL_SEAL "prueba"')) $rle86
$j86 = Lee86 "$lg86\Forensic_Seals.jsonl"
if (-not $j86.Contains('EV-01\\Forensic_Journal.log') -or -not $j86.Contains('Derivados\\Forensic_Journal.log')) { $m86 += 'diario_sin_sello' }
if ((Lee86 "$lg86\Forensic_Seal_Files.lst") -match '[ \t]\r?\n') { $m86 += 'lista_con_espacios' }
$v86 = Seal-Verify $lg86; if ($v86.rc -ne 0) { $m86 += "verifica_$($v86.rc)" }
$n86++; if (Test-Path -LiteralPath "$b86\CASO\EV-01\Forensic_Journal.log") { [IO.File]::WriteAllText("$b86\CASO\EV-01\Forensic_Journal.log", (Lee86 "$b86\CASO\EV-01\Forensic_Journal.log").Replace('aviso', 'Aviso')) }
$v86 = Seal-Verify $lg86; if ($v86.rc -ne 1) { $m86 += "alterado_$($v86.rc)" }
# La opcion 8 sigue diciendo cual fue el ultimo diario de evidencia, aunque DEST ya este vacio.
foreach ($c in @($true, 'EV-DISCO\Derivados\Forensic_Journal.log'), @($false, 'dentro de cada carpeta de destino')) {
    $n86++; Limpia86; [IO.File]::WriteAllText("$lg86\Forensic_Commands.log", "x`r`n"); $pre = @(); if ($c[0]) { $pre = @(('set "DEST=' + $an86 + '"'), 'call :RLE "asiento"', 'set "DEST="') }
    $o = Invoke-Harness 'h_86ver' ($ini86 + $pre + @('goto VER_COMANDOS')) ((L83 ':VER_COMANDOS' ':MENU_VOLCADO') + @(':MENU_PRINCIPAL', 'exit 0') + $rle86)
    if (-not $o.Contains($c[1])) { $m86 += "opcion8_$($c[0])" }
}
Report 'F-86' 'Cada asiento va al diario de su evidencia: ningun menu hereda la carpeta anterior, la copia logica tiene diario propio y todo diario escrito se sella' ($m86.Count -eq 0) ("{0} casos; fallos: [{1}]" -f $n86, ($m86 -join ','))

# ---- F-17 el proyecto no fue modificado por las pruebas ----------------------
$after = (Get-FileHash $Bat -Algorithm SHA256).Hash
Report 'F-17' 'Las pruebas no modifican el orquestador del proyecto (hash al inicio = hash al final)' ($after -eq $BatHashInicial) ("inicio={0} fin={1}" -f $BatHashInicial.Substring(0,16), $after.Substring(0,16))
[System.IO.File]::WriteAllLines((Join-Path $OutDir 'RESULTADOS.txt'), $script:results)
$noEj = @($script:results | Where-Object { $_.StartsWith('[NO EJECUTADA]') }).Count
$aprob = $script:results.Count - $script:fail - $noEj
$resumen = "RESUMEN: $aprob aprobadas, $($script:fail) fallidas, $noEj no ejecutadas, de $($script:results.Count)"
Write-Output $resumen
if ($script:fail -eq 0) { exit 0 }
exit 1
