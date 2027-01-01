<h1 align="center">
  <img src="docs/img/banner.svg" alt="AMBARDFIR, adquisición forense para Windows y Linux" width="100%">
</h1>

<p align="center">
  <a href="CHANGELOG.md"><img src="https://img.shields.io/badge/versión-3.1.5-b06a12?style=flat-square&labelColor=120d07" alt="Versión 3.1.5"></a>
  <a href="docs/REQUISITOS.md"><img src="https://img.shields.io/badge/Windows_11-PowerShell_5.1-b06a12?style=flat-square&labelColor=120d07" alt="Windows 11 con PowerShell 5.1"></a>
  <a href="docs/LINUX.md"><img src="https://img.shields.io/badge/Linux-Bash_4+-b06a12?style=flat-square&labelColor=120d07" alt="Linux con Bash 4 o posterior"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/licencia-MIT-b06a12?style=flat-square&labelColor=120d07" alt="Licencia MIT"></a>
</p>

AMBARDFIR es un programa de consola para hacer adquisiciones forenses en Windows y en Linux: memoria RAM, discos,
máquinas virtuales, contenedores y Android. Lanza las herramientas de adquisición desde un solo menú, comprueba lo que
han producido, calcula los hashes y sella los registros para que se note si alguien los cambia.

Es mi proyecto final del Tecnólogo en Informática Forense del ITLA. El nombre viene del ámbar dominicano, que conserva
lo que atrapa.

