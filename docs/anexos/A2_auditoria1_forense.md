> **Qué es esto:** el informe de la revisión forense de la primera auditoría (adquisición, RAM, triaje, bloqueo de escritura, ADB/Docker y custodia), hecha sobre la v3.0.
>
> **Quién lo escribió:** Claude, de Anthropic, el 15/11/2026, con Claude Code y dentro del propio proyecto. No es una auditoría independiente.
>
> **Términos del texto:** «agente 2» es esta misma revisión; A1 y A3 son las otras dos partes de la primera auditoría. El apartado 4 compara el código con las diapositivas de entonces, no con la documentación actual.
>
> Se conserva como se escribió, porque es el registro original de la revisión y los códigos de hallazgo del repositorio remiten a él. Los números de línea son los del código de aquel momento, así que no coinciden con la versión actual. Las rutas, el nombre del equipo y los usuarios están anonimizados. Lo que se arregló de aquí está resumido en [INFORME_AUDITORIA.md](../INFORME_AUDITORIA.md).

# Informe forense (agente 2) - AMBARDFIR v3.0 - Adquisicion, RAM, triaje, write blocker, ADB/Docker, custodia

Alcance revisado (solo lectura, sin ejecutar nada): AMBARDFIR.bat lineas 585-830, 830-1095, 1096-2584, 2584-3220, 4040-4470 (ADQ_SRC_STATE, destino, validaciones), 4471-5160, 13124-14400, 14859-14990, 15535-16310; PreAdquisicion-Cifrado.ps1 (cabecera y Modo Disco); Logs\ reales; ConsoleLog de KAPE en el arbol de herramientas; 4 archivos de texto de diapositivas.
Convenciones: "linea N" = AMBARDFIR.bat salvo que se indique otro archivo. Los numeros de clausula de normas que no conozco con certeza se marcan "no verificable".

## 0. Hechos medidos en los Logs reales (condicionan toda la valoracion)

- Forensic_Journal_Global.log (270 lineas) y Forensic_Commands.log (1413 lineas): formato TEXTO PLANO por anexion, `[UTC] [HOST - USUARIO] [DEST=] mensaje`. No hay JSON, no hay hash por linea, no hay encadenado. Sin BOM en el diario de comandos.
- Modulos realmente ejecutados segun Forensic_Commands.log: VMware (suspend, copia de memoria, qemu-img en caliente, consolidar, snapshot), Docker (export, cp, 7z), hashes de evaluacion previa. NO hay ni una entrada de dc3dd, dd, ewfacquire, ftkimager, DumpIt, WinPmem, robocopy logico de host, WriteBlocker ni ADB. El diario global muestra, el 2026-07-31, que "Volcado de RAM NO ejecutado" y "Adquisicion de disco FISICO no iniciada" por falta de privilegios de Administrador. Conclusion: la adquisicion de disco fisico, RAM, write blocker y ADB NO tienen evidencia de ejecucion real en los Logs aportados (no verificable por esta via).
- Commands.log: 44 "Exito", 25 "Error", 2 "Cancelado". Cuatro entradas `Hash_VMware_*` registran `HASH_NO_CALCULADO_decision_operador` con `ExitCode : 0` y `Estado : Exito` (build anterior; el codigo actual lo registra como "1", linea 3204). Prueba de que el operador renuncio a hashear memoria, disco y configuracion de una VM en una ejecucion real.
- Los logs proceden de builds anteriores: el diario de 2026-07-30 dice "motor de hash: certutil -hashfile SHA256"; el codigo actual prohibe certutil. El log solo dice "AMBAR v3.0": no identifica la build del script.
- Herramientas_SHA256.txt (generado 2026-08-03T00:26:26Z) lleva la cabecera `Caso : SIN_CASO   Evidencia: }` (valor basura en el campo evidencia).
- El arbol del proyecto vive en `C:\Users\<usuario>\Desktop\ProyectoFinal` y los destinos reales en `...\ProyectoFinal\Evidencias`, es decir, en el mismo disco C: del equipo analizado/de pruebas.
- Triaje\kape contiene 9 ConsoleLog de KAPE de ejecuciones reales (2026-05-13 a 2026-06-27). Cinco ejecuciones con `--target KapeTriage` terminan tras 3-10 lineas con `[ERR] Target ApplicationEvents with Id 2da16dbf-... already processed. Skipping!`, sin fase de copia. La ejecucion de 2026-06-26 (lanzada por el framework: `--tdest ...\Windows\Evidencias\KAPE\<HOST>_20260626_201705 --quiet`) tiene el mismo final. La unica ejecucion con copia real usa `--target AppData`.

## 1. Hallazgos

