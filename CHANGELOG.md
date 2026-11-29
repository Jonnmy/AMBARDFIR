# Registro de cambios — AMBARDFIR

## v3.1 — 29/11/2026 (versión para Linux)

Nueva carpeta `Linux/`: AMBARDFIR para cualquier distribución (bash 4+, coreutils o busybox,
util-linux), con los mismos menús y garantías que la versión de Windows y las herramientas
equivalentes de Linux. Detalle en [docs/LINUX.md](docs/LINUX.md).

- Diario UTC con examinador y registro de comandos con el código de salida real, en el mismo formato
  que Windows. Inventario SHA-256 de herramientas y del propio código; cada herramienta declara si
  viene del medio del examinador o del sistema analizado.
- Sellado encadenado **compatible byte a byte** con `journal_seal.ps1`: una cadena puede mezclar
  sellos de los dos sistemas y cada uno verifica los del otro (prueba `Test-SellosCruzados.ps1`).
- Las mismas protecciones: CTRL+C con confirmación (la herramienta corre en su propio grupo de
  procesos), nunca se sobrescribe una evidencia, destino en el disco de origen bloqueado (imagen,
  triaje) o avisado (RAM, copia lógica), espacio libre, testigo de adquisición parcial y hash
  excluyente con SHA-256 por defecto.
- Módulos: RAM (AVML, que detecta su interfaz antigua o nueva, o LiME), triaje (UAC, con veredicto
  leído de su log), imagen (dc3dd/dcfldd/dd/ewfacquire, con comprobación de tamaño, `ewfverify`,
  contraste con el hash del origen leído por la herramienta y relectura opcional), copia lógica
  (rsync/tar con listado previo de metadatos), cifrado (LUKS/BitLocker/APFS y mapeos abiertos),
  VMs (virsh, qemu-img, VBoxManage, copia verificada), contenedores (docker/podman), Android (adb)
  y write blocker (`blockdev --setro` verificado).
- Defectos encontrados y corregidos en las pruebas reales: el aviso de origen montado no se
  disparaba (`lsblk` recibía `loop0` en lugar de `/dev/loop0`); AVML 0.21 exige el subcomando
  `acquire`; UAC 3.4.0 solo funciona ejecutado desde su carpeta; el rechazo de una adquisición en
  vivo no quedaba en el diario.
- Defectos encontrados al probar en 24 distribuciones: sin `awk` (imagen de Fedora para WSL) los
  sellos salían inválidos sin avisar, y ahora el framework comprueba sus utilidades imprescindibles y
  no arranca si falta alguna; `setsid -w` no existe en util-linux 2.23 (Oracle Linux 7.9), y ahora
  se recurre al control de trabajos de bash.
- Defectos encontrados al probar en real libvirt/KVM, podman y adb (emulador):
  - La copia de discos de libvirt no reconocía ningún disco, por el sangrado de `domblklist`.
  - El módulo de contenedores terminaba con "id: unbound variable", porque una variable local tapaba la del llamador.
  - Una segunda adquisición del mismo objetivo sobrescribía metadatos ya sellados de VMs, contenedores y Android. Se añade `prefijo_unico`.
  - `adb shell` consumía la entrada del examinador.
  - Un `adb pull` sin permiso (código 0, "0 files pulled") se daba por adquirido.
- `acquire` da `</dev/null` a la herramienta en los dos modos (`setsid -w` y `set -m`).
- Nueva prueba `Linux/Pruebas/test_interrupcion.sh`: CTRL+C real desde un terminal. El pty lo crea `script` (util-linux) o, si no existe, python3; la herramienta simulada restablece SIGINT con `env --default-signal=INT` o, en coreutils antiguo, con `timeout --foreground`. Sustituye a una primera versión en Python, que no funcionaba en las distribuciones sin python3 y no detectaba un fallo de aislamiento (validado con una copia sin aislamiento: falla 4/4).
- Pruebas: Fedora 44/45 con `gawk` (32/32), shellcheck en las 24 distribuciones (E-08) y el motor docker en real (R-43, 12/12).
- `.gitattributes`: `*.sh` y `*.py` con LF. `.gitignore`: `Linux/herramientas/*` salvo su README.

