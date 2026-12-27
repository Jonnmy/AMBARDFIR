#Requires -Version 2.0
<#
.SYNOPSIS
    AMBARDFIR v3.1 - Sellado encadenado (hash chain) de los registros de la sesion.

.DESCRIPTION
    Modo Seal  : calcula el SHA-256 y el tamano en bytes de cada registro indicado y
                 anade UN sello (una linea JSON) a <LogDir>\Forensic_Seals.jsonl. Cada
                 sello incluye el hash del sello anterior ("prev") y su propio hash
                 ("chain") = SHA-256 del cuerpo del sello, que ya contiene "prev".
    Modo Verify: recorre Forensic_Seals.jsonl y comprueba, para cada sello,
                 (1) que su "chain" corresponde a su contenido,
                 (2) que su "prev" es el "chain" del sello anterior (no falta ni sobra
                     ningun sello intermedio) y
                 (3) que los primeros <bytes> bytes de cada registro sellado siguen
                     teniendo el mismo SHA-256 (los registros solo crecen por anexion,
                     asi que lo sellado debe seguir siendo un prefijo identico).

    QUE DEMUESTRA: que el contenido de los registros en el instante de cada sello no
    se ha modificado despues, y que la secuencia de sellos esta completa hasta el
    ultimo sello presente.
    QUE NO DEMUESTRA (limitacion declarada): quien pueda escribir en TODOS los
    archivos podria recalcular la cadena completa. Por eso el hash del ultimo sello
    se muestra al operador para que lo anote en el formulario de cadena de custodia
    (anclaje externo). Tampoco protege lo escrito DESPUES del ultimo sello, ni
    sustituye a la verificacion del hash de la propia evidencia. Ademas:
      - Si se BORRAN los ultimos sellos, la cadena restante sigue siendo
        consistente: solo el hash anotado fuera del equipo lo delata.
      - Sellos y registros los produce el mismo proceso en el mismo medio: el
        sello prueba integridad DESDE el sello, no autoria ni hora independiente
        (la hora "utc" sale del reloj del equipo).
      - Solo cubre los archivos listados en AMB_SEAL_FILES en cada sello.

    Compatibilidad: Seal funciona en PowerShell 2.0+ (sin ConvertTo-Json ni
    Get-FileHash). Verify tambien (analiza las lineas con expresiones regulares).

.PARAMETER Mode     Seal | Verify
.PARAMETER LogDir   Carpeta que contiene (o contendra) Forensic_Seals.jsonl.
.PARAMETER Reason   Motivo del sello (texto libre corto). Solo en Seal.
.PARAMETER Remap    Solo en Verify: "PREFIJO_ANTIGUO=PREFIJO_NUEVO" (p. ej. E:\=F:\). Se
                    comprueban siempre los registros de LogDir, aunque se hayan movido o
                    copiado; solo hace falta para lo que estaba fuera de la carpeta del caso
                    y no conserva la estructura.

    Los archivos a sellar llegan por la variable de entorno AMB_SEAL_FILES (rutas
    separadas por "|"), no por la linea de comandos: asi ninguna ruta con comillas,
    apostrofos o "&" puede romper ni inyectar nada.
#>
param(
    [Parameter(Mandatory = $true)][ValidateSet('Seal', 'Verify')][string]$Mode,
    [Parameter(Mandatory = $true)][string]$LogDir,
    [string]$Reason = '',
    [string]$Remap = ''
)

$ErrorActionPreference = 'Stop'
# [R-06] Una barra final dentro de comillas ("E:\Logs\") llega como "E:\Logs""
# por las reglas de argv de Windows: se limpia. -Remap tambien puede llegar por
# la variable de entorno AMB_REMAP (asi Verificar-Sellos.bat evita el problema).
$LogDir = $LogDir.Trim().TrimEnd('"')
if (-not $Remap -and $env:AMB_REMAP) { $Remap = $env:AMB_REMAP }
$Remap = $Remap.Trim().Trim('"')
$SealFile = Join-Path $LogDir 'Forensic_Seals.jsonl'
$LockFile = Join-Path $LogDir 'Forensic_Seals.lock'
$Genesis  = '0' * 64
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