### F-01 [ALTO] Diapositivas: "logs JSONL con cadena de hashes SHA-256" y "registros encadenados" no existen
- Archivo:linea: AMBARDFIR.bat 15826 (`LOG_EVENT`), 15949-15984 (`LOG_CMD`); Logs\ reales.
- Evidencia: `>>"!_le_file!" echo [!LGT!] [!COMPUTERNAME! - !USERNAME!] [!_le_plat!] [!_le_vm!] [!_le_op!] !_le_msg!` y `Forensic_Commands.log` con bloques `Modulo : ... Estado : Exito`. Busqueda de `jsonl|ConvertTo-Json|prev_hash|chain|encaden` en todos los .bat/.ps1: solo aparecen la cadena de snapshots de VMs y la expresion "cadena de custodia". Ningun .ps1 emite JSON de log.
- Causa raiz: el diario es `echo >>` de texto libre; no hay ninguna funcion de hash por registro.
- Impacto: la afirmacion central de integridad de la trazabilidad (slides 11 y 18) es falsa para esta implementacion. Un log editable no detecta manipulacion, y es el unico soporte de "cadena de custodia automatica".
- Recomendacion: (a) corregir diapositivas ("registro en texto plano, con hash SHA-256 por artefacto; el diario en si no esta protegido") o (b) implementar de verdad: anadir a cada asiento `prev=<sha256 de la linea anterior>`, hash final del diario al cerrar la sesion y hash del diario junto al informe del caso.
- Como verificar: `Select-String -Path *.bat,*.ps1 -Pattern 'jsonl|prev_hash'` y abrir cualquier linea de Forensic_Journal_Global.log; intentar editar una linea intermedia: nada lo detecta.

### F-02 [ALTO] Diapositivas: orquestador "forensic.sh (Linux)", hosts Linux
- Evidencia: no hay ningun .sh del proyecto (solo dos en volatility3-develop\development\mac-kdk). `AMBARDFIR.bat` es la unica orquestacion; slide 11 "AMBARDFIR.bat (Windows) / forensic.sh (Linux)", slides 2, 4, 5, 6 "hosts Windows y Linux".
- Impacto: alcance declarado mayor que el implementado; el objetivo "hosts Windows y Linux" no se cumple. La propia hoja de defensa admite "alcance validado en Windows".
- Recomendacion: retirar Linux del alcance/arquitectura o declararlo "trabajo futuro".
- Verificar: `Glob **/*.sh` en el proyecto.

### F-03 [ALTO] Solo la imagen de disco impide destino = disco origen; RAM, KAPE y copia logica no
- Archivo:linea: bloqueo en 4200-4267 (`ADQ_CHECK_DEST_NOT_SOURCE`, usado solo en 1658); sin llamada equivalente en 940-941 (RAM), 4667-4668 (KAPE), 1372-1373 (robocopy), 14089 (ADB). `DEFAULT_DEST` = `<script>\..\Evidencias` (223) y tras CASE_REPO `Evidencias\<caso>\<evid>` (15739).
- Evidencia: el comentario de 4195 ("Se BLOQUEA, no se advierte") solo cubre disco. Los ConsoleLog reales muestran `--tsource C: ... --tdest C:\Proyecto final\...\Evidencias\KAPE\...`. Un volcado de RAM de 16 GB iria por defecto al arbol del script; si este esta en C:, escribe en el disco del sistema vivo.
- Causa raiz: la comprobacion se implemento en un punto del flujo y no como validacion comun de `VALIDATE_DEST_DIR`.
- Impacto: escritura masiva en el volumen analizado (sobrescribe espacio no asignado, cambia tiempos, puede llenar el disco), y en robocopy un destino dentro del origen genera recursion. Compromete evidencia y contradice el principio que el propio codigo declara (separacion de medios).
- Severidad: ALTO para RAM y KAPE en vivo (la practica estandar es medio externo); depende de que el operador ejecute desde USB, pero el codigo no lo exige ni lo avisa.
- Recomendacion: mover la comprobacion a una rutina comun (letra/disco fisico de destino vs. origen) invocada por RAM, KAPE, robocopy y ADB; para RAM al menos advertir si el destino esta en la unidad del sistema; comprobar espacio libre frente a `TotalPhysicalMemory`.
- Verificar: ejecutar menu 1 con destino C:\ en un equipo de pruebas y observar que no hay bloqueo; revisar `ConsoleLog` de KAPE (`--tsource C: --tdest C:\...`).

### F-04 [ALTO] Copia logica robocopy sin /R /W; fallo parcial deja la copia sin hash
- Archivo:linea: 1467 y 1474; manejo de error 1487-1493.
- Evidencia: `robocopy "!LOG_SRC_Q!" "!LOG_COPY_DEST!" /E !RBC_COPYFLAG! /NP /TEE /LOG:"!RBC_LOG!"`. El propio codigo documenta el problema en 11579-11582: "Sin /R: /W: robocopy hereda ... /R:1000000 /W:30: ... congelado durante DIAS". Todas las demas llamadas robocopy del proyecto llevan `/R:1 /W:1` (6546, 6856, 8043, 13101...); esta no.
- Causa raiz: correccion aplicada en los modulos de VM/Docker pero no en el modulo logico del host.
- Impacto: al copiar un arbol vivo (C:\, perfil de usuario) cualquier archivo bloqueado (hives, pagefile, almacenes abiertos) bloquea la copia por reintentos; el unico escape es CTRL+C. Si robocopy devuelve >=8 (ej. ERROR 5 sin /B), el modulo hace `goto MENU_ADQUISICION` sin hashear lo ya copiado (la rama `PARCIAL` de HASH_EVIDENCE existe, linea 2922, pero aqui no se usa): evidencia parcial sin huella.
- Recomendacion: anadir `/R:1 /W:1`; en codigo >=8 llamar `HASH_EVIDENCE ... PARCIAL`; registrar el resumen de robocopy en el diario.
- Verificar: copiar una carpeta con un archivo abierto en exclusiva y medir el tiempo; leer el .log.

