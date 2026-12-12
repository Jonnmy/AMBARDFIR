# Informe final — Auditoría integral de AMBARDFIR (v3.0 → v3.1)

Fecha: 15/11/2026; pruebas reales y su lote de correcciones, 25–28/11/2026; fusión con el repositorio del autor y versión para Linux, 29/11/2026 · Proyecto de grado, Tecnólogo en Informática Forense (ITLA) · Autor: Euclides Junior Ángeles Alcántara

Leyenda usada en todo el informe: **Inspeccionado** (leído y analizado) · **Probado** (prueba
ejecutada con resultado registrado) · **Corregido** (cambio en el código con marca `[v3.1 - AUD <ID>]`)
· **No verificable** (no se pudo ejecutar en este entorno).

## 1. Resumen ejecutivo

AMBARDFIR es un orquestador CLI (Batch + PowerShell) de herramientas forenses de terceros para
Windows, VMs, Docker y Android. El código v3.0 es maduro: declara sus limitaciones, registra las
decisiones del operador y evita falsas afirmaciones de integridad en la imagen de disco. **No se
encontraron defectos críticos.** Sí se encontraron:

- defectos ALTOS: sobrescritura y atribución errónea de evidencia, inyección de código por nombres
  de archivo, robocopy colgado y logs encadenados anunciados pero inexistentes;
- defectos MEDIOS de seguridad, trazabilidad y tiempo;
- afirmaciones de las diapositivas sin respaldo en el código.

Todo lo prioritario se corrigió y se probó: 5/5 pruebas estáticas y 39/39 funcionales, y las mismas
pruebas fallan contra el código original. Después, con elevación y autorización del autor, se
ejecutaron **adquisiciones reales** en su equipo (RAM de 32 GB, USB de 62 GB, bloqueo de escritura,
E01, copia lógica, KAPE y dos discos virtuales de prueba). Hallaron 8 defectos que las pruebas en
entorno aislado no podían ver (RR-01…RR-08), entre ellos un falso éxito de KAPE y la protección
contra sobrescritura omitida con un destino en la raíz de una unidad; todos se corrigieron con
autorización y se repitieron en real (ver §12 e [INFORME_PRUEBAS.md](INFORME_PRUEBAS.md) §5). Las
limitaciones restantes están en [LIMITACIONES.md](LIMITACIONES.md).

Por último (29/11/2026), la revisión del repositorio público del autor mostró que contenía
correcciones suyas posteriores a la línea base auditada: `cmd /d`, el bloqueo de KAPE sobre el
volumen de origen, el ConsoleLog de KAPE junto a la evidencia, el saneado completo de nombres en
Docker/ADB/VirtualBox y textos en inglés, entre otras. Se fusionaron con la v3.1, con autorización
del autor; donde las dos versiones corregían lo mismo se conservó la de v3.1, ya probada. Tras la
fusión: 5/5 estáticas, 39/39 funcionales y cuatro pruebas reales (INFORME_PRUEBAS §5.2). El detalle
está en el CHANGELOG.

El mismo día se añadió la **versión para Linux** (`Linux/`, [LINUX.md](LINUX.md)), que sigue el mismo
procedimiento con las herramientas equivalentes de Linux (AVML/LiME, UAC, dc3dd/dcfldd/ewfacquire,
rsync, blockdev…) y cuyos sellos son compatibles con los de Windows. Se probó en WSL 2 con
dispositivos loop, un disco SCSI (VHDX de prueba), una VM KVM, un contenedor podman y el emulador
de Android, todos de prueba:
- pruebas estáticas (8/8, con shellcheck) y funcionales (32/32) en 24 de las 25 distribuciones del
  catálogo de WSL; en Fedora, cuya imagen no trae `awk`, se comprobó además que sin él el framework
  se niega a arrancar;
- 7/7 de compatibilidad de sellos con Windows;
- 4/4 de CTRL+C real desde un terminal en las 24 distribuciones (y 0/4 con una copia sin aislamiento, como control);
- 104 pruebas reales en Debian 13 (RAM con AVML y LiME, triaje, discos, cifrado, VMs, contenedores con docker y podman,
  Android y write blocker) y una tanda en Oracle Linux 7.9.

Esas pruebas encontraron diez defectos, que se corrigieron (INFORME_PRUEBAS §6). No se probaron
VBoxManage, un teléfono físico ni Linux sobre hardware físico.

## 2. Arquitectura original

`AMBARDFIR.bat` sigue este flujo:

