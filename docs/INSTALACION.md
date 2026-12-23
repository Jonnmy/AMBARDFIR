# Instalación (Windows)

AMBARDFIR no se instala. Es una carpeta que llevas en tu USB o disco externo y ejecutas desde ahí.
No toca el registro de Windows (salvo el bloqueo de escritura, que usa `Set-Disk`) y no necesita
nada más que las herramientas de terceros.

Esto es para Windows. Para Linux mira [LINUX.md](LINUX.md#2-instalación).

## 1. Prepara el medio

- Usa un USB o disco externo en NTFS o exFAT con espacio para la evidencia. Si quieres, puedes
  tener las herramientas en uno y la evidencia en otro.
- Copia el proyecto a una ruta corta en la raíz, por ejemplo `E:\AMBARDFIR\`.
- La ruta no puede tener `!`. Si la tiene, AMBARDFIR no arranca. Evita también `%` y `^`: la carpeta
  donde se guarda la evidencia no puede llevar ninguno de los tres.
- Evita carpetas muy profundas: KAPE trae archivos con nombres muy largos.

## 2. Pon las herramientas

El repo no trae las herramientas de terceros. Bájalas de su web oficial y ponlas en la carpeta que
indica [HERRAMIENTAS_TERCEROS.md](HERRAMIENTAS_TERCEROS.md). Solo hacen falta las de los módulos que
vayas a usar. (Si tienes el paquete completo de la entrega, `Windows\Sistema\herramientas\` ya
viene lista.)

Para comprobar que son las mismas versiones con las que lo probé:

```
powershell -NoProfile -ExecutionPolicy Bypass -File Pruebas\Verificar-Herramientas.ps1
```

Si usas otras versiones no van a coincidir con el manifiesto. No pasa nada, pero apúntalo. De
todos modos, cada sesión guarda un `Herramientas_SHA256_<fecha>.txt` con los hashes de lo que se
usó de verdad.

## 3. Prueba que todo funciona (opcional)

```
powershell -NoProfile -ExecutionPolicy Bypass -File Pruebas\Test-Estatico.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File Pruebas\Test-Funcional.ps1
```

No adquieren nada, no piden administrador y trabajan en una carpeta temporal. El funcional tarda
unos 5 minutos.

## 4. Desinstalar

Borra la carpeta. Si usaste el bloqueo de escritura (menú 7), desbloquea antes el disco con la
opción 2 de ese menú. El disco se queda en solo lectura aunque cierres AMBARDFIR.