### F-05 [MEDIO] Fidelidad de la copia logica: flags incompletos y sin hash del origen
- Linea: 1449-1467, 2866-2870.
- Evidencia: `/COPYALL` (admin) o `/COPY:DAT`; ausentes `/B` (o `/ZB`), `/DCOPY:T`, `/XJ`/`/SL`. Robocopy no copia flujos NTFS alternos por si mismo y los timestamps de directorios no se preservan sin `/DCOPY:T` (el codigo y la pantalla afirman "preserva timestamps, ACLs, owner" en 1178 y 1189-1192).
- Impacto: la afirmacion "Preserva metadatos NTFS" es parcial (directorios y ADS no); junctions pueden seguirse en `/E`. Sin `/B`, archivos con ACL restrictivas fallan incluso elevado.
- Recomendacion: `/B /DCOPY:DAT /XJ`, listar ADS como limitacion, y documentar en el diario los flags reales.
- Verificar: copiar un arbol con junctions, ADS y carpetas con fechas conocidas y comparar con `dir /t:c /t:w`.

### F-06 [MEDIO] No hay verificacion origen-copia en la adquisicion logica; hash solo del destino y opcional
- Linea: 1501-1503; cabecera de `HASH_EVIDENCE` 2864-2870 (reconoce que "NO es una verificacion").
- Evidencia: `call :HASH_EVIDENCE FOLDER "!LOG_COPY_DEST!" "*" "!HMF_REPORT!"`: hashea la copia; no existe hash previo del origen ni comparacion archivo por archivo.
- Impacto: no se puede demostrar que la copia es identica al origen, solo que no cambio desde que se hasheo. Es coherente con la defensa de "tres garantias distintas", pero la slide 12 ("Cada artefacto adquirido se verifica con SHA-256") sobreestima.
- Recomendacion: hashear origen y destino (o usar la lista de hashes de KAPE/robocopy log) y comparar; si el origen esta vivo, declararlo.
- Verificar: leer el reporte `_hashes.txt`: cabecera "Alcance: ... No acredita coincidencia con ninguna fuente".

### F-07 [MEDIO] VERIFY_DC3DD afirma "Copia byte-fiel confirmada" apoyandose en una declaracion del operador
- Linea: 2385-2518, 4083-4171.
- Evidencia: `[2] ESTATICA ...` fija `ADQ_SRC_LIVE=0` solo por lo que teclea el operador (4160-4166). Con ese valor `VD_MATCH` imprime "VERIFICACION EXITOSA: hash de origen == hash de imagen. Copia byte-fiel confirmada" y escribe "RESULTADO: EXITOSO - copia byte-fiel verificada" (2463-2471). El "hash de origen" es el hash del flujo que dc3dd leyo (log), no una relectura del disco.
- Lo correcto del diseno (descartar falso positivo): con origen vivo se emite solo "TRANSFERENCIA INTEGRA" (2502-2518); con sectores sustituidos por ceros se niega la fidelidad (2474-2500). Eso es riguroso y fuera de lo habitual.
- Defecto: no hay comprobacion tecnica del estado "estatico" (ni `IsReadOnly`, ni disco sin letras montadas, ni enlace con el modulo 7). `ADQ_SRC_PROBE_DISK` solo sugiere. Windows monta y puede escribir (dirty bit, journal NTFS) antes de que se bloquee. Verificar un hash no demuestra que el proceso no altero la fuente.
- Recomendacion: exigir `IsReadOnly=True` o disco Offline (leido por `Get-Disk`) para aceptar "estatico"; suavizar el texto a "el flujo leido coincide con la imagen; fidelidad condicionada a la declaracion de origen estatico".
- Verificar: elegir opcion 2 con un disco montado rw: el programa lo acepta sin objecion.

### F-08 [MEDIO] Write blocker: mitigacion por software correcta pero incompleta y desconectada del flujo
- Linea: 580-791.
- Evidencia: `Set-Disk -Number N -IsReadOnly $true` y relectura de `IsReadOnly` (703-704); limitaciones declaradas en pantalla y diario (709-718). No hay `WriteProtect` en StorageDevicePolicies, ni `diskpart attributes`, ni desactivacion de automontaje (busqueda: solo `diskpart` en un texto de ayuda, 674-675).
- Lo correcto: no afirma ser bloqueador fisico, verifica el resultado, registra identidad (modelo, SN, bus) y avisa en el menu "Bloquee (7) ANTES de imagenar" (547).
- Defectos: (1) para ver el disco en `Get-Disk` ya esta conectado y probablemente montado: el flag no cubre las escrituras de montaje, indexado, AV, autorun; esa ventana no se declara; (2) el modulo de imagen no consulta ni exige el estado del flag del disco que se va a leer; (3) no hay salvaguarda contra marcar/desmarcar el disco de sistema; (4) las entradas de diario no se vinculan con la adquisicion; (5) ninguna ejecucion real consta en los logs.
- Impacto: riesgo de que el operador crea "protegido" un disco ya modificado. Severidad MEDIO por estar bien declarado como mitigacion.
- Recomendacion: antes de conectar el medio, desactivar automontaje o aplicar politica `WriteProtect`; al elegir el disco en ADQ_FISICO mostrar `IsReadOnly` y registrarlo; declarar la ventana de montaje.
- Verificar: conectar un USB con un volumen NTFS sucio; comprobar bit de suciedad/tiempo de $LogFile antes y despues de marcar readonly.

