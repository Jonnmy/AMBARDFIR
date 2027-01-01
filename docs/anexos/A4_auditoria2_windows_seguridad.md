> **Qué es esto:** el informe de la segunda auditoría, en la parte de Windows y seguridad. Revisó los arreglos de una versión intermedia de la v3.1.
>
> **Quién lo escribió:** Claude, de Anthropic, el 15/11/2026, con Claude Code y dentro del propio proyecto. No es una auditoría independiente, aunque el título diga «independiente».
>
> **Términos del texto:** «scratchpad» es la carpeta temporal de la revisión, y `Grep` y `Read`, las herramientas de Claude Code para buscar en los archivos y leerlos.
>
> Se conserva como se escribió, porque es el registro original de la revisión y los códigos de hallazgo del repositorio remiten a él. Los números de línea son los del código de aquel momento, así que no coinciden con la versión actual. Las rutas, el nombre del equipo y los usuarios están anonimizados. Lo que se arregló de aquí está resumido en [INFORME_AUDITORIA.md](../INFORME_AUDITORIA.md).

# AMBARDFIR v3.1 - Segunda auditoria independiente (Windows: desarrollo Batch/PowerShell y seguridad/QA)

Alcance: solo lectura sobre el proyecto. Arneses y datos en `scratchpad\sa2_mios\` y `scratchpad\sa2_pruebas\`. No se ejecuto ninguna herramienta de adquisicion, no se pidio elevacion, no hay docker, adb ni PowerShell 2.0 en este equipo (Windows 11, PowerShell 5.1).
Numeros de linea: los de `Grep`/`Read` sobre el AMBARDFIR.bat corregido (16 677 lineas). Ojo: `fc.exe` numera distinto (el diff cita 17 397 donde el archivo tiene 15 951).

## 0. Resultado en una frase
17 de las correcciones se confirman. Hay **1 regresion seria introducida por la correccion W-11** (el framework deja de arrancar si la ruta de instalacion contiene parentesis; con `&` o `^` el relanzamiento sale en silencio), **2 correcciones incompletas relevantes** (S-02 en el modulo de memoria de VMware, W-07/W-04 parciales) y varios defectos menores del sellado (F-01). Las 21 pruebas existentes pasan, pero dos de ellas no miden lo que dicen (F-17 es una tautologia, P-04 es una lista negra fija) y ninguna cubre la ruta de relanzamiento donde esta la regresion.

## 1. Pruebas existentes (ejecutadas)
- `Test-Estatico.ps1`: P-01 a P-04 APROBADAS (7 scripts sin errores de sintaxis; 549 etiquetas, 0 duplicadas, 0 destinos inexistentes; 0 LF sueltos; "0 interpolaciones sin escapar").
- `Test-Funcional.ps1 -OutDir sa2_pruebas`: F-01 a F-17 APROBADAS (tardo menos de 2 min, no 5).
- Validez (ver R-15): F-09 si es valida (hice el control: con el .bat ORIGINAL y los mismos `chcp.bat`/`reg.bat` plantados el marcador SE crea; con el corregido no). F-08, F-11, F-12, F-13, F-15, F-16 son validas para lo que prueban. **F-17 es una tautologia** (compara el hash con otro hash calculado en ese instante, nunca con el del inicio). **P-04 solo busca 8 cadenas fijas** y por eso da 0 con `'!vm_dir!'` presente (R-02). **F-01..F-10 fijan `FORENSIC_READY=1`**: el `.bat` salta con `goto AFTER_RELAUNCH` antes del bloque de relanzamiento, que nunca se ejecuta ni se analiza; por eso la regresion R-01 pasa desapercibida.

## 2. Verificacion de las correcciones

| ID | Estado | Evidencia |
|---|---|---|
| W-01 RAM | VERIFICADA | `:CONFIG_VOLCADO_NAME` (989-1024) rechaza `.raw`, `.bin`, `.json` previos; F-16; el nombre por defecto pasa a ser unico con marca de tiempo. |
| W-01 disco / copia logica | VERIFICADA | Extraje los bloques literales (1804-1813 y 1463-1473) a un arnes: carpeta con contenido -> rechazo; carpeta vacia -> acepta; nombres con `(2)`, `&`, `^`, `'` rechazados sin romper el parser. La rama `_robocopy.log` solo se verifico por lectura. Residuo: MEM_NAME/IMG_NAME/LOG_NAME siguen sin pasar por saneado (ver W-12). |
| F-04 | VERIFICADA (lectura) | `/R:1 /W:1` en las dos lineas de robocopy (1555, 1562); `:ADQ_LOG_PARTIAL` (1587-1607) crea testigo `_COPIA_PARCIAL.txt`, hashea lo copiado como `_PARCIAL_hashes.txt` y no renombra. Sin prueba funcional (requiere robocopy con archivo bloqueado). |
| F-03 / W-06 | VERIFICADA | `:WARN_DEST_SAME_VOLUME` (4412-4441): F-15 (N rechaza, S acepta, otro volumen y UNC no molestan), registra la decision. Se llama en RAM (975), copia logica (1441) y KAPE (4851). Es advertencia con confirmacion, no bloqueo (decision declarada). `_WDS_OK` se reinicia a 1 en cada entrada: no se pisa entre modulos. Los modulos de VM siguen sin la guarda. |
| W-15 / S-14 (KAPE) | VERIFICADA | `kape_menu_<GUID>.ps1` y `kape_target_<GUID>.txt` (4725-4727), `-NoProfile`, la seleccion vuelve por `$args[0]`. Sigue siendo un .ps1 generado en ejecucion (no empaquetado ni hasheado, ver R-11). |
| S-14 (cmd.exe absoluto) | VERIFICADA (lectura) | `forensic_wrapper.ps1:342-344` y `launch_noctrlc.ps1:140-142`; `CreateProcessW(null, ...)` con la ruta entre comillas como primer token: correcto. No ejecutado el lanzador. |
| S-01 | VERIFICADA | `AMB_PROBE_PATH` en 10646/10651 (dentro de `setlocal`, no se filtra); F-11 con payload `x'+(New-Item ...)+'` no ejecuta nada y la sonda devuelve PROBED=1. Limite: un nombre con `!` pierde el `!` al expandir `%%~fE` con expansion retardada activa (la sonda falla "ocupado"; solo falso positivo). |
| S-02 | **INCOMPLETA** | Hyper-V consolidacion (12638-12646) y navegacion Docker/ADB (13886, 14457) corregidas. Quedan: `echo $dir = '!vm_dir!'` (**7892**, memoria VMware, ruta del VMX sin duplicar `'`) y `:173` (`Start-Process -FilePath '%~f0'`, elevacion). Ver R-02. |
| S-20 (docker) | VERIFICADA | Con un `docker.exe` falso que imprime su argv: `-w "/var/it's a dir/"` llega como un unico argumento; `sh -c "test -d \"$AMB_P\""` llega como `test -d "$AMB_P"` y `AMB_P` con `'`, `$()`, `;` llega intacta al entorno. Semantica real de Docker (no ejecutada, sin docker): `-e VAR` sin valor toma el valor del entorno del cliente (la CLI lo resuelve en `ValidateEnv`, mismo camino que `docker run`), `-w` exige ruta absoluta existente (si no existe falla, no la crea: el listado sale vacio como antes). Requiere API >= 1.35 (Docker 17.12). |
| S-21 (adb) | VERIFICADA | `set "_adbq=!adb_nav_path:'='\''!"` sustituye correctamente (`O'\''Brien`; probado con `;`, `$()`, espacios). `adb.exe` recibe un unico argumento `'...'`. El cliente adb une los argumentos con espacios SIN escapar (como ssh), asi que el shell del dispositivo (v1 con `sh -c`, v2 igual) ve la cadena entre comillas simples; `'\''` es POSIX y lo entienden mksh/toybox. No ejecutado (sin dispositivo). El codigo de salida de `test -d` sigue exigiendo shell v2 (Android 7+), como antes. |
| W-02 | VERIFICADA | Control valido (F-09 + mi control con el original). Efecto secundario: R-12. |
| S-03 | VERIFICADA | F-08: ruta con `!` -> mensaje claro y rc=1 sin crear `Logs`. Rutas con `&` y `^` no dan falso positivo. |
| **W-11** | **REGRESION** | `"!OPENCONSOLE!" cmd /c ""%~f0""` (263) esta dentro de un bloque `( )`: las comillas dobles se compensan y la ruta queda SIN comillas para el analizador del propio .bat. Medido: ruta con `(1)` -> `No se esperaba \Windows\AMBARDFIR.bat"" en este momento`, rc=255, el framework NO arranca (el original arranca bien); con `&` se parte la linea y OpenConsole recibe la ruta truncada; con `^` se pierde el caracter. Ocurre aunque no exista OpenConsole (el bloque se analiza igual). El lanzador `.ps1` esta bien (sin analizador intermedio). Ver R-01. |
| W-17 | VERIFICADA (lectura) | Sin `var` ni otras construcciones C# 3 en los 3 bloques `Add-Type` (busqueda de `var`, `=>`, `{ get; }`, `?.`, `$"`, inicializadores). No ejecutable aqui (sin PS 2.0). |
| W-10 | VERIFICADA | Arnes con la rutina literal: base envejecida 1 dia + `_TSB_DATE` distinta -> la marca sale con la hora UTC real (se re-pide base). Depende de que `%DATE%` cambie (cambio de huso u horario de verano sin cambio de fecha sigue sin detectarse; ya era asi). |
| W-05 | VERIFICADA | F-13 (23:00->01:00 = 02:00:00). Mantiene el supuesto "menos de 24 h" para `:ACQ_DUR` (R-13). |
| W-09 | VERIFICADA | F-12 y mi prueba A: 25 h = 25:00:00, 48 h = 48:00:00, fin de mes, bisiesto, fin de ano, orden inverso = N/D, octal 08/09; formato `%TIME%` sin fecha (23:00->01:00 = 02:00:00; basura -> N/D). `goto TD_NODATE/TD_FORMAT` dentro de la subrutina con `setlocal` funciona. |
| S-07 / W-12 (SANITIZE_SEG) | VERIFICADA | F-14: `..`, `...` -> SIN_DATO; CON, NUL -> `_CON`, `_NUL` (en MAYUSCULAS: cambia el caso del original; F-14 no lo ve porque `-match` ignora mayusculas). |
| W-12 (MEM_NAME / IMG_NAME / LOG_NAME) | INCOMPLETA | No pasan por `:SANITIZE_SEG`: `..\..\x` o `CON` se aceptan como nombre (ahora al menos no sobrescriben). |
| W-07 | INCOMPLETA | `:LOG_INIT` (15921-15938): probado con ACL de denegacion en `Logs`: muestra el aviso y espera tecla (sale ademas una linea cruda "Acceso denegado."). Pero se ejecuta ANTES de `:CASE_REPO` (15596 vs 15627), que cambia `LOG_DIR` a `Evidencias\<caso>\Logs`; esa carpeta, y el `Forensic_Journal.log` del `DEST` elegido por el operador, nunca se prueban. R-14. |
| W-03 | VERIFICADA con reservas | `:TOOL_INVENTORY_ONCE` se llama antes de la primera ejecucion en `:ACQUIRE` (15107) y `:ACQUIRE_NO_PS`; nombre `Herramientas_SHA256_<fecha>.txt` por sesion, referenciado por `TI_FILE`. Reservas: modulos que lanzan herramientas SIN `:ACQUIRE` (VBoxManage, vmrun, qemu-img directo...) siguen ejecutandose antes; sin PowerShell ni WMIC el nombre sale invalido (R-10); si `LOG_DIR` no existiera, `TI_DONE=1` y `TI_FILE` vacio sin reintento. |
| W-04 | INCOMPLETA | Inventaria .bat, wrapper, launcher, `journal_seal.ps1`, `hv_savedstate_to_raw.ps1`, PreAdquisicion y Listar-DiscosVM. Faltan `console_font.ps1` (se ejecuta al arrancar, 109), `Verificar-Sellos.bat` y todos los .ps1 que el orquestador GENERA en ejecucion (menu KAPE, consolidacion Hyper-V, `forensic_mem_modified_*.ps1` de VMware, `HV_PS`...). El hash se toma una vez, en la primera adquisicion. R-11. |
| F-01 | VERIFICADA con reservas | F-02..F-07 y mis pruebas: detecta modificar 1 byte sellado, quitar/editar/reordenar un sello intermedio, truncar o borrar un registro sellado; anexar despues NO invalida; `-Remap` funciona. Reservas R-03 a R-08. Declarado (y confirmado): quitar el ULTIMO sello, o borrar `Forensic_Seals.jsonl` y volver a sellar un diario manipulado, da "CORRECTO"; solo lo cubre el anclaje externo del hash. |
| S-09 | INCOMPLETA | `-Encoding UTF8` en PS 2.0/5.1 escribe BOM: el `.raw.sha256` empieza por `EF BB BF` y `sha256sum -c` lo rechaza. R-09. (El BOM anadido al propio .ps1 es correcto.) |
| Version 3.1 | VERIFICADA | `SCRIPT_VERSION=3.1`, titulos, `title`; solo queda "v3.0" en un comentario (15929). |
| LF sueltos (W-20) | VERIFICADA (efecto colateral) | 0 LF sueltos en el .bat corregido (el original tenia 13). |

