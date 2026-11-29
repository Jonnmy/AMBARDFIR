# Informe de auditoría — AMBARDFIR v3.0 → v3.1 (15/11/2026)

Detalle completo con evidencia, causa, impacto y verificación de cada hallazgo: `docs/anexos/A1…A5`
(tres especialistas en la primera auditoría y dos en la segunda, independiente). Pruebas en
[INFORME_PRUEBAS.md](INFORME_PRUEBAS.md); pendientes en [LIMITACIONES.md](LIMITACIONES.md).

## Resumen
- Código maduro y bien razonado, con limitaciones declaradas en pantalla y en el diario. **No se
  detectaron defectos CRÍTICOS.**
- Riesgo principal para la defensa: afirmaciones de las diapositivas sin respaldo en el código
  (JSONL encadenado, forensic.sh/Linux, "cada artefacto se verifica con SHA-256"). Ver la fe de erratas.

## Hallazgos corregidos en v3.1 (verificados por prueba o inspección)

| ID | Sev. | Hallazgo | Verificación |
|---|---|---|---|
| W-01 | ALTO | Sobrescritura de evidencia (RAM, disco, copia lógica); un volcado antiguo podía registrarse como nuevo | F-16 + arnés de la 2.ª auditoría |
| S-01 | ALTO | Inyección de código por nombre de VMDK | F-11 (original: código ejecutado) |
| F-01 | ALTO | "Logs JSONL encadenados" inexistentes → sellado encadenado implementado | F-01…F-07, F-19, F-20 |
| F-04 | ALTO | robocopy sin /R /W (cuelgue); copia parcial sin hash | Inspección + robocopy real (2.ª auditoría) |
| R-01 | ALTO | Regresión introducida en v3.1 (ruta con paréntesis) | F-18 |
| F-03/W-06 | MEDIO | Destino en el volumen de origen sin aviso (RAM, lógica, KAPE) | F-15 |
| S-02, R-02 | MEDIO | Rutas sin escapar en literales PowerShell | P-04 genérico |
| S-20, S-21 | MEDIO | Inyección de comandos dentro del contenedor/teléfono (alteraría la evidencia) | argv simulado (2.ª auditoría) |
| W-02 | MEDIO | Secuestro de binarios por directorio actual | F-09 (original: reproducido) |
| S-03 | MEDIO | `!` en la ruta desviaba evidencia y logs | F-08 |
| W-03/W-04 | MEDIO | Inventario tras la 1.ª ejecución, sobrescrito, sin código propio | Inspección |
| W-05, W-09, W-10 | MEDIO/BAJO | Duraciones y marcas de tiempo erróneas | F-12, F-13, arnés |
| W-07 | MEDIO | Pérdida silenciosa de logs (corrección parcial) | ACL de denegación (2.ª aud.) |
| W-15/S-14 | MEDIO | KAPE ejecutaba el perfil PowerShell del host; cmd.exe por nombre | Inspección |
| R-F01/R-F02 | MEDIO | Sello antes del hash; informe de hash sin sellar | Inspección |
| S-07/W-12, S-09, R-04…R-09, R-12, R-F04, R-F16, W-11, W-14, W-17 | BAJO | Saneado, codificación, robustez del sellado, citas de cláusulas no verificables | F-14, F-19, F-20, inspección |

## Corregidos tras la autorización expresa del autor (cambian el comportamiento de adquisición)

| ID | Sev. | Hallazgo | Verificación |
|---|---|---|---|
| R-F05 | MEDIO | Copia lógica con destino dentro del origen (recursión de robocopy): ahora se **bloquea** | F-21 |
| R-F06/R-F07 | MEDIO/BAJO | Aborto con CTRL+C → copia PARCIAL con testigo que distingue aborto de error | Inspección |
| R-F08 | MEDIO | RAM con error de la herramienta ya no se declara "completado" | F-24 |
| R-F09 | MEDIO | VMware/VirtualBox: carpeta ocupada → sufijo UTC; VMware en caliente y QEMU ya no borran la imagen previa | F-22, inspección |
| W-18 | BAJO | Informe de hash en modo carpeta: archivos vs hashes, marca INCOMPLETO | F-23 |

## Tercera revisión independiente (lote posterior a la autorización)