### F-09 [MEDIO] Politica de hash debil frente al discurso: MD5/SHA-1 como unico algoritmo, "sin hash" permitido, comentarios obsoletos
- Linea: 2584-2658, 2864-2958, 3160-3206, 2635-2643, 2872.
- Evidencia: `[1] MD5  [2] SHA-1  [3] SHA-256 (recomendado)  [4] No`; comentario 2872 "SHA-256 se calcula SIEMPRE. MD5 y SHA-1 solo pueden ANADIRSE como complemento" contradice 2620-2623 ("EXCLUYENTES"); 2635 "ISO/IEC 27037 7.1.5 exige que la decision quede justificada, asi que se pide motivo" contradice 2641-2643 (no se pide; `_HA_MOTIVO=no consta en el script`). Titulo de pantalla fijo "HASH DE LA EVIDENCIA (SHA-256)" (2910-2911) aunque se elija MD5. Logs reales: 4 artefactos VMware sin hash por decision del operador.
- Impacto: se puede producir evidencia sin hash o con MD5 unico y el informe lo marca, pero la slide 12 ("Cada artefacto adquirido se verifica con SHA-256") no se sostiene. El motivo de renuncia no se captura (decision explicita, 2641, pero el comentario de 2635 dice lo contrario). Cita 800-131A: ver F-18.
- Recomendacion: SHA-256 obligatorio (MD5/SHA-1 solo adicionales), `NINGUNO` con motivo obligatorio de texto; corregir comentarios.
- Verificar: elegir [1] y comprobar el reporte `# Hash MD5` y que el titulo sigue diciendo SHA-256.

### F-10 [MEDIO] E01 por ewfacquire: sin verificacion del contenido; el hash posterior es del contenedor; etiqueta "Comprimido" inexacta
- Linea: 1830-1833, 2081, 2240, 2363-2383.
- Evidencia: menu "EWFAcquire (Comprimido con Metadatos - .E01)" pero el comando lleva `-c none` (2081). Tras la adquisicion solo se lee el log (EWF_POSTLOG) y se hashea con HashMyFiles `IMG_NAME.*`. Existe `ewfverify.exe` en el arbol (herramientas\Adquisicion\Discos\ewf) y ninguna linea de AMBARDFIR.bat lo invoca. Los hashes MD5/SHA-256 internos (log `-l`) no se comparan con nada, y el hash de HashMyFiles es del archivo .E01, no del medio.
- Impacto: un tercero que compare el hash de `_Hashes.txt` con el de ewfinfo/otras herramientas encontrara valores distintos sin explicacion; no se comprueba el E01 releyendolo. FTK si usa `--verify` (2204-2209).
- Nota: `-w` se omite deliberadamente (2078-2080): no verificable desde el codigo como afecta ewfacquire 20230405 en errores de lectura; el codigo mismo lo "midio" solo para strings.
- Recomendacion: ejecutar `ewfverify` post-adquisicion y registrar su salida; corregir el texto del menu.
- Verificar: `ewfverify imagen.E01` y comparar con SHA-256 del log.

### F-11 [MEDIO] Ruta dd (unica opcion sin dc3dd para volumenes logicos): sin hash, sin noerror, comprobacion de tamano dudosa
- Linea: 1853-1873, 1921, 2272-2295, 1169-1173, 1733-1745.
- Evidencia: `dd.exe if=<dev> of=<img>.dd bs=512k --progress` (rawwrite dd 0.5 segun inventario). Sin `conv=noerror,sync`: ante un error de lectura el dd se detiene y entrega imagen truncada; `CHECK_ADQ_COMPLETENESS` lo detecta solo si el tamano difiere. El tamano de referencia de un volumen sale de `Win32_LogicalDisk.Size`, que es el tamano del sistema de archivos, no el del dispositivo `\\.\X:`: posible falso "TAMANO DISTINTO". Para volumenes se calcula `CYG_DEV=//./X:` (1171) pero dc3dd no figura en `ADQ_HERRAMIENTAS_VOL` (1853): codigo muerto.
- Impacto: los volumenes logicos se adquieren con la herramienta menos verificable. El menu lo advierte ("SIN hash ni verificacion", 1828-1829, 1854): honesto.
- Recomendacion: ofrecer dc3dd en volumenes (el codigo ya esta); usar tamano del dispositivo (`IOCTL`/`Get-Partition.Size`) como referencia.
- Verificar: imagenar un volumen NTFS pequeno con dd y comparar tamanos (`Win32_LogicalDisk.Size` vs. partition size).

