# Herramientas de terceros — AMBARDFIR v3.1

AMBARDFIR coordina estas herramientas, pero no son parte del proyecto: cada una pertenece a su
autor o fabricante. Por eso el repositorio **no las incluye**. Para varias no consta que se puedan
redistribuir públicamente (ver la columna «Redistribución»), y así cada usuario descarga la versión
vigente y acepta la licencia él mismo.

Las versiones con las que se probó el framework están identificadas por su SHA-256 en
[`MANIFIESTO_HERRAMIENTAS_SHA256.txt`](../MANIFIESTO_HERRAMIENTAS_SHA256.txt) (2 584 archivos de
`Windows\Sistema\herramientas\`, calculado el 15/11/2026). Después de colocar las herramientas,
`Pruebas\Verificar-Herramientas.ps1` las compara con ese manifiesto. Además, en cada sesión el
framework genera su propio inventario, `Herramientas_SHA256_<fecha>.txt`, con lo que realmente usó.

Este documento cubre la versión de Windows. Las herramientas de la versión de Linux están en
[Linux/herramientas/README.md](../Linux/herramientas/README.md).

## Versiones probadas

| Herramienta | Versión en el paquete | Ruta esperada | Uso | Redistribución |
|---|---|---|---|---|
| dc3dd | 7.2.646 (Cygwin) | `Adquisicion\Discos\dc3dd\` | Imagen bit a bit con hash | GPL — redistribuible con su licencia |
| dd (GnuWin / chrysocome) | — | `Adquisicion\Discos\dd\` | Imagen bit a bit | GPL (incluye Copying.txt) |
| libewf (ewfacquire, ewfverify…) | — | `Adquisicion\Discos\ewf\` | Imagen E01 | LGPL (incluye COPYING) |
| FTK Imager CLI | 3.1.1 | `Adquisicion\Discos\ftk\` | Imagen E01/raw con `--verify` | Propietaria (Exterro): **no acreditada** |
| DumpIt (Comae / Magnet) | 3.1.0 | `Volcados\RAM\comae\` | Volcado de RAM | Propietaria: **no acreditada** |
| WinPmem mini | rc2 | `Volcados\RAM\winpmem\` | Volcado de RAM | Apache 2.0 (Velocidex) |
| KAPE | 1.3.0.2 | `Triaje\kape\` | Triaje de artefactos | Propietaria (Kroll), uso sujeto a su licencia: **no redistribuir** sin permiso |
| HashMyFiles | 2.50 | `Hashes\HashMyFiles\` | Motor de hash | Freeware NirSoft (redistribución con condiciones de su readme) |
| VBoxManage y librerías | 7.2.8 | `Virtualizacion\VirtualBox\` | VMs VirtualBox | GPLv3 / licencias de Oracle: verificar |
| vmrun / vmware-vdiskmanager (VDDK) | 25.0 / 26.0.0 | `Virtualizacion\VMware\` | VMs VMware | Propietaria (Broadcom/VMware): **no acreditada** |
| qemu-img | 9.2.0 | `Virtualizacion\QEMU\` | Conversión / lectura en caliente | GPLv2 |
| vm2dmp / vmsavedstatedumpprovider | — | `Volcados\Virtual\` | Estado guardado Hyper-V | Microsoft: verificar |
| adb (platform-tools) | — | `platform-tools\` | Android | Términos de Android SDK: verificar |
| 7-Zip (7zr) | 26.01 | `Utilidades\7zip\` | Empaquetado .7z | LGPL |
| Windows Terminal / OpenConsole | 1.24.11321.0 | `Terminal\` | Consola moderna (opcional) | MIT |
| Volatility 3 (fuentes) | develop | `volatility3-develop\` | Análisis posterior (no lo ejecuta el framework) | VSL |

Las versiones se contrastaron con los propios binarios durante la auditoría de la v3.1. La columna
«Redistribución» es orientativa y **no constituye asesoramiento legal**: antes de publicar un
paquete con binarios, revise la licencia vigente de cada fabricante.

## Firmas digitales (prueba T-14 de la auditoría)

Del árbol de herramientas: 184 binarios con firma Authenticode válida, 56 sin firma (dc3dd, dd,
ewf*, ftkimager, HashMyFiles, 7zr, vm2dmp…) y 1 con error de verificación (qemu-img: certificado
caducado en 2023). Una firma ausente no implica manipulación, pero por eso es esencial el
manifiesto SHA-256.

## Componentes incluidos pero no utilizados por el framework

- `vdiskmanager\bin\vstor2*.bat/.sys` (driver de montaje de VMware): **nunca se invoca**.
- `comae\*\Bin2Dmp, Dmp2Bin, Hibr2Bin, Z2Dmp, Dmp2Json`, `ewfexport` y `ewfinfo`: no se invocan.
  (`ewfverify` sí: desde la v3.1 verifica cada imagen E01.)
- `Comae.psm1`, `ComaeRespond.ps1`, `Get-KAPEUpdate.ps1`: no se invocan.

## Dónde descargarlas

Fuente oficial y licencia de cada una. Rutas relativas a `Windows/Sistema/herramientas/`.

| Herramienta | Ruta en el proyecto | Fuente oficial | Licencia | Notas |
|---|---|---|---|---|
| dc3dd | `Adquisicion/Discos/dc3dd/dc3dd.exe` + DLL de Cygwin (`cygwin1.dll`, `cygiconv-2.dll`, `cygintl-8.dll`, `cyggcc_s-seh-1.dll`) | https://sourceforge.net/projects/dc3dd/ | GPL-3.0 | Las DLL de Cygwin tienen su propia licencia. Los empaquetadores difieren entre "only" y "or later". |
| dd for Windows | `Adquisicion/Discos/dd/dd.exe` | http://www.chrysocome.net/dd | GPL-2.0 | Según el `Copying.txt` que la acompaña. |
| libewf (ewfacquire) | `Adquisicion/Discos/ewf/ewfacquire.exe` + `libewf.dll`, `zlib.dll` | https://github.com/libyal/libewf/releases | LGPL-3.0 o posterior | |
| FTK Imager (CLI) | `Adquisicion/Discos/ftk/ftkimager.exe` + sus DLL | https://www.exterro.com/digital-forensics-software/ftk-imager | Propietaria (Exterro) | No se ha podido confirmar si permite redistribuirla: descárgala de la fuente oficial y acepta su EULA. |
| HashMyFiles | `Hashes/HashMyFiles/hashmyfiles-x64/HashMyFiles.exe` y `Hashes/HashMyFiles/x32/HashMyFiles.exe` | https://www.nirsoft.net/utils/hash_my_files.html | Freeware (NirSoft) | Puede redistribuirse gratis y sin modificar, con todos sus archivos. Es el único motor de hash del framework. |
| Android SDK Platform-Tools | `platform-tools/adb.exe` + `AdbWinApi.dll`, `AdbWinUsbApi.dll` | https://developer.android.com/tools/releases/platform-tools | Términos del Android SDK | El paquete de Google se descarga aceptando sus términos; sus componentes de código abierto tienen licencias propias (Apache-2.0, entre otras). |
| Windows Terminal (opcional) | `Terminal/terminal-<versión>/OpenConsole.exe` | https://github.com/microsoft/terminal/releases | MIT | Solo para abrir el framework en una consola moderna. |
| KAPE | `Triaje/kape/kape.exe` + `Targets/`, `Modules/` | https://www.kroll.com/en/services/cyber/incident-response-recovery/kroll-artifact-parser-and-extractor-kape | EULA de Kroll | Gratis solo con restricciones. El EULA exige licencia Enterprise para uso comercial, profesional, en redes de terceros o en encargos remunerados. Revísalo antes de usarlo. |
| 7-Zip (`7zr.exe`) | `Utilidades/7zip/7zr.exe` | https://www.7-zip.org/download.html | GNU LGPL | Una redistribución binaria debe incluir la información de licencia de 7-Zip. |
| qemu-img | `Virtualizacion/QEMU/qemu-img.exe` + sus DLL | https://qemu.weilnetz.de/w64/ (compilaciones para Windows enlazadas desde qemu.org) | GPL-2.0 | |
| VirtualBox (opcional) | `Virtualizacion/VirtualBox/VBoxManage.exe` | https://www.virtualbox.org/wiki/Downloads | GPL-3.0 (paquete base, desde la 7.0) | El Extension Pack tiene otra licencia (PUEL) y el framework no lo usa. Se prefiere el VBoxManage instalado en el equipo. |
| VMware vmrun y vmware-vdiskmanager | `Virtualizacion/VMware/vmrun/vmrun.exe`, `Virtualizacion/VMware/vdiskmanager/bin/vmware-vdiskmanager.exe` | https://www.vmware.com/products/desktop-hypervisor/workstation-and-fusion | Propietaria (Broadcom) | Vienen con VMware Workstation, gratuito para uso personal y comercial desde noviembre de 2024. La descarga requiere una cuenta de Broadcom. Se prefiere la instalación del equipo. |
| Magnet DumpIt | `Volcados/RAM/comae/x64/DumpIt.exe` (también `x86/` y `ARM64/`) | https://www.magnetforensics.com/resources/magnet-dumpit-for-windows/ | EULA de Magnet Forensics (Magnet Free Tools) | No se ha podido confirmar si permite redistribuirla: descárgala de la fuente oficial. |
| WinPmem | `Volcados/RAM/winpmem/winpmem_mini_x64_rc2.exe` y `winpmem_mini_x86.exe` | https://github.com/Velocidex/WinPmem/releases | Apache-2.0 | |
| VmSavedStateDumpProvider | `Volcados/Virtual/vmsavedstate/vmsavedstatedumpprovider.dll` (x64) | https://developer.microsoft.com/windows/downloads/windows-sdk/ | Licencia del Windows SDK | Solo se puede redistribuir si figura en el REDIST.TXT del SDK, y no se ha comprobado. Si el SDK está instalado, el framework la encuentra en `Windows Kits\10\bin\<versión>\x64\`. |
| Volatility 3 (opcional) | `volatility3-develop/` | https://github.com/volatilityfoundation/volatility3 | Volatility Software License 1.0 | Solo para analizar después lo adquirido; el framework no lo ejecuta. |

Componentes de Windows que se usan y no se distribuyen: robocopy, los módulos de PowerShell
Hyper-V, Storage y SecureBoot, y WMI. Docker y Hyper-V se usan solo si están instalados.
