# Formulario de cadena de custodia

Plantilla en papel o PDF para lo que el framework **no** registra (precintos, traspasos, firmas) y
para el **anclaje externo** del sellado. Rellenar a mano y conservar fuera del medio de evidencia.

## 1. Identificación

| Campo | Valor |
|---|---|
| Caso n.º | |
| Evidencia n.º | |
| Descripción del elemento (marca, modelo, n.º de serie) | |
| Ubicación / lugar de la intervención | |
| Fecha y hora local de inicio · zona horaria | |
| Examinador (nombre, firma) | |
| Testigo (nombre, firma) | |

## 2. Adquisición con AMBARDFIR

| Campo | Valor |
|---|---|
| Medio del examinador (n.º de serie) | |
| SHA-256 de `AMBARDFIR.bat` (del inventario `Herramientas_SHA256_<fecha>.txt`) | |
| Módulos ejecutados (RAM, disco, KAPE, VM, Docker, ADB) | |
| Archivo(s) de evidencia y su SHA-256 (del informe de hashes que queda junto a la evidencia; el nombre cambia según el módulo) | |
| **Hash del ÚLTIMO sello** mostrado al salir (`Sello de registros n.X: …`) o por el verificador de sellos | n.º ____ hash ______________________________________________ |
| Desfase observado del reloj del equipo frente a una referencia (s) | |
| Alteraciones declaradas por el framework (driver de RAM, suspensión de VM…) | |

## 3. Precinto y traspasos

| Fecha/hora | Entrega (nombre, firma) | Recibe (nombre, firma) | Motivo | N.º de precinto | Estado del precinto |
|---|---|---|---|---|---|
| | | | | | |
| | | | | | |

## 4. Verificación posterior (laboratorio)

| Fecha | Verificado por | `Verificar-Sellos.bat` resultado | Hash final coincide con §2 (S/N) | Hash de la evidencia coincide (S/N) |
|---|---|---|---|---|
| | | | | |
