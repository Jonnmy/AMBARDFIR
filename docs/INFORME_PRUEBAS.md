# Pruebas de la serie v3.1

Las pruebas se hicieron entre el 15/11/2026 y el 31/12/2026, y cada campaña lleva su fecha y la versión que se
probó. Este texto se corrigió por última vez el 01/01/2027, sin repetir ninguna prueba.

Entorno de Windows: Windows 11 Pro build 26300, PowerShell 5.1,
sin permisos de administrador y sin VMware/VirtualBox/Hyper-V/Docker/adb instalados al principio
(desde el 13/12/2026 sí lo estaban, apartados 5.3 a 5.9). Las pruebas de
los apartados 1 a 4 no ejecutan ninguna herramienta de adquisición, no piden administrador ni tocan
ningún disco: todo pasa en una carpeta temporal aparte. Las adquisiciones reales (RAM, USB, discos
virtuales), hechas como administrador, están en el apartado 5.

Para repetirlas:
```
powershell -NoProfile -ExecutionPolicy Bypass -File Pruebas\Test-Estatico.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File Pruebas\Test-Funcional.ps1 [-OutDir <carpeta>]
powershell -NoProfile -ExecutionPolicy Bypass -File Pruebas\Verificar-Herramientas.ps1 -Manifest Pruebas\MANIFIESTO_HERRAMIENTAS_SHA256.txt
```
Los resultados de la última campaña están en `Pruebas\resultados\`: `RESULTADOS_funcional_v31.txt` (Windows, 86 funcionales, 31/12/2026) y `RESULTADOS_linux_v31.txt` (Linux en WSL: las 24 distribuciones del 29/11/2026, la repetición del 22/12/2026 en cinco y las del 26/12/2026, en dos y luego dos veces en cinco). Las rutas temporales y el nombre del equipo están anonimizados. Las estáticas y el manifiesto no guardan archivo: se repiten en segundos con los comandos de arriba (7/7 el 31/12/2026 y 2584/0 el 21/12/2026).

Los códigos de este informe son de pruebas. Varios coinciden con los de los hallazgos de
[INFORME_AUDITORIA.md](INFORME_AUDITORIA.md), que llevan otra numeración:

| Código | Aquí, una prueba | En la auditoría, un hallazgo |
|---|---|---|
| F-01, F-02… | Funcionales. Windows (apartado 1) y Linux (apartado 6) numeran las suyas por separado | Parte forense de la primera auditoría |
| R-01, R-02… | Reales de Linux (apartado 6.3) | Segunda auditoría |
| R3-01, R3-02… | Tanda R3 de Linux (apartado 6.3) | Tercera revisión |
| L-01, L-02… | Reales de Windows (apartado 5) | Linux, en diciembre (L1 a L15, sin guion) |

Los códigos W, S, R-F, RR, N y D son de hallazgos. En la tabla del apartado 1, el que va entre paréntesis es el hallazgo
que cubre cada prueba. En el apartado 5, algunas pruebas llevan el código del hallazgo que comprueban (R-F05, RR-02 y
RR-03).

## 1. Pruebas automáticas

La columna "Original" es la misma prueba pasada al código de la v3.0, para demostrar que de verdad
detecta el fallo. "—" quiere decir que eso no existía en la v3.0.

| ID | Objetivo | Preparación / procedimiento | Resultado esperado | v3.1 | Original |
|---|---|---|---|---|---|
| P-01 | Sintaxis de todos los .ps1/.psm1 propios | Parser de PowerShell 5.1 | 0 errores | APROBADO (7 scripts) | APROBADO |
| P-02 | Integridad del flujo Batch | Cruce de destinos `goto/call` con etiquetas definidas | 0 inexistentes, 0 duplicadas | APROBADO (585 etiquetas) | APROBADO |
| P-03 | Finales de línea coherentes | Búsqueda de LF sin CR | 0 | APROBADO | — |
| P-04 | Sin variables sin escapar en literales `'…'` de PowerShell | Barrido genérico con lista blanca de valores validados | 0 | APROBADO | FALLIDO (S-01/S-02) |
| P-05 | Scripts declarados para PowerShell 2.0 sin construcciones de PS 3.0+ (análisis estático; PS 2.0 no se puede instalar en Windows 11) | Sellado, wrapper y lanzador: `-Raw`, CIM, `[pscustomobject]`, `-in`, JSON, `Get-FileHash`, `::new`, `var` de C#… | 0 | APROBADO | FALLIDO (4 `var` de C#, W-17) |
| P-06 | Paréntesis sin escapar que cierran un bloque de cmd en mitad de un texto | Recorre el .bat siguiendo comillas, escapes y bloques; lleva un fallo puesto a propósito como control | 0 | APROBADO (en la v3.1.2 encuentra el del menú de formatos de VirtualBox) | — |
| P-07 | `if A if B ( ) else ( )`: cmd no ejecuta el `else` si falla A | Barrido de todo el .bat, con su control | 0 | APROBADO (en la v3.1.2 encuentra dos) | — |
| F-01 | Arranque sin admin y cierre ordenado con sello | Sandbox; 30 líneas vacías por stdin | rc=0, "Sin respuesta tras 25", sello creado | APROBADO | FALLIDO (sin sello) |
| F-02 | Verificación de 3 sesiones selladas | 3 ejecuciones + `Verify` | 3 sellos, rc=0 | APROBADO | FALLIDO |
| F-03 | Anexar tras el sello no da falso positivo | Añadir línea al diario | rc=0 | APROBADO | FALLIDO |
| F-04 | Detectar modificación de 1 byte sellado | Alterar byte 5 del diario | rc=1, "CAMBIADO" | APROBADO | FALLIDO |
| F-05 | Detectar sello intermedio eliminado | Borrar sello 2 de 3 | rc=1, "no se encadena" | APROBADO | FALLIDO |
| F-06 | Detectar sello editado | Cambiar el motivo del sello 2 | rc=1, "sello modificado" | APROBADO | FALLIDO |
| F-07 | Sellado con `'`, `&`, `ñ`, `( )` y verificación tras mover (-Remap) | Carpeta "Caso O'Brien & Ñandú (2026)" | rc=0 en ambos | APROBADO | n/a (usa el script nuevo) |
| F-08 | Ruta de instalación con `!` | Sandbox en `sb!bang` | rc=1, mensaje claro, sin Logs desviados | APROBADO | FALLIDO (rc=0, evidencia desviada) |
| F-09 | Secuestro de binarios por directorio actual | `reg/chcp/find/...bat` plantados en el CWD, entorno sin `NoDefaultCurrentDirectoryInExePath` | Marcador no creado | APROBADO | **FALLIDO (marcador creado)** |
| F-10 | Entradas maliciosas en el menú | `1&echo PWN>pwn1.txt`, `"`, `!PATH!`, `%PATH%` | Ningún `pwn*.txt` | APROBADO | APROBADO |
| F-11 | Inyección por nombre de VMDK | Archivo `x'+(New-Item …)+'-s001.vmdk`; rutina literal del .bat | 0 inyecciones, sonda funcional | APROBADO | **FALLIDO (código ejecutado)** |
| F-12 | `TIMEDIFF` | Medianoche, 25 h, 48 h, fin de mes, bisiesto, fin de año, orden inverso, 08/09 | Duraciones exactas | APROBADO | FALLIDO (25 h→01:00:00) |
| F-13 | `ACQ_DUR` cruzando medianoche | 23:00→01:00 | 02:00:00 | APROBADO | FALLIDO (00:00:00) |
| F-14 | `SANITIZE_SEG` | `..`, `...`, `CON`, `nul`, `a/b:c`… | Neutralizados | APROBADO | FALLIDO (`..` escapa de Evidencias) |
| F-15 | Aviso destino = origen (y UNC al propio equipo, R-F11) | N / S / otro volumen / UNC remoto / `\\localhost\C$` / `\\?\C:\` / `\\<equipo>\C$` con origen E: | 0 / 1 / 1 sin aviso / 1 sin aviso / 0 / 0 / 1 sin aviso | APROBADO | — |
| F-16 | No sobrescribir volcado de RAM | `memdump.raw` y `caso2.bin` previos; entrada redirigida desde archivo | 2 rechazos; Enter → `memdump_<fecha>.raw`; archivo previo intacto | APROBADO | — |
| F-18 | Ruta con `( ) & ^` y bloque de relanzamiento analizado (regresión R-01) | Sandbox `sb (1) & ^x` sin FORENSIC_READY | rc=0 | APROBADO | — (fallaba en una versión intermedia de v3.1, rc=255) |
| F-19 | Verificador: carpeta `ubead` (`\u`), barra final, remapeo `X:\=Y:\` | `Verificar-Sellos.bat` real | rc=0 en los 3 | APROBADO | — |
| F-20 | Sello tras una línea dañada | Línea basura al final del .jsonl | Se emite el sello y Verify marca la rotura | APROBADO | — |
| F-21 | Destino dentro de la carpeta de origen (R-F05) | Rutina literal; subcarpeta, misma carpeta, `Caso2` vs `Caso`, raíz | Detecta 1/1/0/0/1 | APROBADO | — |
| F-22 | Carpeta de VM ya ocupada (R-F09, R3-15) | Carpeta con un .vmdk previo, vacía, solo con subcarpetas vacías e inexistente; `DEST` de otra evidencia | Solo la ocupada recibe sufijo UTC; `DEST` intacto | APROBADO | — |
| F-23 | Completitud del informe de hash (W-18) | 3 archivos (uno en subcarpeta) y un informe con 2 hashes | INCOMPLETO, código 1, nota en el informe | APROBADO | — |
| F-24 | RAM con error de la herramienta (R-F08) | Bloque literal con código 1 y con 0 | Error: "CON ERROR", sin marca de hecho; éxito: "completado" | APROBADO | — |
| F-25 | Saneado de nombres de salida (R-F10, R3-07) | `..\x`, `CON.raw`, `nul`, `img...`, `a b&c.raw`, `...`, 70 letras + `.raw`, `caso.2026.raw` | Nombres válidos; base de 64 + `.raw` | APROBADO | — |
| F-26 | Salida parcial renombrada (S-05, R3-05) | `disco_caliente.raw` con su log de errores y su T_inicio | `_PARCIAL.raw` con el contenido intacto; log y T_inicio también `_PARCIAL` | APROBADO | — |
| F-27 | Espacio libre frente al tamaño virtual (S-06) | `qemu-img` real sobre un vmdk sintético de 64 MiB | Lee 67 108 864 bytes (no los 64 KB de la capa de archivo). Sin `qemu-img` (paquete de código) queda NO EJECUTADA | APROBADO | — |
| F-28 | Espacio libre para el volcado de RAM (S-06) | Cabe / no cabe (responde N) / destino de red | 1 / 0 / continúa | APROBADO | — |
| F-29 | Sello con 120 diarios, 26 520 caracteres de rutas (R3-03) | Lista en archivo | 121 archivos sellados (120 + la lista) | APROBADO | — |
| F-30 | Salida parcial bloqueada (R3-04) | Archivo abierto sin compartir | No afirma el renombrado; deja testigo `.PARCIAL.txt` | APROBADO | — |
| F-31 | Nombres tecleados con `^ % !` y diario fiel (R3-07) | Entrada real por `set /p` (`a^b.raw`, `x%y.raw`, `x!y!z.raw`); `LOG_EVENT` real con mensaje por variable | `a_b.raw`, `x_y.raw`, `x_y_z.raw`; el diario guarda el original sin alterar | APROBADO | — |
| F-32 | Completitud con tamaño de origen aproximado (RR-02, hallado en prueba real) | Rutina literal `CHECK_ADQ_COMPLETENESS`; archivo de 3 000 000 000 bytes (>2³¹); origen 2 999 990 000 aprox./exacto, 3 000 010 000, igual | "MAYOR… no es truncado" / "TAMAÑO DISTINTO" / "TRUNCADA" / "idéntico" | APROBADO | — (v3.1 previa: falso "TRUNCADA") |
| F-33 | Espacio libre y tamaños sin wmic dentro de `for /f` (RR-01/RR-02, hallado en prueba real) | Líneas literales del .bat ejecutadas en un arnés; disco y volumen del sistema | Libre > 0; volumen = `DriveInfo.TotalSize`; disco = `Get-Disk.Size` | APROBADO | — (v3.1 previa: libre = 0) |
| F-34 | Veredicto del triaje KAPE (RR-05, hallado en prueba real) | Rutina literal `KAPE_COPY_VERDICT`; ConsoleLog **sintético** con la línea medida, en carpeta con `( ) &`: 0 de 1,319 / 1,200 de 1,319 con 119 errores / 1.319 de 1.319 / sin línea | FALLIDO / PARCIAL / COMPLETADO / NO verificado | APROBADO | — (v3.1 previa: "completada exitosamente" con 0 copiados) |
| F-35 | Comparación SHA-256 de los logs EWF (RR-05b) | Rutina literal `EWF_SHA_COMPARE`; logs con el formato medido de ewfacquire/ewfverify 20230405: iguales (mayúsc./minúsc.), distintos, falta la línea | COINCIDENTE / DISTINTO / NO comparado | APROBADO | — |
| F-36 | Destino con barra final (RR-06, hallado en prueba real) | Rutina literal `TRIM_DEST_SLASH` con `S:\`, `C:\Casos\x\\`, `\\srv\rec\`, ruta sin barra; línea literal de W-01 sobre una carpeta con imagen previa y destino tecleado con barra | `S:`, `C:\Casos\x`, `\\srv\rec`, sin cambios; carpeta detectada como ocupada | APROBADO | — (v3.1 previa: protección omitida) |
| F-37 | Testigo de imagen incompleta (RR-08) | Rutina literal `ADQ_MARK_PARTIAL`; `img.dd` de 200 bytes y su log en carpeta con `( ) &`; segundo nombre sin archivos | Testigo con nombres y tamaños; hash de la imagen sin cambios; sin testigo si no hay archivos | APROBADO | — |
| F-38 | KAPE no escribe en el volumen que lee (fusión con el repositorio) | Líneas literales del módulo KAPE y `ADQ_CHECK_DEST_NOT_SOURCE`; origen `C:`, destinos `C:\…`, `E:\…` y `\\srv\…` | `C:` bloqueado; otro volumen y red permitidos; `DRV_LETTER`/`DRV_PATH` restaurados | APROBADO | — |
| F-39 | ConsoleLog de KAPE junto a la evidencia (fusión con el repositorio) | Líneas literales con `:ACQUIRE` sustituido por un stub que crea un ConsoleLog; carpeta con `( ) &` y un ConsoleLog previo de otro caso | Solo el nuevo se mueve al destino; el previo no se toca | APROBADO | — |
| F-40 | Nombres con `% ! ^ & ( )` (N1, auditoría del 12/12/2026) | Rutinas literales `SANITIZE_SEG` y `SN_CORE`; nombres con esos caracteres y `%PATH%`, pasados luego por un `call` | Todos sustituidos por `_`; el valor llega intacto tras el `call` | APROBADO | — |
| F-41 | UNC al propio equipo en la imagen de disco (N2) | Rutina literal `ADQ_DVS_UNCRES`; nueve rutas (`\\localhost`, `\\127.0.0.1`, `\\<equipo>`, `\\?\`, `\\.\`, `\\?\UNC\`, servidor remoto…) y un disco físico consultado con `Get-Partition` (solo lectura) | Las del propio equipo se resuelven a su letra y se bloquean si es la del origen; las que no se resuelven, también; el servidor remoto pasa | APROBADO | — |
| F-42 | Sin "finalizado correctamente" tras una imagen incompleta (N4) | Rutina literal `CHECK_ADQ_COMPLETENESS`; imagen vacía, truncada, inexistente y exacta | PARCIAL / PARCIAL / NOVERIF / sin marca | APROBADO | — |
| F-43 | Sellado con el cerrojo ocupado o un archivo ilegible (N6) | `journal_seal.ps1` real; mutex tomado por la prueba; archivo abierto en exclusiva | Código 1 y ningún sello escrito; el archivo ilegible queda nombrado en `reason` y la cadena verifica | APROBADO | — |
| F-44 | KAPE: nombre saneado y carpeta ocupada (N8) | Líneas literales del módulo KAPE; carpeta con un archivo previo | Nombre saneado; carpeta ocupada rechazada y su contenido intacto | APROBADO | — |
| F-45 | Reintento tras un fallo de imagen (N11) | Rutina literal `ADQ_RETRY_NEWNAME`; carpeta con una imagen parcial y su log | Carpeta y nombre nuevos con sufijo UTC; los archivos del intento fallido intactos | APROBADO | — |
| F-46 | Conversión de Hyper-V sin sobrescribir (N5) | Comprobación literal del script y del .bat (la conversión real necesita el SDK de Windows y un estado guardado) | `CreateNew`, nombre nuevo si existe y `MARK_PARTIAL` tras un fallo | APROBADO | — |
| F-47 | SHA-256 siempre (F-09) | Rutinas literales `HASH_EVIDENCE` y `ASK_HASH_ALGO` con cada opción del menú y con un modo heredado de versiones anteriores | SHA-256 en todos los casos; MD5 y SHA-1 solo añadidos | APROBADO | — |
| F-48 | Opciones de robocopy (F-05/F-06) | Líneas literales; elevado, sin elevar, Windows anterior a 8, archivo suelto y raíz `C:` | `/DCOPY:DAT /XJ` siempre, `/B` solo elevado, raíz como `C:\.` | APROBADO | — |
| F-49 | Copia lógica de una carpeta comparada con el origen | Bloque literal con robocopy y `source_hash.ps1` reales; nombres con `& ( ) % ! ^` y un punto de unión; un archivo alterado y otro borrado tras copiar | COMPLETA / PARCIAL con 2 / sin PowerShell, NO VERIFICADA | APROBADO | — |
| F-50 | Relectura del origen (F-11/S-04) | `ADQ_SRC_REREAD` literal con un origen sintético: igual, distinto, vivo, con el log de dc3dd y ewfacquire, y omitida | COINCIDE / PARCIAL con testigo / no verificable / contra su log / omitida | APROBADO | — |
| F-51 | Cerrojo de sellado entre sistemas | `journal_seal.ps1` real con un cerrojo vigente y otro caducado | Vigente: no se escribe el sello; caducado: se anota, se quita y se sella | APROBADO | — |
| F-52 | Estado de la VM de VirtualBox (D-12) | Líneas literales con `VMState=` y `VMStateChangeTime=` | Solo se toma la clave exacta | APROBADO | — |
| F-53 | Informe de hash con tilde y ñ en el nombre (D-16) | Rutinas literales con página de códigos 65001 | El hash se lee y se cuenta | APROBADO | — |
| F-54 | Veredicto de `adb pull` | Líneas literales con las cuatro combinaciones de código y archivos copiados | AVISO / adquirido / PARCIAL / error | APROBADO | — |
| F-55 | Código real de robocopy en los registros (O-1) | `:ACQUIRE` literal con el envoltorio real | 1 y 16 registrados tal cual | APROBADO | — |
| F-56 | Una sola petición de UAC (D-13) | `launch_noctrlc.ps1` y el arranque del .bat con `RunAs` sustituido por un eco | No vuelve a pedir elevación | APROBADO | — |
| F-57 | Discos padre en el clon completo de VirtualBox | Rutinas literales con un `VBoxManage` falso: cadena de tres discos con el base fuera de la carpeta, y otra a la que le falta un eslabón | El base se copia y se anota; con la cadena rota, clon INCOMPLETO | APROBADO | — |
| F-58 | Huella del `.vbox` de la VM original | Rutina literal con archivos sintéticos: sin cambios, `.vbox-prev` reescrito y `.vbox` ausente | Sin cambios / ALTERACIÓN declarada / NO MEDIDO | APROBADO | — |
| F-59 | Motor de Docker | `docker.exe` falso que responde, falla o se cuelga | Disponible / parado / cortado a los 8 s | APROBADO | — |
| F-60 | Copia lógica de **un solo archivo** | Bloque literal con robocopy y `source_hash.ps1` reales: archivo en la raíz de una unidad (`subst`), nombre y carpeta con `! ^ % & ( )`, y un archivo que ya no está | COMPLETA / COMPLETA / NO VERIFICADA | APROBADO | — (con el código del 21/12: raíz, NO VERIFICADA; `!` en el nombre, COMPLETA sin haber copiado nada; `!` en la carpeta, NO VERIFICADA sin copiar) |
| F-61 | "Tres listas de hash" de los clones completos | Rutina literal `HASH3_CHECK`: las tres, falta una, una sin motor y una incompleta | Solo se anuncian si están completas | APROBADO | — |
| F-62 | Destino con `!`, `%` o `^` | `VALIDATE_DEST_DIR` literal | Rechazado; `& ( ) ' [ ]` y espacios, admitidos | APROBADO | — |
| F-63 | Veredicto de la imagen de disco | Rutinas literales con salidas de dc3dd, ewfacquire, FTK y dd: 18 casos (tamaño distinto, sectores ilegibles, hash o verificación que no coincide) | PARCIAL con motivo; NO VERIFICADA si no se pudo comprobar | APROBADO | — |
| F-64 | Un informe de hash no pisa a otro | Dos adquisiciones en la misma carpeta | El primero se conserva; la cabecera dice si es PARCIAL | APROBADO | — |
| F-65 y F-66 | Discos y memoria de Hyper-V | Módulo de Hyper-V falso: cadena de discos, nombres repetidos y con tildes, consulta que falla, `.vmrs` que no se copia | Nada se da por completo si no lo está; no se arranca la VM si falta la RAM | APROBADO | — |
| F-67 y F-68 | Memoria, clon y reconstrucción de VMware | `vmrun` falso y discos sintéticos: suspensión denegada, `.vmem` corto, candado huérfano, memoria y discos fuera de la carpeta, carpetas `.lck` | Estado medido; el clon dice lo que falta; un snapshot no se confunde con el estado actual | APROBADO | — |
| F-69 | Clon y snapshots de VirtualBox | `VBoxManage` falso que responde como el real (`SnapFldr`, barras duplicadas): discos con el mismo nombre, en piezas o solo en un snapshot, archivos de snapshots y memoria de una VM guardada; 10 casos | Se copian todos o queda INCOMPLETO; si falta la carpeta, se avisa | APROBADO | — |
| F-70 | Volcado de RAM incompleto | Volcado simulado (no lee la memoria): menor que la RAM, con error y abortado | PARCIAL | APROBADO | — |
| F-71 | Hora UTC tras un cambio del reloj | Saltos de una hora en los dos sentidos | La marca sigue siendo la UTC real | APROBADO | — |
| F-72 | Registro de comandos | Comando de más de 1023 caracteres y registro retenido por otro programa | Se guarda entero; si no se puede escribir, pasa al diario | APROBADO | — |
| F-73 | Dos casos con el mismo principio de nombre | Nombres que coinciden en los primeros 24 caracteres | Carpetas distintas; al reabrir, la suya | APROBADO | — |
| F-74 | Desbloqueo y disco de Windows | Rutinas literales con respuestas simuladas | Solo COMPROBADO si se vuelve a leer; el disco del sistema no se bloquea | APROBADO | — |
| F-75 | Docker y ADB | `docker.exe`, `adb.exe` y `7zr.exe` falsos: 23 casos | Nada se pisa ni se queda sin hash; lo que no se copió queda PARCIAL, y lo que no se pudo comparar, SIN VERIFICAR | APROBADO | — |
| F-76 | Conversión con QEMU | `qemu-img` real: VHD de VirtualBox, VHD diferencial y snapshot VMDK | Tamaño y contenido exactos; el diferencial se rechaza | APROBADO | — |
| F-77 | Hyper-V: nombres repetidos y pausa | Módulo falso: 8 casos | Dos VMs con el mismo nombre se rechazan; una VM en pausa vuelve a pausa | APROBADO | — |
| F-78 | Destino en el disco de origen | IP propia, `127.0.0.3`, `localhost.`, `::1`, `subst` y unión NTFS, de verdad | Bloqueado; en otro disco se acepta | APROBADO | — |
| F-79 | CTRL+BREAK | Envoltorio y robocopy reales | Interrumpida, no completada; `Verificar-Sellos` avisa de la sesión sin cerrar | APROBADO | — |
| F-80 | Destino en un disco virtual montado | Lector real con la consulta a Windows simulada | Bloqueado si su archivo está en el disco de origen; si no se sabe, lo confirma el operador | APROBADO | — |
| F-81 | CTRL+C repetido | Envoltorio real en su propia consola: otro CTRL+C con la pregunta abierta, y un envoltorio que muere sin resultado | La herramienta espera parada; al continuar o abortar consta su código real; sin resultado no hay éxito | APROBADO | — |
| F-82 | Formato de salida en VirtualBox | Menú literal, 16 casos: las cinco opciones, con y sin formato de origen conocido, en los dos idiomas | Ninguna opción cierra AMBARDFIR | APROBADO | — |
| F-83 | Salida, menú de VMs y partición sin administrador | Rutinas literales en los dos idiomas: 14 casos | Pausa después del último sello; la opción 5 lleva a la revisión de cifrado; la partición avisa, pregunta y deja la decisión en el diario | APROBADO | — |
| F-84 | Cifrado de un disco virtual | `qemu-img` real y discos sintéticos con cabecera de LUKS, de BitLocker o NTFS sin cifrar, en RAW, VMDK, QCOW2, VHDX y VDI: 7 casos | Detecta los dos cifrados, no da falsos positivos y el disco no cambia | APROBADO | — |
| F-85 | Verificar los sellos de una copia | `Verificar-Sellos.bat` real, con los originales en su sitio, desde cmd y desde PowerShell: 23 casos | Se comprueba la copia: detecta un registro alterado o que falta, acepta la copia íntegra y avisa de lo que está fuera o de un cambio de ruta que no sirve; si está mal escrito, código 2 | APROBADO | — |
| F-86 | Cada asiento en el diario de su evidencia | Rutinas literales y sellos reales: la entrada de todos los menús, una copia lógica después de otra evidencia, un diario escrito antes de crear la carpeta del módulo y la opción 8: 21 casos | Ningún menú hereda la carpeta anterior; la copia lógica tiene su diario; todo diario escrito queda sellado y un cambio en él se detecta | APROBADO | — |
| F-17 | Las pruebas no modifican el proyecto | Hash del .bat al inicio y al final | Iguales | APROBADO | APROBADO |
| H-01 | Manifiesto de herramientas | `Verificar-Herramientas.ps1` | 2 584 coinciden, 0 incidencias | APROBADO | — |

