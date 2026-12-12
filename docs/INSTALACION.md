# Manual de instalación — AMBARDFIR v3.1

AMBARDFIR es **portable**: no se instala en el sistema, no escribe en el registro de Windows
(salvo la acción explícita del bloqueo de escritura, que usa `Set-Disk`) y no requiere
dependencias adicionales más allá de las herramientas de terceros.

Esta guía es para la versión de Windows. La de Linux se prepara de forma parecida y se describe en
[LINUX.md](LINUX.md#2-instalación).

## 1. Preparar el medio del examinador

1. Use un medio externo dedicado (USB/SSD) formateado en NTFS o exFAT con espacio suficiente
   para la evidencia, o separe herramientas (medio A) y evidencia (medio B).
2. Copie la carpeta del proyecto a una ruta **corta** en la raíz, p. ej. `E:\AMBARDFIR\`.
   - No use rutas con `!` (el framework se niega a arrancar).
   - Evite rutas profundas: KAPE contiene archivos con nombres muy largos.

## 2. Colocar las herramientas de terceros

El repositorio no incluye las herramientas de terceros. Obtenga cada una de su fabricante y
colóquela en la ruta que indica [HERRAMIENTAS_TERCEROS.md](HERRAMIENTAS_TERCEROS.md); basta con
las de los módulos que vaya a usar. (Si dispone del paquete completo local de la entrega, la
carpeta `Windows\Sistema\herramientas\` ya viene preparada.)

Para comprobar que los binarios son exactamente las versiones con las que se probó el framework:

```
powershell -NoProfile -ExecutionPolicy Bypass -File Pruebas\Verificar-Herramientas.ps1
```

Si usa otras versiones, el manifiesto no coincidirá: es esperable, pero debe documentarlo, y el
inventario `Herramientas_SHA256_<fecha>.txt` de cada sesión registrará los hashes reales.

## 3. Comprobar el entorno (opcional, recomendado)

```
powershell -NoProfile -ExecutionPolicy Bypass -File Pruebas\Test-Estatico.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File Pruebas\Test-Funcional.ps1
```

Las pruebas no adquieren nada, no piden elevación y trabajan en una carpeta temporal.
`Test-Funcional.ps1` tarda unos 5 minutos.

## 4. Desinstalar

Borre la carpeta. Si usó el bloqueo de escritura (menú 7), **desbloquee primero** el disco con la
opción 2 de ese menú: el atributo `IsReadOnly` persiste tras cerrar el framework.
