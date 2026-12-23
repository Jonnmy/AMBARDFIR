#Requires -Version 2.0
<#
.SYNOPSIS
    AMBARDFIR v3.1 - SHA-256 del ORIGEN: lista previa a una copia logica, comparacion
    origen-copia y relectura de un disco/volumen tras una imagen.

.DESCRIPTION
    Modo Tree        : recorre AMB_HS_ROOT (opcionalmente solo el archivo AMB_HS_FILTER de
                       ese nivel) y escribe en AMB_HS_OUT una linea por archivo:
                       SHA256<TAB>BYTES<TAB>RUTA_RELATIVA. Lo que no se puede leer queda como
                       ILEGIBLE<TAB>-<TAB>RUTA<TAB>MOTIVO; los vinculos simbolicos y puntos de
                       union que robocopy /XJ excluye, como EXCLUIDO<TAB>-<TAB>RUTA.
    Modo TreeCompare : lee la lista AMB_HS_LIST, hashea el arbol copiado AMB_HS_ROOT y
                       escribe en AMB_HS_OUT el resultado: ESTADO=COMPLETA solo si TODOS los
                       archivos de la lista existen en la copia con el mismo SHA-256 y tamano
                       y no sobra ninguno; si no, ESTADO=PARCIAL con el recuento.
    Modo Reread      : relee AMB_HS_SRC (\\.\PHYSICALDRIVEn, \\.\X: o un archivo) en toda su
                       longitud, calcula su SHA-256 y lo compara con el de la imagen
                       AMB_HS_IMG y/o con el hash que la herramienta de imagen dejo en su log
                       (AMB_HS_REFFILE, AMB_HS_REFKIND = DC3DD | EWF | FTK). Resultado en
                       AMB_HS_OUT: ESTADO=COINCIDE | DISTINTO | NO_VERIFICADO.

    Codigos de salida: 0 = completa / coincide; 1 = parcial / distinto; 3 = no se pudo
    verificar (error de lectura, lista ausente, salida ya existente). NUNCA 2: el wrapper
    de :ACQUIRE reserva el 2 para "abortado por el operador".

    Todas las rutas llegan por VARIABLES DE ENTORNO, nunca por la linea de comandos: una
    ruta con comillas, apostrofos, & ( ) % ! ^ no puede romper ni inyectar nada (regla
    P-04 del proyecto). Las rutas largas se abren con el prefijo \\?\ y las lecturas usan
    FILE_FLAG_BACKUP_SEMANTICS con SeBackupPrivilege activado cuando el proceso lo tiene
    (equivalente a robocopy /B): lo que robocopy copia en modo copia de seguridad tambien
    se puede hashear aqui.

    Motor: SHA-256 de .NET (el mismo que usa journal_seal.ps1). HashMyFiles sigue siendo
    el motor del informe de hash de la evidencia; este script es un SEGUNDO motor
    independiente: HashMyFiles no lee dispositivos en crudo ni produce rutas relativas.
    Alcance: solo el flujo de datos principal de cada archivo (los flujos alternativos
    ADS no se hashean). Compatible con PowerShell 2.0 (C# sin "var").
#>
param([Parameter(Mandatory = $true)][ValidateSet('Tree', 'TreeCompare', 'Reread')][string]$Mode)

$ErrorActionPreference = 'Stop'
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$Inv = [System.Globalization.CultureInfo]::InvariantCulture

$cs = @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using Microsoft.Win32.SafeHandles;

public static class AmbHash
{
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct FindData
    {
        public uint Attr;
        public uint C1; public uint C2; public uint A1; public uint A2; public uint W1; public uint W2;
        public uint SizeHigh;
        public uint SizeLow;
        public uint Reserved0;
        public uint Reserved1;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string Name;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 14)] public string AltName;
    }
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern IntPtr FindFirstFileW(string name, out FindData data);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool FindNextFileW(IntPtr h, out FindData data);
    [DllImport("kernel32.dll")]
    static extern bool FindClose(IntPtr h);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern uint GetFileAttributesW(string name);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern SafeFileHandle CreateFileW(string name, uint access, uint share, IntPtr sa, uint disp, uint flags, IntPtr tmpl);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool ReadFile(SafeFileHandle h, byte[] buf, uint n, out uint got, IntPtr ov);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool GetFileSizeEx(SafeFileHandle h, out long size);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool DeviceIoControl(SafeFileHandle h, uint code, IntPtr inBuf, uint inSize, out long outBuf, uint outSize, out uint ret, IntPtr ov);
    [DllImport("advapi32.dll", SetLastError = true)]
    static extern bool OpenProcessToken(IntPtr proc, uint access, out IntPtr tok);
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool LookupPrivilegeValueW(string sys, string name, out long luid);
    [StructLayout(LayoutKind.Sequential, Pack = 1)]
    struct TokPriv { public int Count; public long Luid; public int Attr; }
    [DllImport("advapi32.dll", SetLastError = true)]
    static extern bool AdjustTokenPrivileges(IntPtr tok, bool all, ref TokPriv st, int len, IntPtr prev, IntPtr rlen);
    [DllImport("kernel32.dll")]
    static extern IntPtr GetCurrentProcess();
    [DllImport("kernel32.dll")]
    static extern bool CloseHandle(IntPtr h);

    public class Entry { public string Rel; public string Full; public bool Dir; public uint Tag; }

    // SeBackupPrivilege solo existe en un token elevado; sin el, la llamada falla y se
    // lee con los permisos normales (igual que robocopy sin /B).
    public static bool EnableBackup()
    {
        IntPtr tok;
        if (!OpenProcessToken(GetCurrentProcess(), 0x28, out tok)) return false;
        try
        {
            long luid;
            if (!LookupPrivilegeValueW(null, "SeBackupPrivilege", out luid)) return false;
            TokPriv tp = new TokPriv();
            tp.Count = 1; tp.Luid = luid; tp.Attr = 2;
            if (!AdjustTokenPrivileges(tok, false, ref tp, 0, IntPtr.Zero, IntPtr.Zero)) return false;
            return Marshal.GetLastWin32Error() == 0;
        }
        finally { CloseHandle(tok); }
    }

    public static string Join(string dir, string name)
    {
        if (dir.EndsWith("\\")) return dir + name;
        return dir + "\\" + name;
    }

    // Prefijo \\?\ (rutas de mas de 260 caracteres). Los dispositivos \\.\ van tal cual.
    public static string Long(string p)
    {
        if (p.StartsWith("\\\\?\\") || p.StartsWith("\\\\.\\")) return p;
        if (p.StartsWith("\\\\")) return "\\\\?\\UNC\\" + p.Substring(2);
        if (p.Length >= 2 && p[1] == ':') return "\\\\?\\" + p;
        return p;
    }

    public static bool IsDir(string p)
    {
        uint a = GetFileAttributesW(Long(p));
        return a != 0xFFFFFFFFu && (a & 0x10u) != 0;
    }

    static Exception Err(int e) { return new System.ComponentModel.Win32Exception(e); }

    public static SafeFileHandle OpenRead(string path, bool device)
    {
        uint flags = device ? 0u : 0x0A000000u; // BACKUP_SEMANTICS | SEQUENTIAL_SCAN
        SafeFileHandle h = CreateFileW(device ? path : Long(path), 0x80000000u, 7u, IntPtr.Zero, 3u, flags, IntPtr.Zero);
        if (h.IsInvalid) throw Err(Marshal.GetLastWin32Error());
        return h;
    }

    // CREATE_NEW: un registro de evidencia nunca se sobrescribe.
    public static FileStream OpenNew(string path)
    {
        SafeFileHandle h = CreateFileW(Long(path), 0x40000000u, 1u, IntPtr.Zero, 1u, 0x80u, IntPtr.Zero);
        if (h.IsInvalid) throw Err(Marshal.GetLastWin32Error());
        return new FileStream(h, FileAccess.Write);
    }

    public static FileStream OpenReadStream(string path)
    {
        return new FileStream(OpenRead(path, false), FileAccess.Read);
    }

    // Longitud: archivo -> GetFileSizeEx; disco o volumen -> IOCTL_DISK_GET_LENGTH_INFO.
    public static long Length(SafeFileHandle h, bool device)
    {
        long len;
        if (!device) { if (GetFileSizeEx(h, out len)) return len; return -1; }
        uint ret;
        if (DeviceIoControl(h, 0x0007405Cu, IntPtr.Zero, 0, out len, 8, out ret, IntPtr.Zero)) return len;
        return -1;
    }

    // Lee "length" bytes (o hasta el final si length < 0) y los pasa por todos los
    // algoritmos. Bloques de 1 MiB: multiplo de cualquier tamano de sector.
    public static long Hash(SafeFileHandle h, long length, HashAlgorithm[] algs, out string err)
    {
        byte[] buf = new byte[1048576];
        long total = 0;
        err = null;
        while (length < 0 || total < length)
        {
            uint want = (uint)buf.Length;
            if (length >= 0 && (length - total) < want) want = (uint)(length - total);
            uint got;
            if (!ReadFile(h, buf, want, out got, IntPtr.Zero))
            {
                int e = Marshal.GetLastWin32Error();
                if (e == 38) break;
                err = Err(e).Message + " (Win32 " + e + ") en el byte " + total;
                break;
            }
            if (got == 0) break;
            for (int i = 0; i < algs.Length; i++) algs[i].TransformBlock(buf, 0, (int)got, null, 0);
            total += got;
        }
        for (int i = 0; i < algs.Length; i++) algs[i].TransformFinalBlock(new byte[0], 0, 0);
        return total;
    }

    public static string Hex(byte[] b)
    {
        StringBuilder sb = new StringBuilder(b.Length * 2);
        foreach (byte x in b) sb.Append(x.ToString("x2"));
        return sb.ToString();
    }

    public static string HashFile(string full, out long size, out string err)
    {
        size = -1;
        err = null;
        SafeFileHandle h;
        try { h = OpenRead(full, false); }
        catch (Exception ex) { err = ex.Message; return null; }
        try
        {
            HashAlgorithm s = SHA256.Create();
            long n = Hash(h, -1, new HashAlgorithm[] { s }, out err);
            if (err != null) return null;
            size = n;
            return Hex(s.Hash);
        }
        finally { h.Close(); }
    }

    static List<Entry> Children(string dir)
    {
        List<Entry> r = new List<Entry>();
        FindData d;
        IntPtr h = FindFirstFileW(Join(Long(dir), "*"), out d);
        if (h == new IntPtr(-1))
        {
            int e = Marshal.GetLastWin32Error();
            if (e == 2 || e == 18) return r;
            throw Err(e);
        }
        try
        {
            do
            {
                if (d.Name == "." || d.Name == "..") continue;
                Entry x = new Entry();
                x.Rel = d.Name;
                x.Dir = (d.Attr & 0x10u) != 0;
                x.Tag = ((d.Attr & 0x400u) != 0) ? d.Reserved0 : 0u;
                r.Add(x);
            } while (FindNextFileW(h, out d));
        }
        finally { FindClose(h); }
        return r;
    }

    // Recorrido con la misma regla que robocopy /XJ: no se entra en puntos de union ni
    // vinculos simbolicos de directorio, y se omiten los vinculos simbolicos de archivo.
    // Los demas puntos de reparacion (desduplicacion, nube) se copian y se hashean.
    public static List<Entry> Walk(string root, string filter, List<string> excl, List<string> errs)
    {
        // PowerShell convierte $null en "" al pasarlo a un parametro string.
        if (filter != null && filter.Length == 0) filter = null;
        List<Entry> files = new List<Entry>();
        Stack<string> st = new Stack<string>();
        st.Push("");
        while (st.Count > 0)
        {
            string rel = st.Pop();
            string full = rel.Length == 0 ? root : Join(root, rel);
            List<Entry> kids;
            try { kids = Children(full); }
            catch (Exception ex) { errs.Add((rel.Length == 0 ? "." : rel) + "\t" + ex.Message); continue; }
            foreach (Entry k in kids)
            {
                string r = rel.Length == 0 ? k.Rel : rel + "\\" + k.Rel;
                if (k.Dir)
                {
                    if (filter != null) continue;
                    if (k.Tag == 0xA0000003u || k.Tag == 0xA000000Cu) { excl.Add(r); continue; }
                    st.Push(r);
                }
                else
                {
                    if (filter != null && !string.Equals(k.Rel, filter, StringComparison.OrdinalIgnoreCase)) continue;
                    if (k.Tag == 0xA000000Cu) { excl.Add(r); continue; }
                    k.Rel = r;
                    k.Full = Join(root, r);
                    files.Add(k);
                }
            }
        }
        files.Sort(delegate(Entry a, Entry b) { return string.CompareOrdinal(a.Rel, b.Rel); });
        excl.Sort(string.CompareOrdinal);
        return files;
    }
}
'@

