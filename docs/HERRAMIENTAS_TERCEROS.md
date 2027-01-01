# Herramientas de terceros (Windows)

AMBARDFIR ejecuta estas herramientas, pero no las incluye: cada una es de su autor o fabricante y varias no se
pueden redistribuir. Hay que descargarlas de su fuente oficial y aceptar su licencia. Las de Linux están en
[Linux/herramientas/README.md](../Linux/herramientas/README.md).

## Dónde va cada una

Rutas relativas a `Windows\Sistema\herramientas\`. La versión es la usada en las pruebas; «—» indica que el
binario no la declara o no quedó anotada.

| Herramienta | Versión | Ruta | Para qué |
|---|---|---|---|
| [dc3dd](https://sourceforge.net/projects/dc3dd/) | 7.2.646 | `Adquisicion\Discos\dc3dd\dc3dd.exe` y las DLL de Cygwin | Imagen de disco con hash |
| [dd for Windows](http://www.chrysocome.net/dd) | — | `Adquisicion\Discos\dd\dd.exe` | Imagen de disco |
| [libewf](https://github.com/libyal/libewf/releases) | 20230405 | `Adquisicion\Discos\ewf\ewfacquire.exe`, `ewfverify.exe` y sus DLL | Imagen E01 y su verificación |
| [FTK Imager CLI](https://www.exterro.com/digital-forensics-software/ftk-imager) | 3.1.1 | `Adquisicion\Discos\ftk\ftkimager.exe` y sus DLL | Imagen E01 o RAW |
| [DumpIt](https://www.magnetforensics.com/resources/magnet-dumpit-for-windows/) | 3.1.0 | `Volcados\RAM\comae\x64\DumpIt.exe` (también `x86\` y `ARM64\`) | Volcado de RAM |
| [WinPmem](https://github.com/Velocidex/WinPmem/releases) | mini rc2 | `Volcados\RAM\winpmem\winpmem_mini_x64_rc2.exe` y `winpmem_mini_x86.exe` | Volcado de RAM |
| [KAPE](https://www.kroll.com/en/services/cyber/incident-response-recovery/kroll-artifact-parser-and-extractor-kape) | 1.3.0.2 | `Triaje\kape\kape.exe`, `Targets\` y `Modules\` | Triaje |
| [HashMyFiles](https://www.nirsoft.net/utils/hash_my_files.html) | 2.50 | `Hashes\HashMyFiles\hashmyfiles-x64\HashMyFiles.exe` y `Hashes\HashMyFiles\x32\HashMyFiles.exe` | Hash de la evidencia |
| [VirtualBox](https://www.virtualbox.org/wiki/Downloads) | 7.2.8 | `Virtualizacion\VirtualBox\VBoxManage.exe` | VMs de VirtualBox, si no está instalado |
| [VMware](https://www.vmware.com/products/desktop-hypervisor/workstation-and-fusion) | 25.0 y 26.0.0 | `Virtualizacion\VMware\vmrun\vmrun.exe` y `Virtualizacion\VMware\vdiskmanager\bin\vmware-vdiskmanager.exe` | VMs de VMware. Si no están aquí, se usan los instalados |
| [qemu-img](https://qemu.weilnetz.de/w64/) | 9.2.0 | `Virtualizacion\QEMU\qemu-img.exe` y sus DLL | Conversión de discos virtuales |
| [VmSavedStateDumpProvider](https://developer.microsoft.com/windows/downloads/windows-sdk/) | 10.0.22621.2428 | `Volcados\Virtual\vmsavedstate\vmsavedstatedumpprovider.dll` | Memoria de una VM de Hyper-V. Si no está aquí, se busca en el SDK de Windows instalado |
| [Platform-Tools](https://developer.android.com/tools/releases/platform-tools) | 37.0.0 | `platform-tools\adb.exe` y sus DLL | Android |
| [7-Zip](https://www.7-zip.org/download.html) | 26.01 | `Utilidades\7zip\7zr.exe` | Empaquetado `.7z` |
| [Windows Terminal](https://github.com/microsoft/terminal/releases) | 1.24.11321.0 | `Terminal\terminal-<versión>\OpenConsole.exe` | Consola moderna (opcional) |

HashMyFiles calcula el hash de la evidencia y hace falta siempre. Los hashes que se comparan con el origen (copia
lógica y relectura del disco) los calcula `source_hash.ps1`, que es parte de AMBARDFIR.

De Windows se usan robocopy, WMI y los módulos de PowerShell Storage e Hyper-V. Docker e Hyper-V solo se
usan si están instalados.

## Licencias

La [licencia MIT](../LICENSE) de AMBARDFIR cubre solo su propio código. No da ningún derecho sobre las herramientas de
terceros, que no forman parte del repositorio y se rigen por sus licencias.

Resumen orientativo, no es asesoramiento legal. Antes de redistribuir algo, comprueba la licencia vigente.

- **GPL o LGPL:** dc3dd (las DLL de Cygwin tienen la suya), dd, libewf, qemu-img, 7-Zip y el paquete base de
  VirtualBox (GPL-3.0 desde la 7.0; el Extension Pack no se usa).
- **MIT:** Windows Terminal. **Apache-2.0:** WinPmem.
- **HashMyFiles:** gratuita; se puede redistribuir sin modificar y con todos sus archivos.
- **KAPE:** no se puede redistribuir sin permiso. Su EULA exige licencia Enterprise para uso comercial, profesional,
  en redes de terceros o en encargos remunerados.
- **FTK Imager, DumpIt y VMware:** propietarias. No se ha podido confirmar que permitan redistribuirlas. La descarga
  de VMware requiere una cuenta de Broadcom.
- **Platform-Tools y SDK de Windows:** se descargan aceptando los términos de Google y de Microsoft.

## Comprobar las versiones

[`MANIFIESTO_HERRAMIENTAS_SHA256.txt`](../Pruebas/MANIFIESTO_HERRAMIENTAS_SHA256.txt) contiene el SHA-256 de los 2 584
archivos de la carpeta de herramientas usada en las pruebas (15/11/2026). `Pruebas\Verificar-Herramientas.ps1` los
compara con los tuyos; el comando está en [INSTALACION.md](INSTALACION.md#3-poner-las-herramientas). Que no coincidan significa que tienes otra versión o que falta algún archivo. Esa carpeta tenía
también programas que AMBARDFIR no ejecuta: Volatility 3 (`volatility3-develop\`, 1 134 archivos del manifiesto),
vm2dmp y otras utilidades de libewf, DumpIt y VMware. Pueden faltar.

De los binarios de esa carpeta, 184 tenían firma digital válida, 56 no tenían firma (dc3dd, dd, libewf, FTK Imager,
HashMyFiles y 7zr, entre otros) y uno, qemu-img, tenía el certificado caducado. Que falte la firma no implica
manipulación, pero en esos casos el hash es la única comprobación posible.
