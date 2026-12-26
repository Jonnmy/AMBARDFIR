# vm_meta.ps1 - AMBARDFIR v3.1
# Lee los archivos de texto de una maquina de VMware (y el .vbox de VirtualBox) y devuelve lo que necesita AMBARDFIR.bat en
# lineas "CLAVE|valor|..." por la salida estandar. La ultima linea es siempre FIN: si falta, el
# .bat descarta todo lo anterior.
#
# Por que no basta con findstr y for /f:
#   - VMware escribe .vmx, .vmsd, inventory.vmls y los descriptores .vmdk con la codificacion que
#     declaran dentro (windows-1252 en un Windows en espanol). Leidos en la pagina 65001, los
#     nombres con tilde o ene no casan con ningun archivo.
#   - En un disco de un solo archivo el descriptor va dentro del propio disco. Buscar CID= en todo
#     el archivo tarda lo que se tarda en leer el disco y puede dar con texto del invitado.
#
# Solo lee, y abre los archivos compartiendo lectura, escritura y borrado. Nunca abre rutas
# \\.\ (una VM puede usar un disco fisico): las senala como FISICO.
#
# Las rutas llegan por variables de ENTORNO, no por la linea de comando:
#   AMB_VMX     .vmx de la maquina             AMB_DIR     carpeta (la de la VM si no se da)
#   AMB_CUTOFF  instante UTC de referencia     AMB_LISTA   archivo con la salida de "vmrun list"
#   AMB_INV     inventory.vmls                 AMB_ESPERA  segundos sin avance antes de rendirse
#   AMB_DISCO   descriptor que se sondea       AMB_TODOS   1 = sondear todos los .vmdk de la carpeta
#
#   AMB_VBOX    .vbox de VirtualBox
#
# Acciones: vm | inventario | esperar | ram | sonda | piezas | vbox
# Compatible con PowerShell 2.0. Texto en ASCII a proposito: sin BOM, la 5.1 lo leeria como ANSI.
param([string]$Accion = 'vm')

$ErrorActionPreference = 'Stop'
$ansi = [Text.Encoding]::GetEncoding(1252)

function Campo([string]$v) {
    if (-not $v) { return '-' }
    return (($v -replace '[\r\n]+', ' ') -replace '\|', '/') -replace '"', "'"
}
function Linea { [Console]::Out.WriteLine(($args | ForEach-Object { Campo ([string]$_) }) -join '|') }

function Leer([string]$ruta, [long]$desde, [int]$max) {
    $fs = New-Object IO.FileStream($ruta, [IO.FileMode]::Open, [IO.FileAccess]::Read, ([IO.FileShare]'ReadWrite, Delete'))
    try {
        $n = [Math]::Min([long]$max, $fs.Length - $desde)
        if ($n -le 0) { return , (New-Object byte[] 0) }
        if ($desde -gt 0) { [void]$fs.Seek($desde, [IO.SeekOrigin]::Begin) }
        $b = New-Object byte[] ([int]$n)
        $t = 0
        while ($t -lt $n) {
            $r = $fs.Read($b, $t, [int]($n - $t))
            if ($r -le 0) { break }
            $t += $r
        }
        return , $b
    } finally { $fs.Close() }
}

function Texto([byte[]]$b) {
    if ($b.Length -ge 3 -and $b[0] -eq 0xEF -and $b[1] -eq 0xBB -and $b[2] -eq 0xBF) {
        return [Text.Encoding]::UTF8.GetString($b, 3, $b.Length - 3)
    }
    $m = [regex]::Match($ansi.GetString($b), '(?im)^\s*\.?encoding\s*=\s*"([^"]+)"')
    if ($m.Success) {
        $n = $m.Groups[1].Value
        if ($n -match '^utf-?8$') { return [Text.Encoding]::UTF8.GetString($b) }
        try { return [Text.Encoding]::GetEncoding($n).GetString($b) } catch { }
    }
    # Sin codificacion declarada: UTF-8 si es valido y, si no, la pagina ANSI del equipo.
    try { return (New-Object Text.UTF8Encoding($false, $true)).GetString($b) }
    catch { return [Text.Encoding]::Default.GetString($b) }
}