## 3. Comprobaciones especificas pedidas
1. **Errores de cmd.exe.** Probados con arneses sobre las lineas literales:
   - `set "_adbq=!x:'='\''!"` es correcta (ver S-21). `docker exec -e AMB_P ... sh -c "test -d \"$AMB_P\""`: cmd ve las comillas equilibradas y `$AMB_P` fuera de ellas sin caracteres especiales; docker recibe el argv esperado.
   - `if exist "X" del "X" & exit /b` (LOG_INIT 15931): el `&` queda dentro del `if`; correcto.
   - Parentesis dentro de bloques: los `echo` nuevos (PARCIAL, ya-existe, WARN) usan `^( ^)` o van fuera de bloque o dentro de comillas; sin errores (arnes W-01). **La unica rotura es la linea 263 (R-01).**
   - `goto` a etiquetas dentro de TIMEDIFF: correcto.
   - Variables: `_WDS_OK` se reinicia al entrar; `_adbq` se asigna antes de cada uso; `AMB_PROBE_PATH` vive en un `setlocal`; `AMB_SEAL_FILES` se vacia tras sellar; **`AMB_P` y `AMB_NAV_PATH` no se limpian** y viajan como entorno a todos los procesos posteriores (R-16, informativo); `TI_FILE` se reutiliza durante la sesion (`TI_DONE` se pone a vacio al arrancar).
   - `errorlevel` leido tras `set`/`rem`: en los bloques nuevos (docker, adb, ACQUIRE) el `set` va ANTES del programa; `:ACQUIRE` devuelve `exit /b !ACQ_EL!` tras `JOURNAL_SEAL`, que no lo pisa. Sin hallazgos.