function Fail([string]$msg) {
    [Console]::Error.WriteLine('ERROR source_hash.ps1: ' + $msg)
    exit 3
}
function Get-Env([string]$name) {
    $v = [Environment]::GetEnvironmentVariable($name)
    if ($null -eq $v) { return '' }
    return $v.Trim().Trim('"')
}
# Carpeta normalizada: "C:" -> "C:\" (raiz, no el directorio actual de la unidad); los tramos
# "." y ".." se resuelven aqui ("C:\." es lo que recibe robocopy para un archivo de la raiz),
# porque con el prefijo \\?\ Windows no lo hace; sin barra final en las demas.
function Get-NormDir([string]$p) {
    if ($p -match '^[A-Za-z]:$') { return $p + '\' }
    if ($p -match '\\\.\.?(\\|$)') { try { $p = [System.IO.Path]::GetFullPath($p) } catch { } }
    while ($p.Length -gt 3 -and $p.EndsWith('\')) { $p = $p.Substring(0, $p.Length - 1) }
    return $p
}
function New-Writer([string]$path) {
    try { $fs = [AmbHash]::OpenNew($path) }
    catch { Fail ('no se pudo crear ' + $path + ' (ya existe o sin permiso): ' + $_.Exception.Message) }
    $w = New-Object System.IO.StreamWriter($fs, $Utf8NoBom)
    $w.NewLine = "`r`n"
    return $w
}
function Get-Utc { return [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ', $Inv) }

try {
    if (-not ('AmbHash' -as [type])) { Add-Type -TypeDefinition $cs }
} catch { Fail ('no se pudieron compilar los tipos P/Invoke (Add-Type): ' + $_.Exception.Message) }

$out = Get-Env 'AMB_HS_OUT'
if ($out -eq '') { Fail 'falta AMB_HS_OUT' }

# ---------------------------------------------------------------------------
if ($Mode -eq 'Tree') {
    $root = Get-NormDir (Get-Env 'AMB_HS_ROOT')
    $filter = Get-Env 'AMB_HS_FILTER'
    if ($filter -eq '') { $filter = $null }
    if ($root -eq '' -or -not [AmbHash]::IsDir($root)) { Fail ('la carpeta de origen no existe: ' + $root) }
    $bk = [AmbHash]::EnableBackup()
    $excl = New-Object 'System.Collections.Generic.List[string]'
    $errs = New-Object 'System.Collections.Generic.List[string]'
    Write-Host ('[*] Recorriendo el origen: ' + $root)
    $files = [AmbHash]::Walk($root, $filter, $excl, $errs)
    # Con un archivo concreto, cero resultados es que no se encontro: una lista vacia daria
    # despues una copia "COMPLETA" de cero archivos.
    if ($filter -and ($files.Count + $errs.Count + $excl.Count) -eq 0) { Fail ('no se encontro el archivo de origen: ' + $filter + ' en ' + $root) }
    $w = New-Writer $out
    $fl = '*'; if ($filter) { $fl = $filter }
    $bkt = 'no disponible (proceso sin elevar: lectura con los permisos de la cuenta)'; if ($bk) { $bkt = 'ACTIVO (lectura en modo copia de seguridad, como robocopy /B)' }
    $w.WriteLine('# AMBARDFIR - Lista SHA-256 del ORIGEN de la copia logica (calculada ANTES de copiar)')
    $w.WriteLine('# Origen: ' + $root + '   Archivo: ' + $fl)
    $w.WriteLine('# Generado UTC: ' + (Get-Utc) + '  Host: ' + $env:COMPUTERNAME + '  Cuenta: ' + $env:USERNAME)
    $w.WriteLine('# Motor: SHA-256 de .NET (source_hash.ps1). SeBackupPrivilege: ' + $bkt)
    $w.WriteLine('# Formato: SHA256<TAB>BYTES<TAB>RUTA_RELATIVA | ILEGIBLE<TAB>-<TAB>RUTA<TAB>MOTIVO | EXCLUIDO<TAB>-<TAB>RUTA')
    $w.WriteLine('# Alcance: flujo de datos principal (sin ADS). EXCLUIDO = vinculo simbolico o punto de union (robocopy /XJ).')
    $w.WriteLine('# En un origen VIVO un archivo que cambie entre esta lista y la copia aparecera como DISTINTO.')
    $n = 0; $bytes = [long]0; $bad = 0; $k = 0
    foreach ($f in $files) {
        $k++
        if (($k % 500) -eq 0) { Write-Host ('    ' + $k + ' / ' + $files.Count + ' archivos') }
        $sz = [long]0; $er = $null
        $h = [AmbHash]::HashFile($f.Full, [ref]$sz, [ref]$er)
        if ($null -eq $h) { $bad++; $w.WriteLine('ILEGIBLE' + "`t-`t" + $f.Rel + "`t" + $er); continue }
        $n++; $bytes += $sz
        $w.WriteLine($h + "`t" + $sz + "`t" + $f.Rel)
    }
    foreach ($e in $errs) { $bad++; $w.WriteLine('ILEGIBLE' + "`t-`t" + $e + ' (carpeta: su contenido no se pudo listar)') }
    foreach ($x in $excl) { $w.WriteLine('EXCLUIDO' + "`t-`t" + $x) }
    $w.WriteLine(('# TOTAL: archivos hasheados={0} bytes={1} ilegibles={2} excluidos={3}' -f $n, $bytes, $bad, $excl.Count))
    $w.Close()
    Write-Host ('[+] Lista del origen: {0} archivos hasheados, {1} ilegibles, {2} excluidos.' -f $n, $bad, $excl.Count)
    exit 0
}

# ---------------------------------------------------------------------------
if ($Mode -eq 'TreeCompare') {
    $list = Get-Env 'AMB_HS_LIST'
    $root = Get-NormDir (Get-Env 'AMB_HS_ROOT')
    $src = New-Object System.Collections.Hashtable ([StringComparer]::OrdinalIgnoreCase)
    $srcBad = New-Object System.Collections.Hashtable ([StringComparer]::OrdinalIgnoreCase)
    $nExcl = 0
    try {
        $sr = New-Object System.IO.StreamReader([AmbHash]::OpenReadStream($list), $Utf8NoBom)
        while ($null -ne ($ln = $sr.ReadLine())) {
            if ($ln -eq '' -or $ln.StartsWith('#')) { continue }
            $p = $ln.Split("`t")
            if ($p.Length -lt 3) { continue }
            if ($p[0] -match '^[0-9a-f]{64}$') { $src[$p[2]] = @($p[0], [long]$p[1]) }
            elseif ($p[0] -eq 'ILEGIBLE') { $r = ''; if ($p.Length -gt 3) { $r = $p[3] }; $srcBad[$p[2]] = $r }
            elseif ($p[0] -eq 'EXCLUIDO') { $nExcl++ }
        }
        $sr.Close()
    } catch { Fail ('no se pudo leer la lista del origen ' + $list + ': ' + $_.Exception.Message) }
    $bk = [AmbHash]::EnableBackup()
    $copy = @()
    $excl = New-Object 'System.Collections.Generic.List[string]'
    $errs = New-Object 'System.Collections.Generic.List[string]'
    $rootOk = ($root -ne '') -and [AmbHash]::IsDir($root)
    Write-Host ('[*] Hasheando la copia: ' + $root)
    if ($rootOk) { $copy = [AmbHash]::Walk($root, $null, $excl, $errs) }
    $det = New-Object 'System.Collections.Generic.List[string]'
    $seen = New-Object System.Collections.Hashtable ([StringComparer]::OrdinalIgnoreCase)
    $ok = 0; $dif = 0; $miss = 0; $ileg = 0; $extra = 0
    foreach ($f in $copy) {
        $seen[$f.Rel] = $true
        $sz = [long]0; $er = $null
        $h = [AmbHash]::HashFile($f.Full, [ref]$sz, [ref]$er)
        if ($src.ContainsKey($f.Rel)) {
            $e = $src[$f.Rel]
            if ($null -eq $h) { $ileg++; $det.Add('  ILEGIBLE_EN_COPIA | ' + $f.Rel + ' | ' + $er) }
            elseif (($h -eq $e[0]) -and ($sz -eq $e[1])) { $ok++ }
            else { $dif++; $det.Add(('  DISTINTO | {0} | origen {1} ({2} bytes) / copia {3} ({4} bytes)' -f $f.Rel, $e[0], $e[1], $h, $sz)) }
        }
        elseif (-not $srcBad.ContainsKey($f.Rel)) { $extra++; $det.Add('  SOBRANTE | ' + $f.Rel + ' | no figura en la lista del origen') }
    }
    foreach ($k in $src.Keys) { if (-not $seen.ContainsKey($k)) { $miss++; $det.Add('  AUSENTE | ' + $k + ' | esta en el origen y NO en la copia') } }
    foreach ($k in $srcBad.Keys) { $ileg++; $det.Add('  NO_VERIFICABLE | ' + $k + ' | ilegible en el origen al generar la lista: ' + $srcBad[$k]) }
    foreach ($e in $errs) { $ileg++; $det.Add('  ILEGIBLE_EN_COPIA | ' + $e) }
    $disc = $dif + $miss + $ileg + $extra
    $estado = 'COMPLETA'; if ($disc -gt 0) { $estado = 'PARCIAL' }
    $w = New-Writer $out
    $w.WriteLine('ESTADO=' + $estado)
    $w.WriteLine('DISCREPANCIAS=' + $disc)
    $w.WriteLine('ARCHIVOS_ORIGEN=' + ($src.Count + $srcBad.Count))
    $w.WriteLine('COINCIDEN=' + $ok)
    $w.WriteLine('DISTINTOS=' + $dif)
    $w.WriteLine('AUSENTES=' + $miss)
    $w.WriteLine('NO_VERIFICABLES=' + $ileg)
    $w.WriteLine('SOBRANTES=' + $extra)
    $w.WriteLine('EXCLUIDOS_XJ=' + $nExcl)
    $w.WriteLine('# AMBARDFIR - Comparacion SHA-256: lista del ORIGEN (previa a la copia) frente a la COPIA')
    $w.WriteLine('# Lista del origen: ' + $list)
    $w.WriteLine('# Copia: ' + $root)
    if (-not $rootOk) { $w.WriteLine('# La carpeta de la copia NO existe: todos los archivos del origen constan como AUSENTES.') }
    $w.WriteLine('# Generado UTC: ' + (Get-Utc) + '  Host: ' + $env:COMPUTERNAME + '  Cuenta: ' + $env:USERNAME + '  SeBackupPrivilege: ' + $bk)
    $w.WriteLine('# COMPLETA solo si todos los archivos del origen estan en la copia con el mismo SHA-256 y tamano y no sobra ninguno.')
    $w.WriteLine('# Los EXCLUIDOS (vinculos simbolicos y puntos de union, robocopy /XJ) no se copian por diseno y no cuentan.')
    foreach ($d in $det) { $w.WriteLine($d) }
    $w.Close()
    Write-Host ('[{0}] Comparacion origen-copia: {1} coinciden, {2} distintos, {3} ausentes, {4} no verificables, {5} sobrantes.' -f $estado, $ok, $dif, $miss, $ileg, $extra)
    if ($disc -gt 0) { exit 1 }
    exit 0
}

# ---------------------------------------------------------------------------
# Reread
$srcP = Get-Env 'AMB_HS_SRC'
$img = Get-Env 'AMB_HS_IMG'
$refFile = Get-Env 'AMB_HS_REFFILE'
$refKind = (Get-Env 'AMB_HS_REFKIND').ToUpperInvariant()
if ($srcP -eq '') { Fail 'falta AMB_HS_SRC' }
$dev = $srcP.StartsWith('\\.\')
$ref = ''; $refAlg = ''; $refNote = 'sin hash de referencia de la herramienta'
if ($refFile -ne '') {
    $rx = ''
    if ($refKind -eq 'DC3DD') { $rx = '([0-9a-fA-F]{64})\s+\(sha256\)'; $refAlg = 'SHA256' }
    if ($refKind -eq 'EWF') { $rx = 'SHA256 hash calculated over data:\s*([0-9a-fA-F]{64})'; $refAlg = 'SHA256' }
    if ($refKind -eq 'FTK') { $rx = 'SHA1 checksum:\s*([0-9a-fA-F]{40})'; $refAlg = 'SHA1' }
    $txt = $null
    try { $sr = New-Object System.IO.StreamReader([AmbHash]::OpenReadStream($refFile)); $txt = $sr.ReadToEnd(); $sr.Close() } catch { $refNote = 'no se pudo leer ' + $refFile + ': ' + $_.Exception.Message }
    if ($null -ne $txt -and $rx -ne '') {
        $m = [regex]::Matches($txt, $rx)
        if ($m.Count -gt 0) {
            # ewfacquire puede escribir la linea mas de una vez: vale la ultima (como :EWF_SHA_COMPARE).
            $i = 0; if ($refKind -eq 'EWF') { $i = $m.Count - 1 }
            $ref = $m[$i].Groups[1].Value.ToLowerInvariant(); $refNote = $refAlg + ' declarado por ' + $refKind + ' en ' + $refFile
        } else { $refAlg = ''; $refNote = 'el log ' + $refFile + ' no contiene un hash ' + $refKind + ' reconocible' }
    }
}
function Read-Target([string]$path, [bool]$isDev, [bool]$sha1) {
    $r = @{ sha256 = ''; sha1 = ''; bytes = [long]0; len = [long]-1; err = '' }
    try { $h = [AmbHash]::OpenRead($path, $isDev) } catch { $r.err = $_.Exception.Message; return $r }
    try {
        $r.len = [AmbHash]::Length($h, $isDev)
        $a = @([System.Security.Cryptography.SHA256]::Create())
        if ($sha1) { $a += [System.Security.Cryptography.SHA1]::Create() }
        $er = $null
        $r.bytes = [AmbHash]::Hash($h, $r.len, [System.Security.Cryptography.HashAlgorithm[]]$a, [ref]$er)
        if ($er) { $r.err = $er }
        elseif ($r.len -ge 0 -and $r.bytes -ne $r.len) { $r.err = ('lectura corta: ' + $r.bytes + ' de ' + $r.len + ' bytes') }
        $r.sha256 = [AmbHash]::Hex($a[0].Hash)
        if ($sha1) { $r.sha1 = [AmbHash]::Hex($a[1].Hash) }
    } finally { $h.Close() }
    return $r
}
$ri = $null
if ($img -ne '') { Write-Host ('[*] SHA-256 de la imagen: ' + $img); $ri = Read-Target $img $false $false }
Write-Host ('[*] Releyendo el ORIGEN completo: ' + $srcP)
$rs = Read-Target $srcP $dev ($refAlg -eq 'SHA1')
$cmp = 0; $bad = @(); $nov = @()
if ($rs.err) { $nov += ('el origen no se pudo releer completo: ' + $rs.err) }
if ($null -ne $ri -and $ri.err) { $nov += ('la imagen no se pudo leer completa: ' + $ri.err) }
if ($nov.Length -eq 0) {
    if ($null -ne $ri) {
        $cmp++
        if (($ri.sha256 -ne $rs.sha256) -or ($ri.bytes -ne $rs.bytes)) { $bad += ('SHA-256/tamano del origen releido ({0}, {1} bytes) distinto del de la imagen ({2}, {3} bytes)' -f $rs.sha256, $rs.bytes, $ri.sha256, $ri.bytes) }
    }
    if ($ref -ne '') {
        $cmp++
        $mine = $rs.sha256; if ($refAlg -eq 'SHA1') { $mine = $rs.sha1 }
        if ($mine -ne $ref) { $bad += ('{0} del origen releido ({1}) distinto del declarado por la herramienta ({2})' -f $refAlg, $mine, $ref) }
    }
    if ($cmp -eq 0) { $nov += 'no hay nada con que comparar: ni imagen cruda ni hash de la herramienta (' + $refNote + ')' }
}
$estado = 'COINCIDE'
if ($nov.Length -gt 0) { $estado = 'NO_VERIFICADO' }
if ($bad.Length -gt 0) { $estado = 'DISTINTO' }
$w = New-Writer $out
$w.WriteLine('ESTADO=' + $estado)
$w.WriteLine('SHA256_ORIGEN=' + $rs.sha256)
$w.WriteLine('BYTES_ORIGEN=' + $rs.bytes)
if ($rs.sha1) { $w.WriteLine('SHA1_ORIGEN=' + $rs.sha1) }
if ($null -ne $ri) { $w.WriteLine('SHA256_IMAGEN=' + $ri.sha256); $w.WriteLine('BYTES_IMAGEN=' + $ri.bytes) }
if ($ref -ne '') { $w.WriteLine('REFERENCIA=' + $refAlg + ':' + $ref) }
$w.WriteLine('# AMBARDFIR - Relectura del ORIGEN tras la adquisicion y comparacion')
$w.WriteLine('# Origen: ' + $srcP + '  (longitud declarada por el sistema: ' + $rs.len + ' bytes)')
if ($img -ne '') { $w.WriteLine('# Imagen: ' + $img) }
$w.WriteLine('# Referencia: ' + $refNote)
$w.WriteLine('# Generado UTC: ' + (Get-Utc) + '  Host: ' + $env:COMPUTERNAME + '  Cuenta: ' + $env:USERNAME + '  Motor: SHA-256 de .NET (source_hash.ps1)')
$w.WriteLine('# Alcance: con el origen ESTATICO (offline o con bloqueo de escritura) la coincidencia acredita que la')
$w.WriteLine('# imagen reproduce el origen. Si el origen hubiera cambiado entre lectura y relectura, saldria DISTINTO.')
foreach ($x in $bad) { $w.WriteLine('  DISTINTO | ' + $x) }
foreach ($x in $nov) { $w.WriteLine('  NO_VERIFICADO | ' + $x) }
$w.Close()
Write-Host ('[{0}] Origen releido: SHA-256 {1} ({2} bytes)' -f $estado, $rs.sha256, $rs.bytes)
if ($estado -eq 'COINCIDE') { exit 0 }
if ($estado -eq 'DISTINTO') { exit 1 }
exit 3
