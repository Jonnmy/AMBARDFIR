# Manual de instalación — AMBARDFIR v3.1

AMBARDFIR es **portable**: no se instala en el sistema, no escribe en el registro de Windows
(salvo la acción explícita del bloqueo de escritura, que usa `Set-Disk`) y no requiere
dependencias adicionales más allá de las herramientas de terceros.

## 1. Preparar el medio del examinador

1. Use un medio externo dedicado (USB/SSD) formateado en NTFS o exFAT con espacio suficiente
   para la evidencia, o separe herramientas (medio A) y evidencia (medio B).
2. Copie la carpeta del proyecto a una ruta **corta** en la raíz, p. ej. `E:\AMBARDFIR\`.
   - No use rutas con `!` (el framework se niega a arrancar).
   - Evite rutas profundas: KAPE contiene archivos con nombres muy largos.

## 2. Colocar las herramientas de terceros

- **Paquete completo local**: ya incluye `Windows\Sistema\herramientas\`; no hay que hacer nada.
- **Repositorio de código**: obtenga cada herramienta de su fabricante (ver
  [HERRAMIENTAS_TERCEROS.md](HERRAMIENTAS_TERCEROS.md)) y colóquela en la ruta indicada.

Compruebe que los binarios son exactamente los auditados:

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
