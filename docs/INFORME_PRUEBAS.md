# Informe de pruebas — AMBARDFIR v3.1

Fecha: 15/11/2026; cuarto lote, 23/11/2026. Entorno: Windows 11 Pro build 26300, PowerShell 5.1, **sin elevación**, sin
VMware/VirtualBox/Hyper-V/Docker/adb instalados. Las pruebas de las secciones 1 a 4 no ejecutan
ninguna herramienta de adquisición, no piden elevación ni tocan un disco: todo ocurre en una carpeta
temporal aislada. Las adquisiciones **reales** (RAM, USB, discos virtuales), ejecutadas con
elevación y autorización del autor, están en la sección 5.

Reproducir:
```
powershell -NoProfile -ExecutionPolicy Bypass -File Pruebas\Test-Estatico.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File Pruebas\Test-Funcional.ps1 [-OutDir <carpeta>]
powershell -NoProfile -ExecutionPolicy Bypass -File Pruebas\Verificar-Herramientas.ps1
```
Las salidas reales de la última ejecución están en `Pruebas\resultados\`.

## 1. Pruebas automatizadas (ejecutadas)

Columna "Original": la misma prueba ejecutada contra el código v3.0 (línea base) para demostrar que
la prueba detecta el defecto. "—" = la funcionalidad no existía en v3.0.

| ID | Objetivo | Preparación / procedimiento | Resultado esperado | v3.1 | Original |
|---|---|---|---|---|---|
| P-01 | Sintaxis de todos los .ps1/.psm1 propios | Parser de PowerShell 5.1 | 0 errores | APROBADO (7 scripts) | APROBADO |
| P-02 | Integridad del flujo Batch | Cruce de destinos `goto/call` con etiquetas definidas | 0 inexistentes, 0 duplicadas | APROBADO (585 etiquetas) | APROBADO |
| P-03 | Finales de línea coherentes | Búsqueda de LF sin CR | 0 | APROBADO | — |
| P-04 | Sin variables sin escapar en literales `'…'` de PowerShell | Barrido genérico con lista blanca de valores validados | 0 | APROBADO | FALLIDO (S-01/S-02) |
| P-05 | Scripts declarados para PowerShell 2.0 sin construcciones de PS 3.0+ (análisis estático; PS 2.0 no se puede instalar en Windows 11) | Sellado, wrapper y lanzador: `-Raw`, CIM, `[pscustomobject]`, `-in`, JSON, `Get-FileHash`, `::new`, `var` de C#… | 0 | APROBADO | FALLIDO (4 `var` de C#, W-17) |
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
| F-29 | Sello con 120 diarios, 26 760 caracteres de rutas (R3-03) | Lista en archivo | 121 archivos sellados (120 + la lista) | APROBADO | — |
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
| F-17 | Las pruebas no modifican el proyecto | Hash del .bat al inicio y al final | Iguales | APROBADO | APROBADO |
| H-01 | Manifiesto de herramientas | `Verificar-Herramientas.ps1` | 2 584 coinciden, 0 incidencias | APROBADO | — |

Resultado final v3.1: **5/5 estáticas y 39/39 funcionales aprobadas** (29/11/2026, tras la fusión con el repositorio del autor; antes, 28/11/2026, tras el lote de
correcciones de las pruebas reales, RR-05…RR-08 incluidos). P-02 cuenta 585 etiquetas: la fusión añade `SANITIZE_NAME_IN` y `VBOX_PARSE_VM_LINE_IN` y retira `TIH_HMF`, `TIH_PS` y `TIH_CHECK` (el inventario ya no tiene respaldo con PowerShell).

## 2. Pruebas de los especialistas (primera auditoría, código v3.0)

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

## 3. Verificaciones de la segunda auditoría (código v3.1)

Con arneses propios: `docker.exe` y `adb.exe` simulados (verificación de argv de S-20/S-21),
`robocopy` real con un archivo bloqueado (`/R:1 /W:1`: 1 s, ERROR 32, código 9), ACL de denegación
sobre `Logs` (W-07), `UTCNOW` con base de un día antes (W-10), 8 escenarios de ataque al sellado.
Detectaron la regresión R-01 y los defectos R-02…R-09, R-F01…R-F04, corregidos y cubiertos por
F-18…F-20.

## 3b. Tercera revisión independiente (lote de correcciones de adquisición)

Un tercer revisor examinó el lote posterior a tu autorización (S-05, S-06, F-10, W-16, F-16, R-F10, R-03, R-10, R-13, R-14, R-16, W-19) sin darlo por bueno. No halló errores de sintaxis; halló 15 defectos (R3-01…R3-15). Se corrigieron R3-01…R3-04, R3-06, R3-08…R3-12 y R3-14, y parte de R3-13 (pruebas F-29 y F-30); R3-05, R3-07, R3-15 y el resto de R3-13 quedan documentados en LIMITACIONES.md. Informe: `anexos/A6_revision3_lote_adquisicion.md`.

## 4. No probado (declarado)

- VMs (VMware, VirtualBox, Hyper-V, QEMU), Docker y ADB: aplazado por decisión del autor / sin
  software ni dispositivo.
- PowerShell 2.0 / Windows 7 (no instalable en Windows 11; solo el análisis estático P-05).
- Interrupción por cierre de ventana a mitad de una adquisición real (ver §5 para lo que se hizo
  sobre discos virtuales).

## 5. Pruebas reales en el equipo del autor (25–28/11/2026)

Entorno: Windows 11 Pro build 26300, PowerShell 5.1, **consola elevada** (el autor aprobó cada
UAC), 32 GB de RAM, USB Kingston DataTraveler 3.0 de 61 991 813 120 bytes (sin datos del autor
relevantes; el autor autorizó crear y borrar un archivo de prueba). Copia de trabajo en
`C:\Pruebas_AMBARDFIR_Reales\AMBARDFIR`; las evidencias generadas **no** forman parte de la
entrega. Las respuestas a los menús las envió un controlador que espera cada pregunta en pantalla
(`expect.ps1`); cada sesión tiene transcripción completa. Cada resultado se contrastó con una
medida **independiente** de la herramienta (lectura cruda .NET del disco, `Get-FileHash`,
`ewfinfo`), no solo con lo que AMBARDFIR dice de sí mismo.

| ID | Qué se probó | Resultado medido | Veredicto |
|---|---|---|---|
| L-01 | Volcado de RAM (DumpIt) | 35 420 372 992 bytes; SHA-256 de AMBARDFIR = `Get-FileHash` = tercera herramienta | APROBADO |
| L-02 | No sobrescribir un volcado previo | Rechazado; nombre único propuesto | APROBADO |
| L-07 | Aviso de destino en el mismo volumen | Aparece y la respuesta queda en el diario | APROBADO |
| WB-1 | Bloqueo de escritura (menú 7) | Escritura permitida antes; rechazada después ("protegido contra escritura"); el atributo **sobrevivió a un reinicio** | APROBADO (ver LIMITACIONES 13) |
| L-03 | Imagen dc3dd del USB | SHA-256 de la imagen = lectura cruda independiente `65629636…43B6`; repetida 4 días después, igual | APROBADO |
| L-04 | Imagen E01 + ewfverify | ewfverify OK; SHA-256 recalculado = el del origen | APROBADO; halló **RR-04** |
| R-F05 | Destino dentro del origen (copia lógica) | Bloqueado | APROBADO |
| L-09 | Evaluación de cifrado | Informe correcto; declara lo no evaluable | APROBADO; halló un informe de hash sobrescrito (corregido) |
| L-12 | Menús 8, 5 y 6 | Funcionan sin errores | APROBADO |
| SE-1 | Sellado de registros reales | 18+ sellos verificados; 1 byte cambiado y 1 sello borrado → rc=1 (sobre una **copia**) | APROBADO |
| RR-03 | Examinador en la cabecera del diario | Visible en los diarios reales | APROBADO tras corregir RR-03 |
| L-13 | Triaje KAPE (KapeTriage, zip) | KAPE 1.3.0.2 copió **0 de 1 319** archivos ("Solicitud no compatible", RawDiskLib) y salió 0; AMBARDFIR decía "completada exitosamente" | **FALLIDO → corregido (RR-05)** |

Hallazgos que solo aparecieron con hardware real (todos corregidos con autorización, CHANGELOG
"lote de las pruebas reales"): **RR-01** espacio libre = 0 sin wmic; **RR-02** falso "TRUNCADA" por
el redondeo CHS de `Win32_DiskDrive.Size` (61 985 710 080 frente a 61 991 813 120 bytes);
**RR-03** examinador ausente de la cabecera; **RR-04** textos que prometían un SHA-256 dentro del
E01; **RR-05** falso éxito de KAPE y comparación manual del SHA-256 de los logs EWF; **RR-06**
protección contra sobrescritura omitida con un destino en la raíz de una unidad; **RR-07** disco
lleno informado como "no comprobable"; **RR-08** imagen truncada sin marcar.

### 5.1 Repeticiones y pruebas sobre discos virtuales (28/11/2026)

Para no repetir lecturas de 62 GB a ~25 MB/s y poder llenar un disco sin riesgo, se crearon dos
discos virtuales VHDX en el SSD del autor (origen de 2 GiB con 22 archivos conocidos y 400 MB
pseudoaleatorios; destino de 300 MB). Ningún disco real se escribió.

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

No probado en real: interrupción de una imagen cerrando la ventana o con CTRL+C (la entrada
redirigida del controlador no puede enviar CTRL+C). La ruta de error de la herramienta sí se
ejercitó con el disco lleno (V-03/V-05).

### 5.2 Tras la fusión con el repositorio del autor (29/11/2026)

Código fusionado (ver CHANGELOG, "fusión con el repositorio del autor"), con elevación. El destino
de KAPE fue un disco virtual nuevo de 200 MB (`destino_kape_200MB.vhdx`, letra K:); ningún disco
real se escribió.

| ID | Qué se probó | Resultado medido | Veredicto |
|---|---|---|---|
| FU-01 | KAPE con origen `C:` y destino `C:\Pruebas_AMBARDFIR_Reales\Evidencias\KAPE_fusion` | "El destino está en el MISMO disco que el origen. No se permite."; asiento "BLOQUEADO" en el diario; vuelve a pedir el destino; KAPE no se ejecuta | APROBADO |
| FU-02 | KAPE con destino `K:\` (raíz con barra final), a través del wrapper con `-Lang` y `cmd /d` | `--tdest K:\KAPE\<equipo>_…` sin doble barra; KAPE copió 0 de 1 178 ("Solicitud no compatible", como en L-13); su ConsoleLog quedó **junto a la evidencia** en K: y ninguno en la carpeta de KAPE; veredicto "Triaje KAPE FALLIDO: copiados 0 de 1178"; contenedor hasheado (SHA-256 `faa19a33…7bbf`) | APROBADO |
| FU-03 | Inventario de herramientas tras retirar el respaldo con PowerShell | "motor de hash: HashMyFiles SHA256" en el diario | APROBADO |
| FU-04 | Volcado de RAM con destino en `C:` (unidad del sistema), respuesta N | **Un único** aviso ("mismo volumen"); el de `:RAM_DEST_SYSDRIVE` no se incorporó y no aparece; asiento "El operador NO lo acepto"; vuelve a pedir el destino; no se crea ninguna carpeta ni volcado | APROBADO |
