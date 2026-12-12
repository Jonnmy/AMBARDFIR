<p align="center">
  <img src="docs/img/banner.svg" alt="AMBARDFIR: adquisición forense para Windows y Linux" width="100%">
</p>

AMBARDFIR es un framework de adquisición forense de consola para Windows y Linux. Lo desarrollé
como proyecto final del Tecnólogo en Informática Forense del ITLA, y nació de un problema muy
concreto: en una adquisición real se usan cinco o seis herramientas distintas, cada una con su
sintaxis, su forma de calcular hashes y su propio registro (o ninguno). Al final del día, reconstruir
qué se ejecutó, en qué orden y con qué resultado depende demasiado de las notas del examinador.

AMBARDFIR no sustituye a esas herramientas. Las coordina: te guía por un menú en el orden de
volatilidad, lanza la herramienta adecuada con los parámetros correctos, calcula los hashes y deja
escrito cada paso de forma que después se pueda comprobar que nadie lo ha tocado.

<p align="center">
  <img src="docs/img/terminal.svg" alt="Arranque de AMBARDFIR en Debian 13: revisión de herramientas y menú principal" width="760">
</p>
<p align="center"><sub>Arranque en Linux (Debian 13). Antes de mostrar el menú revisa qué herramientas hay y de dónde vienen.</sub></p>

## Cómo trabaja

Al arrancar pide el caso, la evidencia y el examinador, y revisa el entorno: qué herramientas
encuentra, si vienen del medio del examinador o del sistema analizado, si hay permisos de
administrador. A partir de ahí, cada adquisición sigue el mismo camino. Primero comprueba el destino
(no deja escribir la imagen de un disco en ese mismo disco, y avisa si la evidencia va a quedar en el
volumen del sistema). Después ejecuta la herramienta y guarda su código de salida real, no uno
supuesto. Al final calcula el hash de lo adquirido.

Todo queda en registros de texto por caso: el diario con la hora UTC y las decisiones del operador,
y el registro de comandos con la línea exacta, la versión de la herramienta y la duración. Esos
registros se **sellan en cadena** tras cada adquisición y al salir (`Forensic_Seals.jsonl`). Si
alguien edita, recorta o borra una línea, `Verificar-Sellos.bat` o `verificar_sellos.sh` lo
detectan. Al cerrar, el programa muestra el hash del último sello para anotarlo en el
[formulario de cadena de custodia](docs/FORMULARIO_CADENA_CUSTODIA.md). Las dos versiones usan
el mismo formato, así que los sellos hechos en Windows se pueden verificar en Linux y al revés.

Hay también protecciones pensadas para los errores del momento: un CTRL+C no corta una imagen a
medias, sino que pregunta antes de abortar. Una copia que falla a medio camino queda marcada como
parcial, no como completa. Y nunca se sobrescribe una evidencia que ya existe.

## Qué cubre

| | Windows | Linux |
|---|---|---|
| **1. Memoria RAM** | DumpIt, WinPmem | AVML, LiME |
| **2. Triaje** | KAPE | UAC |
| **3. Discos, particiones y copia lógica** | dc3dd, dd, ewfacquire (E01), FTK Imager, robocopy | dc3dd, dcfldd, dd, ewfacquire (E01), rsync o tar |
| **3. Evaluación de cifrado** | BitLocker, LUKS, APFS/CoreStorage y el cargador de arranque de VeraCrypt | LUKS, BitLocker, APFS y mapeos dm-crypt abiertos |
| **4. Máquinas virtuales** | VMware, VirtualBox, Hyper-V, qemu-img | virsh (KVM/QEMU), qemu-img, VBoxManage |
| **5. Contenedores** | docker | docker, podman |
| **6. Android** | adb | adb |
| **7. Bloqueo de escritura** | `Set-Disk -IsReadOnly` | `blockdev --setro` |

La versión de Windows está escrita en batch y PowerShell, y la de Linux en bash 4+ sin depender de
ninguna distribución concreta. Las herramientas de terceros **no vienen en el repositorio**: varias
no permiten redistribuirse. En [docs/HERRAMIENTAS_TERCEROS.md](docs/HERRAMIENTAS_TERCEROS.md)
está de dónde descargar cada una, su licencia y la ruta donde el framework la busca.

## En qué estado está

Todo lo de la tabla anterior está implementado, pero no todo se ha probado en real. Las pruebas se
hicieron siempre con material de prueba (memorias USB, discos virtuales, una VM y contenedores
creados para eso, el emulador de Android) y nunca con evidencia real.

