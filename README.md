<h1 align="center">
  <img src="docs/img/banner.svg" alt="AMBARDFIR, adquisición forense para Windows y Linux" width="100%">
</h1>

<p align="center">
  <a href="CHANGELOG.md"><img src="https://img.shields.io/badge/versión-3.1.6-b06a12?style=flat-square&labelColor=120d07" alt="Versión 3.1.6"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/licencia-MIT-b06a12?style=flat-square&labelColor=120d07" alt="Licencia MIT"></a>
</p>

AMBARDFIR es un programa de consola para hacer adquisiciones forenses en Windows y en Linux: memoria RAM, discos,
máquinas virtuales, contenedores y Android. Lanza desde un solo menú las herramientas que se usan para eso, anota cada
comando, calcula los hashes y sella los registros para que se note si alguien los cambia. No analiza la evidencia.

Es mi proyecto final del Tecnólogo en Informática Forense del ITLA. El nombre viene del ámbar dominicano, que conserva
lo que atrapa.

Cuando probé el triaje en mi equipo, KAPE 1.3.0.2 copió 0 de 1 319 archivos y terminó con código 0, el que indica que
todo ha ido bien. AMBARDFIR se fio de ese código y dio la extracción por completada. Lo corregí: ahora cuenta lo que se
ha copiado de verdad, y ese mismo triaje sale como fallido.

## Una sesión real

Copia lógica de una carpeta con cinco archivos. AMBARDFIR saca el SHA-256 de cada uno en el origen, copia, compara y
sella:

<p align="center">
  <img src="docs/img/sesion-copia-logica.gif" alt="Sesión de AMBARDFIR: revisión del equipo, menú, elección de la carpeta, aviso de mismo volumen, copia, 5 de 5 archivos con el mismo SHA-256 y sello de cierre" width="820">
</p>

Para saber después si alguien ha tocado los registros está el verificador. Aquí revisa un caso intacto y una copia en la
que cambié una palabra:

<p align="center">
  <a href="docs/img/verificar-sellos.png"><img src="docs/img/recortes/verificar-sellos.png" alt="Verificar-Sellos.bat da CORRECTO en el caso original y 4 incidencias en la copia modificada" width="820"></a>
</p>

Los archivos, los casos y el nombre del equipo son de prueba. En la animación acorté las esperas y quité la pantalla que
lista las unidades del equipo. Las dos imágenes son de la v3.1.4.

## Qué hace

| Módulo | Windows | Linux |
|---|---|---|
| Memoria RAM | DumpIt, WinPmem | AVML, LiME |
| Triaje | KAPE | UAC |
| Discos y particiones | dc3dd, dd, ewfacquire, FTK Imager | dc3dd, dcfldd, dd, ewfacquire |
| Copia lógica | robocopy | rsync o tar |
| Máquinas virtuales | VMware, VirtualBox, Hyper-V, qemu-img | KVM/QEMU con virsh, qemu-img, VBoxManage |
| Contenedores | Docker | Docker, Podman |
| Android | adb | adb |
| Bloqueo de escritura | `Set-Disk -IsReadOnly` | `blockdev --setro` |

El SHA-256 se calcula siempre; MD5 y SHA-1 solo se añaden si se piden. Una evidencia que ya existe no se sobrescribe, y
lo que queda a medias se marca como parcial. La imagen de un disco no se puede guardar en ese mismo disco; con la RAM y
la copia lógica, AMBARDFIR avisa y pide confirmar. Si se pulsa CTRL+C durante una adquisición, pregunta antes de cortar.

### Arquitectura

La versión de Windows y la de Linux son código distinto. Comparten el formato del diario y de los sellos, así que los
registros de un sistema se pueden verificar en el otro.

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

## Instalación y uso

