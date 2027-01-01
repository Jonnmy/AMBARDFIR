> **Qué es esto:** el informe de la revisión técnica de Windows (Batch y PowerShell) de la primera auditoría, hecha sobre la v3.0.
>
> **Quién lo escribió:** Claude, de Anthropic, el 15/11/2026, con Claude Code y dentro del propio proyecto. No es una auditoría independiente.
>
> **Términos del texto:** «scratchpad» es la carpeta temporal de las pruebas de la revisión.
>
> Se conserva como se escribió, porque es el registro original de la revisión y los códigos de hallazgo del repositorio remiten a él. Los números de línea son los del código de aquel momento, así que no coinciden con la versión actual. Las rutas, el nombre del equipo y los usuarios están anonimizados. Las cláusulas de normas que cita (por ejemplo, "ISO/IEC 27037 7.1.4") no están contrastadas con el texto oficial: ver [REFERENCIAS.md](../REFERENCIAS.md). Lo que se arregló de aquí está resumido en [INFORME_AUDITORIA.md](../INFORME_AUDITORIA.md).

# Informe del especialista Windows (Batch/CMD y PowerShell) - AMBARDFIR v3.0

Alcance: SOLO LECTURA. Ningún archivo del proyecto fue modificado (se comprobó que no hay archivos del proyecto con fecha de modificación en las últimas 2 h; un archivo accidental `ProyectoFinal\duracion`, creado por un `echo ... ->` mal escrito en uno de mis arneses de prueba, fue borrado de inmediato; ver nota en la sección 6).

Archivos revisados: `Windows\AMBARDFIR.bat` (16 353 líneas, 1 023 914 bytes, UTF-8 sin BOM, 540 etiquetas) y los 4 scripts de `Sistema\lib\`. Los dos de `Utilidades\` solo en sintaxis y compatibilidad.

Leyenda de método: **[PRUEBA]** = verificado ejecutando código/arnés; **[INSPECCIÓN]** = deducido de leer el código (no ejecutado).

Material de prueba (scratchpad `...\scratchpad\agent_win\`): `labels.ps1`, `labels_out.txt`, `harness_rutinas.bat` (+`_out.txt`), `harness_log.bat`, `harness_log2.bat`, `harness_logeol.bat`, `prueba_font.ps1`, `cwd_trampa\`.

---

## 1. Mapa de arquitectura del alcance

```
AMBARDFIR.bat (cmd, delayed expansion global, chcp 65001; CP_PREV guardada para restaurar)
 |
 |- L14-27   Entorno controlado: antepone %SystemRoot%\System32 al PATH de ESTE proceso
 |- L38-50   chcp: CP_PREV / CP_ACTIVE (CP_ACTIVE viaja luego al wrapper)
 |- L57-71   ANSI_OK por build >= 10586 (reg query)
 |- L86-92   console_font.ps1 (letra 22px + maximizar; solo estético; exit 0 siempre)
 |- L142-168 Elevación: net session / HKU\S-1-5-19  -> si no admin: powershell Start-Process -Verb RunAs '%~f0' /ELEVADO ; exit /b
 |- L171-224 Rutas (SYS_DIR, BASE_PATH, HMF_EXE, WRAPPER_PS1, HV_RAW_PS1, EVID_ROOT=..\Evidencias)
 |- L229-253 Relanzamientos (estado por variables de entorno, no por argumentos):
 |             1) OpenConsole.exe cmd /c "%~f0"   (FORENSIC_IN_CONSOLE)   -> exit /b
 |             2) launch_noctrlc.ps1 -Bat "%~f0"  (FORENSIC_READY=1)      -> cmd hijo hereda "ignorar CTRL+C"; rc 99 = degradado
 |- L256-257 ASK_LANG -> STARTUP_SCREEN (L15020-15469): sondas (OS, arch, ANSI, UTF-8, admin, PS_VER por registro,
 |             WMIC, robocopy, HashMyFiles funcional, KAPE, QEMU, wrapper, Hyper-V/VMware/VBox/Docker/WSL/ADB, UEFI/SB)
 |             -> LOG_INIT -> identificación de caso (caso/evidencia/examinador) -> CASE_REPO -> LOG_EVENT "SESION INICIADA"
 |- L259-324 MENU_PRINCIPAL (guarda de 25 lecturas vacías; validación numérica con for /f delims)
 |     1 MENU_VOLCADO (L830-1094) : compuerta IS_ADMIN -> herramienta -> CONFIG_VOLCADO -> VALIDATE_DEST_DIR
 |         -> >ACQ_CMD echo "<exe>" ... -> ACQUIRE -> comprobaciones (existe, no vacío, GET_SYSTEM_RAM) -> HASH_EVIDENCE
 |     3 MENU_ADQUISICION (L1096+) -> ADQ_DESTINO_ASK (VALIDATE_DEST_DIR + ADQ_CHECK_DEST_NOT_SOURCE) -> ADQ_SRC_STATE
 |         -> dc3dd/dd/ewf/ftk -> ACQUIRE -> CHECK_ADQ -> CHECK_ADQ_COMPLETENESS -> HASH_EVIDENCE -> VERIFY_DC3DD / EWF_POSTLOG
 |     7 MENU_WRITEBLOCK (L585-791): Get-Disk / Set-Disk -IsReadOnly + relectura (WB_READ_STATE) + LOG_EVENT con limitación declarada
 |     8 VER_COMANDOS (type Forensic_Commands.log)
 |
 |- :ACQUIRE (L14859-14948)
 |     set /p _acq_cmd_str < cmdfile  (lectura cruda, preserva ! ^ ;)
 |     UTCNOW (inicio) -> powershell -File forensic_wrapper.ps1 -CmdFile -Description -CmdCodePage "!CP_ACTIVE!"
 |        wrapper: Add-Type P/Invoke (rc 99 si falla -> ACQUIRE_NO_PS) ; lee 1ª línea del cmdfile (codepage indicada) ; BORRA cmdfile
 |        -> CreateProcessW "cmd.exe /s /c <línea>" CREATE_NEW_PROCESS_GROUP ; bucle 300 ms ; SetConsoleCtrlHandler ->
 |        SuspendTree + PromptForChoice (Continuar/Abortar) ; KillTree ; rc real a "<cmdfile>.rc" ; exit 0/1/2
 |     lee .rc -> LOG_CMD (Forensic_Commands.log) -> ACQ_JOURNAL (Forensic_Journal.log) -> exit /b !ACQ_EL!
 |- :ACQUIRE_NO_PS (L14959-15008): renombra a .cmd y ejecuta "%COMSPEC%" /c ; mismas rutas de log
 |- Logs: LOG_EVENT (diario por evidencia en DEST, o Forensic_Journal_Global.log en LOG_DIR) ; LOG_CMD (LOG_DIR\Forensic_Commands.log)
 |         TOOL_INVENTORY_ONCE (LOG_DIR\Herramientas_SHA256.txt, lazy en el primer LOG_CMD)
 '- Hash: HASH_EVIDENCE (HashMyFiles /stext, UTF-16 -> type -> findstr) ; HASH_SHA256 ; IS_SHA256 / ES_HEX / LEN (sin procesos)