| Si quieres | Ve a |
|---|---|
| Ver el programa funcionando | [Una sesión real](#una-sesión-real) |
| Saber qué puede adquirir | [Qué hace](#qué-hace) |
| Entender cómo está construido | [Arquitectura](#arquitectura) y [visión general del proyecto](docs/PROJECT_OVERVIEW.md) |
| Revisar qué está probado y qué no | [Pruebas](#pruebas) y [limitaciones](#limitaciones) |
| Usarlo | [Instalación y uso](#instalación-y-uso) |

## Por qué existe

En una adquisición se usan varias herramientas (DumpIt, dc3dd, FTK Imager, KAPE…), cada una con su sintaxis y sus
registros. Después cuesta reconstruir qué se hizo y en qué orden, y si falta un hash o un comando es difícil justificar
cómo se obtuvo la evidencia.

AMBARDFIR no sustituye a esas herramientas ni analiza la evidencia. Añade lo que va alrededor:

- **Un registro único.** El comando exacto, la hora UTC, la duración y el código de salida real de cada herramienta.
- **Una comprobación del resultado.** Que una herramienta termine con código 0 no demuestra que haya copiado algo.
- **Registros difíciles de alterar sin que se note.** Cada sello guarda el hash del anterior, y los sellos hechos en
  Windows se pueden verificar en Linux y al revés.

## Una sesión real

Copia lógica de una carpeta con cinco archivos inventados, en Windows 11 con la v3.1.4. AMBARDFIR saca el SHA-256 de
cada archivo en el origen, copia, compara y sella:

<p align="center">
  <img src="docs/img/sesion-copia-logica.gif" alt="Sesión de AMBARDFIR: revisión del equipo, menú, elección de la carpeta, aviso de mismo volumen, copia, 5 de 5 archivos con el mismo SHA-256 y sello de cierre" width="820">
</p>
<p align="center"><sub>Las esperas están acortadas y falta una pantalla, la que lista las unidades del equipo.</sub></p>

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

## Arquitectura

La versión de Windows y la de Linux son código distinto. Coinciden en lo que dejan escrito: el diario y los sellos
tienen el mismo formato.

```mermaid
flowchart TB
    subgraph W["Windows"]
        W1["<b>AMBARDFIR.bat</b><br/>menú y módulos"] --> W2["<b>Sistema/lib y Utilidades</b><br/>11 scripts de PowerShell:<br/>ejecución, hash, sellos, VMs, cifrado"]
    end
    subgraph L["Linux"]
        L1["<b>ambardfir.sh</b><br/>menú y sesión"] --> L2["<b>modulos/</b><br/>uno por cada opción"] --> L3["<b>lib/</b><br/>ejecución, hash, sellos"]
    end
    W2 --> T["<b>Herramientas externas</b><br/>DumpIt, KAPE, dc3dd, AVML, UAC, qemu-img, docker, adb…"]
    L3 --> T
    T --> C["<b>Evidencias/CASO-01/</b><br/>evidencia, hashes, diario, comandos y sellos"]
    C --> VW["<b>Verificar-Sellos.bat</b>"]
    C --> VL["<b>verificar_sellos.sh</b>"]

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

| Tecnología | Líneas | Para qué se usa |
|---|---:|---|
| Batch | 19&nbsp;766 | El menú y los módulos de Windows |
| PowerShell | 5&nbsp;348 | Ejecutar las herramientas sin que CTRL+C las corte, sellar, comparar con el origen, leer datos de las VMs y buscar cifrado |
| Bash | 2&nbsp;752 | La versión de Linux entera |

Las pruebas son otras 3&nbsp;025 líneas. El código propio no usa bibliotecas de terceros.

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
flowchart TB
    A["Revisar el equipo, los permisos y las herramientas"] --> B["Pedir caso, evidencia y examinador"]
    B --> C["Elegir módulo, origen y destino"]
    C --> D{"¿Destino permitido<br/>y nombre libre?"}
    D -- "No: pide otro" --> C
    D -- "Sí" --> E["Ejecutar la herramienta y recoger su código de salida real"]
    E --> F{"¿El resultado<br/>está completo?"}
    F -- "No" --> G["Marcarlo como fallido o parcial"]
    F -- "Sí" --> H["Calcular el SHA-256 y, donde se puede, comparar con el origen"]
    G --> I["Anotar y sellar los registros"]
    H --> I
    I -- "Otra evidencia" --> C
    I -- "Salir" --> J["Sello de cierre: su hash se apunta en el formulario de custodia"]

    classDef paso fill:#2a1c0c,stroke:#f5a623,color:#f7ead4
    classDef duda fill:#1c1a17,stroke:#f5a623,color:#f7ead4
    classDef fin fill:#f5a623,stroke:#b06a12,color:#120d07
    class A,B,C,E,G,H,I paso
    class D,F duda
    class J fin
```

En los discos y en la copia lógica, lo parcial también lleva su hash: acredita esos archivos, no una copia completa.

Hay cosas que siguen dependiendo de quien examina: el orden de volatilidad, el permiso para adquirir, los precintos,
los traspasos y las firmas. El programa avisa si se salta la RAM, pero no obliga. El
[formulario de cadena de custodia](docs/FORMULARIO_CADENA_CUSTODIA.md) recoge lo que no queda en los registros.

## Capturas

Pantallas reales de la v3.1.4 en Windows 11, salvo la de Linux. Los archivos, el caso y el nombre del equipo son de
prueba. El programa muestra «v3.1» en toda la serie. Pulsa una para verla a tamaño completo.

<table>
  <tr>
    <td width="50%" valign="top">
      <a href="docs/img/menu-principal.png"><img src="docs/img/menu-principal.png" alt="Menú principal con los siete módulos, el registro de comandos y el cambio de idioma"></a>
      <br><b>Menú principal.</b> La advertencia sale porque se abrió sin administrador.
    </td>
    <td width="50%" valign="top">
      <a href="docs/img/copia-logica.png"><img src="docs/img/copia-logica.png" alt="Copia lógica con 5 de 5 archivos iguales en SHA-256 y tamaño, y registros sellados"></a>
      <br><b>Adquisición.</b> Cinco archivos copiados y comparados con el origen.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <a href="docs/img/verificar-sellos.png"><img src="docs/img/verificar-sellos.png" alt="Verificar-Sellos.bat da CORRECTO en el caso original y 4 incidencias en la copia modificada"></a>
      <br><b>Verificación.</b> Un caso intacto y una copia en la que se cambió una palabra del registro.
    </td>
    <td valign="top">
      <a href="docs/img/registro-comandos.png"><img src="docs/img/registro-comandos.png" alt="Informe de comparación con 5 archivos coincidentes y entrada de Forensic_Commands.log con el comando, la hora y el código real"></a>
      <br><b>Informes.</b> La comparación con el origen y una entrada del registro de comandos.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <a href="docs/img/linux-imagen-dc3dd.png"><img src="docs/img/linux-imagen-dc3dd.png" alt="Imagen con dc3dd de un disco de prueba de 48 MB en Linux, con la relectura del origen coincidente"></a>
      <br><b>Linux, con la v3.1.3.</b> Imagen de un disco de prueba de 48 MB y relectura del origen.
    </td>
    <td valign="top">
      <a href="docs/img/pruebas-estaticas.png"><img src="docs/img/pruebas-estaticas.png" alt="Las siete pruebas estáticas de Windows aprobadas"></a>
      <br><b>Pruebas.</b> Las siete estáticas de Windows.
    </td>
  </tr>
</table>

## Pruebas

Son pruebas mías, no una auditoría independiente.

**Automáticas**, con la v3.1.5 en Windows y la v3.1.4 en Linux, cuyo código es el mismo:

| | Windows 11 | Linux en WSL 2 |
|---|---|---|
| Estáticas | 7 de 7 | 8 de 8 en Debian; 7 de 7 en las otras cuatro, sin shellcheck |
| Funcionales | 86 de 86 | 71 de 71 en cada distribución |
| CTRL+C desde un terminal | Hecho aparte, con robocopy y Docker | 5 de 5 en cada distribución |

Las distribuciones son Debian 13, Ubuntu 24.04, Oracle Linux 7.9, Fedora 45 y Arch. Tres de las 86 pruebas de
Windows necesitan `qemu-img`, que no viene en el repositorio: sin él se ejecutan 83 y las otras tres constan como
no ejecutadas. La verificación de sellos entre los dos sistemas pasa 10 de 10. Muchas de estas pruebas simulan la
herramienta externa.

**Adquisiciones reales**, siempre sobre objetivos de prueba y no todas repetidas en cada versión:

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

## Documentación

| Para usarlo | Para entenderlo | Para comprobarlo |
|---|---|---|
| [Instalación en Windows](docs/INSTALACION.md) | [Visión general del proyecto](docs/PROJECT_OVERVIEW.md) | [Informe de pruebas](docs/INFORME_PRUEBAS.md) |
| [Uso en Windows](docs/USO.md) | [Informe final](docs/INFORME_FINAL.md) | [Resultados guardados](Pruebas/resultados) |
| [Instalación y uso en Linux](docs/LINUX.md) | [Requisitos](docs/REQUISITOS.md) | [Informe de auditoría](docs/INFORME_AUDITORIA.md) y sus [anexos](docs/anexos) |
| [Herramientas de terceros](docs/HERRAMIENTAS_TERCEROS.md) | [Referencias](docs/REFERENCIAS.md) | [Limitaciones](docs/LIMITACIONES.md) |
| [Formulario de custodia](docs/FORMULARIO_CADENA_CUSTODIA.md) | [Cambios de cada versión](CHANGELOG.md) | [Manifiesto de herramientas](MANIFIESTO_HERRAMIENTAS_SHA256.txt) |

## Créditos y referencias

El código es de Euclides Junior Ángeles Alcántara y tiene licencia [MIT](LICENSE). Las herramientas que lanza son de sus
autores y tienen sus propias licencias; están en [HERRAMIENTAS_TERCEROS](docs/HERRAMIENTAS_TERCEROS.md).

El procedimiento se apoya en algunos principios de RFC 3227, ISO/IEC 27037, NIST SP 800-86 y NIST SP 800-101 Rev. 1. Las
fuentes, y cuáles no se han contrastado, están en [REFERENCIAS](docs/REFERENCIAS.md). Las letras del banner usan
[Jersey 25](https://fonts.google.com/specimen/Jersey+25), con licencia OFL.

## Contacto

Web del proyecto: [euclides-angeles.pages.dev/ambar-forensics](https://euclides-angeles.pages.dev/ambar-forensics/).
Para avisar de un fallo de seguridad, escribe a EuclidesJ.Angeles@protonmail.com antes de abrir un issue. No
subas evidencias ni registros de casos reales.
