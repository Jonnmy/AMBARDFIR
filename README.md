<p align="center">
  <img src="docs/img/banner.svg" alt="AMBARDFIR: adquisición forense para Windows y Linux" width="100%">
</p>

AMBARDFIR es mi proyecto final del Tecnólogo en Informática Forense del ITLA. Es un menú de consola
para hacer adquisiciones forenses en Windows y en Linux: RAM, discos, máquinas virtuales,
contenedores y Android.

La idea salió de algo que me pasaba en las prácticas. En una adquisición usas varias herramientas
(DumpIt, dc3dd, FTK Imager, KAPE...), cada una con su sintaxis y sus propios logs, y al final cuesta
reconstruir qué hiciste y en qué orden. AMBARDFIR las lanza por ti, calcula los hashes y lo anota
todo en un mismo sitio.

<p align="center">
  <img src="docs/img/terminal.svg" alt="Arranque de AMBARDFIR en Debian 13: revisión de herramientas y menú principal" width="760">
</p>
<p align="center"><sub>Así arranca en Debian 13.</sub></p>

## Qué hace

Al abrirlo te pide el número de caso, la evidencia y el examinador. Luego revisa qué herramientas
tienes y si estás como administrador. Desde el menú eliges qué adquirir y él se encarga de:

- no dejarte guardar la imagen de un disco en el mismo disco, y avisarte si el destino está en el
  equipo analizado;
- no sobrescribir nunca una evidencia que ya existe;
- guardar el comando exacto que ejecutó, la versión de la herramienta, la hora UTC y el código de
  salida real;
- calcular el hash de lo que adquiriste;
- preguntar antes de cortar si pulsas CTRL+C a mitad de una imagen.

Los registros de cada caso se sellan en cadena después de cada adquisición y al salir. Si alguien
cambia o borra una línea, `Verificar-Sellos.bat` (o `verificar_sellos.sh` en Linux) lo detecta.
Al cerrar te muestra el hash del último sello para que lo apuntes en el
[formulario de cadena de custodia](docs/FORMULARIO_CADENA_CUSTODIA.md). Los sellos de Windows se
pueden verificar en Linux y al revés.

## Módulos

| | Windows | Linux |
|---|---|---|
| 1. RAM | DumpIt, WinPmem | AVML, LiME |
| 2. Triaje | KAPE | UAC |
| 3. Discos, particiones y copia lógica | dc3dd, dd, ewfacquire (E01), FTK Imager, robocopy | dc3dd, dcfldd, dd, ewfacquire (E01), rsync o tar |
| 3. Revisar si hay cifrado | BitLocker, LUKS, APFS/CoreStorage, arranque de VeraCrypt | LUKS, BitLocker, APFS, dm-crypt |
| 4. Máquinas virtuales | VMware, VirtualBox, Hyper-V, qemu-img | virsh (KVM/QEMU), qemu-img, VBoxManage |
| 5. Contenedores | docker | docker, podman |
| 6. Android | adb | adb |
| 7. Bloqueo de escritura | `Set-Disk -IsReadOnly` | `blockdev --setro` |

La parte de Windows está hecha en batch y PowerShell. La de Linux, en bash 4+, y no depende de
ninguna distribución en concreto.

Las herramientas de terceros no están en el repo porque varias no se pueden redistribuir. En
[docs/HERRAMIENTAS_TERCEROS.md](docs/HERRAMIENTAS_TERCEROS.md) tienes de dónde bajar cada una y
en qué carpeta va.

## Qué está probado

Todo lo de arriba está programado, pero no todo lo he probado en real. Las pruebas las hice con
memorias USB, discos virtuales, máquinas virtuales y contenedores de prueba y el emulador de Android.
Nunca con evidencia real.