```

---

## 2. Resultados de pruebas ejecutadas (salida real)

### 2.1 Validación sintáctica con `[Parser]::ParseFile` (PowerShell 5.1.26100.9818) **[PRUEBA]**
```
\Windows\Sistema\herramientas\Triaje\kape\Get-KAPEUpdate.ps1                         | errores=0 | lineas=380
\Windows\Sistema\herramientas\Utilidades\Listar-DiscosVM.ps1                         | errores=0 | lineas=873
\Windows\Sistema\herramientas\Utilidades\PreAdquisicion-Cifrado.ps1                  | errores=0 | lineas=1298
\Windows\Sistema\herramientas\Volcados\RAM\comae\Comae.psm1                          | errores=0 | lineas=757
\Windows\Sistema\herramientas\Volcados\RAM\comae\ComaeRespond.ps1                    | errores=0 | lineas=39
\Windows\Sistema\lib\console_font.ps1                                                | errores=0 | lineas=190
\Windows\Sistema\lib\forensic_wrapper.ps1                                            | errores=0 | lineas=452
\Windows\Sistema\lib\hv_savedstate_to_raw.ps1                                        | errores=0 | lineas=489
\Windows\Sistema\lib\launch_noctrlc.ps1                                              | errores=0 | lineas=145
```
0 errores en los 9 archivos. Codificación: los que contienen no-ASCII llevan BOM (KAPEUpdate, Comae.psm1, wrapper, launch_noctrlc); los demás son ASCII puro. No hay riesgo de mojibake al leerlos como ANSI en PS 5.1.

### 2.2 Cruce de etiquetas goto/call vs definidas **[PRUEBA]** (`labels.ps1`, salida en `labels_out.txt`)
```
Etiquetas definidas: 540
DUPLICADAS:            (ninguna)
DESTINOS SIN ETIQUETA:
  argument (lineas 11197)      <- falso positivo: texto de un echo en inglés ("...a call argument...")
  that     (lineas 11894)      <- falso positivo: texto de un echo ("...a single Hyper-V call that reports...")
ETIQUETAS NUNCA REFERENCIADAS:
  he_do (linea 2994)           <- no es código muerto: se llega por caída (fall-through) desde HE_APLICA
```
Conclusión: los 540 destinos goto/call existen, 0 etiquetas duplicadas, 0 destinos inexistentes reales, 0 código muerto real (con `goto :eof` y `exit /b` tratados como válidos, comparación sin distinguir mayúsculas).

### 2.3 Arnés de rutinas extraídas literalmente del .bat **[PRUEBA]** (`harness_rutinas.bat`, `harness_log.bat`)
```
LEN(abcdef)=6 / LEN(64 car)=64                      OK
ES_HEX(0aF9)=1  ES_HEX(0)=1  ES_HEX(0aG9)=0  ES_HEX(vacio)=0   OK
IS_SHA256 valido64=1 corto63=0 largo65=0 nohex=0    OK
SANITIZE_NAME "VM prueba/x:y*z?<a>|b&c"  -> [VM_prueba_x_y_z__a__b_c]   OK
SANITIZE_NAME ".."  -> [..]      (pasa tal cual)      <- ver W-12
SANITIZE_NAME "CON" -> [CON]     (reservado pasa)     <- ver W-12
TIMEDIFF mismo día 10:00:00->11:30:15 = 01:30:15      OK
TIMEDIFF 22:00 -> 02:00 día siguiente = 04:00:00      OK
TIMEDIFF REAL 25 h  = 01:00:00   (esperado 25:00:00 o MAS_DE_24H)   FALLA  <- W-09
TIMEDIFF REAL 48 h  = 00:00:00   (esperado 48:00:00 o MAS_DE_24H)   FALLA  <- W-09
ACQ_DUR 23:00 -> 01:00 (real 2 h) = 00:00:00                         FALLA  <- W-05
ACQ_DUR mismo día 1 h = 01:00:00                                     OK
HDRLEN("RAM MEMORY ACQUISITION") = 22                                OK
```
LOG_EVENT con un valor tecleado (leído con `set /p` desde archivo, igual que el operador) `Caso!Zeta!fin 50%PATH:~0,3% a^b (x)`:
```
valor crudo en variable: [Caso!Zeta!fin 50%PATH:~0,3% a^b (x)]
[...] [EVENTO] Caso: Casofin 50C:\ a^b (x) / Evidencia: E1          <- "!Zeta!" desaparece, %PATH:~0,3% se expande a "C:\"
```
LOG_EVENT con las 13 líneas LF sueltas tal cual están en el archivo (bytes originales, offset mod 512 casi igual) **[PRUEBA]**: funciona (línea simple y bloque estructurado correctos).

### 2.4 Otras pruebas **[PRUEBA]**
- Wrapper real con comando inocuo: `echo hola_wrapper` -> exit=0, `.rc`=0, cmdfile borrado, 1131 ms; `cmd /c exit 7` -> exit=1, `.rc`=7 (contrato 0/1/2 + código real: correcto), 1106 ms. Tras ambas ejecuciones con %TEMP% redirigido: 0 archivos residuales (Add-Type no deja basura en PS 5.1).
- `console_font.ps1` con traza (`FORENSIC_FONT_DEBUG=1`): imprime `letra actual: 'Consolas' 0x16` y luego `aplicado: 22 px`; tres ejecuciones consecutivas siguen leyendo Y=16. Ver W-13.
- Lanzamiento `cmd.exe /c "<ruta>"` (idéntico a launch_noctrlc/OpenConsole) con `Process.Start` y la línea de comandos cruda: ruta `Carpeta (copia)` rc=0 OK; `Carpeta normal` OK; `Carpeta & otra` rc=1 FALLA; `Carpeta ^caret` rc=1 FALLA; la forma `cmd.exe /c ""<ruta>""` funciona en los 4. Ver W-11.
- PowerShell: `Write-Output 'C:\Users\O'Brien\x.bat'` -> "Falta la cadena en el terminador: '". Ver W-14.
- Secuestro por directorio actual: con una variable `NoDefaultCurrentDirectoryInExePath` sin definir, un `reg.bat` en el CWD se ejecutó en lugar de `reg.exe` aunque el PATH tenía System32 primero; con la variable en `1` se ejecutó el `reg.exe` real. Ver W-02.
- PowerShell 2.0 no está instalado en este equipo (`powershell -Version 2` -> "PowerShell 2.0 está en desuso"), así que la compatibilidad PS 2.0 es **solo por inspección** (sección 5).