## v3.1 — 29/11/2026 (fusión con el repositorio del autor)

El repositorio del autor (https://github.com/Jonnmy/AMBARDFIR, 3 commits del 16/10/2026) contenía
correcciones posteriores a la línea base auditada (20/08/2026) que la v3.1 no tenía. Se fusionaron
a tres bandas (base = línea base, v3.1, repo) **con autorización expresa del autor**. La copia
anterior a la fusión se conserva en `_respaldo_v31_prefusion_20261129`.

Se incorporan del repositorio:
- `cmd /d` (sin el AutoRun del registro) al obtener la secuencia ESC, al relanzar en OpenConsole,
  en `launch_noctrlc.ps1`, en `forensic_wrapper.ps1` y en la vía sin PowerShell de `:ACQUIRE`.
- KAPE: el origen se normaliza (`C` o `C:\` → `C:`) y el destino en el **mismo volumen** que el origen
  se **bloquea** (reutiliza `:ADQ_CHECK_DEST_NOT_SOURCE`). Se mantiene además el aviso de v3.1
  (`:WARN_DEST_SAME_VOLUME`), que detecta un UNC al propio equipo. Prueba F-38.
- KAPE: solo los ConsoleLog **nuevos** de la ejecución se mueven junto a la evidencia; los de otros
  casos no se tocan. El veredicto RR-05 los lee ahí. Prueba F-39.
- Volcado de RAM de 0 bytes: queda asiento en el diario.
- Imagen de partición lógica: la letra de unidad se normaliza antes de formar `\\.\X:` (`C:\` daba
  `\\.\C:\`, la raíz del sistema de archivos, que las herramientas de imagen no abren).
- `:SANITIZE_NAME_IN` (Docker, ADB, snapshot de VirtualBox) y `:VBOX_PARSE_VM_LINE_IN` (VMs con
  espacios en el nombre desaparecían del listado).
- Docker: `ls` y `test` reciben la ruta como argumento directo de `docker exec`, sin shell.
- Inventario de herramientas: solo con HashMyFiles, el mismo motor que hashea la evidencia; se retira
  el respaldo con Get-FileHash del equipo analizado.
- Textos en inglés de Hyper-V, VMware y VirtualBox; `-Lang` al wrapper; extensión exacta al buscar
  discos virtuales (los .vhdx salían dos veces); `findstr` con "bytes libres" en Windows en español.

Se conserva la versión de v3.1 donde las dos corrigieron lo mismo: auto-elevación (ruta por entorno),
menú de KAPE (ruta del resultado por argumento), adquisición en caliente de VMware (nunca se borra
una imagen anterior, R-F09), Hyper-V, ADB, subida de directorio en Docker/ADB y `:TIMEDIFF`.
El aviso `:RAM_DEST_SYSDRIVE` del repositorio no se incorpora: el aviso de v3.1 en el mismo punto
cubre ese caso y además el UNC al propio equipo, y con los dos se preguntaba dos veces lo mismo.

## v3.1 — 28/11/2026 (lote de las pruebas reales en el equipo del autor)

Hallazgos de las adquisiciones reales (RAM de 32 GB, USB de 62 GB y dos discos virtuales de
prueba) descritas en [docs/INFORME_PRUEBAS.md](docs/INFORME_PRUEBAS.md) §5. Identificadores
**RR-xx** ("prueba real"), distintos de los R-xx de la segunda auditoría. Los que tocan
comprobaciones o veredictos del flujo de adquisición (RR-01, RR-02, RR-05…RR-08) se aplicaron
**con autorización expresa del autor**; ninguno cambia los datos que lee o escribe una
herramienta de imagen.

- **RR-01** Espacio libre y tamaño de partición sin wmic (Windows 11 reciente): la consulta
  `-Filter \"DeviceID='X:'\"` dentro de `for /f` devolvía vacío y el aviso decía
  "NO se pudo comprobar el espacio libre… libre=0 bytes" con 691 GB libres. Ahora usa
  `IO.DriveInfo` (PowerShell 2.0+). Prueba F-33.
- **RR-02** Falso "TAMAÑO DISTINTO… puede estar TRUNCADA" tras una imagen dc3dd byte-fiel:
  `Win32_DiskDrive.Size` redondea por geometría CHS (61 985 710 080 frente a 61 991 813 120 bytes
  reales). El tamaño del disco físico se toma de `Get-Disk` (exacto); si solo hay WMI, la cifra se
  marca como aproximada y una imagen **mayor** se declara "no es truncado". Prueba F-32.
- **RR-03** El diario prometía el examinador declarado "en cada asiento" y solo llevaba la cuenta
  del sistema: la cabecera incluye ahora `[Examinador: …]`. Prueba F-31 ampliada.
- **RR-04** (solo textos) El menú y el diario afirmaban un "SHA-256 interno" en el `.E01` y que
  ewfverify comprobaba "los digests guardados" incluido SHA-256. Medido con `ewfinfo`/`ewfverify`
  20230405 sobre el E01 real: en EWF1 el contenedor guarda solo MD5; el SHA-256 queda en los logs.
  También se cambió "contenedor comprimido" (falso con `-c none`) por "contenedor EWF".
- **RR-05** (autorizado por el autor) Falso éxito de KAPE: en el equipo real KAPE 1.3.0.2 salió con
  código 0 tras copiar **0 de 1 319** archivos (su librería RawDiskLib respondió "Solicitud no
  compatible" en Windows 11 build 26300), dejó un zip de 1 151 bytes y AMBARDFIR anunciaba
  "Extracción completada exitosamente". Ahora el veredicto sale del recuento del ConsoleLog
  ("Copied X out of Y files… File copy errors: E"): FALLIDO si X = 0, PARCIAL si E > 0, NO
  verificado si falta la línea. Se sigue hasheando el contenedor (sin borrar nada). Prueba F-34.
- **RR-05b** (autorizado por el autor) Tras `ewfverify`, comparación automática del SHA-256 que
  ewfacquire escribió en su log (lectura del origen) con el que ewfverify escribió en el suyo
  (relectura del contenedor): COINCIDENTE / DISTINTO / NO comparado. Solo lee los logs. Prueba F-35.
- **RR-06** (autorizado; grave) Destino con barra final, como la raíz de una unidad (`E:\`): la ruta
  quedaba `E:\\Host\…` y con doble barra cmd falla en `dir`, `del` y `ren`. Medido sobre un disco
  virtual: la protección contra sobrescritura (W-01) **no detectaba** la imagen previa y quedaba un
  `_test_write.tmp` en la carpeta de la evidencia. Ahora la barra final se recorta tras validar el
  destino, en los 21 puntos donde se pide uno. Prueba F-36.
- **RR-07** (autorizado) Un destino lleno de verdad (0 bytes libres) se anunciaba como "NO se pudo
  comprobar el espacio libre", porque 0 significaba también "dato no obtenido". Ahora "no obtenido"
  es un valor vacío y 0 bytes produce el aviso de falta de espacio.
- **RR-08** (autorizado) Tras un fallo o aborto de la imagen de disco (medido: dc3dd con "No space
  left on device"), la imagen truncada conservaba el nombre de una imagen normal. Ahora se deja al
  lado `<nombre>_PARCIAL_<fechaUTC>.txt` con los archivos y tamaños; la imagen no se renombra ni se
  toca. Prueba F-37.

## v3.1 — 15/11/2026 (auditoría integral)

Base: `ProyectoFinal.rar` (SHA-256 `580E6C88977316CF95007EF77569DB4BC6180EF1F198745F60CB5A188CA6C7B1`),
`AMBARDFIR.bat` v3.0 SHA-256 `F07ED4E45FE4BFB423BC469B99A8633C483960FE5D867134BC7714ECA1CB5ADA`.
Cada cambio en el código lleva el marcador `[v3.1 - AUD <ID>]` con el identificador del hallazgo
de [docs/INFORME_AUDITORIA.md](docs/INFORME_AUDITORIA.md).

### Adquisición (cambios autorizados expresamente por el autor)
- **W-01** Protección contra sobrescritura: RAM (incluidos `.bin/.json` de DumpIt), imagen de disco
  (carpeta de la imagen no vacía) y copia lógica (nombre ya usado). En RAM, si `memdump.raw` existe,
  el valor por defecto pasa a `memdump_<fechaUTC>.raw`. Antes un segundo volcado podía sobrescribir el
  primero y, si la herramienta fallaba, el volcado anterior se registraba como el nuevo.
- **F-04** robocopy con `/R:1 /W:1` (antes 1 000 000 de reintentos de 30 s ante un archivo
  bloqueado). Una copia fallida a medias se marca como PARCIAL (`<nombre>_COPIA_PARCIAL.txt`) y se
  ofrece hashear lo copiado.
- **F-03/W-06** Nueva subrutina `:WARN_DEST_SAME_VOLUME`: advertencia con confirmación (registrada)
  cuando el destino está en el mismo volumen que el origen en RAM, copia lógica y KAPE.

- **R-F05** Copia lógica: destino dentro de la carpeta de origen **bloqueado** (robocopy entraba en
  recursión sin fin).
- **R-F06/R-F07** Abortar la copia lógica con CTRL+C también la marca como PARCIAL; el testigo
  distingue aborto de error y remite al log de robocopy para el código real.
- **R-F08** RAM: si la herramienta devuelve error y deja un archivo, se registra como posiblemente
  INCOMPLETO y no como "completado".
- **R-F09** VMware/VirtualBox: una carpeta de VM ya ocupada recibe sufijo UTC (subrutina
  `:UNIQUE_DIR`); VMware en caliente y QEMU ya no ofrecen "Sobrescribir" ni borran la imagen previa.
- **W-18** Informe de hash en modo carpeta: compara archivos con hashes y marca INCOMPLETO.
- **Segunda auditoría**: corregida la regresión R-01 (ruta con paréntesis), R-02 (dos literales sin
  escapar), sellado (R-04…R-08, R-F01…R-F04), números de cláusula no verificables retirados (R-F16).

### Tercer lote (autorizado por el autor) y tercera revisión
- **S-05** Salida parcial de QEMU / VMware en caliente renombrada a `_PARCIAL`; testigo `.PARCIAL.txt` si no se puede renombrar (R3-04).
- **S-06** Espacio libre comprobado antes de QEMU, de VMware en caliente (antes del snapshot, R3-01) y del volcado de RAM.
- **F-10** `ewfverify` tras `ewfacquire`; etiqueta del menú corregida ("Sin compresión").
- **W-16 / R3-06** El estado "estático" se contrasta con una sonda (volúmenes montados, `IsReadOnly`); se pregunta por bloqueador de escritura por hardware.
- **F-16** Aviso de orden de volatilidad en KAPE y copia lógica.
- **R-F10** Saneado de los nombres de salida de RAM, imagen y copia lógica.
- **R-03 / R3-03 / R3-09** Lista de sellado en un archivo por caso, sin límite de longitud.
- **R3-14** Los informes de QEMU llevan el nombre de su conversión.
- R-10, R-13, R-14, R-16, W-19, R3-08, R3-10, R3-11, R3-12: robustez y compatibilidad (ver INFORME_AUDITORIA).

### Cuarto lote (23/11/2026, sin cambios en la forma de adquirir)
- **R3-07** Nombres de salida: lectura por variable, `^ % !` saneados, extensión conservada al recortar; el diario registra el original intacto (`LOG_EVENT "*"`).
- **R3-05** Log de errores de qemu-img y T_inicio/T_fin siguen al renombrado `_PARCIAL`.
- **R3-13** Hash tras copia lógica parcial: ya no anuncia "finalizado correctamente".
- **R3-15** `UNIQUE_DIR`: carpeta ocupada = con archivos; asiento en el diario global.
- **R-F11** Aviso de mismo volumen para UNC que apunta al propio equipo.
- **S-11** Nota de "consistente ante caída" en el informe del módulo QEMU.
- Pruebas: P-05 (compatibilidad PS 2.0, estática) y F-31; F-15, F-22, F-25 y F-26 ampliadas.
- Referencias: autoría de NIST SP 800-101 Rev. 1 verificada en NIST.
- Diapositivas: copias corregidas fuera del repositorio (originales intactos).

### Seguridad
- **S-01** Sonda de VMDK de VMware: la ruta (controlada por quien preparó la evidencia) ya no se
  inserta en un literal de PowerShell; se pasa por variable de entorno. Se reprodujo ejecución de
  código con el original (prueba F-11).
- **S-02** Consolidación Hyper-V y navegación Docker/ADB: rutas escapadas o pasadas por entorno.
- **S-20 (nuevo)** Docker: la ruta del contenedor ya no se inserta en `sh -c` (se usa `docker exec -w`
  y `-e AMB_P`): un nombre de directorio podía ejecutar comandos dentro del contenedor (evidencia).
- **S-21 (nuevo)** ADB: rutas entrecomilladas para el shell del dispositivo (antes fallaban con
  espacios y podían ejecutar comandos en el teléfono).
- **W-02** `NoDefaultCurrentDirectoryInExePath=1`: cmd.exe ya no ejecuta binarios plantados en el
  directorio actual (reproducido con el original, prueba F-09).
- **S-03** El framework se niega a arrancar desde una ruta con `!` (antes desviaba evidencia y logs a
  otra carpeta sin aviso).
- **W-11/S-14** Relanzamiento con `cmd /c ""ruta""` y `cmd.exe` por ruta absoluta en los .ps1.
- **W-15** Menú de KAPE: script temporal con GUID y `-NoProfile` (antes cargaba el perfil de
  PowerShell del host como administrador).

### Trazabilidad y registro
- **F-01** Nuevo `Sistema\lib\journal_seal.ps1` y `Verificar-Sellos.bat`: sellado encadenado
  (SHA-256) de diario global, diario raíz, registro de comandos, inventario y diario de la evidencia,
  tras cada adquisición y al salir. Archivo `Forensic_Seals.jsonl`.
- **W-03/W-04** Inventario de herramientas por sesión (`Herramientas_SHA256_<fecha>.txt`, ya no se
  sobrescribe), generado **antes** de la primera ejecución e incluyendo el SHA-256 del propio
  orquestador y sus scripts y de DumpIt ARM64.
- **W-05** Duración de adquisiciones que cruzan la medianoche (antes 00:00:00).
- **W-09** `TIMEDIFF` usa la fecha (día juliano): duraciones de más de 24 h correctas.
- **W-10** `UTCNOW` pide una base nueva si cambia la fecha local (antes podía restar un día).
- **W-07** Prueba de escritura de la carpeta de registros con aviso visible.
- **S-07/W-12** `SANITIZE_SEG` neutraliza `..` y nombres reservados (CON, NUL, COM1…).
- **S-09** `hv_savedstate_to_raw.ps1` escribe `.raw.sha256` y `.raw.info.txt` en UTF-8.

### Compatibilidad
- **W-17** Sin `var` en el C# compilado por Add-Type (PowerShell 2.0 / Windows 7). No probado en PS 2.0.

### Otros
- Versión 3.1 en título y cabecera. `AMBARDFIR.bat` normalizado a CRLF.
- Nuevas pruebas reproducibles en `Pruebas\` y documentación en `docs\`.
- Eliminados de la entrega: logs de ejecuciones reales del autor, `ConsoleLog` de KAPE,
  `Validacion_*.txt`, `HashMyFiles.cfg` y `resultado.txt` (contenían nombres de host, usuarios y
  rutas personales).

## v3.0 — agosto de 2026
Versión presentada originalmente (ver `ProyectoFinal.rar`).
