<h1 align="center">
  <img src="docs/img/banner.svg" alt="AMBARDFIR, adquisición forense para Windows y Linux" width="100%">
</h1>

<p align="center">
  <a href="CHANGELOG.md"><img src="https://img.shields.io/badge/versión-3.1.5-b06a12?style=flat-square&labelColor=120d07" alt="Versión 3.1.5"></a>
  <a href="docs/REQUISITOS.md"><img src="https://img.shields.io/badge/Windows_11-PowerShell_5.1-b06a12?style=flat-square&labelColor=120d07" alt="Windows 11 con PowerShell 5.1"></a>
  <a href="docs/LINUX.md"><img src="https://img.shields.io/badge/Linux-Bash_4+-b06a12?style=flat-square&labelColor=120d07" alt="Linux con Bash 4 o posterior"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/licencia-MIT-b06a12?style=flat-square&labelColor=120d07" alt="Licencia MIT"></a>
</p>

<p align="center">
  <a href="#una-sesión-real">Una sesión real</a> &nbsp;|&nbsp;
  <a href="#qué-hace">Qué hace</a> &nbsp;|&nbsp;
  <a href="#arquitectura">Arquitectura</a> &nbsp;|&nbsp;
  <a href="#pruebas">Pruebas</a> &nbsp;|&nbsp;
  <a href="#limitaciones">Limitaciones</a> &nbsp;|&nbsp;
  <a href="#instalación-y-uso">Instalación</a> &nbsp;|&nbsp;
  <a href="#documentación">Documentación</a>
</p>

AMBARDFIR es un programa de consola para hacer adquisiciones forenses en Windows y en Linux: memoria RAM, discos,
máquinas virtuales, contenedores y Android. Lanza las herramientas de adquisición desde un solo menú, comprueba lo que
han producido, calcula los hashes y sella los registros para que se note si alguien los cambia.

Es mi proyecto final del Tecnólogo en Informática Forense del ITLA. El nombre viene del ámbar dominicano, que conserva
lo que atrapa.

## Una sesión real

Copia lógica de una carpeta con cinco archivos inventados. AMBARDFIR saca el SHA-256 de cada archivo en el origen,
copia, compara y sella:

<p align="center">
  <img src="docs/img/sesion-copia-logica.gif" alt="Sesión de AMBARDFIR: revisión del equipo, menú, elección de la carpeta, aviso de mismo volumen, copia, 5 de 5 archivos con el mismo SHA-256 y sello de cierre" width="820">
</p>
<p align="center"><sub>Las esperas están acortadas y falta una pantalla, la que lista las unidades del equipo.</sub></p>

De esa copia queda esta entrada en el registro de comandos:

<p align="center">
  <a href="docs/img/registro-comandos.png"><img src="docs/img/recortes/registro-comandos.png" alt="Entrada de Forensic_Commands.log con el módulo, el caso, el comando exacto de robocopy, el código de salida real, las horas UTC y la duración" width="820"></a>
</p>

Más tarde se puede comprobar si alguien cambió los registros. Aquí se verifican los de otro caso, que está intacto, y
los de una copia en la que se cambió una palabra:

<p align="center">
  <a href="docs/img/verificar-sellos.png"><img src="docs/img/recortes/verificar-sellos.png" alt="Verificar-Sellos.bat da CORRECTO en el caso original y 4 incidencias en la copia modificada" width="820"></a>
</p>

Los archivos, los casos y el nombre del equipo son de prueba. Cada imagen lleva arriba la versión con la que se hizo,
porque el programa muestra «v3.1» en toda la serie.

## Por qué existe

En una adquisición se usan varias herramientas (DumpIt, dc3dd, FTK Imager, KAPE…), cada una con su sintaxis y sus
registros. Después cuesta reconstruir qué se hizo y en qué orden, y si falta un hash o un comando es difícil justificar
cómo se obtuvo la evidencia. AMBARDFIR se ocupa de esa parte:

| Hace | No hace |
|---|---|
| Anotar el comando exacto, la hora UTC, la duración y el código de salida real de cada herramienta | Analizar la evidencia |
| Comprobar el resultado. Que una herramienta termine con código 0 no demuestra que haya copiado algo | Traer las herramientas: se descargan aparte |
| Calcular el SHA-256 y, donde se puede, comparar la copia con el origen | Sustituir a un bloqueador de escritura físico |
| Sellar los registros en cadena. Los sellos de Windows se verifican en Linux y al revés | Ocuparse del permiso para adquirir, los precintos, los traspasos ni las firmas |