function Get-Sha256Hex([byte[]]$Bytes) {
    $h = [System.Security.Cryptography.SHA256]::Create()
    try { $d = $h.ComputeHash($Bytes) } finally { $h.Clear() }
    return ([System.BitConverter]::ToString($d) -replace '-', '').ToLowerInvariant()
}

function Get-StringSha256([string]$Text) {
    return (Get-Sha256Hex ($Utf8NoBom.GetBytes($Text)))
}

# SHA-256 de los primeros $Length bytes de un archivo (o de todo si $Length -lt 0).
# FileShare ReadWrite: el registro puede estar abierto por otra escritura.
function Get-FilePrefixSha256([string]$Path, [long]$Length) {
    $fs = New-Object System.IO.FileStream($Path, [System.IO.FileMode]::Open,
        [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
    $h = [System.Security.Cryptography.SHA256]::Create()
    try {
        if ($Length -lt 0) { $Length = $fs.Length }
        if ($fs.Length -lt $Length) { return $null }   # el archivo se ha TRUNCADO
        $buf = New-Object byte[] 1048576
        $left = $Length
        while ($left -gt 0) {
            $want = [int][Math]::Min([long]$buf.Length, $left)
            $n = $fs.Read($buf, 0, $want)
            if ($n -le 0) { return $null }
            [void]$h.TransformBlock($buf, 0, $n, $null, 0)
            $left -= $n
        }
        [void]$h.TransformFinalBlock((New-Object byte[] 0), 0, 0)
        return ([System.BitConverter]::ToString($h.Hash) -replace '-', '').ToLowerInvariant()
    }
    finally { $h.Clear(); $fs.Close() }
}

# Escapado JSON minimo y estricto (comillas, barra invertida y controles).
function ConvertTo-JsonString([string]$s) {
    if ($null -eq $s) { return '""' }
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append('"')
    foreach ($c in $s.ToCharArray()) {
        $code = [int]$c
        if ($c -eq '"') { [void]$sb.Append('\"') }
        elseif ($c -eq '\') { [void]$sb.Append('\\') }
        elseif ($code -lt 0x20) { [void]$sb.Append(('\u{0:x4}' -f $code)) }
        else { [void]$sb.Append($c) }
    }
    [void]$sb.Append('"')
    return $sb.ToString()
}

# Decodificador SECUENCIAL (inverso exacto de ConvertTo-JsonString). Una version
# anterior aplicaba sustituciones globales y "\\ubead" (barra escapada + carpeta
# "ubead") se convertia en un caracter Unicode: falso "archivo no encontrado".
function ConvertFrom-JsonString([string]$s) {
    $sb = New-Object System.Text.StringBuilder
    $i = 0
    while ($i -lt $s.Length) {
        $c = $s[$i]
        if ($c -eq '\' -and ($i + 1) -lt $s.Length) {
            $n = $s[$i + 1]
            if ($n -eq 'u' -and ($i + 5) -lt $s.Length) {
                [void]$sb.Append([char][Convert]::ToInt32($s.Substring($i + 2, 4), 16)); $i += 6; continue
            }
            [void]$sb.Append($n); $i += 2; continue
        }
        [void]$sb.Append($c); $i++
    }
    return $sb.ToString()
}

function Read-SealLines {
    if (-not (Test-Path -LiteralPath $SealFile)) { return @() }
    $raw = [System.IO.File]::ReadAllText($SealFile, $Utf8NoBom)
    return @($raw -split "`n" | ForEach-Object { $_.TrimEnd("`r") } | Where-Object { $_ -ne '' })
}

$ChainRx = ',"chain":"([0-9a-f]{64})"\}$'

# ---------------------------------------------------------------------------
if ($Mode -eq 'Seal') {
    if (-not (Test-Path -LiteralPath $LogDir)) { throw "LogDir no existe: $LogDir" }
    # [R-07] Exclusion mutua: dos sellos simultaneos sobre el mismo archivo
    # bifurcarian la cadena (ambos encadenarian sobre el mismo sello anterior).
    $mName = 'Global\AMBARDFIR_SEAL_' + (Get-StringSha256 $SealFile.ToLowerInvariant()).Substring(0, 32)
    $mutex = New-Object System.Threading.Mutex($false, $mName)
    # [v3.1 - AUD N6] Sin el cerrojo NO se escribe ningun sello. Antes, agotado el plazo,
    # el sello se escribia sin exclusion mutua y ReleaseMutex lanzaba despues: el .bat
    # registraba "no se pudo emitir" con el sello YA escrito. Un mutex abandonado por un
    # proceso muerto si queda en poder de este. AMB_SEAL_WAIT_MS solo lo usan las
    # pruebas (plazo por defecto: 60 s).
    $waitMs = 60000
    if ($env:AMB_SEAL_WAIT_MS -match '^\d+$') { $waitMs = [int]$env:AMB_SEAL_WAIT_MS }
    $owned = $false
    $t0 = [DateTime]::UtcNow
    try { $owned = $mutex.WaitOne($waitMs) } catch [System.Threading.AbandonedMutexException] { $owned = $true }
    if (-not $owned) {
        [Console]::Error.WriteLine('ERROR: no se obtuvo el cerrojo de ' + $SealFile + ' en el plazo; NO se ha escrito ningun sello.')
        $mutex.Close()
        exit 1
    }
    # [v3.1 - cerrojo entre sistemas] El mutex con nombre solo excluye procesos de ESTE
    # Windows. Si la carpeta Logs del caso la sellan tambien la mitad Linux (medio
    # compartido o de red) u otro equipo, hace falta un cerrojo visible por todos: el
    # ARCHIVO Forensic_Seals.lock junto a Forensic_Seals.jsonl, creado de forma atomica
    # (CreateNew) con una linea ASCII "windows|<equipo>|<PID>|<UTC ISO8601 Z>" y abierto
    # durante todo el sellado. Mismo protocolo que Linux. Se reintenta cada 200 ms dentro
    # del mismo plazo; un cerrojo con mas de 300 s (proceso muerto) se anota y se elimina.
    # Sin cerrojo NO se escribe ningun sello (igual que N6).
    $lockFs = $null
    $staleNote = ''
    while ($true) {
        try {
            $lockFs = [System.IO.File]::Open($LockFile, [System.IO.FileMode]::CreateNew, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
            $lb = [System.Text.Encoding]::ASCII.GetBytes('windows|' + $env:COMPUTERNAME + '|' + $PID + '|' + [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture) + "`n")
            $lockFs.Write($lb, 0, $lb.Length); $lockFs.Flush()
            break
        } catch {
            if ($null -ne $lockFs) { $lockFs.Close(); $lockFs = $null }
            try {
                $li = New-Object System.IO.FileInfo($LockFile)
                if ($li.Exists -and (([DateTime]::UtcNow - $li.LastWriteTimeUtc).TotalSeconds -gt 300)) {
                    $lc = ''
                    try { $lc = [System.IO.File]::ReadAllText($LockFile).Trim() } catch { $lc = '(ilegible)' }
                    $sn = 'cerrojo de sellado CADUCADO (mas de 300 s) eliminado: ' + $LockFile + ' [' + $lc + ']'
                    [Console]::Error.WriteLine('AVISO: ' + $sn)
                    $staleNote = $staleNote + ' [' + $sn + ']'
                    [System.IO.File]::Delete($LockFile)
                    continue
                }
            } catch { }
        }
        if ((([DateTime]::UtcNow - $t0).TotalMilliseconds) -ge $waitMs) { break }
        Start-Sleep -Milliseconds 200
    }
    if ($null -eq $lockFs) {
        [Console]::Error.WriteLine('ERROR: el cerrojo ' + $LockFile + ' esta ocupado por otro proceso o sistema; NO se ha escrito ningun sello.')
        $mutex.ReleaseMutex(); $mutex.Close()
        exit 1
    }
    # El cerrojo caducado queda constancia en el propio sello (campo "reason", formato sin cambios).
    if ($staleNote) { $Reason = $Reason + $staleNote }
    try {
    $prev = $Genesis
    $seq = 1
    $lines = @(Read-SealLines)  # @(): con un solo sello la funcion devolveria un escalar
    if ($lines.Count -gt 0) {
        $last = $lines[$lines.Count - 1]
        $m = [regex]::Match($last, $ChainRx)
        if ($m.Success) { $prev = $m.Groups[1].Value }
        else {
            # [R-04] Ultimo sello ilegible: no se bloquea todo sellado posterior. Se abre
            # un tramo nuevo, DECLARADO en el propio sello; Verify lo marcara como rotura.
            $Reason = '[CADENA INTERRUMPIDA: el sello anterior es ilegible] ' + $Reason
            [Console]::Error.WriteLine('AVISO: el ultimo sello esta danado; se abre un tramo nuevo de la cadena.')
        }
        $ms = [regex]::Match($last, '^\{"seq":(\d+),')
        if ($ms.Success) { $seq = [int]$ms.Groups[1].Value + 1 } else { $seq = $lines.Count + 1 }
    }

    $files = @()
    # [R3-03/R3-09] Ademas de AMB_SEAL_FILES (registros fijos de la sesion), la lista
    # acumulada de diarios de evidencia e informes de hash se lee de un ARCHIVO
    # (AMB_SEAL_LIST, una ruta por linea): una variable de entorno de cmd no puede
    # pasar de 8191 caracteres y la lista se truncaba en silencio. La propia lista
    # tambien se sella.
    $cands = @()
    # [v3.1 - AUD N6] Un archivo ilegible (bloqueado, sin permiso) abortaba el sello
    # ENTERO. Ahora se sella el resto y el ilegible queda NOMBRADO en el motivo del
    # sello ("reason"): el formato JSON no cambia (lo verifica tambien Linux).
    $unread = @()
    if ($env:AMB_SEAL_FILES) { $cands += ($env:AMB_SEAL_FILES -split '\|') }
    if ($env:AMB_SEAL_LIST -and (Test-Path -LiteralPath $env:AMB_SEAL_LIST -PathType Leaf)) {
        $cands += $env:AMB_SEAL_LIST
        try { $cands += @([System.IO.File]::ReadAllLines($env:AMB_SEAL_LIST, $Utf8NoBom) | ForEach-Object { $_.Trim() }) }
        catch {
            $unread += ($env:AMB_SEAL_LIST + ' (lista de archivos: su contenido no se pudo leer)')
            [Console]::Error.WriteLine('AVISO: no se pudo leer la lista ' + $env:AMB_SEAL_LIST + ': ' + $_.Exception.Message)
        }
    }
    if ($cands.Count -gt 0) {
        $seen = @{}
        foreach ($p in $cands) {
            if ($p -eq '' -or $seen.ContainsKey($p.ToLowerInvariant())) { continue }
            $seen[$p.ToLowerInvariant()] = $true
            if (Test-Path -LiteralPath $p -PathType Leaf) {
                try {
                    $len = (Get-Item -LiteralPath $p).Length
                    $sha = Get-FilePrefixSha256 $p $len
                    if ($null -eq $sha) { throw 'lectura incompleta' }
                    $files += ('{"path":' + (ConvertTo-JsonString $p) + ',"bytes":' + $len + ',"sha256":"' + $sha + '"}')
                } catch {
                    $unread += $p
                    [Console]::Error.WriteLine('AVISO: no se pudo leer ' + $p + ': ' + $_.Exception.Message)
                }
            }
        }
    }
    if ($unread.Count -gt 0) { $Reason = $Reason + ' [NO SELLADO(S) por no poder leerse: ' + ($unread -join ' | ') + ']' }

    $utc = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture)  # [R-08]
    $body = '{"seq":' + $seq +
        ',"utc":"' + $utc + '"' +
        ',"host":' + (ConvertTo-JsonString $env:COMPUTERNAME) +
        ',"account":' + (ConvertTo-JsonString $env:USERNAME) +
        ',"case":' + (ConvertTo-JsonString $env:FORENSIC_CASE) +
        ',"evidence":' + (ConvertTo-JsonString $env:FORENSIC_EVID) +
        ',"examiner":' + (ConvertTo-JsonString $env:FORENSIC_EXAMINER) +
        ',"reason":' + (ConvertTo-JsonString $Reason) +
        ',"files":[' + ($files -join ',') + ']' +
        ',"prev":"' + $prev + '"}'
    $chain = Get-StringSha256 $body
    $line = $body.Substring(0, $body.Length - 1) + ',"chain":"' + $chain + '"}'
    [System.IO.File]::AppendAllText($SealFile, $line + "`r`n", $Utf8NoBom)
    } finally {
        $lockFs.Close()
        try { [System.IO.File]::Delete($LockFile) } catch { [Console]::Error.WriteLine('AVISO: no se pudo borrar ' + $LockFile + ': ' + $_.Exception.Message) }
        $mutex.ReleaseMutex(); $mutex.Close()
    }
    # Salida para el .bat: "<seq> <chain>"
    Write-Output ("{0} {1}" -f $seq, $chain)
    exit 0
}

# ---------------------------------------------------------------------------
# Verify
# [v3.1.4] Los sellos guardan rutas completas. Si se verificaba una copia y el original seguia en
# su sitio, esas rutas llevaban al original: la copia salia CORRECTA aunque estuviera alterada.
# Get-SealMove deduce, para cada sello, en que carpeta de registros se hizo (la de
# Forensic_Commands.log, la lista acumulada o el diario global; sin ninguno, la que conserva
# dentro el primer archivo) y le quita la parte final comun con LogDir: lo que queda es el cambio de ruta. $null = el sello es de LogDir.
function Get-SealMove([string[]]$Paths) {
    if ($Paths.Count -eq 0) { return $null }
    $a = ''
    foreach ($p in $Paths) { $q = $p.Replace('/', '\'); if ($q -match '(^|\\)(Forensic_Commands\.log|Forensic_Seal_Files\.lst|Sellos_lista\.txt)$') { $a = $q; break } }
    if ($a -eq '') {
        $a = $Paths[0].Replace('/', '\')
        if ($a.StartsWith($LogFull + '\', [StringComparison]::OrdinalIgnoreCase)) { return $null }
        if ($a -notmatch '(^|\\)Forensic_Journal_Global\.log$') {
            $x = $a; $y = ''
            while (($i = $x.LastIndexOf('\')) -ge 0) {
                $y = $x.Substring($i) + $y; $x = $x.Substring(0, $i)
                if (Test-Path -LiteralPath ($LogFull + $y) -PathType Leaf) { $a = $x + '\.'; break }
            }
        }
    }
    $i = $a.LastIndexOf('\'); if ($i -lt 0) { return $null }
    $a = $a.Substring(0, $i); $b = $LogFull
    while ($a -ne '' -and $b -ne '') {
        $i = $a.LastIndexOf('\'); $j = $b.LastIndexOf('\'); $x = $a.Substring($i + 1)
        if ($x -eq '' -or -not [string]::Equals($x, $b.Substring($j + 1), [StringComparison]::OrdinalIgnoreCase)) { break }
        if ($i -lt 0) { $a = '' } else { $a = $a.Substring(0, $i) }
        if ($j -lt 0) { $b = '' } else { $b = $b.Substring(0, $j) }
    }
    if ([string]::Equals($a, $b, [StringComparison]::OrdinalIgnoreCase)) { return $null }
    return @{ De = $a; A = $b }
}
# Ruta dentro de la carpeta que se verifica; $null si el archivo estaba fuera de ella.
function Get-MovedPath($Move, [string]$Path) {
    if ($null -eq $Move) { return $Path }
    $q = $Path.Replace('/', '\')
    if ($Move.De -eq '') { return ($Move.A + '\' + $q.TrimStart('\')) }
    if ($q.StartsWith($Move.De + '\', [StringComparison]::OrdinalIgnoreCase)) { return ($Move.A + $q.Substring($Move.De.Length)) }
    return $null
}
$LogFull = $LogDir
try { $LogFull = [System.IO.Path]::GetFullPath($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($LogDir)) } catch { }
$LogFull = $LogFull.Replace('/', '\').TrimEnd('\')
$remapUsado = $false; $movidos = @(); $fuera = @(); $move = $null
$oldP = $null; $newP = $null
if ($Remap) {
    $i = $Remap.IndexOf('=')
    # Seguir sin el cambio de ruta daria un resultado de otra comprobacion distinta de la pedida.
    if ($i -le 0) { Write-Output "ERROR: el cambio de ruta ($Remap) no tiene la forma PREFIJO_ANTIGUO=PREFIJO_NUEVO. No se ha comprobado nada."; exit 2 }
    $oldP = $Remap.Substring(0, $i); $newP = $Remap.Substring($i + 1)
}
$lines = @(Read-SealLines)  # @(): con un solo sello la funcion devolveria un escalar
if ($lines.Count -eq 0) {
    Write-Output "SIN SELLOS: no existe $SealFile o esta vacio."
    exit 2
}
$errors = 0
$prev = $Genesis
$n = 0
foreach ($line in $lines) {
    $n++
    $m = [regex]::Match($line, $ChainRx)
    if (-not $m.Success) { Write-Output "[FALLO] Linea ${n}: formato de sello no reconocido."; $errors++; continue }
    $chain = $m.Groups[1].Value
    $body = $line.Substring(0, $m.Index) + '}'
    $seqM = [regex]::Match($body, '^\{"seq":(\d+),')
    $seqTxt = '?'
    if ($seqM.Success) { $seqTxt = $seqM.Groups[1].Value }
    if ((Get-StringSha256 $body) -ne $chain) {
        Write-Output "[FALLO] Sello ${seqTxt}: su contenido NO corresponde a su hash (sello modificado)."
        $errors++
    }
    $pm = [regex]::Match($body, ',"prev":"([0-9a-f]{64})"\}$')
    if (-not $pm.Success -or $pm.Groups[1].Value -ne $prev) {
        Write-Output "[FALLO] Sello ${seqTxt}: no se encadena con el sello anterior (sello eliminado, insertado o reordenado)."
        $errors++
    }
    $prev = $chain
    $fm = [regex]::Matches($body, '\{"path":("(?:[^"\\]|\\.)*"),"bytes":(\d+),"sha256":"([0-9a-f]{64})"\}')
    $rutas = @(); $conRemap = @()
    foreach ($f in $fm) {
        $path = ConvertFrom-JsonString ($f.Groups[1].Value.Substring(1, $f.Groups[1].Value.Length - 2))
        $si = [bool]($oldP -and $path.StartsWith($oldP, [StringComparison]::OrdinalIgnoreCase))
        if ($si) { $path = $newP + $path.Substring($oldP.Length); $remapUsado = $true }
        $rutas += $path; $conRemap += $si
    }
    $move = Get-SealMove $rutas
    if ($null -ne $move) { $t = "[NOTA] Se sello en $($move.De)\ y se han comprobado los archivos de $($move.A)\."; if ($movidos -notcontains $t) { $movidos += $t } }
    for ($k = 0; $k -lt $rutas.Count; $k++) {
        $f = $fm[$k]; $orig = $rutas[$k]
        $path = Get-MovedPath $move $orig
        if ($null -eq $path -or ($null -eq $move -and -not $conRemap[$k] -and $conRemap -contains $true)) { $path = $orig; if ($fuera -notcontains $orig -and (Test-Path -LiteralPath $orig -PathType Leaf)) { $fuera += $orig } }
        $len = [long]$f.Groups[2].Value
        $exp = $f.Groups[3].Value
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
            if ($path -ne $orig) { Write-Output "[AVISO] Sello ${seqTxt}: no se encuentra $path (se sello en $orig)." }
            else { Write-Output "[AVISO] Sello ${seqTxt}: no se encuentra $path (use -Remap si se movio)." }
            $errors++
            continue
        }
        $got = Get-FilePrefixSha256 $path $len
        if ($null -eq $got) {
            Write-Output "[FALLO] Sello ${seqTxt}: $path es MAS CORTO que cuando se sello (truncado)."
            $errors++
        }
        elseif ($got -ne $exp) {
            Write-Output "[FALLO] Sello ${seqTxt}: los primeros $len bytes de $path han CAMBIADO desde el sello."
            $errors++
        }
    }
}
Write-Output ("Sellos verificados: {0}. Hash del ultimo sello: {1}" -f $lines.Count, $prev)
$movidos | ForEach-Object { Write-Output $_ }
$fuera | ForEach-Object { Write-Output "[NOTA] $_ no esta en la carpeta del caso: se ha comprobado en esa ruta." }
if ($Remap -and -not $remapUsado) { Write-Output "[NOTA] El cambio de ruta indicado ($Remap) no coincide con ninguna ruta sellada: no se ha usado." }
# [v3.1.2] Lo escrito despues del ultimo sello no lo cubre ninguno. No es una incidencia, pero
# hay que saberlo: es lo que queda cuando la sesion se corta sin su sello de cierre.
$um = [regex]::Match($body, ',"reason":("(?:[^"\\]|\\.)*")')
$motivo = ''
if ($um.Success) { $motivo = ConvertFrom-JsonString ($um.Groups[1].Value.Substring(1, $um.Groups[1].Value.Length - 2)) }
if ($motivo -notmatch '^Cierre ') { Write-Output "[NOTA] El ultimo sello no es de cierre (motivo: $motivo): la sesion sigue abierta o se corto." }
foreach ($f in [regex]::Matches($body, '\{"path":("(?:[^"\\]|\\.)*"),"bytes":(\d+),"sha256":"([0-9a-f]{64})"\}')) {
    $path = ConvertFrom-JsonString ($f.Groups[1].Value.Substring(1, $f.Groups[1].Value.Length - 2))
    if ($oldP -and $path.StartsWith($oldP, [StringComparison]::OrdinalIgnoreCase)) { $path = $newP + $path.Substring($oldP.Length) }
    $q = Get-MovedPath $move $path; if ($null -ne $q) { $path = $q }
    if ($path -notmatch '\.log$' -or -not (Test-Path -LiteralPath $path -PathType Leaf)) { continue }
    $fs = New-Object System.IO.FileStream($path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
    try {
        if ($fs.Length -le [long]$f.Groups[2].Value) { continue }
        [void]$fs.Seek([long]$f.Groups[2].Value, [System.IO.SeekOrigin]::Begin)
        $resto = (New-Object System.IO.StreamReader($fs, $Utf8NoBom)).ReadToEnd()
    } finally { $fs.Close() }
    # El asiento que anuncia el propio sello siempre queda detras de el.
    $q = @($resto -split "`n" | Where-Object { $_.Trim() -ne '' -and $_ -notmatch 'Sello encadenado n\.' }).Count
    if ($q -gt 0) { Write-Output "[NOTA] ${path}: $q linea(s) posteriores al ultimo sello, sin sellar." }
}
Write-Output "Compare ese hash con el anotado en el formulario de cadena de custodia: si no coincide,"
Write-Output "se han eliminado sellos finales o se ha regenerado la cadena completa."
if ($errors -eq 0) { Write-Output "RESULTADO: CORRECTO - lo sellado no ha cambiado y no falta ningun sello intermedio HASTA EL ULTIMO SELLO PRESENTE."; exit 0 }
Write-Output "RESULTADO: $errors INCIDENCIA(S) - vease el detalle arriba."
exit 1
