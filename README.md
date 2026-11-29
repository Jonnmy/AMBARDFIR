# AMBARDFIR

**Ámbar** es un framework de adquisición forense para Windows (batch y PowerShell) y, desde v3.1, también para Linux (bash), con
interfaz de consola bilingüe (español / inglés). Reúne en un solo menú la adquisición de memoria,
discos, archivos, máquinas virtuales, contenedores y dispositivos Android, y documenta cada paso
para la cadena de custodia (ISO/IEC 27037, NIST SP 800-86, RFC 3227).

Proyecto final de grado — Tecnólogo en Informática Forense (ITLA). Autor: Euclides Junior Ángeles
Alcántara. Versión **3.1** (auditoría integral, pruebas reales y fusión con las correcciones del
autor; ver [CHANGELOG.md](CHANGELOG.md)).

- Sitio del proyecto: https://euclides-angeles.pages.dev/ambar-forensics/
- Documentación técnica completa: https://euclides-angeles.pages.dev/ambar-forensics/Documentacion_Tecnica.es

AMBARDFIR **no** implementa un motor de adquisición propio: invoca herramientas forenses de
terceros. Su aporte es el **procedimiento**: el mismo flujo, las mismas comprobaciones y el mismo
registro sea cual sea la plataforma.

## Qué hace

| Menú | Módulo | Herramientas que usa | Estado en las pruebas de v3.1 |
|---|---|---|---|
| 1 | Volcado de RAM del equipo | DumpIt, WinPmem | Probado en real (32 GB con DumpIt) |
| 2 | Triaje de artefactos | KAPE | Probado en real; KAPE 1.3.0.2 no copia nada en Windows 11 build 26300 y el framework lo declara FALLIDO |
| 3 | Discos físicos, particiones lógicas, copia lógica y evaluación previa de cifrado | dc3dd, dd, ewfacquire, FTK Imager, robocopy, qemu-img | Probado en real (USB de 62 GB y discos virtuales: dc3dd, E01, copia lógica, disco lleno) |
| 4 | Máquinas virtuales: VMware, VirtualBox, Hyper-V y conversión QEMU | vmrun, vmware-vdiskmanager, VBoxManage, cmdlets de Hyper-V, qemu-img | Sin probar en real (no hay hipervisores en el equipo de pruebas) |
| 5 | Contenedores Docker | docker, 7zr | Sin probar en real en v3.1 |
| 6 | Android por ADB | adb, 7zr | Sin probar en real |
| 7 | Write blocker por software | `Set-Disk -IsReadOnly` | Probado en real (USB de prueba: bloqueo y desbloqueo) |
| 8 | Registro de comandos ejecutados | — | Probado |
| 9 | Idioma de la interfaz | — | Probado |

En todos los módulos:

- **Integridad:** el hash SHA-256 (o MD5 / SHA1, a elección del operador) lo calcula HashMyFiles,
  instalado dentro de la carpeta del framework. No se usa ningún hasher del equipo analizado. Si no
  se puede calcular, queda escrito el motivo.
- **Cadena de custodia:** cada comando externo queda en `Forensic_Commands.log`, con su versión,
  hora UTC, duración y código de salida. Cada caso tiene su diario y su inventario de herramientas
  (`Herramientas_SHA256.txt`).
- **Sellado de los registros (v3.1):** los diarios se sellan en cadena en `Forensic_Seals.jsonl`;
  `Windows\Verificar-Sellos.bat` comprueba después que no se han modificado.
- **Protección contra interrupciones:** un `CTRL+C` no mata una adquisición en curso. La congela y
  pregunta antes de abortar.

## Versión para Linux (v3.1)

`Linux/ambardfir.sh` es la versión para Linux. Tiene los mismos menús, el mismo procedimiento y las mismas garantías, con las herramientas equivalentes de Linux:

| Menú | Linux | Herramientas |
|---|---|---|
| 1 | Volcado de RAM | AVML (sin módulo de kernel) o LiME |
| 2 | Triaje | UAC (Unix-like Artifacts Collector) |
| 3 | Imagen física, copia lógica, cifrado | dc3dd, dcfldd, dd, ewfacquire/ewfverify; rsync o tar; blkid/cryptsetup |
| 4 | Máquinas virtuales | virsh (KVM/QEMU), qemu-img, VBoxManage; copia verificada para VMware/Hyper-V |
| 5 | Contenedores | docker o podman |
| 6 | Android | adb |
| 7 | Write blocker por software | `blockdev --setro`, verificado con `--getro` |

