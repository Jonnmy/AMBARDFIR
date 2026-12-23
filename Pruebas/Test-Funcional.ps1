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
    $all = @('@echo off', 'setlocal enabledelayedexpansion', 'set "FORENSIC_LANG=ES"') + $body + @('exit /b 0', ':LOG_EVENT', 'set "_hl_m=%~1"', '>>"%~dp0harness_log.txt" echo(!_hl_m!', 'exit /b 0') + $routines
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
    if (-not $p.WaitForExit(60000)) { try { $p.Kill() } catch {}; return 'TIMEOUT (bucle sin salida)' }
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
$wd = Get-Routine 'WARN_DEST_SAME_VOLUME' 2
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
$dis = (Get-Routine 'DEST_INSIDE_SRC' 1) + (Get-Routine 'LEN' 1)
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
# la rutina :ADQ_CHECK_DEST_NOT_SOURCE completa (hasta :ADQ_DVS_UNC incluida).
$ks = [array]::IndexOf($BatLines, 'set "_k_sv_dl=!DRV_LETTER!"'); $ke = $ks; while ($BatLines[$ke] -notmatch '^if "!_ADQ_DVS_OK!"=="0" goto KAPE_DEST_ASK') { $ke++ }
$kblk = @($BatLines[$ks..$ke] | ForEach-Object { $_ -replace 'goto KAPE_DEST_ASK', 'set "BLOQ=1"' })
$cs = [array]::IndexOf($BatLines, ':ADQ_CHECK_DEST_NOT_SOURCE'); $ce = [array]::IndexOf($BatLines, ':ADQ_DVS_UNC') + 2
$body = @('set "SRC=C:"', 'set "DRV_LETTER=Q"', 'set "DRV_PATH=Q:"')
foreach ($c in @(@('MISMO', 'C:\Casos\kape'), @('OTRO', 'E:\Casos\kape'), @('RED', '\\srv\casos'))) { $body += @('set "BLOQ=0"', ('set "DEST=' + $c[1] + '"')) + $kblk + @(('echo ' + $c[0] + '=[!BLOQ!] DL=[!DRV_LETTER!] DP=[!DRV_PATH!]')) }
$o = Invoke-Harness 'h_kdns' $body @($BatLines[$cs..$ce])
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
# Rutina LITERAL :ADQ_CHECK_DEST_NOT_SOURCE completa (hasta :ADQ_DVS_UNC incluida).
# Sin PowerShell (salvo el caso FIS): se resuelve la unidad por el propio nombre.
$cs = [array]::IndexOf($BatLines, ':ADQ_CHECK_DEST_NOT_SOURCE'); $ce = [array]::IndexOf($BatLines, ':ADQ_DVS_UNC') + 2
$cases41 = @(@('LH', '\\localhost\C$\Evid', '0'), @('IP', '\\127.0.0.1\c$\Evid', '0'), @('CN', ('\\' + $env:COMPUTERNAME + '\C$\Evid'), '0'), @('LP', '\\?\C:\Evid', '0'), @('DV', '\\.\C:\Evid', '0'),
             @('OTRA', '\\localhost\E$\Evid', '1'), @('RED', '\\srv\casos', '1'), @('LUNC', '\\?\UNC\srv\casos', '1'), @('SHR', '\\localhost\compartido\Evid', '0'))