| Módulo | Windows 11 | Linux (WSL 2) |
|---|---|---|
| RAM | Sí (DumpIt: 35,4 GB en un equipo de 32 GiB; vuelca el mapa de direcciones físicas, algo mayor que la RAM instalada) | Sí (AVML y LiME) |
| Triaje | Sí, aunque KAPE 1.3.0.2 no copió nada en mi build de Windows (AMBARDFIR lo marcó como fallido) | Sí (UAC) |
| Discos, E01 y copia lógica | Sí (USB, discos virtuales, disco lleno, archivo bloqueado) | Sí |
| Máquinas virtuales | VirtualBox, VMware e Hyper-V con VMs de prueba. Los fallos que salieron en VMware e Hyper-V están arreglados, pero falta repetirlos en real | Sí con KVM. VBoxManage no |
| Contenedores | Sí (Docker Desktop, el 13/12/2026). Los arreglos posteriores solo con un Docker simulado | Sí (docker y podman) |
| Android | Sí con el emulador. Con un teléfono físico no | Sí con el emulador. Con un teléfono físico no |
| Bloqueo de escritura | Sí | Sí |
| CTRL+C en mitad de una adquisición | Sí. CTRL+BREAK sí corta la herramienta, y queda anotado como interrumpida | Sí, en 24 distribuciones |

La versión de Linux la probé en 24 distribuciones (Debian, Ubuntu, Fedora, Kali, Arch, openSUSE,
AlmaLinux, Oracle Linux y otras), pero todas en WSL. Me falta probarla en un equipo con Linux
instalado, y repetir en todas los últimos cambios (v3.1.2), que solo pasé en dos. Los resultados
completos y los fallos que salieron están en [docs/INFORME_PRUEBAS.md](docs/INFORME_PRUEBAS.md).

## Cómo usarlo

Copia la carpeta a un USB o disco externo, en una ruta corta y sin `!`, `%` ni `^`. No lo ejecutes desde el
equipo que vas a analizar. Pon las herramientas que vayas a usar y arráncalo:

```bat
:: Windows (pide permisos de administrador)
Windows\AMBARDFIR.bat
```

```bash
# Linux
sudo bash Linux/ambardfir.sh
```

Si te falta alguna herramienta arranca igual. Te dice cuál falta y solo ese módulo queda
desactivado.

Para revisar los registros de un caso después:

```bat
Windows\Verificar-Sellos.bat "E:\AMBARDFIR\Evidencias\CASO-01\Logs"
```

Más detalle en [INSTALACION](docs/INSTALACION.md), [USO](docs/USO.md) y, para Linux,
[LINUX](docs/LINUX.md).

## Ojo con esto

- El bloqueo de escritura es por software. No sustituye a un bloqueador físico.
- Copiar la RAM con el equipo encendido nunca da una copia perfecta.
- El SHA-256 se calcula siempre, pero solo prueba que lo copiado coincide con el original en las
  imágenes de disco y en la copia lógica. En la RAM, los contenedores y Android prueba que el
  archivo no ha cambiado desde que se copió.
- VirtualBox reescribe la configuración (`.vbox`) de la VM original al copiar su disco. AMBARDFIR no
  puede evitarlo: lo mide y lo deja en el diario.
- Los sellos detectan cambios, pero alguien con acceso a todos los archivos podría rehacer la
  cadena entera. Por eso hay que apuntar el último hash fuera del equipo.

La lista completa está en [docs/LIMITACIONES.md](docs/LIMITACIONES.md).

## Documentación

- [INSTALACION](docs/INSTALACION.md), [USO](docs/USO.md) y [REQUISITOS](docs/REQUISITOS.md)
- [LINUX](docs/LINUX.md)
- [LIMITACIONES](docs/LIMITACIONES.md)
- [HERRAMIENTAS_TERCEROS](docs/HERRAMIENTAS_TERCEROS.md)
- [INFORME_PRUEBAS](docs/INFORME_PRUEBAS.md), [INFORME_AUDITORIA](docs/INFORME_AUDITORIA.md) e
  [INFORME_FINAL](docs/INFORME_FINAL.md): la auditoría de la v3.1
- [REFERENCIAS](docs/REFERENCIAS.md): ISO/IEC 27037, NIST SP 800-86, RFC 3227
- [CHANGELOG](CHANGELOG.md)

## Licencia y contacto

Hecho por Euclides Junior Ángeles Alcántara, 2026. El código es [MIT](LICENSE). Las herramientas
de terceros tienen sus propias licencias.

Web del proyecto:
[euclides-angeles.pages.dev/ambar-forensics](https://euclides-angeles.pages.dev/ambar-forensics/).
Si encuentras un fallo de seguridad, escríbeme a EuclidesJ.Angeles@protonmail.com antes de abrir
un issue. Y no subas evidencias ni registros de casos reales al repo.