1. Detecta un `!` en la ruta (v3.1).
2. Fija el PATH y la página de códigos UTF-8.
3. Comprueba administrador y se autoeleva con UAC.
4. Relanza en OpenConsole (opcional) y luego mediante `launch_noctrlc.ps1`, que aísla CTRL+C.
5. Selección de idioma.
6. `:STARTUP_SCREEN`: detecta capacidades e identifica caso, evidencia y examinador.
7. `:CASE_REPO` crea `Evidencias\<CASO>\<EVIDENCIA>` y `Logs\`.
8. Menú principal con 9 módulos.

Cada herramienta externa se ejecuta así:

1. El módulo escribe el comando en un archivo temporal.
2. `:ACQUIRE` lanza `forensic_wrapper.ps1`, que ejecuta la herramienta aislada de CTRL+C, devuelve 0/1/2 y escribe el código real en `.rc`.
3. `:LOG_CMD` lo registra en `Forensic_Commands.log`.
4. `:ACQ_JOURNAL` escribe el asiento de cierre en `Forensic_Journal.log`.
5. `:HASH_EVIDENCE` calcula el hash con HashMyFiles, el único motor admitido.
6. En v3.1, `:JOURNAL_SEAL` emite el sello.

Los errores se tratan con códigos normalizados, guardas de entrada y degradación explícita cuando
falta PowerShell o WMIC.

## 3. Inventario de archivos y módulos

| Componente | Tamaño | Rol |
|---|---|---|
| `Windows\AMBARDFIR.bat` | ~17 240 líneas, 574 etiquetas (v3.1) | Orquestador |
| `Sistema\lib\forensic_wrapper.ps1`, `launch_noctrlc.ps1`, `console_font.ps1`, `hv_savedstate_to_raw.ps1` | — | Auxiliares propios |
| `Sistema\lib\journal_seal.ps1`, `Windows\Verificar-Sellos.bat` | nuevos en v3.1 | Sellado y verificación |
| `Utilidades\Listar-DiscosVM.ps1`, `PreAdquisicion-Cifrado.ps1` | — | Inventario de VMs y cifrado (propios) |
| `Sistema\herramientas\` | 2 584 archivos, ~353 MB | Terceros (ver [HERRAMIENTAS_TERCEROS.md](HERRAMIENTAS_TERCEROS.md)) |
| `Logs\`, `ConsoleLog` de KAPE, `Validacion_*.txt`, `HashMyFiles.cfg`, `resultado.txt` | — | Residuos de ejecuciones reales con datos personales: **excluidos de la entrega** |
| 4 presentaciones .pptx | — | Material de defensa. Originales sin modificar; copias corregidas en `Diapositivas_corregidas_v3.1` (fuera de la entrega de código) |

Código muerto: no hay etiquetas inalcanzables (P-02). Hay binarios incluidos que nunca se invocan:
el driver vstor2, Bin2Dmp/Hibr2Bin, ewfverify y Comae.psm1.

## 4. Evaluación técnica (Windows Batch / PowerShell)

Puntos fuertes **inspeccionados**:

- uso coherente de la expansión retardada;
- ausencia de `%errorlevel%` frágil;
- todos los `setlocal` tienen su `endlocal`;
- alternativas CIM/WMI sin depender de WMIC;
- wrapper con contrato de salida claro.

**Corregidos y probados**:

- sobrescritura de evidencia (W-01);
- robocopy sin `/R /W` (F-04);
- cálculo de tiempos y duraciones (W-05, W-09, W-10);
- secuestro de binarios por directorio actual (W-02);
- rutas con `!`, paréntesis, `&`, `^` o `'` (S-03, W-11, R-01, W-14);
- `var` en C# 2 (W-17).

## 5. Evaluación forense

- **Bien resuelto en v3.0:**
  - destino de la imagen bloqueado en el mismo disco;
  - "transferencia íntegra" frente a "copia fiel" según el estado del origen;
  - detección de sectores sustituidos por ceros en dc3dd;
  - `/NOLYTICS` en DumpIt;
  - declaración de las alteraciones necesarias (driver de RAM, suspensión de VM, `docker exec`);
  - inventario de herramientas.
- **Corregido en v3.1:**
  - sobrescritura y atribución de evidencia (W-01, R-F09, R-F08);
  - destino en el volumen de origen: advertencia, y bloqueo cuando está dentro de la carpeta de origen (F-03, R-F05);
  - copia parcial marcada (F-04, R-F06);
  - inventario previo a la primera ejecución, incluyendo el código propio (W-03, W-04);
  - sellado encadenado de los registros (F-01);
  - comprobación de que el informe de hash cubre todos los archivos (W-18).