Funciona en cualquier distribución con bash 4+, coreutils y util-linux, y no depende de ningún gestor de paquetes. Los sellos de los registros usan **el mismo formato** que la versión de Windows: los de una se verifican con la otra (`Linux/verificar_sellos.sh` ↔ `Windows\Verificar-Sellos.bat`, con remapeo de rutas).

```bash
sudo bash Linux/ambardfir.sh
bash Linux/verificar_sellos.sh <carpeta Logs> [PREFIJO_ANTIGUO=PREFIJO_NUEVO]
```

Instalación, uso, pruebas y limitaciones: [docs/LINUX.md](docs/LINUX.md). Herramientas: [Linux/herramientas/README.md](Linux/herramientas/README.md).

## Requisitos

- Windows 10 u 11, x64, probado en Windows 11 Pro build 26300 con PowerShell 5.1. El código tiene
  ramas para Windows 7/8.1 y PowerShell 2.0, pero esa compatibilidad **no está probada**. En ARM64
  solo el volcado de RAM con DumpIt tiene binario nativo.
- Algunas funciones piden más: el write blocker y la detección de discos usan el módulo Storage
  (Windows 8 o posterior), y Hyper-V usa su propio módulo.
- Permisos de administrador. El script pide elevación al arrancar; sin ella avisa y limita lo que
  ofrece.
- Opcional, según el módulo: Docker Desktop, VMware Workstation, VirtualBox o el rol Hyper-V
  instalados en el equipo.

Detalle en [docs/REQUISITOS.md](docs/REQUISITOS.md).

## Instalación

1. Descarga este repositorio (botón **Code → Download ZIP**, o `git clone`).
2. Consigue las herramientas de terceros de sus fuentes oficiales (tabla de abajo) y colócalas en
   `Windows/Sistema/herramientas/`, en la ruta indicada para cada una. Los nombres de carpeta
   importan: el framework las busca ahí. `MANIFIESTO_HERRAMIENTAS_SHA256.txt` recoge el SHA-256 de
   las versiones probadas y `Pruebas\Verificar-Herramientas.ps1` compara contra él.
3. Copia la carpeta a un **medio externo** (no al equipo analizado), en una ruta corta y **sin `!`**.
4. Ejecuta `Windows\AMBARDFIR.bat`. La pantalla de verificación del arranque muestra qué
   herramientas encontró y cuáles faltan. Si falta alguna, el framework arranca igual y solo deja
   de ofrecer el módulo que la necesita.

Detalle en [docs/INSTALACION.md](docs/INSTALACION.md).

## Uso

Al arrancar se elige el idioma y se introducen el caso, la evidencia y el examinador. Por defecto
la evidencia se guarda dentro de la carpeta del proyecto:

```
Evidencias/<CASO>/
  Caso.txt                  ficha del caso
  Logs/                     diario, registro de comandos y sellos del caso
  <EVIDENCIA>/              lo adquirido para ese elemento
Logs/                       registro global de la sesión
```

En cada adquisición se puede elegir otro destino; lo recomendable es un disco externo distinto del
que se analiza. El framework bloquea o avisa (según el módulo) si el destino está en el volumen de
origen. `Evidencias/` y `Logs/` están excluidas en `.gitignore`: una evidencia no debe acabar nunca
en un repositorio.

Al terminar, anota en el formulario de custodia el hash del último sello que muestra la pantalla y
verifica con `Windows\Verificar-Sellos.bat "<carpeta Logs del caso>"`. Detalle en
[docs/USO.md](docs/USO.md).

## Estructura del repositorio

