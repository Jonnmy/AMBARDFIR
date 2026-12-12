<p align="center">
  <img src="docs/img/banner.svg" alt="AMBARDFIR: adquisición forense para Windows y Linux" width="100%">
</p>

AMBARDFIR es la herramienta que desarrollé como proyecto final del Tecnólogo en Informática
Forense del ITLA.

La idea es sencilla. Cuando hay que recoger evidencia de un equipo, lo difícil no es solo saber
qué herramienta usar, sino hacerlo siempre en el orden correcto y dejar constancia de cada paso.
AMBARDFIR te da un menú: eliges qué quieres adquirir (la memoria, un disco, un teléfono…) y el
programa llama a la herramienta adecuada, calcula los hashes y lo anota todo para la cadena de
custodia.

Funciona en **Windows** y en **Linux**, y puedes usarlo en español o en inglés.

<p align="center">
  <img src="docs/img/terminal.svg" alt="Arranque de AMBARDFIR en Debian 13: revisión de herramientas y menú principal" width="760">
</p>
<p align="center"><sub>Así arranca en Linux: primero revisa qué herramientas encuentra y luego muestra el menú.</sub></p>

## Qué puedes hacer con él

- Copiar la memoria RAM del equipo, que es lo primero que se pierde si se apaga.
- Recoger de forma rápida los archivos más importantes del sistema (triaje).
- Hacer una imagen exacta de un disco, de una partición o de una memoria USB.
- Adquirir máquinas virtuales, contenedores Docker y datos de un teléfono Android.
- Bloquear la escritura en un disco antes de trabajar con él.

AMBARDFIR no inventa su propio método de copia: usa herramientas que ya conoce cualquiera en el
área, como DumpIt, dc3dd, FTK Imager, KAPE, AVML o UAC. Lo que aporta es que el proceso sea
siempre el mismo, en cualquier equipo.

## Por qué puedes fiarte de lo que guarda

Cada archivo que adquiere lleva su hash, y cada comando que ejecuta queda apuntado con la hora,
la versión de la herramienta y cómo terminó. Los registros se van **sellando en cadena**: si
alguien cambia, recorta o borra una sola línea después, el verificador lo detecta. Los sellos de
Windows y de Linux usan el mismo formato, así que cada sistema puede comprobar los del otro.

También está pensado para los descuidos. Si pulsas CTRL+C a mitad de una copia, no se corta:
pregunta primero. Y si intentas guardar la evidencia en el mismo disco que estás analizando, te
avisa o no te deja.

## Cómo empezar

1. Descarga el repositorio y cópialo a un disco externo. Nunca lo ejecutes desde el equipo que
   vas a analizar.
2. Consigue las herramientas que vayas a usar. No vienen incluidas, porque varias no se pueden
   redistribuir; en [docs/HERRAMIENTAS_TERCEROS.md](docs/HERRAMIENTAS_TERCEROS.md) está de dónde
   bajar cada una y dónde ponerla.
3. Ejecútalo:

```bat
:: Windows, como administrador
Windows\AMBARDFIR.bat
```

```bash
# Linux, cualquier distribución con bash 4 o superior
sudo bash Linux/ambardfir.sh
```

Si falta alguna herramienta no pasa nada: el programa arranca igual, te dice cuál falta y solo
desactiva lo que la necesita. Al salir te muestra un código (el hash del último sello) para
anotarlo en el [formulario de cadena de custodia](docs/FORMULARIO_CADENA_CUSTODIA.md).

La guía paso a paso está en [docs/INSTALACION.md](docs/INSTALACION.md) y
[docs/USO.md](docs/USO.md). Para Linux, en [docs/LINUX.md](docs/LINUX.md).

## ¿Está probado?

Sí, y siempre con material de prueba: memorias USB, discos virtuales, una máquina virtual y
contenedores creados solo para eso, y el emulador de Android. Nunca con discos ni evidencia de
verdad.

- **Windows 11:** se probaron en real la copia de la RAM, una memoria USB de 62 GB, el bloqueo de
  escritura, imágenes E01, la copia de carpetas, KAPE y los discos virtuales.
- **Linux:** funciona en 24 distribuciones (Ubuntu, Debian, Fedora, Kali, Arch, openSUSE,
  AlmaLinux, Oracle Linux y otras), y se hicieron más de cien pruebas reales en Debian.

Todavía faltan por probar algunas cosas: en Windows, las máquinas virtuales, Docker, Android y el CTRL+C; en
Linux, VirtualBox, un teléfono físico y un equipo con Linux instalado directamente (sin máquina
virtual). Los resultados completos, incluidos los errores que se encontraron y cómo se
corrigieron, están en [docs/INFORME_PRUEBAS.md](docs/INFORME_PRUEBAS.md).

## Antes de usarlo en un caso real

- El bloqueo de escritura por software ayuda, pero no sustituye a un bloqueador físico.
- Una copia de la RAM con el equipo encendido nunca es una foto perfecta del momento; el programa
  lo deja anotado junto a la evidencia.
- Es una herramienta académica. Pruébala en tu propio laboratorio antes de confiarle evidencia.

El resto de detalles están en [docs/LIMITACIONES.md](docs/LIMITACIONES.md).

## Contacto

Si encuentras un fallo de seguridad, escríbeme a EuclidesJ.Angeles@protonmail.com en lugar de
abrir un issue público.

Más sobre el proyecto en su sitio: https://euclides-angeles.pages.dev/ambar-forensics/

## Licencia

El código se publica con licencia MIT ([LICENSE](LICENSE)). Las herramientas de terceros tienen
cada una su propia licencia.

— Euclides Junior Ángeles Alcántara, 2026