Resultado de la v3.1: **5/5 estáticas y 39/39 funcionales** (29/11/2026, después de la fusión; antes, el 28/11/2026, después de los arreglos de las pruebas reales, RR-05…RR-08 incluidos). P-02 cuenta 585 etiquetas: la fusión añade `SANITIZE_NAME_IN` y `VBOX_PARSE_VM_LINE_IN` y quita `TIH_HMF`, `TIH_PS` y `TIH_CHECK` (el inventario ya no tiene plan B con PowerShell).

Después de la auditoría del 12–13/12/2026 (N1…N11, «Auditoría integral» en [INFORME_AUDITORIA.md](INFORME_AUDITORIA.md)): **5/5 estáticas y 45 de 46 funcionales**, 0 fallidas. La que falta es F-27, que no se ejecuta porque en el equipo no está `qemu-img.exe`. P-02 cuenta ahora 594 etiquetas. F-40…F-46 son nuevas. N3 (sellar los logs de ewfacquire y robocopy), W-07 y W-14 no tienen prueba propia: solo se comprobó que el resto sigue pasando.

Después de los cambios del 20–21/12/2026 (SHA-256 siempre, copia lógica verificada, relectura del origen, cerrojo de sellado y los fallos de las pruebas reales del apartado 5.3): **5/5 estáticas y 58 de 59 funcionales** en el repositorio, 0 fallidas; P-02 cuenta 628 etiquetas. F-27 no se ejecuta en el repositorio porque no trae `qemu-img`; en una copia con las herramientas del paquete completo pasan **59 de 59**, F-27 con `qemu-img` real. F-47…F-59 son nuevas.

