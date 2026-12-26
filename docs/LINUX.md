# AMBARDFIR en Linux

`Linux/ambardfir.sh` hace lo mismo que `Windows\AMBARDFIR.bat`, pero con herramientas de Linux. Está en bash y no depende de ninguna distribución: no usa apt, dnf, zypper ni pacman, solo bash 4+, GNU coreutils y findutils, y util-linux. BusyBox no basta: se usan opciones GNU como `realpath -m`, `find -printf`, `du -b` o `dd status=progress`.

## 1. Requisitos

| Elemento | Detalle |
|---|---|
| Shell | bash 4.0 o posterior (se comprueba al arrancar) |
| Imprescindibles (si falta una, **no arranca** y dice cuál) | `awk sed grep find sort head tail cut tr wc date stat sha256sum mkdir df id uname xargs realpath`, en sus versiones GNU: también se comprueba al arrancar que existen `realpath -m` y `find -printf` (sin ellas, por ejemplo con BusyBox, no arranca) |
| Recomendadas (si faltan, avisa y lo registra) | util-linux: `lsblk`, `findmnt`, `blockdev`, `setsid`, `flock`; `timeout`. Sin `lsblk`/`findmnt` los módulos de discos y bloqueo quedan limitados y la comprobación de disco origen/destino compara sistemas de archivos. Con un `setsid` antiguo sin `-w` (util-linux < 2.25) se usa el control de trabajos de bash para aislar la herramienta |
| Privilegios | root para RAM, triaje, discos, VMs, contenedores y write blocker. Sin root arranca, lo avisa, ofrece relanzar con `sudo` y limita los módulos |
| Herramientas de terceros | Opcionales y por módulo, ver [Linux/herramientas/README.md](../Linux/herramientas/README.md). Si falta alguna, el módulo lo dice al usarlo |

## 2. Instalación

1. Copia la carpeta del proyecto a tu USB o disco externo, no al equipo que vas a analizar.
2. Pon las herramientas en `Linux/herramientas/` (`bin/`, `uac/`, `lime/`) y comprueba antes su hash.
3. En el equipo que vas a analizar, monta el medio y ejecuta:

```bash
sudo bash /media/<medio>/AMBARDFIR/Linux/ambardfir.sh
```

Las evidencias y los registros se guardan en `Evidencias/`, dentro del proyecto. Si quieres otra carpeta usa `EVID_ROOT=/ruta sudo -E bash …`.

## 3. Uso

El menú y los flujos son los de Windows:

| Menú | Módulo | Comportamiento |
|---|---|---|
| 1 | RAM | AVML (detecta si usa el subcomando `acquire` o la interfaz antigua) o LiME (`.ko` del kernel exacto; la ruta se pasa como `path="<ruta>"` para que el kernel conserve los espacios, y una ruta con comillas dobles se rechaza). Guarda los metadatos del sistema (`/proc/iomem`, kernel, boot ID). Un volcado de 0 bytes se elimina y se registra como ERROR; uno más pequeño que la memoria queda PARCIAL. Destino en el disco del sistema: **aviso** con confirmación |
| 2 | Triaje | UAC con el perfil elegido. Avisa si no se volcó antes la RAM (RFC 3227). Destino en el disco del sistema: **bloqueado**. El veredicto (EXITO / PARCIAL / NO_VERIFICADO) se obtiene del log de UAC, no solo del código de salida |
| 3.1 | Imagen física | dc3dd, dcfldd, dd o ewfacquire (E01 con caso, evidencia y examinador). Detecta un origen con particiones montadas (adquisición en vivo) y pide confirmación. Destino en el mismo disco físico: **bloqueado**. Comprueba el tamaño (RAW) o ejecuta `ewfverify` (E01; si no está, lo avisa y lo registra como NO_VERIFICADO); en E01 se hashean todos los segmentos (`.E01`, `.E02`… `.EAA`…). Contrasta el SHA-256 que la herramienta calculó al leer el origen con el de la imagen. Después **relee el origen completo** (SHA-256) y lo compara con la imagen antes de darla por completada: con `dd`, que no calcula hash al leer, la relectura es automática; con dc3dd, dcfldd y ewfacquire se pregunta con **Sí por defecto** (en E01 se compara con el SHA-256 que `ewfverify -d sha256` calcula sobre los datos de la imagen; el formato EnCase 6 solo guarda MD5 dentro del contenedor). Solo se relee un origen estático (sin particiones montadas o en solo lectura); uno en vivo y escribible se declara "transferencia no verificable" (con `dd`, la imagen queda NO VERIFICADA). Si algún contraste no coincide, la imagen no se da por completada: testigo de parcial e informe de hash marcado NO VERIFICADO. El resultado de la relectura queda en el diario y en el informe de hash |
| 3.2 | Copia lógica | rsync (o tar con `--hard-dereference` si no hay rsync). Antes de copiar guarda un listado de metadatos del origen (mtime, ctime y atime) y el **SHA-256 de cada archivo del origen** (`<nombre>_sha256_origen.txt`: ruta relativa, bytes y hash; cualquier nombre, también con espacios o saltos de línea, que se escapan). Después hace la misma lista de la copia (`_sha256_copia.txt`; de un tar, sin extraerlo, con `tar --to-command`) y las compara (`_comparacion.txt`). Solo es COMPLETA si el código es 0 y todos los archivos coinciden en ruta, tamaño y hash; si no, es PARCIAL con las cuentas (coinciden, distintos, faltan, sobran, ilegibles) y testigo de parcial. Las tres listas se sellan. Los códigos 23/24 de rsync y 1/2 de tar se declaran PARCIAL |
| 3.3 | Cifrado | LUKS (con versión), BitLocker, APFS y los mapeos dm-crypt **abiertos**, que deben adquirirse antes de apagar |
| 4 | VMs | virsh: memoria (`dump --live --memory-only`) y discos con la definición XML; qemu-img o VBoxManage a RAW, con hash del origen antes y después; copia verificada de los archivos de cualquier hipervisor, con sus nombres y subcarpetas. Se copian los discos base de un snapshot; un disco en otra carpeta, físico o de bloque se declara no copiado y la copia queda PARCIAL |
| 5 | Contenedores | docker o podman: `inspect`, `logs`, `diff`, procesos, imagen (cada consulta con su código real en `Forensic_Commands.log`); `export` (con pausa opcional; si se cierra el terminal, el contenedor se reanuda); `cp`; `exec ls` solo con aviso |
| 6 | Android | adb: propiedades, paquetes, logcat, hora del dispositivo; `pull -a`, comparado con la lista de archivos del dispositivo; bugreport |
| 7 | Write blocker | `blockdev --setro` sobre el disco y cada partición, verificado con `--getro`; avisa si hay sistemas de archivos montados |
| 8 / 9 / 0 | Registro de comandos, idioma, salir | Al salir se sella y se muestra el hash del último sello para el formulario de cadena de custodia |

Al terminar cada operación se calcula **siempre** SHA-256; el operador solo elige si añade MD5 y/o SHA-1 como hashes adicionales (interoperabilidad). No existe la opción "sin hash". El informe tiene una sección por algoritmo y el diario registra los algoritmos calculados. El hash de una carpeta de evidencia completa (contenedores, Android) excluye su `Forensic_Journal.log`, que sigue creciendo y queda cubierto por los sellos. CTRL+C durante una adquisición **no** la interrumpe: pide confirmación y, solo si se confirma, termina el grupo de procesos de la herramienta y marca la evidencia como incompleta. Fuera de una adquisición (cálculo de hash, relectura del origen, menús) CTRL+C interrumpe la operación en curso, lo registra y pregunta si se cierra la sesión: si se cierra, el informe de hash a medias queda marcado INCOMPLETO y se emite el sello de cierre; si no, la operación interrumpida queda como INCOMPLETA. Una señal TERM o HUP termina el grupo de procesos de la herramienta en curso, lo registra con código 130 en `Forensic_Commands.log`, marca el hash a medias y sella antes de salir. Los sellos se excluyen entre procesos con `flock` y, además, entre sistemas con el archivo `Forensic_Seals.lock`, junto a `Forensic_Seals.jsonl`, creado de forma atómica (exclusiva) con el contenido `linux|equipo|pid|UTC` (Windows escribe `windows|equipo|pid|UTC` en el mismo archivo), así que Windows y Linux no pueden sellar a la vez la misma carpeta. Se reintenta cada 0,2 s hasta `AMB_SEAL_LOCK_WAIT` segundos (60 por defecto). Un cerrojo con más de 300 s se considera caducado: se anota con su contenido (error estándar, diario y motivo del propio sello), se elimina y se reintenta. Si no se obtiene el bloqueo en el plazo, el sello no se escribe y se registra el error. Si el diario no admite un asiento (disco lleno, medio protegido, permisos), se avisa una vez por archivo, por pantalla y por el error estándar.

### Registros