## Qué hace

<table>
  <tr>
    <td width="50%" valign="top">
      <img src="docs/img/modulos/ram.svg" width="36" align="middle" alt="">&nbsp; <b>Memoria RAM</b><br>
      Volcado de la memoria del equipo encendido.<br>
      <sub><b>Windows:</b> DumpIt, WinPmem<br><b>Linux:</b> AVML, LiME</sub>
    </td>
    <td width="50%" valign="top">
      <img src="docs/img/modulos/triaje.svg" width="36" align="middle" alt="">&nbsp; <b>Triaje</b><br>
      Los artefactos más útiles, sin copiar el disco entero.<br>
      <sub><b>Windows:</b> KAPE<br><b>Linux:</b> UAC</sub>
    </td>
  </tr>
  <tr>
    <td valign="top">
      <img src="docs/img/modulos/disco.svg" width="36" align="middle" alt="">&nbsp; <b>Discos y particiones</b><br>
      Imagen RAW o E01, con relectura del origen para compararla.<br>
      <sub><b>Windows:</b> dc3dd, dd, ewfacquire, FTK Imager<br><b>Linux:</b> dc3dd, dcfldd, dd, ewfacquire</sub>
    </td>
    <td valign="top">
      <img src="docs/img/modulos/copia.svg" width="36" align="middle" alt="">&nbsp; <b>Copia lógica</b><br>
      Archivos y carpetas, comparados uno por uno con el origen.<br>
      <sub><b>Windows:</b> robocopy<br><b>Linux:</b> rsync o tar</sub>
    </td>
  </tr>
  <tr>
    <td valign="top">
      <img src="docs/img/modulos/vm.svg" width="36" align="middle" alt="">&nbsp; <b>Máquinas virtuales</b><br>
      Memoria, discos o la máquina completa.<br>
      <sub><b>Windows:</b> VMware, VirtualBox, Hyper-V, qemu-img<br><b>Linux:</b> KVM/QEMU con virsh, qemu-img, VBoxManage</sub>
    </td>
    <td valign="top">
      <img src="docs/img/modulos/contenedor.svg" width="36" align="middle" alt="">&nbsp; <b>Contenedores</b><br>
      Sistema de archivos, volúmenes y rutas concretas.<br>
      <sub><b>Windows:</b> Docker<br><b>Linux:</b> Docker, Podman</sub>
    </td>
  </tr>
  <tr>
    <td valign="top">
      <img src="docs/img/modulos/android.svg" width="36" align="middle" alt="">&nbsp; <b>Android</b><br>
      Extracción lógica con la depuración USB autorizada.<br>
      <sub><b>Windows y Linux:</b> adb</sub>
    </td>
    <td valign="top">
      <img src="docs/img/modulos/bloqueo.svg" width="36" align="middle" alt="">&nbsp; <b>Bloqueo de escritura</b><br>
      Por software. No sustituye a un bloqueador físico.<br>
      <sub><b>Windows:</b> <code>Set-Disk -IsReadOnly</code><br><b>Linux:</b> <code>blockdev --setro</code></sub>
    </td>
  </tr>
</table>

En todos los módulos:

- El SHA-256 se calcula siempre. MD5 y SHA-1 se añaden solo si se piden.
- No sobrescribe evidencia que ya existe, y marca como parcial lo que quedó incompleto.
- No deja guardar la imagen de un disco en ese mismo disco. En la RAM y la copia lógica avisa.
- Si se pulsa CTRL+C durante una adquisición, pregunta antes de cortar.

Antes de adquirir también puede buscar cifrado: BitLocker en Windows; LUKS, BitLocker, APFS y dm-crypt en Linux. En
Windows, con `qemu-img`, lo busca además en discos virtuales e imágenes RAW.

La versión de Linux, con la imagen de un disco de prueba de 48 MB y la relectura del origen:

<p align="center">
  <a href="docs/img/linux-imagen-dc3dd.png"><img src="docs/img/recortes/linux-imagen-dc3dd.png" alt="Imagen con dc3dd de un disco de prueba en Linux: el SHA-256 de lo leído, el de la imagen y el de la relectura del origen coinciden" width="820"></a>
