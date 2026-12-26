#Requires -Version 2.0
<#
.SYNOPSIS
    Dice en que volumen y en que disco fisico acabaria un archivo escrito en una ruta.
.DESCRIPTION
    Comparar la letra del destino con la del origen deja pasar muchos destinos que estan en el
    propio disco de origen: la IP de este equipo, 127.0.0.2, "localhost.", una letra de red
    mapeada a un recurso propio, "subst", una union NTFS o un volumen montado en una carpeta.
    Aqui se sigue la ruta con la API de Windows hasta el volumen real y sus discos.

    No escribe nada: abre la carpeta y el volumen sin acceso de lectura ni de escritura.

    Entrada por variables de entorno (asi las rutas no pasan por la linea de comandos):
      AMB_DV_PATH    ruta de destino; puede no existir todavia
      AMB_DV_SRC     opcional, ruta o unidad de origen: se compara su volumen
    Salida, una etiqueta por linea y FIN al terminar:
      TIPO|LOCAL     la ruta esta en este equipo
      TIPO|RED       la ruta esta en otro equipo
      TIPO|DUDA      no se pudo resolver (el motivo va en NOTA)
      RUTA|...       ruta local final
      LETRA|C        letra del volumen, si la tiene
      DISCO|n        disco fisico; uno por linea si el volumen ocupa varios
      CONTENEDOR|x   el volumen es un disco virtual montado y x es su archivo: tambien se dan los
                     discos y se compara el volumen donde esta ese archivo
      VIRTUAL|?      es un disco virtual y no se sabe donde esta su archivo
      MISMO_VOL|1    destino y origen en el mismo volumen (0 si no, ? si no se sabe)
      DENTRO|1       el destino es la carpeta de origen o esta dentro (0 si no, ? si no se sabe)
.NOTES
    Compatible con PowerShell 2.0. GetFinalPathNameByHandle existe desde Windows Vista: en XP el
    resultado es DUDA y AMBARDFIR.bat vuelve a su comparacion por letras.
#>
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } catch { }
function Say([string]$t) { [Console]::Out.WriteLine($t) }
function Limpia([string]$t) { return ($t -replace '[\r\n|]', ' ') }

try {
Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class AmbVol {
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
    static extern IntPtr CreateFileW(string n, uint acc, uint share, IntPtr sa, uint disp, uint fl, IntPtr t);
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
    static extern uint GetFinalPathNameByHandleW(IntPtr h, StringBuilder b, uint n, uint fl);
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
    static extern bool GetVolumePathNamesForVolumeNameW(string v, char[] b, uint n, out uint r);
    [DllImport("kernel32.dll", SetLastError=true)]
    static extern bool DeviceIoControl(IntPtr h, uint c, IntPtr i, uint il, byte[] o, uint ol, out uint r, IntPtr ov);
    [DllImport("kernel32.dll", SetLastError=true, EntryPoint="DeviceIoControl")]
    static extern bool DeviceIoControlEntrada(IntPtr h, uint c, byte[] i, uint il, byte[] o, uint ol, out uint r, IntPtr ov);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    static readonly IntPtr MAL = new IntPtr(-1);
    // kind: 0 = con letra (X:\... o UNC), 1 = con el identificador del volumen
    public static string Final(string p, uint kind) {
        IntPtr h = CreateFileW(p, 0, 7, IntPtr.Zero, 3, 0x02000000, IntPtr.Zero);
        if (h == MAL) return null;
        try {
            StringBuilder b = new StringBuilder(33000);
            uint n = GetFinalPathNameByHandleW(h, b, 33000, kind);
            if (n == 0 || n >= 33000) return null;
            return b.ToString();
        } finally { CloseHandle(h); }
    }
    public static string Letra(string vol) {
        char[] b = new char[4096]; uint r;
        if (!GetVolumePathNamesForVolumeNameW(vol, b, 4096, out r)) return "";
        foreach (string s in new string(b).Split('\0')) if (s.Length == 3 && s[1] == ':') return s.Substring(0, 1);
        return "";
    }
    public static int[] Discos(string vol) {
        IntPtr h = CreateFileW(vol.TrimEnd('\\'), 0, 7, IntPtr.Zero, 3, 0, IntPtr.Zero);
        if (h == MAL) return new int[0];
        try {
            byte[] o = new byte[8 + 24 * 128]; uint r;
            if (!DeviceIoControl(h, 0x00560000, IntPtr.Zero, 0, o, (uint)o.Length, out r, IntPtr.Zero)) return new int[0];
            int n = BitConverter.ToInt32(o, 0);
            int[] d = new int[n];
            for (int i = 0; i < n; i++) d[i] = BitConverter.ToInt32(o, 8 + 24 * i);
            return d;
        } finally { CloseHandle(h); }
    }
    // Tipo de bus (STORAGE_BUS_TYPE) del disco de un volumen; -1 si no se sabe.
    public static int Bus(string vol) {
        IntPtr h = CreateFileW(vol.TrimEnd('\\'), 0, 7, IntPtr.Zero, 3, 0, IntPtr.Zero);
        if (h == MAL) return -1;
        try {
            byte[] o = new byte[1024]; uint r;
            if (!DeviceIoControlEntrada(h, 0x002D1400, new byte[12], 12, o, (uint)o.Length, out r, IntPtr.Zero) || r < 32) return -1;
            return BitConverter.ToInt32(o, 28);
        } finally { CloseHandle(h); }
    }
}
'@ -Language CSharp
} catch { Say 'TIPO|DUDA'; Say ('NOTA|' + (Limpia $_.Exception.Message)); Say 'FIN'; exit 0 }