- **Normas:**
  - RFC 3227: orden de volatilidad y no confiar en binarios del equipo analizado. Implementado parcialmente.
  - ISO/IEC 27037: principios de minimización y documentación. Implementado parcialmente.
  - NIST SP 800-86: proceso de recolección y preservación de logs. Implementado parcialmente.
  - NIST SP 800-101 Rev. 1: el módulo ADB hace extracción lógica (nivel 2). Implementado parcialmente.
  - Los números de cláusula del código no pudieron verificarse y se retiraron.
- **Distinción clave para el tribunal:** verificar un hash prueba que el contenido no cambió desde el
  cálculo. Que el procedimiento no alteró la fuente lo sostienen la apertura de solo lectura donde
  existe, el diario y las alteraciones declaradas; no el hash.

## 6. Evaluación de seguridad

Corregidos y probados:

- **S-01:** inyección PowerShell por nombre de VMDK. Reproducida en el original.
- **S-20 y S-21:** inyección de comandos dentro del contenedor o del teléfono, que alteraría la evidencia.
- **S-02 y R-02:** literales `'…'` sin escapar.
- **W-02:** secuestro por directorio actual. Reproducido en el original.
- **W-15 y S-14:** perfil de PowerShell y `cmd.exe` por nombre suelto.

Pendiente, documentado:

- 56 binarios de terceros sin firma digital; se mitiga con el manifiesto SHA-256.
- La redistribución pública de KAPE, FTK Imager, DumpIt y VMware no está acreditada; por eso la entrega va en dos paquetes.

## 7. Evaluación de compatibilidad

- **Probado:** Windows 11 build 26300 con PowerShell 5.1, sin elevación (pruebas automatizadas) y con elevación (adquisiciones reales del 25–28/11/2026).
- **Uso real del autor:** Windows 10, módulos VMware y Docker.
- **Teórico, no probado:** Windows 7 con PowerShell 2.0, que ya no se puede instalar en Windows 11. Un análisis estático (prueba P-05) confirma que los scripts declarados para PS 2.0 (sellado, wrapper, lanzador) no usan construcciones de PS 3.0 o posterior; el orquestador solo usa `Get-CimInstance`, `Get-FileHash` y los cmdlets de disco tras comprobar la versión o con alternativa. Dos scripts auxiliares requieren PowerShell 3.0 y 5.0 y lo declaran.
- **No se afirma compatibilidad** con XP, Vista ni Server.

## 8. Evaluación académica y documental

El proyecto original no tenía README ni manuales: la documentación eran 4 presentaciones con
afirmaciones sin respaldo. Las más graves:

- `forensic.sh` y soporte de Linux;
- "cada artefacto se verifica con SHA-256";
- "docker logs/save";
- conteos de citas presentados como prueba de implementación.

