<h1 align="center">
  <img src="docs/img/banner.svg" alt="AMBARDFIR. Adquisición forense para Windows y Linux" width="100%">
</h1>

<p align="center">
  <a href="CHANGELOG.md"><img src="https://img.shields.io/badge/versión-3.1.4-f5a623" alt="Versión 3.1.4"></a>
  <img src="https://img.shields.io/badge/Windows-PowerShell%205.1-3a3a3a" alt="Windows, PowerShell 5.1">
  <img src="https://img.shields.io/badge/Linux-Bash%204%2B-3a3a3a" alt="Linux, Bash 4 o posterior">
  <a href="LICENSE"><img src="https://img.shields.io/badge/licencia-MIT-3a3a3a" alt="Licencia MIT"></a>
</p>

<p align="center">
  <a href="#qué-hace">Qué hace</a> ·
  <a href="#requisitos">Requisitos</a> ·
  <a href="#preparación-y-uso">Uso</a> ·
  <a href="#pruebas">Pruebas</a> ·
  <a href="#limitaciones">Limitaciones</a> ·
  <a href="#documentación">Documentación</a>
</p>

AMBARDFIR es un menú de consola para hacer adquisiciones forenses en Windows y en Linux: memoria RAM,
discos, máquinas virtuales, contenedores y Android. Es mi proyecto final de la carrera de Informática Forense
del ITLA.

En una adquisición se usan varias herramientas (DumpIt, dc3dd, FTK Imager, KAPE…), cada una con su sintaxis
y sus registros, y después cuesta reconstruir qué se hizo y en qué orden. AMBARDFIR las lanza desde un solo
menú, comprueba el resultado, calcula los hashes y lo registra todo en un mismo sitio.

Versión actual: **v3.1.4** (26/12/2026). El programa muestra «v3.1» en toda la serie.

<p align="center">
  <img src="docs/img/menu-principal.png" alt="Menú principal de AMBARDFIR en Windows, con los módulos de RAM, triaje, discos, máquinas virtuales, Docker, Android y bloqueo de escritura" width="640">
</p>
<p align="center"><em>Menú principal en Windows 11. La advertencia sale porque se abrió sin administrador.</em></p>

## Qué hace

**Adquisición**

- Memoria RAM, triaje, discos y particiones, copia lógica de carpetas, máquinas virtuales, contenedores y Android.
- Antes de adquirir puede comprobar si hay volúmenes cifrados: BitLocker en Windows; LUKS, BitLocker, APFS y
  dm-crypt en Linux. En Windows, con `qemu-img`, también revisa discos virtuales e imágenes RAW.

**Integridad y registro**

- Al arrancar revisa las herramientas y los permisos, y pide caso, evidencia y examinador.
- Calcula el SHA-256, y MD5 o SHA-1 si se piden.
- Guarda el comando exacto, la versión de la herramienta si se puede obtener, la hora UTC y el código de salida real.
- Sella en cadena los registros de cada caso. Si alguien cambia una línea ya sellada o quita un sello intermedio,
  el verificador lo detecta. Los sellos hechos en Windows se pueden verificar en Linux y al revés.
- Al cerrar muestra el hash del último sello, para anotarlo en el
  [formulario de cadena de custodia](docs/FORMULARIO_CADENA_CUSTODIA.md).

**Protección**

- No deja guardar la imagen de un disco en ese mismo disco. En la RAM y la copia lógica avisa si el destino está
  en el volumen o disco analizado.
- No sobrescribe evidencia existente y marca como parcial lo que quedó incompleto.
- Si se pulsa CTRL+C, pregunta antes de cortar.
- Puede bloquear la escritura de un disco por software. No sustituye a un bloqueador físico.

### Herramientas que usa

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

### Una adquisición y su verificación

Copia lógica de una carpeta con cinco archivos inventados. AMBARDFIR calcula el SHA-256 de cada uno en el origen,
copia y compara:

<p align="center">
  <img src="docs/img/copia-logica.png" alt="Resultado de una copia lógica: 5 de 5 archivos con el mismo SHA-256 y tamaño, y registros sellados" width="820">
</p>

El verificador de sellos sobre ese caso, y después sobre una copia en la que se cambió una palabra del registro
de comandos:

<p align="center">
  <img src="docs/img/verificar-sellos.png" alt="Verificar-Sellos.bat da RESULTADO: CORRECTO en el caso original y 4 incidencias en la copia modificada" width="820">
</p>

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

### Windows

Pide permisos de administrador al abrirse:

```bat
Windows\AMBARDFIR.bat
```

### Linux

```bash
sudo bash Linux/ambardfir.sh
```

### Después de adquirir

Si falta una herramienta de adquisición, AMBARDFIR arranca igual y lo indica en la revisión inicial o al usar el
módulo. La evidencia y los registros quedan en `Evidencias/<caso>/`.

Para comprobar los registros de un caso, en Windows:

```bat
Windows\Verificar-Sellos.bat "E:\AMBARDFIR\Evidencias\CASO-01\Logs"
```

Y en Linux:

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

**Automáticas**, con la v3.1.4:

| | Windows 11 | Linux en WSL 2 |
|---|---|---|
| Estáticas | 7 de 7 | 8 de 8 en Debian; 7 de 7 en las otras cuatro, sin shellcheck |
| Funcionales | 85 de 85 | 71 de 71 en cada distribución |
| CTRL+C desde un terminal | Hecho aparte, con robocopy y Docker | 5 de 5 en cada distribución |

Las distribuciones son Debian 13, Ubuntu 24.04, Oracle Linux 7.9, Fedora 45 y Arch. Tres de las 85 pruebas de
Windows necesitan `qemu-img`, que no viene en el repositorio: sin él se ejecutan 82 y las otras tres constan como
no ejecutadas. La verificación de sellos entre los dos sistemas pasa 10 de 10.

**Adquisiciones reales**, siempre sobre objetivos de prueba y no todas repetidas en cada versión:

| Entorno | Qué se adquirió |
|---|---|
| Windows 11 en un equipo físico | RAM, un USB y discos virtuales |
| Virtualización sobre ese Windows | VMs de VMware, VirtualBox y Hyper-V, contenedores de Docker Desktop y el emulador de Android |
| Linux en WSL 2 | Discos de prueba en las cinco distribuciones; Docker, Podman, KVM, LUKS y el emulador de Android en Debian |

WSL 2 es una máquina virtual: esas pruebas no equivalen a Linux instalado en un equipo físico. Tampoco cubren todas
las combinaciones de sistema, herramienta y versión. Qué se hizo en cada caso, con sus fallos, está en
[INFORME_PRUEBAS](docs/INFORME_PRUEBAS.md). Para repetir las automáticas:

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

## Documentación

**Guías de uso**

- [Instalación en Windows](docs/INSTALACION.md)
- [Uso en Windows](docs/USO.md)
- [Instalación y uso en Linux](docs/LINUX.md)
- [Formulario de cadena de custodia](docs/FORMULARIO_CADENA_CUSTODIA.md)

**Documentación técnica**

- [Requisitos](docs/REQUISITOS.md) por versión de Windows
- [Herramientas de terceros](docs/HERRAMIENTAS_TERCEROS.md): de dónde salen y qué licencia tienen
- [Limitaciones](docs/LIMITACIONES.md)
- [Informe final](docs/INFORME_FINAL.md): cómo está hecho y qué se corrigió desde la v3.0
- [Referencias](docs/REFERENCIAS.md): guías y normas consultadas

**Pruebas y cambios**

- [Informe de pruebas](docs/INFORME_PRUEBAS.md) y [resultados guardados](Pruebas/resultados)
- [Informe de auditoría](docs/INFORME_AUDITORIA.md): hallazgos de las revisiones del código
- [Cambios de cada versión](CHANGELOG.md)

## Licencia y contacto

© 2026 Euclides Junior Ángeles Alcántara. El código es [MIT](LICENSE); las herramientas de terceros tienen
sus propias licencias.

Web: [euclides-angeles.pages.dev/ambar-forensics](https://euclides-angeles.pages.dev/ambar-forensics/).
Para avisar de un fallo de seguridad, escribe a EuclidesJ.Angeles@protonmail.com antes de abrir un issue. No
subas evidencias ni registros de casos reales.