</p>

## Arquitectura

La versión de Windows y la de Linux son código distinto. Coinciden en lo que dejan escrito: el diario y los sellos
tienen el mismo formato.

```mermaid
%%{init: {"flowchart": {"wrappingWidth": 420, "nodeSpacing": 30, "rankSpacing": 32, "subGraphTitleMargin": {"top": 4, "bottom": 14}}}}%%
flowchart TB
    subgraph L["Linux"]
        L1["<b>ambardfir.sh</b><br/>menú y sesión"] --> L2["<b>modulos/</b><br/>uno por cada opción"] --> L3["<b>lib/</b><br/>ejecución, hash y sellos"]
    end
    subgraph W["Windows"]
        W1["<b>AMBARDFIR.bat</b><br/>menú y módulos"] --> W2["<b>Sistema/lib y Utilidades</b><br/>11 scripts de PowerShell: ejecución,<br/>hash, sellos, VMs y cifrado"]
    end
    W2 --> T["<b>Herramientas externas</b><br/>DumpIt, KAPE, dc3dd, AVML,<br/>UAC, qemu-img, docker, adb…"]
    L3 --> T
    T --> C["<b>Evidencias/CASO-01/</b><br/>evidencia, hashes, diario, comandos y sellos"]
    C --> VL["<b>verificar_sellos.sh</b>"]
    C --> VW["<b>Verificar-Sellos.bat</b>"]

    classDef propio fill:#2a1c0c,stroke:#f5a623,color:#f7ead4
    classDef externo fill:#1c1a17,stroke:#8a7f70,color:#f7ead4,stroke-dasharray:5 4
    classDef caso fill:#f5a623,stroke:#b06a12,color:#120d07
    class W1,W2,L1,L2,L3,VW,VL propio
    class T externo
    class C caso
    style W fill:none,stroke:#b06a12
    style L fill:none,stroke:#b06a12
```

Cualquiera de los dos verificadores sirve para los dos sistemas.

| Lenguaje | Para qué se usa |
|---|---|
| Batch | El menú y los módulos de Windows |
| PowerShell | Ejecutar las herramientas sin que CTRL+C las corte, sellar, comparar con el origen, leer datos de las VMs y buscar cifrado |
| Bash | La versión de Linux entera |

El código propio no usa bibliotecas de terceros.

```
AMBARDFIR/
├── Windows/       AMBARDFIR.bat, el verificador de sellos y los scripts de PowerShell
├── Linux/         ambardfir.sh, lib/, modulos/, el verificador de sellos y sus pruebas
├── Pruebas/       pruebas de Windows y resultados guardados de las dos versiones
├── docs/          guías, informes, limitaciones, formulario de custodia e imágenes
└── MANIFIESTO_HERRAMIENTAS_SHA256.txt    hashes de las herramientas usadas en las pruebas de Windows
```

## Flujo de una adquisición

```mermaid
%%{init: {"flowchart": {"wrappingWidth": 420, "nodeSpacing": 30, "rankSpacing": 32, "subGraphTitleMargin": {"top": 4, "bottom": 14}}}}%%
flowchart LR
    subgraph P["Preparar"]
        direction TB
        A["Revisar equipo,<br/>permisos y<br/>herramientas"] --> B["Caso, evidencia<br/>y examinador"]
        B --> C["Módulo, origen<br/>y destino"]
        C --> D{"¿Destino<br/>permitido?"}
        D -- "No" --> C
    end
    subgraph Q["Adquirir"]
        direction TB
        E["Ejecutar la herramienta"] --> F{"¿Resultado<br/>completo?"}
        F -- "Sí" --> H["Calcular SHA-256<br/>y, si se puede,<br/>comparar con<br/>el origen"]
        F -- "No" --> G["Marcarlo como<br/>fallido o parcial"]
    end
    subgraph R["Cerrar"]
        direction TB
        I["Anotar y sellar<br/>los registros"] --> J["Al salir, sello<br/>de cierre"]
    end
    P --> Q --> R

    classDef paso fill:#2a1c0c,stroke:#f5a623,color:#f7ead4
    classDef duda fill:#1c1a17,stroke:#f5a623,color:#f7ead4
    classDef fin fill:#f5a623,stroke:#b06a12,color:#120d07
    class A,B,C,E,G,H,I paso
    class D,F duda
    class J fin
    style P fill:none,stroke:#b06a12
    style Q fill:none,stroke:#b06a12
    style R fill:none,stroke:#b06a12
```