### F-12 [MEDIO] Integridad y trazabilidad de los propios logs/inventario
- Linea: 15782-15847, 15905-15985, 16055-16164, 2710.
- Evidencia: (a) `Forensic_Journal.log` y `Forensic_Commands.log` mutables y sin hash; `Herramientas_SHA256.txt` se sobrescribe cada sesion (`>"!_ti_file!"`, 16088) y su fecha "Generado UTC" corresponde a la ultima sesion, no a la de cada asiento; (b) el inventario se calcula perezosamente desde `LOG_CMD` (15911, 16060), es decir DESPUES de ejecutar el primer comando de adquisicion, y no se compara con ninguna lista de referencia (no hay manifiesto de hashes esperados); el texto dice que "permite detectar la sustitucion" (16098) solo si alguien lo compara externamente; (c) AMBARDFIR.bat y los .ps1 del framework (forensic_wrapper.ps1, etc.) no se hashean ni su version/hash consta en el diario; los logs reales proceden de builds distintas (certutil vs HashMyFiles); (d) el comentario de 2710 dice que `ACQ_GUID` "si aparece en los registros": es falso, solo da nombre al .tmp (verificado por grep).
- Impacto: la cadena de custodia es un relato editable sin ancla criptografica; no se puede atribuir un log a una build del script.
- Recomendacion: hashear el script y los .ps1 al inicio de sesion y registrarlo; calcular el inventario ANTES de la primera adquisicion; copiar el inventario por caso con fecha; registrar `ACQ_GUID` en cada asiento.
- Verificar: comparar Herramientas_SHA256.txt entre sesiones (mismo nombre, contenido sobrescrito).

### F-13 [MEDIO] Identificacion unica y cadena de custodia incompletas
- Linea: 15390-15410, 15705-15756, 16093.
- Evidencia: por defecto `FORENSIC_CASE=SIN_CASO`, `FORENSIC_EVID=SIN_ID` (15390-15391); el examinador es texto libre (el log real mezcla "<usuario>" declarado con cuenta "<usuario>"); no hay validacion de formato ni unicidad; en Herramientas_SHA256.txt aparecio `Evidencia: }`. No se registran: precintado, transferencia de custodia, firma, hora de recepcion, tipo/numero de serie del medio de destino. Journal de adquisicion y UTC: si (UTCNOW etiqueta Z/L).
- Impacto: ISO 27037 pide identificacion unica de cada item y cadena de custodia; aqui hay registro de eventos, no custodia. El reloj del host no se contrasta con una referencia (no se registra desfase).
- Recomendacion: ID de evidencia obligatorio y unico (rechazar SIN_ID para adquisicion), anotar el desfase del reloj del host frente a una fuente externa, campos de custodia (quien entrega/recibe).
- Verificar: Caso.txt generado por CASE_REPO; abrir logs con SIN_ID.

### F-14 [MEDIO] KAPE: opcion por defecto aparentemente inoperante en el entorno del autor; destino en el volumen origen; sin version
- Linea: 4501-4538, 4603-4808, 4756, 4797.
- Evidencia: ver seccion 0. Menu opcion 1 = `KapeTriage`; los ConsoleLog reales terminan con `Target ApplicationEvents ... already processed. Skipping!` y sin copia (5 de 5 ejecuciones con KapeTriage). El framework detecta la ausencia de contenedor (4783-4791: no declara exito), lo cual es correcto. KAPE se invoca con `--tsource C:` y destino por defecto en el mismo volumen (F-03). No se registra la version de kape.exe ni el hash de los .tkape/.mkape (4757 y 4750: se reconoce la limitacion). Solo se hashea el primer contenedor (`*.zip`, luego `*.vhdx`, 4772-4775); los CSV de log de KAPE (CopyLog/SkipLog) no se referencian. `--vhdx` obliga a KAPE a crear/montar un disco virtual en el host (no verificable aqui). Triaje se distingue de imagen en el diario (4751: "Coleccion SELECTIVA ... NO es una imagen"): correcto.
- Impacto: la defensa dice que KAPE extrae MFT/USN/Prefetch/SRUM con KapeTriage; los registros reales no lo respaldan. El framework no ofrece diagnostico del error "already processed".
- Recomendacion: reproducir con KapeTriage y `ApplicationEvents.tkape`; capturar la salida de KAPE; registrar version y hash de los .tkape usados; hashear tambien los logs de KAPE; no usar `--tdest` en el volumen origen.
- Verificar: ejecutar `kape.exe --tsource C: --target KapeTriage --tdest D:\x --debug` en laboratorio y leer el ConsoleLog; abrir los ConsoleLog en Triaje\kape.

### F-15 [MEDIO] Huella del framework sobre el sistema vivo no se declara globalmente
- Linea: 66 referencias a `!TEMP!` / `%TEMP%` (p. ej. 974, 1464, 4551, 4585, 14178); 4588 `powershell -ExecutionPolicy Bypass`; 15538 (un powershell por GUID); 16003.
- Evidencia: el diario declara alteraciones puntuales (driver de RAM, 972; docker exec, 13617; suspender VM) pero no que cada adquisicion crea y borra temporales en el TEMP del equipo analizado, lanza decenas de procesos powershell, abre HashMyFiles (GUI) y arranca el demonio adb. El arbol de herramientas esta en el propio disco C: en los logs reales.
- Impacto: ISO 27037 / RFC 3227 piden minimizar y documentar cambios al sistema vivo; aqui es desconocido para un tercero.
- Recomendacion: redirigir `TEMP` a la carpeta de evidencia (medio externo) al iniciar, y registrar en el diario una declaracion unica de huella de ejecucion.
- Verificar: comparar `dir %TEMP%` y el registro de procesos antes/despues de una adquisicion.

