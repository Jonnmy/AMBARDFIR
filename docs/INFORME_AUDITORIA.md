# Auditoría de la v3.0 a la v3.1 (15/11/2026)

Aquí está el resumen de lo que encontró la auditoría y cómo se arregló. Cada hallazgo, con su
evidencia, causa, impacto y verificación, está en `docs/anexos/A1…A5`: la primera auditoría la
hicieron tres especialistas y la segunda, independiente, otros dos. Las pruebas están en
[INFORME_PRUEBAS.md](INFORME_PRUEBAS.md) y lo que queda pendiente en
[LIMITACIONES.md](LIMITACIONES.md).

## Resumen
- El código estaba bien pensado y las limitaciones ya se avisaban en pantalla y en el diario. No
  salió ningún defecto crítico.
- El problema principal para la defensa eran cosas que decían las diapositivas y el código no hacía
  (JSONL encadenado, forensic.sh/Linux, "cada artefacto se verifica con SHA-256"). Están en la
  [fe de erratas](academico/FE_DE_ERRATAS_DIAPOSITIVAS.md).

## Arreglado en la v3.1 (comprobado con pruebas o revisando el código)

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

## Arreglos que cambian cómo se adquiere (los autoricé yo antes)

| ID | Sev. | Hallazgo | Verificación |
|---|---|---|---|
| R-F05 | MEDIO | Copia lógica con destino dentro del origen (recursión de robocopy): ahora se **bloquea** | F-21 |
| R-F06/R-F07 | MEDIO/BAJO | Aborto con CTRL+C → copia PARCIAL con testigo que distingue aborto de error | Inspección |
| R-F08 | MEDIO | RAM con error de la herramienta ya no se declara "completado" | F-24 |
| R-F09 | MEDIO | VMware/VirtualBox: carpeta ocupada → sufijo UTC; VMware en caliente y QEMU ya no borran la imagen previa | F-22, inspección |
| W-18 | BAJO | Informe de hash en modo carpeta: archivos vs hashes, marca INCOMPLETO | F-23 |

## Tercera revisión independiente (después de los arreglos autorizados)

Revisó S-05, S-06, F-10, W-16, F-16, R-F10, R-03, R-10, R-13, R-14, R-16 y W-19. No encontró
errores de sintaxis, pero sí 15 defectos (R3-01…R3-15). Su informe está en
`anexos/A6_revision3_lote_adquisicion.md`.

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

## Cuarto lote (23/11/2026): arreglos que no tocan la adquisición

No cambia cómo se adquiere, ni las herramientas, ni sus parámetros. Este lote no lo revisó ningún
auditor independiente; se comprobó con las pruebas que pone en la tabla.

| ID | Sev. | Corrección | Verificación |
|---|---|---|---|
| R3-07 | BAJO | Nombres tecleados leídos por variable (`:SN_CORE`), `^ % !` sustituidos, base recortada a 64 conservando la extensión; `LOG_EVENT "*"` registra el original sin alterar | F-25, F-31 |
| R3-05 | BAJO | `MARK_PARTIAL` renombra también el log de errores de qemu-img y las referencias T_inicio/T_fin | F-26 |
| R3-13 | BAJO | La pantalla de hash tras una copia lógica parcial ya no dice "finalizado correctamente" | Inspección (argumento `PARCIAL`, mismo mecanismo que Hyper-V) |
| R3-15 | BAJO | Carpeta "ocupada" = contiene algún archivo; el asiento de `UNIQUE_DIR` va al diario global | F-22 |
| R-F11 | BAJO | Aviso de mismo volumen también para UNC al propio equipo | F-15 |
| S-11 | BAJO | El informe QEMU declara que con `-U` sobre un disco en uso la imagen es consistente ante caída | Inspección |
| W-19 | INFO | Nueva prueba estática P-05 de compatibilidad con PowerShell 2.0 | P-05 (falla con v3.0) |

## Pendiente (está en LIMITACIONES.md)
Todo esto cambia la forma de adquirir, así que no se toca sin que yo lo autorice:
- S-04 (hash antes y después del origen en los flujos de un solo disco);
- espacio libre en clones completos;
- F-05/F-06 (copia lógica sin `/B /DCOPY /XJ`);
- F-08 (bloqueo por software);
- F-11 (dd);
- F-14 (KAPE);
- F-17 (ADB sin aislamiento);
- F-09 (SHA-256 obligatorio), que decidí no aplicar.

Y dos que son así por diseño y no voy a cambiar: F-13 (no es una cadena de custodia completa) y
F-15 (deja rastro en `%TEMP%`).