2. **docker / adb**: ver filas S-20 y S-21.
3. **journal_seal.ps1**: ver secciones 2 y 4.
4. **Pruebas**: seccion 1 y R-15.
5. **Pendientes de la primera auditoria**: seccion 5.

## 4. Pruebas propias sobre journal_seal.ps1 (datos sinteticos)
| Caso | Resultado |
|---|---|
| Ultima linea corrupta y Seal | `throw`, rc=1: NO encadena (T1a). Verify marca "formato no reconocido" rc=1. Tras eso todo sello posterior falla para siempre (R-04). |
| Archivo de sellos inexistente / vacio | Verify rc=2 "SIN SELLOS"; Seal arranca en seq 1 con cadena nueva (correcto). |
| Linea en blanco intercalada | Se ignora (rc=0). Linea de solo espacios: "formato no reconocido" (rc=1). |
| Ruta con `\u0041` literal o `\ubeef` | **Falso AVISO "no se encuentra"**: `ConvertFrom-JsonString` quita `\"` y decodifica `\uXXXX` antes de resolver `\\`, y convierte `\\u0041` en `\A` (R-05). |
| `-Remap`/`-LogDir` con barra final via `Verificar-Sellos.bat` | **Excepcion no controlada** (`Test-Path: Caracteres no validos`): la comilla de cierre queda escapada por la barra. El ejemplo documentado `"E:\=F:\"` falla (R-06). Sin barra final funciona. |
| 4 sellos simultaneos | Los 4 terminan rc=0 y anaden linea, pero todos con el mismo `prev`: Verify da 3 FALLO de encadenado (R-07). No se pierde dato; se pierde la cadena lineal. |
| Quitar el ultimo sello / borrar el archivo y resellar | Verify "CORRECTO" (limitacion declarada). |
| Archivo sellado truncado / borrado | Detectado (FALLO / AVISO, rc=1). |
| Razon con comillas, barra invertida, tabulador | Se escapa y verifica bien. |
| Culturas th-TH, fi-FI, ar-SA | El campo `utc` sale `2569-11-15T13:25:54Z`, `...13.25.54Z`, `1448-06-05...` (R-08). |
| PS 2.0 | No ejecutable aqui. Por lectura: `[regex]::Replace` con scriptblock, `HashAlgorithm.Clear()`, `AppendAllText(..., Encoding)`, `-split`, `New-Object byte[]` existen en PS 2.0/.NET 2.0; sin `ReadToEnd`. Riesgo bajo, no demostrado. |

