# Uso (Windows)

Cómo se usa la versión de Windows. La de Linux tiene el mismo menú principal, con otros submenús y herramientas: ver
[LINUX.md](LINUX.md#3-uso).

## 1. Arranque

1. Ejecuta `Windows\AMBARDFIR.bat` desde tu medio. Pide permisos de administrador (UAC). Sin ellos
   arranca igual, pero sin RAM, discos físicos, KAPE, Hyper-V ni bloqueo de escritura, y lo avisa.
2. Elige idioma (1 Español / 2 English).
3. Revisa el equipo (versión de Windows, si eres administrador, PowerShell, hipervisores, Docker,
   ADB, con qué calcula los hashes...) y lo muestra en pantalla. En el diario quedan la edición de
   Windows y algunas limitaciones, como que falte robocopy o el motor de hash.
4. Te pide `Caso #`, `Evidencia #` y `Examinador`. Con eso crea `Evidencias\<CASO>\<EVIDENCIA>\` y
   la ficha `Evidencias\<CASO>\Caso.txt`. Si se dejan vacíos usa `SIN_CASO` y `SIN_ID`, y después
   cuesta saber a qué caso pertenece cada cosa.

## 2. Menú principal

```
1. Volcado de Memoria RAM
2. Triage
3. Adquisición (Discos/Particiones)
4. Máquinas Virtuales
5. Docker
6. Dispositivos Android (ADB)
7. Write Blocker (Bloqueo/Desbloqueo de Escritura)
8. Ver Registro de Comandos Ejecutados
9. Idioma / Language
0. Salir
```

Lo normal es ir de lo más volátil a lo menos (RFC 3227): primero RAM (1), luego el triaje (2) y
al final los discos (3). Si vas a sacar la imagen de un disco que no es el del sistema, bloquéalo
antes con el 7.

## 3. Cada módulo

**RAM (1).** Eliges DumpIt o WinPmem, el destino y el nombre del archivo.
- Si el destino está en la unidad de Windows (normalmente `C:`), te avisa y te pide confirmar. Con otra
  partición del mismo disco no avisa.
- Si ya hay un archivo con ese nombre (incluidos los `.bin/.json` de DumpIt), no te deja. Por
  defecto propone `memdump.raw`; si ya existe, `memdump_<fechaUTC>.raw`.

Ten en cuenta que la herramienta carga un driver en el equipo. Eso cambia el sistema en vivo, y
queda anotado en el diario.

**Disco (3 → 1 o 2).** Eliges el disco o la partición, si está encendido o apagado, el destino (no puede ser el
mismo disco; si el origen es una partición, no puede ser esa partición) y el nombre (si la carpeta ya tiene
archivos, no te deja). Luego la herramienta: para un disco, dc3dd, dd, ewfacquire o FTK Imager; para una partición,
dd o ewfacquire. Con ewfacquire y FTK Imager se elige también el formato y si se parte la imagen. Al terminar
vuelve a leer el disco de origen y lo compara con la imagen: con dd siempre; con las demás te lo pregunta (Enter =
sí). Con un disco en uso esa comparación no es posible y se dice. Sin ser administrador, el disco no se puede
adquirir; con una partición, te avisa de que lo normal es que falle y te pregunta si lo intentas.

**Copia lógica (3 → 3).** Buscas el archivo o la carpeta, eliges destino (te avisa si es el mismo
volumen) y nombre, rellenas los datos de custodia y copia con robocopy (`/R:1 /W:1`). Antes de
copiar saca el SHA-256 de cada archivo del origen y al terminar lo compara con la copia: solo sale
COMPLETA si coincide todo. Si falta o cambia algo, la copia se marca como parcial
(`<nombre>_COPIA_PARCIAL.txt`) y se saca el hash de lo que sí se copió.

En todos los módulos se calcula el SHA-256 con HashMyFiles; solo eliges si añades MD5 o SHA-1. Si falta
HashMyFiles, avisa y deja anotado que no hay hash. La ruta de
destino no puede llevar `!`, `%` ni `^`.

**Triaje (2).** KapeTriage, SANS_Triage u otro target, el origen, el destino (no puede estar
en el volumen de origen) y el formato: `.vhdx` o `.zip`. Es un triaje, no una copia completa del disco.

**Máquinas virtuales (4).** VMware, VirtualBox o Hyper-V. Puedes sacar la memoria, el disco o la
VM entera, y convertir el formato con qemu-img. Si algo va a cambiar la VM (suspenderla, hacer un
snapshot, apagarla) te pide confirmar y lo anota. Una conversión de formato es una copia derivada,
no la adquisición original. La opción 5 mira si un disco virtual o una imagen RAW lleva cifrado (LUKS,
BitLocker, APFS…): solo lee, guarda un informe con su hash y necesita `qemu-img`.

**Docker (5) y Android (6).** Son copias lógicas. Si entras a mirar dentro de un contenedor
encendido se usa `docker exec`, que cambia el contenedor, y queda anotado. Para Android necesitas
la depuración USB activada y autorizada en el teléfono.

## 4. Registros

En `Evidencias\<CASO>\Logs\`:

| Archivo | Qué guarda |
|---|---|
| `Forensic_Journal_Global.log` | El diario de la sesión: horas UTC, equipo, usuario y lo que fuiste decidiendo |
| `Forensic_Commands.log` | Los comandos de adquisición: la línea exacta, la versión si se conoce, el código de salida real, inicio, fin y duración. El bloqueo de escritura queda en el diario |
| `Herramientas_SHA256_<fecha>.txt` | SHA-256 de cada herramienta y del propio AMBARDFIR, y la versión de algunas. Se crea con la primera adquisición o al entrar en los menús 4, 5 o 6 |
| `Forensic_Seals.jsonl` | Los sellos encadenados de los registros |

En cada carpeta de evidencia también quedan su `Forensic_Journal.log`, los informes de hash y los
logs de la herramienta que se usó. La copia lógica no tiene diario propio: lo suyo se anota en el del caso o,
si antes hubo otra adquisición en la sesión, en el de esa evidencia (ver [LIMITACIONES.md](LIMITACIONES.md)).

## 5. Sellos

Después de cada adquisición y al salir, AMBARDFIR sella los registros y te enseña el hash, algo así:

```
[i] Sello de registros n.3: 4f1c…e09a
```

Apunta el hash del último sello en el formulario de cadena de custodia. Para comprobarlo después:

```
Windows\Verificar-Sellos.bat "E:\AMBARDFIR\Evidencias\CASO-01\Logs"
Windows\Verificar-Sellos.bat "F:\Copia\Evidencias\CASO-01\Logs"
```

El segundo ejemplo es una copia. Se comprueban los archivos de la carpeta que indicas, aunque los originales sigan en
su sitio, y una nota dice dónde se sellaron. Copia la estructura entera, con `Evidencias\` y la carpeta `Logs\` de la
raíz. Si copias solo la carpeta del caso, el diario de la raíz se busca donde estaba y sale otra nota. Si lo guardaste
en otro sitio, añade detrás el cambio de ruta: `"E:\AMBARDFIR\Logs\=F:\Registros\"`. Si le falta el `=`, no
comprueba nada y da error.

El verificador muestra al final el hash del último sello, por si no se anotó al salir.

Si sale `CORRECTO`, nada de lo sellado cambió y no falta ningún sello por el medio. Compara el hash
final con el que apuntaste. Lo que los sellos no cubren está en [LIMITACIONES.md](LIMITACIONES.md).

## 6. Salir

Sal con la opción `0`. AMBARDFIR sella los registros y espera una tecla antes de cerrar, para que dé tiempo a
apuntar el hash. No cierres la ventana mientras adquiere: CTRL+C te pregunta antes de cortar,
pero cerrar la ventana corta la herramienta sin preguntar y puede dejar una VM suspendida, un
snapshot temporal o un archivo a medias.