### 2.5 Barridos con Grep/regex sobre todo el .bat **[PRUEBA de búsqueda + INSPECCIÓN]**
- `%errorlevel%`: 0 apariciones. Se usa siempre `!errorlevel!` o `if errorlevel` inmediatamente después del comando. Se revisaron los 126 usos: los que siguen a `call :ACQUIRE` están protegidos porque ACQUIRE termina con `exit /b !ACQ_EL!`. Los robocopy directos (L8345, L11583) comparan `geq 8` correctamente.
- `setlocal`/`endlocal`: 29 `setlocal` reales y todos los de subrutinas tienen su `endlocal` en todas las salidas (revisados HASH_SHA256, ES_HEX, LEN, IS_SHA256, TIMEDIFF, BOOT_ROW, NEWGUID, NORM_SEL, UTCNOW*, TOOL_VERSION, ACQ_DUR y HASH_EVIDENCE incl. HE_NO_ENGINE/HE_SKIP). Sin fugas.
- `wmic`: 14 usos de ejecución, TODOS tras `if defined HAS_WMIC` (L1211, 1560, 1740-1753, 2852, 15671) con alternativa PowerShell (`Get-CimInstance` si PS_VER>=3, `Get-WmiObject` si menor). Compatible con Windows 11 24H2+ sin WMIC.
- `exit /b` sin código: 48 apariciones; las que importan (SALIR_LIMPIO, MP_SIN_ENTRADA) llevan `exit /b 0` explícito con comentario, porque launch_noctrlc interpreta 99 como "lanzador falló". Sin defecto encontrado.
- `powershell` sin `-NoProfile`: solo 2 sitios (L155 y L4588). Ver W-14 y W-15.
- `-Command` con comillas simples y valores del usuario: las rutas de Hyper-V usan duplicado de comilla (`_PS`), pero L155, L10458, L10462, L13683, L14247 no. Ver W-14.
- Búsqueda de `%var%` dentro de bloques: los `%VAR%` en bloques son rutas del sistema (ProgramFiles, TEMP, WINDIR, COMSPEC, APPDATA) o construcciones `!var:~%n%!` deliberadas; el `%vb_sel%`-estilo en `!VB_UUID_%vb_sel%!` es el patrón correcto de matriz. Sin defecto confirmado por este patrón.
- Bloques con `echo` de paréntesis sin escapar: los `echo` de texto con paréntesis usan `^(` `^)` de forma consistente; los `)` dentro de mensajes de `call :LOG_EVENT "..."` van entre comillas. Sin defecto confirmado.

---

## 3. Hallazgos

Resumen de severidades: 0 CRÍTICO, 1 ALTO (W-01), 6 MEDIO (W-02, W-03, W-05, W-06, W-07, W-15), 12 BAJO (W-04, W-08, W-09, W-10, W-11, W-12, W-13, W-14, W-16, W-17, W-18, W-19), 3 INFORMATIVO (W-20, W-21, W-22).

### W-01 - ALTO - Sin guarda de sobrescritura de la evidencia en volcado de RAM (y en imagen de disco con nombre reutilizado) **[INSPECCIÓN]**
- Ubicación: `AMBARDFIR.bat:943-950` (MEM_NAME por defecto fijo), `:996`, `:1019`, `:1025`, `:1013` (`move /Y`); `:1676-1690` (IMG_NAME; `if not exist ... mkdir` acepta carpeta ya existente).
- Evidencia: `set "MEM_NAME=memdump.raw"` ... `>"!ACQ_CMD!" echo "!RAM_EXE!" "!DEST!\!MEM_NAME!"` ... `move /Y "!DEST!\!BASE_NAME!.bin" "!DEST!\!MEM_NAME!"`. No hay ningún `if exist "!DEST!\!MEM_NAME!"`.
- Causa raíz: nombre por defecto constante, sin marca de tiempo y sin comprobación previa; el resto del framework sí pregunta "¿Sobrescribir?" (VirtualBox L6068, VMware L9203, QEMU L14642) y usa marca de tiempo en el nombre de disco (L1670), pero el volcado de RAM no.
- Impacto: un segundo volcado de RAM en el mismo caso/evidencia con Enter (mismo `Evidencias\<CASO>\<EVID>\Host\Volcado\memdump.raw`) destruye el primero, que no es reproducible. Además `move /Y` de un `.bin` sobrante de una ejecución anterior lo promovería a `memdump.raw` y el framework lo trataría como volcado válido. En disco, escribir el mismo IMG_NAME dos veces deja dc3dd/dd escribir sobre la imagen previa y `CHECK_ADQ_COMPLETENESS` elige `.dd` ya existente sin saber de qué ejecución es. No verifiqué el comportamiento de DumpIt/WinPmem/dc3dd ante archivo existente (no se ejecutan herramientas de adquisición); por eso se marca por inspección y ALTO, no CRÍTICO.
- Recomendación: nombre por defecto con marca de tiempo (`memdump_!_ts!.raw` con `call :UTCNOW _ts COMPACT`) y guarda antes de lanzar:
```bat
if exist "!DEST!\!MEM_NAME!" (
    echo !C_ERR![-] Ya existe !DEST!\!MEM_NAME!. No se sobrescribe evidencia.!C_RESET!
    call :LOG_EVENT "Volcado RAM NO iniciado: ya existe !DEST!\!MEM_NAME!"
    pause & goto CONFIG_VOLCADO_ASK
)
```
  Antes del `move /Y` del `.bin`, comprobar que `!MEM_NAME!` no exista. Igual con `IMG_NAME`: rechazar o pedir otro nombre si `dir "!DEST!\!IMG_NAME!"` ya contiene archivos.
