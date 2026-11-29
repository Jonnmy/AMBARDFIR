# AMBARDFIR para Linux — v3.1

`Linux/ambardfir.sh` es la versión para Linux. Sigue el mismo procedimiento y da las mismas garantías que `Windows\AMBARDFIR.bat`; lo que cambia son las herramientas, que pasan a ser las equivalentes de Linux. Está escrita en bash y **no depende de ninguna distribución**: no usa apt, dnf, zypper ni pacman, solo bash 4+, coreutils (o busybox) y util-linux.

## 1. Requisitos

| Elemento | Detalle |
|---|---|
| Shell | bash 4.0 o posterior (se comprueba al arrancar) |
| Imprescindibles (si falta una, **no arranca** y dice cuál) | `awk sed grep find sort head tail cut tr wc date stat sha256sum mkdir df id uname xargs` |
| Recomendadas (si faltan, avisa y lo registra) | util-linux: `lsblk`, `findmnt`, `blockdev`, `setsid`, `flock`; `timeout`. Sin `lsblk`/`findmnt` los módulos de discos y bloqueo quedan limitados y la comprobación de disco origen/destino compara sistemas de archivos. Con un `setsid` antiguo sin `-w` (util-linux < 2.25) se usa el control de trabajos de bash para aislar la herramienta |
| Privilegios | root para RAM, triaje, discos, VMs, contenedores y write blocker. Sin root arranca, lo avisa, ofrece relanzar con `sudo` y limita los módulos |
| Herramientas de terceros | Opcionales y por módulo, ver [Linux/herramientas/README.md](../Linux/herramientas/README.md). Si falta alguna, el módulo lo dice al usarlo |

## 2. Instalación

1. Copie la carpeta del proyecto a un **medio del examinador** (USB o disco externo), no al equipo analizado.
2. Coloque las herramientas en `Linux/herramientas/` (`bin/`, `uac/`, `lime/`), comprobando antes su hash.
3. En el equipo analizado, monte el medio y ejecute:

```bash
sudo bash /media/<medio>/AMBARDFIR/Linux/ambardfir.sh
```

Por defecto, las evidencias y los registros se escriben en `Evidencias/` dentro del proyecto. Puede indicarse otra raíz con `EVID_ROOT=/ruta sudo -E bash …`.

## 3. Uso

El menú y los flujos son los de Windows:

| Menú | Módulo | Comportamiento |
|---|---|---|
| 1 | RAM | AVML (detecta si usa el subcomando `acquire` o la interfaz antigua) o LiME (`.ko` del kernel exacto). Guarda los metadatos del sistema (`/proc/iomem`, kernel, boot ID). Un volcado de 0 bytes se elimina y se registra como ERROR. Destino en el disco del sistema: **aviso** con confirmación |
| 2 | Triaje | UAC con el perfil elegido. Avisa si no se volcó antes la RAM (RFC 3227). Destino en el disco del sistema: **bloqueado**. El veredicto (EXITO / PARCIAL / NO_VERIFICADO) se obtiene del log de UAC, no solo del código de salida |
| 3.1 | Imagen física | dc3dd, dcfldd, dd o ewfacquire (E01 con caso, evidencia y examinador). Detecta un origen con particiones montadas (adquisición en vivo) y pide confirmación. Destino en el mismo disco físico: **bloqueado**. Comprueba el tamaño (RAW) o ejecuta `ewfverify` (E01); contrasta el SHA-256 que la herramienta calculó al leer el origen con el de la imagen; relectura opcional del origen |
| 3.2 | Copia lógica | rsync (o tar si no hay rsync). Antes de copiar guarda un listado de metadatos del origen (mtime, ctime y atime). Los códigos 23/24 de rsync y 1/2 de tar se declaran PARCIAL |
| 3.3 | Cifrado | LUKS (con versión), BitLocker, APFS y los mapeos dm-crypt **abiertos**, que deben adquirirse antes de apagar |
| 4 | VMs | virsh: memoria (`dump --live --memory-only`) y discos con la definición XML; qemu-img o VBoxManage a RAW, con hash del origen antes y después; copia verificada de los archivos de cualquier hipervisor |
| 5 | Contenedores | docker o podman: `inspect`, `logs`, `diff`, procesos, imagen; `export` (con pausa opcional); `cp`; `exec ls` solo con aviso |
| 6 | Android | adb: propiedades, paquetes, logcat, hora del dispositivo; `pull -a`; bugreport |
| 7 | Write blocker | `blockdev --setro` sobre el disco y cada partición, verificado con `--getro`; avisa si hay sistemas de archivos montados |
| 8 / 9 / 0 | Registro de comandos, idioma, salir | Al salir se sella y se muestra el hash del último sello para el formulario de cadena de custodia |

