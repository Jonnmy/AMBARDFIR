# AMBARDFIR en Linux

`Linux/ambardfir.sh` hace lo mismo que `Windows\AMBARDFIR.bat` con herramientas de Linux. Está escrito en bash y no
usa el gestor de paquetes de ninguna distribución.

## 1. Requisitos

- **bash 4.0 o posterior.**
- **Utilidades imprescindibles:** `awk sed grep find sort head tail cut tr wc date stat sha256sum mkdir df id uname
  xargs realpath`, en sus versiones GNU. Se comprueban al arrancar: si falta una, AMBARDFIR no arranca y dice cuál.
  BusyBox no basta, porque se usan opciones como `realpath -m` o `find -printf`.
- **Utilidades recomendadas:** `lsblk`, `findmnt`, `blockdev`, `setsid`, `flock` y `timeout`. Si faltan, lo avisa y lo
  registra. Sin `lsblk` ni `findmnt`, los módulos de discos y de bloqueo quedan limitados.
- **root** para RAM, triaje, imagen de disco, VMs, contenedores y bloqueo de escritura. Sin root ofrece relanzarse con
  `sudo`. La copia lógica y la comprobación de cifrado funcionan sin root, pero solo con lo que ese usuario puede leer:
  la de cifrado hay que hacerla con root.
- **Herramientas de terceros**, según el módulo: ver [Linux/herramientas/README.md](../Linux/herramientas/README.md).

## 2. Instalación

1. Copia la carpeta del proyecto a tu USB o disco externo, no al equipo que vas a analizar.
2. Pon las herramientas en `Linux/herramientas/` (`bin/`, `uac/`, `lime/`), comprueba antes su hash y dales permiso de
   ejecución. Sin ese permiso AMBARDFIR no las usa.
3. En el equipo que vas a analizar, monta el medio y ejecuta:

```bash
sudo bash /media/<medio>/AMBARDFIR/Linux/ambardfir.sh
```

Las evidencias y los registros se guardan en `Evidencias/`, dentro del proyecto. Para usar otra carpeta:

```bash
sudo EVID_ROOT=/ruta/evidencias bash /media/<medio>/AMBARDFIR/Linux/ambardfir.sh
```

## 3. Uso

El menú principal es el de Windows; los submenús cambian. En todas las adquisiciones se calcula el SHA-256; MD5 y
SHA-1 se pueden añadir, salvo al copiar los discos o los archivos de una VM. Nunca se sobrescribe una evidencia: si
el nombre existe, la nueva lleva la hora UTC.

<p align="center">
  <img src="img/terminal.svg" alt="Texto del arranque de AMBARDFIR en Debian 13: revisión de herramientas y menú principal" width="720">
</p>
<p align="center"><em>Texto del arranque en Debian 13 (WSL 2), abreviado y pasado a SVG. No es una captura de pantalla.</em></p>

### 1. Memoria RAM

- **AVML**, con su interfaz actual o la antigua, o **LiME**, con el módulo `.ko` del kernel exacto.
- Guarda también los metadatos del sistema: `/proc/iomem`, kernel e identificador de arranque.
- Un volcado de 0 bytes se elimina y consta como ERROR. Uno más pequeño que la memoria queda PARCIAL.
- Si el destino está en el disco del sistema, avisa y pide confirmación.

### 2. Triaje

- **UAC**, con el perfil elegido. Avisa si no se volcó antes la RAM.
- Un destino en el disco del sistema se bloquea.
- El resultado (EXITO, PARCIAL o NO_VERIFICADO) se toma del log de UAC, no solo del código de salida.

### 3. Discos, copia lógica y cifrado

**Imagen de disco o partición** con dc3dd, dcfldd, dd o ewfacquire (E01):

- Un destino en el mismo disco físico se bloquea, también a través de LVM, LUKS o md.
- Si el origen tiene particiones montadas, avisa y pide confirmación.
- Comprueba el tamaño de la imagen RAW, o ejecuta `ewfverify` con un E01. Sin `ewfverify` queda NO_VERIFICADO.
- Compara la imagen con el hash que la herramienta calculó al leer el origen.
- Si quedaron sectores ilegibles, la imagen es PARCIAL y no se relee el origen.
- En otro caso relee el origen y lo compara: con dd siempre; con las demás se pregunta (Sí por defecto), salvo en
  un E01 sin `ewfverify`, que no se relee. Con un origen en uso y escribible esa comparación no es posible: se
  indica, y con dd la imagen queda NO VERIFICADA.
- Si algo no coincide, la imagen no se da por completada.

**Copia lógica** de una carpeta con rsync, o con tar si no hay rsync:

- Antes de copiar guarda las fechas y el SHA-256 de cada archivo del origen. Después hace la misma lista de la copia y
  las compara.
- Solo es COMPLETA si coinciden todos los archivos. Si no, queda PARCIAL con el recuento de distintos, ausentes,
  sobrantes e ilegibles. Si una lista no se pudo terminar y nada sale distinto, queda NO VERIFICADA.