| Módulo | Windows 11 | Linux (WSL 2) |
|---|---|---|
| RAM | Probado (DumpIt, 35 GB) | Probado (AVML y LiME) |
| Triaje | Probado: KAPE 1.3.0.2 no copió nada en esta build de Windows y AMBARDFIR lo registró como fallido | Probado (UAC) |
| Discos, E01 y copia lógica | Probado (USB y discos virtuales, disco lleno, archivo bloqueado) | Probado |
| Máquinas virtuales | Sin probar | Probado con KVM; VBoxManage sin probar |
| Contenedores | Sin probar | Probado (docker y podman) |
| Android | Sin probar | Probado con el emulador; sin teléfono físico |
| Bloqueo de escritura | Probado | Probado |
| CTRL+C durante una adquisición | Sin probar en real | Probado en 24 distribuciones |

La versión de Linux pasa además sus pruebas estáticas y funcionales en 24 distribuciones (Debian,
Ubuntu, Fedora, Kali, Arch, openSUSE, SLES, AlmaLinux, Oracle Linux, entre otras), aunque todas
dentro de WSL: falta probarla en un equipo con Linux instalado directamente. Los resultados, con
cada defecto encontrado y cómo se corrigió, están en
[docs/INFORME_PRUEBAS.md](docs/INFORME_PRUEBAS.md).

## Primeros pasos

Copia el proyecto a un medio externo, en una ruta corta y sin `!`. El framework no debe ejecutarse
desde el equipo que vas a analizar. Coloca las herramientas que vayas a usar y arráncalo:

```bat
:: Windows: pide elevación al arrancar
Windows\AMBARDFIR.bat
```

```bash
# Linux
sudo bash Linux/ambardfir.sh
```

Si falta alguna herramienta, arranca igual: la pantalla inicial dice cuál falta y solo ese módulo
deja de estar disponible. Para comprobar los registros de un caso después de la adquisición:

```bat
Windows\Verificar-Sellos.bat "E:\AMBARDFIR\Evidencias\CASO-01\Logs"
```

[docs/INSTALACION.md](docs/INSTALACION.md) explica cómo preparar el medio del examinador y
[docs/USO.md](docs/USO.md) recorre cada módulo. La versión de Linux tiene su propia guía en
[docs/LINUX.md](docs/LINUX.md).

## Lo que conviene saber antes de usarlo

El bloqueo de escritura es por software y no reemplaza a un bloqueador físico. Una copia de la RAM
con el equipo encendido nunca es atómica. El hash es recomendado, pero el examinador puede omitirlo
(y queda registrado que lo hizo). Los sellos detectan cambios en lo ya sellado, pero si alguien
controla todos los archivos podría regenerar la cadena entera: por eso hay que anotar el último hash
fuera del equipo. Estas y otras limitaciones están descritas con detalle en
[docs/LIMITACIONES.md](docs/LIMITACIONES.md).

## Documentación

- [INSTALACION](docs/INSTALACION.md), [USO](docs/USO.md) y [REQUISITOS](docs/REQUISITOS.md):
  preparación, recorrido por los módulos y compatibilidad.
- [LINUX](docs/LINUX.md): la versión para Linux.
- [LIMITACIONES](docs/LIMITACIONES.md): qué no hace o no garantiza.
- [HERRAMIENTAS_TERCEROS](docs/HERRAMIENTAS_TERCEROS.md): versiones probadas, descargas y licencias.
- [INFORME_PRUEBAS](docs/INFORME_PRUEBAS.md), [INFORME_AUDITORIA](docs/INFORME_AUDITORIA.md) e
  [INFORME_FINAL](docs/INFORME_FINAL.md): la auditoría de la v3.1 y sus resultados.
- [REFERENCIAS](docs/REFERENCIAS.md): normas y guías (ISO/IEC 27037, NIST SP 800-86, RFC 3227).
- [CHANGELOG](CHANGELOG.md): historial de versiones.

## Autor y licencia

Euclides Junior Ángeles Alcántara, 2026. El código se publica bajo licencia [MIT](LICENSE); cada
herramienta de terceros conserva la suya. Más sobre el proyecto en
[euclides-angeles.pages.dev/ambar-forensics](https://euclides-angeles.pages.dev/ambar-forensics/).

Si encuentras un problema de seguridad, escríbeme a EuclidesJ.Angeles@protonmail.com antes de
abrir un issue público. Y por favor, no subas evidencias, volcados ni registros de casos reales a
ningún repositorio.
