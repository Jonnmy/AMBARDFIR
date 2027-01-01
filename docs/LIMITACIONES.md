# Limitaciones

Lo que AMBARDFIR no hace, no garantiza o no se ha probado, con el código de la v3.1.6. Entre paréntesis, el
código del hallazgo relacionado: los RR se explican en el [CHANGELOG](../CHANGELOG.md) y los demás, en
[INFORME_AUDITORIA](INFORME_AUDITORIA.md). Salvo que se diga otra cosa, se refiere a la versión de Windows; lo propio de
la de Linux está en [LINUX.md](LINUX.md#5-limitaciones).

## Sin probar

- Un teléfono Android físico. Los módulos de Android se probaron con el emulador.
- Un disco físico conectado a una VM de Hyper-V.
- Linux instalado en un equipo físico, y discos físicos en Linux. Todo se hizo en WSL.
- En Linux: VBoxManage, un teléfono con root y un destino dentro de un LUKS abierto.
- CTRL+C a mitad de una copia real en Linux. La prueba automática lo pulsa desde un terminal, pero con una herramienta
  simulada.
- Los cambios de la v3.1.2, la v3.1.3 y la v3.1.4 en 19 de las 24 distribuciones de Linux en las que se probó la v3.1. Se
  probaron en Debian 13, Ubuntu 24.04, Oracle Linux 7.9, Fedora 45 y Arch. En Oracle Linux 9.5 solo se pasaron las
  pruebas automáticas de la v3.1.2, en WSL 1.
- El volcado de RAM (AVML, LiME) y el triaje (UAC) de Linux con esas tres versiones. Se probaron con la v3.1.
- La imagen de una partición de Windows sin ser administrador.
- El arreglo de los diarios de la v3.1.5 en un volcado de RAM, una imagen de disco o un triaje completo. Está probado con
  las rutinas del programa y en una sesión de triaje cancelada.
- La v3.1 en un Windows que no sea el 11 y con PowerShell anterior a 5.1. Hay rutas alternativas en el código, pero
  solo se han comprobado con análisis estático.

Las pruebas reales de Windows se hicieron en un solo equipo. No cubren todas las combinaciones de sistema,
herramienta y versión.

## Hashes, registros y custodia

- **Qué prueba el hash.** Que el contenido no cambió desde que se calculó. Que coincide con el origen solo se
  acredita donde se compara con él: relectura del origen en las imágenes de disco, hash que dc3dd y ewfacquire
  calculan al leer, y comparación archivo por archivo en la copia lógica.
- **Sellos.** No detectan que se borren los últimos sellos ni que se rehaga la cadena entera: por eso el hash del
  último se anota fuera del equipo. Lo escrito después del último sello no está protegido y `Caso.txt` no se sella. La
  hora es la del equipo; no hay sellado de tiempo independiente. Lo que sí detectan está en la
  [visión general](PROJECT_OVERVIEW.md#sellos-de-los-registros).
- **Verificar una copia.** Se comprueban los archivos de la carpeta indicada. Lo que se selló fuera del caso y no se
  copió con la misma estructura, como el diario de la raíz, se comprueba en su ruta original, y sale una nota. Si ya no
  está ahí, cuenta como incidencia aunque el resto coincida.
- **Cerrojo de sellado.** Windows y Linux no pueden sellar a la vez la misma carpeta. Un cerrojo de más de 5
  minutos se considera abandonado: se borra y queda anotado en el sello.
- **Motor de hash.** El hash de la evidencia depende de HashMyFiles. Si falta, la adquisición continúa y queda anotado
  que no hay hash.
- **Custodia.** No registra precintos, traspasos ni firmas, y el examinador es texto libre. Para eso está el
  [formulario](FORMULARIO_CADENA_CUSTODIA.md). (F-13)
- **Informe de hash de una carpeta.** Se marca INCOMPLETO si no hay un hash por archivo. Con varias máscaras
  separadas por comas esa comprobación no se hace. (W-18)
- **Diarios de casos anteriores a la v3.1.5.** En Windows pueden tener diarios de evidencia sin sellar, y el verificador
  no lo avisa: solo comprueba lo que se selló. También puede haber eventos de una copia lógica en el diario de otra
  evidencia. El [CHANGELOG](../CHANGELOG.md#v315-31122026) explica cómo comprobarlo.
- **Diario.** Si no se puede escribir, se avisa una vez por archivo y la adquisición continúa. (W-07)
- **Horas.** Sin PowerShell ni WMIC, las marcas son hora local sin zona, y así se etiquetan. (R-10)

## Adquisición en vivo

- **RAM.** Carga un driver en el equipo analizado y lo modifica. El volcado no corresponde a un único instante.
- **Huella.** Cada sesión crea y borra temporales en `%TEMP%`, lanza PowerShell y puede abrir HashMyFiles. (F-15)
- **Orden de volatilidad.** La imagen de disco, KAPE y la copia lógica avisan si no hay un volcado de RAM previo,
  pero no lo impiden. (F-16)
- **Destino.** No se comprueba si está en el equipo analizado, sino si comparte volumen o disco con el origen. Con la RAM
  (unidad del sistema) y la copia lógica se avisa; en la imagen de disco y en KAPE se bloquea, igual que un destino
  dentro de la carpeta o de la VM que se copia. En Docker, Android, la conversión con qemu-img y la memoria de
  VirtualBox no se comprueba. (S-10) Se siguen `subst`, las uniones NTFS, los
  recursos compartidos del propio equipo y los discos virtuales montados, con estas excepciones:
  - los Espacios de almacenamiento y los discos virtuales montados por otros programas no se siguen;
  - si no se puede saber si un servidor es este mismo equipo, lo confirma el operador y queda registrado;
  - sin PowerShell se compara solo la letra de unidad;
  - si el origen es una partición, solo se bloquea esa partición.

## Imagen de disco

- **Bloqueo de escritura.** Es por software (`Set-Disk -IsReadOnly`) y no sustituye a un bloqueador físico. No
  cubre lo escrito antes de activarlo, y sigue activo al cerrar AMBARDFIR: hay que quitarlo a mano. El disco de
  Windows no se puede bloquear. (F-08)
- **Origen encendido o apagado.** Lo declara el operador y se contrasta con los volúmenes montados y el estado
  del disco. No se detectan escrituras en un disco sin volúmenes con letra. Un bloqueador físico no es visible por
  software: consta como declaración del operador. (W-16, R3-06)
- **Relectura del origen.** Con dd se hace siempre; con dc3dd, ewfacquire y FTK Imager se pregunta (Sí por defecto)
  y puede omitirse. Con un disco en uso no es posible comparar.
- **dc3dd.** Los sectores ilegibles dejan la imagen PARCIAL. dc3dd cuenta zonas de error, así que la cifra es un
  mínimo.
- **dd.** Se detiene en el primer error de lectura en lugar de rellenar con ceros. Para discos dañados es mejor
  dc3dd. El `dd.exe` usado devuelve código 0 aunque se corte; lo detecta la comparación de tamaños. (F-11)
- **E01 con ewfacquire.** Sin compresión (FTK Imager sí comprime los suyos). El contenedor (formato EnCase 6)
  guarda solo MD5; el SHA-256 queda en los logs de ewfacquire y ewfverify, que se comparan y se sellan. El formato
  `.Ex01` no se ha medido. (F-10, RR-04)
- **Cifrado.** En los discos físicos, la versión de Windows solo detecta BitLocker, y solo en volúmenes del equipo.
  LUKS, APFS, CoreStorage y VeraCrypt/TrueCrypt solo se buscan en discos virtuales e imágenes RAW (menú 4, opción 5),
  y hace falta `qemu-img`. Se ha probado con cabeceras de LUKS y BitLocker hechas a propósito, no con las demás. El
  detalle del resultado sale en español aunque se elija inglés.
- **Particiones.** Leer una partición en crudo suele exigir administrador. Sin serlo, AMBARDFIR avisa y pregunta si se
  intenta; no se ha probado qué hace cada herramienta en ese caso.

## Copia lógica y triaje

- **Copia lógica.** No es una instantánea: un archivo que cambie durante la copia sale como distinto y la copia
  queda PARCIAL. Los archivos bloqueados pueden no copiarse. Sin administrador no se leen los protegidos por
  permisos, y queda registrado. (F-05, F-06)
- **Log de robocopy.** Usa la página de códigos de la consola y puede mostrar mal la `ñ` y las tildes. Las listas
  SHA-256 conservan los nombres.
- **KAPE.** Es triaje, no una adquisición completa. En la prueba real, KAPE 1.3.0.2 no copió ningún archivo en Windows 11
  build 26300 («Solicitud no compatible»), y AMBARDFIR lo declara FALLIDO. No se han probado otras
  versiones. El veredicto se lee de la línea «Copied X out of Y files»: si KAPE cambia ese formato, el resultado es
  «no verificado». No se registra la versión de `kape.exe` (se identifica por su SHA-256 en el inventario) ni el
  hash de los `.tkape`, y solo se calcula el de un contenedor. (F-14, RR-05)

## Máquinas virtuales

- **Espacio libre.** Se comprueba en QEMU y en VMware en caliente, no en los clones completos ni en las copias de
  discos de VirtualBox y Hyper-V. (S-06)
- **Lectura en caliente** (`qemu-img -U`). La imagen es consistente ante caída, como si se cortara la corriente; no
  equivale a una copia con la VM apagada. (S-11)
- **Hash del origen.** Solo el clon completo lo calcula antes y después. De los discos que están fuera de la
  carpeta de la VM se compara el tamaño con el original, no el hash. (S-04)
- **Clones.** Un disco físico o un archivo que falta deja el clon INCOMPLETO.
- **VirtualBox** reescribe el `.vbox`, el `.vbox-prev` y `VirtualBox.xml` de la VM original al adquirir su disco.
  No se puede evitar con VBoxManage. AMBARDFIR mide los dos primeros antes y después y lo registra.
- **VMware.** Sin PowerShell no se encuentran los discos cuya ruta lleva tildes. Sin `vmrun`, una VM con archivo de
  candado sale como «con candado», porque no se puede saber si está encendida.
- **Hyper-V.** Dos VMs con el mismo nombre no se pueden adquirir: hay que renombrar una.
- Las VMs guardadas en una ruta con `!`, `%` o `^` no están soportadas.

## Contenedores y Android

- **Docker** (Windows). Usa `export`, `cp`, `inspect` y `exec`. No usa `docker logs` ni `docker save`, ni vuelca la
  memoria de los contenedores. `docker exec` modifica el contenedor: queda en el diario, pero no se avisa en
  pantalla.
- **Android.** Es una extracción lógica, sin aislar el teléfono de la red (F-17). Lo que no se puede leer sin root no
  se copia: si falta una parte, la copia queda PARCIAL. Los enlaces simbólicos se cuentan aparte porque `adb` los
  trata de forma distinta según la versión. Si el `.7z` no se puede crear o no pasa la comprobación, se calcula el hash
  de los archivos sueltos.

## Consola y entorno

- **CTRL+BREAK** corta la herramienta sin preguntar, porque Windows se lo entrega también a ella. La operación queda
  como interrumpida y parcial. Cerrar la ventana también la corta.
- **PowerShell.** Los scripts principales están escritos para 2.0 o posterior; la evaluación de cifrado necesita 3.0
  y el listado de discos de VMs, 5.0. Solo se ha ejecutado con 5.1. Sin PowerShell no hay sellos ni protección de
  CTRL+C. (W-17, W-19)
- **Rutas.** AMBARDFIR no arranca desde una ruta con `!`, y el destino no admite `!`, `%` ni `^`. En el origen de la
  copia lógica sí se admiten. En carpetas muy profundas, algunos archivos de KAPE superan los 260 caracteres.
- **Nombres.** Los nombres de salida se sanean y se recortan a 64 caracteres. El diario conserva el original.

## Normas

AMBARDFIR no declara cumplir ninguna norma ISO ni UNE. Las guías consultadas, y lo que no se ha contrastado con el texto
oficial, están en [REFERENCIAS](REFERENCIAS.md). (F-18, R-F16)