### F-16 [BAJO] Orden de volatilidad: guardia solo para imagen de disco
- Linea: 543-548, 4141-4158; `RAM_DUMP_DONE` (1088) solo se consulta en 4141.
- Evidencia: el menu dice "RAM (1), triaje (2), discos (3)", pero KAPE (4603 en adelante), Docker, ADB y VM no avisan si no hay volcado de RAM previo. El aviso de disco es una advertencia con registro (correcto).
- Recomendacion: avisar tambien en KAPE y en la adquisicion logica en vivo.
- Verificar: ejecutar KAPE sin RAM previa: no hay aviso.

### F-17 [MEDIO] ADB: limitaciones bien declaradas, pero faltan alteraciones y aislamiento; hash solo del contenedor
- Linea: 13904-14391.
- Evidencia: se declara adquisicion LOGICA, sin root sin /data, dispositivo vivo, no repetible, riesgo de TCP (14115-14123, 14135): bien. No se declara: (1) la autorizacion RSA y la depuracion USB/inalambrica son cambios en el dispositivo (14037, 13960-13965 piden activarla); (2) no hay aislamiento de red del dispositivo (modo avion/Faraday) previo a la extraccion, practica central de la guia de NIST SP 800-101 Rev.1 (no cito numero de seccion; la cita "5.1" del codigo, 14104, no es verificable); (3) `adb pull -a` no calcula hash del origen en el dispositivo; el arbol extraido no se hashea: solo se hashea el `.7z` creado despues (14324), y el arbol se conserva sin hash si el operador no lo retira; (4) el numero de archivos omitidos por `adb pull` no se registra; (5) la version de adb no se interroga (declarado, 14274).
- Impacto: el resultado es una extraccion logica coherente y honesta, pero la evidencia entre `pull` y compresion no tiene huella.
- Recomendacion: hashear el arbol (o por archivo) antes de comprimir; capturar la salida de `adb pull`; incluir aislamiento y alteraciones de autorizacion en `dispositivo_identificacion.txt`.
- Verificar: ejecutar contra un telefono de pruebas con `adb devices` y comparar `adb shell sha256sum` de un archivo con el hash del pull.

### F-18 [BAJO] Citas de normas con clausulas dudosas o sobredimensionadas
- Evidencia y valoracion en la seccion 3. Resumen: uso de "ISO/IEC 27037 7.1.3/7.1.4/7.1.5/7.1.6", "6.5", "6.8", "6.9", "5.4.3" para requisitos muy distintos; "NIST SP 800-131A Rev.2 los retira para integridad" (2072, 2873) y "NIST SP 800-101r1 5.1" (14104) no verificables; "SWGDE 17-F-002 v2.1" (1117, PreAdquisicion-Cifrado.ps1:360) sin verificar.
- Recomendacion: citar principio sin numero o verificar contra el texto licenciado antes de la defensa.

### F-19 [BAJO] Datos personales de terceros en el entregable
- Evidencia: ConsoleLog de KAPE (2026-06-19) en Triaje\kape contiene rutas con nombres de otros perfiles (`C:\Users\<tercero>\AppData\...`) y nombres de maquina/usuario; los logs reales incluyen `C:\Users\<usuario>\...`.
- Impacto: filtracion de datos al distribuir el proyecto; ensucia el arbol de herramientas.
- Recomendacion: limpiar los ConsoleLog y los Logs antes de entregar el proyecto.

### F-20 [INFORMATIVO] Aspectos correctos (descartados como falsos positivos)
- DumpIt con `/NOLYTICS /NOCOMPRESS`, sin `/NOJSON` (sidecar conservado) (996, 1006); WinPmem sin `-w` (1017); compuerta de privilegios antes de ofrecer RAM/disco/KAPE; contraste del tamano del volcado con `TotalPhysicalMemory` y registro de la cifra sin interpretarla (1067-1078); herramientas ejecutadas desde el arbol, sin copiarlas al sistema; HashMyFiles propio sin recurrir a certutil (3131-3158); detector de sectores sustituidos por ceros en dc3dd (2418-2422); verificacion de espacio en tres estados (1772-1790); aviso/reconocimiento de segmentacion EWF degradada (2013-2035); `ftkimager --verify` (2209); extension real de FTK (2110-2118); evaluacion previa de cifrado de solo lectura que distingue "no se pudo determinar" de "no hay cifrado" (4908-4916, PreAdquisicion-Cifrado.ps1:25-34, 870-893); Docker documenta `docker exec` y estado en ejecucion (13299-13317, 13617); ADB no borra el arbol sin `7zr t` y consentimiento (14308-14339).

## 2. Tabla de estado de funcionalidades