## 5. Correcciones de la primera auditoria NO aplicadas (confirmadas pendientes)
El diff no toca: S-04 (POST de originales en flujos de un solo disco), S-05 (salidas parciales con nombre de imagen completa), S-06 (espacio libre en VM), S-08/W-08 (fidelidad de `!`/`%`/`^` en el diario), S-10 y S-11 (QEMU: destino = carpeta origen, `-U` sin sonda), S-12 (terceros sin firma), W-13 (`console_font.ps1`), W-14 (`:173` elevacion con apostrofo; cancelar UAC cierra la sesion), W-16 (declaracion ESTATICO sin contrastar), W-18 (`HASH_EVIDENCE` da por bueno el informe con UNA linea valida, 3246), W-19 (PS 2.0 en `Utilidades\`: `Get-Content -Raw`, `Get-CimInstance`).
Prioridad sugerida: (1) **W-14/`:173`**, trivial y de la misma familia que R-01/R-02; (2) **W-18**, porque afirma "hash calculado" sin garantizar que cubre todos los archivos (afecta a la integridad declarada); (3) **S-05 y S-04**, evidencia parcial con aspecto de completa y falta de prueba de que el origen no cambio. El resto puede esperar.

## 6. Hallazgos nuevos

| ID | Sev. | Archivo:linea | Hallazgo | Recomendacion |
|---|---|---|---|---|
| R-01 | ALTO (regresion) | AMBARDFIR.bat:263 (bloque 258-265) | La correccion W-11 (`cmd /c ""%~f0""`) rompe el arranque con rutas con `(`/`)` (rc=255, "No se esperaba ... en este momento"), parte la linea con `&` y pierde `^`. Reproducido en sandbox sin OpenConsole y con un OpenConsole falso. El original arrancaba bien con `(1)`. Afecta a copias tipo `AMBARDFIR (1)` o `Program Files (x86)`. | `"!OPENCONSOLE!" cmd /c ""!SCRIPT_SELF!""` (SCRIPT_SELF ya existe, linea 239; el `!` ya se rechazo antes). Validado: las 6 rutas de prueba (espacio, `()`, `&`, `^`, `'`, `%`) llegan completas. Anadir a Test-Funcional un caso SIN `FORENSIC_READY` con esas rutas. |
| R-02 | MEDIO | AMBARDFIR.bat:7892 (y :173) | S-02 incompleta: `echo $dir = '!vm_dir!'` incrusta la ruta del VMX en un literal PowerShell sin duplicar `'` (rompe con `O'Brien`; con un nombre preparado ejecuta codigo en el equipo del examinador). `:173` igual. P-04 no lo detecta porque solo busca 8 variables fijas. | `set "_vmwm_dir_q=!vm_dir:'=''!"` (o pasar por entorno como en S-01). Sustituir P-04 por un barrido generico `'!\w+!'` que excluya los sufijos `_PS`/`_q_`. |
| R-03 | MEDIO | AMBARDFIR.bat:15958-15964, 15163 | Los sellos solo incluyen el diario de evidencia del `DEST` vigente en ese instante y se emiten tras `:ACQUIRE`, ANTES de las entradas de hash y "completada". Los diarios de adquisiciones anteriores (otros `DEST`) y esa cola nunca se sellan si el siguiente sello llega con otro `DEST` o con `DEST` vacio (varios modulos hacen `set "DEST="`). Tampoco entran `_hashes.txt` ni los `.log` de las herramientas. Cerrar la ventana no emite sello. | Acumular en una variable de sesion todas las rutas de `Forensic_Journal.log` y `_hashes.txt` usadas y pasarlas en cada sello; emitir sello tambien al volver al menu tras el hash. |
| R-04 | BAJO | journal_seal.ps1:126; AMBARDFIR.bat:15951, 15968-15970 | Una linea final danada (corte de energia a mitad de escritura) hace que TODO sello posterior falle; el motivo se pierde (`2^>nul`) y solo queda una linea "ERROR" en el diario, nada en pantalla. Si falta `journal_seal.ps1` la salida es silenciosa. Un archivo ilegible aborta el sello entero en vez de registrarse como incidencia. | Aviso visible; ante cola danada, abrir un tramo nuevo (`"prev":"BROKEN:<hash>"`) y registrarlo; capturar errores por archivo (`"error":"..."`). |
| R-05 | BAJO | journal_seal.ps1:103-107 | `ConvertFrom-JsonString` aplica las sustituciones en orden equivocado (`\"`, luego `\uXXXX`, luego `\\`): `C:\x\u0041y` se verifica como `C:\x\Ay` (falso AVISO). | Una sola pasada: `[regex]::Replace($s, '\\(["\\]\|u[0-9a-fA-F]{4})', evaluador)`. |
| R-06 | BAJO | Verificar-Sellos.bat:3-4, 13-14 | Con barra final en `-LogDir` o `-Remap` PowerShell recibe la comilla escapada y falla con excepcion. El ejemplo del propio encabezado (`"E:\=F:\"`) no funciona. | Quitar la barra final en el .bat antes de llamar, o admitir `"` residual en el .ps1; corregir el ejemplo. |
| R-07 | BAJO | journal_seal.ps1:120-159 | Sin exclusion mutua: dos instancias (o dos sesiones sobre el mismo caso) escriben sellos con el mismo `prev` y la cadena queda bifurcada (reproducido con 4). | `System.Threading.Mutex` con nombre derivado de la ruta del archivo de sellos, o abrir el .jsonl con `FileShare.None` durante leer-ultimo-y-anexar. |
| R-08 | BAJO | journal_seal.ps1:146 (y AMBARDFIR.bat:15887) | Marca `utc` dependiente de la cultura: en th-TH sale ano 2569, en fi-FI usa `.`, en ar-SA calendario Hijri. `:UTCNOW_BASE` tiene el mismo patron y alimenta todas las marcas. | `ToString(..., [Globalization.CultureInfo]::InvariantCulture)`. |
| R-09 | BAJO | hv_savedstate_to_raw.ps1:441 | `Set-Content -Encoding UTF8` escribe BOM; el `.raw.sha256` no es valido para `sha256sum -c`. | `[IO.File]::WriteAllText($ruta, $txt, (New-Object Text.UTF8Encoding $false))`. |
| R-10 | BAJO | AMBARDFIR.bat:15853-15863, 16376-16378, 998-999, 1786 | Sin PowerShell ni WMIC, `:UTCNOW ... COMPACT` devuelve `dom15/11/2026_9:28:13.86_HORALOCAL_SIN_ZONA` (barras y dos puntos): nombre de inventario, de volcado por defecto y de imagen invalidos. | En la rama CRUDO con `COMPACT`, eliminar `/ : . ,` y espacios. |
| R-11 | BAJO | AMBARDFIR.bat:16439-16451 | W-04 parcial: no se inventarian `console_font.ps1`, `Verificar-Sellos.bat` ni los .ps1 generados en ejecucion (menu KAPE, consolidacion Hyper-V, sonda de memoria VMware). | Anadir los estaticos; para los generados, registrar su SHA-256 justo antes de ejecutarlos. |
| R-12 | BAJO | AMBARDFIR.bat:11 | `set NoDefaultCurrentDirectoryInExePath=1` va ANTES de `setlocal`: al terminar queda definida en la consola del operador si lanzo el .bat desde un `cmd` interactivo (reproducido: `NoDefault=1` tras salir). | Moverla a despues de `setlocal` (la proteccion sigue valiendo para todo el script y sus hijos). |
| R-13 | BAJO | AMBARDFIR.bat:16165-16179 | `:ACQ_DUR` mantiene el supuesto de menos de 24 h sin avisar, mientras `:TIMEDIFF` ya calcula bien con fechas ISO. | Reutilizar `:TIMEDIFF` con `_ACQ_TS_START/_END`. |
| R-14 | BAJO | AMBARDFIR.bat:15596 vs 15627 | La prueba de escritura de W-07 se hace sobre el `Logs` inicial; `LOG_DIR` pasa luego a `Evidencias\<caso>\Logs` y el diario va al `DEST` del operador: ninguno se prueba. | Repetir la prueba tras `:CASE_REPO` y al fijar cada `DEST`. |
| R-15 | BAJO | Pruebas\Test-Funcional.ps1:90, 251, 137-147; Test-Estatico.ps1:58 | F-17 es tautologia (nunca compara con el hash inicial); P-04 lista negra fija; todas las pruebas con `FORENSIC_READY=1` evitan el relanzamiento; F-07 corre con mojibake (el .ps1 va en UTF-8 sin BOM, "n con tilde" llega como `Ã±`); F-14 no distingue mayusculas. Sin pruebas para: IMG/LOG rechazo (solo RAM), `:ADQ_LOG_PARTIAL`, docker/adb, `:LOG_INIT`, KAPE, ni casos limite del sellado (cola danada, barra final, `\u`). | Guardar el hash inicial en F-17; guardar los .ps1 con BOM; anadir los casos de este informe (rutas con `()&^'` sin `FORENSIC_READY`, argv de docker/adb con exe falso, `icacls` deny en `Logs`). |
| R-16 | INFO | AMBARDFIR.bat:13867, 13886, 14457 | `AMB_P` y `AMB_NAV_PATH` quedan en el entorno y los heredan DumpIt, ewfacquire, etc. Inocuo, pero ensucia el entorno de las herramientas de adquisicion. | Vaciarlas tras usarlas. |

## 7. Lo bien resuelto
Sonda de quiescencia (S-01), navegacion Docker/ADB (S-20/S-21), W-09 (calculo con dia juliano) y W-10, proteccion contra sobrescritura, advertencia de mismo volumen y la cadena de sellos (detecta todas las manipulaciones de lo ya sellado) funcionan como se describe. El control de F-09 confirma que W-02 cierra un secuestro real.

## 8. Limites
Sin PowerShell 2.0, Windows 7, docker, adb, VMware ni Hyper-V: S-20/S-21 y W-17 se verificaron por argv y por lectura, no contra el servicio real. F-04 no se ejecuto con robocopy real. No se probo OpenConsole real (solo un ejecutable falso y `cmd`).