$body = @('set "DRV_LETTER=C"', 'set "DRV_PATH=C:"')
foreach ($c in $cases41) { $body += @(('set "DEST=' + $c[1] + '"'), 'call :ADQ_CHECK_DEST_NOT_SOURCE', ('echo ' + $c[0] + '=[!_ADQ_DVS_OK!]')) }
# Disco FISICO de origen = disco del sistema (consulta de solo lectura con Get-Partition,
# como F-33): \\localhost\C$ debe bloquearse por el MISMO disco, no darse por red.
$sysIdx41 = (Get-Partition -DriveLetter ($env:SystemDrive.Substring(0,1)) | Get-Disk).Number
$body += @('set "DRV_LETTER="', 'set "DRV_PATH=\\.\PHYSICALDRIVE9"', ('set "real_idx=' + $sysIdx41 + '"'), 'set "PS_AVAILABLE=1"', ('set "DEST=\\localhost\' + $env:SystemDrive.Substring(0,1) + '$\Evid"'), 'call :ADQ_CHECK_DEST_NOT_SOURCE', 'echo FIS=[!_ADQ_DVS_OK!]')
$logF = Join-Path $OutDir 'harness_log.txt'; if (Test-Path $logF) { Remove-Item $logF -Force }
$o = Invoke-Harness 'h_dvs_n2' $body @($BatLines[$cs..$ce])
$lg41 = ''; if (Test-Path $logF) { $lg41 = [System.IO.File]::ReadAllText($logF) }
$bad = @(); foreach ($c in $cases41) { if ($o -notmatch ([regex]::Escape($c[0] + '=[' + $c[2] + ']'))) { $bad += $c[0] } }
if ($o -notmatch 'FIS=\[0\]') { $bad += 'FIS' }
$nRed = ([regex]::Matches($lg41, 'no comparte disco fisico')).Count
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
# disco) y :ADQ_MARK_PARTIAL literal. dd estatico: igual / distinto; dd vivo: no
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
$rt50 = $asr + (Get-Routine 'ADQ_MARK_PARTIAL' 1) + $acq49 + @(':UTCNOW', 'set "%~1=20261220_000000Z"', 'exit /b 0')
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
    if ($c.n -eq 'DISTINTA') { $hit = $hit -and $rt.Contains('ESTADO=DISTINTO') -and (@(Get-ChildItem -LiteralPath $d50 -Filter 'distinta_PARCIAL_*.txt').Count -eq 1) }
    if ($c.n -eq 'VIVA') { $hit = $hit -and ($rt -eq '') -and ($o -match 'TRANSFERENCIA NO VERIFICABLE') }
    if ($c.n -eq 'DC3DD' -or $c.n -eq 'EWF') { $hit = $hit -and $rt.Contains('REFERENCIA=SHA256:' + $sha50) }
    if ($c.n -eq 'DC3DD_N') { $hit = $hit -and ($rt -eq '') }
    $res50 += ('{0}:{1}' -f $c.n, $hit); $ok50 = $ok50 -and $hit
}
Remove-Item -LiteralPath $d50 -Recurse -Force -ErrorAction SilentlyContinue
Report 'F-50' 'F-11/S-04: relectura del origen (sintetico): dd igual = COINCIDE; distinto = PARCIAL con testigo; vivo = transferencia no verificable (NOVERIF); dc3dd/ewfacquire contra el hash de su log; N = omitida' $ok50 ($res50 -join ' ')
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
$acq54 = @(':ACQUIRE', 'set "ACQ_LAST_RAWRC=0"', 'if "%AMB_T_MODE%"=="vacio" mkdir "!adb_acq_dest!\data\misc" >nul 2>&1', 'if "%AMB_T_MODE%"=="ok" mkdir "!adb_acq_dest!" >nul 2>&1', 'if "%AMB_T_MODE%"=="ok" >"!adb_acq_dest!\f.txt" echo hola', 'if "%AMB_T_MODE%"=="parcial" mkdir "!adb_acq_dest!" >nul 2>&1', 'if "%AMB_T_MODE%"=="parcial" >"!adb_acq_dest!\g.txt" echo hola', 'if "%AMB_T_MODE%"=="parcial" set "ACQ_LAST_RAWRC=1"', 'if "%AMB_T_MODE%"=="parcial" exit /b 1', 'if "%AMB_T_MODE%"=="error" set "ACQ_LAST_RAWRC=1"', 'if "%AMB_T_MODE%"=="error" exit /b 1', 'exit /b 0',
    ':HASH_EVIDENCE', 'echo HASH=[%~1][%~5][%~6]', 'exit /b 0', ':ADB_NAV_BROWSE', 'echo FIN=[NAVEGADOR]', 'exit /b 0')
$res54 = @{}
foreach ($m in 'vacio', 'ok', 'parcial', 'error') {
    $dd = Join-Path $OutDir ('adb54 ' + $m + ' (x) & y'); if (Test-Path -LiteralPath $dd) { Remove-Item -LiteralPath $dd -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $dd | Out-Null
    $env:AMB_T_MODE = $m; $env:AMB_T_ADB = Join-Path $dd 'data'
    $hl = Join-Path $OutDir 'harness_log.txt'; $l0 = 0; if (Test-Path -LiteralPath $hl) { $l0 = @([System.IO.File]::ReadAllLines($hl)).Count }
    $b54 = @('set "adb_acq_dest=%AMB_T_ADB%"', 'set "adb_pull_src=/data"') + @($BatLines[$ia54..$ib54]) + @('echo FIN=[ADQUIRIDO]')
    $o = Invoke-Harness ('h_adb54_' + $m) $b54 ($acq54 + @($BatLines[$pa54..($pb54 - 1)])) ("`r`n" * 5)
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
$rt55 = (Get-Routine 'ACQUIRE' 1) + (Get-Routine 'ACQUIRE_NO_PS' 1) + (Get-Routine 'ACQ_RBC_PREP' 1) + (Get-Routine 'ACQ_RC_MAP' 1) + $st55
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
$rt57 = (Get-Routine 'VBOX_COPY_EXTERNAL_MEDIA' 1) + (Get-Routine 'VBOX_CHECK_EXTERNAL' 1) + (Get-Routine 'VBOX_LOAD_HDDS' 1) + (Get-Routine 'VBOX_HDD_PUSH' 1) + (Get-Routine 'VBOX_HDD_LOOKUP' 1) + (Get-Routine 'VBOX_PATH_UNDER' 1) + (Get-Routine 'STRLEN_STR' 1) + (Get-Routine 'HDRLEN' 1) +
        @(':ENSURE_DIR', 'mkdir "%~1" >nul 2>&1', 'set "_ED_OK=1"', 'exit /b 0', ':HASH_EVIDENCE', 'echo HASH=[%~2][%~3]', 'exit /b 0')
$hl = Join-Path $OutDir 'harness_log.txt'; $l0 = 0; if (Test-Path -LiteralPath $hl) { $l0 = @([System.IO.File]::ReadAllLines($hl)).Count }
$o = Invoke-Harness 'h_chain57' @('set "VBOX_EXE=%AMB_T_VB%"', 'set "VBC_UUID=vm57"', 'set "VBC_VMFOLDER=%AMB_T_V%"', 'set "VBC_EVIDENCE=%AMB_T_E%"', 'call :VBOX_COPY_EXTERNAL_MEDIA', 'echo N=[!_vbcx_n!]') $rt57
$lg57 = ''; if (Test-Path -LiteralPath $hl) { $lg57 = (@([System.IO.File]::ReadAllLines($hl)) | Select-Object -Skip $l0) -join ' | ' }
$mf57 = ''; $mp = Join-Path $ev57 'Discos_Externos_MANIFIESTO.txt'; if (Test-Path -LiteralPath $mp) { $mf57 = [System.IO.File]::ReadAllText($mp) }
$cp57 = Join-Path $ev57 'Discos_Externos\base57.vdi'; $cpe57 = Test-Path -LiteralPath $cp57
$ok57 = ($o -match 'N=\[1\]') -and (Test-Path -LiteralPath $cp57) -and ($mf57.Contains($b57)) -and ($lg57 -match 'ancestro n\.1 .*DENTRO') -and ($lg57 -match 'ancestro n\.2 .*FUERA') -and ($o -match 'HASH=\[') -and -not (Test-Path -LiteralPath (Join-Path $ev57 'Discos_Externos\{d1}.vdi'))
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
