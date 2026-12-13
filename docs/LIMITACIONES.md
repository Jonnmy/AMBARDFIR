# Limitaciones

Lo que AMBARDFIR no hace o no garantiza. Todo se puede comprobar en el código de la v3.1. Entre
paréntesis va el código del hallazgo en [INFORME_AUDITORIA.md](INFORME_AUDITORIA.md).

Hasta «Referencias» es la versión de Windows. Lo de Linux está al final y en
[LINUX.md](LINUX.md#5-limitaciones).

## Alcance y garantías

1. **Hash opcional.** El hash prueba que el contenido no cambió **desde que se calculó**, no antes.
   Su cálculo es decisión del operador: el menú recomienda SHA-256 (valor por defecto) pero admite
   MD5, SHA-1 o ninguno. Una adquisición sin hash queda registrada explícitamente como tal en el
   diario y en un acta. *No debe afirmarse que "cada artefacto se verifica con SHA-256".* (F-09; el
   autor decidió no hacer SHA-256 obligatorio en v3.1.)
2. **Sellado de registros por puntos de control.** Los registros son texto plano. Tras cada
   adquisición, tras cada cálculo de hash o acción directa sobre una VM y al salir, se emite un sello
   (SHA-256 y longitud de cada registro, encadenado al anterior) en `Forensic_Seals.jsonl`. El sello:
   - detecta cambios en lo ya sellado y sellos intermedios eliminados/alterados;
   - **no** detecta el borrado de los **últimos** sellos ni la regeneración completa de la cadena por
     quien controle todos los archivos: para eso hay que anotar el hash del último sello **fuera del
     equipo** (formulario de custodia);
   - no protege lo escrito después del último sello;
   - cubre los diarios de todas las evidencias de la sesión, los informes de hash y el log de
     ewfverify (lista `Forensic_Seal_Files.lst`, también sellada); no cubre los demás logs propios de
     las herramientas (p. ej. de dc3dd/ewfacquire/robocopy) ni `Caso.txt`;
   - usa la hora del reloj del equipo; no hay sellado de tiempo independiente (p. ej. RFC 3161).
3. **No es una cadena de custodia completa.** No registra precintos, traspasos ni firmas. Caso y
   evidencia pueden quedar como `SIN_CASO`/`SIN_ID` y el examinador es texto libre. (F-13)
4. **Plataforma.** La versión de Windows adquiere hosts Windows. Para hosts Linux existe desde la
   v3.1 una versión aparte, `Linux/ambardfir.sh` ([LINUX.md](LINUX.md)). Compatibilidad probada de
   cada una en [REQUISITOS.md](REQUISITOS.md) y [LINUX.md](LINUX.md).
5. **Ejecuciones reales en Windows.** Entre el 25 y el 28/11/2026 se ejecutaron en el equipo del autor, elevado,
   el volcado de RAM, el bloqueo de escritura, imágenes dc3dd y E01 de un USB, copia lógica,
   evaluación de cifrado, KAPE y el sellado (resultados en INFORME_PRUEBAS §5). Siguen **sin
   adquisición real en Windows** VMware, VirtualBox, Hyper-V, QEMU, Docker y ADB. La prueba F-27 sí
   ejecuta `qemu-img` real sobre discos sintéticos cuando está instalado (no lo estaba el 13/12/2026),
   pero eso no es adquirir una VM.

## Adquisición en vivo

6. **RAM**: carga un driver de kernel y escribe en el sistema analizado; no es no intrusiva. Se
   advierte si el destino está en la unidad del sistema, pero se permite continuar. Desde v3.1 se
   comprueba que la RAM visible cabe en el destino antes de cargar el driver (S-06). (Desde v3.1 un volcado con código de error de la herramienta se
   registra como posiblemente INCOMPLETO, no como completado: R-F08 corregido.)
7. **Destino en el mismo volumen**: advertencia con confirmación registrada (decisión de diseño),
   salvo en imagen de disco, donde se **bloquea**. La comparación es por letra de unidad; desde v3.1 un recurso UNC
   que apunta al propio equipo (`\\localhost`, `\\<nombre del equipo>`, `\\?\C:\`, recursos compartidos
   locales) se resuelve a su letra y también se avisa. Desde el 13/12/2026, en la imagen de disco ese
   UNC se compara como una ruta local y se **bloquea** si cae en el disco de origen; si no se puede
   resolver, también se bloquea (N2). No se detecta un alias DNS ni una IP de red del
   propio equipo (R-F11, corregido en parte). Un destino **dentro de la carpeta de origen**
   en copia lógica sí se bloquea desde v3.1 (R-F05 corregido).
8. **Orden de volatilidad**: la imagen de disco, KAPE y la copia lógica avisan (sin bloquear) si no
   hubo volcado de RAM previo en la sesión; Docker y ADB no, porque la memoria de un contenedor o de un
   teléfono no es adquirible con esta herramienta. (F-16 corregido)
9. **Huella**: cada sesión crea y borra temporales en `%TEMP%` del equipo analizado, lanza procesos
   PowerShell y puede abrir HashMyFiles. (F-15)

## Copia lógica y triaje

10. **Copia lógica (robocopy)**: no es una instantánea; los archivos bloqueados no se copian
    (`/R:1 /W:1`) y la copia se marca PARCIAL. El origen no se hashea, así que el hash de lo copiado
    no acredita completitud. No se usan `/B`, `/DCOPY:T` ni `/XJ`. Un fallo o un aborto con CTRL+C
    marcan la copia como PARCIAL y ofrecen hashear lo copiado; el código real de robocopy figura al
    final de su log. (F-05, F-06; F-04, R-F06 y R-F07 corregidos)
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
    no existe o no tiene el tamaño del origen (N4).
13. **Bloqueo de escritura por software** (`Set-Disk -IsReadOnly`): mitigación, no bloqueador físico;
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
15. **dd**: sin hash ni `conv=noerror`; un error de lectura produce una imagen truncada. (F-11)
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
    una carpeta con sufijo UTC, como ya hacía Hyper-V. (R-F09 corregido)
19. **Espacio libre**: QEMU y VMware en caliente comparan el tamaño virtual (`qemu-img info`) con el
    espacio libre del destino y piden confirmación si no cabe. Los clones completos y las copias de
    discos de VirtualBox/Hyper-V **no** lo comprueban. (S-06 corregido parcialmente)
20. Solo el "clon completo" guarda hash PRE y POST del origen, y no los compara automáticamente. (S-04)
21. La lectura en caliente (`qemu-img -U`) produce una imagen **consistente ante caída**, no una copia
    estática; está declarado en el flujo VMware y, desde v3.1, también en el informe del módulo QEMU genérico. (S-11)

## Docker y ADB

22. Docker: `export`, `cp`, `inspect`, `exec`. No hay `docker logs` ni `docker save`; `docker exec`
    altera el contenedor y está declarado. No se volcaba memoria de contenedores.
23. ADB: extracción lógica; sin aislamiento de red del dispositivo; se hashea el `.7z`, no el árbol
    extraído. Las correcciones S-20/S-21 se verificaron por análisis de argumentos, no contra un
    dispositivo ni un daemon Docker reales. (F-17)

## Compatibilidad y entorno

24. **Versiones de PowerShell** (compatibilidad **teórica, no probada** por debajo de 5.1, que es la
    única disponible en el equipo de pruebas):
    - orquestador, wrapper, lanzador y sellado: PowerShell 2.0+ (se retiró `var` del C# de Add-Type);
    - Evaluación Previa (`PreAdquisicion-Cifrado.ps1`): PowerShell 3.0+ (el menú lo comprueba);
    - listado automático de discos virtuales (`Listar-DiscosVM.ps1`): PowerShell 5.0+ (usa
      `Get-ChildItem -Depth`); con una versión anterior se pide la ruta a mano.
    Ambos scripts declaran ahora su versión mínima con `#Requires`. La prueba estática P-05 comprueba que los scripts declarados para PS 2.0 no usan
    construcciones posteriores; no sustituye a una ejecución real en PS 2.0, que ya no puede
    instalarse en Windows 11. (W-17, W-19, R3-12)
25. Sin PowerShell ni WMIC, las marcas de tiempo son hora local sin zona (etiquetadas como tal);
    desde v3.1 las compactas ya no contienen caracteres inválidos para nombres de archivo. (R-10 corregido)
26. Duraciones: el diario y el registro de comandos usan marcas ISO con fecha (exactas también por
    encima de 24 h). (R-13 corregido)
27. La prueba de escritura de registros cubre la carpeta `Logs` inicial y la del caso; no se prueba
    la escritura del diario dentro de cada carpeta de evidencia. (W-07, R-14)
28. Rutas de instalación: no se admite `!`; rutas profundas pueden superar MAX_PATH dentro de KAPE.
    Los nombres de salida tecleados se sanean (`^ % !` incluidos) y la base se recorta a 64
    caracteres conservando la extensión; el diario guarda el nombre original intacto. (R3-07 corregido)

## Referencias

29. Los números de cláusula de normas se retiraron del código v3.1 por no poder contrastarse con el
    texto oficial. Citar las normas por su título, no por cláusula. (F-18, R-F16)

## Versión para Linux

Las limitaciones propias de `Linux/ambardfir.sh` están en [LINUX.md](LINUX.md#5-limitaciones). Las
principales: todas las pruebas se hicieron en WSL y no sobre un Linux instalado en hardware físico;
el bloqueo de escritura es del kernel y se pierde al desconectar el disco; si el medio del examinador
no trae un `sha256sum` estático, se usa el del sistema analizado; y VBoxManage y un teléfono Android
físico siguen sin probarse.