El 22/12/2026 volví a revisar el código nuevo del 20–21/12 y salieron fallos que esas pruebas no
cubrían, sobre todo en la copia lógica de un solo archivo (F-49 solo probaba carpetas). Después de
arreglarlos: **5/5 estáticas y 61 de 62 funcionales** en el repositorio, 0 fallidas, y **62 de 62**
en la copia con `qemu-img`; P-02 cuenta 631 etiquetas. F-60…F-62 son nuevas y F-57 y F-58 tienen
más casos.

El 26/12/2026, después de revisar las dos versiones enteras (v3.1.2): **5/5 estáticas y 79 de 81
funcionales** en el repositorio, 0 fallidas, y **81 de 81** en la copia con las herramientas. F-27 y
F-76 no se ejecutan en el repositorio porque no trae `qemu-img`. P-02 cuenta 734 etiquetas. F-63…F-81
son nuevas.

Ese mismo día, después de repetir los módulos de VMs, Docker y ADB en real (v3.1.3, apartado 5.6): **7/7
estáticas y 80 de 82 funcionales** en el repositorio, 0 fallidas, y **82 de 82** en la copia con las
herramientas. P-02 cuenta 736 etiquetas. P-06, P-07 y F-82 son nuevas.

Con la v3.1.4, también del 26/12/2026: **7/7 estáticas y 82 de 85 funcionales** en el repositorio, 0 fallidas, y
**85 de 85** en la copia con las herramientas. F-27, F-76 y F-84 necesitan `qemu-img`. P-02 cuenta 739 etiquetas.
F-83, F-84 y F-85 son nuevas y F-75 tiene cuatro casos más. Con el código de la v3.1.3 fallan F-83 y esos cuatro casos;
con su verificador de sellos falla F-85.

Con la v3.1.5, el 31/12/2026: **7/7 estáticas y 83 de 86 funcionales** en el repositorio, 0 fallidas, y **86 de 86** en
la copia con las herramientas. P-02 cuenta 739 etiquetas. F-86 es nueva y con el código de la v3.1.4 falla.

Con la v3.1.6, el 01/01/2027, el resultado es el mismo en las dos copias. Solo cambian los comentarios.

## 2. Pruebas de la primera auditoría (código v3.0)

| ID | Objetivo | Estado | Observación |
|---|---|---|---|
| T-01 | Parseo de .ps1 | APROBADO | 0 errores |
| T-02 | `Listar-DiscosVM.ps1` con VirtualBox/VMware sintéticos (nombre `VM Ñandú & test`) | APROBADO | Base, diferencial, ausente y .vmx inexistente correctos |
| T-03 | `Listar-DiscosVM.ps1` no modifica las entradas | APROBADO | Hash de 10 archivos idéntico antes/después |
| T-07 | Caso `..` | FALLIDO | Corregido en v3.1 (F-14) |
| T-10 | Inyección por nombre de VMDK | FALLIDO | Corregido en v3.1 (F-11) |
| T-11 | Apóstrofo en el destino de consolidación Hyper-V | FALLIDO | Corregido en v3.1 por inspección; sin Hyper-V para probarlo |
| T-12 | Codificación de `.raw.info.txt`/`.sha256` | FALLIDO | Corregido en v3.1 (UTF-8; `.sha256` sin BOM) |
| T-13 | `qemu-img` con los parámetros del .bat sobre vmdk/vhdx/vdi sintéticos | APROBADO | rc=0, RAW de 67 108 864 bytes, origen intacto; errores → rc=1 |
| T-14 | Firmas Authenticode | INFORMATIVO | 184 válidas, 56 sin firma, 1 error (qemu-img) |
| T-16 | Bloqueo de escritura, adquisiciones reales, hipervisores, disco lleno, cierre a mitad | **BLOQUEADO** | Prohibido sobre equipos reales / sin hardware ni software |

## 3. Comprobaciones de la segunda auditoría (código v3.1)

Con montajes propios: `docker.exe` y `adb.exe` falsos (para ver los argumentos de S-20/S-21),
`robocopy` real con un archivo bloqueado (`/R:1 /W:1`: 1 s, ERROR 32, código 9), permisos que
impiden escribir en `Logs` (W-07), `UTCNOW` con una base de un día antes (W-10) y 8 formas de
atacar los sellos. Encontraron la regresión R-01 y los defectos R-02…R-09 y R-F01…R-F04, ya
arreglados y cubiertos por F-18…F-20.

## Tercera revisión (arreglos de adquisición)

