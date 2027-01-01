# Auditoría del código (v3.0 a v3.1.5)

Resumen de lo que encontraron las revisiones del código y cómo se arregló. Todas se hicieron dentro
del propio proyecto: no son una auditoría independiente. La primera, sobre la v3.0, se
dividió en tres áreas: Windows, forense y seguridad. La segunda y la tercera repasaron los arreglos.
Las pruebas están en [INFORME_PRUEBAS.md](INFORME_PRUEBAS.md) y lo que queda pendiente, en
[LIMITACIONES.md](LIMITACIONES.md).

Los seis informes originales (A1 a A6), con la evidencia y el impacto de cada hallazgo, ya no están en la rama
principal. Siguen en la etiqueta v3.1.6, en
[docs/anexos](https://github.com/Jonnmy/AMBARDFIR/tree/v3.1.6/docs/anexos).

En las tablas, la columna ID lleva el código del hallazgo y la de verificación, el de la prueba que lo cubre. Son dos
numeraciones: el hallazgo F-01 no tiene relación con la prueba F-01. Los códigos que aparecen en los comentarios del
código se explican aquí, menos los RR, que están en el [CHANGELOG](../CHANGELOG.md).

## Resumen

- No salió ningún defecto crítico. Muchas limitaciones ya se avisaban en pantalla y en el diario.
- La presentación del proyecto anunciaba funciones que el código no tenía: registros encadenados,
  versión para Linux y SHA-256 en todos los artefactos. Las tres existen desde la v3.1 o la v3.1.1.

## Arreglado en la v3.1 (comprobado con pruebas o revisando el código)

| ID | Sev. | Hallazgo | Verificación |
|---|---|---|---|
| W-01 | ALTO | Sobrescritura de evidencia (RAM, disco, copia lógica); un volcado antiguo podía registrarse como nuevo | F-16 + arnés de la 2.ª auditoría |
| S-01 | ALTO | Inyección de código por nombre de VMDK | F-11 (original: código ejecutado) |
| F-01 | ALTO | "Logs JSONL encadenados" inexistentes → sellado encadenado implementado | F-01…F-07, F-19, F-20 |
| F-04 | ALTO | robocopy sin /R /W (cuelgue); copia parcial sin hash | Inspección + robocopy real (2.ª auditoría) |
| R-01 | ALTO | Regresión introducida en v3.1 (ruta con paréntesis) | F-18 |
| F-03/W-06 | ALTO/MEDIO | Destino en el volumen de origen sin aviso (RAM, lógica, KAPE) | F-15 |
| S-02, R-02 | MEDIO | Rutas sin escapar en literales PowerShell | P-04 genérico |
| S-20, S-21 | MEDIO | Inyección de comandos dentro del contenedor/teléfono (alteraría la evidencia) | argv simulado (2.ª auditoría) |
| W-02 | MEDIO | Secuestro de binarios por directorio actual | F-09 (original: reproducido) |
| S-03 | MEDIO | `!` en la ruta desviaba evidencia y logs | F-08 |
| W-03/W-04 | MEDIO | Inventario tras la 1.ª ejecución, sobrescrito, sin código propio | Inspección |
| W-05, W-09, W-10 | MEDIO/BAJO | Duraciones y marcas de tiempo erróneas | F-12, F-13, arnés |
| W-07 | MEDIO | Pérdida silenciosa de logs (corrección parcial) | ACL de denegación (2.ª aud.) |
| W-15/S-14 | MEDIO | KAPE ejecutaba el perfil PowerShell del host; cmd.exe por nombre | Inspección |
| R-F01/R-F02 | MEDIO | Sello antes del hash; informe de hash sin sellar | Inspección |
| S-09 | MEDIO | La ficha y el `.raw.sha256` de Hyper-V perdían la `ñ` y las tildes, porque se guardaban en ASCII | Inspección |
| S-07/W-12 | BAJO | Un caso llamado `..` guardaba la evidencia fuera de `Evidencias`; tampoco se filtraban nombres reservados como `CON` | F-14 |
| W-11 | BAJO | No arrancaba desde una ruta con `&` o `^` | F-18 |
| W-14 | BAJO | Con un apóstrofo en la ruta fallaba la petición de administrador | Inspección |
| W-17 | BAJO | Los scripts usaban `var` de C# 3, que PowerShell 2.0 no compila | P-05 |
| F-18/R-F16 | BAJO | El programa citaba cláusulas de normas sin haberlas contrastado: se quitaron los números | Inspección |

### Segunda auditoría: registros, sellos y marcas de tiempo

| ID | Sev. | Hallazgo | Arreglo | Verificación |
|---|---|---|---|---|
| R-03 | MEDIO | Solo se sellaba el diario de la evidencia en curso. Los de adquisiciones anteriores podían quedarse fuera | Lista de archivos que se acumula por caso | F-29 |
| R-04 | BAJO | Con la última línea de sellos dañada fallaban todos los sellos posteriores, sin aviso en pantalla | Se abre un tramo nuevo y se dice en el propio sello | F-20 |
| R-05, R-F04 | BAJO | El verificador leía mal las rutas con una carpeta como `ubead` y decía que el archivo no estaba | La ruta se descodifica en una sola pasada | F-19 |
| R-06 | BAJO | Una barra al final de la ruta hacía fallar `Verificar-Sellos.bat` | Se quita antes de usarla | F-19 |
| R-07 | BAJO | Dos sesiones sobre el mismo caso podían sellar a la vez y partir la cadena en dos | Cerrojo mientras se sella | F-43 |
| R-08 | BAJO | La fecha del sello dependía del idioma de Windows: en tailandés salía el año 2569 | Formato fijo | Inspección |
| R-09 | BAJO | El arreglo de S-09 añadía una marca al principio del `.raw.sha256` y `sha256sum -c` lo rechazaba | UTF-8 sin esa marca | Inspección |
| R-10 | BAJO | Sin PowerShell ni WMIC, la hora llevaba `/` y `:`, que no valen en un nombre de archivo | Se sustituyen por `-` | Tercera revisión |
| R-12 | BAJO | La protección de W-02 seguía puesta en la consola al cerrar AMBARDFIR | Se define solo para la sesión | Inspección |
| R-13 | BAJO | La duración de una adquisición se calculaba suponiendo que no pasaba de 24 horas | Se usan la fecha y la hora completas | Tercera revisión |
| R-14 | BAJO | La prueba de escritura de W-07 se hacía en la carpeta `Logs` inicial y no en la del caso | Se repite en la del caso | Tercera revisión |
| R-16 | INFO | Dos variables internas quedaban en el entorno de las herramientas de adquisición | Se vacían después de usarlas | Inspección |

### Hallazgos de la v3.0 que se arreglaron más tarde

La segunda auditoría los dejó como limitaciones. La mayoría se resolvió en la v3.1.1, cuando el SHA-256 pasó a ser
obligatorio y la copia se empezó a comparar con el origen.

| ID | Sev. | Hallazgo | Arreglo | Verificación |
|---|---|---|---|---|
| F-02 | ALTO | La presentación hablaba de una versión para Linux que no existía | Hecha en la v3.1 | Pruebas de Linux |
| F-05 | MEDIO | La copia lógica no conservaba las fechas de las carpetas, podía seguir uniones NTFS y fallaba con archivos protegidos aunque se fuera administrador | robocopy con `/DCOPY:DAT /XJ` y, como administrador, `/B /COPYALL` | F-48 |
| F-06 | MEDIO | En la copia lógica solo se calculaba el hash de la copia, sin compararlo con el origen | SHA-256 de cada archivo del origen antes de copiar, y comparación al terminar | F-49 |
| F-07 | MEDIO | «Copia byte-fiel» se afirmaba solo con la palabra del operador de que el disco estaba apagado | Se contrasta con el estado del disco (W-16) | Tercera revisión |
| F-09 | MEDIO | Se podía elegir solo MD5 o SHA-1, o no calcular ningún hash | SHA-256 siempre; los otros solo se añaden | F-47 |
| F-10 | MEDIO | El E01 de ewfacquire no se volvía a leer para comprobarlo | `ewfverify` después de cada imagen | Tercera revisión |
| F-11 | MEDIO | dd no calcula hash y se detiene en el primer error de lectura | Relectura automática del origen. Lo de detenerse sigue igual y está en LIMITACIONES | F-50 |
| F-12 | MEDIO | Los registros no llevaban hash y el inventario de herramientas se sobrescribía en cada sesión | Sellos (F-01) e inventario por sesión (W-03/W-04) | F-02 a F-07 |
| F-16 | BAJO | El aviso de que faltaba la RAM solo salía al copiar un disco | También en KAPE y en la copia lógica | Tercera revisión |
| S-04 | MEDIO | No se comprobaba el origen después de copiarlo, salvo en los clones completos | Relectura en las imágenes de disco. En las VMs sigue pendiente | F-50 |
| S-05 | MEDIO | Una salida a medias de QEMU o de VMware conservaba el nombre de una imagen completa | Se renombra a `_PARCIAL` | F-26 |
| S-06 | MEDIO | No se miraba si la imagen de una VM cabía en el destino | Se compara con el tamaño virtual. En los clones completos sigue pendiente | F-27, F-28 |

## Arreglos que cambian cómo se adquiere

| ID | Sev. | Hallazgo | Verificación |
|---|---|---|---|
| R-F05 | MEDIO | Copia lógica con destino dentro del origen (recursión de robocopy): ahora se **bloquea** | F-21 |
| R-F06/R-F07 | MEDIO/BAJO | Aborto con CTRL+C → copia PARCIAL con testigo que distingue aborto de error | Inspección |
| R-F08 | MEDIO | RAM con error de la herramienta ya no se declara "completado" | F-24 |
| R-F09 | MEDIO | VMware/VirtualBox: carpeta ocupada → sufijo UTC; VMware en caliente y QEMU ya no borran la imagen previa | F-22, inspección |
| W-18 | BAJO | Informe de hash en modo carpeta: archivos vs hashes, marca INCOMPLETO | F-23 |

## Tercera revisión

Revisó S-05, S-06, F-10, W-16, F-16, R-F10, R-03, R-10, R-13, R-14, R-16 y W-19. No encontró
errores de sintaxis, pero sí 15 defectos (R3-01…R3-15).

| ID | Sev. | Hallazgo | Estado |
|---|---|---|---|
| R3-03 / R3-09 | MEDIO | La lista acumulada de archivos a sellar se truncaba en silencio al pasar de 8 191 caracteres (límite de una variable de cmd) y no se reiniciaba entre casos | Corregido: lista en archivo por caso (F-29) |
| R3-14 | MEDIO | Una segunda conversión QEMU sobrescribía `conversion_report.txt` y `destino_hashes.txt` | Corregido: nombre propio por conversión |
| R3-01 / R3-02 | MEDIO / BAJO | El espacio se comprobaba después del snapshot de la VM (VMware en caliente) y después de hashear el origen (QEMU) | Corregido: se comprueba antes |
| R3-04 | MEDIO | Si el renombrado de una salida parcial fallaba, se registraba como hecho | Corregido: testigo `.PARCIAL.txt` (F-30) |
| R3-06 | MEDIO | Con bloqueador de escritura por hardware el origen nunca contaba como estático | Corregido: se pregunta y se registra como declaración no verificable |
| R3-12 | MEDIO | Los scripts auxiliares exigen PowerShell 3.0/5.0 y fallaban en silencio | Mitigado: versión mínima declarada y ruta manual |
| R3-08, R3-10, R3-11, R3-13 (parte) | BAJO | TIMEDIFF con marcas crudas, log de ewfverify sin sellar, variable temporal sin limpiar, paréntesis literales en el testigo | Corregidos |
| R3-05, R3-07, R3-13 (parte), R3-15 | BAJO | Log de stderr y T_inicio/T_fin con el nombre original; `^ % !` en nombres y recorte de la extensión; hash de copia parcial anunciado como "finalizado correctamente"; carpeta con solo subcarpetas vacías y asiento en el diario de otra evidencia | Corregidos en el cuarto lote (F-22, F-25, F-26, F-31; R3-13 por inspección) |

## Cuarto lote (23/11/2026): arreglos que no tocan la adquisición

No cambia cómo se adquiere, ni las herramientas, ni sus parámetros. Se comprobó con las pruebas de la
tabla, sin una segunda revisión.

| ID | Sev. | Corrección | Verificación |
|---|---|---|---|
| R3-07 | BAJO | Nombres tecleados leídos por variable (`:SN_CORE`), `^ % !` sustituidos, base recortada a 64 conservando la extensión; `LOG_EVENT "*"` registra el original sin alterar | F-25, F-31 |
| R3-05 | BAJO | `MARK_PARTIAL` renombra también el log de errores de qemu-img y las referencias T_inicio/T_fin | F-26 |
| R3-13 | BAJO | La pantalla de hash tras una copia lógica parcial ya no dice "finalizado correctamente" | Inspección (argumento `PARCIAL`, mismo mecanismo que Hyper-V) |
| R3-15 | BAJO | Carpeta "ocupada" = contiene algún archivo; el asiento de `UNIQUE_DIR` va al diario global | F-22 |
| R-F11 | BAJO | Aviso de mismo volumen también para UNC al propio equipo | F-15 |
| S-11 | BAJO | El informe QEMU declara que con `-U` sobre un disco en uso la imagen es consistente ante caída | Inspección |
| W-19 | INFO | Nueva prueba estática P-05 de compatibilidad con PowerShell 2.0 | P-05 (falla con v3.0) |

## Auditoría integral (12–13/12/2026)

Nueva revisión de las dos versiones completas. Salieron defectos que sí cambian cómo se adquiere. Todos
se probaron con datos sintéticos: ninguna adquisición real, ningún disco, USB ni RAM del
equipo. Los números de línea cambian con los arreglos; cito la rutina.

**Windows** (`AMBARDFIR.bat`, `journal_seal.ps1`, `hv_savedstate_to_raw.ps1`):

| ID | Sev. | Defecto | Arreglo | Verificación |
|---|---|---|---|---|
| N1 | MEDIO | Un `% ! ^ & ( )` en el nombre del caso o de la evidencia cambiaba la ruta al pasar por `call`: el hash se calculaba sobre otra ruta o no se calculaba | `SANITIZE_SEG` pasa por `SN_CORE` en modo estricto y sustituye también `( )` | F-40 |
| N2 | MEDIO | En la imagen de disco, un destino `\\localhost\C$`, `\\<equipo>` o `\\?\C:` en el disco de origen no se bloqueaba | `ADQ_DVS_UNCRES` lo resuelve a su letra y se compara como local; si no se puede resolver, se bloquea | F-41 |
| N3 | MEDIO | Los logs de ewfacquire y robocopy e `IMG_VERIFICACION.txt` no entraban en el sellado | Se añaden a la lista del sello; `IMG_VERIFICACION.txt` lleva un sello propio porque se escribe después | Sin prueba propia; el resto sigue pasando |
| N4 | MEDIO | "Finalizado correctamente" tras una imagen vacía, inexistente o de tamaño distinto | `CHECK_ADQ_COMPLETENESS` pasa PARCIAL o NOVERIF a `HASH_EVIDENCE` y queda en el diario | F-42 |
| N5 | BAJO-MEDIO | La conversión de Hyper-V sobrescribía y dejaba un `.raw` truncado con nombre de imagen completa | `CreateNew`, nombre nuevo si ya existe y `MARK_PARTIAL` tras un fallo | F-46 (literal) |
| N6 | BAJO | Si el cerrojo del sello no se conseguía, el sello se escribía igual; un archivo ilegible abortaba todo el sello | Sin cerrojo no hay sello (código 1); el archivo ilegible queda nombrado en el sello | F-43 |
| N7 | BAJO | Horas locales etiquetadas como UTC; fecha de KAPE dependiente del idioma | La etiqueta dice hora local si no es UTC; KAPE usa `UTCNOW` | Inspección |
| N8 | BAJO | Nombre de evidencia de KAPE sin sanear y carpeta de destino ya usada sin comprobar | Se sanea y una carpeta con archivos se rechaza | F-44 |
| N9 | BAJO | `ewfverify.exe` se ejecutaba pero no estaba en el inventario | Añadido | Inspección |
| N10 | BAJO | `Test-Funcional.ps1` contaba las pruebas no ejecutadas como aprobadas | El resumen separa aprobadas, fallidas y no ejecutadas | Salida de la propia prueba |
| N11 | BAJO | Un reintento tras un fallo reutilizaba la carpeta y sobrescribía la imagen parcial | `ADQ_RETRY_NEWNAME`: carpeta y nombre nuevos con sufijo UTC | F-45 |
| W-07 | BAJO | Si el diario no se podía escribir, no se avisaba | Aviso una vez por archivo | Sin prueba propia |
| W-14 | BAJO | Cancelar el UAC cerraba la sesión sin decir nada | Mensaje, pausa y se sigue con funciones limitadas | No se puede probar sin un UAC real |

**Linux** (`Linux/`):

| ID | Sev. | Defecto | Arreglo | Verificación |
|---|---|---|---|---|
| L1 | ALTO | LiME recibía `path=<ruta>` sin comillas: con un espacio en la ruta, el kernel cortaba la ruta y el volcado acababa en otro sitio sin hash | `path="<ruta>"`; una ruta con comillas dobles se rechaza | Sin probar en real (exige cargar un módulo y volcar la RAM) |
| L2 | ALTO | Un destino en LVM, LUKS o md sobre una partición del disco de origen no se bloqueaba (solo se miraba el padre inmediato) | Se sube hasta los discos físicos y se comparan los conjuntos | F-34, F-35 (`lsblk` simulado) |
| L3 | MEDIO | Sin `qemu-img`, la conversión de VM terminaba la sesión por una variable sin inicializar (`set -u`) | Se inicializa | F-37 |
| L4 | MEDIO | CTRL+C fuera de `acquire` (durante el hash) cortaba sin marcar el informe ni sellar; TERM/HUP dejaba la herramienta huérfana | Manejadores para INT, TERM y HUP: marcan INCOMPLETO, matan el grupo de procesos, registran el código y sellan | F-44, F-45 |
| L5 | MEDIO | Sin `ewfverify` no se avisaba; solo se hasheaba el `.E01` y no los segmentos `.E02…` | Aviso y estado NO VERIFICADO; se hashean todos los segmentos | F-41 |
| L6 | MEDIO | Se creaba la carpeta y un archivo de prueba en el destino antes de comprobar si estaba en el disco de origen | Primero la comprobación (sobre el padre que existe), después se crea | F-36 |
| L7 | MEDIO | Docker y ADB registraban código 0 sin haber comprobado los comandos | Cada comando pasa por `acquire` con su código real | F-42 |
| L8–L15 | BAJO / INFO | Diferencia de hash origen-imagen sin marcar como parcial; `realpath` ausente aceptaba el destino; código 130 en una ejecución que terminó bien; fallos de VM y Docker sin testigo; `rmmod` y `ewfinfo` fuera del registro; saltos de línea en rutas dentro del sello; sello sin cerrojo tras 60 s; el diario dentro del hash de carpeta | Todos arreglados; además `verificar_sellos.sh --esperado <hash>` compara el último sello con el hash anotado fuera del equipo | F-38, F-39, F-40, F-43, F-46, F-47 |

Los resultados de las pruebas que se repitieron después están en [INFORME_PRUEBAS.md](INFORME_PRUEBAS.md).

El 22/12/2026 repasé ese código y encontré fallos que las pruebas no veían (detalle en
[CHANGELOG.md](../CHANGELOG.md)). El más serio: al copiar un solo archivo con `!` en el nombre no se
copiaba nada y la copia salía COMPLETA. Arreglados y con prueba propia (F-57, F-58, F-60…F-62).

El 26/12/2026 revisé las dos versiones enteras (v3.1.2). En Windows salieron más de cincuenta defectos y
en Linux unos veinte. Los más serios eran evidencias que se pisaban entre sí, copias incompletas dadas por
buenas y un destino en el disco de origen que no se detectaba. Después, otra revisión
de esos arreglos encontró otros diez fallos, y al repetir las pruebas salieron dos más: el CTRL+C repetido
y una copia de ADB que constaba como buena sin haberse comparado. Todos están arreglados. La lista resumida está en el
[CHANGELOG.md](../CHANGELOG.md) y las pruebas, F-63…F-81 en Windows y F-56…F-69 en Linux, en
[INFORME_PRUEBAS.md](INFORME_PRUEBAS.md).

Al repetir ese mismo día los módulos de VMs, Docker y ADB contra VMs y contenedores de verdad salieron
seis fallos más en Windows. El más serio: la memoria de una VM guardada de VirtualBox y los archivos de
sus snapshots nunca se copiaban. Están arreglados y repetidos en real (INFORME_PRUEBAS, apartado 5.6).

Al contrastar después la documentación con el código aparecieron otros ocho: cinco en Windows, dos en Linux y uno
en los dos. El de los dos era el más serio: el verificador de sellos podía dar por buena una copia alterada si los
originales seguían en su sitio. Se corrigieron en la v3.1.4 (F-75, F-83, F-84 y F-85 en Windows; F-70, F-71 y F-72 en
Linux; X-10 en los sellos cruzados).

El 31/12/2026, al preparar las sesiones de la documentación, los eventos de una copia lógica aparecieron en el diario de
otra evidencia. Al buscar la causa salió un segundo fallo, más serio: algunos diarios nunca se sellaban y el verificador
no lo decía. Los dos eran de Windows y se corrigieron en la v3.1.5 (F-86).

## Fallos de las pruebas de diciembre de 2026

Los comentarios del código usan también los códigos de estas pruebas, con la marca `[fix …]`. Los D-xx salieron el
13/12/2026 con VMs y contenedores, y la lista entera está en
[windows_VM_20261213](../Pruebas/resultados/RESULTADOS_windows_VM_20261213.txt). Los O-x son observaciones del
[20/12/2026](../Pruebas/resultados/RESULTADOS_windows_reales_20261220.txt), y los que solo llevan un número, arreglos de
esa misma tanda.

| Código | Qué pasaba | Verificación |
|---|---|---|
| D-12 | VirtualBox: una VM apagada salía como «estado transitorio» y no se podía adquirir | F-52 |
| D-13 | El permiso de administrador se pedía dos veces al arrancar | F-56 |
| D-14 | Hyper-V: en dos de los tres modos no se copiaba ningún disco | RW-08d |
| D-16 | Con `ñ` o tildes en el nombre de la VM, la imagen RAW se quedaba sin hash | F-53 |
| O-1 | El registro de comandos guardaba un 1 en lugar del código real de robocopy | F-55 |
| O-2 | El aviso de copia parcial no entraba en el sello | Sin prueba propia |
| O-3 | Al elegir el origen, los nombres con `!` o `^` se veían mal | RW-05a' |
| O-4 | El menú decía que Docker estaba disponible con el motor parado | F-59 |
| O-5 | Después de trabajar con una VM, el sello de cierre salía con el nombre de esa VM | Sin prueba propia |
| fix 1 | Copiar la raíz de una unidad (`C:\`) copiaba la carpeta actual de esa unidad | F-48 |
| fix 5 | El clon completo de VirtualBox no copiaba el disco padre si estaba en otra carpeta | F-57 |
| fix 6 | VirtualBox reescribe la configuración de la VM original. Se mide antes y después y se anota | F-58 |
| fix 7 | Un `adb pull` que no copiaba nada se daba por adquirido | F-54 |

## Lo que solo está en los informes originales

Ningún otro documento cita estos hallazgos, y aquí solo se enumeran: W-08, W-13, W-20 a W-22, S-08, S-12, S-13,
S-15 a S-19, F-19, F-20, R-11, R-15, R-F03 y R-F12 a R-F15. Son de severidad baja o informativos, menos S-12, que es
MEDIO: 56 de los 241 binarios de terceros de entonces no llevaban firma digital. AMBARDFIR guarda el SHA-256 de las
herramientas en cada sesión, pero no lo compara con ninguna lista; eso se hace aparte, con
`Pruebas\Verificar-Herramientas.ps1`.

## Pendiente

Sin corregir, y descrito en [LIMITACIONES.md](LIMITACIONES.md):

- S-06: el espacio libre no se comprueba en los clones completos.
- S-04: en las VMs, solo el clon completo calcula el hash del origen antes y después.
- S-10: al convertir un disco virtual con `qemu-img` no se comprueba si el destino es la carpeta del origen.
- F-08: el bloqueo de escritura es por software.
- F-14: límites del triaje con KAPE.
- F-17: el teléfono no se aísla de la red durante la extracción.
- D-04: el log de robocopy usa la página de códigos de la consola.
- F-13 y F-15 son decisiones de diseño: AMBARDFIR no sustituye al formulario de custodia y usa `%TEMP%`.