| Funcionalidad | Estado | Observacion |
|---|---|---|
| RAM DumpIt / WinPmem (830-1095) | Parcial / no verificable | Diseno correcto (driver declarado, hash opcional, comprobacion de tamano); sin ejecucion real en los Logs; destino sin control (F-03) |
| Hash del volcado de RAM | Parcial | Posterior y opcional (MD5/SHA-1/ninguno) |
| Orden de volatilidad (RFC 3227) | Parcial | Texto de menu + guardia solo en imagen de disco (F-16) |
| Adquisicion logica robocopy | Defectuosa | Sin /R /W (F-04), flags incompletos (F-05), sin verificacion origen-copia (F-06) |
| Imagen fisica dc3dd | Correcta en diseno / no verificable | Sin ejecucion real; verificacion de flujo y deteccion de ceros bien hechas; "estatico" declarativo (F-07) |
| Imagen dd | Parcial | Sin hash, sin noerror, tamano dudoso (F-11) |
| Imagen ewfacquire (.E01) | Parcial | Sin ewfverify, etiqueta "Comprimido" inexacta (F-10) |
| Imagen ftkimager | Parcial | `--verify` correcto; FTK 3.1.1 (2012) |
| Seleccion de disco / destino distinto del origen | Correcta (disco), ausente (resto) | 1587-1666, 4200 vs F-03 |
| Espacio libre | Correcta | Tres estados; no valida limite 4 GB de FAT32 en dc3dd/dd |
| CHECK_ADQ completitud | Parcial | Compara tamano exacto en .dd; contenedores "no comparables" |
| Sectores defectuosos | Parcial | dc3dd: detectado por log; ewf: lee el log; dd: se detiene |
| Segmentacion E01 | Correcta | Avisa si el formato degrada a 1,5 GB |
| ASK_HASH_ALGO / HASH_EVIDENCE | Parcial | HashMyFiles unico motor (sin certutil, por diseno); opcional; MD5/SHA-1 permitidos (F-09) |
| Write blocker (Set-Disk) | Parcial | Verifica relectura; ventana de montaje no cubierta (F-08) |
| MENU_TRIAGE / KAPE | Parcial / defectuosa en la practica | KapeTriage aborta en los logs reales (F-14) |
| Evaluacion previa (PREACQ) | Correcta / parcial | Solo BitLocker en host; documentado y honesto |
| Docker (export/cp/volumes/exec) | Correcta con limitaciones | Con evidencia real en Commands.log; sin `docker logs`/`docker save` |
| ADB (logico) | Parcial | Nunca ejecutado en logs; F-17 |
| Diario global y por evidencia | Parcial | Texto plano mutable (F-01, F-12) |
| CASE_REPO (estructura caso/evidencia) | Correcta | IDs libres (F-13) |
| TOOL_INVENTORY | Parcial | Sobrescrito, perezoso, sin manifiesto de referencia (F-12) |
| JSONL con cadena de hashes SHA-256 | Documentada pero inexistente | F-01 |
| forensic.sh (Linux) | Documentada pero inexistente | F-02 |

## 3. Matriz de normas

Menciones en el codigo (todos los .bat/.ps1 propios, conteo por subcadena): 27037 = 26, 3227 = 6, 800-86 = 8, 27042 = 5, 800-101 = 3, 800-131 = 2, 27041 = 5. La hoja de defensa declara 30, 10, 9, 5, 2, 2: el orden de magnitud coincide pero RFC 3227 esta inflada (6 reales, 2 de ellas en comentarios).

| Requisito o principio | Implementacion real | Valoracion |
|---|---|---|
| ISO 27037 - identificacion de fuentes | PREACQ (BitLocker), enumeracion de discos, Listar-DiscosVM, ficha del dispositivo ADB, docker inspect | Parcial real |
| ISO 27037 - recoleccion/adquisicion | dc3dd/dd/ewf/ftk, robocopy, KAPE, docker export, adb pull | Real pero heterogenea (F-04, F-10, F-11, F-14) |
| ISO 27037 - preservacion (integridad, medio separado) | Hash opcional posterior; destino distinto solo en disco | Parcial; la cita "7.1.4" no verificable |
| ISO 27037 - identificacion unica, cadena de custodia | Caso/Evidencia libres, diario de texto | Parcial / mencion |
| ISO 27037 - documentar cambios al sistema vivo | Declarados: driver RAM, docker exec, suspend VM, ADB vivo; no declarados: temporales, procesos (F-15) | Parcial |
| NIST SP 800-86 - fuentes y adquisicion (3.1.1 / 3.1.2) | Menu, advertencias de estado vivo | Parcial |
| NIST SP 800-86 - integridad de archivos (4.2.2) | Hash posterior; el de origen solo en dc3dd | Parcial |
| RFC 3227 - orden de volatilidad | Texto en menu; guardia solo en disco | Parcial |
| RFC 3227 - no usar herramientas del sistema comprometido | HashMyFiles empaquetado, no certutil | Real |
| RFC 3227 - sellos de tiempo y zona | UTC con sufijo Z/L; sin desfase del reloj | Parcial |
| NIST SP 800-101 Rev.1 - adquisicion logica de movil | adb pull -a, ficha del aparato | Parcial (sin aislamiento, sin hash del origen) |
| ISO 27042 / 27041 (6.3, 7.2, 6 y 7) | Mensajes sobre "no afirmar mas de lo medido"; metadatos de herramienta | Mencion con implementacion parcial |
| NIST SP 800-131A | Solo comentario para preferir SHA-256 | Mencion (matizar F-18) |
| Citas de clausula dudosas | ISO 27037 "6.5", "6.8", "6.9", "7.1.3-7.1.6", "5.4.3"; NIST 800-101r1 "5.1"; SWGDE 17-F-002 v2.1; 800-131A "retira MD5/SHA-1 para integridad" | No verificables / probablemente inexactas |