# Quita \\?\ y \\.\ : devuelve X:\..., \\servidor\recurso\... o \\?\Volume{...}\...
function Sin-Prefijo([string]$p) {
    if ($p -match '^\\\\[?.]\\UNC\\(.*)$') { return '\\' + $Matches[1] }
    if ($p -match '^\\\\[?.]\\([A-Za-z]:.*)$') { return $Matches[1] }
    return $p
}
# Primera carpeta de la ruta que ya existe: el destino suele crearse despues.
function Existente([string]$p) {
    $q = $p
    while ($q) {
        if ($q -match '^[A-Za-z]:$') { $q += '\' }
        if ([AmbVol]::Final($q, 0) -ne $null -or [AmbVol]::Final($q, 1) -ne $null) { return $q }
        if ($q -match '^[A-Za-z]:\\?$' -or $q -match '^\\\\[^\\]+\\[^\\]+\\?$') { return $null }
        $i = $q.TrimEnd('\').LastIndexOf('\')
        if ($i -lt 2) { return $null }
        $q = $q.Substring(0, $i)
    }
    return $null
}
function Es-Local([string]$h) {
    $h = $h.Trim('[', ']').TrimEnd('.')
    # "\\equipo@SSL\..." y "\\equipo@8080\..." son WebDAV: cuenta el nombre.
    $h = ($h -split '@')[0]
    if ($h -ieq 'localhost' -or $h -ieq $env:COMPUTERNAME -or $h -ieq [Net.Dns]::GetHostName()) { return $true }
    if ($h -match '^(.+)\.ipv6-literal\.net$') { $h = (($Matches[1] -replace '-', ':') -replace 's.*$', '') }
    $mias = @{}
    foreach ($n in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
        foreach ($u in $n.GetIPProperties().UnicastAddresses) { $mias[(($u.Address.ToString()) -replace '%.*$', '')] = $true }
    }
    foreach ($a in @([Net.Dns]::GetHostAddresses($h))) {
        if ([Net.IPAddress]::IsLoopback($a) -or $mias.ContainsKey(($a.ToString() -replace '%.*$', ''))) { return $true }
        if ($a.ToString() -match '^::ffff:(\d+\.\d+\.\d+\.\d+)$' -and ($Matches[1] -like '127.*' -or $mias.ContainsKey($Matches[1]))) { return $true }
    }
    return $false
}
# -> hashtable tipo, ruta, vol, nota
function Resuelve([string]$p) {
    $r = @{ tipo = 'DUDA'; ruta = ''; vol = ''; nota = '' }
    for ($k = 0; $k -lt 8; $k++) {
        $p = Sin-Prefijo ($p.Replace('/', '\'))
        if ($p -match '^\\\\([^\\?.][^\\]*)\\([^\\]+)(\\.*)?$') {
            $srv = $Matches[1]; $rec = $Matches[2]; $resto = [string]$Matches[3]
            $loc = $false
            try { $loc = Es-Local $srv } catch { $r.nota = 'no se pudo saber a que equipo corresponde ' + $srv; return $r }
            if (-not $loc) { $r.tipo = 'RED'; $r.ruta = $p; return $r }
            $base = $null
            foreach ($s in @(Get-WmiObject Win32_Share)) { if ($s.Name -ieq $rec) { $base = $s.Path } }
            if (-not $base -and $rec -match '^([A-Za-z])\$$') { $base = $Matches[1] + ':\' }
            if (-not $base) { $r.nota = 'recurso propio sin ruta local conocida: ' + $rec; return $r }
            $p = $base.TrimEnd('\') + $resto
            if ($p -match '^[A-Za-z]:$') { $p += '\' }
            continue
        }
        $e = Existente $p
        if (-not $e) { $r.nota = 'ninguna carpeta de la ruta existe o se puede abrir'; return $r }
        $cola = ''
        if ($p.TrimEnd('\').Length -gt $e.TrimEnd('\').Length) { $cola = $p.TrimEnd('\').Substring($e.TrimEnd('\').Length) }
        $f = [AmbVol]::Final($e, 0)
        if ($f -ne $null -and (Sin-Prefijo $f) -like '\\*' -and (Sin-Prefijo $f) -notlike '\\[?]*') { $p = (Sin-Prefijo $f).TrimEnd('\') + $cola; continue }
        $g = [AmbVol]::Final($e, 1)
        if ($g -match '^(\\\\\?\\Volume\{[0-9A-Fa-f-]+\}\\)(.*)$') { $r.vol = $Matches[1] }
        if (-not $r.vol) { $r.nota = 'el sistema no da el volumen de ' + $e; return $r }
        if ($f -eq $null) { $f = $g }
        $r.tipo = 'LOCAL'; $r.ruta = (Sin-Prefijo $f).TrimEnd('\') + $cola
        return $r
    }
    $r.nota = 'demasiados enlaces encadenados'
    return $r
}

# Archivo de un disco virtual montado (VHD, VHDX): escribir en ese volumen es escribir en el disco
# donde esta el archivo. Nada si el disco no es virtual; '?' si lo es y no se sabe donde esta.
function Contenedor([int]$n, [string]$vol) {
    $b = -1; $loc = ''
    try {
        $k = Get-WmiObject -Namespace 'root\Microsoft\Windows\Storage' -Class MSFT_Disk -Filter "Number=$n" -ErrorAction Stop
        if ($k) { $b = [int]$k.BusType; $loc = [string]$k.Location }
    } catch { }
    if ($b -lt 0) { $b = [AmbVol]::Bus($vol) }
    if ($b -ne 14 -and $b -ne 15) { return $null }
    if ($loc -match '^([A-Za-z]:\\|\\\\)') { return $loc }
    return '?'
}

try {
    $d = Resuelve ([string]$env:AMB_DV_PATH)
    $vols = @(); $virt = $false
    Say ('TIPO|' + $d.tipo)
    if ($d.nota) { Say ('NOTA|' + (Limpia $d.nota)) }
    if ($d.ruta) { Say ('RUTA|' + $d.ruta) }
    if ($d.tipo -eq 'LOCAL') {
        $l = [AmbVol]::Letra($d.vol); if ($l) { Say ('LETRA|' + $l) }
        $cola = @($d.vol); $dichos = @{}
        while ($cola.Count -gt 0 -and $vols.Count -lt 8) {
            $v = $cola[0]; $cola = @($cola | Select-Object -Skip 1)
            if ($vols -contains $v) { continue }
            $vols += $v
            foreach ($n in @([AmbVol]::Discos($v) | Select-Object -Unique)) {
                if ($dichos.ContainsKey($n)) { continue }
                $dichos[$n] = $true
                Say ('DISCO|' + $n)
                $c = Contenedor $n $v
                if (-not $c) { continue }
                if ($c -eq '?') { $virt = $true; continue }
                Say ('CONTENEDOR|' + $c)
                $k = Resuelve $c
                if ($k.tipo -eq 'LOCAL') { $cola += $k.vol } elseif ($k.tipo -ne 'RED') { $virt = $true }
            }
        }
        if ($cola.Count -gt 0) { $virt = $true }
        if ($virt) { Say 'VIRTUAL|?' }
    }
    if ($env:AMB_DV_SRC) {
        $o = Resuelve ([string]$env:AMB_DV_SRC)
        $mv = '?'; $de = '?'
        if ($d.tipo -eq 'LOCAL' -and $o.tipo -eq 'LOCAL') {
            $mv = '0'; if ($vols -contains $o.vol) { $mv = '1' } elseif ($virt) { $mv = '?' }
        } elseif (($d.tipo -eq 'RED' -and $o.tipo -eq 'LOCAL') -or ($d.tipo -eq 'LOCAL' -and $o.tipo -eq 'RED')) { $mv = '0' }
        if ($d.tipo -ne 'DUDA' -and $o.tipo -ne 'DUDA') {
            $de = '0'; $a = $d.ruta.TrimEnd('\') + '\'; $b = $o.ruta.TrimEnd('\') + '\'
            if ($a.StartsWith($b, [StringComparison]::OrdinalIgnoreCase)) { $de = '1' }
        }
        Say ('MISMO_VOL|' + $mv); Say ('DENTRO|' + $de)
    }
} catch { Say 'TIPO|DUDA'; Say ('NOTA|' + (Limpia $_.Exception.Message)) }
Say 'FIN'
exit 0