Son los mismos archivos y el mismo formato que en Windows:

- `Logs/Forensic_Journal_Global.log` y `Forensic_Journal.log` en cada carpeta de evidencia;
- `Forensic_Commands.log`, con el comando exacto, versión, UTC, duración y código real;
- `Herramientas_SHA256_<UTC>.txt`;
- `Forensic_Seals.jsonl`.

### Verificación de los sellos

```bash
bash Linux/verificar_sellos.sh /media/usb/Evidencias/CASO-01/Logs
# Sellos hechos en Windows y verificados en Linux:
bash Linux/verificar_sellos.sh /mnt/f/Evidencias/CASO-01/Logs 'F:\=/mnt/f/'
# Además, comparar el hash del último sello con el anotado en el formulario de custodia:
bash Linux/verificar_sellos.sh /media/usb/Evidencias/CASO-01/Logs --esperado <hash de 64 hex>
```

```bat
:: Sellos hechos en Linux y verificados en Windows:
Windows\Verificar-Sellos.bat "F:\Evidencias\CASO-01\Logs" "/media/usb/=F:\"
```

Códigos de salida: 0 correcto, 1 incidencias (con `--esperado`, también si el hash del último sello no es el anotado), 2 sin sellos o uso incorrecto. Una misma cadena puede contener sellos de ambos sistemas.

## 4. Pruebas

| Prueba | Qué cubre | Cómo |
|---|---|---|
| `Linux/Pruebas/test_estatico.sh` | Sintaxis bash, sin CRLF/BOM, funciones del menú y referencias definidas, sin funciones duplicadas, sin operaciones destructivas sobre dispositivos, `nombre_unico`, shellcheck (errores) | `bash Linux/Pruebas/test_estatico.sh` |
| `Linux/Pruebas/test_funcional.sh` | 68 pruebas en una carpeta temporal, sin root ni discos: saneado, destinos, diario, `acquire` (código real, argumentos sin interpretar), hash, testigo de parcial, sellos (modificación, truncado, borrado, edición, remapeo, concurrencia, CRLF), sesión completa y fin de entrada. Regresiones con `lsblk`, `docker`, `adb` y `VBoxManage` simulados: discos de nivel superior bajo LVM/md, destino bloqueado sin crear nada, saltos de línea en JSON, `--esperado`, bloqueo de sellos no obtenido, segmentos E01, código real de cada consulta de docker/adb, TERM durante `acquire` y CTRL+C fuera de él. F-48 a F-55: SHA-256 siempre (sin opción "ninguno"), copia lógica verificada archivo a archivo con rsync y con tar (nombres con espacio, salto de línea, tabulador, barra invertida y enlace duro; copia distinta → PARCIAL con cuentas y testigo), relectura automática tras `dd` y por defecto en dc3dd/dcfldd/E01 (con archivos de prueba como origen), aviso único si el diario no admite asientos y `Forensic_Seals.lock` (reciente bloquea, caducado se elimina). F-56 a F-69: hash que no termina, sectores ilegibles según el log de cada herramienta, volcado de RAM corto, copia de una VM con subcarpetas, discos externos y snapshots, conversión, contenedor en pausa y `adb pull` incompleto | `bash Linux/Pruebas/test_funcional.sh` |
| `Linux/Pruebas/test_interrupcion.sh` | CTRL+C real desde un terminal durante una adquisición. El pty lo crea `script` de util-linux o, si no existe, el módulo `pty` de python3. La herramienta simulada restablece SIGINT a su acción por defecto (`env --default-signal=INT`, coreutils 8.31+, o `timeout --foreground` en coreutils antiguo), como dc3dd, que instala su propio manejador. Responder N no la interrumpe. Responder S termina todo el grupo de procesos (también los nietos), devuelve 2 y registra ABORTADO. Se prueban los modos `setsid -w` y `set -m` | `bash Linux/Pruebas/test_interrupcion.sh`, en primer plano |
| `Linux/Pruebas/Test-SellosCruzados.ps1` | Cadena mixta Windows/Linux: cada sistema verifica los sellos del otro, ambos informan el mismo hash final y ambos detectan la misma manipulación (X-01 a X-07). X-08 y X-09, solo la mitad Linux vía WSL: un `Forensic_Seals.lock` reciente con contenido de Windows impide sellar en Linux; uno caducado se anota, se elimina y Linux sella | En Windows con WSL: `powershell -ExecutionPolicy Bypass -File Linux\Pruebas\Test-SellosCruzados.ps1` |

