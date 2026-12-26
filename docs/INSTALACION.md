# Instalación (Windows)

AMBARDFIR no se instala: es una carpeta que se lleva en un USB o disco externo y se ejecuta desde ahí. Para
Linux, ver [LINUX.md](LINUX.md#2-instalación).

## 1. Preparar el medio

- Usa un disco externo en NTFS o exFAT, con espacio para la evidencia. Las herramientas y la evidencia pueden ir
  en medios distintos.
- Copia el proyecto a una ruta corta, por ejemplo `E:\AMBARDFIR\`. KAPE trae archivos con nombres muy largos y en
  una carpeta profunda dan problemas.
- La ruta no puede llevar `!`: AMBARDFIR no arranca. Tampoco `%` ni `^` si vas a guardar la evidencia dentro.

## 2. Poner las herramientas

El repositorio no incluye las herramientas de terceros. Descarga las de los módulos que vayas a usar y ponlas en
la carpeta que indica [HERRAMIENTAS_TERCEROS.md](HERRAMIENTAS_TERCEROS.md). HashMyFiles hace falta siempre: sin él
no se calculan los hashes.

Para compararlas con las versiones usadas en las pruebas:

```bat
powershell -NoProfile -ExecutionPolicy Bypass -File Pruebas\Verificar-Herramientas.ps1
```

Con otras versiones, o si faltan algunas, el script lo indica. No impide usar AMBARDFIR, pero conviene anotarlo. En
cada sesión, con la primera adquisición o al entrar en los menús 4, 5 o 6, se guarda un
`Herramientas_SHA256_<fecha>.txt` con el inventario.

## 3. Comprobar que funciona (opcional)

```bat
powershell -NoProfile -ExecutionPolicy Bypass -File Pruebas\Test-Estatico.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File Pruebas\Test-Funcional.ps1
```

No adquieren nada, no piden administrador y trabajan en una carpeta temporal. Las funcionales tardan varios
minutos.

## 4. Desinstalar

Guarda antes la carpeta `Evidencias\` y borra el resto. Si bloqueaste un disco con el menú 7, desbloquéalo primero
con la opción 2 de ese menú: el bloqueo sigue activo aunque cierres AMBARDFIR.