**Cifrado:** detecta LUKS, BitLocker, APFS y los volúmenes dm-crypt abiertos, que hay que adquirir antes de apagar.

### 4. Máquinas virtuales

- **KVM/QEMU** con `virsh`: memoria de la VM en marcha, discos y definición XML. Si un disco es un snapshot externo,
  se copia también su disco base. Un disco de bloque o de red se declara no copiado y la copia queda PARCIAL.
- **Conversión a RAW** con qemu-img o VBoxManage, con el hash del origen antes y después.
- **Copia de los archivos** de una VM de cualquier hipervisor, con sus nombres y subcarpetas. Un disco físico o de otra
  carpeta citado en un `.vmx`, `.vbox` o `.vmdk` se declara no copiado y la copia queda PARCIAL. La base de un
  `.qcow2` guardada en otra carpeta no se detecta.

### 5. Contenedores

Docker o Podman. Guarda `inspect`, `logs`, `diff`, procesos y los metadatos de la imagen (no la imagen); exporta el
contenedor (con pausa opcional) y copia rutas concretas. Listar archivos usa `exec`, que modifica el contenedor, y
se avisa antes.

### 6. Android

Con `adb`: propiedades, paquetes, logcat, hora del dispositivo, `pull` comparado con la lista de archivos del
dispositivo, y bugreport.

### 7. Bloqueo de escritura

`blockdev --setro` sobre el disco y cada partición, comprobado con `--getro`. Avisa si hay sistemas de archivos montados.

### Interrupciones

- **CTRL+C durante una adquisición** no la corta: pide confirmación. Si se confirma, termina la herramienta y marca la
  evidencia como incompleta.
- **CTRL+C fuera de una adquisición** (cálculo de hash, relectura, menús) corta la operación, la deja como INCOMPLETA y
  pregunta si se cierra la sesión.
- **TERM o HUP** terminan la herramienta en curso, lo registran y sellan antes de salir.

### Bloqueo entre sistemas

Windows y Linux no pueden sellar a la vez la misma carpeta: los dos usan el archivo `Forensic_Seals.lock`. Se espera
hasta 60 segundos (`AMB_SEAL_LOCK_WAIT`); si no se consigue, el sello no se escribe y se registra el error. Un cerrojo
de más de 300 segundos se considera abandonado: se elimina y se anota en el sello.

### Registros

Los archivos se llaman igual que en Windows. El diario y los sellos tienen el mismo formato; el registro de comandos y
el inventario guardan los datos de otra forma:

- `Logs/Forensic_Journal_Global.log` y `Forensic_Journal.log` en cada carpeta de evidencia;
- `Forensic_Commands.log`, con el comando exacto, versión, UTC, duración y código real;
- `Herramientas_SHA256_<UTC>.txt`;
- `Forensic_Seals.jsonl`.

### Verificación de los sellos

```bash
bash Linux/verificar_sellos.sh /media/usb/Evidencias/CASO-01/Logs
# Si algo se guardó aparte, el cambio de ruta va detrás:
bash Linux/verificar_sellos.sh /mnt/f/Copia/CASO-01/Logs 'E:\AMBARDFIR\Logs\=/mnt/f/Registros/'
# Además, comparar el hash del último sello con el anotado en el formulario de custodia:
bash Linux/verificar_sellos.sh /media/usb/Evidencias/CASO-01/Logs --esperado <hash de 64 hex>
```

Sirve igual para los sellos hechos en Windows, y `Windows\Verificar-Sellos.bat` para los de Linux: solo hay que indicar
la carpeta `Logs`. Se comprueban siempre los archivos de esa carpeta, también en una copia. Lo que se selló fuera de ella
se busca en su ruta original y se avisa.

Si la sesión se hizo con `sudo` en un medio ext4 o similar, la carpeta es de root: verifica también con `sudo`.

Códigos de salida: 0 correcto, 1 incidencias (con `--esperado`, también si el hash del último sello no es el
anotado), 2 sin sellos o uso incorrecto. Una misma cadena puede contener sellos de ambos sistemas.

## 4. Pruebas

```bash
bash Linux/Pruebas/test_estatico.sh       # sintaxis, referencias y shellcheck si está instalado
bash Linux/Pruebas/test_funcional.sh      # 71 pruebas en una carpeta temporal, sin root ni discos
bash Linux/Pruebas/test_interrupcion.sh   # CTRL+C real desde un terminal, en primer plano
```

Las funcionales usan `lsblk`, `docker`, `adb` y `VBoxManage` simulados. La compatibilidad de sellos con Windows se
prueba desde Windows, con WSL:

```bat
powershell -NoProfile -ExecutionPolicy Bypass -File Linux\Pruebas\Test-SellosCruzados.ps1 -Distro Debian
```

