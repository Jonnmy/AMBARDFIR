# AMBARDFIR

![Licencia MIT](https://img.shields.io/badge/licencia-MIT-blue)
![Windows 10/11](https://img.shields.io/badge/Windows-10%20%7C%2011-0078D6)
![Linux bash 4+](https://img.shields.io/badge/Linux-bash%204%2B-FCC624)
![Idiomas](https://img.shields.io/badge/idioma-espa%C3%B1ol%20%7C%20english-lightgrey)

Framework de adquisición forense para **Windows** y **Linux**, de consola y en español o inglés.
Desde un solo menú se adquiere la RAM, los discos, archivos sueltos, máquinas virtuales,
contenedores y teléfonos Android. Cada paso queda registrado para la cadena de custodia
(ISO/IEC 27037, NIST SP 800-86, RFC 3227).

Es mi proyecto final de grado del Tecnólogo en Informática Forense del ITLA.

> AMBARDFIR no trae un motor de adquisición propio. Llama a herramientas que ya se usan en el
> área (DumpIt, dc3dd, ewfacquire, KAPE, AVML, UAC…). Lo que aporta es el **procedimiento**:
> el mismo orden, las mismas comprobaciones y el mismo registro en cualquier equipo.

Sitio del proyecto: https://euclides-angeles.pages.dev/ambar-forensics/

## Así se ve

Arranque en Linux (Debian 13 en WSL), recortado:

```text
=== VERIFICACIÓN DEL ENTORNO ===
  Sistema      Debian GNU/Linux 13 (trixie) - 6.18.58.1-microsoft-standard-WSL2 - x86_64
[i] Entorno WSL detectado: la RAM y los discos son los de la máquina virtual de WSL, no los de Windows.
  [ -- ] avml         no disponible
  [ OK ] dc3dd        /usr/bin/dc3dd (SISTEMA ANALIZADO)
  [ OK ] ewfacquire   /usr/bin/ewfacquire (SISTEMA ANALIZADO)
  ...
  Herramientas: 22 OK, 5 no disponibles (sus módulos lo dirán al usarlos)

==========================================================================
                            A M B A R D F I R
           Framework de Adquisición Forense  v3.1 - Linux
==========================================================================
1. Volcado de Memoria RAM
2. Triaje (UAC)
3. Adquisición (Discos/Particiones/Copia lógica/Cifrado)
4. Máquinas Virtuales (KVM/QEMU, VirtualBox, VMware)
5. Docker / Podman
6. Dispositivos Android (ADB)
7. Write Blocker (Bloqueo/Desbloqueo de Escritura)
8. Ver Registro de Comandos Ejecutados
9. Idioma / Language
0. Salir
  Orden de volatilidad: primero RAM (1), luego triaje (2), después discos (3).
  Bloquee la escritura (7) ANTES de imagenar un disco.
```

Al salir muestra el hash del último sello de los registros, que se anota en el
[formulario de cadena de custodia](docs/FORMULARIO_CADENA_CUSTODIA.md).

## Qué cuida

- **Integridad.** Hash SHA-256 de todo lo adquirido (o MD5/SHA-1, si el examinador lo elige). En
  Windows lo calcula HashMyFiles desde la carpeta del framework, no un programa del equipo
  analizado. Si no se puede calcular, se escribe el motivo.
- **Registro.** Cada comando externo va a `Forensic_Commands.log` con su versión, hora UTC,
  duración y código de salida real. Cada caso tiene su diario y el SHA-256 de las herramientas
  usadas.
- **Registros sellados.** Los diarios se sellan en cadena (`Forensic_Seals.jsonl`). Si alguien
  edita, trunca o borra una línea, el verificador lo detecta. Los sellos de Windows y de Linux
  tienen el mismo formato y cada sistema verifica los del otro.
- **CTRL+C.** Pulsarlo no mata una adquisición a medias: la herramienta sigue y se pregunta antes
  de abortar. Si se aborta, la evidencia queda marcada como incompleta.
- **Destino.** Avisa o bloquea (según el módulo) si se intenta guardar la evidencia en el mismo
  disco que se está analizando, y avisa si el origen tiene particiones montadas.

## Inicio rápido

**Windows** (como administrador):

```bat
Windows\AMBARDFIR.bat
```

**Linux** (cualquier distribución con bash 4+, coreutils y util-linux):

```bash
sudo bash Linux/ambardfir.sh
```

Antes hay que poner las herramientas de terceros en su carpeta (ver más abajo) y copiar el
proyecto a un **medio externo**, nunca al equipo analizado. La pantalla de arranque dice qué
encontró y qué falta. Si falta una herramienta, el framework arranca igual y solo ese módulo
deja de estar disponible.

Para verificar los sellos de un caso:

```bat
Windows\Verificar-Sellos.bat "F:\Evidencias\CASO-01\Logs"
```

```bash
bash Linux/verificar_sellos.sh /media/usb/Evidencias/CASO-01/Logs
```

Guías: [instalación](docs/INSTALACION.md) · [uso](docs/USO.md) · [requisitos](docs/REQUISITOS.md)
· [versión Linux](docs/LINUX.md)

## Módulos

| Menú | Qué adquiere | Windows | Linux |
|---|---|---|---|
| 1 | Memoria RAM | DumpIt, WinPmem | AVML, LiME |
| 2 | Triaje de artefactos | KAPE | UAC |
| 3 | Discos, particiones, copia lógica, cifrado | dc3dd, dd, ewfacquire, FTK Imager, robocopy | dc3dd, dcfldd, dd, ewfacquire, rsync/tar, cryptsetup |
| 4 | Máquinas virtuales | VMware, VirtualBox, Hyper-V, qemu-img | virsh (KVM), qemu-img, VBoxManage, copia verificada |
| 5 | Contenedores | docker | docker, podman |
| 6 | Android | adb | adb |
| 7 | Write blocker por software | `Set-Disk -IsReadOnly` | `blockdev --setro` |
| 8 / 9 | Registro de comandos, idioma | | |

## Cómo se probó

Las pruebas usaron siempre material de prueba (USB y discos virtuales de prueba, dispositivos
loop, una VM y contenedores creados para eso, el emulador de Android). Nunca discos ni evidencia
reales.

**Windows 11** (build 26300, PowerShell 5.1)
- `Pruebas\Test-Estatico.ps1` 5/5 y `Pruebas\Test-Funcional.ps1` 39/39. Las funcionales ejecutan
  las subrutinas tal cual están en el `.bat`.
- En real, con elevación: RAM (32 GB con DumpIt), un USB de 62 GB, bloqueo de escritura, E01,
  copia lógica, disco lleno, KAPE y discos virtuales.

**Linux** (WSL 2)
- Estáticas (8/8, con shellcheck), funcionales (32/32) y CTRL+C real desde un terminal (4/4) en
  **24 distribuciones**: Debian, Ubuntu 22.04 a 26.04, Kali, Arch, Fedora 44/45, openSUSE,
  SLES 15/16, AlmaLinux 8 a 10, Oracle Linux 7.9 a 9.5, Azure Linux, Rocky (CIQ) y eLxr.
- 104 pruebas reales en Debian 13: AVML y LiME, UAC, dc3dd/dcfldd/dd/E01, LUKS, una VM KVM,
  docker y podman, adb con el emulador, write blocker sobre un disco SCSI.
- Sellos cruzados Windows ↔ Linux: 7/7.

**Sin probar todavía:** en Windows, los módulos de VMs, Docker y Android, y CTRL+C. En Linux,
VBoxManage, un teléfono físico y Linux instalado en hardware físico.

Todo el detalle, con los defectos que encontraron las pruebas y cómo se corrigieron, está en
[docs/INFORME_PRUEBAS.md](docs/INFORME_PRUEBAS.md).

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Pruebas\Test-Funcional.ps1
```

```bash
bash Linux/Pruebas/test_funcional.sh
bash Linux/Pruebas/test_interrupcion.sh
```

## Herramientas de terceros

El repositorio solo trae código propio. Las herramientas de terceros hay que descargarlas de su
fuente oficial: varias no permiten redistribuirlas, y así cada uno acepta su licencia y usa la
versión vigente. `MANIFIESTO_HERRAMIENTAS_SHA256.txt` guarda el SHA-256 de las versiones con las
que se probó, y `Pruebas\Verificar-Herramientas.ps1` las compara.

En Linux, la lista está en [Linux/herramientas/README.md](Linux/herramientas/README.md).

<details>
<summary>Herramientas de Windows: ruta, fuente y licencia</summary>

Rutas relativas a `Windows/Sistema/herramientas/`.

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

Más detalle en [docs/HERRAMIENTAS_TERCEROS.md](docs/HERRAMIENTAS_TERCEROS.md).

</details>

## Dónde queda la evidencia

```
Evidencias/<CASO>/
  Caso.txt                  ficha del caso
  Logs/                     diario, registro de comandos y sellos del caso
  <EVIDENCIA>/              lo adquirido para ese elemento
Logs/                       registro global de la sesión
```

Por defecto se guarda dentro de la carpeta del proyecto (que debería estar en el medio externo).
En cada adquisición se puede elegir otro destino. `Evidencias/` y `Logs/` están en `.gitignore`:
una evidencia no debería acabar nunca en un repositorio.

<details>
<summary>Estructura del repositorio</summary>

```
Windows/
  AMBARDFIR.bat                          punto de entrada y todos los módulos
  Verificar-Sellos.bat                   verificador de los sellos (solo lectura)
  Sistema/lib/
    launch_noctrlc.ps1                   relanzador que aísla la consola de CTRL+C
    forensic_wrapper.ps1                 ejecuta cada herramienta y gestiona CTRL+C
    journal_seal.ps1                     sellado encadenado de los registros
    hv_savedstate_to_raw.ps1             estado guardado de Hyper-V a RAW
    console_font.ps1                     letra y tamaño de la consola
  Sistema/herramientas/Utilidades/
    Listar-DiscosVM.ps1                  discos virtuales por VM
    PreAdquisicion-Cifrado.ps1           detección de cifrado antes de adquirir
Linux/
  ambardfir.sh                           punto de entrada (bash 4+)
  verificar_sellos.sh                    verificador de sellos, compatible con Windows
  lib/                                   comun.sh, sello.sh, adquirir.sh
  modulos/                               ram, triaje, discos, vm, docker, adb, bloqueo
  Pruebas/                               estáticas, funcionales, CTRL+C y sellos cruzados
Pruebas/                                 pruebas de Windows
docs/                                    documentación, auditoría e informes de pruebas
MANIFIESTO_HERRAMIENTAS_SHA256.txt       SHA-256 de las herramientas probadas
```

</details>

## Limitaciones

Las más importantes (la lista completa está en [docs/LIMITACIONES.md](docs/LIMITACIONES.md) y
[docs/LINUX.md](docs/LINUX.md#5-limitaciones)):

- El write blocker por software no sustituye a uno por hardware. En Windows actúa cuando el disco
  ya está montado; en Linux hay que aplicarlo antes de montar.
- `dd` se detiene en el primer sector ilegible. Para discos dañados conviene dc3dd o ewfacquire.
- Un volcado de memoria en vivo no es atómico (*smear*). Queda declarado junto a la evidencia.
- En Windows, KAPE y la imagen de una partición comparan letras de unidad para saber si el destino
  está en el origen: otra partición del mismo disco físico no se detecta.
- El código de Windows tiene ramas para Windows 7/8.1 y PowerShell 2.0, pero no se han probado.

## Seguridad

No subas evidencias, volcados ni registros de casos. Si encuentras un problema de seguridad,
escríbeme a EuclidesJ.Angeles@protonmail.com en vez de abrir un issue público.

## Aviso

Es una herramienta académica. Lo que dice este repositorio se limita a lo que el código hace y a
lo que se probó. Valida el procedimiento en tu laboratorio antes de usarlo con evidencia real.

## Licencia

MIT ([LICENSE](LICENSE)), © 2026 Euclides Junior Ángeles Alcántara. Cubre solo el código propio;
cada herramienta de terceros tiene su propia licencia.

Historial de versiones en [CHANGELOG.md](CHANGELOG.md).
