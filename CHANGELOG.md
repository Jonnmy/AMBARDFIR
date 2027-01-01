# Cambios

La versión actual es la **v3.1.6**.

| Versión | Fecha | Qué trae |
|---|---|---|
| [v3.1.6](#v316-01012027) | 01/01/2027 | Comentarios del código de Windows y documentación; el programa no cambia |
| [v3.1.5](#v315-31122026) | 31/12/2026 | Dos fallos del diario de eventos en Windows |
| [v3.1.4](#v314-26122026) | 26/12/2026 | Ocho fallos que salieron al contrastar la documentación con el código |
| [v3.1.3](#v313-26122026) | 26/12/2026 | Seis fallos de VMs, Docker y ADB en Windows, vistos en pruebas reales |
| [v3.1.2](#v312-26122026) | 26/12/2026 | Revisión de los resultados que se daban por buenos sin comprobarlos |
| [v3.1.1](#v311-21122026) | 21/12/2026 | SHA-256 siempre y copia lógica verificada contra el origen |
| [v3.1](#v31-29112026) | 29/11/2026 | Versión para Linux, sellos encadenados y arreglos de la auditoría |
| [v3.0](#v30-agosto-de-2026) | agosto de 2026 | Primera versión completa, solo para Windows |

Desde la v3.1, cada versión tiene su etiqueta en Git. El programa muestra «v3.1» en toda la serie 3.1.x.

Después de la v3.1.6 ha cambiado la documentación, no AMBARDFIR. Los informes originales de la auditoría y el archivo
`NOTICE` ya no están en `main`, pero siguen en la etiqueta v3.1.6. El manifiesto de herramientas está ahora en `Pruebas`, y
`Verificar-Herramientas.ps1` lo busca ahí. Si no lo encuentra o no tiene ningún hash, ese script para y termina con código
2; antes decía «Incidencias: 0» y terminaba con código 0.

Los códigos (W-01, S-20, RR-05…) identifican hallazgos y los usan también los comentarios del código. Los
RR se explican en los arreglos del 28/11/2026; los demás, en
[docs/INFORME_AUDITORIA.md](docs/INFORME_AUDITORIA.md). Los que van detrás de «Prueba» o «Pruebas» (F-36, P-05…) son de
pruebas y llevan otra numeración: el hallazgo F-10 no tiene relación con la prueba F-10.

## v3.1.6 (01/01/2027)

Comentarios y documentación. El programa hace lo mismo que la v3.1.5: sin contar los comentarios, `AMBARDFIR.bat` es
igual línea a línea. Cambia su SHA-256, y por eso lleva otra versión. El código de Linux es el de la v3.1.4.

### Código de Windows

- Varios comentarios contaban cómo era el código antes sin que eso ayudara a entenderlo. Ahora explican cómo funciona y
  por qué. Los que describen un fallo que puede volver se quedan como estaban.
- Los que se repetían palabra por palabra, como el de las respuestas `Y` y `S` (veinte veces), se explican una sola vez.
- Tres atribuían a la ISO/IEC 27041 algo que no se ha contrastado, y otros tres citaban esa clase de normas como motivo
  de una decisión del proyecto. Se quitan las citas.
- Se corrigen los que nombraban un `setup-tools.bat` que no existe y los que decían que el inventario de herramientas se
  genera al anotar el primer comando. Desde la v3.1 se genera antes de ejecutarlo.

`AMBARDFIR.bat` pasa de 19 739 a 19 614 líneas.

### Documentación

- Los requisitos de Windows están ahora en [docs/INSTALACION.md](docs/INSTALACION.md).
- Se retira el informe final, que repetía la visión general, la auditoría y el informe de pruebas. Sigue en la etiqueta
  de la v3.1.5.
- La documentación tiene un [índice](docs/README.md) y explica las dos numeraciones, la de hallazgos y la de pruebas.

### Pruebas

- Windows: 7/7 estáticas y 83 de 86 funcionales (86 de 86 con `qemu-img`).
- En real, sin administrador y con datos inventados: una conversión de disco seguida de una copia lógica, y una copia
  lógica con el programa en inglés. Detalle en [docs/INFORME_PRUEBAS.md](docs/INFORME_PRUEBAS.md), apartado 5.10.
- No se repitieron las de Linux ni las de sellos cruzados, porque WSL no arranca en el equipo.

## v3.1.5 (31/12/2026)

Dos fallos del diario de eventos en Windows. El primero salió al preparar las sesiones de la documentación y el segundo,
al buscar la causa. En Linux no existían y su código no cambia.

### Windows

- Al volver a un menú, AMBARDFIR seguía apuntando a la carpeta de la última evidencia, y lo que se hacía después podía
  acabar en el diario de esa evidencia. En la copia lógica pasaba con todos sus eventos, y con la salida que consta en
  el registro de comandos. Ahora cada menú empieza sin carpeta y la copia lógica tiene su propio
  `Forensic_Journal.log`, junto a sus informes.
- Algunos diarios se quedaban sin sellar, y el verificador respondía CORRECTO aunque se hubieran cambiado. Ocurría
  cuando se anotaba algo en la carpeta de la evidencia antes de crear la del módulo: el aviso de destino en el mismo
  disco del volcado de RAM, el destino bloqueado del triaje con KAPE o el nombre rechazado de una imagen de disco.
  Ahora un diario entra en la lista de sellado en cuanto se escribe en él.

Los sellos hechos con versiones anteriores siguen valiendo, pero no cubren esos diarios. Para saber si uno quedó
sellado, busca su ruta en `Forensic_Seals.jsonl`.

### Pruebas

- Windows: 7/7 estáticas y 83 de 86 funcionales (86 de 86 con `qemu-img`). F-86 es nueva y falla con el código de la
  v3.1.4.
- En real, sin administrador y con datos inventados: una conversión de disco seguida de una copia lógica, una copia
  lógica sola y un triaje cancelado antes de ejecutar KAPE. La primera y la última se hicieron también con la v3.1.4.
  Detalle en [docs/INFORME_PRUEBAS.md](docs/INFORME_PRUEBAS.md), apartado 5.9.
- No se repitieron las pruebas de Linux ni las de sellos cruzados, porque WSL no arranca en el equipo. Tampoco un
  volcado de RAM ni una imagen de disco.

## v3.1.4 (26/12/2026)

Ocho fallos que salieron al contrastar la documentación con el código.

### Windows y Linux

- El verificador de sellos podía dar por buena una copia alterada. Los sellos guardan rutas completas y, si los
  originales seguían en su sitio, se comprobaban ellos y no la copia. Ahora comprueba siempre la carpeta que se le
  indica, dice dónde se selló y avisa de lo que ha tenido que buscar fuera de ella. También avisa si el cambio de
  ruta indicado no coincide con nada, y si está mal escrito da error de uso. Los sellos ya hechos siguen valiendo.

### Windows

- Al salir, la ventana se cerraba con el hash del último sello recién escrito y no daba tiempo a anotarlo. Ahora
  espera una tecla.
- La revisión de cifrado de discos virtuales e imágenes RAW (LUKS, BitLocker, APFS…) estaba en el programa, pero
  ningún menú llevaba a ella. Está en Máquinas virtuales, opción 5.
- Sin administrador, el menú decía que una partición se podía adquirir igual. Ahora avisa de que lo normal es que
  falle y pregunta si se intenta. El aviso de los discos físicos remite a la copia lógica.
- Android y Docker: si el `.7z` no se podía crear o no pasaba la comprobación, los archivos sueltos se quedaban sin
  hash.
- `Verificar-Sellos.bat`, llamado desde PowerShell, perdía el cambio de ruta sin decirlo.

### Linux

- LiME salía como no disponible en la revisión inicial y en el inventario aunque el módulo estuviera en su carpeta.
  Ahora consta con su SHA-256 y el kernel para el que se compiló.
- `AMB_SEAL_LOCK_WAIT` se perdía al aceptar el relanzamiento con `sudo`.

### Documentación

- README y guías reescritos y contrastados con el código. Se corrigen, entre otros, el nombre por defecto del
  volcado de RAM, las herramientas disponibles para una partición, el alcance de la revisión de cifrado en
  Windows y los casos en los que no se comprueba el destino.
- LIMITACIONES describe el estado actual y separa lo que está sin probar.
- Se retiran las notas de preparación de la defensa.

### Pruebas

- Windows: 7/7 estáticas y 82 de 85 funcionales (85 de 85 con `qemu-img`). F-83, F-84 y F-85 son nuevas y F-75
  tiene más casos.
- Linux: 71/71 funcionales y 5/5 de CTRL+C en Debian 13, Ubuntu 24.04, Oracle Linux 7.9, Fedora 45 y Arch. F-70,
  F-71 y F-72 son nuevas.
- Sellos entre Windows y Linux: 10/10. X-10 es nueva.
- En real: sesiones completas en español y en inglés con discos sintéticos, y el relanzamiento con
  `sudo` en Debian, Ubuntu y Oracle Linux 7.9. Las adquisiciones no se repitieron. El detalle está en
  [INFORME_PRUEBAS.md](docs/INFORME_PRUEBAS.md), apartado 5.7.

## v3.1.3 (26/12/2026)

En la v3.1.2, los arreglos de VMware, VirtualBox, Hyper-V, Docker y Android solo se habían probado con
herramientas simuladas. Al repetirlos contra VMs, contenedores y un emulador salieron seis fallos en la
versión de Windows:

- VirtualBox: ni la memoria de una VM guardada (`.sav`) ni los archivos de sus snapshots se copiaban
  nunca. AMBARDFIR le preguntaba a VBoxManage por `SnapshotFolder` y la propiedad se llama `SnapFldr`.
  El VBoxManage falso de las pruebas usaba el mismo nombre equivocado, así que pasaban.
- VirtualBox: dos avisos no llegaban a salir, el de que no se encontró el `.vbox` y el de que no se
  encontró la carpeta de snapshots. Ahora salen y quedan en el diario.
- VirtualBox: AMBARDFIR se cerraba al elegir el formato de salida del disco.
- VMware: el clon completo copiaba también los candados `.lck` y luego VMware no podía abrirlo.
- Clones de VMware y VirtualBox: algunos archivos se copiaban sin hash (los logs y el `nvram`). Ahora se
  calcula el de todos.
- Docker y ADB: `docker_inspect.json` y la ficha que identifica el teléfono se quedaban sin hash.

### Pruebas

- Windows: 7/7 estáticas y 80 de 82 funcionales (82 de 82 con `qemu-img`). P-06, P-07 y F-82 son
  nuevas, y F-68, F-69 y F-75 tienen más casos. P-06 y P-07 buscan en todo el código los dos errores de
  batch que causaban el cierre y los avisos perdidos.
- Linux: 68/68 funcionales y 5/5 de CTRL+C en Debian 13, Ubuntu 24.04, Oracle Linux 7.9, Fedora 45 y
  Arch, en WSL 2, y las adquisiciones con dispositivos loop. El código de Linux no cambia.
- En real: VMware, VirtualBox, Hyper-V, Docker y el emulador de Android en Windows; Docker, Podman, KVM,
  LUKS y el emulador en Linux. La lista está en [INFORME_PRUEBAS.md](docs/INFORME_PRUEBAS.md), apartado 5.6.

## v3.1.2 (26/12/2026)

Revisión completa del código en busca de casos en los que AMBARDFIR daba algo por bueno sin haberlo
comprobado, o en los que una evidencia podía sobrescribir a otra. La mayoría estaba en los módulos con
menos pruebas reales.

### Windows

- Imagen de disco: el resultado se decide antes de calcular el hash. Si la imagen mide menos que el
  origen, hay sectores que no se pudieron leer, la herramienta da error o `ewfverify` o FTK no
  coinciden, queda PARCIAL con el motivo. `dd` devuelve 0 aunque se corte a la mitad y antes se daba
  por buena.
- RAM: un volcado abortado, con error o más pequeño que la memoria del equipo queda marcado como
  parcial. Antes decía "finalizado correctamente".
- Destino: antes solo se comparaba la letra de la unidad. Ahora se busca el disco real, así que también
  se detectan la IP del propio equipo, `localhost.`, `subst`, las uniones NTFS y los discos virtuales
  montados cuyo archivo está en el disco de origen. Tampoco se puede guardar dentro de la carpeta de
  la VM que se está copiando.
- VMware: el clon completo cerraba AMBARDFIR; una VM suspendida salía como apagada; si se rechazaba
  la suspensión copiaba la memoria igual y decía que la VM ya estaba suspendida; "reconstruir un
  snapshot" podía entregar el estado actual. Además, el clon avisa de lo que falta y copia los discos y
  la memoria que estén fuera de la carpeta de la VM.
- VirtualBox: dos discos externos con el mismo nombre se pisaban, de un VMDK en varias piezas solo se
  copiaba el descriptor y al pedir el disco de un snapshot siempre salía el primero.
- Hyper-V: fallaba con tildes en el nombre de la VM, dos discos con el mismo nombre se pisaban, se
  copiaba configuración de otras VMs y una VM en pausa acababa encendida. Si la RAM no se llega a
  copiar, ya no arranca la VM por defecto, porque se perdería.
- QEMU: un VHD creado por VirtualBox salía recortado y un VHD diferencial se convertía con ceros. El
  primero sale ahora con su tamaño y el segundo se rechaza.
- Docker y ADB: una segunda adquisición no pisa la primera; se copian los archivos montados sueltos y
  el contenido de los enlaces; si `docker inspect` falla ya no dice que no hay montajes; y si `adb` se
  salta archivos la copia queda PARCIAL. Si no se puede comparar con el teléfono, consta como SIN
  VERIFICAR.
- Hash: un informe que ya existe no se sobrescribe, y la cabecera dice si lo hasheado está PARCIAL o
  NO VERIFICADO.
- CTRL+BREAK mata la herramienta y no se puede evitar; antes constaba como éxito y ahora como
  interrumpida.
- CTRL+C otra vez con la pregunta de abortar abierta: el envoltorio se cerraba sin contestar, constaba
  "Éxito" y la herramienta seguía copiando sola. Salió al probarlo en real con una copia de 6,7 GB. Ahora
  la herramienta espera parada hasta que contestas, y un envoltorio que muere a medias cuenta como error.
- Registros: los comandos de más de 1023 caracteres se guardan enteros, la hora UTC aguanta un cambio
  del reloj y dos casos con el mismo principio de nombre ya no comparten carpeta. `Verificar-Sellos`
  avisa si la última sesión no se cerró bien o si hay líneas sin sellar.
- Bloqueo de escritura: no deja bloquear el disco de Windows, y solo dice "desbloqueado" si lo ha
  vuelto a leer.

### Linux

- Un hash que no termina cuenta como SIN VERIFICAR, nunca como distinto ni como bueno, y se leen los
  sectores ilegibles del log de dc3dd, dcfldd y ewfacquire.
- VMs: se conservan los nombres y las subcarpetas, se copian los discos base de un snapshot y se dice
  qué falta (discos en otra carpeta, físicos o de bloque). Contestar a un CTRL+C a mitad de la copia
  podía saltarse archivos.
- Volcado de RAM más pequeño que la memoria: PARCIAL.
- `adb pull` se compara con la lista de archivos del teléfono.
- Si se cierra el terminal con un contenedor en pausa, se reanuda.
- `verificar_sellos.sh` avisa de lo que quedó sin sellar, igual que en Windows.

### Pruebas

- Windows: 5/5 estáticas y 79 de 81 funcionales (81 de 81 con `qemu-img`). F-63 a F-81 son nuevas.
- Linux: 68/68 funcionales en Oracle Linux 7.9 (bash 4.2) y 9.5 (bash 5.1), las dos en WSL 1. F-56 a
  F-69 son nuevas, y también I-05 (CTRL+C repetido). En Debian, Ubuntu, Fedora y Arch, y con dispositivos loop, no se han repetido: el
  equipo tenía la virtualización apagada en la BIOS y WSL 2 no arrancaba.
- En real, sobre discos virtuales de prueba: una imagen con cada herramienta (dc3dd, dd, ewfacquire y
  FTK Imager), el bloqueo del destino y el CTRL+C repetido.
- Los arreglos de VMware, VirtualBox, Hyper-V, Docker y ADB solo están probados con herramientas
  simuladas o con archivos de prueba. Falta repetirlos con VMs de verdad.

### Arreglos del 22/12/2026

Fallos de la v3.1.1 que sus pruebas no cubrían, todos en Windows:

- Copia lógica de un solo archivo:
  - con `!` en el nombre se buscaba otro nombre, no se copiaba nada y la copia salía COMPLETA (0 de 0
    archivos); con `!` en la carpeta tampoco copiaba, aunque quedaba NO VERIFICADA. Ahora se copia
    bien, y si el archivo no se encuentra nunca sale COMPLETA;
  - si el archivo estaba en la raíz de una unidad, la copia era correcta pero quedaba NO VERIFICADA.
    Era una regresión del arreglo de `C:\.` del 21/12;
  - "subir un nivel" y el diario perdían los `!` de la ruta de origen.
- Un destino con `!`, `%` o `^` se rechaza: `cmd.exe` altera esos signos y la evidencia acababa en
  otra carpeta.
- Clones completos: VMware y Hyper-V anunciaban tres listas de hash sin comprobar que existieran (con
  una VM de VMware en uso falta la primera), y VirtualBox decía que faltaban "por decisión del
  operador". Ahora se comprueba en los tres. En Hyper-V la lista de antes no incluía `.avhd`, `.vhds`
  ni `.vmgs` y la de después sí.
- Clon completo de VirtualBox: si falta un disco de la cadena, se dice en pantalla y en el diario que
  el clon está INCOMPLETO.
- Un `.vbox` que no se puede leer cuenta como NO MEDIDO, no como "sin cambios".
- El informe de conversión de `qemu-img` ya no dice que el hash es opcional.

#### Pruebas

- Windows 5/5 estáticas y 61 de 62 funcionales (62 de 62 con `qemu-img`). El código de
  Linux no cambia; se repitieron sus pruebas en las mismas cinco distribuciones. Las funcionales de
  Windows usan ahora su propio `%TEMP%` y el `PATH` de AMBARDFIR: lanzadas desde Git Bash, o dos a la
  vez, daban fallos falsos. En real se repitió la copia de un solo archivo, el rechazo del destino y el
  clon completo de VirtualBox, con la cadena entera y con un disco de menos.

## v3.1.1 (21/12/2026)

- SHA-256 siempre, en Windows y en Linux. MD5 y SHA-1 solo como hashes extra; ya no hay opción de
  no hashear.
- Copia lógica verificada contra el origen: lista SHA-256 de cada archivo antes de copiar,
  comparación con la copia al terminar, COMPLETA solo si coincide todo. robocopy con
  `/DCOPY:DAT /XJ` y, como administrador, `/B /COPYALL`. tar con `--hard-dereference`.
- dd: relectura automática del origen y comparación con la imagen. dc3dd, dcfldd, ewfacquire y FTK
  Imager ofrecen la relectura con Sí por defecto.
- Cerrojo de sellado común a Windows y Linux (`Forensic_Seals.lock`).
- Linux avisa si no puede escribir el diario.
- La copia lógica de la raíz de una unidad (`C:\`) copiaba la carpeta actual de esa unidad: ahora
  se le pasa `C:\.` a robocopy.
- Linux: la prueba real con un LV sobre un disco loop (R2-11) mostró que el arreglo del 13/12 para
  LVM no funcionaba con el `lsblk` real, solo con el simulado. Ahora se filtra por tipo de
  dispositivo y la prueba simulada imita la salida real.
- Pruebas reales nuevas: Linux con dispositivos loop (dd, dc3dd, dcfldd, E01 en dos segmentos,
  rsync, tar, destino en el disco de origen, sellos) y Windows con una VM de VirtualBox, el emulador
  de Android, robocopy y `qemu-img`. Docker en Windows no se pudo probar: Docker Desktop no arrancaba.
- Lo que salió en las pruebas reales de Windows, ya arreglado:
  - una VM apagada se veía como "estado transitorio" y no se podía adquirir (el `^` de
    `findstr "^VMState="` se perdía con la expansión retardada);
  - se pedía UAC dos veces al arrancar sin elevar;
  - con `Ñ` o tildes en el nombre de la VM, la imagen RAW se quedaba sin hash: `findstr` lee ahora
    los archivos por la entrada estándar;
  - el clon completo no copiaba el disco padre si estaba fuera de la carpeta de la VM;
  - VirtualBox reescribe el `.vbox` y el `.vbox-prev` de la VM de origen; ahora se toma su huella
    antes y después y el cambio queda en el diario y en el sello;
  - un `adb pull` que no copiaba nada se daba por adquirido;
  - robocopy: se registra su código real, el testigo de copia parcial entra en el sello y el
    navegador de origen muestra bien los nombres con `!` y `^`;
  - el menú dice "Docker (motor parado)" si el motor no responde.

### Documentación

- Las citas de la SP 800-86 se comprobaron en el PDF oficial; las de la ISO 27037
  quedan marcadas como no contrastadas.

### Pruebas

- Windows 5/5 estáticas y 58 de 59 funcionales (59 de 59 con `qemu-img`); Linux 54/54 y
  4/4 en Debian, Ubuntu 24.04, Oracle Linux 7.9, Fedora 45 y Arch; sellos cruzados 9/9. Dos pruebas
  de Linux usaban `cmp`, que Arch no trae sin diffutils: ahora comparan con bash.

### Arreglos del 13/12/2026

Resultado de la revisión del 12 y 13/12/2026 (N1…N11 en Windows, L1…L15 en Linux). Detalle en
[docs/INFORME_AUDITORIA.md](docs/INFORME_AUDITORIA.md), apartado «Auditoría integral».

#### Windows

- `% ! ^ & ( )` en el nombre del caso ya no cambian la ruta;
- en la imagen de disco, un destino UNC al propio equipo se bloquea igual que una ruta local;
- ya no aparece "finalizado correctamente" con una imagen vacía, inexistente o incompleta;
- un reintento usa una carpeta nueva y no pisa la imagen parcial;
- los logs de ewfacquire y robocopy e `IMG_VERIFICACION.txt` entran en el sellado;
- sin cerrojo no se escribe el sello;
- la conversión de Hyper-V no sobrescribe;
- KAPE sanea el nombre y no reutiliza una carpeta ocupada;
- las horas locales ya no se etiquetan como UTC;
- `ewfverify.exe` entra en el inventario;
- si el diario no se puede escribir, se avisa;
- cancelar el UAC ya no cierra la sesión sin decir nada.

#### Linux

- LiME recibe la ruta entre comillas (antes, un espacio la cortaba);
- un destino en LVM, LUKS o md sobre el disco de origen se bloquea;
- CTRL+C, TERM y HUP marcan el informe y sellan antes de salir;
- se hashean todos los segmentos E01;
- sin `ewfverify` queda NO VERIFICADO;
- Docker y ADB registran el código real de cada comando;
- no se escribe nada en un destino que luego se bloquea;
- `verificar_sellos.sh --esperado <hash>`.
- Ahora exige GNU coreutils y findutils: con busybox no funcionaba bien.

#### Pruebas

- Windows 5/5 estáticas y 45 de 46 funcionales (F-27 necesita `qemu-img`); Linux 46/46 y
  4/4 en cinco distribuciones; sellos cruzados 7/7. El resumen de `Test-Funcional.ps1` ya no cuenta
  como aprobadas las pruebas que no se ejecutan.

## v3.1 (29/11/2026)

### Versión para Linux

Nueva carpeta `Linux/`: los mismos menús y protecciones que en Windows, en bash 4+ y con herramientas de
Linux, sin depender de una distribución concreta. Ver [docs/LINUX.md](docs/LINUX.md).

- Diario en UTC con el examinador, en el mismo formato que Windows, y registro de comandos con el código
  de salida real. Inventario SHA-256 de las herramientas y del propio código. Cada herramienta
  indica si viene de tu medio o del sistema analizado.
- Sellos encadenados compatibles byte a byte con `journal_seal.ps1`. Una cadena puede mezclar sellos
  de los dos sistemas y cada uno verifica los del otro (`Test-SellosCruzados.ps1`).
- Las mismas protecciones:
  - CTRL+C pregunta antes de cortar; la herramienta corre en su propio grupo de procesos.
  - Nunca se sobrescribe una evidencia.
  - Si el destino está en el disco de origen, se bloquea (imagen, triaje) o se avisa (RAM, copia
    lógica).
  - Se comprueba el espacio libre, queda un aviso si la adquisición queda a medias, y el hash es
    SHA-256 por defecto.
- Módulos:
  - RAM: AVML (detecta si es la versión nueva o la antigua) o LiME.
  - Triaje: UAC; el resultado se lee de su log.
  - Imagen: dc3dd, dcfldd, dd o ewfacquire. Se comprueba el tamaño, se pasa `ewfverify`, se compara
    con el hash que calculó la herramienta al leer el origen y se puede volver a leer el origen.
  - Copia lógica: rsync o tar, con un listado de metadatos antes de copiar.
  - Cifrado: LUKS, BitLocker, APFS y mapeos abiertos.
  - VMs: virsh, qemu-img, VBoxManage y copia verificada.
  - Contenedores (docker o podman), Android (adb) y bloqueo de escritura (`blockdev --setro`,
    verificado).
- Fallos que salieron en las pruebas reales y ya están arreglados:
  - El aviso de origen montado no saltaba (`lsblk` recibía `loop0` en vez de `/dev/loop0`), y si
    rechazabas una adquisición en vivo no quedaba en el diario.
  - AVML 0.21 exige el subcomando `acquire`.
  - UAC 3.4.0 solo funciona si se ejecuta desde su carpeta.
- Fallos que salieron al probar en 24 distribuciones:
  - Sin `awk` (la imagen de Fedora para WSL no lo trae) los sellos salían mal sin avisar. Ahora
    AMBARDFIR comprueba sus utilidades imprescindibles y no arranca si falta alguna.
  - `setsid -w` no existe en util-linux 2.23 (Oracle Linux 7.9). Ahora se usa el control de trabajos
    de bash.
- Fallos que salieron al probar en real libvirt/KVM, podman y adb (con el emulador):
  - La copia de discos de libvirt no encontraba ningún disco, por la sangría de `domblklist`.
  - El módulo de contenedores acababa con "id: unbound variable", porque una variable local tapaba
    la de fuera.
  - Repetir la adquisición del mismo objetivo sobrescribía metadatos ya sellados de VMs, contenedores
    y Android. Para eso está ahora `prefijo_unico`.
  - `adb shell` consumía lo que escribía el examinador.
  - Un `adb pull` sin permiso (código 0, "0 files pulled") se daba por bueno.
- `acquire` le pasa `</dev/null` a la herramienta en los dos modos (`setsid -w` y `set -m`).
- Nueva prueba `Linux/Pruebas/test_interrupcion.sh`, que hace un CTRL+C real desde un terminal:
  - El terminal lo crea `script` (util-linux) o, si no está, python3.
  - La herramienta de prueba recupera SIGINT con `env --default-signal=INT` o, en coreutils
    antiguo, con `timeout --foreground`.
  - Sustituye a una primera versión en Python que no iba en las distribuciones sin python3 y no
    detectaba un fallo de aislamiento. Con una copia sin aislamiento falla 4/4, como debe.
- Más pruebas: Fedora 44/45 con `gawk` (32/32), shellcheck en las 24 distribuciones (E-08) y docker
  en real (R-43, 12/12).
- `.gitattributes`: `*.sh` y `*.py` con LF. `.gitignore`: ignora `Linux/herramientas/*` menos su
  README.

### Fusión de las dos líneas de desarrollo (29/11/2026)

La auditoría partió de la versión del 20/08/2026 y este repositorio ya tenía arreglos posteriores, del
16/10/2026. Se fusionaron las dos líneas. Lo que entra del repositorio:

- `cmd /d` (sin el AutoRun del registro) al sacar la secuencia ESC, al relanzar en OpenConsole, en
  `launch_noctrlc.ps1`, en `forensic_wrapper.ps1` y en el camino sin PowerShell de `:ACQUIRE`.
- KAPE: el origen se normaliza (`C` o `C:\` pasan a `C:`) y un destino en el mismo volumen que el
  origen se bloquea (usa `:ADQ_CHECK_DEST_NOT_SOURCE`). Sigue también el aviso de la v3.1
  (`:WARN_DEST_SAME_VOLUME`), que detecta un UNC al propio equipo. Prueba F-38.
- KAPE: solo se mueven junto a la evidencia los ConsoleLog nuevos de esa ejecución; los de otros
  casos no se tocan. El resultado de RR-05 se lee de ahí. Prueba F-39.
- Si el volcado de RAM sale con 0 bytes, queda apuntado en el diario.
- Imagen de partición: la letra de unidad se normaliza antes de formar `\\.\X:` (`C:\` daba
  `\\.\C:\`, que es la raíz del sistema de archivos y las herramientas de imagen no la abren).
- `:SANITIZE_NAME_IN` (Docker, ADB, snapshot de VirtualBox) y `:VBOX_PARSE_VM_LINE_IN` (las VMs con
  espacios en el nombre no salían en la lista).
- Docker: `ls` y `test` reciben la ruta como argumento directo de `docker exec`, sin shell.
- Inventario de herramientas: solo con HashMyFiles, el mismo que hashea la evidencia. Se quita el
  plan B con Get-FileHash del equipo analizado.
- Textos en inglés de Hyper-V, VMware y VirtualBox, `-Lang` en el wrapper, extensión exacta al
  buscar discos virtuales (los .vhdx salían dos veces) y `findstr` con "bytes libres" para Windows en
  español.

Donde las dos arreglaban lo mismo se conserva la v3.1: auto-elevación (ruta por entorno), menú de
KAPE (ruta del resultado por argumento), adquisición en caliente de VMware (nunca se borra una imagen
anterior, R-F09), Hyper-V, ADB, subir de carpeta en Docker/ADB y `:TIMEDIFF`. El aviso
`:RAM_DEST_SYSDRIVE` del repositorio no entra: el de la v3.1 en ese mismo punto ya cubre el caso,
además del UNC al propio equipo, y con los dos preguntaba lo mismo dos veces.

### Arreglos de las primeras pruebas reales (28/11/2026)

Salieron al adquirir la RAM de un equipo de 32 GB, un USB de 62 GB y dos discos virtuales de prueba
([docs/INFORME_PRUEBAS.md](docs/INFORME_PRUEBAS.md), apartado 5). Los códigos RR-xx no tienen que ver con
los R-xx de la segunda auditoría. Ninguno cambia lo que lee o escribe una herramienta de imagen.

- **RR-01** Espacio libre y tamaño de partición sin wmic (Windows 11 reciente). La consulta
  `-Filter \"DeviceID='X:'\"` dentro de `for /f` volvía vacía y el aviso decía "NO se pudo
  comprobar el espacio libre… libre=0 bytes" con 691 GB libres. Ahora usa `IO.DriveInfo`
  (PowerShell 2.0+). Prueba F-33.
- **RR-02** Salía "TAMAÑO DISTINTO… puede estar TRUNCADA" después de una imagen dc3dd perfecta.
  `Win32_DiskDrive.Size` redondea por geometría CHS (61 985 710 080 frente a los 61 991 813 120 bytes
  reales). Ahora el tamaño del disco se toma de `Get-Disk`, que es exacto. Si solo hay WMI, la cifra
  se marca como aproximada y una imagen más grande se da como "no es truncado". Prueba F-32.
- **RR-03** El diario decía que ponía el examinador "en cada asiento", pero solo ponía la cuenta del
  sistema. Ahora la cabecera lleva `[Examinador: …]`. Prueba F-31 ampliada.
- **RR-04** (solo textos) El menú y el diario decían que el `.E01` guardaba un "SHA-256 interno" y
  que ewfverify comprobaba "los digests guardados", SHA-256 incluido. Medido con `ewfinfo` y
  `ewfverify` 20230405 sobre el E01 real: en EWF1 el contenedor solo guarda MD5, y el SHA-256 queda en
  los logs. También se cambia "contenedor comprimido" (falso con `-c none`) por "contenedor EWF".
- **RR-05** KAPE daba éxito cuando no había copiado nada. En el equipo de pruebas, KAPE 1.3.0.2 salió con
  código 0 después de copiar 0 de 1 319 archivos (su librería RawDiskLib respondía "Solicitud no
  compatible" en Windows 11 build 26300). Dejó un zip de 1 151 bytes y AMBARDFIR decía "Extracción
  completada exitosamente". Ahora el resultado sale del recuento del ConsoleLog ("Copied X out of Y
  files… File copy errors: E"): FALLIDO si X = 0, PARCIAL si E > 0 y NO verificado si falta esa
  línea. El contenedor se sigue hasheando y no se borra nada. Prueba F-34.
- **RR-05b** Después de `ewfverify` se compara automáticamente el SHA-256 que ewfacquire apuntó en su log (al
  leer el origen) con el que ewfverify apuntó en el suyo (al releer el contenedor): COINCIDENTE,
  DISTINTO o NO comparado. Solo lee los logs. Prueba F-35.
- **RR-06** (grave) Si el destino terminaba en barra, como la raíz de una unidad (`E:\`), la ruta
  quedaba `E:\\Host\…`, y con doble barra cmd falla en `dir`, `del` y `ren`. Medido en un disco
  virtual: la protección contra sobrescritura (W-01) no veía la imagen anterior y quedaba un
  `_test_write.tmp` en la carpeta de la evidencia. Ahora la barra final se quita después de validar
  el destino, en los 21 sitios donde se pide uno. Prueba F-36.
- **RR-07** Un destino lleno de verdad (0 bytes libres) salía como "NO se pudo comprobar el espacio
  libre", porque 0 también significaba "no lo pude leer". Ahora "no lo pude leer" es un valor vacío y
  0 bytes da el aviso de falta de espacio.
- **RR-08** Si la imagen de disco fallaba o se abortaba (lo medí con dc3dd y "No space left on
  device"), la imagen cortada se quedaba con el nombre de una normal. Ahora se deja al lado un
  `<nombre>_PARCIAL_<fechaUTC>.txt` con los archivos y sus tamaños. La imagen no se renombra ni se
  toca. Prueba F-37.

### Auditoría de la v3.0 (15–23/11/2026)

Punto de partida: `AMBARDFIR.bat` v3.0 (SHA-256
`F07ED4E45FE4BFB423BC469B99A8633C483960FE5D867134BC7714ECA1CB5ADA`).
En el código, los cambios de esta auditoría suelen llevar la marca `[v3.1 - AUD <ID>]`, con el código del hallazgo en
[docs/INFORME_AUDITORIA.md](docs/INFORME_AUDITORIA.md). Los posteriores usan otras: `[v3.1 - PRUEBA REAL <ID>]`,
`[fix <ID>]` o la versión, como `[v3.1.2]`. Las marcas ayudan a localizar un cambio, pero la lista es la de este archivo.

#### Adquisición

- **W-01** Ya no se sobrescribe nada. En la RAM (incluidos los `.bin/.json` de DumpIt), en la imagen
  de disco (si la carpeta de la imagen no está vacía) y en la copia lógica (si el nombre ya existe).
  En RAM, si `memdump.raw` existe, el nombre por defecto pasa a `memdump_<fechaUTC>.raw`. Antes un
  segundo volcado podía pisar el primero y, si la herramienta fallaba, el volcado viejo se apuntaba
  como el nuevo.
- **F-04** robocopy con `/R:1 /W:1` (antes, ante un archivo bloqueado, reintentaba 1 000 000 de
  veces cada 30 s). Si la copia falla a medias se marca como PARCIAL (`<nombre>_COPIA_PARCIAL.txt`)
  y ofrece calcular el hash de lo copiado.
- **F-03/W-06** Nueva subrutina `:WARN_DEST_SAME_VOLUME`: en RAM, copia lógica y KAPE, si el destino
  está en el mismo volumen que el origen avisa y pide confirmar, y queda registrado.
- **R-F05** Copia lógica: si el destino está dentro de la carpeta de origen, se bloquea (robocopy se
  metía en un bucle sin fin).
- **R-F06/R-F07** Cortar la copia lógica con CTRL+C también la marca como PARCIAL. El aviso dice si
  fue un corte o un error y remite al log de robocopy para el código real.
- **R-F08** RAM: si la herramienta da error pero deja un archivo, se apunta como posiblemente
  INCOMPLETO y no como "completado".
- **R-F09** VMware/VirtualBox: si la carpeta de la VM ya está ocupada se le añade la hora UTC
  (subrutina `:UNIQUE_DIR`). VMware en caliente y QEMU ya no ofrecen "Sobrescribir" ni borran la
  imagen anterior.
- **W-18** Informe de hash de una carpeta: compara los archivos con los hashes y marca INCOMPLETO si
  falta algo.
- **Segunda auditoría**: arreglada la regresión R-01 (ruta con paréntesis), R-02 (dos literales sin
  escapar), el sellado (de R-04 a R-08 y de R-F01 a R-F04) y quitados los números de cláusula que no
  se podían comprobar (R-F16).

#### Tercer lote

- **S-05** Si QEMU o VMware en caliente se quedan a medias, la salida se renombra a `_PARCIAL`; si
  no se puede renombrar, se deja un `.PARCIAL.txt` (R3-04).
- **S-06** Se comprueba el espacio libre antes de QEMU, de VMware en caliente (antes del snapshot,
  R3-01) y del volcado de RAM.
- **F-10** `ewfverify` después de `ewfacquire`, y corregida la etiqueta del menú ("Sin compresión").
- **W-16 / R3-06** Si dices que el disco está apagado, se comprueba con una sonda (volúmenes
  montados, `IsReadOnly`) y te pregunta si usas un bloqueador físico.
- **F-16** Aviso del orden de volatilidad en KAPE y copia lógica.
- **R-F10** Limpieza de los nombres de salida de RAM, imagen y copia lógica.
- **R-03 / R3-03 / R3-09** La lista de sellado va en un archivo por caso, sin límite de longitud.
- **R3-14** Los informes de QEMU llevan el nombre de su conversión.
- R-10, R-13, R-14, R-16, W-19, R3-08, R3-10, R3-11 y R3-12: robustez y compatibilidad (detalle en
  INFORME_AUDITORIA).

#### Cuarto lote (23/11/2026, sin cambiar cómo se adquiere)

- **R3-07** Nombres de salida: se leen por variable, se limpian `^ % !` y se conserva la extensión
  al recortar. El diario guarda el nombre original tal cual (`LOG_EVENT "*"`).
- **R3-05** El log de errores de qemu-img y T_inicio/T_fin siguen al archivo renombrado `_PARCIAL`.
- **R3-13** El hash después de una copia lógica parcial ya no dice "finalizado correctamente".
- **R3-15** `UNIQUE_DIR`: una carpeta cuenta como ocupada si tiene archivos, y queda apuntado en el
  diario global.
- **R-F11** Aviso de mismo volumen también para un UNC que apunta al propio equipo.
- **S-11** Nota de "consistente ante caída" en el informe del módulo QEMU.
- Pruebas: P-05 (compatibilidad con PS 2.0, solo estática) y F-31; F-15, F-22, F-25 y F-26
  ampliadas.
- Referencias: comprobada en la web del NIST la autoría de NIST SP 800-101 Rev. 1.

#### Seguridad

- **S-01** Sonda de VMDK de VMware: la ruta (que la controla quien preparó la evidencia) ya no se
  mete dentro de un texto de PowerShell; se pasa por una variable de entorno. Con el original se
  pudo ejecutar código (prueba F-11).
- **S-02** Consolidación de Hyper-V y navegación en Docker/ADB: rutas escapadas o pasadas por
  entorno.
- **S-20 (nuevo)** Docker: la ruta del contenedor ya no va dentro de `sh -c` (se usa `docker exec -w`
  y `-e AMB_P`). Un nombre de carpeta podía ejecutar comandos dentro del contenedor, que es la
  evidencia.
- **S-21 (nuevo)** ADB: rutas entre comillas para el shell del teléfono. Antes fallaban con
  espacios y podían ejecutar comandos en el teléfono.
- **W-02** `NoDefaultCurrentDirectoryInExePath=1`: cmd.exe ya no ejecuta programas plantados en la
  carpeta actual (se reprodujo con el original, prueba F-09).
- **S-03** AMBARDFIR no arranca desde una ruta con `!` (antes mandaba la evidencia y los logs a otra
  carpeta sin avisar).
- **W-11/S-14** Se relanza con `cmd /c ""ruta""` y los .ps1 llaman a `cmd.exe` por su ruta
  completa.
- **W-15** Menú de KAPE: script temporal con GUID y `-NoProfile` (antes cargaba el perfil de
  PowerShell del equipo como administrador).

#### Registros

- **F-01** Nuevos `Sistema\lib\journal_seal.ps1` y `Verificar-Sellos.bat`: sellos encadenados
  (SHA-256) del diario global, el diario raíz, el registro de comandos, el inventario y el diario de
  la evidencia, después de cada adquisición y al salir. Van en `Forensic_Seals.jsonl`.
- **W-03/W-04** Inventario de herramientas por sesión (`Herramientas_SHA256_<fecha>.txt`, ya no se
  sobrescribe). Se hace antes de ejecutar nada e incluye el SHA-256 del propio AMBARDFIR, sus
  scripts y DumpIt ARM64.
- **W-05** Duración de las adquisiciones que pasan de medianoche (antes salía 00:00:00).
- **W-09** `TIMEDIFF` usa la fecha (día juliano), así que las duraciones de más de 24 h salen bien.
- **W-10** `UTCNOW` recalcula si cambia la fecha local (antes podía restar un día).
- **W-07** Se prueba que se puede escribir en la carpeta de registros, con un aviso si no.
- **S-07/W-12** `SANITIZE_SEG` neutraliza `..` y nombres reservados (CON, NUL, COM1…).
- **S-09** `hv_savedstate_to_raw.ps1` escribe `.raw.sha256` y `.raw.info.txt` en UTF-8.

#### Compatibilidad

- **W-17** Sin `var` en el C# que compila Add-Type (para PowerShell 2.0 / Windows 7). No está
  probado en PS 2.0.

#### Otros

- Versión 3.1 en el título y la cabecera. `AMBARDFIR.bat` pasado a CRLF.
- Pruebas que se pueden repetir en `Pruebas\` y documentación en `docs\`.

## v3.0 (agosto de 2026)

Primera versión completa, solo para Windows.