En una misma sesión se pueden hacer varias adquisiciones, y los registros se sellan después de cada una. En los discos
y en la copia lógica, lo parcial también lleva su hash: acredita esos archivos, no una copia completa.

El programa avisa si se salta la RAM, pero el orden de volatilidad lo decide quien examina. El hash del sello de cierre
se apunta a mano en el [formulario de cadena de custodia](docs/FORMULARIO_CADENA_CUSTODIA.md), con lo que no queda en
los registros.

## Pruebas

Se hicieron en mi equipo con Claude Code y no son una auditoría independiente. Las hay de dos clases y no demuestran lo mismo.

**Las automáticas** comprueban el código de AMBARDFIR en una carpeta temporal, sin tocar discos. En muchas, la
herramienta externa está simulada, así que no dicen si una adquisición de verdad sale bien.

| | Windows 11, v3.1.5 | Linux en WSL 2, v3.1.4 |
|---|---|---|
| Estáticas | 7 de 7 | 8 de 8 en Debian; 7 de 7 en las otras cuatro, sin shellcheck |
| Funcionales | 86 de 86 | 71 de 71 en cada distribución |
| CTRL+C desde un terminal | Hecho aparte, con robocopy y Docker | 5 de 5 en cada distribución |

La v3.1.5 no cambió el código de Linux. Las distribuciones son Debian 13, Ubuntu 24.04, Oracle Linux 7.9, Fedora 45 y
Arch. Tres de las 86 pruebas de Windows necesitan `qemu-img`, que no viene en el repositorio: sin él se ejecutan 83 y
las otras tres constan como no ejecutadas. La verificación de sellos entre los dos sistemas pasa 10 de 10 y se hizo con
la v3.1.4.

<p align="center">
  <a href="docs/img/pruebas-estaticas.png"><img src="docs/img/recortes/pruebas-estaticas.png" alt="Las siete pruebas estáticas de Windows aprobadas, con la v3.1.4" width="820"></a>
</p>

**Las adquisiciones reales** usan la herramienta de verdad sobre objetivos de prueba. Se hicieron entre noviembre y
diciembre de 2026 con versiones distintas, y no todas se repitieron en cada una:

| Entorno | Qué se adquirió |
|---|---|
| Windows 11 en un equipo físico | RAM, un USB y discos virtuales |
| Virtualización sobre ese Windows | VMs de VMware, VirtualBox y Hyper-V, contenedores de Docker Desktop y el emulador de Android |
| Linux en WSL 2 | Discos de prueba en las cinco distribuciones; Docker, Podman, KVM, LUKS y el emulador de Android en Debian |

WSL 2 es una máquina virtual: esas pruebas no equivalen a Linux instalado en un equipo físico. Tampoco cubren todas
las combinaciones de sistema, herramienta y versión. Qué se hizo en cada caso, con sus fallos, está en el
[informe de pruebas](docs/INFORME_PRUEBAS.md).

<details>
<summary>Repetir las pruebas automáticas</summary>

En Windows:

```bat
powershell -NoProfile -ExecutionPolicy Bypass -File Pruebas\Test-Estatico.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File Pruebas\Test-Funcional.ps1
```

En Linux:

```bash
bash Linux/Pruebas/test_estatico.sh
bash Linux/Pruebas/test_funcional.sh
bash Linux/Pruebas/test_interrupcion.sh
```

Todo se crea en una carpeta temporal y el proyecto no se modifica. Los resultados guardados están en
[Pruebas/resultados](Pruebas/resultados).

</details>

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
- KAPE 1.3.0.2 no copió ningún archivo en el Windows 11 de las pruebas; AMBARDFIR lo marca como fallido.
- VirtualBox reescribe la configuración de la VM original al copiar su disco. AMBARDFIR lo mide y lo registra.
- Quien controle todos los archivos podría rehacer la cadena de sellos entera: el último hash hay que
  anotarlo fuera del equipo.

AMBARDFIR no declara cumplir ninguna norma ISO ni UNE. Las referencias a esas normas no se han contrastado con
sus textos oficiales. La lista completa está en [LIMITACIONES](docs/LIMITACIONES.md).

