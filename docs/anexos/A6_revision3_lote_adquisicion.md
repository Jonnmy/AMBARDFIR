> **Qué es esto:** el informe de la tercera revisión, sobre el lote de arreglos de adquisición de la v3.1.
>
> **Quién lo escribió:** Claude, de Anthropic, el 17/11/2026, con Claude Code y dentro del propio proyecto. No es una auditoría independiente, aunque el texto diga «independiente».
>
> **Términos del texto:** «scratchpad» es la carpeta temporal de la revisión.
>
> Se conserva como se escribió, porque es el registro original de la revisión y los códigos de hallazgo del repositorio remiten a él. Los números de línea son los del código de aquel momento, así que no coinciden con la versión actual. Las rutas, el nombre del equipo y los usuarios están anonimizados. Lo que se arregló de aquí está resumido en [INFORME_AUDITORIA.md](../INFORME_AUDITORIA.md).

# Informe de revisión independiente rev3 - AMBARDFIR v3.1 (lote 3)

Revisor: independiente. Solo lectura sobre el proyecto; arneses en `...\scratchpad\rev3\`.
Archivo revisado: `...\ProyectoFinal\Windows\AMBARDFIR.bat` (SHA-256 prefijo 367AD441664884CE, 17 088 líneas). Los números de línea son de esa versión.

## 0. Pruebas ejecutadas

| Prueba | Resultado |
|---|---|
| Test-Estatico.ps1 (dos pasadas) | P-01..P-04 APROBADAS (566 etiquetas, 0 duplicadas, 0 destinos inexistentes, 0 LF sueltos) |
| Test-Funcional.ps1, 2.ª pasada (archivo estable) | 28/28 APROBADAS (F-01..F-28) |
| Test-Funcional.ps1, 1.ª pasada | 26/27 APROBADAS; F-17 FALLIDA (hash inicial 479C... distinto del final 367A...) |
| Arnés propio Test-Rev3.ps1 / Test-Rev3b.ps1 | Salidas en `rev3_out.txt` y `rev3b_out.txt`. Ver hallazgos |

**Nota sobre F-17 (no es un defecto del código):** el `.bat`, `Test-Funcional.ps1` y los dos `.ps1` de Utilidades se modificaron en el árbol de trabajo mientras yo revisaba (mtime 21:04:14-21:04:26, F-28 apareció entre la 1.ª y la 2.ª pasada). F-17 falló porque el archivo cambió durante la ejecución, no porque la prueba lo tocara; en la 2.ª pasada pasó. Recomiendo congelar el árbol antes de entregar y dejar constancia del hash revisado (arriba).

**Limitación de esta revisión:** este equipo no tiene el motor PowerShell 2.0 (`powershell -Version 2` cae a 5.1), así que W-19 se revisó solo estáticamente. No se ejecutó ewfverify real, ni VMware/VirtualBox, ni Docker/ADB. Las pruebas con qemu-img usan discos sintéticos creados en el scratchpad (`create`/`info`, sin `convert`).

## 1. Estado por cambio

| Cambio | Estado | Evidencia resumida |
|---|---|---|
| S-05 :MARK_PARTIAL (4635) y uso en QEMU_CONVERT/VMWARE_HOT | VERIFICADO con defectos menores | F-26 pasa; colisión con `_PARCIAL` previo genera sufijo UTC y no pisa (T7). Falla silenciosa si el rename no puede hacerse (R3-04); log de stderr no acompaña el renombrado (R3-05) |
| S-06 :CHECK_RAW_SPACE (4695) | VERIFICADO en lógica; INCOMPLETO en ubicación | `qc_fmt` se pasa correctamente (`!qc_fmt!`, línea 15299; `vmdk` en caliente). Probado con vmdk monolítico, twoGbMaxExtentSparse, monolithicFlat, vhdx, vdi y vpc: toma siempre el virtual-size correcto (96 MiB; vpc 100 687 872 por geometría) aunque el JSON trae capas de 512/65 536 bytes. Rutas con `&`, `( )` y espacios OK. SHORT+N cancela (`_CRS_OK=0`), SHORT+S continúa, UNC y formato erróneo caen en UNKNOWN y continúan con aviso. Ver R3-01 y R3-02 |
| F-10 :EWF_VERIFY (2569) | VERIFICADO | Etiqueta de menú ahora coincide con `-c none` (línea 2257, no cambió). Línea generada: `ewfverify.exe -q -d sha256 -l "<DEST>\<IMG>_ewfverify.log" "<primer segmento>"`; con ruta con `&`, `( )`, espacios funciona. Ramas 0/1/2 correctas (T6). `_cac_img` se reinicia en 2448. Observaciones en R3-10 |
| W-16 :ASS_STATIC / _CONTRA (4409/4431) | VERIFICADO funcionalmente; INCOMPLETO en diseño | Lógica con letra sin PS -> VIVO; disco físico con letras -> VIVO; sin letras (offline) -> ESTÁTICO; `_ass_mounted` no se hereda entre adquisiciones (T5e). Los mensajes finales (`VD_MATCH_LIVE`, `VERIFICACION.txt`, diario 2414) dependen de `ADQ_SRC_LIVE=1` y son coherentes. Ver R3-06 |
| F-16 :VOLATILITY_NOTE (4617) | VERIFICADO | Llamado en KAPE (5163) y copia lógica (1511); `%~1` fuera de bloque; no bloquea |
| R-F10 :SANITIZE_FILENAME (4823) | VERIFICADO con defectos | Se aplica a MEM_NAME/IMG_NAME/LOG_NAME antes de comprobar existencia y de usar el nombre; el original sí se registra. Defectos en R3-07 |
| R-10 UTCNOW_CRUDO COMPACT | VERIFICADO | Salida `lun16-11-2026_21-10-34-34_HORALOCAL_SIN_ZONA`; válida con formatos DATE `Mon 11/16/2026`, `lun 16/11/2026`, ISO y hora con hueco |
| R-13 ACQ_JOURNAL con TIMEDIFF ISO (16559) | VERIFICADO con ISO; REGRESIÓN en modo crudo | ISO: 00:01:20, 25:00:00 y cruce de año correctos. Con marcas `_HORALOCAL_SIN_ZONA` da duración errónea (R3-08) |
| R-14 :LOG_WRITE_TEST en Logs del caso (16318, llamado en CASE_REPO) | VERIFICADO | `if exist ... del ... & exit /b` es de una línea y correcto; aviso una vez por carpeta |
| R-03 acumulador `_JS_ACC` (16362) | INCOMPLETO | Congela en silencio al pasar de 8191 (R3-03); nunca se reinicia entre casos (R3-09) |
| R-16 limpieza AMB_P / AMB_NAV_PATH | INCOMPLETO (menor) | AMB_NAV_PATH limpio en Docker y ADB; AMB_P no se limpia en la rama "es carpeta" (14232-14236) (R3-11) |
| W-19 PS 2.0 en los dos .ps1 | INCOMPLETO | Siguen construcciones de PS 3/5 (R3-12) |
| R-F05 :DEST_INSIDE_SRC | VERIFICADO | F-21 |
| R-F06/R-F07 copia parcial tras abortar | VERIFICADO con defectos cosméticos | Aborto y error llegan a ADQ_LOG_PARTIAL; testigo escrito. Ver R3-13 |
| R-F08 RAM con error | VERIFICADO | F-24 |
| R-F09 :UNIQUE_DIR, sin "Sobrescribir" | INCOMPLETO | UNIQUE_DIR correcto (F-22) pero ver R3-14 y R3-15 |
| W-18 conteo en HE_HMF_DECLARE..HE_COUNT_DONE (3337) | VERIFICADO | F-23. Los informes de hash de las llamadas existentes quedan fuera del objetivo, por lo que el recuento no se contamina con el propio informe. Solo cosmético: tras el aviso rojo "INCOMPLETO" se imprime igualmente "[+] Hash ... generado" |

Sin hallazgos en: sintaxis (paréntesis/`!` en echo dentro de bloques, `&` en `if` de una línea, `%~1` dentro de bloques, `goto` dentro de `setlocal`). Los bloques nuevos son planos o con eco escapado (`^(`), y P-01/P-04 y los arneses los ejecutan sin errores. Errorlevel pisado: `_dk_te` captura correctamente; `_vha_el`/`_qc_el` se leen justo tras `:ACQUIRE`. Variables heredadas: `_ass_mounted`, `_MP_NEW`, `_CRS_OK`, `_DIS_IN` se inicializan al entrar; `_crs_v/_crs_f` no se limpian pero solo se imprimen tras una asignación en la misma llamada.

## 2. Hallazgos nuevos

### R3-01 (Media) El chequeo de espacio de la adquisición en caliente VMware llega DESPUÉS de tomar el snapshot
`AMBARDFIR.bat:9733` (`call :VMWARE_HOT_SNAPSHOT`) se ejecuta antes que `:9760` (`call :CHECK_RAW_SPACE`). Si el operador responde N a "espacio insuficiente", la rutina sale con `exit /b 1` y la VM ya quedó mutada con un snapshot nuevo, sin imagen. El comentario de 9759 ("ANTES de abrir la ventana") es cierto solo para la ventana de lectura, no para el snapshot.
Recomendación: mover el bloque `:VHA_NAME_OK` + `CHECK_RAW_SPACE` (9747-9761) antes de la línea 9733, o como mínimo registrar en el diario que el snapshot `!VMW_HOT_SNAPSHOT...!` permanece en la VM tras cancelar.

### R3-02 (Baja) En :QEMU_CONVERT el chequeo de espacio va tras el SHA-256 del origen
`:15299` va después de `HASH_SHA256` (15268) que puede tardar minutos u horas; el operador descubre al final que no cabe. Mover antes del "Paso 1" (junto a la elección de formato/nombre, 15219-15231).

### R3-03 (Media) `_JS_ACC` se congela en silencio al superar 8191 caracteres
`:16362-16363`. Arnés T4 con rutas de 91 caracteres: `AMB_SEAL_FILES` crece 91 por entrada hasta 8168 y se queda fijo desde la entrada ~89; `_JS_ACC` se queda en 8099. Cuando la línea expandida supera 8191, `set` no se ejecuta (no hay error ni aviso), así que a partir de ahí los diarios de evidencia/informes de hash nuevos dejan de sellarse y el sello sigue anunciándose como emitido. Con rutas largas de caso (150-200 caracteres) el límite llega en ~35-50 archivos, y `_js_extra` no se deduplica en el .bat (se añade en cada LOG_CMD con hash), de modo que una sesión larga lo alcanza.
Recomendación: no acumular en una variable de línea. Guardar la lista en un archivo (p. ej. `Logs\Forensic_Seal_Files.lst`, una ruta por línea, con comprobación de duplicado con `findstr /x /c:`) y que journal_seal.ps1 lo lea (la variable de entorno solo admite 32 767 en total, pero la línea de cmd no pasa de 8191). Como mínimo, comprobar la longitud antes de añadir y registrar con LOG_EVENT "acumulador lleno".

### R3-04 (Media) :MARK_PARTIAL declara un renombrado que no ocurrió
`:4635-4641`. Si `move` falla (archivo aún bloqueado tras el aborto, antivirus, permisos), `_MP_NEW` queda igual a `_mp_f`, pero se imprime "Salida parcial conservada como: <mismo nombre>" y se registra "renombrada ... a.raw -> a.raw". Arnés T7 con archivo bloqueado: confirmado (`b.raw -> b.raw`). Es justo el caso que S-05 quería evitar (una imagen parcial con nombre de completa) y queda sin aviso de fallo.
Recomendación: si `!_MP_NEW!`==`!_mp_f!` tras el `move`, emitir `[-] NO se pudo renombrar` y un LOG_EVENT de error explícito ("la salida sigue con nombre de imagen completa y está incompleta"); reintentar una vez tras 2 s.

### R3-05 (Baja) El log de stderr y los T_inicio/T_fin no siguen al renombrado
`:9865`: `VMW_HOT_ERR=<img>.raw_qemu-img_stderr.log` y los `*_fuente_T_*.txt` conservan el nombre de la imagen completa mientras la imagen pasa a `_caliente_PARCIAL.raw`. El diario enlaza ambos nombres, así que es trazable, pero a quien reciba la carpeta le quedan archivos "huérfanos". Renombrar también el stderr (o anotarlo en el mismo evento).

### R3-06 (Media) Con bloqueador de escritura por hardware no hay forma de que el origen cuente como estático
`:4417-4423`. Una partición lógica siempre tiene letra (`_ass_mnt=1`) y `IsReadOnly` solo es True si el bloqueo es por software (menu 7/atributo). Un bloqueador hardware (práctica estándar ISO/IEC 27037) presenta el disco en línea y con `IsReadOnly=False`, así que cualquier declaración "ESTÁTICA" se reclasifica como VIVA sin opción de contrastarla. T5d (C: con PS) y T5b (disco 0) confirman el tratamiento. Además, la rama CONTRA no pasa por el guardián de volatilidad de ASS_LIVE (4390), por lo que un origen tratado como vivo se imagina sin avisar de la RAM.
Recomendación: en ASS_STATIC_CONTRA ofrecer tercera opción "bloqueo por hardware confirmado (modelo/serie)" que se registre y que permita ESTÁTICO; y encadenar el aviso de volatilidad (RAM_DUMP_DONE) también ahí.

### R3-07 (Baja) :SANITIZE_FILENAME: altera `^ % !` y recorta la extensión
Arnés T8/T8b con entrada real por stdin:
- `a^b.raw` -> `a^^b.raw` (el `call` duplica el signo); `x%y.raw` -> `xy.raw`; `x!y!z.raw` -> `xz.raw`. Causa: `call :SANITIZE_NAME "!_sf_orig!"` hace que `%~1` se expanda otra vez (4785, 4744). El nombre final es válido, pero el "original" registrado ya está dañado (en el log sale `'a^^b.raw' -> 'a^^^^b.raw'`).
- Cualquier nombre de más de 64 caracteres se corta, también la extensión: `B*62 + ".raw"` -> `...B.r`. Afecta a MEM_NAME (que lleva extensión).
Recomendación: leer el nombre directamente (`set "_sn_in=!%~1!"` dentro de SANITIZE_NAME o pasar la variable) en vez de `%~1`; en SANITIZE_FILENAME separar `%%~nF`/`%%~xF`, sanear la base (límite 64) y volver a añadir la extensión.

### R3-08 (Baja) R-13: duración errónea con marcas crudas (sin PowerShell ni WMIC)
`:16559` llama a TIMEDIFF con `lun16/11/2026_21:07:50,45_HORALOCAL_SIN_ZONA`; TIMEDIFF toma `~11,8` y calcula basura sin devolver N/D, por lo que nunca cae al respaldo ACQ_DUR. T3b: 21:07:50->21:09:10 da 00:02:00 (real 00:01:20); 21:59->22:01 da 23:02:00 (real 00:02:00). Antes del lote la duración salía bien en este modo.
Recomendación: solo llamar a TIMEDIFF cuando ambas marcas cumplan `!_ACQ_TS_START:~10,1!`=="T"` (ISO); si no, usar ACQ_DUR.

### R3-09 (Baja) `_JS_ACC` arrastra archivos de otros casos
`_JS_ACC`/`_JS_LAST_DEST` no se reinician en CASE_REPO (solo aparecen en JOURNAL_SEAL). Los sellos del caso B listan rutas y hashes de diarios del caso A. Es una fuga de metadatos entre casos y contradice el aislamiento por carpeta de caso. Reiniciar ambas variables cuando cambie `FORENSIC_CASE`/`LOG_DIR`.

### R3-10 (Baja) EWF_VERIFY: observaciones
(a) El log `<IMG>_ewfverify.log` se crea después del hash de `<IMG>.*` y no entra en ningún sello (JOURNAL_SEAL solo cubre diarios y hashes); añadirlo como `_js_extra` o referenciar su SHA-256 en el diario. (b) El aborto (código 2) solo se anota en el diario, sin mensaje en pantalla. (c) Con `-q` no hay progreso en discos grandes; considerar quitarlo.

### R3-11 (Baja) AMB_P queda definido en la rama "es carpeta"
`:14232-14236`: tras `test -d` correcto se hace `goto DK_NAV_BROWSE` sin `set "AMB_P="`; la variable persiste y se hereda en los procesos hijos posteriores. Limpiar antes del `goto`.

### R3-12 (Media) W-19 no deja los scripts compatibles con PowerShell 2.0 (ni 3/4)
No pude ejecutar PS 2.0; lo que sigue es por inspección. Siguen sin ser compatibles:
- `[pscustomobject]@{...}` (acelerador de PS 3.0): PreAdquisicion-Cifrado.ps1 líneas 116, 129, 148, 327, 961, 979; Listar-DiscosVM.ps1 líneas 200, 209, 231, 247, 275, 329, 538.
- `Get-ChildItem -File` (PS 3.0) y `-Depth` (PS 5.0): Listar-DiscosVM.ps1 líneas 106, 564, 726 (`-File` también en 803). Con `$ErrorActionPreference='SilentlyContinue'` (línea 83) el error de parámetro no se ve y el barrido de discos devuelve vacío, es decir, un falso negativo silencioso (no se listan las VM).
Los cambios del lote (Get-CimInstance/Get-WmiObject, `-Raw`, `Invoke-CimMethod`) sí son correctos, pero la afirmación de compatibilidad con PS 2.0 es falsa mientras queden estas construcciones.
Recomendación: sustituir por `New-Object PSObject -Property @{...}`, `Get-ChildItem | Where-Object { -not $_.PSIsContainer }` y un recorrido recursivo propio con tope de profundidad; o declarar el mínimo real (PS 5.0) en LIMITACIONES.md y hacer que el .bat avise si `PS_VER` < 5.

### R3-13 (Baja) Copia lógica parcial: banner y caracteres
(a) `:1649` llama a HASH_EVIDENCE sin el 6.º argumento `PARCIAL`, así que tras una copia parcial o abortada la pantalla de hash dice "La adquisición ha finalizado correctamente" (3135-3136), justo lo que el parámetro PARCIAL evita (cf. 12073 y 13582 que sí lo pasan). (b) `:1637`: `set "_rbc_causa=... ^(codigo 8 ...^)"` entre comillas guarda los acentos circunflejos literalmente; el testigo `_COPIA_PARCIAL.txt` dice `^(codigo 8 o superior ...^)` (comprobado en `h\caret_out.txt`). Quitar los `^` dentro de las comillas.

### R3-14 (Media) R-F09 en QEMU_CONVERT conserva la imagen anterior pero sobrescribe sus informes
Ahora una segunda conversión al mismo directorio ya no pregunta "Sobrescribir" y usa sufijo UTC, pero `qc_report=...\conversion_report.txt` (15380, escrito con `>`) y `qc_dst_hashes=...\destino_hashes.txt` (15376, `/stext` sobrescribe) tienen nombre FIJO por carpeta. El informe y el hash de la primera conversión se pierden mientras su imagen se conserva. (En la vía caliente de VMware sí se usan nombres con el prefijo del disco.)
Recomendación: derivar ambos de `!qc_name!` (`!qc_name!_conversion_report.txt`, `!qc_name!_destino_hashes.txt`); además `:6823` pasa `!VB_SEL_NAME!_forense` sin sanear y ahora forma parte de `!qc_name!_qemu-img_stderr.log` (usar `:SANITIZE_NAME`).

### R3-15 (Baja) :UNIQUE_DIR: esqueleto vacío y asiento en el diario equivocado
(a) Una carpeta que solo contiene subcarpetas vacías (p. ej. `Disks\` creada por un intento cancelado, 6522/7845) cuenta como "ocupada" (`dir /b /a` lista `Disks`), y el siguiente intento recibe `_<UTC>` aunque no hubiese evidencia. Probado (T9). Criterio mejor: ocupada si contiene algún archivo (`dir /s /b /a-d`). (b) El LOG_EVENT de UNIQUE_DIR (4606) se escribe con `DEST` aún apuntando a la adquisición anterior (T9: `DEST=[C:\EVIDENCIA_ANTERIOR]`), porque `DEST` se asigna después (6521, 7844): el asiento "la nueva se guarda en X" acaba en el diario de otra evidencia, o en la misma carpeta anterior. Mover el LOG_EVENT a después de `set "DEST=..."` o registrarlo en el primer asiento de la nueva evidencia.

## 3. Respuestas a las preguntas específicas
- ¿:UNIQUE_DIR cambia la carpeta después de que algo escribiera en la antigua? No hay escrituras previas de evidencia; solo el asiento del propio UNIQUE_DIR cae en el diario antiguo (R3-15b). Los derivados (`vb_dest`, `VB_EVIDENCE\Disks\...`) se calculan después.
- ¿:CHECK_RAW_SPACE recibe el formato correcto y qué pasa con vdi/vhdx/vmdk con extents? Sí (`!qc_fmt!`, `vmdk`). Probados todos; el MAYOR virtual-size es el del disco (T1). Debilidad residual conocida: un destino en punto de montaje (carpeta montada de otro volumen) mide el volumen padre.
- ¿:MARK_PARTIAL deja huérfanos? Sí, el stderr y los T_inicio/T_fin (R3-05) y, si el rename falla, el propio archivo (R3-04).
- ¿:SANITIZE_FILENAME cambia el nombre después de mostrar/registrar el original? No: se aplica al leer el nombre, antes de comprobar existencia, y registra original y resultado; pero con `^ % !` el original registrado ya viene dañado (R3-07).
- ¿ASS_STATIC_CONTRA rompe los mensajes finales? No; `ADQ_SRC_LIVE=1` activa la rama de "transferencia íntegra" y los textos son coherentes (2679-2735). El problema es de diseño (R3-06).
- ¿_JS_ACC supera 8191? Sí, y falla en silencio (R3-03).

## 4. Recomendación de prioridad
1. R3-03, R3-14, R3-12 (afectan a la integridad del expediente o a afirmaciones del lote que no se cumplen).
2. R3-01, R3-04, R3-06.
3. El resto (Baja) en la siguiente iteración.

## 5. Arneses entregados
`rev3\Test-Rev3.ps1` y `rev3\Test-Rev3b.ps1` extraen las rutinas literales del .bat con `Get-Routine` y cubren: T1 (CHECK_RAW_SPACE por formato, SHORT/UNKNOWN/UNC), T2 (UTCNOW_CRUDO COMPACT), T3/T3b (TIMEDIFF ISO y crudo), T4 (_JS_ACC frente a 8191), T5 (ASS_STATIC con y sin sonda), T6 (EWF_VERIFY ramas 0/1/2), T7 (MARK_PARTIAL colisión y bloqueo), T8/T8b (SANITIZE_FILENAME), T9 (UNIQUE_DIR). Se sugiere incorporar T1, T3b, T4, T7 y T8b a `Test-Funcional.ps1` como F-29..F-33 (hoy F-26/F-27 solo cubren el caso feliz).
