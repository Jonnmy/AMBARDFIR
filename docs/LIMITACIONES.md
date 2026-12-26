# Limitaciones

Lo que AMBARDFIR no hace o no garantiza. Todo se puede comprobar en el código de la v3.1. Entre
paréntesis va el código del hallazgo en [INFORME_AUDITORIA.md](INFORME_AUDITORIA.md).

Hasta «Referencias» es la versión de Windows. Lo de Linux está al final y en
[LINUX.md](LINUX.md#5-limitaciones).

## Alcance y garantías

1. **Qué prueba el hash.** El hash prueba que el contenido no cambió **desde que se calculó**, no
   antes. Desde el 20/12/2026 el SHA-256 se calcula siempre, en Windows y en Linux; MD5 y SHA-1 solo
   se pueden añadir como hashes extra por interoperabilidad, y ya no existe la opción de no hashear
   (F-09 corregido). Que lo adquirido coincida con el **origen** solo se acredita donde hay
   verificación contra él: la relectura del origen en las imágenes de disco, el hash que calcula la
   propia herramienta al leer (dc3dd, ewfacquire) y la comparación archivo por archivo de la copia
   lógica.
2. **Sellado de registros por puntos de control.** Los registros son texto plano. Tras cada
   adquisición, tras cada cálculo de hash o acción directa sobre una VM y al salir, se emite un sello
   (SHA-256 y longitud de cada registro, encadenado al anterior) en `Forensic_Seals.jsonl`. El sello:
   - detecta cambios en lo ya sellado y sellos intermedios eliminados/alterados;
   - **no** detecta el borrado de los **últimos** sellos ni la regeneración completa de la cadena por
     quien controle todos los archivos: para eso hay que anotar el hash del último sello **fuera del
     equipo** (formulario de custodia);
   - no protege lo escrito después del último sello;
   - cubre los diarios de todas las evidencias de la sesión, los informes de hash y el log de
     ewfverify (lista `Forensic_Seal_Files.lst`, también sellada); desde el 13/12/2026 también los
     logs de ewfacquire y robocopy e `IMG_VERIFICACION.txt`, y desde el 20/12/2026 las listas SHA-256
     del origen y de la copia lógica y el informe de relectura del origen. No cubre `Caso.txt`;
   - desde el 20/12/2026 Windows y Linux usan el mismo cerrojo de archivo (`Forensic_Seals.lock`
     junto a `Forensic_Seals.jsonl`), así que no pueden sellar la misma carpeta a la vez. Un cerrojo
     de más de 5 minutos se considera abandonado: se borra y queda anotado en el sello;
   - usa la hora del reloj del equipo; no hay sellado de tiempo independiente (p. ej. RFC 3161).
3. **No es una cadena de custodia completa.** No registra precintos, traspasos ni firmas. Caso y
   evidencia pueden quedar como `SIN_CASO`/`SIN_ID` y el examinador es texto libre. (F-13)
4. **Plataforma.** La versión de Windows adquiere hosts Windows. Para hosts Linux existe desde la
   v3.1 una versión aparte, `Linux/ambardfir.sh` ([LINUX.md](LINUX.md)). Compatibilidad probada de
   cada una en [REQUISITOS.md](REQUISITOS.md) y [LINUX.md](LINUX.md).
5. **Ejecuciones reales en Windows.** Todas en el equipo del autor y sobre objetivos de prueba
   (INFORME_PRUEBAS §5):
   - 25–28/11/2026: volcado de RAM, bloqueo de escritura, imágenes dc3dd y E01 de un USB, copia
     lógica, evaluación de cifrado, KAPE y sellado;
   - 13/12/2026: VMware Workstation, Hyper-V, VirtualBox, Docker Desktop y CTRL+C. Salieron fallos en
     casi todos los módulos;
   - 20–22/12/2026: VirtualBox, ADB contra el emulador de Android y copia lógica verificada;
   - 26/12/2026: dc3dd, dd, ewfacquire y FTK Imager sobre un disco virtual, y el bloqueo del destino;
     después, otra vez VMware, VirtualBox, Hyper-V, Docker y ADB con el emulador.

   **Sin probar en real:** un teléfono físico y un disco físico conectado a una VM de Hyper-V. La
   conversión de QEMU se prueba con el `qemu-img` real sobre discos sintéticos.

## Adquisición en vivo

6. **RAM**: carga un driver de kernel y escribe en el sistema analizado; no es no intrusiva. Se
   advierte si el destino está en la unidad del sistema, pero se permite continuar. Desde v3.1 se
   comprueba que la RAM visible cabe en el destino antes de cargar el driver (S-06). (Desde v3.1 un volcado con código de error de la herramienta se
   registra como posiblemente INCOMPLETO, no como completado: R-F08 corregido.)
7. **Destino en el mismo volumen**: advertencia con confirmación registrada (decisión de diseño),
   salvo en imagen de disco, donde se **bloquea**. Desde la v3.1.2 no se compara la letra de unidad,
   sino el volumen y el disco donde acabaría el archivo: se siguen `subst`, las uniones NTFS, los
   recursos compartidos del propio equipo (por nombre, IP, `127.x`, `localhost.` o `::1`) y los
   discos virtuales montados (`.vhd`, `.vhdx`), hasta el disco que guarda su archivo (N2 y R-F11
   corregidos). También se bloquea un destino **dentro de la carpeta de origen** en la copia lógica
   (R-F05) y dentro de la carpeta de la VM.
   - Si no se puede saber si un servidor es este mismo equipo, o dónde está el archivo de un disco
     virtual, lo confirma el operador y queda en el diario.
   - No se siguen los Espacios de almacenamiento ni discos virtuales montados por otros programas.
   - Sin PowerShell se vuelve a comparar solo por letra.
   - Si el origen es una partición, solo se bloquea esa partición, no el resto del disco.
8. **Orden de volatilidad**: la imagen de disco, KAPE y la copia lógica avisan (sin bloquear) si no
   hubo volcado de RAM previo en la sesión; Docker y ADB no, porque la memoria de un contenedor o de un
   teléfono no es adquirible con esta herramienta. (F-16 corregido)
9. **Huella**: cada sesión crea y borra temporales en `%TEMP%` del equipo analizado, lanza procesos
   PowerShell y puede abrir HashMyFiles. (F-15)

## Copia lógica y triaje

10. **Copia lógica (robocopy en Windows, rsync o tar en Linux)**: no es una instantánea. Desde el
    20/12/2026, antes de copiar se guarda una lista con el SHA-256 de cada archivo del origen y,
    al terminar, se compara con la copia: solo es COMPLETA si coinciden todos; si no, PARCIAL con el
    recuento de distintos, ausentes y sobrantes. Las dos listas y la comparación se sellan. Un
    archivo que cambie entre la lista y la copia sale como distinto (es lo correcto en un sistema en
    vivo). robocopy usa `/DCOPY:DAT /XJ` y, con permisos de administrador, `/B` y `/COPYALL`; sin
    ellos no puede leer los archivos protegidos por ACL y lo deja en el diario. Los archivos
    bloqueados por el sistema siguen sin copiarse (`/R:1 /W:1`). El log de robocopy usa la página de
    códigos de la consola y una `ñ` puede verse como otro signo; en las listas SHA-256 los nombres salen
    bien. (F-05, F-06, F-04, R-F06 y R-F07
    corregidos)
11. **KAPE**: es triaje, no adquisición completa. En los ConsoleLog de prueba del autor, KapeTriage
    terminó sin fase de copia; no se presentan como logrados MFT, USN, Prefetch o SRUM. No se registra
    la versión de kape.exe ni el hash de los `.tkape`; solo se hashea el primer contenedor. (F-14)
    **Medido en el equipo real (28/11/2026)**: KAPE 1.3.0.2 elevado copió 0 de 1 319 archivos; su
    copia por disco crudo (RawDiskLib) devolvió "Solicitud no compatible" en Windows 11 build 26300,
    y aun así salió con código 0. Desde RR-05 AMBARDFIR lo declara FALLIDO leyendo el ConsoleLog. En
    ese entorno el triaje con KAPE no recoge nada; habría que probar una versión más reciente de
    KAPE (no evaluado). Desde el 13/12/2026 el nombre de la evidencia de KAPE se sanea y una carpeta de
    destino que ya tiene archivos se rechaza (N8). El veredicto depende de que KAPE mantenga el formato de la línea
    "Copied X out of Y files"; si cambia, se informa "completitud NO verificada", no éxito.

## Imagen y verificación

12. **dc3dd**: el hash de "origen" es el del flujo leído. "Origen estático" lo declara el operador y,
    desde v3.1, se contrasta con una sonda (volúmenes montados e `IsReadOnly` del disco): si hay
    volúmenes montados sin protección contra escritura se trata como VIVO y solo se afirma
    "transferencia íntegra". Un bloqueador de escritura **por hardware** no es visible por software:
    se pregunta al operador y su respuesta se registra como declaración no verificable. La sonda no
    detecta escrituras de procesos sobre un disco sin volúmenes con letra. (F-07, W-16, R3-06)
    Si la herramienta de imagen falla o se aborta, los archivos que dejó quedan marcados con un
    testigo `_PARCIAL_<fecha>.txt` (RR-08), y desde el 13/12/2026 un reintento usa una carpeta y un nombre
    nuevos con sufijo UTC, así que ni la salida parcial ni el log de dc3dd del intento fallido se
    sobrescriben (N11). Tampoco se muestra "finalizado correctamente" si la imagen está vacía,
    no existe o no tiene el tamaño del origen (N4). Desde la v3.1.2 los sectores que dc3dd o
    ewfacquire no pudieron leer dejan la imagen PARCIAL. dc3dd cuenta zonas de error, no sectores: la
    cifra es un mínimo.
13. **Bloqueo de escritura por software** (`Set-Disk -IsReadOnly`): mitigación, no bloqueador físico;
    desde la v3.1.2 no deja bloquear el disco desde el que corre Windows;
    no cubre escrituras previas al bloqueo, no se vincula a la adquisición y el atributo persiste al
    salir (hay que desbloquear manualmente). (F-08) **Medido en el equipo real (28/11/2026)**: con el
    USB marcado por el menú 7, Windows rechazó una escritura ("El medio está protegido contra
    escritura"). Que el atributo sobreviviera a un reinicio lo anoté yo, pero no hay ningún registro
    que lo pruebe; lo que sí está registrado es que el hash del USB fue idéntico 4 días después.
14. **ewfacquire**: sin compresión (`-c none`, el menú ya lo dice). Desde v3.1 se ejecuta `ewfverify`
    tras la adquisición, que relee el contenedor y comprueba el digest guardado; eso acredita la
    integridad del contenedor desde su creación, no la ausencia de cambios en el origen. (F-10 corregido)
    **Medido (RR-04)**: en formato EWF1 (`.E01` EnCase 6) el contenedor guarda **solo MD5**
    (`ewfinfo`: "Digest hash information: MD5"; `ewfverify`: "SHA256 hash stored in file: N/A"). El
    SHA-256 lo calculan ewfacquire y ewfverify y queda en sus logs, no dentro del contenedor; desde
    RR-05b AMBARDFIR compara ambos logs y registra el resultado (desde el 13/12/2026 el log de
    ewfacquire, el de robocopy e `IMG_VERIFICACION.txt` también entran en el sellado: N3). Los textos que afirmaban un "SHA-256 interno"
    se corrigieron. No se ha medido el formato EWF2 (`.Ex01`).
15. **dd**: no calcula hash al leer, así que desde el 20/12/2026 AMBARDFIR relee el origen
    completo y compara su SHA-256 con el de la imagen (si el origen está en vivo y es escribible,
    la transferencia queda como no verificable). Sigue sin `conv=noerror` a propósito: ante un error
    de lectura dd se para y la imagen queda incompleta (y marcada), en vez de rellenar con ceros sin
    avisar. El `dd.exe` incluido devuelve código 0 aunque se corte a la mitad: lo que lo descubre es
    la comparación de tamaños (v3.1.2). Para discos con sectores dañados, mejor dc3dd. (F-11
    corregido)
16. **Informe de hash en modo carpeta**: desde v3.1 se compara el número de archivos con el de
    hashes y se marca INCOMPLETO si no coinciden; con varias máscaras separadas por comas no se
    compara. (W-18 corregido para patrón único)

## Máquinas virtuales

17. QEMU y la adquisición VMware en caliente: tras un fallo o aborto la salida se renombra a
    `<nombre>_PARCIAL.raw` (no se borra) y se registra; si el archivo sigue bloqueado y no se puede
    renombrar, se deja un testigo `<archivo>.PARCIAL.txt`. El log de errores de qemu-img y las
    referencias T_inicio/T_fin se renombran igual (R3-05 corregido). Ya no ofrecen sobrescribir: un nombre
    existente recibe un sufijo con marca UTC, y los informes de QEMU llevan el nombre de su
    conversión. (S-05, R-F09, R3-04, R3-14 corregidos)
18. VMware y VirtualBox: si la carpeta de la VM ya contiene una adquisición, la nueva se guarda en
    una carpeta con sufijo UTC, como ya hacía Hyper-V. (R-F09 corregido) En los clones, los discos
    que están fuera de la carpeta de la VM se copian en `Discos_Externos`; un disco físico o un
    archivo que falta se anota y el clon queda INCOMPLETO. De esos archivos externos se calcula el
    hash de la copia, pero contra el original solo se compara el tamaño.

    VMware: los `.vmx` y los descriptores los lee `vm_meta.ps1`. Sin PowerShell se usa `findstr`, que
    no encuentra las rutas con tildes. Una VM con el archivo de candado y sin `vmrun` se muestra como
    "con candado": no se puede saber si está encendida.
    Hyper-V: dos VMs con el mismo nombre no se pueden adquirir, porque sus órdenes van por nombre;
    hay que cambiarle el nombre a una.
19. **Espacio libre**: QEMU y VMware en caliente comparan el tamaño virtual (`qemu-img info`) con el
    espacio libre del destino y piden confirmación si no cabe. Los clones completos y las copias de
    discos de VirtualBox/Hyper-V **no** lo comprueban. (S-06 corregido parcialmente)
20. Imagen de disco: desde el 20/12/2026, con un origen estático, AMBARDFIR ofrece (con Sí por
    defecto) releer el origen y comparar su SHA-256 con el de la herramienta o la imagen, en dc3dd,
    dcfldd, ewfacquire y FTK Imager; en dd lo hace siempre. Si el operador dice que no, queda
    anotado. En las VMs, solo el "clon completo" guarda hash PRE y POST del origen. (S-04 corregido
    para discos)

    VirtualBox reescribe archivos de la VM de origen al adquirir su disco: `VBoxManage clonemedium`
    y `closemedium` vuelven a guardar el `.vbox` (mismo contenido, fecha nueva), rotan el
    `.vbox-prev` y tocan `VirtualBox.xml` del perfil. No es algo que AMBARDFIR pueda evitar con
    VBoxManage; desde el 21/12/2026 toma el SHA-256, el tamaño y la fecha del `.vbox` y del
    `.vbox-prev` antes y después y, si cambian, lo anota en el diario y en
    `VirtualBox_config_ORIGEN_cambios.txt`, que entra en el sello. En la prueba real los discos, el
    snapshot y los logs de la VM no cambiaron.
21. La lectura en caliente (`qemu-img -U`) produce una imagen **consistente ante caída**, no una copia
    estática; está declarado en el flujo VMware y, desde v3.1, también en el informe del módulo QEMU genérico. (S-11)

## Docker y ADB

22. Docker: `export`, `cp`, `inspect`, `exec`. No hay `docker logs` ni `docker save`; `docker exec`
    altera el contenedor y está declarado. No se volcaba memoria de contenedores.
23. ADB: extracción lógica; sin aislamiento de red del dispositivo (F-17). Se hashea el `.7z`; si no
    está `7zr.exe`, se hashea el árbol extraído. Se probó en real contra el emulador de Android, no
    contra un teléfono. Un `adb pull` que acaba bien sin copiar nada (por ejemplo `/data` sin root)
    queda como AVISO y no genera contenedor. `adb` se salta con código 0 las carpetas que no puede
    leer; desde la v3.1.2 se compara con la lista de archivos del teléfono y la copia queda PARCIAL.
    Los enlaces simbólicos se cuentan aparte: según la versión, `adb` los omite o copia su destino.
24. **CTRL+C y CTRL+BREAK**: CTRL+C se puede aislar y pide confirmación. CTRL+BREAK no: Windows se lo
    entrega también a la herramienta y la corta. Desde la v3.1.2 queda como interrumpida y parcial;
    antes constaba como completada.

## Compatibilidad y entorno

25. **Versiones de PowerShell** (compatibilidad **teórica, no probada** por debajo de 5.1, que es la
    única disponible en el equipo de pruebas):
    - orquestador, wrapper, lanzador y sellado: PowerShell 2.0+ (se retiró `var` del C# de Add-Type);
    - Evaluación Previa (`PreAdquisicion-Cifrado.ps1`): PowerShell 3.0+ (el menú lo comprueba);
    - listado automático de discos virtuales (`Listar-DiscosVM.ps1`): PowerShell 5.0+ (usa
      `Get-ChildItem -Depth`); con una versión anterior se pide la ruta a mano.
    Ambos scripts declaran ahora su versión mínima con `#Requires`. La prueba estática P-05 comprueba que los scripts declarados para PS 2.0 no usan
    construcciones posteriores; no sustituye a una ejecución real en PS 2.0, que ya no puede
    instalarse en Windows 11. (W-17, W-19, R3-12)
26. Sin PowerShell ni WMIC, las marcas de tiempo son hora local sin zona (etiquetadas como tal);
    desde v3.1 las compactas ya no contienen caracteres inválidos para nombres de archivo. (R-10 corregido)
27. Duraciones: el diario y el registro de comandos usan marcas ISO con fecha (exactas también por
    encima de 24 h). (R-13 corregido)
28. La prueba de escritura de registros cubre la carpeta `Logs` inicial y la del caso. Desde el
    13/12/2026 (Windows) y el 20/12/2026 (Linux), si una escritura del diario falla después, se
    avisa una vez por archivo. (W-07, R-14)
29. Rutas de instalación: no se admite `!`; rutas profundas pueden superar MAX_PATH dentro de KAPE.
    Desde el 22/12/2026 un destino con `!`, `%` o `^` se rechaza, porque `cmd.exe` altera esos signos
    y la evidencia acabaría en otra carpeta. En el **origen**, la copia lógica sí los admite; las VM
    guardadas en una ruta con esos signos no están soportadas en Windows.
    Los nombres de salida tecleados se sanean (`^ % !` incluidos) y la base se recorta a 64
    caracteres conservando la extensión; el diario guarda el nombre original intacto. (R3-07 corregido)

## Referencias

30. Los números de cláusula de normas se retiraron del código v3.1 por no poder contrastarse con el
    texto oficial. Citar las normas por su título, no por cláusula. (F-18, R-F16)

## Versión para Linux

Las limitaciones propias de `Linux/ambardfir.sh` están en [LINUX.md](LINUX.md#5-limitaciones). Las
principales: todas las pruebas se hicieron en WSL y no sobre un Linux instalado en hardware físico;
el bloqueo de escritura es del kernel y se pierde al desconectar el disco; si el medio del examinador
no trae un `sha256sum` estático, se usa el del sistema analizado; y VBoxManage y un teléfono Android
físico siguen sin probarse. Los cambios de la v3.1.2 se han probado en Debian 13, Ubuntu 24.04,
Oracle Linux 7.9, Fedora 45 y Arch, no en las 24 distribuciones. AVML, LiME y UAC no se han repetido
con ellos.
