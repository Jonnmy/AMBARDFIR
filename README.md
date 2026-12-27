# AMBARDFIR

<p align="center">
  <img src="docs/img/banner.svg" alt="AMBARDFIR: adquisición forense para Windows y Linux" width="100%">
</p>

AMBARDFIR es un menú de consola para hacer adquisiciones forenses en Windows y en Linux: memoria RAM,
discos, máquinas virtuales, contenedores y Android. Es mi proyecto final del Tecnólogo en Informática
Forense del ITLA.

En una adquisición se usan varias herramientas (DumpIt, dc3dd, FTK Imager, KAPE…), cada una con su sintaxis
y sus registros, y después cuesta reconstruir qué se hizo y en qué orden. AMBARDFIR las lanza desde un solo
menú, comprueba el resultado, calcula los hashes y lo registra todo en un mismo sitio.

Versión actual: **v3.1.4** (26/12/2026). El programa muestra «v3.1» en toda la serie.

<p align="center">
  <img src="docs/img/terminal.svg" alt="Arranque de AMBARDFIR en Debian 13: revisión de herramientas y menú principal" width="760">
</p>
<p align="center"><sub>Arranque de la versión para Linux en Debian 13 (WSL 2).</sub></p>

## Qué hace

Al arrancar revisa las herramientas y los permisos, y pide caso, evidencia y examinador. Durante una
adquisición:

- bloquea guardar la imagen de un disco en ese mismo disco; en la RAM y la copia lógica avisa si el destino está en
  el volumen o disco analizado;
- no sobrescribe evidencia existente;
- guarda el comando exacto, la versión de la herramienta si se puede obtener, la hora UTC y el código de salida real;
- calcula el SHA-256, y MD5 o SHA-1 si se piden;
- marca como parcial lo que quedó incompleto;
- pregunta antes de cortar si se pulsa CTRL+C.

Los registros de cada caso se sellan en cadena. Si alguien cambia una línea ya sellada o quita un sello
intermedio, el verificador lo detecta. Al cerrar se muestra el hash del último sello, para anotarlo en el
[formulario de cadena de custodia](docs/FORMULARIO_CADENA_CUSTODIA.md). Los sellos hechos en Windows se
pueden verificar en Linux y al revés.

| Módulo | Windows | Linux |
|---|---|---|
| Memoria RAM | DumpIt, WinPmem | AVML, LiME |
| Triaje | KAPE | UAC |
| Discos y particiones | dc3dd, dd, ewfacquire, FTK Imager | dc3dd, dcfldd, dd, ewfacquire |
| Copia lógica | robocopy | rsync o tar |
| Máquinas virtuales | VMware, VirtualBox, Hyper-V, qemu-img | KVM/QEMU (virsh), qemu-img, VBoxManage |
| Contenedores | Docker | Docker, Podman |
| Android | adb | adb |
| Bloqueo de escritura por software | `Set-Disk -IsReadOnly` | `blockdev --setro` |

Antes de adquirir se puede comprobar si hay volúmenes cifrados: BitLocker en Windows; LUKS, BitLocker, APFS y
dm-crypt en Linux. En Windows, con `qemu-img`, también se revisan discos virtuales e imágenes RAW.

## Requisitos

- **Windows:** probado en Windows 11 con PowerShell 5.1.
- **Linux:** bash 4 o posterior, util-linux y las utilidades GNU. BusyBox no basta.
- Permisos de administrador o de root para la RAM, los discos, el triaje y el bloqueo de escritura. En Windows,
  también para Hyper-V; en Linux, para las máquinas virtuales y los contenedores.
- Las herramientas de terceros de los módulos que se vayan a usar. **No están en el repositorio**, porque
  varias no se pueden redistribuir. En [HERRAMIENTAS_TERCEROS](docs/HERRAMIENTAS_TERCEROS.md) (Windows) y
  [Linux/herramientas](Linux/herramientas/README.md) está de dónde descargarlas y dónde ponerlas. En Windows,
  HashMyFiles hace falta siempre: sin él no se calculan los hashes.

El detalle por versión de sistema está en [REQUISITOS](docs/REQUISITOS.md).

## Preparación y uso

AMBARDFIR no se instala. Copia la carpeta a un disco externo, en una ruta corta y sin `!`, `%` ni `^`, y pon
las herramientas en su sitio. No la copies al equipo que vas a analizar.

En Windows (pide permisos de administrador):

```bat
Windows\AMBARDFIR.bat
```

En Linux:

```bash
sudo bash Linux/ambardfir.sh
```

Si falta una herramienta de adquisición, AMBARDFIR arranca igual y lo indica en la revisión inicial o al usar el
módulo. La evidencia y los registros quedan en
`Evidencias/<caso>/`.

Para comprobar después los registros de un caso:

```bat
Windows\Verificar-Sellos.bat "E:\AMBARDFIR\Evidencias\CASO-01\Logs"
```

```bash
bash Linux/verificar_sellos.sh /media/usb/AMBARDFIR/Evidencias/CASO-01/Logs
```

Guías completas: [INSTALACION](docs/INSTALACION.md) y [USO](docs/USO.md) para Windows, y
[LINUX](docs/LINUX.md).

## Estructura

```
Windows/     AMBARDFIR.bat, el verificador de sellos y los scripts de PowerShell
Linux/       ambardfir.sh, sus módulos, el verificador de sellos y sus pruebas
Pruebas/     pruebas de Windows y resultados guardados de las dos versiones
docs/        guías, limitaciones, informes y formulario de custodia
```

## Pruebas

| | Windows 11 | Linux (WSL 2) |
|---|---|---|
| Estáticas | 7 de 7 | 8 de 8 en Debian; 7 de 7 en las otras cuatro (sin shellcheck) |
| Funcionales | 85 de 85 con las herramientas instaladas | 71 de 71 |
| CTRL+C real | con robocopy y Docker, en las pruebas reales | 5 de 5 |
| Dónde | un equipo | Debian 13, Ubuntu 24.04, Oracle Linux 7.9, Fedora 45 y Arch |

Tres de las 85 pruebas de Windows necesitan `qemu-img`, que no viene en el repositorio: sin él se ejecutan 82
y las otras tres constan como no ejecutadas.

Además de esas pruebas automáticas hay adquisiciones reales, siempre sobre objetivos de prueba:

- **Windows:** RAM, un USB, discos virtuales, VMware, VirtualBox, Hyper-V, Docker Desktop y el emulador de Android.
- **Linux:** discos de prueba en las cinco distribuciones, y Docker, Podman, KVM, LUKS y el emulador de
  Android en Debian.

No cubren todas las combinaciones de sistema, herramienta y versión. Qué se hizo en cada caso, con sus
fallos, está en [INFORME_PRUEBAS](docs/INFORME_PRUEBAS.md). Para repetirlas:

```bat
powershell -NoProfile -ExecutionPolicy Bypass -File Pruebas\Test-Estatico.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File Pruebas\Test-Funcional.ps1
```

```bash
bash Linux/Pruebas/test_estatico.sh
bash Linux/Pruebas/test_funcional.sh
bash Linux/Pruebas/test_interrupcion.sh
```

## Limitaciones

Sin probar:

- un teléfono Android físico;
- Linux instalado en un equipo físico (todo se hizo en WSL);
- un disco físico conectado a una VM de Hyper-V;
- las versiones posteriores a la v3.1 en 19 de las 24 distribuciones en las que se probó aquella;
- la RAM y el triaje de Linux con esas versiones (se probaron con la v3.1);
- en Windows, la imagen de una partición sin ser administrador.

Conviene saber antes de usarlo:

- El bloqueo de escritura es por software y no sustituye a un bloqueador físico.
- Un volcado de RAM de un equipo encendido nunca es una copia exacta de un instante.
- El SHA-256 acredita que la copia coincide con el origen en las imágenes de disco verificadas y en la copia
  lógica. En la RAM, los contenedores y Android solo acredita que el archivo no cambió después de calcularlo.
- KAPE 1.3.0.2 no copió ningún archivo en el Windows 11 de las pruebas; AMBARDFIR lo marcó como fallido.
- VirtualBox reescribe la configuración de la VM original al copiar su disco. AMBARDFIR lo mide y lo registra.
- El log de robocopy puede mostrar mal la `ñ`. Las listas de hashes sí conservan los nombres.
- Quien controle todos los archivos podría rehacer la cadena de sellos entera: el último hash hay que
  anotarlo fuera del equipo.

AMBARDFIR no declara cumplir ninguna norma ISO ni UNE. Las referencias a esas normas no se han contrastado con
sus textos oficiales. La lista completa está en [LIMITACIONES](docs/LIMITACIONES.md).

## Más documentación

- [INFORME_FINAL](docs/INFORME_FINAL.md): cómo está hecho y qué se corrigió desde la v3.0
- [INFORME_AUDITORIA](docs/INFORME_AUDITORIA.md): hallazgos de las revisiones del código
- [REFERENCIAS](docs/REFERENCIAS.md): guías y normas consultadas
- [CHANGELOG](CHANGELOG.md): cambios de cada versión

## Licencia y contacto

© 2026 Euclides Junior Ángeles Alcántara. El código es [MIT](LICENSE); las herramientas de terceros tienen
sus propias licencias.

Web: [euclides-angeles.pages.dev/ambar-forensics](https://euclides-angeles.pages.dev/ambar-forensics/).
Para avisar de un fallo de seguridad, escribe a EuclidesJ.Angeles@protonmail.com antes de abrir un issue. No
subas evidencias ni registros de casos reales.
