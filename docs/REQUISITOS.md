# Requisitos (Windows)

Para la versión de Linux, ver [LINUX.md](LINUX.md#1-requisitos).

## Sistema operativo

| Entorno | Estado |
|---|---|
| Windows 11 Pro (build 26300), PowerShell 5.1 | Probado: pruebas automáticas y adquisiciones reales, con y sin administrador ([INFORME_PRUEBAS.md](INFORME_PRUEBAS.md)) |
| Windows 10 x64 | Usado con la v3.0 (VMware y Docker). La v3.1 no se ha probado ahí |
| Windows 7 y 8.1, PowerShell 2.0 a 4.0 | Sin probar. Hay rutas alternativas, pero dos scripts auxiliares necesitan PowerShell 3.0 y 5.0 |
| Windows XP y Vista | No se afirma compatibilidad |
| Windows Server | Sin probar; AMBARDFIR lo identifica como «Windows 10/11» |
| ARM64 | Sin probar |

## Privilegios

Hacen falta permisos de administrador para el volcado de RAM, la imagen de disco, KAPE, el bloqueo de escritura y
Hyper-V. Sin ellos AMBARDFIR arranca con esos módulos limitados y lo indica.

## Dependencias del sistema (componentes de Windows)

- `cmd.exe`, `reg.exe`, `find.exe`, `findstr.exe`, `robocopy.exe`, `choice.exe`, `timeout.exe` (con alternativa `ping`).
- PowerShell: control de CTRL+C, sellos, comparación de la copia lógica y relectura del origen. Sin PowerShell esas
  funciones no están disponibles.
- Módulos de PowerShell `Storage` (Windows 8 o posterior) e `Hyper-V` (solo para VMs de Hyper-V).
- Opcionales: Docker (módulo 5), VMware Workstation y VirtualBox. De VirtualBox se usa antes el
  instalado; de VMware, antes el de la carpeta de herramientas.

## Herramientas de terceros

Ver [HERRAMIENTAS_TERCEROS.md](HERRAMIENTAS_TERCEROS.md) (versiones, origen, licencia y manifiesto SHA-256).

## Dónde colocarlo

- En un medio externo del examinador, no en el equipo analizado.
- En una ruta corta: KAPE contiene rutas internas de unos 150 caracteres.
- Sin `!` en la ruta (AMBARDFIR no arranca). Se admiten espacios, tildes, `ñ`, `&`, `'` y paréntesis. Con `%` o `^`
  arranca, pero la evidencia no se puede guardar dentro de esa ruta.