En v3.1 se entrega la documentación completa en `docs\`, con referencias verificadas en las fuentes
primarias y una [fe de erratas](academico/FE_DE_ERRATAS_DIAPOSITIVAS.md). Con ella se generaron copias corregidas de tres presentaciones (39 cambios de texto, lista en `Diapositivas_corregidas_v3.1\CAMBIOS.md`); la cuarta no lo necesitaba.

## 9. Hallazgos por severidad

| Severidad | Primera auditoría | Segunda auditoría | Corregidos | Pendientes |
|---|---|---|---|---|
| CRÍTICO | 0 | 0 | — | — |
| ALTO | 5 (W-01, S-01, F-01, F-02, F-04) | 1 (R-01, regresión) | 5 | F-02 (Linux): se corrige la documentación, no el código |
| MEDIO | ~25 | ~8 | la mayoría | S-04, S-06, F-05…F-08, F-10, F-11, F-13…F-15, F-17 |
| BAJO / INFO | ~25 | ~15 | la mayoría | ver LIMITACIONES |

El detalle de cada hallazgo (archivo, evidencia, causa, impacto, recomendación y verificación)
está en [INFORME_AUDITORIA.md](INFORME_AUDITORIA.md) y en los anexos A1–A5.

## 10. Correcciones implementadas

Ver [CHANGELOG.md](../CHANGELOG.md). Hay 4 archivos modificados y 6 nuevos; cada cambio en el código
lleva su identificador. Los cambios que alteran la adquisición se hicieron con autorización expresa
del autor:

- protección contra sobrescritura;
- robocopy con `/R:1 /W:1`;
- aviso de destino = origen;
- bloqueo del destino dentro del origen;
- copia parcial también tras un aborto;
- RAM con error;
- módulos de VM y QEMU sin sobrescritura;
- comprobación de completitud del informe de hash;
- salidas parciales renombradas y espacio libre comprobado antes de QEMU, VMware en caliente y RAM;
- reverificación de E01 con ewfverify y contraste del estado "estático" con una sonda;
- avisos de orden de volatilidad en KAPE y copia lógica.

SHA-256 obligatorio **no** se autorizó y queda como limitación.

## 11. Resultados de las pruebas

Detalle en [INFORME_PRUEBAS.md](INFORME_PRUEBAS.md).

- **v3.1:** 5/5 estáticas, 31/31 funcionales y manifiesto de 2 584/2 584 herramientas.
- **Contra el original:** fallan P-04, P-05 (cuatro `var` de C#), F-01…F-06, F-08, F-09 (secuestro reproducido), F-11 (inyección reproducida) y F-12…F-14.

## 12. Resultados de la segunda auditoría

Dos especialistas independientes revisaron las correcciones sin darlas por buenas:

- validaron la mayoría;
- detectaron la regresión R-01 (introducida por la corrección W-11), dos literales sin escapar y siete defectos del sellado;
- señalaron cinco riesgos de adquisición pendientes.

Todo lo anterior se corrigió y quedó cubierto por las pruebas F-18…F-30. Un tercer revisor examinó después el lote de correcciones de adquisición (salidas parciales, espacio libre, ewfverify, sonda del estado estático, sellado por sesión): 15 defectos menores y medios, corregidos en su mayoría (ver INFORME_AUDITORIA).

Cuarto lote (23/11/2026, sin cambios en la forma de adquirir): se cerraron los defectos restantes que no afectan a la adquisición (R3-05, R3-07, R3-13, R3-15, R-F11 y la nota de S-11), con las pruebas F-15, F-22, F-25 y F-26 ampliadas y la nueva F-31. Este lote no lo revisó un auditor independiente.

Pruebas reales (25–28/11/2026): volcado de RAM, bloqueo y desbloqueo de escritura (el atributo
sobrevivió a un reinicio), imágenes dc3dd y E01 de un USB contrastadas con una lectura cruda
independiente, copia lógica con archivo bloqueado, evaluación de cifrado, KAPE, sellado y, en discos
virtuales, disco lleno y destino en la raíz de una unidad. Los hallazgos RR-01…RR-08 se corrigieron
con autorización del autor y se cubrieron con las pruebas F-32…F-37 y repeticiones reales. Este lote
tampoco lo revisó un auditor independiente.

## 13. Limitaciones pendientes

Lista completa en [LIMITACIONES.md](LIMITACIONES.md) (29 puntos). Las principales:

- hash opcional;
- el sellado requiere anotar el último hash fuera del equipo;
- solo Windows;
- sin ejecución real de VMs (VMware, VirtualBox, Hyper-V, QEMU), Docker ni ADB; KAPE 1.3.0.2 no recoge nada en Windows 11 build 26300 (AMBARDFIR ya lo declara FALLIDO);
- sin hash PRE/POST del origen en los flujos de un solo disco (S-04).

## 14. Evaluación final del proyecto

Proyecto **apto para la defensa**, con estas condiciones:

1. Usar las copias corregidas de las diapositivas (o corregir las originales según la fe de erratas) y revisar la redacción de los objetivos frente al anteproyecto aprobado.
2. Demostrar ante el jurado solo lo probado: RAM, USB (dc3dd/E01), bloqueo de escritura, copia lógica y sellado tienen ejecución real registrada; VMs, Docker y ADB no. En Linux, lo probado en WSL (INFORME_PRUEBAS §6), incluidos LiME, KVM, podman y el emulador de Android, no en hardware físico.
3. Exponer las limitaciones antes de que las pregunten.

No se otorga una puntuación: la aceptación se basa en las pruebas registradas.

## 15. Estructura de la entrega

```
Entrega_AMBARDFIR_v3.1\
  INFORME_FINAL.md                      este informe
  1_Repositorio_codigo\                 apto para publicar: código, pruebas, docs, manifiesto (sin binarios de terceros)
  2_Paquete_completo_local\             mismo contenido + Windows\Sistema\herramientas (uso propio/jurado; NO publicar)
  SHA256_ENTREGA.txt                    hashes de todos los archivos de la entrega
```

## 16. Ubicación y estado de la publicación

La entrega completa queda en local, en
`C:\Users\<usuario>\Desktop\Proyecto Final\Entrega_AMBARDFIR_v3.1\`. El original sigue intacto
(`ProyectoFinal.rar`). Con autorización del autor, el código (el contenido de `1_Repositorio_codigo`,
sin binarios de terceros) se subió a la rama `v3.1-fusion` de su repositorio
https://github.com/Jonnmy/AMBARDFIR, con un pull request abierto contra `main` y **sin fusionar**:
la fusión la decide el autor. El paquete 2 (con herramientas de terceros) no se publica.