# Diccionario clave = "valor" de VMware. Los caracteres especiales van como |XX en hexadecimal.
function Dic([string]$ruta) {
    $h = @{}
    if (-not $ruta -or -not (Existe $ruta)) { return $h }
    foreach ($l in ((Texto (Leer $ruta 0 16777216)) -split "`r?`n")) {
        $m = [regex]::Match($l, '^\s*([^=#]+?)\s*=\s*"?(.*?)"?\s*$')
        if (-not $m.Success) { continue }
        $h[$m.Groups[1].Value] = [regex]::Replace($m.Groups[2].Value, '\|([0-9A-Fa-f]{2})', { param($x) [string][char][Convert]::ToInt32($x.Groups[1].Value, 16) })
    }
    return $h
}

function Existe([string]$ruta) {
    if (-not $ruta -or $ruta.StartsWith('\\.\')) { return $false }
    return [IO.File]::Exists($ruta)
}
function Hoja([string]$v) { return ($v -split '[\\/]')[-1] }
function Ruta([string]$v, [string]$dir) {
    if ($v.StartsWith('\\.\')) { return $v }
    $w = $v -replace '/', '\'
    try {
        if (-not [IO.Path]::IsPathRooted($w)) { $w = [IO.Path]::Combine($dir, $w) }
        return [IO.Path]::GetFullPath($w)
    } catch { return $v }
}
function Carpeta([string]$ruta) { try { return [IO.Path]::GetDirectoryName($ruta) } catch { return '' } }
function Sitio([string]$ruta) {
    if ($ruta.StartsWith('\\.\')) { return 'FISICO' }
    if ((Carpeta $ruta) -ieq $dir) { return 'INTERNO' }
    return 'EXTERNO'
}
function Hay([string]$ruta) { if (Existe $ruta) { return 'EXISTE' } else { return 'FALTA' } }

# Descriptor de un .vmdk como texto, o $null si el archivo es una pieza de datos sin descriptor.
function Descriptor([string]$ruta) {
    $c = Leer $ruta 0 1024
    if ($c.Length -lt 4) { return $null }
    $marca = $ansi.GetString($c, 0, 4)
    if ($marca -ceq 'COWD') { return $null }
    if ($marca -ceq 'KDMV') {
        if ($c.Length -lt 44) { return $null }
        $sector = [BitConverter]::ToInt64($c, 28)
        $largo = [BitConverter]::ToInt64($c, 36)
        if ($sector -le 0 -or $largo -le 0) { return $null }
        $b = Leer $ruta ($sector * 512) ([int]([Math]::Min($largo, 2048) * 512))
    } else {
        if ((New-Object IO.FileInfo($ruta)).Length -gt 1048576) { return $null }
        $b = Leer $ruta 0 1048576
    }
    $n = [Array]::IndexOf($b, [byte]0)
    if ($n -eq 0) { return $null }
    if ($n -gt 0) { $x = New-Object byte[] $n; [Array]::Copy($b, $x, $n); $b = $x }
    $t = Texto $b
    if ($t -notmatch '(?im)^\s*(CID|createType)\s*=') { return $null }
    return $t
}

$cache = @{}
function Disco([string]$ruta) {
    $k = $ruta.ToLowerInvariant()
    if ($cache.ContainsKey($k)) { return $cache[$k] }
    $t = Descriptor $ruta
    $d = $null
    if ($t) {
        $d = @{ Ruta = $ruta; Nombre = (Hoja $ruta); CID = ''; PCID = ''; Hint = ''; Datos = @() }
        $m = [regex]::Match($t, '(?im)^\s*CID\s*=\s*([0-9a-f]+)'); if ($m.Success) { $d.CID = $m.Groups[1].Value }
        $m = [regex]::Match($t, '(?im)^\s*parentCID\s*=\s*([0-9a-f]+)'); if ($m.Success) { $d.PCID = $m.Groups[1].Value }
        $m = [regex]::Match($t, '(?im)^\s*parentFileNameHint\s*=\s*"([^"]*)"'); if ($m.Success) { $d.Hint = $m.Groups[1].Value }
        foreach ($m in [regex]::Matches($t, '(?im)^\s*(?:RW|RDONLY|NOACCESS)\s+\d+\s+\w+\s+"([^"]+)"')) {
            $p = Ruta $m.Groups[1].Value (Carpeta $ruta)
            if ($p -ine $ruta) { $d.Datos += $p }
        }
        $d.Base = (-not $d.PCID -or $d.PCID -ieq 'ffffffff')
    }
    $cache[$k] = $d
    return $d
}

# Disco padre de un diferencial: primero donde dice la pista y despues en la carpeta del hijo.
# Si hay dos candidatos manda el que tiene el CID que espera el hijo.
function Padre($d) {
    if ($d.Base) { return $null }
    $cand = @()
    if ($d.Hint) {
        $cand += (Ruta $d.Hint (Carpeta $d.Ruta))
        $cand += (Ruta (Hoja $d.Hint) (Carpeta $d.Ruta))
    }
    $primero = $null
    foreach ($c in $cand) {
        if (-not (Existe $c)) { continue }
        $p = $null
        try { $p = Disco $c } catch { }
        if (-not $p) { continue }
        if ($p.CID -ieq $d.PCID) { return $p }
        if (-not $primero) { $primero = $p }
    }
    if ($primero) { return $primero }
    $r = ''
    if ($cand.Count) { $r = $cand[0] }
    return @{ Ruta = $r; Nombre = (Hoja $r); Falta = $true }
}

# "vmrun list" escribe las rutas en una pagina de codigos que depende de la version. Se prueba con
# las posibles; sin la linea del total no hay lista valida.
function Lista-Encendidas {
    if (-not $env:AMB_LISTA -or -not (Existe $env:AMB_LISTA)) { return $null }
    $b = Leer $env:AMB_LISTA 0 4194304
    if ($ansi.GetString($b) -notmatch '(?im)^\s*Total running VMs:\s*\d+') { return $null }
    $todas = @{}
    $pags = @(65001, 1252, [Text.Encoding]::Default.CodePage, [Globalization.CultureInfo]::CurrentCulture.TextInfo.OEMCodePage, 850, 437)
    foreach ($cp in ($pags | Select-Object -Unique)) {
        try { $t = [Text.Encoding]::GetEncoding($cp).GetString($b) } catch { continue }
        foreach ($l in ($t -split "`r?`n")) { $x = $l.Trim(); if ($x) { $todas[$x.ToLowerInvariant()] = $true } }
    }
    return $todas
}

function Dir-Memoria($vmx, [string]$carpeta) {
    if ($vmx['workingDir']) {
        $w = Ruta $vmx['workingDir'] $carpeta
        if ([IO.Directory]::Exists($w)) { return $w }
    }
    return $carpeta
}
# Archivo de estado suspendido que nombra el .vmx. El nombre puede quedarse escrito despues de
# reanudar, asi que solo cuenta si el archivo existe.
function Vmss($vmx, [string]$carpeta) {
    $n = $vmx['checkpoint.vmState']
    if (-not $n) { return @{ Nombre = ''; Ruta = ''; Existe = $false } }
    foreach ($c in @((Ruta $n (Dir-Memoria $vmx $carpeta)), (Ruta $n $carpeta))) {
        if (Existe $c) { return @{ Nombre = (Hoja $c); Ruta = $c; Existe = $true } }
    }
    return @{ Nombre = (Hoja $n); Ruta = (Ruta $n $carpeta); Existe = $false }
}
function Discos-Vmx($vmx, [string]$carpeta) {
    $r = @()
    foreach ($k in ($vmx.Keys | Sort-Object)) {
        $m = [regex]::Match($k, '(?i)^((?:scsi|sata|ide|nvme)\d+:\d+)\.fileName$')
        if (-not $m.Success) { continue }
        if ($vmx[$k] -notmatch '(?i)\.vmdk$') { continue }
        $d = $m.Groups[1].Value
        if ($vmx["$d.present"] -ieq 'FALSE') { continue }
        $r += @{ Puerto = $d; Ruta = (Ruta $vmx[$k] $carpeta); Modo = $vmx["$d.mode"] }
    }
    return $r
}
function Candado([string]$carpeta, $discos) {
    try { if ([IO.Directory]::GetFileSystemEntries($carpeta, '*.vmdk.lck').Length) { return $true } } catch { }
    foreach ($d in $discos) {
        if ($d.Ruta.StartsWith('\\.\')) { continue }
        if ([IO.Directory]::Exists($d.Ruta + '.lck') -or [IO.File]::Exists($d.Ruta + '.lck')) { return $true }
    }
    return $false
}
# ENCENDIDA, SUSPENDIDA y APAGADA solo se dicen cuando las senales lo sostienen:
#   CANDADO  vmrun no la ve encendida y no hay estado suspendido, pero alguien retiene el disco
#            (otra cuenta, otro programa o un candado huerfano).
#   EN USO   no hay lista de vmrun y el disco tiene candado: encendida o suspendida, no se sabe.
#            Una VM en marcha mantiene abierto su .vmem para escribir; suspendida, no.
function Estado([string]$ruta, $lista, [bool]$lck, $vmss) {
    if ($lista -and $lista.ContainsKey($ruta.ToLowerInvariant())) { return 'ENCENDIDA' }
    if ($vmss.Existe) {
        if ($lista) { return 'SUSPENDIDA' }
        $propio = [IO.Path]::ChangeExtension($vmss.Ruta, '.vmem')
        if ((Sin-Escritor $vmss.Ruta) -and (-not (Existe $propio) -or (Sin-Escritor $propio))) { return 'SUSPENDIDA' }
        return 'EN USO'
    }
    if ($lck) { if ($lista) { return 'CANDADO' } else { return 'EN USO' } }
    return 'APAGADA'
}

function Tamano([string]$ruta) { try { return (New-Object IO.FileInfo($ruta)).Length } catch { return 0 } }
function Sin-Escritor([string]$ruta) {
    try { $s = [IO.File]::Open($ruta, 'Open', 'Read', 'Read'); $s.Close(); return $true } catch { return $false }
}
function Ram-Esperada($vmx) {
    $n = [long]0
    if ([long]::TryParse(([string]$vmx['memsize']).Trim(), [ref]$n)) { return $n * 1048576 }
    return [long]0
}
# Nombres base de los .vmsn: sus .vmem son la RAM de un snapshot, no la del estado suspendido.
function Bases-Snapshot($vmsd) {
    $h = @{}
    foreach ($k in $vmsd.Keys) {
        if ($k -match '(?i)^snapshot\d+\.filename$' -and $vmsd[$k]) {
            $h[[IO.Path]::GetFileNameWithoutExtension((Hoja $vmsd[$k])).ToLowerInvariant()] = $true
        }
    }
    return $h
}
function Archivos([string]$carpeta, [string[]]$ext) {
    $r = @()
    foreach ($f in (New-Object IO.DirectoryInfo($carpeta)).GetFiles()) {
        if ($ext -contains $f.Extension.ToLowerInvariant()) { $r += $f }
    }
    return $r
}

if ($Accion -eq 'inventario') {
    $lista = Lista-Encendidas
    if ($lista -eq $null) { Linea 'LISTA' 'SIN_VMRUN' } else { Linea 'LISTA' 'OK' }
    $vistas = @{}
    $inv = Dic $env:AMB_INV
    foreach ($k in ($inv.Keys | Sort-Object { [regex]::Replace($_, '\d+', { param($m) $m.Value.PadLeft(8, '0') }) })) {
        $v = $inv[$k]
        if ($v -notmatch '(?i)\.vmx$') { continue }
        $p = Ruta $v (Carpeta $env:AMB_INV)
        if ($vistas.ContainsKey($p.ToLowerInvariant())) { continue }
        $vistas[$p.ToLowerInvariant()] = $true
        $est = 'NO ENCONTRADA'
        if (Existe $p) {
            try {
                $x = Dic $p
                $c = Carpeta $p
                $est = Estado $p $lista (Candado $c @(Discos-Vmx $x $c)) (Vmss $x $c)
            } catch { $est = 'ILEGIBLE' }
        }
        Linea 'VM' $est $p
    }
    Linea 'FIN'
    exit 0
}

if ($Accion -eq 'sonda') {
    # Hay alguien con los datos abiertos para ESCRIBIR? Se abre cada archivo de datos negando la
    # escritura a los demas: si otro ya lo tiene abierto para escribir, la apertura falla.
    $dir = Carpeta $env:AMB_DISCO
    $que = @()
    if ($env:AMB_TODOS) { foreach ($f in @(Archivos $dir @('.vmdk'))) { $que += $f.FullName } }
    else {
        $d = $null
        try { $d = Disco $env:AMB_DISCO } catch { }
        if ($d) { foreach ($p in $d.Datos) { if (-not $p.StartsWith('\\.\')) { $que += $p } } }
        # Sin piezas aparte, el dato esta en el propio archivo.
        if (-not $que.Count) { $que = @($env:AMB_DISCO) }
    }
    $mal = 0
    foreach ($p in $que) { if (-not (Sin-Escritor $p)) { $mal++ } }
    Linea 'SONDA' $que.Count $mal
    Linea 'FIN'
    exit 0
}

# imagen: lo que hay que saber de un disco antes de convertirlo con qemu-img. En un .vhd, el pie
# (tipo y tamano real); en todos, el tamano virtual, los discos padre y los extents.
if ($Accion -eq 'imagen') {
    $o = @('-f', $env:AMB_FMT, $env:AMB_DISCO)
    if ($env:AMB_FMT -eq 'vpc') {
        $z = (New-Object IO.FileInfo($env:AMB_DISCO)).Length
        $b = Leer $env:AMB_DISCO ([Math]::Max(0, $z - 512)) 512
        if ($b.Length -ne 512 -or $ansi.GetString($b, 0, 8) -cne 'conectix') { $b = Leer $env:AMB_DISCO 0 512 }
        if ($b.Length -eq 512 -and $ansi.GetString($b, 0, 8) -ceq 'conectix') {
            $t = $b[48..55]; [Array]::Reverse($t)
            Linea 'VHD' ([int]$b[63]) ([BitConverter]::ToInt64([byte[]]$t, 0)) ($ansi.GetString($b, 28, 4).Trim([char]0, ' '))
        }
        $o = @('--image-opts', ('driver=vpc,force_size_calc=current_size,file.driver=file,file.filename=' + $env:AMB_DISCO.Replace(',', ',,')))
    }
    try { [Console]::OutputEncoding = New-Object Text.UTF8Encoding($false) } catch { }
    $ErrorActionPreference = 'Continue'
    $j = & $env:AMB_QEMU info -U --backing-chain --output=json @o 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $j) { exit 1 }
    $c = @((($j -join "`n") | ConvertFrom-Json) | ForEach-Object { $_ })
    $dir = Carpeta $env:AMB_DISCO
    Linea 'TAM' $c[0].'virtual-size'
    $n = 0
    foreach ($e in $c) {
        $r = Ruta ([string]$e.filename) $dir
        if ($env:AMB_FMT -eq 'vpc') { $r = $env:AMB_DISCO }
        if ($n -gt 0) { Linea 'PADRE' $r }
        $n++
        if ($e.format -ne 'vmdk') { continue }
        $d = $null
        try { $d = Disco $r } catch { }
        if ($d) { foreach ($x in $d.Datos) { Linea 'EXTENT' $x } }
    }
    Linea 'FIN'
    exit 0
}

if ($Accion -eq 'piezas') {
    # Archivos de datos que nombra el descriptor AMB_DISCO, ademas de el mismo.
    $dir = Carpeta $env:AMB_DISCO
    $d = Disco $env:AMB_DISCO
    if ($d) {
        foreach ($p in $d.Datos) {
            if ($p.StartsWith('\\.\')) { Linea 'PIEZA' 'FISICO' $p } else { Linea 'PIEZA' (Hay $p) $p }
        }
    }
    Linea 'FIN'
    exit 0
}

if ($Accion -eq 'vbox') {
    # Discos duros conectados en el estado actual Y en cada snapshot: showvminfo solo da los
    # actuales, y un disco desconectado despues de un snapshot sigue siendo parte de la VM.
    $x = New-Object Xml.XmlDocument
    $x.XmlResolver = $null
    $x.Load($env:AMB_VBOX)
    $ya = @{}
    foreach ($n in $x.SelectNodes("//*[local-name()='AttachedDevice'][@type='HardDisk']/*[local-name()='Image']/@uuid")) {
        $u = $n.Value.Trim('{}').ToLowerInvariant()
        if (-not $ya.ContainsKey($u)) { $ya[$u] = $true; Linea 'MEDIO' $u }
    }
    Linea 'FIN'
    exit 0
}

$dir = $env:AMB_DIR
if (-not $dir) { $dir = Carpeta $env:AMB_VMX }
$dir = $dir.TrimEnd('\')
if ($dir.Length -eq 2) { $dir += '\' }
$vmx = Dic $env:AMB_VMX

if ($Accion -eq 'ram') {
    # Contraste de lo COPIADO con la RAM que declara el .vmx.
    $esp = Ram-Esperada $vmx
    $vmem = @(Archivos $dir @('.vmem') | Sort-Object Length -Descending)
    $otros = @(Archivos $dir @('.vmss', '.vmsn') | Sort-Object Length -Descending)
    if ($vmem.Count) {
        $v = 'COMPLETA'
        if (-not $esp) { $v = 'SIN_MEMSIZE' } elseif ($vmem[0].Length -lt $esp) { $v = 'MENOR' }
        Linea 'RAM' $v $vmem[0].Name $vmem[0].Length $esp
    } elseif ($esp -and $otros.Count -and $otros[0].Length -ge $esp) {
        Linea 'RAM' 'EN_ESTADO' $otros[0].Name $otros[0].Length $esp
    } else {
        Linea 'RAM' 'SIN_RAM' '-' 0 $esp
    }
    Linea 'FIN'
    exit 0
}

if ($Accion -eq 'esperar') {
    # "vmrun suspend" puede volver antes de que VMware termine de escribir la RAM. Se espera a que
    # el estado y la memoria existan, nadie los tenga abiertos para escribir y tengan su tamano.
    $tope = 120
    if ($env:AMB_ESPERA) { $tope = [int]$env:AMB_ESPERA }
    $t0 = [DateTime]::UtcNow
    $avance = $t0
    $antes = -1
    $res = 'SIN_ESTADO'
    while ($true) {
        $vmx = Dic $env:AMB_VMX
        $esp = Ram-Esperada $vmx
        $s = Vmss $vmx $dir
        $suma = [long]0
        $res = 'SIN_ESTADO'
        if ($s.Existe) {
            $base = [IO.Path]::GetFileNameWithoutExtension($s.Nombre)
            $snaps = Bases-Snapshot (Dic ([IO.Path]::ChangeExtension($env:AMB_VMX, '.vmsd')))
            $mem = @(Archivos (Carpeta $s.Ruta) @('.vmem') | Where-Object { -not $snaps.ContainsKey([IO.Path]::GetFileNameWithoutExtension($_.Name).ToLowerInvariant()) })
            $propia = @($mem | Where-Object { [IO.Path]::GetFileNameWithoutExtension($_.Name) -ieq $base })
            if ($propia.Count) { $mem = $propia }
            $tv = Tamano $s.Ruta
            $suma = $tv
            foreach ($f in $mem) { $suma += $f.Length }
            $res = 'ESCRIBIENDO'
            if (Sin-Escritor $s.Ruta) {
                if ($esp -and $tv -ge $esp) { $res = 'LISTO' }
                elseif (-not $mem.Count) { $res = 'SIN_VMEM' }
                else {
                    $ok = $true
                    foreach ($f in $mem) { if (-not (Sin-Escritor $f.FullName)) { $ok = $false } }
                    if ($esp -and $ok) { $ok = @($mem | Where-Object { $_.Length -ge $esp }).Count -gt 0 }
                    if ($ok) { $res = 'LISTO' }
                }
            }
        }
        if ($res -eq 'LISTO') { break }
        if ($suma -ne $antes) { $antes = $suma; $avance = [DateTime]::UtcNow }
        if (([DateTime]::UtcNow - $avance).TotalSeconds -ge $tope) { break }
        Start-Sleep -Milliseconds 1000
    }
    Linea 'ESPERA' $res ([int]([DateTime]::UtcNow - $t0).TotalSeconds)
    Linea 'FIN'
    exit 0
}

# --- vm ---------------------------------------------------------------------
$lista = Lista-Encendidas
$enVmx = @(Discos-Vmx $vmx $dir)
$s = Vmss $vmx $dir
$lck = Candado $dir $enVmx
if ($lista -eq $null) { Linea 'LISTA' 'SIN_VMRUN' } else { Linea 'LISTA' 'OK' }
Linea 'ESTADO' (Estado $env:AMB_VMX $lista $lck $s)
Linea 'CANDADO' ([int]$lck)
$hay = '-'
if ($s.Nombre) { if ($s.Existe) { $hay = 'EXISTE' } else { $hay = 'FALTA' } }
Linea 'VMSTATE' $s.Nombre $hay
Linea 'MEMSIZE' ([string]$vmx['memsize'])

$vmsdRuta = [IO.Path]::ChangeExtension($env:AMB_VMX, '.vmsd')
$vmsd = Dic $vmsdRuta
$snapDe = @{}
$externos = New-Object Collections.ArrayList
$anotado = @{}
function Externo([string]$ruta) {
    if (-not $ruta) { return }
    if ((Sitio $ruta) -eq 'INTERNO') { return }
    if ($anotado.ContainsKey($ruta.ToLowerInvariant())) { return }
    $anotado[$ruta.ToLowerInvariant()] = $true
    [void]$externos.Add($ruta)
}
# Un disco y todo lo que necesita: sus piezas de datos y su cadena de padres.
function Anotar-Cadena([string]$ruta) {
    $visto = @{}
    $r = $ruta
    while ($r -and -not $visto.ContainsKey($r.ToLowerInvariant())) {
        $visto[$r.ToLowerInvariant()] = $true
        Externo $r
        if (-not (Existe $r)) { break }
        $d = $null
        try { $d = Disco $r } catch { }
        if (-not $d) { break }
        foreach ($p in $d.Datos) { Externo $p }
        $p = Padre $d
        if (-not $p) { break }
        $r = $p.Ruta
    }
}

$nums = @{}
foreach ($k in $vmsd.Keys) { $m = [regex]::Match($k, '(?i)^snapshot(\d+)\.'); if ($m.Success) { $nums[[int]$m.Groups[1].Value] = $true } }
foreach ($n in ($nums.Keys | Sort-Object)) {
    $info = @{ Nombre = $vmsd["snapshot$n.displayName"]; Vmsn = (Hoja ([string]$vmsd["snapshot$n.filename"])) }
    foreach ($k in $vmsd.Keys) {
        if ($k -notmatch "(?i)^snapshot$n\.disk(list)?\d+\.fileName$") { continue }
        $p = Ruta $vmsd[$k] $dir
        # Una maquina movida de carpeta conserva la ruta antigua: vale el disco que esta al lado.
        if (-not (Existe $p) -and (Existe (Ruta (Hoja $vmsd[$k]) $dir))) { $p = Ruta (Hoja $vmsd[$k]) $dir }
        $snapDe[$p.ToLowerInvariant()] = $info
        Linea 'SNAP' $n (Sitio $p) (Hay $p) $p $info.Nombre
        Anotar-Cadena $p
    }
}

$actual = @{}
foreach ($d in $enVmx) {
    $actual[$d.Ruta.ToLowerInvariant()] = $true
    Linea 'DISCOVMX' $d.Puerto (Sitio $d.Ruta) (Hay $d.Ruta) $d.Ruta $d.Modo
    Anotar-Cadena $d.Ruta
}

foreach ($f in @(Archivos $dir @('.vmdk'))) {
    $d = $null
    try { $d = Disco $f.FullName } catch { Linea 'ILEGIBLE' $f.Name; continue }
    if (-not $d) { continue }
    $pn = ''
    if (-not $d.Base) {
        $p = Padre $d
        $pn = $p.Ruta
        if ((Sitio $p.Ruta) -eq 'INTERNO') { $pn = $p.Nombre }
        if ($p.Falta) { Linea 'SINPADRE' $d.Nombre $p.Ruta }
        elseif ($p.CID -ine $d.PCID) { Linea 'CIDDISTINTO' $d.Nombre $p.Nombre }
    }
    $i = $snapDe[$d.Ruta.ToLowerInvariant()]
    $vm = ''; $nom = ''
    if ($i) { $vm = $i.Vmsn; $nom = $i.Nombre; if (-not $nom) { $nom = 'sin nombre' } }
    Linea 'DISCO' $d.Nombre ([int]$d.Base) $d.CID ([int]$actual.ContainsKey($d.Ruta.ToLowerInvariant())) $pn $vm $nom
    Linea 'PIEZA' $d.Nombre (Hay $d.Ruta) $d.Nombre
    foreach ($p in $d.Datos) {
        if ((Sitio $p) -eq 'INTERNO') { Linea 'PIEZA' $d.Nombre (Hay $p) (Hoja $p) }
    }
}
foreach ($e in $externos) {
    if ($e.StartsWith('\\.\')) { Linea 'EXTERNO' 'FISICO' $e; continue }
    Linea 'EXTERNO' (Hay $e) $e
    $d = $null
    if (Existe $e) { try { $d = Disco $e } catch { } }
    if (-not $d) { continue }
    $pn = ''
    if (-not $d.Base) { $p = Padre $d; $pn = $p.Ruta; if ((Sitio $p.Ruta) -eq 'INTERNO') { $pn = $p.Nombre } }
    $i = $snapDe[$d.Ruta.ToLowerInvariant()]
    $vm = ''; $nom = ''
    if ($i) { $vm = $i.Vmsn; $nom = $i.Nombre; if (-not $nom) { $nom = 'sin nombre' } }
    Linea 'DISCOEXT' $d.Ruta ([int]$d.Base) $d.CID ([int]$actual.ContainsKey($d.Ruta.ToLowerInvariant())) $pn $vm $nom
}

# Memoria: que archivos hay, cuales son de un snapshot y cual es el estado suspendido actual.
$md = Dir-Memoria $vmx $dir
if ($s.Existe) { $md = Carpeta $s.Ruta }
Linea 'MEMDIR' $md
$corte = [DateTime]::MaxValue
if ($env:AMB_CUTOFF) { try { $corte = [DateTime]::Parse($env:AMB_CUTOFF, [Globalization.CultureInfo]::InvariantCulture, 'RoundtripKind').ToUniversalTime() } catch { } }
$snaps = Bases-Snapshot $vmsd
$baseEstado = ''
if ($s.Existe) { $baseEstado = [IO.Path]::GetFileNameWithoutExtension($s.Nombre) }
$mem = @(Archivos $md @('.vmem', '.vmss', '.vmsn'))
$propia = @($mem | Where-Object { $baseEstado -and $_.Extension -ieq '.vmem' -and [IO.Path]::GetFileNameWithoutExtension($_.Name) -ieq $baseEstado }).Count -gt 0
# Con workingDir la memoria puede estar fuera de la carpeta de la VM: el clon tiene que llevarsela.
$fuera = @($mem | Where-Object { (Sitio $_.FullName) -ne 'INTERNO' })
if ($fuera.Count) { Linea 'MEMFUERA' 1 }
foreach ($f in $fuera) { Linea 'EXTERNO' 'EXISTE' $f.FullName }
foreach ($f in $mem) {
    $b = [IO.Path]::GetFileNameWithoutExtension($f.Name)
    $esSnap = ($f.Extension -ieq '.vmsn') -or $snaps.ContainsKey($b.ToLowerInvariant())
    $esActual = $false
    if ($baseEstado -and -not $esSnap) {
        if ($f.Name -ieq $s.Nombre) { $esActual = $true }
        elseif ($f.Extension -ieq '.vmem') { $esActual = ($b -ieq $baseEstado) -or (-not $propia) }
    }
    Linea 'MEM' $f.Name ([int]($f.LastWriteTimeUtc -ge $corte)) ([int]$esSnap) ([int]$esActual) $f.Length $f.LastWriteTimeUtc.ToString('yyyy-MM-ddTHH:mm:ssZ')
}
Linea 'FIN'
exit 0