Observacion sobre numeracion: recuerdo que 27037 agrupa la identificacion, recoleccion, adquisicion y preservacion en subapartados distintos de la clausula 7, de modo que atribuir a "7.1.x" un conjunto tan diverso (medio de destino, justificar la omision de hash, identificacion unica, limitaciones de herramienta) es inverosimil. No lo afirmo: debe comprobarse con el texto adquirido. De NIST SP 800-86, recuerdo con seguridad 3.1.1 (identificar posibles fuentes) y 4.2.2 (integridad de archivos de datos), que encajan con los usos del codigo. Sobre 800-131A Rev.2: afirmar que "retira MD5/SHA-1 para integridad" es mas fuerte de lo que sostiene un requisito de evidencia digital; mejor decir que MD5 y SHA-1 tienen colisiones practicas y que SHA-256 es la eleccion conservadora.

## 4. Discrepancias diapositivas vs codigo

| Diapositiva (archivo) | Afirmacion | Codigo | Resultado |
|---|---|---|---|
| 0-Proyecto slide 11 y 18 | "logs JSONL con cadena de hashes SHA-256", "registros encadenados" | Texto plano, sin hash por registro | Falsa (F-01) |
| 0-Proyecto slide 11 | "forensic.sh (Linux)" | No existe | Falsa (F-02) |
| slides 2, 4, 5, 6 | "Hosts Windows y Linux", muestra Linux | Solo Windows | Falsa para Linux |
| slide 12 | "Cada artefacto adquirido se verifica con SHA-256 ... construye la cadena de custodia automaticamente" | Hash opcional, MD5/SHA-1/ninguno, verificacion real solo en dc3dd y ftk `--verify` | Sobreestimada (F-06, F-09) |
| slide 12 | "sin ... alterar la evidencia original" | El codigo declara alteraciones (driver, docker exec, suspend, TEMP) | Absoluto; el codigo es mas honesto que la diapositiva |
| slide 4 | "Registrar automaticamente la cadena de custodia" | Diario de eventos mutable; sin custodia de traspaso | Parcial (F-12, F-13) |
| slide 6 | "Validacion ... sin moviles" | Modulo ADB completo | Codigo supera el alcance declarado (BAJO) |
| slide 9 y 12 | "logs del daemon", "docker export / save" | Solo export, cp, inspect, exec; no `docker logs`/`docker save` (grep) | Parcial |
| slide 9 | MFT, USN, Event Logs, Prefetch, SRUM via KAPE | KapeTriage aborta en los ConsoleLog reales | No respaldada (F-14) |
| Defensa slide 3 | "30 ISO 27037, 10 RFC 3227 ..." citas "ya las implementaste" | 26 / 6 / 8 / 5 / 3 / 2; muchas en comentarios | Mencion != implementacion |
| Defensa slide 12 | "No se altero durante: destino en disco separado (ISO 27037 7.1.4)" | Solo en imagen de disco | Parcial; clausula no verificable |
| Defensa slide 12 | "sin pedir acceso de escritura" | Depende de dc3dd/dd/ewf/ftk; no verificable en codigo; Windows puede escribir al montar | No verificable (F-08) |
| 0-Proyecto slide 10 | Versiones "auditadas" (FTK 3.1.1, KAPE 1.3.0.2, DumpIt 3.1.0, WinPmem RC2, HashMyFiles 2.50, 7-Zip 26.01, dc3dd 7.2.646, qemu 9.2.0) | Coinciden con las propiedades de los binarios y el inventario; para FTK, KAPE, DumpIt y WinPmem el inventario guarda solo hash, no version | Coincide parcialmente |

## 5. Conclusiones de la auditoria forense

1. El nucleo de adquisicion de disco esta mejor razonado de lo habitual (declara limites, evita falsos "byte-fiel", detecta ceros por sectores ilegibles), pero esa calidad no es uniforme: RAM, KAPE y copia logica carecen de las salvaguardas que si tiene la imagen de disco (F-03, F-04, F-16).
2. Verificar un hash no demuestra que el proceso no altero la fuente: el framework lo sabe y lo escribe en varios sitios, pero declara "estatico" por palabra del operador (F-07) y su write blocker es una mitigacion que no cubre el montaje (F-08).
3. La trazabilidad esta sobreestimada en las diapositivas: el diario es texto editable, no hay JSONL, ni cadena de hashes, ni forensic.sh; ademas el script no se hashea ni se liga a los logs (F-01, F-02, F-12).
4. Los Logs aportados solo prueban VMware y Docker; disco fisico, RAM, write blocker, ADB y KapeTriage no tienen ejecucion real exitosa (dos fueron rechazados por falta de Administrador; KapeTriage aborta en 5 de 5 ConsoleLog).
5. Antes de la defensa: reconciliar diapositivas con el codigo, no citar clausulas ISO sin verificarlas, elevar SHA-256 a obligatorio, corregir `/R /W` en robocopy, y limpiar datos personales de los logs.
