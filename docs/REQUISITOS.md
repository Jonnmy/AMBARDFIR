# Requisitos

## Sistema operativo

| Entorno | Estado |
|---|---|
| Windows 11 Pro (build 26300), PowerShell 5.1, sin elevación | **Probado** (pruebas estáticas y funcionales, ver INFORME_PRUEBAS) |
| Windows 11 Pro (build 26300), PowerShell 5.1, **con elevación** | **Probado con adquisiciones reales** (RAM, USB, bloqueo de escritura, E01, copia lógica, discos virtuales; INFORME_PRUEBAS §5). KAPE 1.3.0.2 no copia nada en este build (RawDiskLib: "Solicitud no compatible") |
| Windows 10 x64 | Usado por el autor con los módulos de VMware y Docker (consta en sus registros); no se ha vuelto a probar en la v3.1 |
| Windows 7/8.1, PowerShell 2.0–4.0 | **Compatibilidad teórica, no probada.** El código tiene rutas alternativas (sin `Get-Partition`, sin `Get-CimInstance`, sin colores ANSI, `var` eliminado del C# de Add-Type en v3.1), pero `Listar-DiscosVM.ps1` y `PreAdquisicion-Cifrado.ps1` usan `Get-Content -Raw`/`Get-CimInstance` (PS 3.0+) |
| Windows XP/Vista | Hay ramas de degradación en el código; **no se afirma compatibilidad** |
| Windows Server | No probado; el script lo etiqueta como "Windows 10/11" |
| ARM64 | DumpIt ARM64 incluido; resto no verificado |

## Privilegios

Administrador para: volcado de RAM, imagen de disco, KAPE, bloqueo de escritura, Hyper-V.
Sin elevación el framework arranca en modo degradado y lo indica.

## Dependencias del sistema (componentes de Windows)

- `cmd.exe`, `reg.exe`, `find.exe`, `findstr.exe`, `robocopy.exe`, `choice.exe`, `timeout.exe` (con alternativa `ping`).
- PowerShell 2.0+ (wrapper de CTRL+C, sellado, hashing alternativo). Sin PowerShell: modo degradado sin protección de CTRL+C y **sin sellado**.
- Módulos PowerShell `Storage` (Get-Disk/Set-Disk/Get-Partition, Windows 8+), `Hyper-V` (solo para VMs Hyper-V), `SecureBoot` (informativo).
- Opcionales del host: Docker Desktop/Engine (módulo 5), VMware Workstation/VirtualBox instalados (el framework prefiere los binarios instalados y usa los empaquetados como último recurso).

## Herramientas de terceros

Ver [HERRAMIENTAS_TERCEROS.md](HERRAMIENTAS_TERCEROS.md) (versiones, origen, licencia y manifiesto SHA-256).

## Ubicación de instalación

- En un **medio externo** del examinador (no en el equipo analizado).
- Ruta **corta** (KAPE contiene rutas internas de ~150 caracteres: durante la auditoría de la v3.1, 29 archivos superaban
  260 caracteres al colocar el proyecto en una carpeta profunda).
- **Sin `!`** en la ruta (el framework se niega a arrancar desde v3.1). `&`, `'`, paréntesis, espacios, tildes y ñ están
  soportados. Con `^` o `%` arranca, pero la evidencia no se puede guardar dentro de esa ruta: el destino no admite
  `!`, `%` ni `^`.

## Versión para Linux

Requisitos, distribuciones probadas y herramientas de la versión para Linux: [LINUX.md](LINUX.md).
