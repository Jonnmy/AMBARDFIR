# Manual de uso — AMBARDFIR v3.1

Recorrido por la versión de Windows. La de Linux tiene los mismos menús y flujos, con sus propias
herramientas: ver [LINUX.md](LINUX.md#3-uso).

## 1. Arranque

1. Ejecute `Windows\AMBARDFIR.bat` desde el medio del examinador. Pedirá elevación (UAC).
   Si se rechaza, continúa en modo degradado y lo indica (RAM, disco, KAPE y bloqueo de escritura
   no estarán disponibles).
2. Elija idioma (1 Español / 2 English).
3. La pantalla de arranque detecta el entorno (versión de Windows, administrador, PowerShell,
   hipervisores, Docker, ADB, motor de hash…) y lo registra.
4. **Identificación del caso**: `Caso #`, `Evidencia #` y `Examinador`. Con estos datos se crea
   `Evidencias\<CASO>\<EVIDENCIA>\` y la ficha `Evidencias\<CASO>\Caso.txt`. Si se dejan vacíos se
   usa `SIN_CASO` / `SIN_ID` (desaconsejado: dificulta la trazabilidad).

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

Orden recomendado (orden de volatilidad, RFC 3227): RAM (1) → triaje en vivo (2) → discos (3).
Bloquee la escritura (7) **antes** de imagenar un disco que no sea el del sistema.

## 3. Flujos principales

**RAM (1)**: elija DumpIt o WinPmem → destino → nombre del archivo. Desde v3.1:
- si el destino está en el volumen del sistema analizado, se advierte y se pide confirmación;
- si el nombre ya existe en el destino (incluidos los `.bin/.json` de DumpIt), se rechaza; el
  valor por defecto pasa a ser `memdump_<fechaUTC>.raw`.
La herramienta carga un driver de kernel: es una alteración del sistema vivo que se declara en el diario.

**Disco (3 → 1 o 2)**: seleccione el disco o la partición → estado del origen (vivo/estático) →
destino (no puede estar en el mismo disco) → nombre (se rechaza si la carpeta ya contiene archivos)
→ herramienta (dc3dd, dd, ewfacquire, FTK Imager) → formato/segmentación → hash.

**Copia lógica (3 → 3)**: navegue hasta el archivo/carpeta → destino (advertencia si es el mismo
volumen) → nombre (se rechaza si ya existe) → metadatos de custodia → robocopy (`/R:1 /W:1`). Si
robocopy falla a medias, la copia queda marcada como **PARCIAL** (`<nombre>_COPIA_PARCIAL.txt`) y
se ofrece hashear lo copiado.

**Triaje (2)**: KapeTriage, SANS_Triage u otro target → origen → destino (advertencia si coincide
con el origen) → contenedor `.vhdx` o `.zip`. Es **triaje**, no una adquisición completa.

**VMs (4)**: VMware, VirtualBox o Hyper-V → memoria, disco o clon completo; opción de conversión
con qemu-img. Las acciones que alteran la VM (suspender, snapshot, detener) se confirman y se
registran. La conversión de formato produce un **artefacto derivado**, no una adquisición.

**Docker (5)** y **ADB (6)**: adquisición lógica. Navegar un contenedor vivo ejecuta `docker exec`
dentro de él (alteración declarada); ADB requiere depuración USB autorizada en el dispositivo.

## 4. Registros que genera

En `Evidencias\<CASO>\Logs\`:

| Archivo | Contenido |
|---|---|
| `Forensic_Journal_Global.log` | Diario de la sesión, marcas UTC, host, cuenta, decisiones del operador |
| `Forensic_Commands.log` | Cada comando externo: línea exacta, versión, código de salida real, inicio/fin, duración |
| `Herramientas_SHA256_<fecha>.txt` | Inventario por sesión: versión y SHA-256 de cada herramienta **y del propio código** |
| `Forensic_Seals.jsonl` | Sellos encadenados de los registros (v3.1) |

En cada carpeta de evidencia: `Forensic_Journal.log`, los informes de hash y los logs de la herramienta.

## 5. Sellado y verificación de los registros (v3.1)

Tras cada adquisición y al salir, AMBARDFIR emite un sello y muestra su hash, p. ej.:

```
[i] Sello de registros n.3: 4f1c…e09a
```

**Anote el hash del último sello en el formulario de cadena de custodia.** Para verificar:

```
Windows\Verificar-Sellos.bat "E:\AMBARDFIR\Evidencias\CASO-01\Logs"
Windows\Verificar-Sellos.bat "F:\Copia\CASO-01\Logs" "E:\AMBARDFIR\=F:\Copia\"   (si se movió)
```

El resultado `CORRECTO` significa que nada de lo sellado ha cambiado y que no falta ningún sello
intermedio; compare el hash final con el anotado. Ver qué **no** garantiza en
[LIMITACIONES.md](LIMITACIONES.md).

## 6. Salir

Use la opción `0`. No cierre la ventana durante una adquisición: CTRL+C está protegido con una
confirmación, pero cerrar la ventana interrumpe la herramienta y puede dejar una VM suspendida, un
snapshot temporal o un archivo parcial.