AMBARDFIR no se instala. Copia la carpeta a un disco externo, no al equipo que vas a analizar, en una ruta corta y sin
`!`, `%` ni `^`. Después pon las herramientas de los módulos que vayas a usar: no vienen en el repositorio porque varias
no se pueden redistribuir. De dónde se descargan y en qué carpeta van está en
[HERRAMIENTAS_TERCEROS](docs/HERRAMIENTAS_TERCEROS.md) para Windows y en
[Linux/herramientas](Linux/herramientas/README.md) para Linux. En Windows, HashMyFiles hace falta siempre, porque es el
que calcula los hashes.

```bat
Windows\AMBARDFIR.bat
```

```bash
sudo bash Linux/ambardfir.sh
```

Lo que se adquiere queda en `Evidencias/<caso>/`. Para comprobar los sellos:

```bat
Windows\Verificar-Sellos.bat "E:\AMBARDFIR\Evidencias\CASO-01\Logs"
```

```bash
bash Linux/verificar_sellos.sh /media/usb/AMBARDFIR/Evidencias/CASO-01/Logs
```

Las guías completas son [INSTALACION](docs/INSTALACION.md) y [USO](docs/USO.md) para Windows y [LINUX](docs/LINUX.md)
para Linux. Úsalo solo en sistemas sobre los que tengas permiso.

## Pruebas

| Sistema | Versión | Estáticas | Funcionales | CTRL+C |
|---|---|---|---|---|
| Windows 11 | v3.1.6 | 7 de 7 | 86 de 86 | Aparte, con robocopy y Docker |
| Debian 13, Ubuntu 24.04, Oracle Linux 7.9, Fedora 45 y Arch, en WSL 2 | v3.1.4 | 8 de 8 en Debian; 7 de 7 en las otras, sin shellcheck | 71 de 71 en cada una | 5 de 5 en cada una |

Son pruebas mías, hechas en un solo equipo, y no una auditoría independiente. En Windows, tres de las 86 necesitan
`qemu-img`; con lo que trae el repositorio se ejecutan 83. El código de Linux no ha cambiado desde la v3.1.4, pero todo
se probó dentro de WSL, que no es lo mismo que un Linux instalado. Muchas de estas pruebas simulan la herramienta
externa. Las adquisiciones de verdad las hice aparte, entre noviembre y diciembre de 2026, sobre objetivos de prueba y
con versiones distintas. El [informe de pruebas](docs/INFORME_PRUEBAS.md) cuenta qué se adquirió en cada una y qué falló.

## Limitaciones

No lo he probado con un teléfono Android físico ni con Linux instalado en un equipo físico. El bloqueo de escritura es
por software y no sustituye a un bloqueador físico. Quien pueda escribir en todos los archivos podría rehacer la cadena
de sellos entera, así que el hash del último sello hay que apuntarlo fuera del equipo. AMBARDFIR no declara cumplir
ninguna norma. El resto está en [LIMITACIONES](docs/LIMITACIONES.md), con todo lo que falta por probar.

## Documentación y contacto

La [visión general](docs/PROJECT_OVERVIEW.md) explica cómo está hecho y por qué. Lo que encontraron las revisiones del
código está en la [auditoría](docs/INFORME_AUDITORIA.md) y lo que cambió en cada versión, en el
[CHANGELOG](CHANGELOG.md). El resto de documentos está en el [índice](docs/README.md).

AMBARDFIR es un proyecto de Euclides Junior Ángeles Alcántara, con licencia [MIT](LICENSE). Las herramientas que lanza
son de sus autores y tienen [sus propias licencias](docs/HERRAMIENTAS_TERCEROS.md#licencias). Las letras del banner y de
los marcos son [Jersey 25](https://fonts.google.com/specimen/Jersey+25), con licencia OFL. También hay una página del
proyecto en [mi web](https://euclides-angeles.pages.dev/ambar-forensics/).

Para avisar de un fallo de seguridad, escribe a EuclidesJ.Angeles@protonmail.com antes de abrir un issue. No subas
evidencias ni registros de casos reales.