- Verificación: ejecutar dos volcados seguidos con Enter y comprobar que el segundo se rechaza o crea otro nombre; en disco, repetir un IMG_NAME y comprobar que se detiene antes de leer el origen.

### W-02 - MEDIO - Secuestro de binarios por directorio actual (CWD): el aislamiento del PATH no cubre el CWD **[PRUEBA]**
- Ubicación: `AMBARDFIR.bat:5-27` (bloque "Entorno de ejecucion controlado"), `:20-27`, `:452` (`timeout` desnudo), 46 `findstr` desnudos, `:38` `chcp`, `:60` `cmd`, `:145` `net`, `:57` `reg`, `powershell` en decenas de sitios.
- Evidencia: el bloque antepone `%WINSYS%` al PATH ("Un host con Git, Cygwin o BusyBox puede tener su bin ANTES que System32"). Pero `cmd.exe` busca primero en el directorio actual, antes que en el PATH, y no hay `cd /d`, ni `NoDefaultCurrentDirectoryInExePath`, ni uso real de las rutas absolutas: `_WFINDSTR`, `_WSORT` y `_WTIMEOUT` aparecen solo 3 veces cada una (su definición y su respaldo L21-26), es decir nunca se usan; `_WFIND` se usa pocas veces.
- Causa raíz: se mitigó el PATH heredado pero no la regla de búsqueda del CWD, y las variables absolutas quedaron sin cablear.
- Impacto: si el operador lanza el framework (con privilegios de administrador) desde una consola cuyo directorio actual contiene un `reg.bat/.exe`, `powershell.exe`, `findstr.exe`, etc. (p. ej. una carpeta del sistema analizado, Descargas, una carpeta de evidencia), se ejecuta ese binario. Es exactamente la amenaza que el propio framework declara para `certutil`. Prueba: con la variable sin definir se ejecutó `reg.bat` del CWD aunque el PATH tuviera System32 primero; con `NoDefaultCurrentDirectoryInExePath=1` se ejecutó el `reg.exe` real. (Nota: este entorno de pruebas ya traía la variable en 1; la desactivé solo dentro del arnés.)
- Recomendación (primeras líneas, antes de cualquier comando externo):
```bat
@echo off
set "NoDefaultCurrentDirectoryInExePath=1"
setlocal enabledelayedexpansion
```
  y/o `cd /d "%~dp0"` junto con usar `!_WFINDSTR!`/`!_WTIMEOUT!` en los sitios críticos (verificación de hashes). La variable se hereda a los hijos (cmd, powershell).
- Verificación: repetir el arnés con un `reg.bat` plantado en el CWD y comprobar que se ejecuta `reg.exe`.

### W-03 - MEDIO - El inventario de herramientas se genera DESPUÉS de la primera ejecución y se SOBRESCRIBE en cada sesión del mismo caso **[INSPECCIÓN]**
- Ubicación: `:15412-15421` (comentario), `:14900` -> `:14945` (orden), `:15911` (`call :TOOL_INVENTORY_ONCE` dentro de LOG_CMD), `:16088` (`>"!_ti_file!" echo`), `:15972` (`echo Inventario: !LOG_DIR!\Herramientas_SHA256.txt`).
- Evidencia: el comentario afirma que se genera "JUSTO ANTES de que exista la primera evidencia", pero `:LOG_CMD` se invoca desde `:ACQUIRE` en la línea 14945, tras `powershell ... forensic_wrapper.ps1` (14900), es decir cuando la herramienta ya se ejecutó. Además `>"!_ti_file!"` (un solo `>`) trunca el archivo; `LOG_DIR` es `Evidencias\<CASO>\Logs`, persistente entre sesiones, mientras `Forensic_Commands.log` se añade con `>>` y cada entrada apunta a ese mismo nombre fijo.
- Causa raíz: la optimización de rendimiento (inventario perezoso) cambió el punto de atestación sin moverlo antes del lanzamiento; el nombre del archivo no incluye la sesión.
- Impacto: (a) el SHA-256 y la versión certifican el estado del binario posterior a su ejecución, no el ejecutado (un binario que se reemplaza/borra tras correr no quedaría detectado; la marca "Generado UTC" es posterior a la adquisición); (b) en una segunda sesión sobre el mismo caso, las entradas de la primera sesión pasan a apuntar a un inventario que describe otras herramientas/versiones.
- Recomendación: llamar `call :TOOL_INVENTORY_ONCE` al principio de `:ACQUIRE` (antes del wrapper) y nombrar el archivo por sesión: `Herramientas_SHA256_!_ti_ts_compacta!.txt`, guardando el nombre en una variable (`TI_FILE`) que LOG_CMD imprima en `Inventario:`.
- Verificación: ejecutar dos sesiones y comprobar que existen dos inventarios y que cada entrada de `Forensic_Commands.log` apunta al suyo, con fecha anterior a su `Inicio`.

### W-04 - BAJO - El inventario no atestigua el código propio ni todos los binarios usados **[INSPECCIÓN]**
- Ubicación: `:16127-16146` (TI_ROW/TI_ROW_HASH).
- Evidencia: se inventarían 15 binarios (dc3dd, dd, ewfacquire, qemu-img, VBoxManage, ftkimager, 7zr, HashMyFiles, adb, vmrun, vdiskmanager, kape, DumpIt x64/x86, WinPmem x64/x86). Falta `Volcados\RAM\comae\ARM64\DumpIt.exe` (existe, y `:919` lo selecciona en ARM64), `robocopy.exe` (motor de la copia lógica, aunque sea del sistema, su hash/versión se podría registrar), y los scripts que ejecutan y registran la adquisición: `AMBARDFIR.bat`, `forensic_wrapper.ps1`, `launch_noctrlc.ps1`, `hv_savedstate_to_raw.ps1`, `PreAdquisicion-Cifrado.ps1`. El `.bat` solo se hashea en `:15206` para la prueba funcional del hasher y el resultado no se registra.
- Impacto: el expediente no acredita qué versión del propio framework produjo el registro (relevante para ISO/IEC 27041 y para "un perito contrario puede auditarlo", como dice L200).
- Recomendación: añadir `call :TI_ROW_HASH "AMBARDFIR.bat" "%~f0"` y filas equivalentes para los .ps1 y para DumpIt ARM64.