Los resultados por distribución y las adquisiciones reales están en
[INFORME_PRUEBAS.md](INFORME_PRUEBAS.md#6-versión-para-linux-29112026). Lo que comprueba cada prueba está en los
comentarios de los propios scripts.

## 5. Limitaciones

1. **WSL.** En WSL, la memoria y los discos son los de la máquina virtual de WSL, no los de Windows. Un disco del
   equipo solo es visible tras `wsl --mount <disco> --bare` desde Windows. Las pruebas reales del proyecto se
   hicieron en WSL: con dispositivos loop sobre archivos de prueba, con un disco SCSI de WSL (un VHDX de prueba
   montado con `wsl --mount --vhd --bare`) y con la memoria de la VM de WSL. **No se ha probado sobre un Linux
   instalado en hardware físico ni con discos físicos.**
2. **Bloqueo de escritura por software.** `blockdev --setro` marca el dispositivo en el kernel. No sustituye a un
   bloqueador físico, no protege frente al firmware y se pierde al desconectar o reiniciar. Debe aplicarse
   **antes** de montar: un sistema de archivos ya montado en lectura y escritura puede seguir escribiendo.
3. **Motor de hash.** Si `Linux/herramientas/bin` no contiene un `sha256sum` estático, se usa el del sistema
   analizado. Se declara en el arranque y en el diario.
4. **Volcado en vivo.** Un volcado de RAM de un sistema en ejecución no es atómico (*smear*), y se declara en el
   diario y en los metadatos. Un kernel con *lockdown* o sin `/proc/kcore` puede impedir AVML; en ese caso queda
   registrado como ERROR, sin archivo.
5. **dd** se detiene en el primer error de lectura (sin `conv=noerror,sync`, que rellenaría y desalinearía la
   imagen); se registra en el diario y la imagen corta queda PARCIAL. Para discos dañados, usa dc3dd o ewfacquire.
   La relectura de verificación lee el origen completo otra vez: tarda lo mismo que la adquisición.
6. **Detección de cifrado.** Se basa en firmas (`blkid`). VeraCrypt y TrueCrypt no tienen cabecera reconocible: un
   volumen sin firma puede ser uno de ellos.
7. **Comparación de disco origen/destino.** Usa los discos de nivel superior que informa `lsblk -s` (un LV de LVM,
   un mapeo LUKS o un md sobre una partición se resuelven hasta sus discos; si comparten alguno, es el mismo
   disco). La comprobación se hace sobre la carpeta existente más cercana, antes de crear nada en el destino. Si no
   se puede saber en qué disco está el destino (red, 9p, drvfs de WSL, overlay, o si faltan `lsblk` o `findmnt`),
   con una carpeta de origen se comparan los sistemas de archivos, pero **en la imagen de disco la comprobación no
   se aplica**: queda registrado y el operador debe asegurarse de que el destino es otro disco. En la memoria y los
   discos de KVM, los contenedores y Android no se comprueba el destino.
8. **Imágenes mínimas.** Algunas imágenes de WSL no traen utilidades básicas: Fedora 44/45 no trae `awk` (AMBARDFIR
   no arranca hasta instalar `gawk`), openSUSE Leap 16.1, Tumbleweed y SLES 16.1 no traen `lsblk` ni `findmnt`
   (paquete `util-linux-systemd`), y varias no traen `hostname`, en cuyo caso se usa `uname -n`.
9. **Sin probar.** VBoxManage, un teléfono Android físico, un dispositivo con root y un destino dentro de un LUKS
   abierto. KVM, Docker, Podman y adb se probaron en WSL con una VM, contenedores y un emulador de prueba. Los
   cambios de la v3.1.2 a la v3.1.4 se probaron en Debian 13, Ubuntu 24.04, Oracle Linux 7.9, Fedora 45 y Arch, no
   en las otras 19 distribuciones, y con ellos no se repitieron la RAM (AVML y LiME) ni el triaje (UAC).
10. **LiME y MODVERSIONS.** El `.ko` tiene que llevar las CRC de símbolos del kernel exacto. Compilado con las
    cabeceras de la distribución funciona. En WSL, cuyo kernel no trae `Module.symvers` y se compiló con GCC 13,
    hubo que tomar las CRC del kernel en ejecución (véase
    [INFORME_PRUEBAS.md](INFORME_PRUEBAS.md#6-versión-para-linux-29112026)). Un módulo con CRC distintas no carga,
    y AMBARDFIR lo registra como ERROR, sin archivo. Que LiME salga como disponible en la revisión inicial solo
    quiere decir que hay un `.ko` con el nombre de ese kernel.
11. **Nombres de las copias.** Los archivos de una VM conservan su nombre y su subcarpeta, salvo los caracteres no
    válidos en Windows, que pasan a `_`, y los nombres de más de 64 caracteres, que se recortan. Si el nombre ya
    existe en la evidencia, la copia recibe la hora UTC (`prueba_<UTC>.vmx`). El nombre y la ruta originales quedan
    en su `.sha256.txt`. Nunca se sobrescribe.
12. **adb sin permiso.** `adb pull` de una carpeta que el usuario shell de Android no puede leer termina con código
    0 y "0 files pulled". AMBARDFIR lo registra como AVISO ("0 archivos copiados") y no crea evidencia vacía. Si
    solo falta una parte, la copia queda PARCIAL; si no se pudo sacar la lista del dispositivo para compararla, NO
    VERIFICADA.