## Instalación y uso

| Sistema | Estado |
|---|---|
| Windows 11 con PowerShell 5.1 | Probado |
| Linux con bash 4 o posterior, util-linux y utilidades GNU | Probado en WSL. BusyBox no basta |
| Windows 10 | Usado con la v3.0; la v3.1 no se ha probado ahí |
| Otros Windows y ARM64 | Sin probar. El detalle está en [REQUISITOS](docs/REQUISITOS.md) |

**1. Copia la carpeta a un disco externo**, en una ruta corta y sin `!`, `%` ni `^`. AMBARDFIR no se instala, y no hay
que copiarlo al equipo que se va a analizar.

**2. Pon las herramientas** de los módulos que vayas a usar. No están en el repositorio porque varias no se pueden
redistribuir. De dónde descargarlas y dónde ponerlas está en [HERRAMIENTAS_TERCEROS](docs/HERRAMIENTAS_TERCEROS.md)
(Windows) y en [Linux/herramientas](Linux/herramientas/README.md). En Windows, HashMyFiles hace falta siempre: sin él no
se calculan los hashes.

**3. Ejecútalo.** La RAM, los discos, el triaje y el bloqueo de escritura piden administrador o root. En Windows,
también Hyper-V; en Linux, las máquinas virtuales y los contenedores.

```bat
Windows\AMBARDFIR.bat
```

```bash
sudo bash Linux/ambardfir.sh
```

**4. Comprueba los sellos** cuando haga falta, sobre el caso original o sobre una copia. La evidencia y los registros
quedan en `Evidencias/<caso>/`.

```bat
Windows\Verificar-Sellos.bat "E:\AMBARDFIR\Evidencias\CASO-01\Logs"
```

```bash
bash Linux/verificar_sellos.sh /media/usb/AMBARDFIR/Evidencias/CASO-01/Logs
```

Úsalo solo en sistemas sobre los que tengas permiso.

## Documentación

| Para | Documentos |
|---|---|
| Usarlo en Windows | [Requisitos](docs/REQUISITOS.md), [instalación](docs/INSTALACION.md), [uso](docs/USO.md) y [herramientas](docs/HERRAMIENTAS_TERCEROS.md) |
| Usarlo en Linux | [Guía de Linux](docs/LINUX.md) y [herramientas](Linux/herramientas/README.md) |
| Entender el proyecto | [Visión general](docs/PROJECT_OVERVIEW.md) e [informe final](docs/INFORME_FINAL.md) |
| Comprobar las pruebas | [Informe de pruebas](docs/INFORME_PRUEBAS.md) y [resultados guardados](Pruebas/resultados) |
| Ver qué falló y qué falta | [Auditoría](docs/INFORME_AUDITORIA.md), [limitaciones](docs/LIMITACIONES.md) y [cambios de cada versión](CHANGELOG.md) |

El [índice de la documentación](docs/README.md) explica qué hay en cada archivo, con los anexos, los resultados y las
capturas.

## Créditos y contacto

AMBARDFIR es un proyecto de Euclides Junior Ángeles Alcántara, con licencia [MIT](LICENSE). Las herramientas que lanza
son de sus autores y tienen sus propias licencias ([NOTICE](NOTICE)).

Desde noviembre de 2026 uso Claude Code, de Anthropic, para escribir código, pruebas y documentación a partir de mis
instrucciones. También escribió los informes de revisión de los anexos. Qué hizo la IA y qué hice yo está en el
[informe final](docs/INFORME_FINAL.md#7-uso-de-inteligencia-artificial).

El procedimiento se apoya en algunos principios de RFC 3227, ISO/IEC 27037, NIST SP 800-86 y NIST SP 800-101 Rev. 1. Las
fuentes, y cuáles no se han contrastado, están en [REFERENCIAS](docs/REFERENCIAS.md). Las letras del banner y de los
marcos son [Jersey 25](https://fonts.google.com/specimen/Jersey+25), con licencia OFL.

El proyecto también está explicado en [mi web](https://euclides-angeles.pages.dev/ambar-forensics/). Para avisar de un
fallo de seguridad, escribe a EuclidesJ.Angeles@protonmail.com antes de abrir un issue. No subas evidencias ni registros
de casos reales.