### W-05 - MEDIO - `:ACQ_DUR` registra duración 00:00:00 en toda adquisición que cruza la medianoche **[PRUEBA]**
- Ubicación: `AMBARDFIR.bat:15884-15895`, llamada desde `:ACQ_JOURNAL` L15876.
- Evidencia: `set /a "_d=_ACQ_S1-_ACQ_S0"` / `if !_d! LSS 0 set /a "_d=0"`. `_ACQ_S0/_S1` son segundos desde la medianoche local (`:UTCNOW_SEGS`).
- Prueba: S0=82800 (23:00), S1=3600 (01:00) -> `duracion=00:00:00` (real 2 h).
- Causa raíz: el negativo se recorta a 0 en vez de sumar 86400 (cosa que `:TIMEDIFF` sí hace para `Forensic_Commands.log`).
- Impacto: el diario (`Forensic_Journal.log`, campo `duracion`) y `Forensic_Commands.log` (campo `Duración`) discrepan para la misma adquisición; las imágenes de disco de varias horas cruzan la medianoche con frecuencia.
- Recomendación: `if !_d! LSS 0 set /a "_d+=86400"` y mostrar horas sin truncar a 2 dígitos (L15894 trunca a `~-2`, así que 100 h se verían como 00).
- Verificación: repetir el arnés con S0=82800/S1=3600 (debe dar 02:00:00).

### W-06 - MEDIO - La guarda "destino distinto del origen" existe solo en adquisición de disco **[INSPECCIÓN]**
- Ubicación: `:1658` (único llamador de `ADQ_CHECK_DEST_NOT_SOURCE`); `:932-941` (RAM), `:4661-4668` (KAPE).
- Evidencia: el volcado de RAM, KAPE, Docker, ADB y VM usan `DEFAULT_DEST = Evidencias\<CASO>\<EVID>` (relativo al script, `L222`) sin comparar la unidad destino con la unidad del sistema analizado (`%SystemDrive%`). Un grep de `SystemDrive` da 0 resultados.
- Causa raíz: el criterio de ISO/IEC 27037 7.1.4 se implementó en un solo módulo.
- Impacto: si el framework se ejecuta copiado en el disco del equipo investigado (caso habitual en pruebas y demostraciones), un volcado de RAM de decenas de GB o un triaje KAPE de `C:` hacia `C:\...\Evidencias` sobrescribe espacio no asignado del origen, y el framework no avisa ni lo registra.
- Recomendación: rutina `:WARN_DEST_ON_SYSDRIVE` que compare `!DEST:~0,1!` con `%SystemDrive:~0,1%`, avise, registre con LOG_EVENT y pida confirmación (aviso, no bloqueo: en RAM a veces no hay alternativa).
- Verificación: apuntar el destino a `C:\...` en RAM/KAPE y comprobar el aviso y el asiento en el diario.

### W-07 - MEDIO - Los registros fallan en silencio y no se comprueba que el directorio de logs sea escribible **[INSPECCIÓN]**
- Ubicación: `:15697-15701` (`LOG_INIT`: `mkdir ... >nul 2>&1`), `:15826`/`:15829-15839` (`... 2>nul`), `:15984` (`) >> "!CMD_LOG!" 2>nul`), `:16088`.
- Evidencia: `LOG_INIT` no prueba escritura; LOG_EVENT, LOG_CMD y el inventario descartan el error con `2>nul`.
- Impacto: con el medio de herramientas en solo lectura (USB con protección, ISO montada, unidad de red caída), `Forensic_Commands.log` (registro de comandos de la cadena de custodia) y el inventario no se escriben y nadie lo sabe; el diario por evidencia sí cae en `DEST`, pero queda un expediente incompleto sin aviso.
- Recomendación: en `LOG_INIT`/`CASE_REPO`, escribir y leer de vuelta un archivo de prueba; si falla, mensaje rojo en pantalla y un `_LOG_DEGRADED=1` que se imprima junto a cada comando; mismo patrón que ya se usa en L1694-1703 para el destino.
- Verificación: poner `Logs` en solo lectura y confirmar el aviso.

### W-08 - BAJO - Fidelidad de los registros: `!`, `%` y `^` tecleados por el operador se pierden o se expanden en el diario **[PRUEBA]**
- Ubicación: `:15787` (`set "_le_msg=%~1"`), `:15393-15401` y todos los `call :LOG_EVENT "...!VAR!..."`.
- Prueba: caso `Caso!Zeta!fin 50%PATH:~0,3% a^b (x)` -> el diario escribe `Casofin 50C:\ a^b (x)`.
- Causa raíz: el argumento pasa por la expansión de `call` (porcentajes y `^`) y luego por la retardada de `set "x=%~1"`.
- Impacto: identificadores de caso/evidencia/examinador/rutas con `!` o `%` quedan alterados o truncados en el diario (no en la carpeta); la cadena de custodia no refleja lo tecleado. No hay inyección de comandos: las comillas internas se eliminan antes y el contenido va entre comillas.
- Recomendación: validar caso/evidencia/examinador al capturarlos (rechazar o sustituir `! % ^ & | < >`), o pasar la variable por nombre (`call :LOG_EVENT @VAR`) como ya hace `LOG_CMD` con `@ACQ_CMD_STR`.

### W-09 - BAJO - `:TIMEDIFF` no detecta adquisiciones de más de 24 h: la guarda declarada es código muerto **[PRUEBA]**
- Ubicación: `AMBARDFIR.bat:16345-16348`.
- Evidencia: `if !_diff! lss 0 set /a "_diff+=86400"` y después `if !_diff! lss 0 (... MAS_DE_24H_NO_REPRESENTABLE ...)`. Tras sumar 86400 a un valor en (-86400, 0) nunca vuelve a ser negativo.
- Prueba: 10:00 -> 11:00 del día siguiente = `01:00:00`; 10:00 -> mismo minuto dos días después = `00:00:00`.
- Impacto: el comentario (L16340-16344) afirma que se corrigió ese plegado; no es así. `Inicio`/`Fin` ISO completos siguen en el log, así que el dato es recuperable, pero la duración impresa es falsa y sin marca.
- Recomendación: comparar las fechas (`!_ts:~0,10!` frente a `!_te:~0,10!`) y emitir `MAS_DE_24H_NO_REPRESENTABLE` si difieren en más de un día, o calcular con el número de día juliano que ya tiene `:UTCNOW_BASE`.