Se repasaron los arreglos de adquisición (S-05, S-06, F-10, W-16, F-16, R-F10, R-03, R-10, R-13, R-14, R-16, W-19). No había errores de sintaxis, pero sí 15 defectos (R3-01…R3-15). En ese momento se arreglaron R3-01…R3-04, R3-06, R3-08…R3-12, R3-14 y parte de R3-13 (pruebas F-29 y F-30). R3-05, R3-07, R3-15 y el resto de R3-13 se arreglaron después, en el cuarto lote del 23/11/2026. El detalle está en [INFORME_AUDITORIA.md](INFORME_AUDITORIA.md#tercera-revisión).

## 4. Lo que no se probó en Windows

- Un teléfono Android físico (los módulos de Android se probaron con el emulador) y un disco físico
  conectado a una VM de Hyper-V.
- PowerShell 2.0 / Windows 7 (no se puede instalar en Windows 11; solo el análisis estático P-05).
- Cerrar la ventana a mitad de una adquisición real (en el apartado 5 está lo que se hizo con discos
  virtuales).

## 5. Pruebas reales en mi equipo (25–28/11/2026)

Entorno: Windows 11 Pro build 26300, PowerShell 5.1, consola como administrador (aprobé yo cada
UAC), 32 GB de RAM y un USB Kingston DataTraveler 3.0 de 61 991 813 120 bytes (sin datos míos
importantes; autoricé crear y borrar un archivo de prueba). La copia de trabajo estaba en
`C:\Pruebas_AMBARDFIR_Reales\AMBARDFIR`, y las evidencias que salieron no van en la entrega. Las
respuestas a los menús las mandó un controlador que espera a que salga cada pregunta
(`expect.ps1`), y cada sesión tiene su transcripción completa. Cada resultado se comparó con una
medida independiente (lectura cruda del disco con .NET, `Get-FileHash`, `ewfinfo`), no solo con lo
que dice AMBARDFIR.

| ID | Qué se probó | Resultado medido | Veredicto |
|---|---|---|---|
| L-01 | Volcado de RAM (DumpIt) | 35 420 372 992 bytes; SHA-256 de AMBARDFIR = `Get-FileHash` = tercera herramienta | APROBADO |
| L-02 | No sobrescribir un volcado previo | Rechazado; nombre único propuesto | APROBADO |
| L-07 | Aviso de destino en el mismo volumen | Aparece y la respuesta queda en el diario | APROBADO |
| WB-1 | Bloqueo de escritura (menú 7) | Escritura permitida antes; rechazada después ("protegido contra escritura"); el hash del USB fue idéntico 4 días después. Que el atributo sobreviviera a un reinicio lo anoté yo, sin registro que lo pruebe | APROBADO |
| L-03 | Imagen dc3dd del USB | SHA-256 de la imagen = lectura cruda independiente `65629636…43B6`; repetida 4 días después, igual | APROBADO |
| L-04 | Imagen E01 + ewfverify | ewfverify OK; SHA-256 recalculado = el del origen | APROBADO; halló **RR-04** |
| R-F05 | Destino dentro del origen (copia lógica) | Bloqueado | APROBADO |
| L-09 | Evaluación de cifrado | Informe correcto; declara lo no evaluable | APROBADO; halló un informe de hash sobrescrito (corregido) |
| L-12 | Menús 8, 5 y 6 | Funcionan sin errores | APROBADO |
| SE-1 | Sellado de registros reales | 18+ sellos verificados; 1 byte cambiado y 1 sello borrado → rc=1 (sobre una **copia**) | APROBADO |
| RR-03 | Examinador en la cabecera del diario | Visible en los diarios reales | APROBADO tras corregir RR-03 |
| L-13 | Triaje KAPE (KapeTriage, zip) | KAPE 1.3.0.2 copió **0 de 1 319** archivos ("Solicitud no compatible", RawDiskLib) y salió 0; AMBARDFIR decía "completada exitosamente" | **FALLIDO → corregido (RR-05)** |

Fallos que solo salieron con hardware real (todos arreglados; CHANGELOG, «Arreglos
de las primeras pruebas reales»): **RR-01** espacio libre = 0 sin wmic; **RR-02** falso "TRUNCADA" por el
redondeo CHS de `Win32_DiskDrive.Size` (61 985 710 080 frente a 61 991 813 120 bytes); **RR-03** el
examinador no salía en la cabecera; **RR-04** textos que prometían un SHA-256 dentro del E01;
**RR-05** falso éxito de KAPE y comparación a mano del SHA-256 de los logs EWF; **RR-06** la
protección contra sobrescritura no saltaba con un destino en la raíz de una unidad; **RR-07** disco
lleno informado como "no se pudo comprobar"; **RR-08** imagen cortada sin marcar.

### 5.1 Repeticiones y pruebas con discos virtuales (28/11/2026)

Para no volver a leer 62 GB a ~25 MB/s y poder llenar un disco sin riesgo, creé dos discos virtuales
VHDX en mi SSD (origen de 2 GiB con 22 archivos conocidos y 400 MB aleatorios; destino de 300 MB).
No se escribió ningún disco real.

| ID | Qué se probó | Resultado medido | Veredicto |
|---|---|---|---|
| RR-02 real | dc3dd del USB con el código corregido | "Tamaño idéntico al origen: 61991813120 bytes"; SHA-256 `65629636…43B6`, igual que 4 días antes | APROBADO |
| V-01 | dc3dd del disco virtual (declarado estático, con volumen montado) | La sonda lo trató como VIVO y lo registró; "TRANSFERENCIA VERIFICADA"; tamaño idéntico (2 147 483 648); SHA-256 = lectura cruda independiente `76BF27A6…DE7C3` | APROBADO |
| V-02 | E01 del disco virtual (2 segmentos) | ewfverify OK; **RR-05b en real**: "SHA-256 COINCIDENTE" entre los dos logs (`76bf27a6…`), igual a V-01 | APROBADO |
| V-03 | Disco lleno: origen de 2 GiB a destino de 300 MB | Aviso de espacio; dc3dd "No space left on device"; AMBARDFIR informa error (código 1), sin declarar éxito | APROBADO; halló **RR-06, RR-07, RR-08** |
| V-04 | Destino `S:\` con un nombre ya usado | **Antes de RR-06: la protección contra sobrescritura NO saltó** (doble barra); tras RR-06: "ya existe y no esta vacia" | FALLIDO → corregido y repetido: APROBADO |
| V-05 | Destino lleno (0 bytes) y fallo de dc3dd tras RR-07/RR-08 | Aviso "menos espacio libre"; testigo `_PARCIAL_<fecha>.txt` con archivos y tamaños; imagen sin tocar | APROBADO |
| WB-2 | Desbloqueo por el menú 7 | `IsReadOnly=False`; escritura permitida; archivo de prueba borrado | APROBADO |
| L-08 | Copia lógica con archivo bloqueado (`/R:1 /W:1`) | 21 de 22 copiados (ERROR 32 en `bloqueado.db`); marcada PARCIAL con testigo y hashes `_PARCIAL` | APROBADO |
| L-09b | Evaluación de cifrado (repetición) | "Informe generado… no ha habido adquisición"; hash en `<informe>.sha256.txt` | APROBADO |

Sin probar en real: cortar una imagen cerrando la ventana o con CTRL+C (el controlador de las
respuestas no puede mandar CTRL+C). La ruta de error de la herramienta sí se probó, con el disco
lleno (V-03/V-05).

### 5.2 Después de la fusión (29/11/2026)

Código ya fusionado (CHANGELOG, «Fusión de las dos líneas de desarrollo»), como administrador. El destino de
KAPE fue un disco virtual nuevo de 200 MB (`destino_kape_200MB.vhdx`, letra K:). No se escribió
ningún disco real.

| ID | Qué se probó | Resultado medido | Veredicto |
|---|---|---|---|
| FU-01 | KAPE con origen `C:` y destino `C:\Pruebas_AMBARDFIR_Reales\Evidencias\KAPE_fusion` | "El destino está en el MISMO disco que el origen. No se permite."; asiento "BLOQUEADO" en el diario; vuelve a pedir el destino; KAPE no se ejecuta | APROBADO |
| FU-02 | KAPE con destino `K:\` (raíz con barra final), a través del wrapper con `-Lang` y `cmd /d` | `--tdest K:\KAPE\<equipo>_…` sin doble barra; KAPE copió 0 de 1 178 ("Solicitud no compatible", como en L-13); su ConsoleLog quedó **junto a la evidencia** en K: y ninguno en la carpeta de KAPE; veredicto "Triaje KAPE FALLIDO: copiados 0 de 1178"; contenedor hasheado (anoté el SHA-256 `faa19a33…7bbf`, pero el informe de hash se quedó en el USB y no hay copia en el proyecto) | APROBADO |
| FU-03 | Inventario de herramientas tras retirar el respaldo con PowerShell | "motor de hash: HashMyFiles SHA256" en el diario | APROBADO |
| FU-04 | Volcado de RAM con destino en `C:` (unidad del sistema), respuesta N | **Un único** aviso ("mismo volumen"); el de `:RAM_DEST_SYSDRIVE` no se incorporó y no aparece; asiento "El operador NO lo acepto"; vuelve a pedir el destino; no se crea ninguna carpeta ni volcado | APROBADO |

### 5.3 VirtualBox, ADB y copia lógica verificada (20–21/12/2026)

Código con los cambios del 20/12/2026, sin commit, en una copia aparte con las herramientas del
paquete completo. Los menús se manejaron con una consola ConPTY que responde a cada pregunta
cuando aparece (con la entrada redirigida, `set /p` lee vacío tras `chcp 65001`). Objetivos: la VM
de prueba de VirtualBox `VM Ñandú & test` (apagada, con un snapshot y un disco padre fuera de su
carpeta), el emulador de Android de WSL y carpetas sintéticas. Ningún disco físico, USB ni la RAM del
equipo. Detalle completo en `Pruebas\resultados\RESULTADOS_windows_reales_20261220.txt`.

La primera tanda, sin elevar, encontró cinco fallos:
- D-12: la VM apagada salía como "estado transitorio" y no se podía adquirir. El `^` de
  `findstr "^VMState="` se perdía con la expansión retardada y también casaba `VMStateChangeTime`.
- D-13: al relanzarse sin Ctrl+C, el `.bat` perdía `/ELEVADO` y volvía a pedir UAC.
- D-16: con un nombre de VM con `Ñ` y `ú`, `findstr` no abría el archivo de hashes y la imagen RAW
  se quedaba sin hash.
- El clon completo no copiaba el disco padre que está fuera de la carpeta de la VM.
- `adb pull` de `/data` sin root decía "0 files pulled" con código 0 y AMBARDFIR lo daba por
  adquirido, con una carpeta vacía y un `.7z` hasheados.

Además, robocopy dejaba en el registro de comandos el código ya reducido a 1 y no el real, el
testigo de copia parcial no entraba en el sello y el menú decía "Docker (disponible)" con el motor
parado. Todo se arregló el 21/12/2026 y se repitió, esta vez con la consola ya elevada:

| ID | Qué se probó | Resultado medido | Veredicto |
|---|---|---|---|
| RW-02' | Disco de la VM apagada, formato original y RAW con `qemu-img` | "Apagada" y `VMState=poweroff` en el diario; SHA-256 del VDI y del RAW = `Get-FileHash`; aviso de que VirtualBox reescribió el `.vbox` y el `.vbox-prev`; 13 sellos, verificador CORRECTO | APROBADO |
| RW-02'b | Clon completo (opción 3) | El disco padre (`debian12.vdi`, fuera de la carpeta) se copia a `Discos_Externos` con el mismo SHA-256 que el original; `.vbox` sin cambios; 6 sellos CORRECTO | APROBADO |
| RW-02'c | Qué archivos de la VM de origen cambió VirtualBox | Solo al adquirir el disco: `.vbox` con el mismo contenido y fecha nueva, `.vbox-prev` rotado y `VirtualBox.xml` con fecha nueva. Discos, snapshot y logs sin cambios | APROBADO (declarado en el diario) |
| RW-04a' | ADB contra el emulador, `pull` de una carpeta con nombres con espacios `& ( ) %` | 3 archivos con el mismo SHA-256 que `sha256sum` en el emulador; `.7z` comprobado y hasheado; 5 sellos CORRECTO | APROBADO |
| RW-04b' | `pull` de `/data` sin root | AVISO "no copió ningún archivo", sin carpeta, sin `.7z` y sin "adquirido" | APROBADO |
| RW-05a' | Copia lógica con robocopy de una carpeta con `& ( ) % ! ^` y un punto de unión | El navegador muestra los nombres reales; comparación COMPLETA; código real de robocopy (1) en el registro de comandos | APROBADO |
| RW-05c' | Copia con un archivo bloqueado por rango por otro proceso | robocopy ERROR 32, 5 de 6 copiados, comparación PARCIAL, código real 9 registrado, testigo sellado; 13 sellos CORRECTO | APROBADO |
| RW-05b' | Copia con un archivo abierto con `FileShare.None` | Elevado, robocopy `/B` sí lo lee: COMPLETA 6/6. No se puede comparar con la primera tanda, que fue sin elevar | NO COMPARABLE |
| RW-03 | Docker con un contenedor | Docker Desktop no arranca en el equipo | NO EJECUTADA |
| RW-00' | Que no se pida UAC dos veces | No se repitió en real porque exige aceptar un UAC; lo cubre F-56 | SOLO PRUEBA FUNCIONAL |

El 22/12/2026, tras los últimos arreglos, repetí en real lo que habían tocado, con los menús y sin
elevar:

| ID | Qué se probó | Resultado medido | Veredicto |
|---|---|---|---|
| RW-06a | Copia lógica de un solo archivo, `informe! ^1 (a) & b%.bin`, en la carpeta `Car!peta (x) & y`, pasando por "subir un nivel" | COMPLETA; mismo nombre y mismo SHA-256 que el original; ruta entera en el diario | APROBADO |
| RW-06b | Un archivo en la raíz de una unidad (`subst Q:`) | COMPLETA; mismo SHA-256 | APROBADO |
| RW-06c | Destino con `!` | Rechazado, se vuelve a pedir y no se crea ninguna carpeta | APROBADO |
| RW-06d | Clon completo de una VM de VirtualBox a la que le falta el disco padre (VM de 4 MB creada para esto) | "Clon INCOMPLETO" en pantalla y ERROR en el diario con el disco que falta | APROBADO |
| RW-06e | Clon completo de la VM de prueba | Tres listas de hash; disco, snapshot y `.vbox` copiados con el mismo SHA-256; la VM original no cambió | APROBADO |

Los sellos de las dos sesiones dan CORRECTO. Al terminar un clon incompleto la pantalla sigue
explicando cómo registrarlo en VirtualBox: hay que hacer caso del aviso de INCOMPLETO.

Sin probar en real en esta tanda: el volcado de RAM de una VM de VirtualBox y Docker.

### 5.4 VMs, Docker y CTRL+C (13/12/2026)

Esta tanda es anterior a la del apartado 5.3, pero no estaba en los informes, que decían que VMware,
Hyper-V y Docker nunca se habían probado en Windows. Se hizo con VMware Workstation 26.0.1, VirtualBox
7.2.22, Hyper-V (Debian 12, generación 1) y Docker Desktop 4.102, con VMs y contenedores de prueba. La
lista completa está en `Pruebas\resultados\RESULTADOS_windows_VM_20261213.txt`.

| Bloque | Aprobadas | Fallidas | Sin ejecutar |
|---|---|---|---|
| Comunes (CTRL+C, cierre de la ventana) | 4 | 4 | 0 |
| VMware | 7 | 2 | 0 |
| VirtualBox | 0 | 5 | 2 |
| Hyper-V | 5 | 1 | 1 (disco físico conectado a la VM) |
| Docker | 5 | 1 | 0 |
| ADB | 1 | 1 | 4 (sin dispositivo) |

Los fallos más serios: el clon completo de VMware cerraba AMBARDFIR (D-11), con la suspensión
denegada se copiaba la memoria igualmente (D-10), VirtualBox no reconocía el estado de ninguna VM
(D-12), Hyper-V no copiaba discos en dos de sus tres modos (D-14) y CTRL+BREAK constaba como éxito
(D-03). Lo de VirtualBox se arregló el 21/12 y se repitió en real (apartado 5.3). Los demás están
arreglados en la v3.1.2 y repetidos en real el 26/12 (apartado 5.6).

### 5.5 Discos virtuales (26/12/2026)

Consola como administrador y menús manejados con ConPTY. El origen fue un disco virtual de prueba de
64 MiB (`.vhd`) montado en solo lectura. Antes de cada imagen se comprobó que el disco elegido era ese
y no uno físico. El SHA-256 de su contenido se calculó aparte.

| ID | Qué se probó | Resultado medido | Veredicto |
|---|---|---|---|
| RW-07a | Imagen con dc3dd | 131 072 sectores, 0 ilegibles; imagen de 67 108 864 bytes; el SHA-256 de la herramienta, el de la relectura y el calculado aparte coinciden | APROBADO |
| RW-07b | Imagen con dd | Mismo tamaño y mismo SHA-256; relectura automática del origen | APROBADO |
| RW-07c | E01 con ewfacquire | El SHA-256 de `ewfacquire`, el de `ewfverify` y el de la relectura coinciden | APROBADO |
| RW-07d | E01 con FTK Imager | La relectura coincide; `ewfverify`, lanzado aparte, da el mismo SHA-256 | APROBADO |
| RW-07e | Repetir con un nombre que ya existe | Rechazado; la imagen anterior no cambia | APROBADO |
| RW-07f | Destino en un disco virtual cuyo archivo está dentro del disco de origen | Bloqueado, dice qué archivo es, vuelve a pedir el destino y no crea nada | APROBADO |
| RW-07g | Sellos de las sesiones | CORRECTO con `journal_seal.ps1` y con `verificar_sellos.sh` | APROBADO |
| RW-07h | Copia lógica de 6 archivos de 1,2 GB y tres CTRL+C seguidos | Antes del arreglo: el envoltorio se cerró, el registro decía "Éxito" y robocopy siguió solo; la comparación dejó la copia PARCIAL. Después: robocopy espera parado, y al contestar "continuar" la copia acaba COMPLETA | APROBADO tras arreglarlo |

Todo con el código de la v3.1.2, menos RW-07f, que es anterior a los dos últimos arreglos (la
comparación de ADB y el CTRL+C repetido). Ninguno toca la comprobación del destino. Detalle en
`Pruebas\resultados\RESULTADOS_windows_reales_20261220.txt`.

### 5.6 VMs, Docker y ADB otra vez (26/12/2026)

El mismo día activé la virtualización en la BIOS y repetí los módulos que en la v3.1.2 solo tenían
pruebas simuladas. VMware Workstation 26.0.1, VirtualBox 7.2.22, Hyper-V y Docker Desktop, con VMs y
contenedores creados para esto (nombres con ñ, `&` y apóstrofo, y contenido conocido), y el emulador de
Android 11. Los SHA-256 se calcularon aparte con otra herramienta.

| ID | Qué se probó | Resultado medido | Veredicto |
|---|---|---|---|
| RW-08a | VMware: suspensión rechazada y aceptada, reanudación, memoria | Rechazada, no suspende ni da por buena una memoria; aceptada, la copia | APROBADO |
| RW-08b | VMware: imagen RAW en caliente y congelando con snapshot | Las dos con el mismo SHA-256 que una conversión hecha aparte | APROBADO |
| RW-08c | VMware: clon completo | Los archivos eran iguales, pero VMware no abría el clon por los `.lck`. Arreglado: el clon vuelve a su snapshot, arranca y se suspende; todos los archivos con hash | APROBADO tras arreglarlo |
| RW-08c2 | VMware: VM suspendida y VM apagada, y dos clones seguidos al mismo destino | Las lista como "Suspendida" y "Apagada"; memoria suspendida idéntica al original; apagada, no ofrece reanudar; cada clon en su carpeta | APROBADO |
| RW-08d | Hyper-V: memoria, discos en los tres modos, conversión a RAW y clon con Export | Los discos coinciden con el origen; el clon se importa con un identificador nuevo y arranca | APROBADO |
| RW-08e | VirtualBox: volcado de memoria con la VM encendida | ELF con su hash | APROBADO |
| RW-08f | VirtualBox: memoria de una VM guardada | No la encontraba. Arreglado: `.sav` de 97 286 724 bytes idéntico al original | APROBADO tras arreglarlo |
| RW-08g | VirtualBox: disco completo, solo el base, solo un snapshot y los dos; VDI, VMDK y RAW | El menú de formatos cerraba AMBARDFIR. Arreglado: el contenido coincide con el del disco original en ese punto | APROBADO tras arreglarlo |
| RW-08h | VirtualBox: archivos de los snapshots con el disco completo | No se copiaba ninguno y no avisaba. Arreglado: los tres (`.vdi`, `.sav` y `.nvram`) idénticos al original | APROBADO tras arreglarlo |
| RW-08i | VirtualBox: clon completo, con un disco fuera de la carpeta | Copia igual al origen y origen sin cambios | APROBADO |
| RW-08j | Docker: exportar, volúmenes, dos artefactos seguidos, enlace roto | Contenido igual al del contenedor; el segundo no pisa al primero; avisa de que el listado puede estar incompleto. `docker_inspect.json` no tenía hash: arreglado | APROBADO tras arreglarlo |
| RW-08k | Docker: CTRL+BREAK a mitad de una exportación | Consta como interrumpida; el tar queda como `_PARCIAL.tar`, sin hash | APROBADO |
| RW-08l | ADB: carpeta con ñ, `&`, `%` y paréntesis, varios artefactos, `/data` sin permiso, carpeta legible a medias | Lo legible, copiado y verificado; `/data` avisa de que no copió nada; la carpeta a medias, INCOMPLETA. La ficha del teléfono no tenía hash: arreglado | APROBADO tras arreglarlo |
| RW-08m | ADB: desconectar antes y durante una copia de 700 MB | PARCIAL, con el aviso de conexión perdida | APROBADO |
| RW-08n | Copia lógica abortada con un archivo de 2,5 GB a medias | El archivo ya ocupa su tamaño entero; la comparación lo da como DISTINTO, los otros dos como AUSENTES, y el testigo lo explica | APROBADO |
| RW-08o | Copia de AMBARDFIR sin `launch_noctrlc.ps1` | El arranque dice que el control de CTRL+C está incompleto | APROBADO |
| RW-08p | Docker sin `7zr.exe` | No hace el `.7z`, lo dice, y los archivos sueltos llevan hash | APROBADO |
| RW-08q | Sellos de las 17 sesiones | CORRECTO en todas; detecta un byte cambiado a propósito y avisa de una sesión cortada a la fuerza | APROBADO |

Cada fallo se repitió con el código ya arreglado, que es el de la v3.1.3. El resto de VMware e Hyper-V se probó antes de los
últimos cambios, que no tocan esas partes.

Detalles que se quedan como están: Hyper-V pregunta por consolidar aunque no haya discos diferenciales,
VirtualBox ofrece convertir a RAW un disco que ya es RAW, y rechazar la suspensión de VMware deja una
carpeta que solo tiene el diario.

Sin probar en real: un teléfono físico y un disco físico conectado a una VM de Hyper-V. Detalle en
`Pruebas\resultados\RESULTADOS_windows_reales_20261220.txt`.

### 5.7 Los cambios de la v3.1.4 (26/12/2026)

En Windows, cuatro sesiones enteras en su propia consola (ConPTY), sin administrador, desde el arranque hasta la salida. Los
discos eran archivos de 8 MiB con una partición y solo la cabecera del cifrado, sin datos. En Linux, un usuario creado
para la prueba y borrado al terminar.

| ID | Qué se probó | Resultado medido | Veredicto |
|---|---|---|---|
| RW-09a | Menú 4, opción 5, con tres discos RAW: LUKS, BitLocker y NTFS sin cifrar; en español y en inglés | Detecta los dos cifrados y no marca el NTFS; cada informe queda con su hash; los tres discos conservan su SHA-256 | APROBADO |
| RW-09b | Salir con la opción 0, en español y en inglés | A los 5 segundos la ventana sigue abierta con el hash del último sello; se cierra al pulsar una tecla | APROBADO |
| RW-09c | Sellos de esas cuatro sesiones, con `Verificar-Sellos.bat` y con `verificar_sellos.sh` | CORRECTO, con el mismo hash final que se vio en pantalla | APROBADO |
| RW-09d | Linux: aceptar el relanzamiento con `sudo` mientras otro proceso tiene el cerrojo de sellado y con `AMB_SEAL_LOCK_WAIT=2` | En Debian (sudo 1.9.16), Ubuntu (1.9.15) y Oracle Linux 7.9 (1.8.23), la sesión con `sudo` respeta los 2 segundos | APROBADO |
| RW-09e | LiME en el inventario, con el módulo compilado para el kernel de WSL, en Debian | Consta con su SHA-256, igual al calculado aparte, y el kernel del módulo | APROBADO |
| RW-09f | Copia de una de esas sesiones y de un caso sellado en Linux, con un byte cambiado, sin indicar el cambio de ruta y con el original en su sitio | Antes del arreglo: CORRECTO en los dos sistemas. Después: el cambio se detecta en todos los sellos de cada copia y el original sigue CORRECTO | APROBADO tras arreglarlo |

No se repitieron las adquisiciones reales de los apartados anteriores. Queda sin probar la imagen de una partición sin ser
administrador.

### 5.8 Sesiones para la documentación (31/12/2026)

Con el código de la v3.1.4, sin administrador, y con archivos y un disco virtual inventados. De la primera sesión salen la
animación y la captura de los informes del README. Las pruebas automáticas de Windows se repitieron ese día: 7 de 7 y
85 de 85.

| ID | Qué se probó | Resultado medido | Veredicto |
|---|---|---|---|
| RW-10a | Copia lógica de cinco archivos, desde el arranque hasta la salida | 5 de 5 iguales en SHA-256 y tamaño; cinco sellos. El caso no tiene `Forensic_Journal.log` de la evidencia: los eventos están en el diario del caso | APROBADO |
| RW-10b | Convertir un VMDK de 8 MiB con qemu-img y, en la misma sesión, una copia lógica con otra evidencia | Las dos salen bien, pero los eventos de la copia se escriben en el `Forensic_Journal.log` de la conversión | **FALLIDO**, corregido en la v3.1.5 (apartado 5.9) |

Linux no se repitió: ese día WSL no arrancaba en el equipo.

### 5.9 Los cambios de la v3.1.5 (31/12/2026)

Sesiones en su propia consola, desde el arranque hasta la salida, sin administrador y con archivos y un disco virtual
inventados. RW-11a y RW-11c se hicieron también con la v3.1.4, para comparar; la de RW-11a con esa versión se cortó antes
de salir, con la conversión y la copia ya terminadas.

| ID | Qué se probó | Resultado medido | Veredicto |
|---|---|---|---|
| RW-11a | Lo mismo que RW-10b: convertir un VMDK de 8 MiB y, en la misma sesión, una copia lógica | Con la v3.1.4, los eventos de la copia salen en el diario de la conversión. Con la v3.1.5, cada una tiene el suyo, y el registro de comandos apunta la carpeta de la copia como salida; ocho sellos | APROBADO |
| RW-11b | Copia lógica sola, desde el arranque hasta la salida | Tiene su `Forensic_Journal.log`, sellado; cinco sellos | APROBADO |
| RW-11c | Triaje con KAPE y destino en el disco de origen: el programa lo bloquea, lo anota en el diario de `EV-01` y se cancela ahí | Con la v3.1.4 ese diario queda sin sellar y, al cambiarle una letra en una copia, el verificador responde CORRECTO. Con la v3.1.5 detecta el cambio | APROBADO |
| RW-11d | Sellos de RW-11a y RW-11b con `Verificar-Sellos.bat` y con `verificar_sellos.sh`, y una copia de RW-11b con una letra cambiada en el diario nuevo | Los dos dan CORRECTO en los casos y cinco incidencias en la copia | APROBADO |

En RW-11c no se ejecutó KAPE. El módulo exige administrador, así que en las dos copias de prueba se simuló esa
comprobación y se puso un programa inofensivo en lugar de `kape.exe`. En RW-11d, `verificar_sellos.sh` corrió en Git Bash
sobre Windows, que no equivale a probarlo en Linux.

No se repitieron las pruebas de Linux ni las de sellos cruzados, porque WSL sigue sin arrancar; la v3.1.5 no cambia el
código de Linux. Tampoco se hizo un volcado de RAM, una imagen de disco ni un triaje completo: en esos módulos el cambio
solo está cubierto por F-86.

### 5.10 Los comentarios de la v3.1.6 (01/01/2027)

La v3.1.6 solo cambia comentarios. Se compararon las 15 039 líneas de `AMBARDFIR.bat` que no lo son con las de la v3.1.5,
y son las mismas en el mismo orden. Aun así, `cmd.exe` se mueve por el archivo según la posición en bytes, que sí
cambia, y por eso se repitieron las pruebas automáticas y dos sesiones completas, sin administrador y con datos inventados.

| ID | Qué se probó | Resultado medido | Veredicto |
|---|---|---|---|
| RW-12a | Lo mismo que RW-11a: convertir un VMDK de 8 MiB y, en la misma sesión, una copia lógica | El disco convertido tiene el mismo SHA-256 que el original y los cinco archivos son iguales. Cada adquisición tiene su diario; ocho sellos | APROBADO |
| RW-12b | Copia lógica con el programa en inglés, contestando `Y` a las confirmaciones | COMPLETA, cinco archivos iguales; cinco sellos | APROBADO |
| RW-12c | Sellos de las dos sesiones con `Verificar-Sellos.bat` y con `verificar_sellos.sh` en Git Bash, y una copia de la segunda con un byte cambiado | CORRECTO en las dos con los dos verificadores. El de Windows detecta el cambio en la copia | APROBADO |

No se repitieron la RAM, la imagen de disco, el triaje, las VMs, Docker, Android, Linux ni los sellos cruzados.

## 6. Versión para Linux (29/11/2026)

Entorno: WSL 2 en el mismo equipo (kernel `6.18.58.1-microsoft-standard-WSL2`), como root dentro de
cada distribución. No se leyó ni se escribió ningún disco real. Los orígenes y destinos fueron
dispositivos loop sobre archivos de prueba que crea el propio guion. La memoria volcada es la de
la VM de WSL, y el volcado se borró después de sacarle el hash. Las sesiones se hicieron con el menú
de verdad, pasando las respuestas por la entrada estándar.

### 6.1 Pruebas estáticas y funcionales por distribución

`test_estatico.sh` (8 pruebas; E-08 es shellcheck: el de la distribución en Debian, 0.10.0, y en las demás el binario estático oficial v0.11.0, con su SHA-256 comprobado) y `test_funcional.sh` (32 pruebas):

Instalé 24 de las 25 distribuciones del catálogo de WSL (`wsl --list --online`, 29/11/2026). **RLCPlus-9** no terminó de instalarse: la descarga se quedó parada más de 40 minutos y la corté, así que no está probada. La columna «Faltan» son utilidades que la imagen de WSL no trae.

| Nombre WSL | Sistema | bash | Faltan | Estática · funcional |
|---|---|---|---|---|
| `AlmaLinux-10` | AlmaLinux 10.3 (Mauve Lion) | 5.2.26 | — | 8/8 · 32/32 |
| `AlmaLinux-8` | AlmaLinux 8.10 (Cerulean Leopard) | 4.4.20 | — | 8/8 · 32/32 |
| `AlmaLinux-9` | AlmaLinux 9.9 (Chartreuse Bobcat) | 5.1.8 | — | 8/8 · 32/32 |
| `AlmaLinux-Kitten-10` | AlmaLinux Kitten 10 (Lion Cub) | 5.2.26 | — | 8/8 · 32/32 |
| `archlinux` | Arch Linux | 5.3.20 | hostname | 8/8 · 32/32 |
| `AzureLinux-4` | Azure Linux 4.0 (WSL) | 5.3.9 | hostname | 8/8 · 32/32 |
| `Debian` | Debian GNU/Linux 13 (trixie) | 5.2.37 | — | 8/8 · 32/32 |
| `eLxr` | eLxr 12 (aria) | 5.2.15 | — | 8/8 · 32/32 |
| `FedoraLinux-44` | Fedora Linux 44 (WSL) | 5.3.9 | hostname awk | 8/8 · 32/32 con `gawk` instalado. Sin él: no arranca (código 1) y lo dice (F-33) |
| `FedoraLinux-45` | Fedora Linux 45 (WSL) | 5.3.15 | hostname awk | 8/8 · 32/32 con `gawk` instalado. Sin él: no arranca (código 1) y lo dice (F-33) |
| `kali-linux` | Kali GNU/Linux Rolling | 5.3.9 | — | 8/8 · 32/32 |
| `openSUSE-Leap-16.1` | openSUSE Leap 16.1 | 5.2.37 | lsblk findmnt hostname | 8/8 · 32/32 |
| `openSUSE-Tumbleweed` | openSUSE Tumbleweed | 5.3.20 | lsblk findmnt hostname | 8/8 · 32/32 |
| `OracleLinux_7_9` | Oracle Linux Server 7.9 | 4.2.46 | — | 8/8 · 32/32 |
| `OracleLinux_8_10` | Oracle Linux Server 8.10 | 4.4.20 | hostname | 8/8 · 32/32 |
| `OracleLinux_9_5` | Oracle Linux Server 9.5 | 5.1.8 | hostname | 8/8 · 32/32 |
| `RLCPlus-10` | Rocky Linux from CIQ Plus 10.2 (Red Quartz) | 5.2.26 | — | 8/8 · 32/32 |
| `SUSE-Linux-Enterprise-15-SP6` | SUSE Linux Enterprise Server 15 SP6 | 4.4.23 | — | 8/8 · 32/32 |
| `SUSE-Linux-Enterprise-15-SP7` | SUSE Linux Enterprise Server 15 SP7 | 4.4.23 | hostname | 8/8 · 32/32 |
| `SUSE-Linux-Enterprise-16.1` | SUSE Linux Enterprise Server 16.1 | 5.2.37 | lsblk findmnt hostname | 8/8 · 32/32 |
| `Ubuntu` | Ubuntu 26.04.1 LTS | 5.3.9 | — | 8/8 · 32/32 |
| `Ubuntu-22.04` | Ubuntu 22.04.5 LTS | 5.1.16 | — | 8/8 · 32/32 |
| `Ubuntu-24.04` | Ubuntu 24.04.5 LTS | 5.2.21 | — | 8/8 · 32/32 |
| `Ubuntu-26.04` | Ubuntu 26.04.1 LTS | 5.3.9 | — | 8/8 · 32/32 |

La primera pasada sacó dos fallos, ya arreglados y repetidos en las 24 distribuciones. En Fedora, sin `awk`, los sellos salían mal sin avisar (fallaban 12 pruebas); ahora AMBARDFIR comprueba sus utilidades imprescindibles y no arranca si falta alguna. En Oracle Linux 7.9, util-linux 2.23 no tiene `setsid -w` (fallaban F-07 y F-08); ahora se usa el control de trabajos de bash. En Fedora primero se comprobó que sin `awk` no arranca. Después se instaló `gawk` (5.3.2 en Fedora 44 y 5.4.1 en Fedora 45, con `dnf`) y pasan las 32 funcionales.

Después de los arreglos del apartado 6.3 (tandas 3 y 4), se repitió la pasada en las 24 distribuciones con el resultado de la tabla, más `test_interrupcion.sh` (CTRL+C real).

**CTRL+C (`test_interrupcion.sh`): 4/4 en las 24 distribuciones**, Fedora 44 y 45 incluidas (la prueba no usa `awk`).
- **Terminal:** `script` de util-linux en 21. En Azure Linux 4 y Fedora 44 y 45, que no traen `script`, se usó el módulo `pty` de python3.
- **Herramienta simulada:** `env --default-signal=INT` en 21. En AlmaLinux 8, Oracle Linux 7.9 y 8.10 (coreutils sin esa opción) se usó `timeout --foreground`.
- En Oracle Linux 7.9 (util-linux 2.23, sin `setsid -w`) el modo detectado es `set -m`, probado con su propio bash 4.2.
- **Control negativo:** con una copia de AMBARDFIR sin el aislamiento del grupo de procesos, la prueba falla 4/4 en Debian (con `script` y con python3), Fedora 44 y Oracle Linux 7.9. Así quedan comprobadas las tres combinaciones de terminal y herramienta.

La primera versión de esta prueba era en Python (`test_interrupcion.py`) y la quité: no iba sin python3 y, con la copia sin aislamiento, seguía pasando cuando debía fallar.

**Repetición del 13/12/2026**, después de arreglar los defectos de la auditoría («Auditoría integral» en [INFORME_AUDITORIA.md](INFORME_AUDITORIA.md)). `test_funcional.sh` tiene ahora 46 pruebas: F-34…F-47 son nuevas y las 14 fallan con el código anterior. Resultado (estáticas · funcionales · CTRL+C): Debian 13 8/8 · 46/46 · 4/4; Ubuntu 24.04, Oracle Linux 7.9 (bash 4.2), Fedora 45 y Arch 7/7 · 46/46 · 4/4 (sin shellcheck instalado, E-08 se salta). Compatibilidad de sellos con Windows: 7/7. No se repitió en las otras 19 distribuciones. Sin probar en real: LiME con la ruta entre comillas, una imagen E01 completa con y sin `ewfverify`, la copia de discos con `virsh` y un CTRL+C de verdad durante `sha256sum` (F-45 llama directamente al manejador).

**Repetición del 20–21/12/2026**, con SHA-256 siempre, la copia lógica verificada, la relectura del origen y el cerrojo de sellado. `test_funcional.sh` tiene 54 pruebas (F-48…F-55 nuevas). Resultado: Debian 13 8/8 · 54/54 · 4/4; Ubuntu 24.04, Oracle Linux 7.9, Fedora 45 y Arch 7/7 · 54/54 · 4/4. En la primera pasada Arch dio 52/54: F-49 y F-50 usaban `cmp`, que no está sin diffutils; la prueba compara ahora con bash y AMBARDFIR no lo usa. Sellos con Windows: 9/9.

**Primera repetición del 26/12/2026 (v3.1.2).** `test_funcional.sh` tiene 68 pruebas (F-56…F-69 nuevas). Se pasaron en Oracle Linux 7.9 (bash 4.2) y 9.5 (bash 5.1), instaladas en WSL 1 porque WSL 2 no arrancaba con la virtualización apagada: 7/7 · 68/68 en las dos. CTRL+C: 5/5 en la 9.5 (I-05, el CTRL+C repetido, es nueva), y también 5/5 allí con el bash 4.2 de la 7.9; en la 7.9 no se puede medir porque en WSL 1 su `script` no entrega el CTRL+C (con el código anterior pasa lo mismo). Sellos con Windows, desde la 9.5: 9/9.

**Segunda repetición del 26/12/2026, ya en WSL 2.** Estáticas · funcionales · CTRL+C: Debian 13 8/8 · 68/68 · 5/5; Ubuntu 24.04, Oracle Linux 7.9, Fedora 45 y Arch 7/7 · 68/68 · 5/5. Sellos con Windows, desde Debian: 9/9. Antes hubo que corregir F-65, que fallaba en Debian y Fedora por buscar el testigo con un nombre que no siempre lleva; AMBARDFIR no cambió. No se repitió en las otras 19 distribuciones.

**Tercera repetición del 26/12/2026 (v3.1.4).** `test_funcional.sh` tiene 71 pruebas: F-70 (LiME en el inventario y en el módulo de RAM, con `insmod` simulado), F-71 (variables que conserva `sudo`) y F-72 (verificar una copia con los originales en su sitio, 20 casos) son nuevas, y las tres fallan con el código de la v3.1.3. Debian 13 8/8 · 71/71 · 5/5; Ubuntu 24.04, Oracle Linux 7.9, Fedora 45 y Arch 7/7 · 71/71 · 5/5. Sellos con Windows, desde Debian: 10/10. No se repitió en las otras 19 distribuciones.

### 6.2 Compatibilidad de sellos con Windows

`Linux/Pruebas/Test-SellosCruzados.ps1` (Windows + Debian en WSL): **10/10** desde el 26/12/2026 (antes 9/9).
- X-01: cadena mixta Windows → Linux → Windows.
- X-02 y X-03: cada sistema la verifica, con remapeo `/mnt/c/=C:\` y `C:\=/mnt/c/`.
- X-04: los dos informan el mismo hash del último sello.
- X-05 y X-06: los dos detectan un registro modificado y un sello de Linux editado.
- X-07: restaurado el original, vuelve a verificar.
- X-08: con un cerrojo reciente de Windows (`Forensic_Seals.lock`), Linux no sella.
- X-09: un cerrojo de más de 300 s se anota en el sello, se elimina y Linux sella.
- X-10: sin remapeo, los dos verifican la cadena mixta y detectan una copia alterada.

### 6.3 Pruebas reales (Debian 13 en WSL)

Herramientas: dc3dd (paquete 7.3.1-3; el programa se identifica como 7.2.646), dcfldd 1.9.2, ewf-tools 20140816,
rsync 3.5.0, qemu-utils 10.0.13 y cryptsetup 2.7.5, todas de los paquetes de Debian. AVML 0.21.0 (SHA-256
`e75597dc…4460`) y UAC 3.4.0 (SHA-256 `d333b729…87db`, igual al publicado) se pusieron en `herramientas/`, como si fuera el medio del examinador.
Las versiones de qemu-utils, cryptsetup, AVML y UAC se apuntaron al instalarlas, el 29/11/2026, y no constan en los
archivos de resultados.

| ID | Qué se probó | Resultado medido | Veredicto |
|---|---|---|---|
| R-01 | Módulo 7 sobre un loop de 64 MiB | `--getro=1`; una escritura `dd oflag=direct` falla; el SHA-256 del origen no cambia | APROBADO |
| R-02 | Imagen de un origen con una partición montada; respuesta N | "particiones MONTADAS (adquisición en VIVO)"; asiento "El operador NO continuo" | APROBADO tras corrección (1) |
| R-03 | Imagen con dd + relectura | SHA-256 de la imagen = SHA-256 independiente del origen; tamaño idéntico; "relectura… COINCIDE" | APROBADO |
| R-04 | Imagen sobre un destino de 16 MiB (disco lleno); respuesta S al aviso de espacio | Aviso y decisión en el diario; testigo `_PARCIAL_`; informe de hash "ADQUISICION PARCIAL" | APROBADO |
| R-05 | Copia lógica de una carpeta de Windows (`/mnt/c`) con un archivo bloqueado en exclusiva por un proceso de Windows | rsync código 23 → PARCIAL; se copia lo legible; el bloqueado consta en el log de errores; listado previo de metadatos. Con tar (antes de instalar rsync): código 2 → PARCIAL | APROBADO |
| R-06 | Desbloqueo (módulo 7) | `--getro=0` verificado | APROBADO |
| R-10/11/12 | dc3dd y dcfldd + relectura | Imagen = origen; el SHA-256 del origen que calcula la herramienta al leer coincide con la imagen; las dos relecturas coinciden | APROBADO |
| R-13 | ewfacquire (E01) | `ewfverify` correcto; contenido exportado con `ewfexport` = origen; caso/examinador en `ewfinfo` | APROBADO |
| R-15 | Cifrado con un contenedor LUKS2 de prueba abierto | "LUKS version 2"; el mapeo `amb_luks` aparece como volumen cifrado ABIERTO | APROBADO |
| R-16 | qcow2 → RAW (módulo 4.3) | RAW = origen; el hash del qcow2 no cambió antes y después | APROBADO |
| R-17 | AVML sobre la VM de WSL | 16 285 067 648 bytes; cabecera LiME; el hash de AMBARDFIR coincide con un SHA-256 independiente; metadatos `_sistema.txt` | APROBADO tras corrección (2) |
| R-18 | UAC, perfil `ir_triage` | Contenedor de 11 634 462 bytes con `live_response`; veredicto EXITO leído del log de UAC | APROBADO tras corrección (3) |
| R-19 | Sesiones completas | Código de salida 0; sellos verificados (10 y 11 sellos); inventario con AVML desde el medio del examinador | APROBADO |
| R-20 | Integridad del origen | El SHA-256 del loop de origen no cambió en ninguna tanda | APROBADO |
| R-21 | Tanda 1 en **Oracle Linux 7.9** (bash 4.2, util-linux 2.23 sin `setsid -w`, es decir, la vía de control de trabajos) | 11/15: pasan el bloqueo de escritura, imagen dd = origen con relectura, desbloqueo, sesión con código 0 y sellos. Los 4 restantes (origen montado y disco lleno) **no se pudieron montar**: la imagen de WSL no trae `mkfs.ext4`, así que el guion no creó los sistemas de archivos de prueba. Es un fallo del entorno de prueba, no de AMBARDFIR | PARCIAL (entorno) |

Fallos que salieron en estas pruebas y que ya están arreglados (cada vez que se arreglaba algo se repetían las tandas enteras):

1. El aviso de origen montado no se mostraba: `lsblk` recibía `loop0` en lugar de `/dev/loop0`. Además, el rechazo no quedaba en el diario.
2. AVML 0.21.0 exige el subcomando `acquire`. La primera ejecución terminó con código 2 y 0 bytes, y AMBARDFIR lo declaró ERROR sin dejar archivo. Ahora detecta qué interfaz usa la herramienta.
3. UAC 3.4.0 solo funciona ejecutado desde su carpeta ("Required files not found"). Sin contenedor de salida, AMBARDFIR lo declaró FALLIDO.

Después de los cambios del apartado 6.1 (comprobar las utilidades imprescindibles y la alternativa a `setsid -w`) se repitieron en Debian la tanda 1 (15/15, sin la carpeta del archivo bloqueado), las 32 funcionales y la compatibilidad de sellos (7/7). La tanda 2 no se repitió, porque en Debian esos cambios no tocan cómo se ejecuta la herramienta (`setsid -w` existe).

Una cosa rara: en una repetición, el archivo de la prueba R-05 dejó de estar bloqueado aunque el proceso que lo bloqueaba seguía vivo. No averigüé por qué. Repetí la prueba con un archivo bloqueado nuevo y pasó. Los resultados finales están en `Pruebas/resultados/RESULTADOS_linux_v31.txt`.

#### Tandas 3 y 4: el resto de módulos, CTRL+C y disco SCSI (Debian 13 en WSL)

Todo esto se creó solo para estas pruebas:
- **VM KVM:** `amb_vm`, 128 MiB, dos discos qcow2 de datos aleatorios, uno con espacios en la ruta.
- **libvirt y QEMU:** libvirt 11.3.0 y qemu 10.0.13, de los paquetes de Debian.
- **Contenedor:** `amb_ct`, alpine, en podman 5.4.2.
- **Android:** emulador 16970787 con la imagen AOSP ATD de Android 11 (x86_64-30_r02), descargados de dl.google.com y comprobados con el SHA-1 del índice oficial. No contiene datos personales.
- **Disco:** VHDX de prueba de 256 MiB (MBR, partición ext4 `AMB_PRUEBA`) montado con `wsl --mount --vhd --bare`; aparece como disco SCSI `/dev/sde`.
- **LiME:** rama master (`lime.tar.gz` SHA-256 `fea42a27…39ca`), compilado contra el código del kernel de Microsoft `linux-msft-wsl-6.18.58.1` con la configuración de `/proc/config.gz`.

| ID | Qué se probó | Resultado medido | Veredicto |
|---|---|---|---|
| I-01…I-04 | CTRL+C real desde un terminal (`test_interrupcion.sh`, pty de `script` o python3), modos `setsid -w` y `set -m` | N: la herramienta sigue y acaba con código 0. S: herramienta y nieto terminados, código 2, ABORTADO en el diario. **Control negativo:** con una copia sin aislamiento del grupo de procesos, la prueba falla 4/4 | APROBADO |
| R-22 | Copia verificada de una carpeta tipo VMware (`.vmx`, `.vmdk`, `.nvram`, `.vmem`) | 4/4 copias con SHA-256 = origen; diario "4 archivos, 0 con hash distinto" | APROBADO |
| R-23 | `virsh dump --live --memory-only` de la VM en ejecución | ELF de 134 480 867 bytes con segmentos LOAD (`readelf`); hash = SHA-256 independiente; `dominfo` guardado | APROBADO |
| R-24 | Discos de la VM en ejecución | Aviso confirmado y registrado; XML guardado; los dos discos (también el de la ruta con espacios) copiados = origen | APROBADO tras corrección (4) |
| R-25 | `.vmdk` → RAW | RAW = disco original; el `.vmdk` no cambió | APROBADO |
| R-26 | VM apagada | Se niega a volcar memoria. Discos copiados sin aviso y **sin sobrescribir** la adquisición anterior | APROBADO tras corrección (5) |
| R-27…R-31 | podman: metadatos, `export` con pausa, `cp -a`, ruta inexistente, `exec ls`, hash final | inspect/logs/diff/top/imagen guardados; el tar contiene los archivos; pausa y reanudación registradas; el contenedor sigue en ejecución; nombres con espacios; ERROR sin evidencia vacía | APROBADO tras corrección (6) |
| R-32…R-35 | adb contra el emulador | getprop/paquetes/batería/fecha/logcat; `pull -a` = original y nombres con espacios; `/data/system` (sin permiso) → AVISO "0 archivos copiados", sin carpeta vacía; bugreport zip válido | APROBADO tras correcciones (7) y (8) |
| R-36 | Sellos de todas las sesiones de la tanda 3 | Cadena verificada (15 sellos) | APROBADO |
| R-37 | LiME (módulo 1.2) | 17 138 577 504 bytes; cabecera EMiL; el primer rango coincide con la primera zona "System RAM" de `/proc/iomem`; hash = SHA-256 independiente; módulo descargado y registrado. El volcado se borró tras hashearlo | APROBADO (ver nota) |
| R-38 | Bloqueo de escritura sobre el disco SCSI `/dev/sde` | `--getro=1` en disco y partición; una escritura sobre la partición es rechazada; el SHA-256 del disco no cambia | APROBADO |
| R-39 | dc3dd del disco bloqueado | Imagen = disco; el hash de dc3dd al leer coincide | APROBADO |
| R-40 | Partición del disco montada; respuesta N | Detectado "particiones MONTADAS"; "El operador NO continuo" en el diario | APROBADO |
| R-41/R-42 | Desbloqueo y sellos | `--getro=0` verificado; cadena verificada | APROBADO |
| R-43a…R-43l | **Motor docker** (docker.io 26.1.5 de Debian, contenedor alpine de prueba), con podman también instalado | Pregunta el motor; con docker los comandos registrados son `/usr/bin/docker`: inspect/logs/diff/top/imagen, `export` con pausa y reanudación (el contenedor sigue en ejecución), tar con los archivos y hash = SHA-256 independiente, `cp -a` con espacios, ruta inexistente → ERROR, `exec ls` con aviso. Eligiendo podman en la misma instalación se usa `/usr/bin/podman`. Sellos verificados (6). 12/12 | APROBADO |

Fallos que salieron en estas pruebas y que ya están arreglados:

4. **La copia de discos de libvirt nunca funcionaba.** `virsh domblklist --details` sangra cada fila con un espacio y el `awk` no quitaba las tres primeras columnas, así que ningún disco se reconocía como archivo local.
5. **Una segunda adquisición del mismo objetivo sobrescribía evidencia ya sellada** (`definicion.xml`, `dominfo.txt`, `discos.txt`; también los metadatos de contenedores y de Android). La verificación de sellos lo detectó como "truncado". Ahora usan `nombre_unico` o el nuevo `prefijo_unico`.
6. **El módulo de contenedores nunca funcionaba.** En `docker_elegir`, una variable local `id` tapaba la del llamador y la sesión terminaba con "id: unbound variable".
7. **`adb shell` consumía la entrada del examinador.** El listado previo al `pull` se ejecutaba en primer plano y se tragaba las respuestas siguientes. Ahora recibe `</dev/null`. Además, `acquire` da `</dev/null` a toda herramienta, para que el modo `set -m` (util-linux antiguo) se comporte igual que `setsid -w`.
8. **Un `adb pull` sin permiso se declaraba EXITO.** Termina con código 0 y "0 files pulled", y AMBARDFIR lo registraba como adquirido con un hash de carpeta vacía.

Después de los arreglos se repitieron enteras las tandas 1 (19/19, con el archivo bloqueado), 2 (26/26) y 3 (32/32), las pruebas I-01…I-04 y la pasada por todas las distribuciones.

**LiME en WSL.** El kernel de WSL usa `CONFIG_MODVERSIONS` y no trae `Module.symvers`. Compilado con GCC 14 (Microsoft usó GCC 13.2.0), el kernel rechazó el módulo (`disagrees about version of symbol module_layout`) y AMBARDFIR lo apuntó como ERROR sin dejar archivo. Las CRC correctas se sacaron del kernel en marcha, de dos sitios:
- la tabla `__kcrctab`, leída por `/proc/kcore`;
- los módulos oficiales de `/lib/modules`.

Las 50 CRC que aparecen en las dos fuentes coinciden todas, `module_layout` y `_printk` incluidas. LiME compila con un aviso de tipos en `tcp.c` (el modo de red, que AMBARDFIR no usa), que se dejó como aviso con `KCFLAGS`. No se cambió nada del código de LiME. En un Linux con las cabeceras de su distribución esto no hace falta.

#### Tanda R2: relectura del origen, E01 en segmentos y copia verificada (20/12/2026)

Con el código del 20/12/2026, en Debian 13 de WSL y sobre cuatro dispositivos loop sintéticos
(uno de 1600 MiB aleatorios para forzar un E01 en dos segmentos y otro con un mapeo device-mapper
lineal que `lsblk` muestra como LVM). Detalle en
`Pruebas\resultados\RESULTADOS_linux_reales_20261220.txt`.

- **Aprobadas (14):**
  - dd en estático y en vivo;
  - relectura del origen con dc3dd y dcfldd (Sí por defecto) y omitida a propósito;
  - E01 en dos segmentos con `ewfverify` y sin él;
  - copia lógica con rsync y con tar, COMPLETA con los 7 archivos comparados;
  - destino en el disco de origen bloqueado;
  - `verificar_sellos.sh` con y sin `--esperado`;
  - los orígenes estáticos sin cambios.
- **Fallida (R2-11):** un destino en un LV sobre el disco de origen no se bloqueaba. Con el
  `lsblk` real, la fila sin padre de `lsblk -nrs` es el propio dispositivo consultado y no el disco;
  la prueba F-34 pasaba porque su `lsblk` simulado devolvía otro formato. Arreglado ese mismo día:
  se filtran las filas de tipo `disk` o `loop`, y F-34 imita ahora la salida real. Se repitió la
  misma estructura llamando a las funciones de `comun.sh`, no por el menú: el destino queda
  bloqueado y no se crea nada.
- **Sin ejecutar (R2-12):** lvm2 real o LUKS. lvm2 no estaba instalado y LUKS exige cargar el módulo
  `dm_crypt`.

#### Tanda R3: repetición con la v3.1.2 (26/12/2026)

En WSL 2, con dispositivos loop, contenedores alpine, una VM KVM de prueba y el emulador de Android.

| ID | Qué se probó | Resultado medido | Veredicto |
|---|---|---|---|
| R3-01 | Imagen de disco, bloqueo, destino dentro del origen y copia lógica en las cinco distribuciones, con las herramientas que trae cada una (dd en todas; dc3dd, dcfldd y ewfacquire donde están) | Comprobaciones: Debian 13/13, Ubuntu 10/10, Arch 10/10, Fedora 8/8, Oracle Linux 7.9 8/8. Las imágenes tienen el SHA-256 del origen y el origen no cambia | APROBADO |
| R3-02 | Docker y Podman: exportar con pausa, copiar `/datos`, ruta que no existe y listado | El tar y la copia son iguales al contenedor, con espacios y ñ; la ruta que no existe da ERROR; el contenedor sigue en marcha | APROBADO |
| R3-03 | KVM: memoria de la VM en marcha y sus dos discos | ELF de 134 480 867 bytes con su hash; los dos discos copiados | APROBADO |
| R3-04 | Convertir un qcow2 a RAW y copiar la carpeta de una VM | RAW idéntico al de referencia; carpeta idéntica, subcarpeta incluida | APROBADO |
| R3-05 | Detección de cifrado sobre un LUKS de prueba | Lo detecta y no lo modifica | APROBADO |
| R3-06 | ADB: `/sdcard/amb27` y `/data/system` | Los 3 archivos coinciden con los del emulador; la segunda ruta queda en AVISO con 0 archivos | APROBADO |
| R3-07 | Sellos de todas las sesiones | CORRECTO | APROBADO |

Sin repetir: AVML, LiME y UAC. Un destino dentro de un LUKS abierto sigue sin probarse.

### 6.4 Lo que no se probó en Linux

- **VBoxManage:** VirtualBox no funciona dentro de WSL.
- **Un teléfono Android físico o con root:** se usó el emulador.
- **Linux sobre hardware físico y discos físicos:** el disco probado es un VHDX montado en la VM de WSL (ver [LINUX.md](LINUX.md#5-limitaciones)).