Examinó S-05, S-06, F-10, W-16, F-16, R-F10, R-03, R-10, R-13, R-14, R-16 y W-19. Sin errores de sintaxis; 15 defectos (R3-01…R3-15). Informe: `anexos/A6_revision3_lote_adquisicion.md`.

| ID | Sev. | Hallazgo | Estado |
|---|---|---|---|
| R3-03 / R3-09 | MEDIO | La lista acumulada de archivos a sellar se truncaba en silencio al pasar de 8 191 caracteres (límite de una variable de cmd) y no se reiniciaba entre casos | Corregido: lista en archivo por caso (F-29) |
| R3-14 | MEDIO | Una segunda conversión QEMU sobrescribía `conversion_report.txt` y `destino_hashes.txt` | Corregido: nombre propio por conversión |
| R3-01 / R3-02 | MEDIO / BAJO | El espacio se comprobaba después del snapshot de la VM (VMware en caliente) y después de hashear el origen (QEMU) | Corregido: se comprueba antes |
| R3-04 | MEDIO | Si el renombrado de una salida parcial fallaba, se registraba como hecho | Corregido: testigo `.PARCIAL.txt` (F-30) |
| R3-06 | MEDIO | Con bloqueador de escritura por hardware el origen nunca contaba como estático | Corregido: se pregunta y se registra como declaración no verificable |
| R3-12 | MEDIO | Los scripts auxiliares exigen PowerShell 3.0/5.0 y fallaban en silencio | Mitigado: versión mínima declarada y ruta manual |
| R3-08, R3-10, R3-11, R3-13 (parte) | BAJO | TIMEDIFF con marcas crudas, log de ewfverify sin sellar, variable temporal sin limpiar, paréntesis literales en el testigo | Corregidos |
| R3-05, R3-07, R3-13 (parte), R3-15 | BAJO | Log de stderr y T_inicio/T_fin con el nombre original; `^ % !` en nombres y recorte de la extensión; hash de copia parcial anunciado como "finalizado correctamente"; carpeta con solo subcarpetas vacías y asiento en el diario de otra evidencia | Corregidos en el cuarto lote (F-22, F-25, F-26, F-31; R3-13 por inspección) |

## Cuarto lote (23/11/2026): defectos que no afectan a la adquisición

Sin cambios en la forma de adquirir, en las herramientas ni en sus parámetros. **No revisado por un auditor independiente**; verificado con las pruebas indicadas.

| ID | Sev. | Corrección | Verificación |
|---|---|---|---|
| R3-07 | BAJO | Nombres tecleados leídos por variable (`:SN_CORE`), `^ % !` sustituidos, base recortada a 64 conservando la extensión; `LOG_EVENT "*"` registra el original sin alterar | F-25, F-31 |
| R3-05 | BAJO | `MARK_PARTIAL` renombra también el log de errores de qemu-img y las referencias T_inicio/T_fin | F-26 |
| R3-13 | BAJO | La pantalla de hash tras una copia lógica parcial ya no dice "finalizado correctamente" | Inspección (argumento `PARCIAL`, mismo mecanismo que Hyper-V) |
| R3-15 | BAJO | Carpeta "ocupada" = contiene algún archivo; el asiento de `UNIQUE_DIR` va al diario global | F-22 |
| R-F11 | BAJO | Aviso de mismo volumen también para UNC al propio equipo | F-15 |
| S-11 | BAJO | El informe QEMU declara que con `-U` sobre un disco en uso la imagen es consistente ante caída | Inspección |
| W-19 | INFO | Nueva prueba estática P-05 de compatibilidad con PowerShell 2.0 | P-05 (falla con v3.0) |

## Pendientes (documentados en LIMITACIONES.md)
Todos afectan a la forma de adquirir y requieren autorización expresa del autor: S-04 (hash PRE/POST del origen en flujos de un solo disco), espacio libre en clones completos, F-05/F-06 (copia lógica sin `/B /DCOPY /XJ`), F-08 (bloqueo software), F-11 (dd), F-14 (KAPE), F-17 (ADB sin aislamiento) y F-09 (SHA-256 obligatorio: el autor decidió no aplicarlo). De diseño, sin cambio previsto: F-13 (no es cadena de custodia completa) y F-15 (huella en `%TEMP%`).