```
Windows/
  AMBARDFIR.bat                          punto de entrada y todos los módulos
  Verificar-Sellos.bat                   verificador de los sellos encadenados (solo lectura)
  Sistema/
    lib/
      launch_noctrlc.ps1                 relanzador que aísla la consola de CTRL+C
      forensic_wrapper.ps1               ejecuta cada herramienta y gestiona CTRL+C
      journal_seal.ps1                   sellado encadenado (Seal / Verify) de los registros
      hv_savedstate_to_raw.ps1           convierte un estado guardado de Hyper-V a RAW
      console_font.ps1                   tamaño de letra y maximizado de la consola
    herramientas/
      Utilidades/
        Listar-DiscosVM.ps1              inventario de discos virtuales por VM
        PreAdquisicion-Cifrado.ps1       detección de cifrado antes de adquirir
      (resto de carpetas)                herramientas de terceros, NO incluidas
Linux/
  ambardfir.sh                           versión para Linux (cualquier distribución, bash 4+)
  verificar_sellos.sh                    verificador de sellos (compatible con los de Windows)
  lib/                                   comun.sh, sello.sh, adquirir.sh
  modulos/                               ram, triaje, discos, vm, docker, adb, bloqueo
  herramientas/README.md                 herramientas de terceros (NO incluidas)
  Pruebas/                               test_estatico.sh, test_funcional.sh, Test-SellosCruzados.ps1
Pruebas/                                 pruebas estáticas y funcionales reproducibles
docs/                                    documentación, informes de auditoría y de pruebas
CHANGELOG.md                             registro de cambios
MANIFIESTO_HERRAMIENTAS_SHA256.txt       SHA-256 de las herramientas de terceros probadas
```

## Herramientas de terceros

Este repositorio contiene solo código propio. Las herramientas de terceros no se incluyen. Algunas
tienen licencias que no permiten redistribuirlas; para otras no se ha podido confirmar si se
permite. Además, así cada usuario obtiene la versión vigente desde la fuente oficial y acepta él
mismo la licencia correspondiente. Versiones probadas y detalle en
[docs/HERRAMIENTAS_TERCEROS.md](docs/HERRAMIENTAS_TERCEROS.md).

Todas las rutas son relativas a `Windows/Sistema/herramientas/`.

| Herramienta | Ruta en el proyecto | Fuente oficial | Licencia | Restricciones y notas |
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

## Limitaciones conocidas

Lista completa en [docs/LIMITACIONES.md](docs/LIMITACIONES.md). Las principales:

- El write blocker por software (`Set-Disk -IsReadOnly`) actúa cuando Windows ya montó el disco.
  No sustituye a un bloqueador por hardware.
- `dd` no lleva `conv=noerror,sync`: ante un sector ilegible se detiene. Para discos dañados usa
  dc3dd o ewfacquire.
- Un volcado de memoria de una VM en marcha es inconsistente por construcción (*smear*), y la
  conversión de Hyper-V a RAW lee la memoria como un bloque contiguo. Las dos cosas quedan
  declaradas junto a la evidencia.
- En KAPE y en la imagen de una partición lógica, la comprobación de que el destino no está en el
  origen compara letras de unidad: no detecta otra partición del mismo disco físico.
- Los `for /f` de cmd abren un `cmd` interno sin `/d`, así que el `AutoRun` del registro aún puede
  ejecutarse ahí. No se puede evitar desde un script.
- Los módulos de máquinas virtuales, Docker y Android no se han probado en real en v3.1.

## Validación

- `Pruebas\Test-Estatico.ps1`: etiquetas y saltos del `.bat`, finales de línea CRLF, sintaxis de
  todos los `.ps1`, interpolaciones sin escapar y construcciones de PowerShell 3.0+ donde se declara
  2.0.
- `Pruebas\Test-Funcional.ps1`: 39 pruebas en un directorio temporal, sin elevación ni discos, que
  ejecutan las subrutinas **literales** del `.bat` (saneado de nombres, protección contra
  sobrescritura, destino en el origen, espacio libre, veredictos de KAPE y E01, sellado…).
- Pruebas reales con elevación en el equipo del autor (RAM, USB, bloqueo de escritura, E01, copia
  lógica, KAPE y discos virtuales), descritas en [docs/INFORME_PRUEBAS.md](docs/INFORME_PRUEBAS.md) §5.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Pruebas\Test-Estatico.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\Pruebas\Test-Funcional.ps1
```

## Seguridad

- No subas evidencias, volcados ni registros de casos. `.gitignore` excluye `Evidencias/`,
  `Logs/` y los registros que generan las herramientas.
- Si encuentras un problema de seguridad, escribe a EuclidesJ.Angeles@protonmail.com en lugar de
  abrir un issue público.

## Advertencia

Herramienta académica. Las afirmaciones de este repositorio se limitan a lo que el código
implementa y a lo que se probó. Valida el procedimiento en tu laboratorio antes de usarlo sobre
evidencia real.

## Licencia

El código de este repositorio se publica bajo licencia MIT (ver [LICENSE](LICENSE)), © 2026
Euclides Junior Ángeles Alcántara. La licencia cubre solo el código propio. Cada herramienta de
terceros se rige por la suya, indicada en la tabla anterior.