### W-10 - BAJO - `:UTCNOW` deriva en múltiplos de 24 h si pasan más de 24 h entre dos llamadas **[INSPECCIÓN]**
- Ubicación: `:15579-15627` (esp. `:15585` y `:15590`).
- Evidencia: solo se vuelve a pedir base cuando `_now < _TSB_LOCAL` (reloj local hacia atrás). Si entre dos llamadas pasa exactamente k*24 h + delta (sesión abierta ~26 h, o adquisición > 24 h sin otros eventos), `_now - _TSB_LOCAL` da solo delta.
- Impacto: marcas UTC del diario con error de 24 h (o múltiplos) en esos casos; no se avisa. También ignora cambios de horario de verano.
- Recomendación: forzar rebase (`set "_TSB_KIND="`) al inicio y al final de cada `:ACQUIRE` (cuesta ~0,2-0,6 s frente a una adquisición), o guardar también el día juliano local con `%DATE%` normalizado.

### W-11 - BAJO - Relanzamiento: rutas con `&` o `^` impiden arrancar y no hay respaldo si OpenConsole falla **[PRUEBA]**
- Ubicación: `launch_noctrlc.ps1:136` (`'cmd.exe /c "' + $Bat + '"'`); `AMBARDFIR.bat:237` (`"!OPENCONSOLE!" cmd /c "%~f0"`) y `:249` (`if not "!errorlevel!"=="99" exit /b`).
- Prueba: con `Process.Start` y línea cruda `/c "<ruta>"`: ruta con `&` o `^` -> rc=1 ("... no se reconoce como un comando"); con `/c ""<ruta>""` -> rc=0 en todos los casos probados (paréntesis, `&`, `^`, normal).
- Impacto: ese `rc=1` no es 99, así que el .bat sale (`exit /b`) sin modo degradado; con OpenConsole, `exit /b` es incondicional aunque OpenConsole no arranque. Ruta con `&` o `^` es poco común pero posible en carpetas de caso.
- Recomendación: `$cmd = 'cmd.exe /c ""' + $Bat + '""'` y `"!OPENCONSOLE!" cmd /c ""%~f0""`; comprobar el código de salida de OpenConsole y, si es no cero, continuar en la misma ventana.

### W-12 - BAJO - Saneado de nombres incompleto y no aplicado a MEM_NAME/IMG_NAME **[PRUEBA parcial]**
- Ubicación: `:4297-4325` (SANITIZE_NAME), `:15759-15779` (SANITIZE_SEG), `:943-947` (MEM_NAME), `:1676-1680` (IMG_NAME).
- Prueba: `".."` y `"CON"` pasan sin cambios por SANITIZE_NAME. SANITIZE_SEG solo neutraliza `\ / :` y espacio; un caso `..` produce `Evidencias\..\..` (`mkdir` existe, `CR_OK`), con lo que `DEFAULT_DEST` y `Logs` quedan fuera de `Evidencias`. MEM_NAME e IMG_NAME solo se limpian de comillas: `..\..\x` se acepta como separador de ruta.
- Impacto: bajo (el operador es quien teclea y es local), pero evidencia y logs pueden acabar en un sitio no previsto.
- Recomendación: rechazar `..`, nombres que terminen en `.` o espacio, nombres reservados (CON, PRN, AUX, NUL, COM1-9, LPT1-9) y aplicar SANITIZE_SEG a IMG_NAME y MEM_NAME.

### W-13 - BAJO - `console_font.ps1` no aplica realmente el tamaño de letra: la asignación a campos de struct anidado se pierde **[PRUEBA]**
- Ubicación: `console_font.ps1:140-142`.
- Evidencia: `$f.dwFontSize = New-Object ConsolaFuente+COORD; $f.dwFontSize.X = [int16]0; $f.dwFontSize.Y = [int16]$px`. En PowerShell, `$f.dwFontSize` devuelve una copia del struct y los campos asignados se pierden.
- Prueba (`prueba_font.ps1`, solo lectura de la consola): tras la secuencia exacta del proyecto `Y=0`; tras construir un `COORD` aparte y reasignarlo completo `Y=22`. En ejecución real la traza dice `aplicado: 22 px` pero la letra sigue en 16 px.
- Impacto: estético; el objetivo "legible en proyector" (comentario L6-14) no se cumple, y la traza afirma algo que no ocurrió.
- Recomendación: `$c = New-Object ConsolaFuente+COORD; $c.X=[int16]0; $c.Y=[int16]$px; $f.dwFontSize = $c`.

### W-14 - BAJO - Elevación y comillas simples: `'%~f0'` y otros `-Command` sin duplicar el apóstrofo; cancelar el UAC cierra la sesión **[PRUEBA parcial]**
- Ubicación: `:155`; `:10458`, `:10462`, `:13683`, `:14247`.
- Evidencia: `powershell -Command "Start-Process -FilePath '%~f0' -ArgumentList '/ELEVADO' -Verb RunAs"`; `exit /b` incondicional en L156.
- Prueba: un literal `'C:\Users\O'Brien\x.bat'` da "Falta la cadena en el terminador". Una ruta con apóstrofo (usuario `O'Brien`, carpeta `Caso d'Ambre`) hace fallar la elevación. En L10458/10462 ese fallo cuenta como "archivo ocupado" (`errorlevel 1`), un falso positivo de bloqueo; en L13683/14247 devuelve vacío en la navegación.
- Impacto: además, si el operador cancela el UAC, la ventana original se cierra (L156) aunque el mensaje anterior prometa "funcionalidad limitada".
- Recomendación: duplicar comillas (`!_x:'=''!`, como ya hace `:TIH_PS` en L16295) o usar `-ArgumentList` con comillas dobles; tras el `Start-Process`, comprobar `%errorlevel%` y continuar degradado si falló.