Resultados por distribución y pruebas reales: [INFORME_PRUEBAS.md §6](INFORME_PRUEBAS.md#6-versión-para-linux-29112026).

## 5. Limitaciones

1. **WSL.** En WSL, la memoria y los discos son los de la máquina virtual de WSL, no los de Windows. Un disco del equipo solo es visible tras `wsl --mount <disco> --bare` desde Windows. Las pruebas reales del proyecto se hicieron en WSL: con dispositivos loop sobre archivos de prueba, con un disco SCSI de WSL (un VHDX de prueba montado con `wsl --mount --vhd --bare`) y con la memoria de la VM de WSL. **No se ha probado sobre un Linux instalado en hardware físico ni con discos físicos.**
2. **Write blocker por software.** `blockdev --setro` marca el dispositivo en el kernel. No sustituye a un bloqueador físico, no protege frente al firmware y se pierde al desconectar o reiniciar. Debe aplicarse **antes** de montar: un sistema de archivos ya montado en lectura y escritura puede seguir escribiendo.
3. **Motor de hash.** Si `Linux/herramientas/bin` no contiene un `sha256sum` estático, se usa el del sistema analizado. Se declara en el arranque y en el diario.
4. **Volcado en vivo.** Un volcado de RAM de un sistema en ejecución no es atómico (*smear*), y se declara en el diario y en los metadatos. Un kernel con *lockdown* o sin `/proc/kcore` puede impedir AVML; en ese caso queda registrado como ERROR, sin archivo.
5. **dd** se detiene en el primer error de lectura (sin `conv=noerror,sync`, que rellenaría y desalinearía la imagen); se registra en el diario y la imagen corta queda PARCIAL. Para discos dañados, usa dc3dd o ewfacquire. La relectura de verificación lee el origen completo otra vez: tarda lo mismo que la adquisición.
6. **Detección de cifrado.** Se basa en firmas (`blkid`). VeraCrypt y TrueCrypt no tienen cabecera reconocible: un volumen sin firma puede ser uno de ellos.
7. **Comparación de disco origen/destino.** Usa los discos de nivel superior que informa `lsblk -s` (un LV de LVM, un mapeo LUKS o un md sobre una partición se resuelven hasta sus discos; si comparten alguno, es el mismo disco). La comprobación se hace sobre la carpeta existente más cercana, antes de crear nada en el destino. En sistemas de archivos sin dispositivo de bloque (red, 9p, drvfs de WSL, overlay) compara el sistema de archivos y lo registra.
8. **Imágenes mínimas.** Algunas imágenes de WSL no traen utilidades básicas: Fedora 44/45 no trae `awk` (AMBARDFIR no arranca hasta instalar `gawk`), openSUSE Leap 16.1, Tumbleweed y SLES 16.1 no traen `lsblk` ni `findmnt` (paquete `util-linux-systemd`), y varias no traen `hostname`, en cuyo caso se usa `uname -n`.
9. **Probado en real, con límites.** LiME, libvirt/KVM, docker, podman y adb se probaron en WSL contra una VM KVM de prueba, contenedores alpine de prueba y el **emulador** de Android (imagen AOSP de prueba, sin datos personales). **No se ha probado:** VBoxManage, un teléfono Android físico ni un dispositivo con root.
10. **LiME y MODVERSIONS.** El `.ko` tiene que llevar las CRC de símbolos del kernel exacto. Compilado con las cabeceras de la distribución funciona. En WSL, cuyo kernel no trae `Module.symvers` y se compiló con GCC 13, hubo que tomar las CRC del kernel en ejecución (véase [INFORME_PRUEBAS.md §6](INFORME_PRUEBAS.md#6-versión-para-linux-29112026)). Un módulo con CRC distintas no carga, y AMBARDFIR lo registra como ERROR, sin archivo.
11. **Nombres de las copias.** Los archivos de una VM conservan su nombre y su subcarpeta. Solo si ese nombre ya existe en la evidencia la copia recibe la hora UTC (`prueba_<UTC>.vmx`), y el nombre y la ruta originales quedan en su `.sha256.txt`. Nunca se sobrescribe.
12. **adb sin permiso.** `adb pull` de una carpeta que el usuario shell de Android no puede leer termina con código 0 y "0 files pulled". AMBARDFIR lo registra como AVISO ("0 archivos copiados") y no crea evidencia vacía. Si solo falta una parte, la copia queda PARCIAL; si no se pudo sacar la lista del dispositivo para compararla, NO VERIFICADA.