Al terminar cada operación se pregunta el algoritmo de hash: MD5, SHA-1, SHA-256 (por defecto) o ninguno, con la decisión registrada. CTRL+C durante una adquisición **no** la interrumpe: pide confirmación y, solo si se confirma, termina el grupo de procesos de la herramienta y marca la evidencia como incompleta.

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
```

```bat
:: Sellos hechos en Linux y verificados en Windows:
Windows\Verificar-Sellos.bat "F:\Evidencias\CASO-01\Logs" "/media/usb/=F:\"
```

Códigos de salida: 0 correcto, 1 incidencias, 2 sin sellos. Una misma cadena puede contener sellos de ambos sistemas.

## 4. Pruebas

| Prueba | Qué cubre | Cómo |
|---|---|---|
| `Linux/Pruebas/test_estatico.sh` | Sintaxis bash, sin CRLF/BOM, funciones del menú y referencias definidas, sin funciones duplicadas, sin operaciones destructivas sobre dispositivos, `nombre_unico`, shellcheck (errores) | `bash Linux/Pruebas/test_estatico.sh` |
| `Linux/Pruebas/test_funcional.sh` | 32 pruebas en una carpeta temporal, sin root ni discos: saneado, destinos, diario, `acquire` (código real, argumentos sin interpretar), hash, testigo de parcial, sellos (modificación, truncado, borrado, edición, remapeo, concurrencia, CRLF), sesión completa y fin de entrada | `bash Linux/Pruebas/test_funcional.sh` |
| `Linux/Pruebas/test_interrupcion.sh` | CTRL+C real desde un terminal durante una adquisición. El pty lo crea `script` de util-linux o, si no existe, el módulo `pty` de python3. La herramienta simulada restablece SIGINT a su acción por defecto (`env --default-signal=INT`, coreutils 8.31+, o `timeout --foreground` en coreutils antiguo), como dc3dd, que instala su propio manejador. Responder N no la interrumpe. Responder S termina todo el grupo de procesos (también los nietos), devuelve 2 y registra ABORTADO. Se prueban los modos `setsid -w` y `set -m` | `bash Linux/Pruebas/test_interrupcion.sh`, en primer plano |
| `Linux/Pruebas/Test-SellosCruzados.ps1` | Cadena mixta Windows/Linux: cada sistema verifica los sellos del otro, ambos informan el mismo hash final y ambos detectan la misma manipulación | En Windows con WSL: `powershell -ExecutionPolicy Bypass -File Linux\Pruebas\Test-SellosCruzados.ps1` |

Resultados por distribución y pruebas reales: [INFORME_PRUEBAS.md §6](INFORME_PRUEBAS.md#6-versión-para-linux-29112026).

## 5. Limitaciones

1. **WSL.** En WSL, la memoria y los discos son los de la máquina virtual de WSL, no los de Windows. Un disco del equipo solo es visible tras `wsl --mount <disco> --bare` desde Windows. Las pruebas reales del proyecto se hicieron en WSL: con dispositivos loop sobre archivos de prueba, con un disco SCSI de WSL (un VHDX de prueba montado con `wsl --mount --vhd --bare`) y con la memoria de la VM de WSL. **No se ha probado sobre un Linux instalado en hardware físico ni con discos físicos.**
2. **Write blocker por software.** `blockdev --setro` marca el dispositivo en el kernel. No sustituye a un bloqueador físico, no protege frente al firmware y se pierde al desconectar o reiniciar. Debe aplicarse **antes** de montar: un sistema de archivos ya montado en lectura y escritura puede seguir escribiendo.
3. **Motor de hash.** Si `Linux/herramientas/bin` no contiene un `sha256sum` estático, se usa el del sistema analizado. Se declara en el arranque y en el diario.
4. **Volcado en vivo.** Un volcado de RAM de un sistema en ejecución no es atómico (*smear*), y se declara en el diario y en los metadatos. Un kernel con *lockdown* o sin `/proc/kcore` puede impedir AVML; en ese caso queda registrado como ERROR, sin archivo.
5. **dd** se detiene en el primer error de lectura (sin `conv=noerror,sync`, que rellenaría y desalinearía la imagen). Para discos dañados, use dc3dd o ewfacquire.
6. **Detección de cifrado.** Se basa en firmas (`blkid`). VeraCrypt y TrueCrypt no tienen cabecera reconocible: un volumen sin firma puede ser uno de ellos.
7. **Comparación de disco origen/destino.** Usa el disco físico que informa `lsblk`. En sistemas de archivos sin dispositivo de bloque (red, 9p, drvfs de WSL, overlay) compara el sistema de archivos y lo registra.
8. **Imágenes mínimas.** Algunas imágenes de WSL no traen utilidades básicas: Fedora 44/45 no trae `awk` (AMBARDFIR no arranca hasta instalar `gawk`), openSUSE Leap 16.1, Tumbleweed y SLES 16.1 no traen `lsblk` ni `findmnt` (paquete `util-linux-systemd`), y varias no traen `hostname`, en cuyo caso se usa `uname -n`.
9. **Probado en real, con límites.** LiME, libvirt/KVM, podman y adb se probaron en WSL contra una VM KVM de prueba, un contenedor alpine y el **emulador** de Android (imagen AOSP de prueba, sin datos personales). **No se ha probado:** VBoxManage, el motor docker (se probó podman, que usa los mismos subcomandos), un teléfono Android físico ni un dispositivo con root.
10. **LiME y MODVERSIONS.** El `.ko` tiene que llevar las CRC de símbolos del kernel exacto. Compilado con las cabeceras de la distribución funciona. En WSL, cuyo kernel no trae `Module.symvers` y se compiló con GCC 13, hubo que tomar las CRC del kernel en ejecución (véase [INFORME_PRUEBAS.md §6](INFORME_PRUEBAS.md#6-versión-para-linux-29112026)). Un módulo con CRC distintas no carga, y AMBARDFIR lo registra como ERROR, sin archivo.
11. **Nombres de las copias.** Si en la carpeta de evidencia ya hay un archivo con el mismo nombre base (`prueba.vmx` y `prueba.nvram`), la copia recibe la hora UTC en el nombre (`prueba_<UTC>.vmx`). El nombre y la ruta originales quedan en su `.sha256.txt`. Nunca se sobrescribe.
12. **adb sin permiso.** `adb pull` de una carpeta que el usuario shell de Android no puede leer termina con código 0 y "0 files pulled". AMBARDFIR lo registra como AVISO ("0 archivos copiados") y no crea evidencia vacía.