### W-15 - MEDIO - El menú de targets de KAPE escribe y ejecuta un `.ps1` en `%TEMP%` sin `-NoProfile` **[INSPECCIÓN]**
- Ubicación: `:4571-4588` (y `kape_target.txt` en `%TEMP%`).
- Evidencia: `) > "%TEMP%\kape_menu.ps1"` y `powershell -ExecutionPolicy Bypass -File "%TEMP%\kape_menu.ps1"`. Es la única invocación a PowerShell dentro de un flujo de adquisición sin `-NoProfile` (el otro caso es L155, previo a la elevación).
- Causa raíz: contradice el principio declarado en L200-202 (los scripts "NO se generan en tiempo de ejecucion" para que formen parte del árbol hasheable) y en el resto del framework (`-NoProfile`).
- Impacto: con el framework ya elevado, PowerShell carga `$PROFILE` del equipo analizado (un perfil manipulado se ejecuta como administrador y altera el sistema); además hay una ventana de sustitución del `.ps1` temporal entre su creación y su ejecución, y deja el script/archivo de selección en el TEMP del host.
- Recomendación: añadir `-NoProfile`; mejor aún, convertir el menú en un `.ps1` empaquetado y hasheado en `Sistema\lib\`.
- Verificación: `grep -n "powershell" | grep -v NoProfile` no debe devolver invocaciones de adquisición.

### W-16 - BAJO - La declaración "ESTATICO" no se contrasta con la sonda ni se registra la sonda **[INSPECCIÓN]**
- Ubicación: `:4083-4171`, `:4180-4187`.
- Evidencia: `ADQ_SRC_PROBE_DISK` deduce "N volumen(es) montado(s) con letra: EN USO" y solo lo imprime (`_ass_hint`); si el operador elige `2` (ESTATICA) basta una pulsación para que VERIFY_DC3DD escriba "Copia byte-fiel confirmada" (L2463-2471) aunque el sistema acabe de decir lo contrario. El texto de la sonda no se escribe en el diario.
- Recomendación: si `_ass_mounted` > 0 y se elige 2, pedir confirmación adicional y registrar `_ass_hint` en el asiento ESTADO DEL ORIGEN (L4165).

### W-17 - BAJO - Los scripts de `lib\` llevan C# 3 (`var`) bajo `#Requires -Version 2.0`; compatibilidad PS 2.0 no demostrada **[INSPECCIÓN, hipótesis]**
- Ubicación: `forensic_wrapper.ps1:259,262`; `launch_noctrlc.ps1:104,107`.
- Evidencia: `var si = new STARTUPINFO();`, `var buf = new StringBuilder(...)`. En PowerShell 2.0 (CLR 2.0) `Add-Type -Language CSharp` compila con el compilador C# 2.0, que no admite `var`. No se pudo probar porque PS 2.0 no está en este equipo.
- Impacto: si se confirma, en Windows 7 con PS 2.0 el wrapper y el lanzador salen con 99 y el framework cae al modo degradado (por diseño, sin aislamiento de CTRL+C), contra lo que prometen los comentarios de compatibilidad PS 2.0 (L319-321 del wrapper). No hay pérdida de evidencia.
- Recomendación: sustituir `var` por tipos explícitos (cambio trivial, inocuo en PS 5.1) o usar `-Language CSharpVersion3`; probar en un Windows 7 real.

### W-18 - BAJO - HASH_EVIDENCE da por bueno el informe si UNA línea de hash es válida **[INSPECCIÓN]**
- Ubicación: `:3115-3119`.
- Evidencia: `findstr /r /c:"!_he_lbl1! *: *[0-9a-fA-F]" "!_he_report!"` termina con 0 si cualquier fila lleva hash.
- Impacto: en modo FOLDER con varios archivos, un archivo bloqueado o ilegible con campo vacío pasa inadvertido: el diario dice "Hash calculado" sin garantizar que cubre todos.
- Recomendación: contar filas `Filename` y filas con hash (`find /c`) y exigir igualdad, o declarar los archivos sin hash.

### W-19 - BAJO - Compatibilidad PS 2.0 de scripts de `Utilidades\` (fallo seguro, pero silencioso) **[INSPECCIÓN]**
- `Listar-DiscosVM.ps1:526,584`: `Get-Content ... -Raw` (PS 3.0+); dentro de `try { } catch { }` -> en PS 2.0 el XML de VirtualBox no se lee y no se avisa.
- `PreAdquisicion-Cifrado.ps1:231,392`: `Get-CimInstance` (PS 3.0+) bajo `-ErrorAction Stop`; en PS 2.0 cae al camino `NO_DETERMINADO` (correcto y declarado), pero sin alternativa `Get-WmiObject` que sí existe en 2.0.
- Los dos pasan el parser sin errores. Recomendación: usar `Get-WmiObject` como respaldo y `[IO.File]::ReadAllText` en lugar de `-Raw`.

### W-20 - INFORMATIVO - 13 saltos de línea LF sueltos en el interior de `:LOG_EVENT` **[PRUEBA]**
- Ubicación: líneas 15787-15799 (CRLF 16 340, LF solo 13). Es el único tramo con LF; no contiene etiquetas.
- Prueba: ejecutando esas líneas con sus bytes originales, `LOG_EVENT` funciona (formato de línea y de bloque correctos). Es un defecto de higiene (probable edición con otra herramienta) que además cambia el hash del `.bat`; el riesgo clásico (etiquetas partidas en el límite de 512 bytes) no aplica aquí porque ninguna etiqueta está en ese tramo.
- Recomendación: normalizar a CRLF.

### W-21 - INFORMATIVO - Residuos en el árbol de herramientas
- `Sistema\herramientas\Hashes\HashMyFiles\hashmyfiles-x64\resultado.txt` (salida de prueba de HashMyFiles) y `HashMyFiles.cfg` (19/06/2026, contiene `SelectFolderPath=C:\Users\<usuario>\Downloads\Elementos de evidencia (1)`, una ruta personal).
- Impacto: ruido en un árbol que se declara "hasheable y auditable" (el `.cfg` lo reescribe HashMyFiles al usarse como GUI) y fuga de un nombre de usuario en la entrega. Recomendación: retirar ambos y entregar un `.cfg` neutro.

### W-22 - INFORMATIVO - Otros detalles menores
- `:2938`: el prompt de `HASH_EVIDENCE` está solo en español (el resto es bilingüe); `ASK_HASH_ALGO` sí es bilingüe.
- `:15054-15056`: `WIN_NAME` etiqueta como "Windows 10/11" también a Windows Server (2016/2019/2022/2025) por el número de build.
- `:4672`: respaldo de `KAPE_DATE` con `%DATE:~-4%%DATE:~3,2%%DATE:~0,2%` depende del formato regional (solo se usa si falla PowerShell).
- `:285-309` de `MENU_WRITEBLOCK`: no hay guarda contra poner en solo lectura el disco del sistema o el del destino de la sesión; la relectura de `IsReadOnly` acredita el atributo, no que un volumen ya montado deje de aceptar escrituras (la limitación sí se declara, L709-714).
- La etiqueta `:HE_DO` (L2994) no tiene referencias, pero es un punto de caída legítimo; no es código muerto.

