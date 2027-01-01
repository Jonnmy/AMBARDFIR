# Requisitos e instalación (Windows)

AMBARDFIR no se instala: es una carpeta que se lleva en un USB o disco externo y se ejecuta desde ahí. Para
Linux, ver [LINUX.md](LINUX.md).

## 1. Requisitos

| Entorno | Estado |
|---|---|
| Windows 11 Pro (build 26300), PowerShell 5.1 | Probado: pruebas automáticas y adquisiciones reales, con y sin administrador ([INFORME_PRUEBAS.md](INFORME_PRUEBAS.md)) |
| Windows 10 x64 | Usado con la v3.0 (VMware y Docker). La v3.1 no se ha probado ahí |
| Windows 7 y 8.1, PowerShell 2.0 a 4.0 | Sin probar. Hay rutas alternativas, pero dos scripts auxiliares necesitan PowerShell 3.0 y 5.0 |
| Windows XP y Vista | No se afirma compatibilidad |
| Windows Server | Sin probar; AMBARDFIR lo identifica como «Windows 10/11» |
| ARM64 | Sin probar |

**Permisos.** Hace falta ser administrador para el volcado de RAM, la imagen de disco, KAPE, el bloqueo de escritura y
Hyper-V. Sin serlo, AMBARDFIR arranca con esos módulos limitados y lo indica.

**Componentes de Windows:**

- `cmd.exe`, `reg.exe`, `find.exe`, `findstr.exe`, `robocopy.exe`, `choice.exe`, `timeout.exe` (con alternativa `ping`).
- PowerShell: control de CTRL+C, sellos, comparación de la copia lógica y relectura del origen. Sin PowerShell esas
  funciones no están disponibles.
- Módulos de PowerShell `Storage` (Windows 8 o posterior) e `Hyper-V` (solo para VMs de Hyper-V).
- Opcionales: Docker (módulo 5), VMware Workstation y VirtualBox. De VirtualBox se usa antes el
  instalado; de VMware, antes el de la carpeta de herramientas.

## 2. Preparar el medio

- Usa un disco externo en NTFS o exFAT, con espacio para la evidencia, y no el equipo analizado. Las herramientas y la
  evidencia pueden ir en medios distintos.
- Copia el proyecto a una ruta corta, por ejemplo `E:\AMBARDFIR\`. KAPE trae rutas internas de unos 150 caracteres y en
  una carpeta profunda dan problemas.
- La ruta no puede llevar `!`: AMBARDFIR no arranca. Con `%` o `^` arranca, pero la evidencia no se puede guardar dentro
  de esa ruta. Se admiten espacios, tildes, `ñ`, `&`, `'` y paréntesis.

## 3. Poner las herramientas

El repositorio no incluye las herramientas de terceros. Descarga las de los módulos que vayas a usar y ponlas en
la carpeta que indica [HERRAMIENTAS_TERCEROS.md](HERRAMIENTAS_TERCEROS.md), que trae también sus versiones y licencias.
HashMyFiles hace falta siempre: sin él no se calculan los hashes.

Para compararlas con las versiones usadas en las pruebas:

```bat
powershell -NoProfile -ExecutionPolicy Bypass -File Pruebas\Verificar-Herramientas.ps1 -Manifest Pruebas\MANIFIESTO_HERRAMIENTAS_SHA256.txt
```

Con otras versiones, o si faltan algunas, el script lo indica. No impide usar AMBARDFIR, pero conviene anotarlo. En
cada sesión, con la primera adquisición o al entrar en los menús 4, 5 o 6, se guarda un
`Herramientas_SHA256_<fecha>.txt` con el inventario.

## 4. Comprobar que funciona (opcional)

```bat
powershell -NoProfile -ExecutionPolicy Bypass -File Pruebas\Test-Estatico.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File Pruebas\Test-Funcional.ps1
```

No adquieren nada, no piden administrador y trabajan en una carpeta temporal. Las funcionales tardan varios
minutos.

## 5. Desinstalar

Guarda antes la carpeta `Evidencias\` y borra el resto. Si bloqueaste un disco con el menú 7, desbloquéalo primero
con la opción 2 de ese menú: el bloqueo sigue activo aunque cierres AMBARDFIR.