---

## 4. Lo que está bien implementado (verificado)

1. **Cadena de ejecución externa robusta**: comando escrito a un archivo temporal con nombre GUID, leído con `set /p` (preserva `!`, `^`, `;`), pasado al wrapper con la página de códigos REAL (`CP_ACTIVE`), registro en `Forensic_Commands.log` con versión, código real, inicio/fin y estado. Verificado con ejecución real: contrato 0/1/2, `.rc` con el código real (7 -> exit 1), cmdfile borrado.
2. **Wrapper CTRL+C**: aísla con CREATE_NEW_PROCESS_GROUP, limpia el flag heredado de "ignorar CTRL+C", suspende/mata el ÁRBOL completo (nieto incluido), con `try/catch` que reanuda ante fallo del diálogo (opción segura en DFIR), exit 99 limpio si no compila y degradación explícita a `ACQUIRE_NO_PS` con asiento en el diario.
3. **Honestidad de los mensajes forenses**: la relectura de `IsReadOnly` tras Set-Disk (L699-729), la distinción entre transferencia íntegra y copia byte-fiel según el origen sea vivo/estático y según haya sectores sustituidos por ceros (`VERIFY_DC3DD`), la lectura del log de ewfacquire (`EWF_POSTLOG`), la comprobación de completitud por tamaño (`CHECK_ADQ_COMPLETENESS`, sin sumas de 32 bits) y la declaración de que la carga del driver de RAM modifica el sistema.
4. **Hash**: un único motor propio (HashMyFiles) sin recurrir a certutil, prueba funcional en el arranque, validación de forma (longitud y alfabeto) y decisión SHA-256 por defecto. `LEN`, `ES_HEX`, `IS_SHA256` probadas con casos límite: todas correctas, sin procesos.
5. **Control de flujo**: 540 etiquetas sin duplicados ni destinos rotos; `setlocal/endlocal` balanceados; sin uso de `%errorlevel%`; `exit /b 0` explícito donde un 99 heredado sería perjudicial; guarda anti-bucle de entrada agotada (25 lecturas vacías).
6. **Compatibilidad con Windows 11 24H2+**: todos los `wmic` tras `HAS_WMIC` con alternativa CIM/WMI por versión de PowerShell; versión de PowerShell y Secure Boot leídos del registro; ANSI por build 10586+.
7. **Destino**: `VALIDATE_DEST_DIR` exige ruta absoluta y que exista la unidad/recurso (incluida la raíz del UNC), avisa de rutas > 200 caracteres; `ADQ_CHECK_DEST_NOT_SOURCE` BLOQUEA destino en el mismo disco (resuelve el disco físico con Get-Partition y pide confirmación expresa cuando no puede).
8. **Medición de rendimiento documentada** y soluciones sin `goto` por carácter (`HDRLEN`, `SANITIZE_NAME`) verificadas funcionalmente.
9. **Sintaxis**: 9/9 scripts PowerShell sin errores de parser; `hv_savedstate_to_raw.ps1` con códigos de salida por causa, validación previa de rutas, sonda con FILE_SHARE_WRITE y declaración explícita del supuesto de memoria contigua.

---

## 5. Compatibilidad PowerShell 2.0 (Win7) - por inspección

| Archivo | Resultado |
|---|---|
| forensic_wrapper.ps1 | Sin `[ordered]`, `-in`, `::new()`, clases, `-Raw`, `ConvertFrom-Json`, `Get-CimInstance`, `IsNullOrWhiteSpace` (comentado como evitado). Riesgo: `var` en el C# embebido (W-17). |
| launch_noctrlc.ps1 | Igual; mismo riesgo de `var` (W-17). |
| console_font.ps1 | Sin construcciones de PS 3+; el defecto es de comportamiento (W-13), no de versión. |
| hv_savedstate_to_raw.ps1 | Evita `$PSScriptRoot` y `Is64BitProcess`. `HashAlgorithm.Dispose()` es público solo desde .NET 4, pero el script exige Windows 10 x64, así que no es un caso real. |
| Listar-DiscosVM.ps1 | `Get-Content -Raw` (L526, L584): PS 3.0+ (W-19). |
| PreAdquisicion-Cifrado.ps1 | `Get-CimInstance` (L231, L392): PS 3.0+, con degradación a "NO_DETERMINADO" (W-19). |
| AMBARDFIR.bat (PowerShell embebido) | `Get-CimInstance` solo si PS_VER>=3 (si no, `Get-WmiObject`); `Get-Disk/Set-Disk/Get-Partition` requieren Windows 8+ y están protegidos por sonda (L612) o por `ADQ_DVS_UNKNOWN`; `Get-FileHash` con respaldo a .NET. |

---

## 6. Notas de método y limitaciones

- No se ejecutó `AMBARDFIR.bat` ni ninguna herramienta de adquisición, no se tocaron discos ni se pidió elevación. Los arneses (`harness_*.bat`) contienen copias literales de rutinas del .bat y se ejecutaron desde el scratchpad.
- Accidente de método: en el primer arnés, un `echo ... -> duracion=...` redirigió a un archivo `duracion` en el directorio actual (la raíz del proyecto). Se borró inmediatamente y se comprobó que ningún archivo del proyecto tiene fecha de modificación reciente.
- No verificado por ejecución (por restricciones de seguridad): comportamiento de DumpIt, WinPmem, dc3dd, ewfacquire ante archivo existente (W-01); PowerShell 2.0 (W-17, W-19); efectos reales del cambio de huso/horario de verano en `UTCNOW` (W-10).
- Se descartaron como falsos positivos: `argument` y `that` (texto de `echo`), `he_do` (caída de flujo), `%var%` dentro de bloques que son variables de entorno del sistema, `if errorlevel` tras comandos que no lo reinician, `exit /b` sin código (los críticos ya llevan 0), y los `echo` con paréntesis (escapados). La rama `ASK_HASH_ALGO` y `CHECK_ADQ` se llegan por rutas válidas.
